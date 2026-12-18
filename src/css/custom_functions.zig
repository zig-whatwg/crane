//! CSS Custom Functions and Mixins 1: custom functions (`@function`).
//!
//! This file holds what does not depend on an element: the rule's prelude
//! (§2.1) parsed into a counted `Definition` - its dashed name, its
//! function parameters (each with an optional parameter type and default
//! value) and its return type - and the CSSOM serializations that read it
//! (§7.1). The rule's body is the DOM rule model's (src/dom/style/rules.zig:
//! CSSFunctionDeclarations runs and the conditional group rules around them).
//!
//! Design: Blink CSSParserImpl::ConsumeFunctionRule, ConsumeFunctionParameters
//! and ConsumeCSSType (third_party/blink/renderer/core/css/parser/
//! css_parser_impl.cc, chromium 0cef95bf75); WebKit CSSParser's
//! consumeFunctionRule (bug 298027, d0125fd9c71). Gecko has none.
//!
//! Spec: https://drafts.csswg.org/css-mixins-1/#function-rule
//! Spec: https://drafts.csswg.org/css-mixins-1/#cssom
const std = @import("std");
const tokens = @import("tokenizer.zig");
const syntax = @import("syntax_definitions.zig");
const custom_properties = @import("custom_properties.zig");
const properties = @import("properties.zig");
const substitution = @import("substitution.zig");
const serialize = @import("serialize.zig");
const Allocator = std.mem.Allocator;
const Node = substitution.Node;

