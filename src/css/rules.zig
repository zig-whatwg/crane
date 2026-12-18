//! A style sheet's rules, as CSS Syntax parses them: "parse a stylesheet's
//! contents", for the rule tree the CSSOM objects wrap (src/dom/style/rules.zig) -
//! CSSStyleSheet's replaceSync() and replace(), and so HTML's CSS module
//! scripts.
//!
//! What a rule keeps is what the CSSOM reads back: a qualified rule's
//! prelude (a style rule's selector) and the declarations of its block; an
//! at-rule's name and prelude. Each is kept as its component values
//! serialized - identifiers and strings as CSSOM serializes them, whitespace
//! and comments collapsed to one space, trimmed - which is what selectorText
//! and a declared value read, as far as nothing here parses a selector or a
//! property's grammar.
//!
//! Stated deviations: a declaration's value is its component values
//! serialized, not the property's parsed value serialized canonically
//! (`color: RED` reads back as `RED`). Style and group blocks retain their
//! interleaved rules and declaration runs. The DOM rule model decides which
//! grammars are valid in each context; unknown at-rule bodies are skipped.
//!
//! Spec: https://drafts.csswg.org/css-syntax-3/#parse-stylesheet-contents
//! Spec: https://drafts.csswg.org/cssom-1/#serialize-an-identifier
//! Spec: https://encoding.spec.whatwg.org/#utf-8-decode

const std = @import("std");
const Allocator = std.mem.Allocator;
const tokenizer = @import("tokenizer.zig");
const Tokenizer = tokenizer.Tokenizer;
const Token = tokenizer.Token;
const TokenType = tokenizer.TokenType;
const substitution = @import("substitution.zig");

/// CSS Syntax byte decoding, before the Unicode rule parser runs.
pub const stylesheet_encoding = @import("stylesheet_encoding.zig");

/// A declaration of a rule's block.
pub const Declaration = struct {
    /// The property name: decoded, and ASCII-lowercased unless it is a
    /// custom property (`--x`), whose name is case-sensitive.
    name: []u8,
    /// The value's component values, serialized, without `!important`.
    value: []u8,
    important: bool,
    /// Where it stands in the parsed text, for a parse that asks
    /// (`parseStyleSheetSource`): from its name to the end of its value,
    /// and the `;` after it when there is one. Empty otherwise.
    source: SourceRange = .{},
};

/// Byte offsets into the text a parse read: `start` inclusive, `end`
/// exclusive.
pub const SourceRange = struct {
    start: u32 = 0,
    end: u32 = 0,
};

/// Where a rule stands in the text a parse read, for a parse that asks for
/// source ranges (`parseStyleSheetSource`): Blink's CSSParserObserver
/// (third_party/blink/renderer/core/inspector/inspector_css_parser_observer.cc
/// at Chrome 157.0.8103.78: StartRuleHeader, EndRuleHeader, ObserveSelector,
/// StartRuleBody, EndRuleBody), which DevTools' CSS domain reads source
/// ranges from. Empty for every other parse.
pub const RuleSource = struct {
    /// From the at-keyword or the prelude's first token to the prelude's
    /// end, the whitespace before its `{` or `;` left out.
    header: SourceRange = .{},
    /// A qualified rule's prelude split at its top-level commas: each
    /// part from its first token to its last.
    selectors: []SourceRange = &.{},
    /// From after the `{` to the `}` (or the end of the text). A
    /// declaration run's (`.declarations`): its first declaration's start to
    /// its last's end.
    body: SourceRange = .{},
};

/// A parsed rule or a declaration run within a style/group block.
pub const Rule = struct {
    kind: Kind,
    /// An at-rule's name, decoded and ASCII-lowercased; empty for a
    /// qualified rule.
    name: []u8,
    /// The prelude's component values, serialized: a style rule's selector.
    prelude: []u8,
    /// The declarations of a qualified rule's block. Empty for an at-rule.
    declarations: []Declaration,
    /// The rule ended in a {}-block (an at-rule may end in `;` instead).
    has_block: bool,
    /// Ordered nested rules and declaration runs in a style/group block.
    /// A style rule's first declaration run lives in `declarations`; later
    /// runs are children of kind `declarations` (CSS Syntax 3 section 5.5.4).
    children: []Rule = &.{},
    /// Where it stands in the parsed text, for a parse that asks.
    source: RuleSource = .{},

    pub const Kind = enum { qualified, at_rule, declarations };

    /// Free a rule `parseRule` returned.
    pub fn deinitOwned(self: *Rule, allocator: Allocator) void {
        self.deinit(allocator);
    }

    fn deinit(self: *Rule, allocator: Allocator) void {
        allocator.free(self.name);
        allocator.free(self.prelude);
        for (self.declarations) |d| {
            allocator.free(d.name);
            allocator.free(d.value);
        }
        allocator.free(self.declarations);
        for (self.children) |*child| child.deinit(allocator);
        allocator.free(self.children);
        allocator.free(self.source.selectors);
    }
};

/// The at-rules whose block is a list of declarations (descriptors), kept
/// as a qualified rule's are: @font-face, @page, @counter-style,
/// @property, @font-palette-values, @view-transition, @position-try.
fn isDeclarationBlockRule(name: []const u8) bool {
    for ([_][]const u8{ "font-face", "page", "counter-style", "property", "font-palette-values", "view-transition", "position-try" }) |kind| {
        if (std.mem.eql(u8, name, kind)) return true;
    }
    return false;
}

/// Fonts 4 §6.9: these names are declaration blocks only inside
/// @font-feature-values. An unrelated @swash remains an unknown at-rule.
fn isFontFeatureBlock(name: []const u8) bool {
    for ([_][]const u8{ "annotation", "ornaments", "stylistic", "swash", "character-variant", "styleset", "historical-forms" }) |block| {
        if (std.mem.eql(u8, name, block)) return true;
    }
    return false;
}

/// Paged Media 3 §4.3: these at-rules exist only directly inside @page.
pub fn isPageMarginRule(name: []const u8) bool {
    for ([_][]const u8{
        "top-left-corner",    "top-left",    "top-center",    "top-right",    "top-right-corner",
        "bottom-left-corner", "bottom-left", "bottom-center", "bottom-right", "bottom-right-corner",
        "left-top",           "left-middle", "left-bottom",   "right-top",    "right-middle",
        "right-bottom",
    }) |kind| if (std.mem.eql(u8, name, kind)) return true;
    return false;
}

/// The most `{}` blocks a style sheet's rules open one inside another:
/// Firefox 159's bound, cssparser's REASONABLE_NESTED_BLOCK_LIMIT
/// (servo/rust-cssparser src/parser.rs `parse_nested_block`: entering a
/// block when 75 are open is TooManyNestedBlocks, and the block is not
/// entered). CSS Syntax 3 and CSS Nesting 1 set no limit; Chrome keeps 1,000
/// nested rules and crashes at 10,000, Safari keeps 128 (WebKit CSSParser
/// maximumRuleListNestingLevel). The user's ruling (2026-11-08): Firefox's
/// bound over the spec's unlimited depth, because a deep-nesting crash takes
/// down Crane's whole process - and the bound keeps every walker of the rule
/// tree after this parser within 75 levels. What Firefox does at the bound,
/// and so this parser (`Parser.enterBlock`, `consumeQualified`):
/// - a rule whose block would be the 76th open one is dropped, and its block
///   is NOT consumed as a block: its contents are read by the enclosing
///   block (the "}" that closed it closes the enclosing one);
/// - a qualified rule whose prelude opens blocks past the bound, counting
///   the enclosing rule blocks, is dropped with its block - the selector
///   parser keeps the same bound (selector.parser.max_nested_blocks) for
///   the blocks of a selector alone.
/// Values are not bounded here: Chrome and Safari keep custom property
/// values nested 10,000 deep.
pub const max_nested_blocks = 75;

/// The at-rules whose block is a list of rules - and runs of declarations
/// between them, which the DOM rule model keeps where its grammar allows
/// (CSS Mixins 1 §2.1.2: an @function body is declarations and
/// conditional group rules, every run a CSSFunctionDeclarations).
fn isGroupRule(name: []const u8) bool {
    for ([_][]const u8{ "media", "supports", "layer", "container", "scope", "starting-style", "document", "-moz-document", "keyframes", "-webkit-keyframes", "function" }) |group| {
        if (std.mem.eql(u8, name, group)) return true;
    }
    return false;
}

/// CSS Syntax 3 section 5.4.5 "parse a list of declarations" of `text`: a
/// style attribute's value, CSSOM's cssText - "parse a CSS declaration
/// block" is this algorithm again since w3c/csswg-drafts 5823c7a7c3
/// (2026-10-13), not "parse a block's contents": nested rules are no part of
/// it, so a rule, or a stray `}`, is the remnants of a bad declaration up to
/// the next `;` (css/cssom/style-set-cssText.html; Chrome, Firefox and Safari
/// 3/3). Owned: `freeDeclarationList`.
pub fn parseDeclarationList(allocator: Allocator, text: []const u8) Allocator.Error![]Declaration {
    // A pending value cut off by the end of a declaration list keeps its
    // authored text, unclosed (integrator probe 1026b: Chrome and Safari
    // read style.cssText = 'color: var(--x' back as "var(--x"; Firefox
    // closes it - golden rule 2, the majority). A style sheet's text still
    // closes it (declarationFrom).
    var parser: Parser = .{ .allocator = allocator, .tokens = Tokenizer.init(text), .close_at_eof = false, .top_level_declarations = true };
    return parser.consumeListOfDeclarations();
}

pub fn freeDeclarationList(allocator: Allocator, declarations: []Declaration) void {
    freeDeclarations(allocator, declarations);
}

/// CSS Syntax 3 section 7.2 excludes bad-string/bad-url from an ordinary
/// <declaration-value>. The generic rule parser preserves them: forgiving
/// descriptor lists, such as Fonts 4 section 4.3.1 src, recover per component.
pub fn declarationValueHasBadToken(text: []const u8) bool {
    var tokens = tokenizer.Tokenizer.init(text);
    while (true) switch (tokens.next().token_type) {
        .bad_string, .bad_url => return true,
        .eof => return false,
        else => {},
    };
}

