//! The source data of a style sheet's text, as DevTools' CSS domain reads
//! it (lane cdp2a, GitHub #504): Blink's InspectorStyleSheet::ParseText and
//! InspectorCSSParserObserver (third_party/blink/renderer/core/inspector/
//! inspector_style_sheet.cc, inspector_css_parser_observer.cc at Chrome
//! 157.0.8103.78, BSD), reproduced on Crane's own parser: the text is parsed
//! again, as its own sheet, by the same CSS Syntax parser and rule model the
//! page's sheets are (dom.style.rules.parseSheetSource), which report each
//! rule they keep with its source ranges - never a second parser of
//! DevTools' own.
//!
//! What comes out, per rule of the fresh parse in CSSOM's flat order
//! (Blink's CollectFlatRules / FlattenSourceData): its header (selector or
//! prelude), selector and body ranges, its declarations range, and its
//! properties - each declaration and each commented-out one ("disabled",
//! Blink's ObserveComment) with its name, value, importance, whether it
//! parses, and its range. Offsets are bytes of the text; `Lines` turns them
//! into the line and column (UTF-16 code units, as Blink's String is) that
//! the protocol speaks.

const std = @import("std");
const Allocator = std.mem.Allocator;
const dom = @import("dom");
const css = dom.style.css;
const Rule = dom.style.rules.Rule;
const Kind = dom.style.rules.Kind;

pub const Range = css.rules.SourceRange;

pub const Property = struct {
    name: []const u8,
    /// The text after the colon, trimmed, its `!important` included (Blink's
    /// CSSPropertySourceData value).
    value: []const u8,
    important: bool,
    disabled: bool,
    parsed_ok: bool,
    range: Range,
};

pub const RuleData = struct {
    kind: Kind,
    header: Range = .{},
    selectors: []const Range = &.{},
    body: Range = .{},
    /// Blink's rule_declarations_range: the body, cut at the end of the
    /// last property when the rule also holds nested rules.
    declarations: Range = .{},
    properties: []const Property = &.{},
};

/// Whether a rule of `kind` holds declarations (Blink's
/// CSSRuleSourceData::HasProperties).
pub fn hasProperties(kind: Kind) bool {
    return switch (kind) {
        .style, .nested_declarations, .page, .margin, .font_face, .keyframe, .property, .font_palette_values, .position_try, .counter_style, .view_transition => true,
        else => false,
    };
}

/// Whether a rule of `kind` is in the flat list, and whether its children
/// follow it there (Blink's CollectFlatRules: page and margin rules,
/// @namespace and layer statements are not listed).
fn listed(kind: Kind) bool {
    return switch (kind) {
        .namespace, .layer_statement, .page, .margin => false,
        else => true,
    };
}

/// A sheet text's fresh parse and its source data.
pub const SheetSource = struct {
    allocator: Allocator,
    arena: std.heap.ArenaAllocator,
    /// The parse's top-level rules, each held.
    rules: std.ArrayList(*Rule) = .empty,
    /// Every listed rule, in CSSOM's flat order (pre-order).
    flat: std.ArrayList(*Rule) = .empty,
    /// `flat`'s source data, index for index.
    data: std.ArrayList(RuleData) = .empty,

    pub fn deinit(self: *SheetSource) void {
        for (self.rules.items) |rule| rule.unref();
        self.rules.deinit(self.allocator);
        self.flat.deinit(self.allocator);
        self.data.deinit(self.allocator);
        self.arena.deinit();
    }

    /// The source data whose header range is `range` (Blink's
    /// FindRuleByHeaderRange).
    pub fn indexOfHeader(self: *const SheetSource, range: Range) ?usize {
        for (self.data.items, 0..) |d, i| {
            if (d.header.start == range.start and d.header.end == range.end) return i;
        }
        return null;
    }

    /// The source data whose declarations range is `range` (Blink's
    /// FindRuleByDeclarationsRange).
    pub fn indexOfDeclarations(self: *const SheetSource, range: Range) ?usize {
        for (self.data.items, 0..) |d, i| {
            if (d.declarations.start == range.start and d.declarations.end == range.end) return i;
        }
        return null;
    }
};