/// §2.1: a function parameter - a name, a parameter type (the universal
/// syntax when none is given) and an optional default value.
pub const Parameter = struct {
    /// The <custom-property-name>, decoded.
    name: []u8,
    /// The parameter type; `universal` when the parameter has none.
    type: syntax.Definition,
    /// The default value as a custom property's specified value: "Whether a
    /// default value is provided or omitted is determined by the presence
    /// or absence of the colon; an empty default value ... is perfectly
    /// valid." Null: no default.
    default: ?custom_properties.Specified = null,

    fn deinit(self: *Parameter, allocator: Allocator) void {
        allocator.free(self.name);
        self.type.deinit();
        if (self.default) |value| value.release();
    }

    /// FunctionParameter.defaultValue and §7.1 "serialize a function
    /// parameter" step 3: the default serialized as specified (a CSS-wide
    /// keyword, or the value's original text), appended to `out`. False
    /// when the parameter has no default.
    pub fn serializeDefault(self: *const Parameter, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!bool {
        const value = self.default orelse return false;
        switch (value) {
            .css_wide => |k| try out.appendSlice(allocator, k.name()),
            .text => |t| try out.appendSlice(allocator, t.bytes),
            .pending => |p| try out.appendSlice(allocator, p.text),
        }
        return true;
    }
};

/// §2.1: a custom function's definition, from its rule's prelude. Counted:
/// the rule holds it, and so does a cascade that is evaluating it.
pub const Definition = struct {
    allocator: Allocator,
    /// Not atomic: a definition is shared only by one Document's rule
    /// model and style engine, on its Browser's window-agent thread.
    refs: u32 = 1,
    /// The function token's name, decoded (§2.1.1: a tree-scoped name).
    name: []u8,
    parameters: []Parameter,
    /// "the optional return type is given by the <css-type> following the
    /// returns keyword (defaulting to type(*))".
    return_type: syntax.Definition,

    /// §2.1 the @function prelude, `prelude` being the rule's text between
    /// the at-keyword and its block:
    ///
    ///     <function-token> <function-parameter>#? ,? ) [ returns <css-type> ]?
    ///
    /// Null when the rule is invalid. Allocations belong to
    /// `options.allocator`.
    pub fn parse(options: properties.ParseOptions, prelude: []const u8) Allocator.Error!?*Definition {
        var arena_state = std.heap.ArenaAllocator.init(options.allocator);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        // The prelude's component values. No function is an arbitrary
        // substitution function here (an empty table): a default's own are
        // checked when the default is parsed as a value below.
        const nodes = substitution.parseWith(arena, prelude, substitution.max_nodes, &.{}) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Invalid, error.Unavailable => return null,
        };
        const top = substitution.trim(nodes);
        // §2.1.1: "The <function-token> production must start with two
        // dashes (U+002D HYPHEN-MINUS), similar to <dashed-ident>, or else
        // the definition is invalid." A function token, so `--foo (` is not
        // one (at-function-parsing.html "@function --foo () is invalid").
        if (top.len == 0 or top[0].kind != .function) return null;
        const name = try tokens.decode(options.allocator, top[0].value);
        var owns_name = true;
        defer if (owns_name) options.allocator.free(name);
        if (!custom_properties.isName(name)) return null;

        var builder: Builder = .{ .options = options, .arena = arena };
        defer builder.deinit();
        if (!try builder.parameters(top[0].children)) return null;

        // `[ returns <css-type> ]?`; nothing else may follow the `)`.
        var return_type = syntax.universal(options.allocator);
        var owns_return = true;
        defer if (owns_return) return_type.deinit();
        const rest = substitution.trim(top[1..]);
        if (rest.len != 0) {
            if (rest[0].kind != .ident or !tokens.nameEql(rest[0].value, "returns")) return null;
            const type_nodes = substitution.trim(rest[1..]);
            if (type_nodes.len == 0) return null;
            return_type = try cssType(options.allocator, arena, type_nodes) orelse return null;
        }

        const self = try options.allocator.create(Definition);
        errdefer options.allocator.destroy(self);
        const list = try builder.list.toOwnedSlice(options.allocator);
        self.* = .{ .allocator = options.allocator, .name = name, .parameters = list, .return_type = return_type };
        owns_name = false;
        owns_return = false;
        return self;
    }

    pub fn ref(self: *Definition) void {
        self.refs += 1;
    }

    pub fn unref(self: *Definition) void {
        self.refs -= 1;
        if (self.refs > 0) return;
        const allocator = self.allocator;
        for (self.parameters) |*parameter| parameter.deinit(allocator);
        allocator.free(self.parameters);
        self.return_type.deinit();
        allocator.free(self.name);
        allocator.destroy(self);
    }

    /// §7.1 "serialize a CSSFunctionRule", steps 1-5: everything before the
    /// block - "@function", the name, the parameters and the return type
    /// when it is not the universal syntax definition.
    pub fn serializePrelude(self: *const Definition, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!void {
        // 1. "The string "@function" followed by a single SPACE (U+0020)."
        try out.appendSlice(allocator, "@function ");
        // 2. "The result of performing serialize an identifier on the name
        // of the custom function, followed by a single LEFT PARENTHESIS."
        try serialize.appendIdentifier(out, allocator, self.name);
        try out.append(allocator, '(');
        // 3. "serialize a function parameter" on each parameter, "joined by
        // ", "".
        for (self.parameters, 0..) |*parameter, index| {
            if (index > 0) try out.appendSlice(allocator, ", ");
            try serializeParameter(parameter, out, allocator);
        }
        // 4. "A single RIGHT PARENTHESIS (U+0029)."
        try out.append(allocator, ')');
        // 5. With a return type that is not the universal syntax: " returns "
        // and the type serialized as a CSS type.
        if (!self.return_type.universal) {
            try out.appendSlice(allocator, " returns ");
            try serializeCssType(&self.return_type, out, allocator);
        }
    }
};

/// The parameter list being parsed: its parameters, owned until the
/// definition takes them.
const Builder = struct {
    options: properties.ParseOptions,
    arena: Allocator,
    list: std.ArrayList(Parameter) = .empty,

    fn deinit(self: *Builder) void {
        for (self.list.items) |*parameter| parameter.deinit(self.options.allocator);
        self.list.deinit(self.options.allocator);
    }

    /// `<function-parameter>#? ,?` - the function token's contents. False
    /// when they do not match.
    fn parameters(self: *Builder, contents: []const Node) Allocator.Error!bool {
        // An empty list (`--foo()`, `--foo( )`) has no parameters.
        if (substitution.trim(contents).len == 0) return true;
        var start: usize = 0;
        var pieces: std.ArrayList([]const Node) = .empty;
        for (contents, 0..) |node, index| if (node.kind == .comma) {
            try pieces.append(self.arena, contents[start..index]);
            start = index + 1;
        };
        try pieces.append(self.arena, contents[start..]);
        for (pieces.items, 0..) |piece, index| {
            const trimmed = substitution.trim(piece);
            if (trimmed.len == 0) {
                // "A final trailing comma is allowed after the arguments":
                // after one, never alone (at-function-parsing.html
                // "@function --foo(,) is invalid"; Blink
                // ConsumeFunctionParameters: a comma must follow a
                // parameter).
                if (index == pieces.items.len - 1 and index > 0) continue;
                return false;
            }
            if (!try self.consumeParameter(trimmed)) return false;
        }
        return true;
    }

    /// `<custom-property-name> <css-type>? [ : <default-value> ]?`.
    fn consumeParameter(self: *Builder, nodes: []const Node) Allocator.Error!bool {
        const allocator = self.options.allocator;
        if (nodes[0].kind != .ident) return false;
        const name = try tokens.decode(allocator, nodes[0].value);
        var owns_name = true;
        defer if (owns_name) allocator.free(name);
        if (!custom_properties.isName(name)) return false;
        // §2.1.1: "If the function parameters contain the same
        // <custom-property-name> more than once, then the @function rule is
        // invalid." (Blink has no such check: a later duplicate is ignored
        // at evaluation; WebKit and the spec reject the rule.)
        for (self.list.items) |*existing| if (std.mem.eql(u8, existing.name, name)) return false;

        var colon: ?usize = null;
        for (nodes, 0..) |node, index| if (node.kind == .colon) {
            colon = index;
            break;
        };
        // The parameter type: the components between the name and the colon.
        const type_nodes = substitution.trim(nodes[1 .. colon orelse nodes.len]);
        var parameter_type = if (type_nodes.len == 0)
            syntax.universal(allocator)
        else
            try cssType(allocator, self.arena, type_nodes) orelse return false;
        var owns_type = true;
        defer if (owns_type) parameter_type.deinit();

        // The default value: `<declaration-value>?` up to the parameter's
        // comma (Blink: ConsumeUnparsedDeclaration with comma_ends_declaration,
        // no !important annotation).
        var default: ?custom_properties.Specified = null;
        defer if (default) |value| value.release();
        if (colon) |at| {
            const text = (try substitution.render(self.arena, nodes[at + 1 ..])).text;
            default = try custom_properties.parse(self.options, text) orelse return false;
            // §2.1: "If a default value and a parameter type are both
            // provided, then the default value must parse successfully
            // according to that parameter type's syntax. Otherwise, the
            // @function rule is invalid." A default with an arbitrary
            // substitution function is checked when it is substituted, as
            // a registered custom property's value is (Blink:
            // !NeedsVariableResolution()); a CSS-wide keyword is no value
            // of a type (§1's `--shadow-color <color> : inherit`).
            if (!parameter_type.universal) switch (default.?) {
                .text => |t| {
                    var parsed = try parameter_type.parseValue(.{ .allocator = allocator }, t.bytes) orelse return false;
                    parsed.deinit();
                },
                .css_wide, .pending => {},
            };
        }

        try self.list.append(allocator, .{ .name = name, .type = parameter_type, .default = default });
        owns_name = false;
        owns_type = false;
        default = null;
        return true;
    }
};

/// `<css-type> = <syntax-component> | <type()>`, `<type()> = type( <syntax> )`
/// (§2.1): the whole of `nodes`, or null.
fn cssType(allocator: Allocator, arena: Allocator, nodes: []const Node) Allocator.Error!?syntax.Definition {
    if (nodes.len == 1 and nodes[0].kind == .function and tokens.nameEql(nodes[0].value, "type")) {
        // Values 5 §3.3.1 "type()": a <syntax>, `*` included.
        const text = (try substitution.render(arena, nodes[0].children)).text;
        var stream = tokens.Tokenizer.init(text);
        return syntax.parseTokens(allocator, &stream) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.InvalidSyntax => return null,
        };
    }
    // "If the <css-type> ... can be described by a single
    // <syntax-component>, then the type() function can be omitted"; any
    // <syntax> that needs a combinator must be wrapped.
    const text = (try substitution.render(arena, nodes)).text;
    var stream = tokens.Tokenizer.init(text);
    var definition = syntax.parseComponentTokens(allocator, &stream) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.InvalidSyntax => return null,
    };
    if (stream.next().token_type != .eof) {
        definition.deinit();
        return null;
    }
    return definition;
}