/// <declaration-value>?, as a custom property's value may be: "any sequence
/// of one or more tokens, so long as the sequence does not contain
/// <bad-string-token>, <bad-url-token>, unmatched <)-token>, <]-token>, or
/// <}-token>, or top-level <semicolon-token> tokens or <delim-token> tokens
/// with a value of "!"" - or nothing (an empty custom property is valid).
pub fn isDeclarationValue(value: []const u8) bool {
    var tok = Tokenizer.init(value);
    var closers: [64]tokenizer.TokenType = undefined;
    var depth: usize = 0;
    while (true) {
        const t = tok.next();
        switch (t.token_type) {
            .eof => return true,
            .bad_string, .bad_url => return false,
            .semicolon => if (depth == 0) return false,
            .delim => if (depth == 0 and std.mem.eql(u8, t.value, "!")) return false,
            // A function token's "(" is the next token (tokenizer.zig), so
            // the function itself opens nothing.
            .left_paren, .left_bracket, .left_brace => {
                if (depth == closers.len) return false;
                closers[depth] = closerOf(t.token_type);
                depth += 1;
            },
            .right_paren, .right_bracket, .right_brace => {
                if (depth == 0 or closers[depth - 1] != t.token_type) return false;
                depth -= 1;
            },
            else => {},
        }
    }
}

pub fn closerOf(opener: tokenizer.TokenType) tokenizer.TokenType {
    return switch (opener) {
        .left_bracket => .right_bracket,
        .left_brace => .right_brace,
        else => .right_paren,
    };
}

/// A style sheet's top-level rules, in order. Owned: `deinit`.
pub const Rules = struct {
    allocator: Allocator,
    items: []Rule,
    /// Every comment of the text, in order, for a parse that asks for
    /// source ranges (`parseStyleSheetSource`); empty otherwise.
    comments: []SourceRange = &.{},

    pub fn deinit(self: *Rules) void {
        for (self.items) |*rule| rule.deinit(self.allocator);
        self.allocator.free(self.items);
        self.items = &.{};
        self.allocator.free(self.comments);
        self.comments = &.{};
    }
};

/// CSS Syntax "parse a stylesheet's contents" from `text` (UTF-8, already
/// decoded): "consume a stylesheet's contents" - a list of rules at the top
/// level. A rule the syntax drops (a qualified rule cut off by EOF) is not
/// in the list; nothing here decides whether a rule is VALID - a selector,
/// an at-rule's grammar - which is the caller's.
pub fn parseStyleSheetContents(allocator: Allocator, text: []const u8) Allocator.Error!Rules {
    var parser: Parser = .{ .allocator = allocator, .tokens = Tokenizer.init(text) };
    return consumeStyleSheetContents(&parser);
}

/// "Parse a stylesheet's contents" as `parseStyleSheetContents` does, with
/// each rule's and declaration's source range and every comment of the
/// text recorded: the text DevTools' CSS domain shows ranges in. Blink
/// parses a sheet's text again with a CSSParserObserver for it
/// (InspectorStyleSheet::ParseText, Chrome 157.0.8103.78). Owned: `deinit`.
pub fn parseStyleSheetSource(allocator: Allocator, text: []const u8) Allocator.Error!Rules {
    var log: CommentLog = .{ .allocator = allocator };
    defer log.deinit();
    var parser: Parser = .{ .allocator = allocator, .tokens = Tokenizer.init(text), .observe = true, .comments = &log };
    var rules = try consumeStyleSheetContents(&parser);
    errdefer rules.deinit();
    if (log.failed) return error.OutOfMemory;
    rules.comments = try commentRanges(allocator, log.ranges.items);
    return rules;
}

/// A declaration list with source ranges (`parseDeclarationListSource`).
/// Owned: `deinit`.
pub const DeclarationListSource = struct {
    allocator: Allocator,
    declarations: []Declaration,
    /// Every comment of the text, in order.
    comments: []SourceRange,

    pub fn deinit(self: *DeclarationListSource) void {
        freeDeclarations(self.allocator, self.declarations);
        self.allocator.free(self.comments);
        self.* = undefined;
    }
};

/// "Parse a list of declarations" (a style attribute's value) as
/// `parseDeclarationList` does, each declaration's source range and every
/// comment recorded (Blink: CSSParser::ParseDeclarationListForInspector).
pub fn parseDeclarationListSource(allocator: Allocator, text: []const u8) Allocator.Error!DeclarationListSource {
    var log: CommentLog = .{ .allocator = allocator };
    defer log.deinit();
    var parser: Parser = .{ .allocator = allocator, .tokens = Tokenizer.init(text), .close_at_eof = false, .top_level_declarations = true, .observe = true, .comments = &log };
    const declarations = try parser.consumeListOfDeclarations();
    errdefer freeDeclarations(allocator, declarations);
    if (log.failed) return error.OutOfMemory;
    return .{ .allocator = allocator, .declarations = declarations, .comments = try commentRanges(allocator, log.ranges.items) };
}

/// The comments a source parse met, as byte ranges of its input, in order
/// (Blink's CSSParserObserver::ObserveComment). The parser records them, not
/// the tokenizer: the tokenizer is every value parse's (properties.Stream
/// holds one), and only this parse asks. A parser that rewinds its tokens (a
/// declaration that turned out to be a rule) meets some twice; each is kept
/// once.
const CommentLog = struct {
    allocator: Allocator,
    ranges: std.ArrayList([2]u32) = .empty,
    /// An append failed: the parse that owns the log reports OutOfMemory.
    failed: bool = false,

    fn deinit(self: *CommentLog) void {
        self.ranges.deinit(self.allocator);
    }

    /// The comments in `input[from..to]`, where the tokenizer stood at
    /// `from` before it consumed a token and at `to` after: "consume a
    /// token" first consumes comments - each `/*` through the next `*/`, or
    /// to the end of the input (CSS Syntax 3 section 4.3.2) - so the comments
    /// it skipped are the ones that start at `from`, back to back.
    fn recordBefore(self: *CommentLog, input: []const u8, from: usize, to: usize) void {
        var at = from;
        while (at < to and at + 1 < input.len and input[at] == '/' and input[at + 1] == '*') {
            const end = if (std.mem.indexOfPos(u8, input, at + 2, "*/")) |close| close + 2 else input.len;
            self.record(at, end);
            at = end;
        }
    }

    fn record(self: *CommentLog, start: usize, end: usize) void {
        if (self.ranges.items.len != 0 and self.ranges.items[self.ranges.items.len - 1][0] >= start) return;
        self.ranges.append(self.allocator, .{ @intCast(start), @intCast(end) }) catch {
            self.failed = true;
        };
    }
};

fn commentRanges(allocator: Allocator, ranges: []const [2]u32) Allocator.Error![]SourceRange {
    const out = try allocator.alloc(SourceRange, ranges.len);
    for (ranges, out) |r, *o| o.* = .{ .start = r[0], .end = r[1] };
    return out;
}

fn consumeStyleSheetContents(parser: *Parser) Allocator.Error!Rules {
    const allocator = parser.allocator;
    var rules: std.ArrayList(Rule) = .empty;
    errdefer {
        for (rules.items) |*rule| rule.deinit(allocator);
        rules.deinit(allocator);
    }
    // "Consume a stylesheet's contents": consume a list of rules, with
    // nested false.
    while (true) {
        const token = parser.peek();
        switch (token.token_type) {
            .eof => break,
            // Whitespace, and at the top level <CDO-token> and <CDC-token>,
            // are discarded.
            .whitespace, .cdo, .cdc => _ = parser.next(),
            .at_keyword => if (try parser.consumeAtRule(false)) |parsed| {
                var rule = parsed;
                errdefer rule.deinit(allocator);
                try rules.append(allocator, rule);
            },
            else => {
                if (try parser.consumeQualifiedRule()) |rule| {
                    var owned = rule;
                    errdefer owned.deinit(allocator);
                    try rules.append(allocator, owned);
                }
            },
        }
    }
    return .{ .allocator = allocator, .items = try rules.toOwnedSlice(allocator) };
}

/// Byte offsets of the prelude's top-level selectors, as they are
/// consumed (`Parser.observe`).
const SelectorRanges = struct {
    list: std.ArrayList(SourceRange) = .empty,
    start: ?u32 = null,
    end: u32 = 0,

    fn close(self: *SelectorRanges, allocator: Allocator) Allocator.Error!void {
        const start = self.start orelse return;
        try self.list.append(allocator, .{ .start = start, .end = @max(start, self.end) });
        self.start = null;
    }
};

/// CSS Syntax "parse a rule" from `text`: exactly one rule, with only
/// whitespace around it - null is the syntax error (nothing, or more than
/// one rule, or a qualified rule EOF cut off). CSSOM's insertRule() parses
/// with it. Owned: `Rule.deinitOwned`.
pub fn parseRule(allocator: Allocator, text: []const u8) Allocator.Error!?Rule {
    var parser: Parser = .{ .allocator = allocator, .tokens = Tokenizer.init(text) };
    // 2. Discard whitespace from input.
    while (parser.peek().token_type == .whitespace) _ = parser.next();
    // 3. If the next token from input is an <EOF-token>, return a syntax
    // error. Otherwise, if it is an <at-keyword-token>, consume an at-rule;
    // otherwise consume a qualified rule - if nothing was returned, return
    // a syntax error.
    var rule: Rule = switch (parser.peek().token_type) {
        .eof => return null,
        .at_keyword => (try parser.consumeAtRule(false)) orelse return null,
        else => (try parser.consumeQualifiedRule()) orelse return null,
    };
    errdefer rule.deinit(allocator);
    // 4. Discard whitespace from input. 5. If the next token is an
    // <EOF-token>, return rule. Otherwise, return a syntax error.
    while (parser.peek().token_type == .whitespace) _ = parser.next();
    if (parser.peek().token_type != .eof) {
        rule.deinit(allocator);
        return null;
    }
    return rule;
}

