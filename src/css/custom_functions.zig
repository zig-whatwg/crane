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

// ============================================================================
// Evaluation: CSS Mixins 1 §3 and §3.1
// ============================================================================

/// What a call reads of the custom function it names: the definition, the
/// tree scope it was defined in (the body's own <dashed-function>s resolve
/// there: Blink ResolveFunctionInto's function_tree_scope; WebKit d0f53b880e1),
/// and the declaration runs of its body whose conditional rules hold at the
/// call, in order (§4.1: "acting as if the contents of the rule were
/// present at the conditional group rule's location when the condition is
/// true, or acting as if nothing exists at that location otherwise").
pub const Function = struct {
    definition: *const Definition,
    tree_scope: u64 = 0,
    body: []const *const @import("declarations.zig").DeclarationBlock,
    /// An @container condition was evaluated to choose `body`: the value is
    /// the element's own (cascade.Dependencies.container; Blink
    /// SetHasContainerRelativeValue in FlattenFunctionBody).
    container: bool = false,
};

/// How deep calls may nest. The cycle guards stop a function from calling
/// itself, but a chain of distinct functions could otherwise nest as deep
/// as a style sheet is long; past this a call is the guaranteed-invalid
/// value, as a value past Values 5's limits is. (No spec bound: Blink and
/// WebKit rely on their native stack checks.)
pub const max_call_depth = 64;

const Computed = substitution.Computed;
const Error = substitution.Error;
const Host = substitution.Host;
const Resolver = substitution.Resolver;

/// §3 "replace a dashed function" `node` with its `args` (the argument
/// grammar's), returning the equivalent token sequence of its value.
pub fn replace(resolver: *Resolver, node: Node, args: []const []const Node) Error!substitution.Replacement {
    const allocator = resolver.allocator;
    const caller: ?*Frame = if (resolver.frame) |f| @ptrCast(@alignCast(f)) else null;
    // The element's own host, whatever frame the call is made from.
    const root = if (caller) |f| f.call.root else resolver.host;
    const depth = if (caller) |f| f.call.depth + 1 else 1;
    if (depth > max_call_depth) return error.Invalid;
    // 1. "Let function be the result of dereferencing the dashed function's
    // name as a tree-scoped reference. If no such name exists, return the
    // guaranteed-invalid value."
    const lookup = root.functions orelse return error.Invalid;
    const name = try tokens.decode(allocator, node.value);
    const function = (try lookup.find(lookup.context, allocator, resolver.host.tree_scope, name)) orelse return error.Invalid;
    // 2. "For each arg in arguments, substitute arbitrary substitution
    // functions in arg, and replace arg with the result." - in the calling
    // context, before the function's own guard (§3.1 step 2), so an
    // argument that calls the same function is no cycle (WebKit 750cd66f31b;
    // Blink locks first and fails dashed-function-cycles.html's three
    // "Argument calling the same function is not a cycle" subtests).
    const arguments = try allocator.alloc(?Computed, args.len);
    for (args, arguments) |arg, *slot| {
        slot.* = if (resolver.substituteWithTaint(arg, false)) |walked| blk: {
            const rendered = try substitution.render(allocator, walked.nodes);
            break :blk .{ .text = rendered.text, .taint = rendered.taint };
        } else |err| switch (err) {
            error.Invalid => null,
            else => |e| return e,
        };
    }
    // 3. The calling context: that element (or hypothetical element) and
    // that property or descriptor. 4. Evaluate, and return the equivalent
    // token sequence of the value.
    const value = (try evaluate(.{
        .allocator = allocator,
        .root = root,
        .outer = resolver.host,
        .calling_property = resolver.property,
        .function = function,
        .depth = depth,
        .arguments = arguments,
    })) orelse return error.Invalid;
    const nodes = try substitution.parseWith(allocator, value.text, substitution.max_substituted_nodes, substitution.default_table);
    return .{ .nodes = nodes, .tainted = value.taint.len != 0 };
}

const Call = struct {
    allocator: Allocator,
    root: Host,
    outer: Host,
    calling_property: []const u8,
    function: Function,
    depth: usize,
    arguments: []const ?Computed,
};