/// §7.1 "serialize a function parameter".
fn serializeParameter(parameter: *const Parameter, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!void {
    // 1. "The result of performing serialize an identifier on the name."
    try serialize.appendIdentifier(out, allocator, parameter.name);
    // 2. A type that is not the universal syntax definition: " " and the
    // type serialized as a CSS type.
    if (!parameter.type.universal) {
        try out.append(allocator, ' ');
        try serializeCssType(&parameter.type, out, allocator);
    }
    // 3. A default value: ": " and the value serialized.
    if (parameter.default != null) {
        try out.appendSlice(allocator, ": ");
        _ = try parameter.serializeDefault(out, allocator);
    }
}

/// §7.1 "serialize a CSS type": the syntax string of a single
/// <syntax-component>, else "type(" the syntax string ")".
pub fn serializeCssType(definition: *const syntax.Definition, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!void {
    if (!definition.universal and definition.components.len == 1) return serializeSyntax(definition, out, allocator);
    try out.appendSlice(allocator, "type(");
    try serializeSyntax(definition, out, allocator);
    try out.append(allocator, ')');
}

/// The syntax string of `definition` (Properties and Values API 1 §5):
/// "*" for the universal syntax definition, else each component - `<name>`
/// or an identifier serialized as one, then its multiplier - joined by
/// " | " (FunctionParameter.type and CSSFunctionRule.returnType; Blink
/// CSSSyntaxDefinition::ToString).
pub fn serializeSyntax(definition: *const syntax.Definition, out: *std.ArrayList(u8), allocator: Allocator) Allocator.Error!void {
    if (definition.universal) return out.append(allocator, '*');
    for (definition.components, 0..) |component, index| {
        if (index > 0) try out.appendSlice(allocator, " | ");
        switch (component.name) {
            .data_type => |data_type| {
                try out.append(allocator, '<');
                try out.appendSlice(allocator, data_type.spelling());
                try out.append(allocator, '>');
            },
            .ident => |ident| try serialize.appendIdentifier(out, allocator, ident),
        }
        switch (component.multiplier) {
            .single => {},
            .space_list => try out.append(allocator, '+'),
            .comma_list => try out.append(allocator, '#'),
        }
    }
}

/// What a call reads of the custom function it names. TODO(mix1 B2): the
/// evaluation that reads it.
pub const Function = struct {
    definition: *const Definition,
    tree_scope: u64 = 0,
    body: []const *const @import("declarations.zig").DeclarationBlock,
};