/// CSSOM insertRule into @page: parse exactly one margin rule in the
/// same context as the page body's children. Other rules are not valid here.
pub fn parsePageMarginRule(allocator: Allocator, text: []const u8) Allocator.Error!?Rule {
    var parser: Parser = .{ .allocator = allocator, .tokens = Tokenizer.init(text), .page_margin_context = true };
    while (parser.peek().token_type == .whitespace) _ = parser.next();
    if (parser.peek().token_type != .at_keyword) return null;
    var rule = (try parser.consumeAtRule(false)) orelse return null;
    errdefer rule.deinit(allocator);
    while (parser.peek().token_type == .whitespace) _ = parser.next();
    if (parser.peek().token_type != .eof or !isPageMarginRule(rule.name) or !rule.has_block or rule.prelude.len != 0) {
        rule.deinit(allocator);
        return null;
    }
    return rule;
}

const Parser = struct {
    allocator: Allocator,
    tokens: Tokenizer,
    peeked: ?Token = null,
    property_descriptors: bool = false,
    /// Fonts 4 §6.9: feature declaration names are case-sensitive.
    /// Set only while consuming one child of @font-feature-values.
    font_feature_names: bool = false,
    page_margin_context: bool = false,
    /// Whether a pending value cut off by the end of the input reads as its
    /// tokens there (substitution.closeAtEof): a style sheet's, not a
    /// declaration list's (parseDeclarationList). Other values always do.
    close_at_eof: bool = true,
    /// Whether declarations are consumed with Syntax 5.5.6's `nested` false:
    /// a declaration list's top level (parseDeclarationList), where a `}`
    /// ends nothing and a bad declaration consumes its remnants itself.
    top_level_declarations: bool = false,
    /// The rule blocks open where the parse is (`max_nested_blocks`).
    depth: usize = 0,
    /// The most blocks one component value consumed since `consumeQualified`
    /// started its prelude opened one inside another.
    deepest: usize = 0,
    /// Record each rule's and declaration's source range
    /// (`parseStyleSheetSource`, `parseDeclarationListSource`).
    observe: bool = false,
    /// Where those parses record the comments the tokenizer skips.
    comments: ?*CommentLog = null,

    /// `token`'s offset in the input (the end of the input for EOF). A
    /// token's value is a slice of the input, after the "@" of an
    /// at-keyword.
    fn offsetOf(self: *const Parser, token: Token) u32 {
        if (token.token_type == .eof) return @intCast(self.tokens.input.len);
        const at: u32 = @intCast(@intFromPtr(token.value.ptr) - @intFromPtr(self.tokens.input.ptr));
        return if (token.token_type == .at_keyword) at - 1 else at;
    }

    /// `end` moved back over the whitespace before it, not past `start`
    /// (Blink's SetRuleHeaderEnd trims HTML spaces).
    fn trimBack(self: *const Parser, start: u32, end: u32) u32 {
        var at = end;
        while (at > start and std.ascii.isWhitespace(self.tokens.input[at - 1])) at -= 1;
        return at;
    }

    /// Where the tokens consumed so far end: the peeked token's start when
    /// one is peeked, else the tokenizer's position.
    fn consumedEnd(self: *const Parser) u32 {
        if (self.peeked) |token| return self.offsetOf(token);
        return @intCast(self.tokens.pos);
    }

    /// Where the block just consumed ends: its `}` - consumed last - or the
    /// end of the input.
    fn blockEnd(self: *const Parser) u32 {
        if (self.peeked) |token| return self.offsetOf(token);
        return @intCast(self.tokens.pos -| 1);
    }

    /// A declaration that started at `start` and was just consumed: to its
    /// `;` included when it ended at one (consumed), else to its last token
    /// (Blink's ObserveProperty range).
    fn declarationSource(self: *const Parser, start: u32) SourceRange {
        if (self.peeked == null) return .{ .start = start, .end = @intCast(self.tokens.pos) };
        return .{ .start = start, .end = self.trimBack(start, self.consumedEnd()) };
    }

    /// Enter a rule or declaration block whose "{" was just consumed, or -
    /// at `max_nested_blocks` - leave it unentered (false): its contents are
    /// then the enclosing block's. The caller leaves with `self.depth -= 1`.
    fn enterBlock(self: *Parser) bool {
        if (self.depth >= max_nested_blocks) return false;
        self.depth += 1;
        return true;
    }

    fn next(self: *Parser) Token {
        if (self.peeked) |token| {
            self.peeked = null;
            return token;
        }
        return self.consumeToken();
    }

    fn peek(self: *Parser) Token {
        if (self.peeked) |token| return token;
        const token = self.consumeToken();
        self.peeked = token;
        return token;
    }

    /// The tokenizer's next token, the comments before it recorded when the
    /// parse asks for them.
    fn consumeToken(self: *Parser) Token {
        const from = self.tokens.pos;
        const token = self.tokens.next();
        if (self.comments) |log| log.recordBefore(self.tokens.input, from, self.tokens.pos);
        return token;
    }

    /// CSS Syntax 3 section 5.5.2: consume the prelude and the block's
    /// declarations or nested rules, according to the at-rule's grammar.
    /// Null when its block would pass `max_nested_blocks`: the at-rule is
    /// dropped, and its block's contents are left for the enclosing block.
    fn consumeAtRule(self: *Parser, nested: bool) Allocator.Error!?Rule {
        const keyword = self.next();
        // Blink's StartRuleHeader for an at-rule: its prelude's first token,
        // the at-keyword and the whitespace after it left out.
        const header_start = if (self.observe) header: {
            while (self.peek().token_type == .whitespace) _ = self.next();
            break :header self.offsetOf(self.peek());
        } else 0;
        const name = try tokenizer.decode(self.allocator, keyword.value);
        errdefer self.allocator.free(name);
        _ = std.ascii.lowerString(name, name);
        // Conditional 5 sections 6 and 9.1: general-enclosed and custom
        // style features keep authored source. Token payloads cannot
        // recover function/url starts, so bound it by stream positions.
        // CSS Mixins 1 §2.1: the @function prelude is parsed from its
        // tokens as written (escapes and whitespace decide its grammar:
        // `--foo (` is no function token).
        const authored_prelude = std.mem.eql(u8, name, "container") or std.mem.eql(u8, name, "function");
        // (A parse that observes has peeked the prelude's first token.)
        const prelude_start: usize = if (self.peeked) |t| self.offsetOf(t) else self.tokens.pos;
        var prelude_end = prelude_start;
        var prelude: Serializer = .{ .allocator = self.allocator };
        errdefer prelude.deinit();
        var has_block = false;
        var children: []Rule = &.{};
        var declarations: []Declaration = &.{};
        errdefer freeDeclarations(self.allocator, declarations);
        while (true) {
            const token = self.peek();
            switch (token.token_type) {
                // <semicolon-token>: the rule ends. <EOF-token>: a parse
                // error; the rule ends.
                .semicolon => {
                    prelude_end = self.tokens.pos - 1;
                    _ = self.next();
                    break;
                },
                .eof => {
                    prelude_end = self.tokens.pos;
                    break;
                },
                // <{-token>: consume a block; the rule ends.
                .left_brace => {
                    prelude_end = self.tokens.pos - 1;
                    _ = self.next();
                    // A block this parser reads (not one it skips) is a
                    // nested block, bounded by `max_nested_blocks`.
                    const skipped = if (self.font_feature_names)
                        !isFontFeatureBlock(name)
                    else if (self.page_margin_context)
                        !isPageMarginRule(name)
                    else
                        !(std.mem.eql(u8, name, "page") or std.mem.eql(u8, name, "font-feature-values") or isGroupRule(name) or isDeclarationBlockRule(name));
                    if (!skipped and !self.enterBlock()) {
                        self.allocator.free(name);
                        prelude.deinit();
                        return null;
                    }
                    defer if (!skipped) {
                        self.depth -= 1;
                    };
                    if (self.font_feature_names) {
                        if (isFontFeatureBlock(name)) {
                            declarations = try self.consumeDeclarationList();
                        } else try self.skipBlock(.right_brace);
                    } else if (self.page_margin_context) {
                        if (isPageMarginRule(name)) declarations = try self.consumeDeclarationList() else try self.skipBlock(.right_brace);
                    } else if (std.mem.eql(u8, name, "page")) {
                        const body = try self.consumePageBody();
                        declarations = body.declarations;
                        children = body.children;
                    } else if (std.mem.eql(u8, name, "font-feature-values")) {
                        const body = try self.consumeFontFeatureBody();
                        declarations = body.declarations;
                        children = body.children;
                    } else if (isGroupRule(name)) {
                        children = (try self.consumeBlockContents(false)).children;
                    } else if (isDeclarationBlockRule(name)) {
                        const previous = self.property_descriptors;
                        self.property_descriptors = std.mem.eql(u8, name, "property");
                        defer self.property_descriptors = previous;
                        declarations = try self.consumeDeclarationList();
                    } else {
                        try self.skipBlock(.right_brace);
                    }
                    has_block = true;
                    break;
                },
                // <}-token> at the top level: a parse error, appended to
                // the prelude; nested, it ends the rule (left for the
                // enclosing block).
                .right_brace => if (nested) {
                    prelude_end = self.tokens.pos - 1;
                    break;
                } else try prelude.token(self.next()),
                else => try self.consumeComponentValue(&prelude),
            }
        }
        errdefer freeRules(self.allocator, children);
        const prelude_text = if (authored_prelude) blk: {
            const owned = try self.allocator.dupe(u8, std.mem.trim(u8, self.tokens.input[prelude_start..prelude_end], " \t\n\r\x0c"));
            prelude.deinit();
            break :blk owned;
        } else try prelude.finish();
        var source: RuleSource = .{};
        if (self.observe) {
            const end: u32 = @intCast(prelude_end);
            source.header = .{ .start = header_start, .end = self.trimBack(header_start, end) };
            source.body = if (has_block) .{ .start = end + 1, .end = self.blockEnd() } else .{ .start = end, .end = end };
        }
        return .{
            .kind = .at_rule,
            .name = name,
            .prelude = prelude_text,
            .declarations = declarations,
            .has_block = has_block,
            .children = children,
            .source = source,
        };
    }

    const FontFeatureBody = struct { declarations: []Declaration, children: []Rule };

    /// Fonts 4 §6.9 / Syntax 3 "consume a block's contents": retain both
    /// outer descriptors and nested feature blocks. Grammar validation stays
    /// in the descriptor layer; no other at-rule gains a mixed body.
    fn consumeFontFeatureBody(self: *Parser) Allocator.Error!FontFeatureBody {
        var declarations: std.ArrayList(Declaration) = .empty;
        errdefer {
            for (declarations.items) |declaration| {
                self.allocator.free(declaration.name);
                self.allocator.free(declaration.value);
            }
            declarations.deinit(self.allocator);
        }
        var children: std.ArrayList(Rule) = .empty;
        errdefer {
            for (children.items) |*child| child.deinit(self.allocator);
            children.deinit(self.allocator);
        }
        while (true) {
            switch (self.peek().token_type) {
                .whitespace, .semicolon => _ = self.next(),
                .eof => break,
                .right_brace => {
                    _ = self.next();
                    break;
                },
                .at_keyword => {
                    const previous = self.font_feature_names;
                    self.font_feature_names = true;
                    defer self.font_feature_names = previous;
                    if (try self.consumeAtRule(true)) |parsed| {
                        var child = parsed;
                        errdefer child.deinit(self.allocator);
                        try children.append(self.allocator, child);
                    }
                },
                else => {
                    if (self.peek().token_type == .ident) {
                        const mark = self.markStream();
                        if (try self.consumeDeclaration()) |declaration| {
                            errdefer self.allocator.free(declaration.name);
                            errdefer self.allocator.free(declaration.value);
                            try declarations.append(self.allocator, declaration);
                            continue;
                        }
                        self.restoreStream(mark);
                    }
                    try self.skipNestedQualifiedRule();
                },
            }
        }
        const owned_declarations = try declarations.toOwnedSlice(self.allocator);
        errdefer freeDeclarations(self.allocator, owned_declarations);
        return .{ .declarations = owned_declarations, .children = try children.toOwnedSlice(self.allocator) };
    }

    const PageBody = struct { declarations: []Declaration, children: []Rule };

    /// Paged Media 3 §4.3 / Syntax 3 "consume a block's contents": page
    /// descriptors and margin at-rules may occur in any order. Unknown
    /// children are consumed here and discarded by the page rule builder.
    fn consumePageBody(self: *Parser) Allocator.Error!PageBody {
        var declarations: std.ArrayList(Declaration) = .empty;
        errdefer {
            for (declarations.items) |declaration| {
                self.allocator.free(declaration.name);
                self.allocator.free(declaration.value);
            }
            declarations.deinit(self.allocator);
        }
        var children: std.ArrayList(Rule) = .empty;
        errdefer {
            for (children.items) |*child| child.deinit(self.allocator);
            children.deinit(self.allocator);
        }
        while (true) {
            switch (self.peek().token_type) {
                .whitespace, .semicolon => _ = self.next(),
                .eof => break,
                .right_brace => {
                    _ = self.next();
                    break;
                },
                .at_keyword => {
                    const previous = self.page_margin_context;
                    self.page_margin_context = true;
                    defer self.page_margin_context = previous;
                    if (try self.consumeAtRule(true)) |parsed| {
                        var child = parsed;
                        errdefer child.deinit(self.allocator);
                        try children.append(self.allocator, child);
                    }
                },
                else => {
                    if (self.peek().token_type == .ident) {
                        const mark = self.markStream();
                        if (try self.consumeDeclaration()) |declaration| {
                            errdefer self.allocator.free(declaration.name);
                            errdefer self.allocator.free(declaration.value);
                            try declarations.append(self.allocator, declaration);
                            continue;
                        }
                        self.restoreStream(mark);
                    }
                    try self.skipNestedQualifiedRule();
                },
            }
        }
        const owned_declarations = try declarations.toOwnedSlice(self.allocator);
        errdefer freeDeclarations(self.allocator, owned_declarations);
        return .{ .declarations = owned_declarations, .children = try children.toOwnedSlice(self.allocator) };
    }

    const BlockContents = struct {
        declarations: []Declaration = &.{},
        children: []Rule = &.{},
    };

    /// CSS Syntax 3 sections 5.5.4–5.5.5. The opening brace is consumed;
    /// preserve declaration runs and rules, including invalid-rule boundaries.
    fn consumeBlockContents(self: *Parser, style: bool) Allocator.Error!BlockContents {
        var first: []Declaration = &.{};
        errdefer freeDeclarations(self.allocator, first);
        var children: std.ArrayList(Rule) = .empty;
        errdefer {
            for (children.items) |*child| child.deinit(self.allocator);
            children.deinit(self.allocator);
        }
        var declarations: std.ArrayList(Declaration) = .empty;
        defer declarations.deinit(self.allocator);
        errdefer for (declarations.items) |d| {
            self.allocator.free(d.name);
            self.allocator.free(d.value);
        };
        while (true) {
            const token = self.peek();
            switch (token.token_type) {
                .whitespace, .semicolon => _ = self.next(),
                .eof, .right_brace => {
                    try self.flushDeclarations(&declarations, &children, &first, style);
                    if (token.token_type == .right_brace) _ = self.next();
                    break;
                },
                .at_keyword => {
                    // At-rules always terminate the preceding run, even
                    // when their grammar is unsupported by the CSSOM model -
                    // but one dropped at `max_nested_blocks` is no rule: its
                    // contents continue the run (Firefox 159).
                    if (try self.consumeAtRule(true)) |parsed| {
                        var rule = parsed;
                        errdefer rule.deinit(self.allocator);
                        try self.flushDeclarations(&declarations, &children, &first, style);
                        try children.append(self.allocator, rule);
                    }
                },
                else => {
                    const mark = self.markStream();
                    if (token.token_type == .ident) {
                        const start = if (self.observe) self.offsetOf(token) else 0;
                        if (try self.consumeDeclaration()) |parsed| {
                            var declaration = parsed;
                            errdefer self.allocator.free(declaration.name);
                            errdefer self.allocator.free(declaration.value);
                            if (self.observe) declaration.source = self.declarationSource(start);
                            try declarations.append(self.allocator, declaration);
                            continue;
                        }
                        self.restoreStream(mark);
                    }
                    if (try self.consumeQualified(true, true)) |parsed| {
                        var rule = parsed;
                        errdefer rule.deinit(self.allocator);
                        // A complete qualified block is a boundary even
                        // if the selector parser later reports it invalid.
                        try self.flushDeclarations(&declarations, &children, &first, style);
                        try children.append(self.allocator, rule);
                    }
                },
            }
        }
        return .{ .declarations = first, .children = try children.toOwnedSlice(self.allocator) };
    }

    fn flushDeclarations(self: *Parser, declarations: *std.ArrayList(Declaration), children: *std.ArrayList(Rule), first: *[]Declaration, style: bool) Allocator.Error!void {
        if (declarations.items.len == 0) return;
        const owned = try declarations.toOwnedSlice(self.allocator);
        errdefer freeDeclarations(self.allocator, owned);
        // 5.5.3: only the first run becomes a style rule's own declarations.
        if (style and children.items.len == 0 and first.len == 0) {
            first.* = owned;
        } else try children.append(self.allocator, .{
            .kind = .declarations,
            .name = &.{},
            .prelude = &.{},
            .declarations = owned,
            .has_block = false,
            // Blink's ObserveNestedDeclarations: the run's body is its
            // first declaration's start to its last's end, its header
            // empty at that start.
            .source = if (self.observe) .{
                .header = .{ .start = owned[0].source.start, .end = owned[0].source.start },
                .body = .{ .start = owned[0].source.start, .end = owned[owned.len - 1].source.end },
            } else .{},
        });
    }

    fn consumeQualifiedRule(self: *Parser) Allocator.Error!?Rule {
        return self.consumeQualified(false, false);
    }

    /// CSS Syntax 3 section 5.5.3, including the custom-property ambiguity
    /// exclusion. A stop token or enclosing brace stays for the block loop.
    fn consumeQualified(self: *Parser, nested: bool, stop_at_semicolon: bool) Allocator.Error!?Rule {
        var prelude: Serializer = .{ .allocator = self.allocator };
        defer prelude.deinit();
        self.deepest = 0;
        const header_start = if (self.observe) self.offsetOf(self.peek()) else 0;
        var selectors: SelectorRanges = .{};
        defer selectors.list.deinit(self.allocator);
        while (true) {
            const token = self.peek();
            switch (token.token_type) {
                .eof => return null,
                .semicolon => if (stop_at_semicolon) return null else try prelude.token(self.next()),
                .right_brace => if (nested) return null else try prelude.token(self.next()),
                .left_brace => {
                    if (try customPropertyPrelude(self.allocator, prelude.out.items)) {
                        if (nested) {
                            try self.consumeBadDeclaration(true);
                        } else {
                            _ = self.next();
                            try self.skipBlock(.right_brace);
                        }
                        return null;
                    }
                    _ = self.next();
                    // A selector whose blocks pass `max_nested_blocks` with
                    // the rule blocks around it is invalid: the rule is
                    // dropped with its block. A rule whose own block would
                    // pass it is dropped, and its block's contents are the
                    // enclosing block's (Firefox 159).
                    if (self.depth + self.deepest > max_nested_blocks) {
                        try self.skipBlock(.right_brace);
                        return null;
                    }
                    if (!self.enterBlock()) return null;
                    defer self.depth -= 1;
                    const brace = if (self.observe) self.offsetOf(token) else 0;
                    const contents = try self.consumeBlockContents(true);
                    errdefer freeDeclarations(self.allocator, contents.declarations);
                    errdefer freeRules(self.allocator, contents.children);
                    var source: RuleSource = .{};
                    if (self.observe) {
                        source.header = .{ .start = header_start, .end = self.trimBack(header_start, brace) };
                        source.body = .{ .start = brace + 1, .end = self.blockEnd() };
                        try selectors.close(self.allocator);
                        source.selectors = try selectors.list.toOwnedSlice(self.allocator);
                    }
                    errdefer self.allocator.free(source.selectors);
                    const text = try prelude.finish();
                    return .{
                        .kind = .qualified,
                        .name = &.{},
                        .prelude = text,
                        .declarations = contents.declarations,
                        .children = contents.children,
                        .has_block = true,
                        .source = source,
                    };
                },
                else => {
                    // Blink's ObserveSelector: each top-level selector of
                    // the list, from its first token to its last.
                    if (self.observe) switch (token.token_type) {
                        .comma => try selectors.close(self.allocator),
                        .whitespace => {},
                        else => if (selectors.start == null) {
                            selectors.start = self.offsetOf(token);
                        },
                    };
                    try self.consumeComponentValue(&prelude);
                    if (self.observe and token.token_type != .whitespace and token.token_type != .comma) selectors.end = self.consumedEnd();
                },
            }
        }
    }

    /// Syntax 5.5.6's "consume the remnants of a bad declaration", given
    /// `nested`. A bad custom declaration consumes its entire value; a brace
    /// in it cannot reveal a new rule. Not nested, a `}` is discarded.
    fn consumeBadDeclaration(self: *Parser, nested: bool) Allocator.Error!void {
        var sink = Serializer{ .allocator = self.allocator, .discard = true };
        while (true) switch (self.peek().token_type) {
            .eof => return,
            .right_brace => if (nested) return else {
                _ = self.next();
            },
            .semicolon => {
                _ = self.next();
                return;
            },
            else => try self.consumeComponentValue(&sink),
        };
    }

    /// "Consume a block's contents", as far as its declarations: the block
    /// is consumed to its closing `}` (or EOF). A nested rule or at-rule is
    /// consumed and dropped.
    fn consumeDeclarationList(self: *Parser) Allocator.Error![]Declaration {
        var declarations: std.ArrayList(Declaration) = .empty;
        errdefer {
            for (declarations.items) |d| {
                self.allocator.free(d.name);
                self.allocator.free(d.value);
            }
            declarations.deinit(self.allocator);
        }
        while (true) {
            const token = self.peek();
            switch (token.token_type) {
                .whitespace, .semicolon => _ = self.next(),
                .eof => break,
                .right_brace => {
                    _ = self.next();
                    break;
                },
                .at_keyword => {
                    // A nested at-rule: consumed, and not kept.
                    var rule = try self.consumeNestedAtRule();
                    rule.deinit(self.allocator);
                },
                else => {
                    // "Mark the token stream. Consume a declaration. If
                    // anything was returned, append it. Otherwise, restore
                    // the token stream" and consume a nested qualified rule
                    // with `;` as its stop token - dropped here.
                    if (token.token_type == .ident) {
                        const mark = self.markStream();
                        const start = if (self.observe) self.offsetOf(token) else 0;
                        if (try self.consumeDeclaration()) |parsed| {
                            var declaration = parsed;
                            errdefer self.allocator.free(declaration.name);
                            errdefer self.allocator.free(declaration.value);
                            if (self.observe) declaration.source = self.declarationSource(start);
                            try declarations.append(self.allocator, declaration);
                            continue;
                        }
                        self.restoreStream(mark);
                    }
                    try self.skipNestedQualifiedRule();
                },
            }
        }
        return declarations.toOwnedSlice(self.allocator);
    }

    /// Syntax 5.4.5 step 3, "parse a list of declarations": at the top level,
    /// whitespace and `;` discarded, an at-rule consumed and discarded, and
    /// anything else "consume a declaration" with `nested` false - so what is
    /// not one (a rule, a stray `}`) is consumed as the remnants of a bad
    /// declaration, to the next `;`.
    fn consumeListOfDeclarations(self: *Parser) Allocator.Error![]Declaration {
        var declarations: std.ArrayList(Declaration) = .empty;
        errdefer {
            for (declarations.items) |d| {
                self.allocator.free(d.name);
                self.allocator.free(d.value);
            }
            declarations.deinit(self.allocator);
        }
        while (true) {
            switch (self.peek().token_type) {
                .eof => break,
                .whitespace, .semicolon => _ = self.next(),
                .at_keyword => try self.skipAtRule(),
                // 5.5.6 step 1: not an <ident-token>, the remnants.
                .ident => {
                    const start = if (self.observe) self.offsetOf(self.peek()) else 0;
                    if (try self.consumeDeclaration()) |parsed| {
                        var declaration = parsed;
                        errdefer self.allocator.free(declaration.name);
                        errdefer self.allocator.free(declaration.value);
                        if (self.observe) declaration.source = self.declarationSource(start);
                        try declarations.append(self.allocator, declaration);
                    }
                },
                else => try self.consumeBadDeclaration(false),
            }
        }
        return declarations.toOwnedSlice(self.allocator);
    }

    /// Syntax 5.5.2 "consume an at-rule" with `nested` false, its result
    /// discarded (5.4.5): it ends after a `;`, at EOF, or after its {}-block;
    /// a `}` is one more token of its prelude.
    fn skipAtRule(self: *Parser) Allocator.Error!void {
        _ = self.next();
        var sink: Serializer = .{ .allocator = self.allocator, .discard = true };
        while (true) switch (self.peek().token_type) {
            .eof => return,
            .semicolon => {
                _ = self.next();
                return;
            },
            .left_brace => {
                _ = self.next();
                return self.skipBlock(.right_brace);
            },
            else => try self.consumeComponentValue(&sink),
        };
    }

    const Mark = struct { tokens: Tokenizer, peeked: ?Token };

    fn markStream(self: *const Parser) Mark {
        return .{ .tokens = self.tokens, .peeked = self.peeked };
    }

    fn restoreStream(self: *Parser, mark: Mark) void {
        self.tokens = mark.tokens;
        self.peeked = mark.peeked;
    }

    /// "Consume a declaration" (nested): its component values up to a `;`
    /// (consumed), the block's `}` or EOF (left). Null - nothing - when they
    /// are no declaration.
    fn consumeDeclaration(self: *Parser) Allocator.Error!?Declaration {
        // Syntax 3 §5.5.6 steps 1–3. A nested caller restores its mark on
        // failure, so a missing colon needs no scan of the remaining block;
        // a declaration list's top level consumes the remnants (badDeclaration).
        const name_token = self.next();
        while (self.peek().token_type == .whitespace) _ = self.next();
        if (self.peek().token_type != .colon) return self.badDeclaration();
        var list: std.ArrayList(Token) = .empty;
        defer list.deinit(self.allocator);
        try list.appendSlice(self.allocator, &.{ name_token, self.next() });

        const decoded_name: ?[]u8 = if (std.mem.indexOfScalar(u8, name_token.value, '\\') != null)
            try tokenizer.decode(self.allocator, name_token.value)
        else
            null;
        defer if (decoded_name) |decoded| self.allocator.free(decoded);
        const name = if (decoded_name) |value| @as([]const u8, value) else name_token.value;
        const unrestricted = std.mem.startsWith(u8, name, "--") or
            (self.property_descriptors and std.ascii.eqlIgnoreCase(name, "initial-value"));
        var block = false;
        var other = false;
        var suffix: enum { none, bang, important } = .none;
        const source_end = while (true) {
            const t = self.peek();
            // §5.5.7: nested, a `}` ends the value; at a declaration list's
            // top level it is one more token of it.
            if (t.token_type == .right_brace and !self.top_level_declarations) break self.tokens.pos - t.value.len;
            switch (t.token_type) {
                .eof => break self.tokens.input.len,
                .semicolon => {
                    _ = self.next();
                    break self.tokens.pos - t.value.len;
                },
                else => {
                    // §5.5.6 step 8, with §5.5.5's early-exit advice:
                    // a non-custom value cannot put other values beside
                    // a {}-block. Only a trailing !important can follow it.
                    // collectComponentValue consumes each whole block.
                    if (!unrestricted) switch (t.token_type) {
                        .whitespace => {},
                        .left_brace => {
                            if (other or suffix != .none) return self.badDeclaration();
                            block = true;
                        },
                        .right_bracket, .right_paren => {
                            // Preserve declarationFrom's treatment of
                            // unmatched closers; they do end !important.
                            if (suffix != .none) return self.badDeclaration();
                        },
                        else => if (!block) {
                            other = true;
                        } else switch (suffix) {
                            .none => {
                                if (t.token_type != .delim or !std.mem.eql(u8, t.value, "!")) return self.badDeclaration();
                                suffix = .bang;
                            },
                            .bang => {
                                if (t.token_type != .ident or !tokenizer.nameEql(t.value, "important")) return self.badDeclaration();
                                suffix = .important;
                            },
                            .important => return self.badDeclaration(),
                        },
                    };
                    try self.collectComponentValue(&list);
                },
            }
        };
        return self.declarationFrom(list.items, source_end);
    }

    /// §5.5.6's "consume the remnants of a bad declaration ... and return
    /// nothing": a nested caller restores its mark instead, so only a
    /// declaration list's top level consumes them.
    fn badDeclaration(self: *Parser) Allocator.Error!?Declaration {
        if (self.top_level_declarations) try self.consumeBadDeclaration(false);
        return null;
    }

    /// A nested "consume a qualified rule" with `;` as its stop token,
    /// consumed and dropped: it ends at the stop token, at the enclosing
    /// block's `}` (left), at EOF, or after its own {}-block.
    fn skipNestedQualifiedRule(self: *Parser) Allocator.Error!void {
        var sink: Serializer = .{ .allocator = self.allocator, .discard = true };
        while (true) {
            const t = self.peek();
            switch (t.token_type) {
                .eof, .right_brace => return,
                .semicolon => {
                    _ = self.next();
                    return;
                },
                .left_brace => {
                    _ = self.next();
                    try self.skipBlock(.right_brace);
                    return;
                },
                else => try self.consumeComponentValue(&sink),
            }
        }
    }

    /// A nested "consume an at-rule": ends at `;`, at a {}-block, or at the
    /// enclosing block's `}` (left for the caller).
    fn consumeNestedAtRule(self: *Parser) Allocator.Error!Rule {
        const keyword = self.next();
        const name = try tokenizer.decode(self.allocator, keyword.value);
        errdefer self.allocator.free(name);
        var prelude: Serializer = .{ .allocator = self.allocator };
        errdefer prelude.deinit();
        while (true) {
            const token = self.peek();
            switch (token.token_type) {
                .semicolon => {
                    _ = self.next();
                    break;
                },
                .eof, .right_brace => break,
                .left_brace => {
                    _ = self.next();
                    try self.skipBlock(.right_brace);
                    break;
                },
                else => try self.consumeComponentValue(&prelude),
            }
        }
        return .{ .kind = .at_rule, .name = name, .prelude = try prelude.finish(), .declarations = &.{}, .has_block = false };
    }

    /// "Consume a declaration" from its component values: an ident, then
    /// optional whitespace, then a colon - or nothing. The value is the rest,
    /// its trailing `!important` taken off, whitespace trimmed. A value that
    /// holds a top-level {}-block beside anything else is no declaration,
    /// unless it is custom or an @property initial-value descriptor.
    fn declarationFrom(self: *Parser, list: []const Token, source_end: usize) Allocator.Error!?Declaration {
        if (list.len == 0 or list[0].token_type != .ident) return null;
        const raw_name = list[0].value;
        var i: usize = 1;
        while (i < list.len and list[i].token_type == .whitespace) i += 1;
        if (i >= list.len or list[i].token_type != .colon) return null;
        i += 1;

        // The last two non-whitespace tokens "!" and "important" (ASCII
        // case-insensitive) make it important, and leave the value.
        var end = list.len;
        var important = false;
        if (lastNonWhitespace(list[i..end])) |last| {
            const last_index = i + last;
            if (list[last_index].token_type == .ident and tokenizer.nameEql(list[last_index].value, "important")) {
                if (lastNonWhitespace(list[i..last_index])) |bang| {
                    const bang_index = i + bang;
                    if (list[bang_index].token_type == .delim and std.mem.eql(u8, list[bang_index].value, "!")) {
                        important = true;
                        end = bang_index;
                    }
                }
            }
        }

        const name = try tokenizer.decode(self.allocator, raw_name);
        errdefer self.allocator.free(name);
        const custom = std.mem.startsWith(u8, name, "--");
        // Properties and Values §3: initial-value accepts declaration values.
        // All three browsers exempt this descriptor from Syntax §5.5.6's
        // block-beside-other-tokens restriction (probe 1025l, Q16).
        const property_initial = self.property_descriptors and std.ascii.eqlIgnoreCase(name, "initial-value");
        if (!custom) {
            if (!self.font_feature_names) _ = std.ascii.lowerString(name, name);
            if (!property_initial and holdsBlockBesideOthers(list[i..end])) {
                self.allocator.free(name);
                return null;
            }
        }
        const raw_descriptor = property_initial or std.mem.eql(u8, name, "unicode-range");
        // CSS Syntax 3 "consume a declaration": a custom property's value is
        // its original text, and css-variables-1 §4.1 serializes it "exactly
        // as specified by the author". Values 5 Appendix A: a value with an
        // arbitrary substitution function is a pending-substitution value,
        // which every browser writes back as its source (css-variables
        // variable-cssText.html target11). The segment runs from the first to
        // the last token; `!important` and the whitespace and comments at
        // either end are not in it. Whether a value substitutes is found in
        // the serializing loop itself (one test per function token), so an
        // ordinary value pays no extra pass.
        var substitutes = false;
        if (!custom and !raw_descriptor) {
            var value: Serializer = .{ .allocator = self.allocator };
            errdefer value.deinit();
            for (list[i..end]) |token| {
                if (token.token_type == .function and !substitutes and substitution.functionId(token.value) != null) substitutes = true;
                try value.token(token);
            }
            if (!substitutes) return .{ .name = name, .value = try value.finish(), .important = important };
            value.deinit();
        }
        const input = self.tokens.input;
        const start = @intFromPtr(list[i - 1].value.ptr) - @intFromPtr(input.ptr) + 1;
        const stop = if (important)
            @intFromPtr(list[end].value.ptr) - @intFromPtr(input.ptr)
        else
            source_end;
        // Syntax §5.5.6's unicode-range consumer re-tokenizes original text
        // in §4.3.14's mode (row117 Q103); generic serialization would turn
        // U+41 into U/**/+41. Properties and Values §6.1's initialValue also
        // keeps its source spelling, for typed and universal syntax (probe
        // 1025m, Q17). These descriptors keep comments and trim only ASCII
        // whitespace; custom/substitution values retain their token trimming.
        const source = if (raw_descriptor)
            std.mem.trim(u8, input[start..stop], " \t\n\r\x0c")
        else
            substitution.originalText(input[start..stop]);
        // A value cut off by the end of its input reads as its tokens there.
        const at_eof = @intFromPtr(source.ptr) + source.len == @intFromPtr(input.ptr) + input.len;
        // In a declaration list a pending value keeps its authored text
        // (probe 1026b, parseDeclarationList); anything else closes, except
        // a raw descriptor, which keeps its source.
        const keep_authored = !self.close_at_eof and substitution.mentionsFunction(source);
        if (!raw_descriptor and at_eof and !keep_authored) return .{ .name = name, .value = try substitution.closeAtEof(self.allocator, source), .important = important };
        return .{ .name = name, .value = try self.allocator.dupe(u8, source), .important = important };
    }

    /// "Consume a component value" into `out`: a token, or a whole block (a
    /// function's arguments are the ()-block after its name).
    fn consumeComponentValue(self: *Parser, out: *Serializer) Allocator.Error!void {
        const token = self.next();
        try out.token(token);
        const close = blockCloser(token.token_type) orelse return;
        try self.consumeBlockRest(close, out, null);
    }

    /// As consumeComponentValue, collecting the tokens instead.
    fn collectComponentValue(self: *Parser, list: *std.ArrayList(Token)) Allocator.Error!void {
        const token = self.next();
        try list.append(self.allocator, token);
        const close = blockCloser(token.token_type) orelse return;
        try self.consumeBlockRest(close, null, list);
    }

    /// CSS Syntax 3 5.5.9 "consume a simple block" after its opening token,
    /// through `close` or EOF, its nested blocks included, into `out` or
    /// `list`. Iterative over an explicit stack of the closing tokens still
    /// expected, never one native frame per nesting level: a style attribute
    /// of 60,000 unclosed "(" (WPT css-syntax/crashtests/unclosed-open-
    /// brackets.html, crbug 41343497) overflowed the stack. Blink tokenizes
    /// blocks against CSSTokenizer's block_stack_ and skips them with a
    /// nesting count (CSSParserTokenStream::SkipUntilPeekedTypeIs); Gecko's
    /// cssparser skips with an explicit stack (Parser::
    /// consume_until_end_of_block). As in both, a closing token of another
    /// kind inside a block is an ordinary token; only the expected one ends
    /// it.
    fn consumeBlockRest(self: *Parser, close: TokenType, out: ?*Serializer, list: ?*std.ArrayList(Token)) Allocator.Error!void {
        var expected: CloserStack = .{};
        defer expected.deinit(self.allocator);
        try expected.push(self.allocator, close);
        self.deepest = @max(self.deepest, 1);
        while (true) {
            const inner = self.peek();
            if (inner.token_type == .eof) return;
            const token = self.next();
            if (out) |o| try o.token(token);
            if (list) |l| try l.append(self.allocator, token);
            if (token.token_type == expected.top()) {
                expected.pop();
                if (expected.len() == 0) return;
            } else if (blockCloser(token.token_type)) |nested| {
                try expected.push(self.allocator, nested);
                self.deepest = @max(self.deepest, expected.len());
            }
        }
    }

    /// Consume the rest of a block whose opening token has been consumed,
    /// through its closing token.
    fn skipBlock(self: *Parser, close: TokenType) Allocator.Error!void {
        var sink: Serializer = .{ .allocator = self.allocator, .discard = true };
        try self.consumeBlockRest(close, &sink, null);
    }
};