/// §3.1 "evaluate a custom function": its value, or null for the
/// guaranteed-invalid value.
fn evaluate(call: Call) Error!?Computed {
    const definition = call.function.definition;
    const parameters = definition.parameters;
    // 3. "If the number of items in arguments is greater than the number of
    // function parameters in custom function, return the guaranteed-invalid
    // value."
    if (call.arguments.len > parameters.len) return null;
    // Deviation (docs/deviations.md; [ruling mix1-2] (b)): step 8.1 makes a
    // parameter with no argument "the guaranteed-invalid value" and goes
    // on, so its default - or, with none, the guaranteed-invalid value -
    // applies. Crane makes a call missing an argument that has no default
    // invalid as a whole, as Blink does (ResolveFunctionInto: "A missing
    // argument with no default makes the whole call invalid") and as
    // dashed-function-eval.html's "Missing only argument" and "Missing one
    // argument of several" expect (Chrome passes both: Chromium's
    // dashed-function-eval-expected.txt fails neither); the question is
    // open as w3c/csswg-drafts#14165. Gecko has no @function.
    for (parameters[call.arguments.len..]) |*parameter| if (parameter.default == null) return null;

    // 1. "Let substitution context be a substitution context containing
    // «"function", custom function»." 2. "Guard substitution context for
    // the remainder of this algorithm. If substitution context is marked as
    // cyclic, return the guaranteed-invalid value."
    const owner = @intFromPtr(definition);
    const repeated = if (call.root.would_cycle) |query| query(call.root.context, .function, definition.name, owner) else false;
    const token: ?usize = if (call.root.guard) |guard| try guard(call.root.context, .function, definition.name, owner) else null;
    var guarded = token != null;
    defer if (guarded) {
        _ = call.root.unguard.?(call.root.context, token.?);
    };
    if (repeated) return null;

    var frame: Frame = .{ .call = call, .owner = owner };
    // 4-9. The parameters, as custom properties of the argument rule
    // (`first-valid(arg value, default value)`, registered with the
    // parameter type) on a hypothetical child of the calling context.
    frame.slots = try call.allocator.alloc(Slot, parameters.len);
    for (frame.slots) |*slot| slot.* = .{};
    for (0..parameters.len) |index| _ = try frame.parameter(index);

    // 10-11. The body as a style rule, the parameters prepended to it as
    // custom properties set to their resolved values.
    frame.phase = .body;
    for (parameters, 0..) |*parameter, index| {
        try frame.locals.put(call.allocator, parameter.name, .{ .parameter = index });
    }
    var result: ?custom_properties.Specified = null;
    for (call.function.body) |block| {
        for (block.entries.items) |*entry| switch (entry.*) {
            .custom => |c| {
                // §4: "declarations appearing later win over earlier ones".
                if (std.mem.eql(u8, c.name.bytes, "result")) {
                    result = c.value;
                    continue;
                }
                const slot = try frame.locals.getOrPut(call.allocator, c.name.bytes);
                if (!slot.found_existing) slot.value_ptr.* = .{};
                slot.value_ptr.declared = c.value;
            },
            else => {},
        };
    }
    // 12. "Resolve function styles" with the body rule: "Determine the
    // computed value of all custom properties" - every local, the ones
    // the result never reads too (a cycle through one is a cycle of the
    // call: dashed-function-cycles.html "Cycle through unused local").
    for (frame.locals.keys()) |local| _ = try frame.local(local);
    const value: ?Computed = if (result) |declared| try frame.resultValue(declared) else null;

    // 13. "If substitution context is marked as a cyclic substitution
    // context, return the guaranteed-invalid value."
    guarded = false;
    if (token) |t| if (call.root.unguard.?(call.root.context, t)) return null;
    // 14. "Return the value of the result property in body styles." No
    // result descriptor: "the function is valid, but always returns the
    // guaranteed-invalid value" (§2.1.2).
    return value;
}

const Status = enum { unresolved, resolving, done };

/// A parameter's resolved value (the argument rule's custom property).
const Slot = struct {
    status: Status = .unresolved,
    value: ?Computed = null,
};

/// A custom property of the body rule: a local variable's declaration,
/// the parameter of its name, or both.
const Local = struct {
    declared: ?custom_properties.Specified = null,
    parameter: ?usize = null,
    status: Status = .unresolved,
    value: ?Computed = null,
};