/// What the rule model reports while it builds, gathered by rule.
const Collector = struct {
    allocator: Allocator,
    arena: Allocator,
    text: []const u8,
    by_rule: std.AutoHashMapUnmanaged(*Rule, Gathered) = .empty,

    const Gathered = struct {
        header: Range = .{},
        selectors: []const Range = &.{},
        body: Range = .{},
        own: std.ArrayList(Property) = .empty,
        joined: std.ArrayList(Property) = .empty,
        joined_end: u32 = 0,
    };

    fn kept(context: *anyopaque, rule: *Rule, parsed: *const css.rules.Rule) Allocator.Error!void {
        const self: *Collector = @ptrCast(@alignCast(context));
        const entry = try self.by_rule.getOrPut(self.allocator, rule);
        if (!entry.found_existing) entry.value_ptr.* = .{};
        const g = entry.value_ptr;
        g.header = parsed.source.header;
        g.selectors = try self.arena.dupe(Range, parsed.source.selectors);
        g.body = parsed.source.body;
        // A descriptor block's declarations were taken by its at-rule's own
        // grammar (the rule was kept): they parse.
        const descriptors = switch (rule.kind()) {
            .property, .font_face, .counter_style, .font_palette_values, .view_transition, .page, .margin => true,
            else => false,
        };
        for (parsed.declarations) |*d| {
            var p = try self.property(d);
            if (descriptors) p.parsed_ok = true;
            try g.own.append(self.arena, p);
        }
    }

    fn joined(context: *anyopaque, rule: *Rule, parsed: *const css.rules.Rule) Allocator.Error!void {
        const self: *Collector = @ptrCast(@alignCast(context));
        const entry = try self.by_rule.getOrPut(self.allocator, rule);
        if (!entry.found_existing) entry.value_ptr.* = .{};
        for (parsed.declarations) |*d| try entry.value_ptr.joined.append(self.arena, try self.property(d));
        entry.value_ptr.joined_end = parsed.source.body.end;
    }

    fn property(self: *Collector, d: *const css.rules.Declaration) Allocator.Error!Property {
        return .{
            // The syntax tree is freed when the parse ends.
            .name = try self.arena.dupe(u8, d.name),
            .value = valueText(self.text, d.source),
            .important = d.important,
            .disabled = false,
            .parsed_ok = try parsesAs(self.arena, d.name, d.value),
            .range = d.source,
        };
    }
};

/// Blink's ObserveProperty value: the declaration's text, its `;` and the
/// name and colon left out, trimmed.
fn valueText(text: []const u8, range: Range) []const u8 {
    var declaration = std.mem.trim(u8, text[range.start..range.end], " \t\n\r\x0c");
    if (std.mem.endsWith(u8, declaration, ";")) declaration = declaration[0 .. declaration.len - 1];
    const colon = colonIndex(declaration) orelse return "";
    return std.mem.trim(u8, declaration[colon + 1 ..], " \t\n\r\x0c");
}

/// Blink's FindColonIndex: the first colon not escaped and not in a
/// comment.
fn colonIndex(text: []const u8) ?usize {
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        if (text[i] == '\\') {
            i += 1;
        } else if (text[i] == ':') {
            return i;
        } else if (text[i] == '/' and i + 1 < text.len and text[i + 1] == '*') {
            const end = std.mem.indexOfPos(u8, text, i + 2, "*/") orelse return null;
            i = end + 1;
        }
    }
    return null;
}