/// The closing token of a simple block `opener` opens; null for any other
/// token. (A function's "(" is the token after its name.)
fn blockCloser(opener: TokenType) ?TokenType {
    return switch (opener) {
        .left_brace => .right_brace,
        .left_bracket => .right_bracket,
        .left_paren => .right_paren,
        else => null,
    };
}

/// The closing tokens a run of nested simple blocks still expects, innermost
/// last: the first 64 inline, deeper levels on the heap.
const CloserStack = struct {
    inline_items: [64]TokenType = undefined,
    inline_len: usize = 0,
    heap: std.ArrayList(TokenType) = .empty,

    fn push(self: *CloserStack, allocator: Allocator, closer: TokenType) Allocator.Error!void {
        if (self.inline_len < self.inline_items.len) {
            self.inline_items[self.inline_len] = closer;
            self.inline_len += 1;
        } else try self.heap.append(allocator, closer);
    }
    fn top(self: *const CloserStack) TokenType {
        if (self.heap.items.len > 0) return self.heap.items[self.heap.items.len - 1];
        return self.inline_items[self.inline_len - 1];
    }
    fn pop(self: *CloserStack) void {
        if (self.heap.items.len > 0) {
            _ = self.heap.pop();
        } else self.inline_len -= 1;
    }
    fn len(self: *const CloserStack) usize {
        return self.inline_len + self.heap.items.len;
    }
    fn deinit(self: *CloserStack, allocator: Allocator) void {
        self.heap.deinit(allocator);
    }
};