/// One call's hypothetical element (§3.1 "resolve function styles"): the
/// argument rule's custom properties, then the body rule's.
const Frame = struct {
    call: Call,
    owner: usize,
    phase: enum { arguments, body } = .arguments,
    slots: []Slot = &.{},
    locals: std.StringArrayHashMapUnmanaged(Local) = .empty,

    fn definition(self: *const Frame) *const Definition {
        return self.call.function.definition;
    }

    fn parameterIndex(self: *const Frame, name: []const u8) ?usize {
        for (self.definition().parameters, 0..) |*p, index| {
            if (std.mem.eql(u8, p.name, name)) return index;
        }
        return null;
    }

    /// The argument rule's custom property for parameter `index`:
    /// `first-valid(arg value, default value)` computed with the parameter
    /// type, under its «"property", name, custom function» guard. Null is
    /// the guaranteed-invalid value.
    fn parameter(self: *Frame, index: usize) Error!?Computed {
        const slot = &self.slots[index];
        const parameter_def = &self.definition().parameters[index];
        switch (slot.status) {
            .done => return slot.value,
            .resolving => {
                self.markCycle(parameter_def.name, self.owner + 1);
                return null;
            },
            .unresolved => {},
        }
        slot.status = .resolving;
        const token = try self.guard(parameter_def.name, self.owner + 1);
        var resolved: ?Computed = null;
        errdefer _ = self.finishGuard(token);
        // first-valid(): the argument when it is valid for the parameter,
        // else the default (dashed-function-eval.html "Arguments are
        // defaulted on type mismatch", "IACVT arguments are defaulted").
        if (index < self.call.arguments.len) if (self.call.arguments[index]) |argument| {
            resolved = try self.specifiedText(argument, parameter_def.name, &parameter_def.type);
        };
        if (resolved == null) if (parameter_def.default) |default| {
            resolved = try self.specifiedValue(default, parameter_def.name, &parameter_def.type);
        };
        if (self.finishGuard(token)) resolved = null;
        slot.status = .done;
        slot.value = resolved;
        return resolved;
    }

    /// The body rule's custom property `name`: a local's declaration, typed
    /// by the parameter of its name if there is one (Blink local_types), or
    /// the parameter's resolved value. Null is the guaranteed-invalid value.
    fn local(self: *Frame, name: []const u8) Error!?Computed {
        const entry = self.locals.getPtr(name) orelse return null;
        const declared = entry.declared orelse return self.slots[entry.parameter.?].value;
        switch (entry.status) {
            .done => return entry.value,
            .resolving => {
                self.markCycle(name, self.owner);
                return null;
            },
            .unresolved => {},
        }
        entry.status = .resolving;
        const token = try self.guard(name, self.owner);
        errdefer _ = self.finishGuard(token);
        const syntax_def: ?*const syntax.Definition = if (entry.parameter) |p| &self.definition().parameters[p].type else null;
        var resolved = try self.specifiedValue(declared, name, syntax_def);
        if (self.finishGuard(token)) resolved = null;
        // The entry may have moved: a reference resolved meanwhile can add
        // no key (the body's names were all put first), so it has not.
        const done = self.locals.getPtr(name).?;
        done.status = .done;
        done.value = resolved;
        return resolved;
    }

    /// The result descriptor, "registered" with the return type. "On
    /// result, all CSS-wide keywords are left unresolved."
    fn resultValue(self: *Frame, declared: custom_properties.Specified) Error!?Computed {
        const return_type = &self.definition().return_type;
        const text: Computed = switch (declared) {
            .css_wide => |k| .{ .text = k.name() },
            .text => |t| .{ .text = t.bytes },
            .pending => |p| (try self.substitute(p, "result")) orelse return null,
        };
        if (return_type.universal) return text;
        // A CSS-wide keyword is no value of a type (dashed-function-eval.html
        // "Can not return CSS-wide keyword as length").
        if (substitution.soleKeyword(text.text) != null) return null;
        return self.typed(return_type, text);
    }

    /// A custom property's declared value on the hypothetical element, its
    /// CSS-wide keywords resolved as "resolve function styles" step 2 says,
    /// then computed with `syntax_def` (null: untyped).
    fn specifiedValue(self: *Frame, declared: custom_properties.Specified, name: []const u8, syntax_def: ?*const syntax.Definition) Error!?Computed {
        switch (declared) {
            .css_wide => |k| return self.keyword(k, name),
            .text => |t| return self.specifiedText(.{ .text = t.bytes }, name, syntax_def),
            .pending => |p| {
                const text = (try self.substitute(p, name)) orelse return null;
                return self.specifiedText(text, name, syntax_def);
            },
        }
    }

    /// A substituted value: "If a property value, after property
    /// replacement, contains only a single CSS-wide keyword ..., its value
    /// is determined as if that keyword were its specified value all along"
    /// (Values 5 "Resolving in Properties"); else computed with `syntax_def`.
    fn specifiedText(self: *Frame, text: Computed, name: []const u8, syntax_def: ?*const syntax.Definition) Error!?Computed {
        if (substitution.soleKeyword(text.text)) |k| return self.keyword(@import("style_values.zig").CssWide.parse(k).?, name);
        const definition_ = syntax_def orelse return text;
        if (definition_.universal) return text;
        return self.typed(definition_, text);
    }

    /// "On custom properties, the CSS-wide keywords have the following
    /// effects": initial - "the initial value of the custom property within
    /// registrations" (a parameter's resolved value in the body; none in the
    /// argument rule: the guaranteed-invalid value); inherit - "like an
    /// inherit() function with the custom property name as its one and only
    /// argument"; "any other CSS-wide keyword: Resolves to the
    /// guaranteed-invalid value."
    fn keyword(self: *Frame, k: @import("style_values.zig").CssWide, name: []const u8) Error!?Computed {
        switch (k) {
            .initial => {
                if (self.phase == .arguments) return null;
                const index = self.parameterIndex(name) orelse return null;
                return self.slots[index].value;
            },
            .inherit => return self.outerValue(name),
            else => return null,
        }
    }

    /// `text` parsed and computed with `definition_` (Properties and Values
    /// API 1 §2.4, in the calling context's property's context); null when
    /// it does not match.
    fn typed(self: *Frame, definition_: *const syntax.Definition, text: Computed) Error!?Computed {
        const compute = self.call.root.typed_value orelse return null;
        const bytes = (try compute(self.call.root.context, self.call.allocator, self.call.root.calling_longhand, definition_, text.text, text.taint)) orelse return null;
        // Computation reorders tokens: a tainted input taints the whole value.
        const taint: []const substitution.TaintRange = if (text.taint.len == 0) &.{} else blk: {
            const whole = try self.call.allocator.alloc(substitution.TaintRange, 1);
            whole[0] = .{ .start = 0, .end = bytes.len, .kind = .own };
            break :blk whole;
        };
        return .{ .text = bytes, .taint = taint };
    }

    /// `pending` substituted on this hypothetical element, for the custom
    /// property `property`: var() reads this frame's properties, then the
    /// calling context's; a <dashed-function> resolves in the function's own
    /// tree scope. Null for the guaranteed-invalid value.
    fn substitute(self: *Frame, pending: *const @import("pending_values.zig").Pending, property: []const u8) Error!?Computed {
        var resolver: Resolver = .{
            .allocator = self.call.allocator,
            .host = self.host(),
            .property = property,
            .namespaces = pending.namespaces,
            .quirks = pending.quirks,
            .frame = self,
        };
        const walked = resolver.substituteWithTaint(pending.nodes, false) catch |err| switch (err) {
            error.Invalid => return null,
            else => |e| return e,
        };
        const rendered = try substitution.render(self.call.allocator, walked.nodes);
        if (rendered.text.len > substitution.max_substituted_bytes) return null;
        return .{ .text = rendered.text, .taint = rendered.taint };
    }

    /// The value of custom property `name` in the calling context: an outer
    /// frame's, or the element's ("The hypothetical element "inherits" the
    /// values of all custom properties as if it were a child of its calling
    /// context").
    fn outerValue(self: *Frame, name: []const u8) Error!?Computed {
        const lookup = self.call.outer.custom_value orelse return null;
        return lookup(self.call.outer.context, name);
    }

    /// var()'s lookup on this hypothetical element.
    fn lookupValue(self: *Frame, name: []const u8) Error!?Computed {
        switch (self.phase) {
            .arguments => if (self.parameterIndex(name)) |index| return self.parameter(index),
            .body => if (self.locals.contains(name)) return self.local(name),
        }
        // "The inherited value of calling context's property is the
        // guaranteed-invalid value" ("resolve function styles" step 2).
        if (std.mem.eql(u8, name, self.call.calling_property)) return null;
        return self.outerValue(name);
    }

    fn guard(self: *Frame, name: []const u8, owner: usize) Allocator.Error!?usize {
        const guard_fn = self.call.root.guard orelse return null;
        return try guard_fn(self.call.root.context, .property, name, owner);
    }

    /// The guard's end: whether its context was marked cyclic.
    fn finishGuard(self: *Frame, token: ?usize) bool {
        const t = token orelse return false;
        return self.call.root.unguard.?(self.call.root.context, t);
    }

    /// A reference to a property being resolved: guarding its context again
    /// marks the cycle (the guard ends at once).
    fn markCycle(self: *Frame, name: []const u8, owner: usize) void {
        const token = self.guard(name, owner) catch return;
        _ = self.finishGuard(token);
    }

    fn host(self: *Frame) Host {
        const root = self.call.root;
        return .{
            .context = self,
            .custom_value = frameValue,
            .parent_custom_value = frameParentValue,
            .attribute = if (root.attribute != null) frameAttribute else null,
            .tree_scope = self.call.function.tree_scope,
            .guard = if (root.guard != null) frameGuard else null,
            .unguard = if (root.unguard != null) frameUnguard else null,
            .would_cycle = if (root.would_cycle != null) frameWouldCycle else null,
            .has_value = frameHasValue,
            .query_value_matches = frameQueryValueMatches,
            .numeric_value = frameNumericValue,
            .media = if (root.media != null) frameMedia else null,
            .supports = if (root.supports != null) frameSupports else null,
            .environment = root.environment,
            .math = root.math,
            .base_appearance = if (root.base_appearance != null) frameBaseAppearance else null,
            .functions = root.functions,
            .calling_longhand = root.calling_longhand,
            .typed_value = root.typed_value,
        };
    }

    fn of(context: *anyopaque) *Frame {
        return @ptrCast(@alignCast(context));
    }

    fn frameValue(context: *anyopaque, name: []const u8) Error!?Computed {
        return of(context).lookupValue(name);
    }

    /// inherit() (Values 5 §8.6) "refers to the parent stack frame".
    fn frameParentValue(context: *anyopaque, name: []const u8) Error!?Computed {
        return of(context).outerValue(name);
    }

    /// "all values which would normally refer to the element being styled
    /// instead refer to calling context's root element" - attr() included.
    fn frameAttribute(context: *anyopaque, tree_scope: u64, map: ?*const substitution.NamespaceMap, prefix: ?[]const u8, local_name: []const u8) ?substitution.Attribute {
        const root = of(context).call.root;
        return root.attribute.?(root.context, tree_scope, map, prefix, local_name);
    }

    fn frameGuard(context: *anyopaque, kind: substitution.GuardKind, name: []const u8, owner: usize) Allocator.Error!usize {
        const root = of(context).call.root;
        return root.guard.?(root.context, kind, name, owner);
    }

    fn frameUnguard(context: *anyopaque, token: usize) bool {
        const root = of(context).call.root;
        return root.unguard.?(root.context, token);
    }

    fn frameWouldCycle(context: *anyopaque, kind: substitution.GuardKind, name: []const u8, owner: usize) bool {
        const root = of(context).call.root;
        return root.would_cycle.?(root.context, kind, name, owner);
    }

    fn frameHasValue(context: *anyopaque, name: []const u8) Error!substitution.Flagged(bool) {
        if (!custom_properties.isName(name)) return .{ .value = false, .tainted = false };
        const found = (try of(context).lookupValue(name)) orelse return .{ .value = false, .tainted = false };
        return .{ .value = true, .tainted = found.taint.len != 0 };
    }

    /// if()'s style(--x: value) on the hypothetical element: the query
    /// value substituted here, computed with the parameter type of `name`
    /// if it has one, compared with `name`'s value here (the element's
    /// query, cascade.zig queryValueMatchesCallback, on this frame).
    fn frameQueryValueMatches(context: *anyopaque, name: []const u8, value_text: []const u8) Error!?substitution.Flagged(bool) {
        const self = of(context);
        if (!custom_properties.isName(name)) return null;
        const own = switch (self.phase) {
            .arguments => self.parameterIndex(name) != null,
            .body => self.locals.contains(name),
        };
        if (!own) {
            // A name this frame does not hold is the calling context's -
            // queried there, under its parameter type or registration
            // (function-parameter-types.tentative.html "A parameter retains
            // its type (parent stack frame)", "if() within @function can
            // query registered custom property") - with the query value
            // substituted here ("var() in if() condition's specified value
            // substitutes locally", local-if-substitution.html).
            const outer = self.call.outer.query_value_matches orelse return null;
            if (custom_properties.cssWideKeyword(value_text) != null) return outer(self.call.outer.context, name, value_text);
            const query = (try self.substituteText(value_text, name)) orelse return .{ .value = false, .tainted = false };
            const answer = (try outer(self.call.outer.context, name, query.text)) orelse return null;
            return .{ .value = answer.value, .tainted = answer.tainted or query.taint.len != 0 };
        }
        if (custom_properties.cssWideKeyword(value_text)) |k| {
            const current = try self.lookupValue(name);
            const expected: ?Computed = switch (k) {
                .initial => if (self.phase == .body) (if (self.parameterIndex(name)) |index| self.slots[index].value else null) else null,
                .inherit, .unset => try self.outerValue(name),
                .revert, .revert_layer, .revert_rule => return .{ .value = false, .tainted = false },
            };
            const tainted = (if (current) |c| c.taint.len != 0 else false) or (if (expected) |e| e.taint.len != 0 else false);
            const equal = if (current == null or expected == null) current == null and expected == null else @import("cascade.zig").tokensEqual(current.?.text, expected.?.text);
            return .{ .value = equal, .tainted = tainted };
        }
        var query = (try self.substituteText(value_text, name)) orelse return .{ .value = false, .tainted = false };
        if (self.parameterIndex(name)) |index| {
            const parameter_type = &self.definition().parameters[index].type;
            if (!parameter_type.universal) query = (try self.typed(parameter_type, query)) orelse return .{ .value = false, .tainted = query.taint.len != 0 };
        }
        const current = (try self.lookupValue(name)) orelse return .{ .value = false, .tainted = query.taint.len != 0 };
        return .{ .value = @import("cascade.zig").tokensEqual(current.text, query.text), .tainted = query.taint.len != 0 or current.taint.len != 0 };
    }

    /// if()'s range queries: an operand that names a custom property reads
    /// it on the hypothetical element; any other is substituted here.
    fn frameNumericValue(context: *anyopaque, operand: []const u8) Error!?substitution.Flagged(substitution.Numeric) {
        const self = of(context);
        const allocator = self.call.allocator;
        const text: Computed = if (try substitution.customPropertyName(allocator, operand)) |name|
            (try self.lookupValue(name)) orelse return null
        else
            (try self.substituteText(operand, self.call.calling_property)) orelse return null;
        const number = (try @import("cascade.zig").numericOperand(allocator, text.text, self.call.root.math)) orelse return null;
        return .{ .value = number, .tainted = text.taint.len != 0 };
    }

    /// `text` (with arbitrary substitution functions) substituted on this
    /// hypothetical element; null for the guaranteed-invalid value.
    fn substituteText(self: *Frame, text: []const u8, property: []const u8) Error!?Computed {
        const source = substitution.originalText(text);
        if (!substitution.mentionsFunction(source)) return .{ .text = source };
        const nodes = substitution.parse(self.call.allocator, source) catch |err| switch (err) {
            error.Invalid => return null,
            else => |e| return e,
        };
        var resolver: Resolver = .{ .allocator = self.call.allocator, .host = self.host(), .property = property, .frame = self };
        const walked = resolver.substituteWithTaint(nodes, false) catch |err| switch (err) {
            error.Invalid => return null,
            else => |e| return e,
        };
        const rendered = try substitution.render(self.call.allocator, walked.nodes);
        return .{ .text = rendered.text, .taint = rendered.taint };
    }

    fn frameMedia(context: *anyopaque, query_text: []const u8) Error!bool {
        const root = of(context).call.root;
        return root.media.?(root.context, query_text);
    }

    fn frameSupports(context: *anyopaque, text: []const u8, quirks: bool, namespaces: ?*const substitution.NamespaceMap) Error!bool {
        const root = of(context).call.root;
        return root.supports.?(root.context, text, quirks, namespaces);
    }

    fn frameBaseAppearance(context: *anyopaque) Error!bool {
        const root = of(context).call.root;
        return root.base_appearance.?(root.context);
    }
};