/// Whether `name: value` is a declaration the property's grammar takes
/// (Blink's is_parsed). A custom property takes any declaration value.
pub fn parsesAs(arena: Allocator, name: []const u8, value: []const u8) Allocator.Error!bool {
    if (std.mem.startsWith(u8, name, "--")) return css.rules.isDeclarationValue(value);
    const lookup = css.properties.lookup(name) orelse return false;
    var assignments: std.ArrayList(css.properties.Assignment) = .empty;
    defer {
        for (assignments.items) |a| a.value.release();
        assignments.deinit(arena);
    }
    return css.properties.parseDeclaration(.{ .allocator = arena }, lookup, value, &assignments) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
    };
}

/// Parse `text` as a sheet of its own, with source data (Blink's
/// InspectorStyleSheet::ParseText). The caller owns the result (`deinit`).
pub fn parseSheet(allocator: Allocator, text: []const u8) Allocator.Error!SheetSource {
    var source: SheetSource = .{ .allocator = allocator, .arena = .init(allocator) };
    errdefer source.deinit();
    const arena = source.arena.allocator();
    const owned_text = try arena.dupe(u8, text);
    var collector: Collector = .{ .allocator = allocator, .arena = arena, .text = owned_text };
    defer collector.by_rule.deinit(allocator);
    const sink: dom.style.rules.SourceSink = .{ .context = &collector, .kept = Collector.kept, .joined = Collector.joined };
    const comments = try dom.style.rules.parseSheetSource(.{ .parse = .{ .allocator = allocator }, .source_sink = &sink }, owned_text, &source.rules);
    defer allocator.free(comments);
    for (source.rules.items) |rule| try flatten(&source, rule);
    for (source.flat.items) |rule| {
        const g = collector.by_rule.getPtr(rule) orelse {
            try source.data.append(allocator, .{ .kind = rule.kind() });
            continue;
        };
        var properties: std.ArrayList(Property) = .empty;
        try properties.appendSlice(arena, g.own.items);
        try properties.appendSlice(arena, g.joined.items);
        var body = g.body;
        if (rule.kind() == .nested_declarations and g.joined_end > body.end) body.end = g.joined_end;
        try source.data.append(allocator, .{
            .kind = rule.kind(),
            .header = g.header,
            .selectors = g.selectors,
            .body = body,
            .declarations = body,
            .properties = properties.items,
        });
    }
    try addDisabled(&source, arena, owned_text, comments);
    for (source.data.items, source.flat.items) |*d, rule| {
        if (!hasProperties(d.kind)) {
            d.properties = &.{};
            continue;
        }
        // EndRuleBody: a rule that also holds rules ends its declarations
        // at its last property.
        const has_children = if (rule.children()) |list| list.items.len != 0 else false;
        if (has_children and d.properties.len != 0) d.declarations.end = d.properties[d.properties.len - 1].range.end;
    }
    return source;
}

fn flatten(source: *SheetSource, rule: *Rule) Allocator.Error!void {
    if (!listed(rule.kind())) return;
    try source.flat.append(source.allocator, rule);
    if (rule.children()) |list| for (list.items) |child| try flatten(source, child);
}