/// First two non-whitespace components: a custom-property ident and ':'?
fn customPropertyPrelude(a: Allocator, text: []const u8) Allocator.Error!bool {
    var tokens = Tokenizer.init(text);
    var first = tokens.next();
    while (first.token_type == .whitespace) first = tokens.next();
    if (first.token_type != .ident) return false;
    // Most type selectors cannot start '--'; don't allocate to decode them.
    if (!std.mem.startsWith(u8, first.value, "--") and std.mem.indexOfScalar(u8, first.value, '\\') == null) return false;
    var second = tokens.next();
    while (second.token_type == .whitespace) second = tokens.next();
    if (second.token_type != .colon) return false;
    const name = try tokenizer.decode(a, first.value);
    defer a.free(name);
    return std.mem.startsWith(u8, name, "--");
}

/// Whether a value's top-level component values hold a {}-block and any
/// other non-whitespace value.
fn holdsBlockBesideOthers(list: []const Token) bool {
    var depth: usize = 0;
    var block = false;
    var other = false;
    for (list) |t| {
        switch (t.token_type) {
            .left_brace, .left_bracket, .left_paren => {
                if (depth == 0) {
                    if (t.token_type == .left_brace) block = true else other = true;
                }
                depth += 1;
            },
            .right_brace, .right_bracket, .right_paren => depth -|= 1,
            .whitespace => {},
            else => if (depth == 0) {
                other = true;
            },
        }
    }
    return block and other;
}

fn lastNonWhitespace(list: []const Token) ?usize {
    var k = list.len;
    while (k > 0) {
        k -= 1;
        if (list[k].token_type != .whitespace) return k;
    }
    return null;
}

fn freeRules(allocator: Allocator, rules: []Rule) void {
    for (rules) |*rule| rule.deinit(allocator);
    allocator.free(rules);
}

fn freeDeclarations(allocator: Allocator, declarations: []Declaration) void {
    for (declarations) |d| {
        allocator.free(d.name);
        allocator.free(d.value);
    }
    allocator.free(declarations);
}

/// CSS Syntax 3 section 3.3 and CSSOM component serialization: filter
/// Unicode input through tokenization, preserving distinct token boundaries
/// and invalid tokens. The returned text is owned by the caller.
pub fn serializeComponentValues(allocator: Allocator, text: []const u8) Allocator.Error![]u8 {
    var stream = Tokenizer.init(text);
    var serializer = Serializer{ .allocator = allocator };
    defer serializer.deinit();
    while (true) {
        const token = stream.next();
        if (token.token_type == .eof) break;
        try serializer.token(token);
    }
    return serializer.finish();
}

/// Component values as text: each token serialized, a run of whitespace
/// (and the comments in it) one space, none at either end.
const Serializer = struct {
    allocator: Allocator,
    out: std.ArrayList(u8) = .empty,
    pending_space: bool = false,
    discard: bool = false,
    previous: Boundary = .none,

    // CSS Syntax 3 section 9's consecutive-token table. A class stores
    // only the previous token's row, without retaining its borrowed bytes.
    const Boundary = enum { none, ident, name, number, at, sign, slash };

    fn boundary(t: Token) Boundary {
        return switch (t.token_type) {
            .ident => .ident,
            .at_keyword, .hash, .dimension => .name,
            .number => .number,
            .delim => if (t.value.len == 1) switch (t.value[0]) {
                '#', '-' => .name,
                '@' => .at,
                '.', '+' => .sign,
                '/' => .slash,
                else => .none,
            } else .none,
            else => .none,
        };
    }

    fn needsSeparator(before: Boundary, after: Token) bool {
        if (before == .none) return false;
        return switch (after.token_type) {
            .ident, .function, .url, .bad_url, .cdc => before == .ident or before == .name or before == .number or before == .at,
            .number, .percentage, .dimension => before == .ident or before == .name or before == .number or before == .sign,
            .left_paren => before == .ident,
            .delim => if (after.value.len == 1) switch (after.value[0]) {
                '-' => before == .ident or before == .name or before == .at,
                '*' => before == .slash,
                '%' => before == .number,
                else => false,
            } else false,
            else => false,
        };
    }

    fn deinit(self: *Serializer) void {
        self.out.deinit(self.allocator);
    }

    fn finish(self: *Serializer) Allocator.Error![]u8 {
        return self.out.toOwnedSlice(self.allocator);
    }

    fn token(self: *Serializer, t: Token) Allocator.Error!void {
        if (self.discard) return;
        if (t.token_type == .whitespace) {
            self.pending_space = self.out.items.len > 0;
            self.previous = .none;
            return;
        }
        if (self.pending_space) {
            try self.out.append(self.allocator, ' ');
            self.pending_space = false;
        } else if (needsSeparator(self.previous, t)) {
            // The tokenizer discards comments. Reinsert a separator when
            // joining tokens would change their grammar (e.g. +/**/1).
            try self.out.appendSlice(self.allocator, "/**/");
        }
        self.previous = boundary(t);
        const a = self.allocator;
        switch (t.token_type) {
            .ident, .function => try self.identifier(t.value),
            .at_keyword => {
                try self.out.append(a, '@');
                try self.identifier(t.value);
            },
            .hash => {
                // CSS Syntax 3 §4.3.1: a hash token's type flag is "id" only
                // when its name would start an ident sequence. Serialized as
                // an identifier, an "unrestricted" name's leading digit
                // became an escape ("#1" -> "#\31 ") that reparses as an "id"
                // hash, so the selector `#1` (no <id-selector>, Selectors 4
                // §6.7) held as a valid one
                // (css/css-syntax/ident-three-code-points.html: Chrome,
                // Firefox and Safari pass all eight subtests on wpt.fyi
                // 2358bd4835). Each round trips with its own type.
                try self.out.append(a, '#');
                try self.name(t.value[1..], t.is_id);
            },
            .string => try self.string(t.stringContents()),
            .bad_string => {
                // Syntax 3 section 4.3.5: the newline is reconsumed and
                // omitted from the token span. Keep it here so another
                // tokenizer cannot turn this token into a valid string.
                try self.out.appendSlice(a, t.value);
                try self.out.append(a, '\n');
            },
            .url => {
                try self.out.appendSlice(a, "url(");
                try self.string(t.value);
                try self.out.append(a, ')');
            },
            // Section 4.3.6: a malformed URL is not an empty valid URL.
            .bad_url => try self.out.appendSlice(a, t.value),
            .cdo => try self.out.appendSlice(a, "<!--"),
            .cdc => try self.out.appendSlice(a, "-->"),
            .colon => try self.out.append(a, ':'),
            .semicolon => try self.out.append(a, ';'),
            .comma => try self.out.append(a, ','),
            .left_bracket => try self.out.append(a, '['),
            .right_bracket => try self.out.append(a, ']'),
            .left_paren => try self.out.append(a, '('),
            .right_paren => try self.out.append(a, ')'),
            .left_brace => try self.out.append(a, '{'),
            .right_brace => try self.out.append(a, '}'),
            // Numbers, percentages, dimensions and delims as written.
            .number, .percentage, .dimension, .delim => try self.out.appendSlice(a, t.value),
            .whitespace, .eof => {},
        }
    }

    /// CSSOM "serialize an identifier" of the name `raw` (escapes as
    /// written, decoded first).
    fn identifier(self: *Serializer, raw: []const u8) Allocator.Error!void {
        return self.name(raw, true);
    }

    /// The code points of `raw` (escapes as written, decoded first), escaped
    /// so that they retokenize as the same name. `ident_start`: they start
    /// an ident sequence, so a leading digit (or "-" and a digit, or a lone
    /// "-") is escaped as CSSOM "serialize an identifier" escapes it; an
    /// "unrestricted" hash's name keeps those code points as they are.
    fn name(self: *Serializer, raw: []const u8, ident_start: bool) Allocator.Error!void {
        const a = self.allocator;
        const decoded = try tokenizer.decode(a, raw);
        defer a.free(decoded);
        const view = std.unicode.Utf8View.init(decoded) catch {
            try self.out.appendSlice(a, decoded);
            return;
        };
        var it = view.iterator();
        var index: usize = 0;
        var first: u21 = 0;
        while (it.nextCodepoint()) |c| : (index += 1) {
            if (index == 0) first = c;
            if (c == 0) {
                try self.out.appendSlice(a, "\u{FFFD}");
            } else if ((c >= 0x1 and c <= 0x1F) or c == 0x7F or
                (ident_start and index == 0 and c >= '0' and c <= '9') or
                (ident_start and index == 1 and c >= '0' and c <= '9' and first == '-'))
            {
                try self.out.print(a, "\\{x} ", .{c});
            } else if (ident_start and index == 0 and c == '-' and decoded.len == 1) {
                try self.out.appendSlice(a, "\\-");
            } else if (c >= 0x80 or c == '-' or c == '_' or std.ascii.isAlphanumeric(@intCast(c))) {
                try appendCodepoint(&self.out, a, c);
            } else {
                try self.out.append(a, '\\');
                try appendCodepoint(&self.out, a, c);
            }
        }
    }

    /// CSSOM "serialize a string" of `raw` (escapes as written, decoded
    /// first): double quotes, with `"` and `\` escaped.
    fn string(self: *Serializer, raw: []const u8) Allocator.Error!void {
        const a = self.allocator;
        const text = try tokenizer.decode(a, raw);
        defer a.free(text);
        try self.out.append(a, '"');
        const view = std.unicode.Utf8View.init(text) catch {
            try self.out.appendSlice(a, text);
            try self.out.append(a, '"');
            return;
        };
        var it = view.iterator();
        while (it.nextCodepoint()) |c| {
            if (c == 0) {
                try self.out.appendSlice(a, "\u{FFFD}");
            } else if ((c >= 0x1 and c <= 0x1F) or c == 0x7F) {
                try self.out.print(a, "\\{x} ", .{c});
            } else if (c == '"' or c == '\\') {
                try self.out.append(a, '\\');
                try self.out.append(a, @intCast(c));
            } else {
                try appendCodepoint(&self.out, a, c);
            }
        }
        try self.out.append(a, '"');
    }
};