/// Blink's ObserveComment: a comment in a declaration-holding body that is
/// one whole declaration of a property the grammar takes (or a vendor
/// prefix) is a disabled property of the innermost rule it stands in, in
/// source order.
fn addDisabled(source: *SheetSource, arena: Allocator, text: []const u8, comments: []const Range) Allocator.Error!void {
    for (comments) |comment| {
        var owner: ?usize = null;
        for (source.data.items, 0..) |d, i| {
            if (!(d.body.start <= comment.start and comment.end <= d.body.end)) continue;
            if (owner) |o| {
                const current = source.data.items[o].body;
                if (d.body.end - d.body.start > current.end - current.start) continue;
            }
            owner = i;
        }
        const index = owner orelse continue;
        const data = &source.data.items[index];
        if (!hasProperties(data.kind)) continue;
        var inside = false;
        for (data.properties) |p| {
            if (p.range.start <= comment.start and comment.end <= p.range.end) inside = true;
        }
        if (inside) continue;
        if (comment.end < comment.start + 4 or !std.mem.endsWith(u8, text[comment.start..comment.end], "*/")) continue;
        const inner = std.mem.trim(u8, text[comment.start + 2 .. comment.end - 2], " \t\n\r\x0c");
        if (inner.len == 0) continue;
        var parsed = try css.rules.parseDeclarationListSource(arena, inner);
        defer parsed.deinit();
        if (parsed.declarations.len != 1) continue;
        const d = parsed.declarations[0];
        const vendor = std.mem.startsWith(u8, d.name, "-moz-") or std.mem.startsWith(u8, d.name, "-o-") or std.mem.startsWith(u8, d.name, "-webkit-") or std.mem.startsWith(u8, d.name, "-ms-");
        if (!(vendor or try parsesAs(arena, d.name, d.value))) continue;
        if (d.source.end - d.source.start != inner.len) continue;
        var list: std.ArrayList(Property) = .empty;
        try list.appendSlice(arena, data.properties);
        var at: usize = list.items.len;
        for (list.items, 0..) |p, i| {
            if (p.range.start > comment.start) {
                at = i;
                break;
            }
        }
        try list.insert(arena, at, .{
            .name = try arena.dupe(u8, d.name),
            .value = try arena.dupe(u8, valueText(inner, d.source)),
            .important = false,
            .disabled = true,
            .parsed_ok = true,
            .range = comment,
        });
        data.properties = list.items;
    }
}

/// A style attribute's source data (Blink's
/// InspectorStyleSheetForInlineStyle::RuleSourceData: the attribute text
/// parsed as a declaration list, its body the whole text).
pub fn parseInline(arena: Allocator, text: []const u8) Allocator.Error!RuleData {
    var parsed = try css.rules.parseDeclarationListSource(arena, text);
    defer parsed.deinit();
    var properties: std.ArrayList(Property) = .empty;
    for (parsed.declarations) |*d| {
        try properties.append(arena, .{
            .name = try arena.dupe(u8, d.name),
            .value = try arena.dupe(u8, valueText(text, d.source)),
            .important = d.important,
            .disabled = false,
            .parsed_ok = try parsesAs(arena, d.name, d.value),
            .range = d.source,
        });
    }
    const whole: Range = .{ .start = 0, .end = @intCast(text.len) };
    var data: RuleData = .{ .kind = .style, .body = whole, .declarations = whole, .properties = properties.items };
    var source: SheetSource = undefined;
    source.data = .empty;
    try source.data.append(arena, data);
    source.flat = .empty;
    try addDisabled(&source, arena, text, parsed.comments);
    data = source.data.items[0];
    return data;
}

/// A text's line structure, for the protocol's line and column positions
/// and for offsets in UTF-16 code units (Blink's String; LineEndings).
pub const Lines = struct {
    text: []const u8,
    /// Each line's first byte.
    starts: []const u32,

    pub fn init(arena: Allocator, text: []const u8) Allocator.Error!Lines {
        var starts: std.ArrayList(u32) = .empty;
        try starts.append(arena, 0);
        for (text, 0..) |c, i| if (c == '\n') try starts.append(arena, @intCast(i + 1));
        return .{ .text = text, .starts = starts.items };
    }

    fn lineOf(self: *const Lines, offset: u32) usize {
        var lo: usize = 0;
        var hi: usize = self.starts.len;
        while (lo + 1 < hi) {
            const mid = lo + (hi - lo) / 2;
            if (self.starts[mid] <= offset) lo = mid else hi = mid;
        }
        return lo;
    }

    /// UTF-16 code units in `text[from..to]`.
    fn units(self: *const Lines, from: u32, to: u32) u32 {
        var n: u32 = 0;
        var i = from;
        while (i < to) {
            const c = self.text[i];
            const len: u32 = std.unicode.utf8ByteSequenceLength(c) catch 1;
            n += if (len == 4) 2 else 1;
            i += len;
        }
        return n;
    }

    pub const Position = struct { line: u32, column: u32 };

    /// A byte offset's line and column (UTF-16 code units).
    pub fn position(self: *const Lines, offset: u32) Position {
        const line = self.lineOf(offset);
        return .{ .line = @intCast(line), .column = self.units(self.starts[line], @min(offset, @as(u32, @intCast(self.text.len)))) };
    }

    /// A byte offset as UTF-16 code units from the start.
    pub fn utf16(self: *const Lines, offset: u32) u32 {
        return self.units(0, offset);
    }

    /// Blink's LineNumberAndColumnToOffset: the byte offset of a line and a
    /// column (UTF-16 code units), or null when the line is past the text
    /// or the column past its line's end.
    pub fn offsetOf(self: *const Lines, line: usize, column: usize) ?u32 {
        if (line >= self.starts.len) return null;
        const start = self.starts[line];
        const end: u32 = if (line + 1 < self.starts.len) self.starts[line + 1] - 1 else @intCast(self.text.len);
        var at = start;
        var col: usize = 0;
        while (col < column) {
            if (at >= end) return null;
            const len: u32 = std.unicode.utf8ByteSequenceLength(self.text[at]) catch 1;
            col += if (len == 4) 2 else 1;
            at += len;
        }
        return at;
    }

    /// The text's end as a position (Blink's header end position).
    pub fn endPosition(self: *const Lines) Position {
        return self.position(@intCast(self.text.len));
    }
};

test "a sheet's source data: header, selectors, body, properties with a disabled one, nested declarations" {
    const allocator = std.testing.allocator;
    const text = ".a, #x > p { color: red; /* padding: 1px; */ margin: 1px 2px !important; }\n.n { & .m { color: green; } top: 0 }";
    var source = try parseSheet(allocator, text);
    defer source.deinit();
    try std.testing.expectEqual(@as(usize, 4), source.flat.items.len);
    const a = source.data.items[0];
    try std.testing.expectEqual(@as(u32, 0), a.header.start);
    try std.testing.expectEqual(@as(u32, 10), a.header.end);
    try std.testing.expectEqual(@as(usize, 3), a.properties.len);
    try std.testing.expectEqualStrings("color", a.properties[0].name);
    try std.testing.expectEqualStrings("red", a.properties[0].value);
    try std.testing.expect(!a.properties[0].disabled);
    try std.testing.expectEqualStrings("padding", a.properties[1].name);
    try std.testing.expectEqualStrings("1px", a.properties[1].value);
    try std.testing.expect(a.properties[1].disabled);
    try std.testing.expectEqualStrings("margin", a.properties[2].name);
    try std.testing.expectEqualStrings("1px 2px !important", a.properties[2].value);
    try std.testing.expect(a.properties[2].important);
    try std.testing.expectEqual(@as(u32, 12), a.declarations.start);
    try std.testing.expectEqual(@as(u32, 73), a.declarations.end);
    // .n, its nested .m, and the nested declarations `top: 0`.
    try std.testing.expectEqual(Kind.style, source.data.items[1].kind);
    try std.testing.expectEqual(Kind.style, source.data.items[2].kind);
    try std.testing.expectEqual(Kind.nested_declarations, source.data.items[3].kind);
    try std.testing.expectEqualStrings("top", source.data.items[3].properties[0].name);
}

test "lines: positions in UTF-16 code units, and a line and column back to an offset" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const lines = try Lines.init(arena_state.allocator(), "a\n\u{e9}b\n\u{1f600}c");
    try std.testing.expectEqual(Lines.Position{ .line = 1, .column = 1 }, lines.position(4));
    try std.testing.expectEqual(Lines.Position{ .line = 2, .column = 2 }, lines.position(10));
    try std.testing.expectEqual(@as(?u32, 4), lines.offsetOf(1, 1));
    try std.testing.expectEqual(@as(?u32, null), lines.offsetOf(1, 9));
    try std.testing.expectEqual(@as(?u32, null), lines.offsetOf(3, 0));
}