fn appendCodepoint(out: *std.ArrayList(u8), allocator: Allocator, c: u21) Allocator.Error!void {
    var buffer: [4]u8 = undefined;
    const len = std.unicode.utf8Encode(c, &buffer) catch {
        try out.appendSlice(allocator, "\u{FFFD}");
        return;
    };
    try out.appendSlice(allocator, buffer[0..len]);
}

/// Encoding "UTF-8 decode" of `bytes`, to UTF-8: a leading BOM removed, and
/// every invalid sequence U+FFFD, as the Encoding Standard's UTF-8 decoder
/// replaces them (one per maximal subpart). Owned by the caller.
///
/// Spec: https://encoding.spec.whatwg.org/#utf-8-decode
/// Spec: https://encoding.spec.whatwg.org/#utf-8-decoder
pub fn decodeUtf8(allocator: Allocator, bytes: []const u8) Allocator.Error![]u8 {
    var input = bytes;
    if (std.mem.startsWith(u8, input, "\xEF\xBB\xBF")) input = input[3..];
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.ensureTotalCapacity(allocator, input.len);
    var needed: u8 = 0;
    var seen: u8 = 0;
    var code_point: u21 = 0;
    var lower: u8 = 0x80;
    var upper: u8 = 0xBF;
    var i: usize = 0;
    while (i < input.len) {
        const byte = input[i];
        if (needed == 0) {
            i += 1;
            switch (byte) {
                0x00...0x7F => try out.append(allocator, byte),
                0xC2...0xDF => {
                    needed = 1;
                    code_point = byte & 0x1F;
                },
                0xE0...0xEF => {
                    if (byte == 0xE0) lower = 0xA0;
                    if (byte == 0xED) upper = 0x9F;
                    needed = 2;
                    code_point = byte & 0xF;
                },
                0xF0...0xF4 => {
                    if (byte == 0xF0) lower = 0x90;
                    if (byte == 0xF4) upper = 0x8F;
                    needed = 3;
                    code_point = byte & 0x7;
                },
                else => try out.appendSlice(allocator, "\u{FFFD}"),
            }
            continue;
        }
        if (byte < lower or byte > upper) {
            // An invalid continuation: U+FFFD, and the byte is read again.
            needed = 0;
            seen = 0;
            code_point = 0;
            lower = 0x80;
            upper = 0xBF;
            try out.appendSlice(allocator, "\u{FFFD}");
            continue;
        }
        i += 1;
        lower = 0x80;
        upper = 0xBF;
        code_point = (code_point << 6) | (byte & 0x3F);
        seen += 1;
        if (seen != needed) continue;
        try appendCodepoint(&out, allocator, code_point);
        needed = 0;
        seen = 0;
        code_point = 0;
    }
    // EOF with a sequence unfinished.
    if (needed != 0) try out.appendSlice(allocator, "\u{FFFD}");
    return out.toOwnedSlice(allocator);
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "parseStyleSheetContents: style rules, their selectors and declarations" {
    var rules = try parseStyleSheetContents(testing.allocator,
        \\/* a comment */ div  >  p.x , #id{ color : red ; content: 'a"b' !IMPORTANT; }
        \\#test { background-color: #FF0000 }
    );
    defer rules.deinit();
    try testing.expectEqual(@as(usize, 2), rules.items.len);
    const first = rules.items[0];
    try testing.expectEqual(Rule.Kind.qualified, first.kind);
    try testing.expectEqualStrings("div > p.x , #id", first.prelude);
    try testing.expectEqual(@as(usize, 2), first.declarations.len);
    try testing.expectEqualStrings("color", first.declarations[0].name);
    try testing.expectEqualStrings("red", first.declarations[0].value);
    try testing.expect(!first.declarations[0].important);
    try testing.expectEqualStrings("content", first.declarations[1].name);
    try testing.expectEqualStrings("\"a\\\"b\"", first.declarations[1].value);
    try testing.expect(first.declarations[1].important);
    try testing.expectEqualStrings("#test", rules.items[1].prelude);
    try testing.expectEqualStrings("background-color", rules.items[1].declarations[0].name);
    try testing.expectEqualStrings("#FF0000", rules.items[1].declarations[0].value);
}

test "parseStyleSheetContents: at-rules, a stray } in a prelude, and EOF" {
    var rules = try parseStyleSheetContents(testing.allocator,
        \\@import "a.css";
        \\@MEDIA screen { p { color: red } }
        \\#test4 } {
        \\    background-color: #FF0000;
        \\}
        \\#test4b { background-color: #00FF00; }
        \\p { color: blue
    );
    defer rules.deinit();
    // The rule EOF cuts off inside its block is kept: its block ends at EOF.
    try testing.expectEqual(@as(usize, 5), rules.items.len);
    try testing.expectEqual(Rule.Kind.at_rule, rules.items[0].kind);
    try testing.expectEqualStrings("import", rules.items[0].name);
    try testing.expectEqualStrings("\"a.css\"", rules.items[0].prelude);
    try testing.expect(!rules.items[0].has_block);
    try testing.expectEqualStrings("media", rules.items[1].name);
    try testing.expect(rules.items[1].has_block);
    // At the top level a } is part of the prelude, which no selector parses.
    try testing.expectEqualStrings("#test4 }", rules.items[2].prelude);
    try testing.expectEqualStrings("#test4b", rules.items[3].prelude);
    try testing.expectEqualStrings("p", rules.items[4].prelude);
    try testing.expectEqualStrings("blue", rules.items[4].declarations[0].value);
}

test "parseStyleSheetContents: a prelude EOF cuts off is no rule" {
    var rules = try parseStyleSheetContents(testing.allocator, "p { color: red } div");
    defer rules.deinit();
    try testing.expectEqual(@as(usize, 1), rules.items.len);
}

test "parseStyleSheetContents: nested blocks and functions stay in their value" {
    var rules = try parseStyleSheetContents(testing.allocator, "a{background:url( x.png ) , rgb(1, 2,3);grid-area:[a] / b;--Custom:{ x ; y }}");
    defer rules.deinit();
    const d = rules.items[0].declarations;
    try testing.expectEqual(@as(usize, 3), d.len);
    try testing.expectEqualStrings("url(\"x.png\") , rgb(1, 2,3)", d[0].value);
    try testing.expectEqualStrings("[a] / b", d[1].value);
    try testing.expectEqualStrings("--Custom", d[2].name);
    try testing.expectEqualStrings("{ x ; y }", d[2].value);
}

test "parseStyleSheetContents: malformed declarations drop, nested rules and later declaration runs remain" {
    var rules = try parseStyleSheetContents(testing.allocator, "a { color red; & b { x: y } width: 1px }");
    defer rules.deinit();
    const parent = rules.items[0];
    // The malformed color declaration contributes no initial declaration.
    try testing.expectEqual(@as(usize, 0), parent.declarations.len);
    try testing.expectEqual(@as(usize, 2), parent.children.len);
    try testing.expectEqual(.qualified, parent.children[0].kind);
    try testing.expectEqualStrings("& b", parent.children[0].prelude);
    try testing.expectEqualStrings("declarations", @tagName(parent.children[1].kind));
    const d = parent.children[1].declarations;
    try testing.expectEqual(@as(usize, 1), d.len);
    try testing.expectEqualStrings("width", d[0].name);
    try testing.expectEqualStrings("1px", d[0].value);
}

test "Serializer: identifiers are serialized, NUL as U+FFFD" {
    var rules = try parseStyleSheetContents(testing.allocator, "\u{FFFD}\u{FFFD}\x00d\x00i\x00v\x00 \x00{}");
    defer rules.deinit();
    try testing.expectEqualStrings("\u{FFFD}\u{FFFD}\u{FFFD}d\u{FFFD}i\u{FFFD}v\u{FFFD} \u{FFFD}", rules.items[0].prelude);
}

test "decodeUtf8: BOM, invalid bytes and truncated sequences" {
    const a = testing.allocator;
    const plain = try decodeUtf8(a, "\xEF\xBB\xBFdiv \xC5\x9B");
    defer a.free(plain);
    try testing.expectEqualStrings("div \u{015B}", plain);
    const utf16 = try decodeUtf8(a, "\xFE\xFF\x00d");
    defer a.free(utf16);
    try testing.expectEqualStrings("\u{FFFD}\u{FFFD}\x00d", utf16);
    // A truncated three-byte sequence is one U+FFFD; the next byte is read
    // again.
    const cut = try decodeUtf8(a, "\xE2\x82x\xF0");
    defer a.free(cut);
    try testing.expectEqualStrings("\u{FFFD}x\u{FFFD}", cut);
    // A surrogate's encoding is not UTF-8.
    const surrogate = try decodeUtf8(a, "\xED\xA0\x80");
    defer a.free(surrogate);
    try testing.expectEqualStrings("\u{FFFD}\u{FFFD}\u{FFFD}", surrogate);
}

test "group rules keep their block's rules as children" {
    var rules = try parseStyleSheetContents(std.testing.allocator, "@media screen { a { color: red } @supports (x: y) { b { c: d } } } p { margin: 0 } @font-face { src: x }");
    defer rules.deinit();
    try std.testing.expectEqual(@as(usize, 3), rules.items.len);
    const media = rules.items[0];
    try std.testing.expectEqualStrings("media", media.name);
    try std.testing.expectEqualStrings("screen", media.prelude);
    try std.testing.expectEqual(@as(usize, 2), media.children.len);
    try std.testing.expectEqualStrings("a", media.children[0].prelude);
    try std.testing.expectEqualStrings("supports", media.children[1].name);
    try std.testing.expectEqualStrings("b", media.children[1].children[0].prelude);
    try std.testing.expectEqualStrings("p", rules.items[1].prelude);
    try std.testing.expectEqual(@as(usize, 0), rules.items[2].children.len);
}

test "a nested at-rule ends at its block's closing brace" {
    var rules = try parseStyleSheetContents(std.testing.allocator, "@layer a { @import x } q { r: s }");
    defer rules.deinit();
    try std.testing.expectEqual(@as(usize, 2), rules.items.len);
    try std.testing.expectEqual(@as(usize, 1), rules.items[0].children.len);
    try std.testing.expectEqualStrings("import", rules.items[0].children[0].name);
}

test "parseDeclarationList: a style attribute's declarations" {
    const declarations = try parseDeclarationList(std.testing.allocator, "color: red; margin-left :2px !important;; bogus; width:");
    defer freeDeclarationList(std.testing.allocator, declarations);
    try std.testing.expectEqual(@as(usize, 3), declarations.len);
    try std.testing.expectEqualStrings("margin-left", declarations[1].name);
    try std.testing.expectEqualStrings("2px", declarations[1].value);
    try std.testing.expect(declarations[1].important);
    try std.testing.expectEqualStrings("width", declarations[2].name);
}

test "parseDeclarationList: Syntax 5.4.5 - a rule or a stray } is the remnants of a bad declaration, to the next ;" {
    // CSSOM "parse a CSS declaration block" is "parse a list of declarations"
    // again (w3c/csswg-drafts 5823c7a7c3); css/cssom/style-set-cssText.html.
    const declarations = try parseDeclarationList(std.testing.allocator, "color: olivedrab; &.d { color: peru; } color: green; background: red; @media screen { color: red; } width: 1px; } height: 2px; margin: 1px } padding: 2px; top: 3px");
    defer freeDeclarationList(std.testing.allocator, declarations);
    try std.testing.expectEqual(@as(usize, 5), declarations.len);
    const names = [_][]const u8{ "color", "background", "width", "margin", "top" };
    for (names, declarations) |name, declaration| try std.testing.expectEqualStrings(name, declaration.name);
    try std.testing.expectEqualStrings("olivedrab", declarations[0].value);
    // At the top level a } is one more token of the value (5.5.7, nested false).
    try std.testing.expectEqualStrings("1px } padding: 2px", declarations[3].value);
}
