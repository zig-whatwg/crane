//! The CSS domain's style sheets (lane cdp2a, GitHub #504): Blink's
//! InspectorStyleSheet and InspectorStyleSheetForInlineStyle
//! (third_party/blink/renderer/core/inspector/inspector_style_sheet.cc at
//! Chrome 157.0.8103.78, BSD), reproduced over Crane's sheet model.
//!
//! A bound sheet keeps its text - what CSS.getStyleSheetText answers and
//! every range is counted in - and that text's source data (css_source.zig:
//! the text parsed again as a sheet of its own by the same parser, with
//! Blink's observer). A rule of the page's sheet finds its source data by
//! Blink's mapping: both rule trees flattened in CSSOM order and matched by
//! their serializations as a longest common subsequence
//! (InspectorStyleSheet::MapSourceDataToCSSOM, InspectorDiff), so a rule
//! CSSOM changed or inserted has none.
//!
//! Each bound sheet holds its SheetRecord (a reference) until it is
//! unbound; nothing here keeps a node or a document alive: the agent drops
//! its sheets at a commit and when the session ends.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const css = dom.style.css;
const protocol = @import("protocol/root.zig");
const css_source = @import("css_source.zig");

const C = protocol.CSS;
const SheetRecord = dom.style.SheetRecord;
const Rule = dom.style.rules.Rule;
const Lines = css_source.Lines;
pub const Range = css_source.Range;

pub const Origin = C.StyleSheetOrigin;

/// One bound style sheet (InspectorStyleSheet).
pub const Sheet = struct {
    allocator: Allocator,
    /// "style-sheet-<process>-<n>" (style_sheet_ids.zig). OWNED.
    id: []u8,
    /// Held while bound.
    record: *SheetRecord,
    origin: Origin,
    /// The text ranges are counted in. OWNED.
    text: []u8,
    /// `text`'s source data, parsed when first read.
    source: ?css_source.SheetSource = null,
    /// The record's contents_version the text was last synced at: a newer
    /// one is a CSSOM edit (Blink: DidMutateStyleSheet -> MarkForSync).
    synced_version: u64,
    /// CSSOM changed the sheet since the text was taken: the text is taken
    /// again when a matched-styles read next asks (SyncTextIfNeeded).
    marked_for_sync: bool = false,
    /// The text was set by DevTools (InnerSetText marked locally
    /// modified): it is the sheet's own from now on.
    locally_modified: bool = false,

    pub fn create(allocator: Allocator, id: []const u8, record: *SheetRecord, origin: Origin) Allocator.Error!*Sheet {
        const self = try allocator.create(Sheet);
        errdefer allocator.destroy(self);
        const owned_id = try allocator.dupe(u8, id);
        errdefer allocator.free(owned_id);
        const text = try initialText(allocator, record, origin);
        record.ref();
        self.* = .{ .allocator = allocator, .id = owned_id, .record = record, .origin = origin, .text = text, .synced_version = record.contents_version };
        return self;
    }

    pub fn destroy(self: *Sheet) void {
        if (self.source) |*s| s.deinit();
        self.record.unref();
        self.allocator.free(self.text);
        self.allocator.free(self.id);
        self.allocator.destroy(self);
    }

    /// Blink's InnerSetText: the new text, its source data dropped.
    pub fn setText(self: *Sheet, text: []const u8) Allocator.Error!void {
        const copy = try self.allocator.dupe(u8, text);
        self.allocator.free(self.text);
        self.text = copy;
        if (self.source) |*s| s.deinit();
        self.source = null;
    }

    /// SyncTextIfNeeded: a sheet CSSOM changed takes its text again.
    pub fn syncTextIfNeeded(self: *Sheet) Allocator.Error!void {
        if (!self.marked_for_sync) return;
        self.marked_for_sync = false;
        if (self.locally_modified) return;
        const text = try initialText(self.allocator, self.record, self.origin);
        defer self.allocator.free(text);
        try self.setText(text);
    }

    /// The text's source data, parsed now if it was not.
    pub fn sourceData(self: *Sheet) Allocator.Error!*css_source.SheetSource {
        if (self.source == null) self.source = try css_source.parseSheet(self.allocator, self.text);
        return &self.source.?;
    }

    /// The page's rules and their source data, matched (`Mapping`), into
    /// `arena`.
    pub fn mapping(self: *Sheet, arena: Allocator) Allocator.Error!Mapping {
        const source = try self.sourceData();
        var cssom: std.ArrayList(*Rule) = .empty;
        if (self.record.rules) |list| for (list.items) |rule| try flatten(arena, &cssom, rule);
        const to_source = try arena.alloc(?usize, cssom.items.len);
        @memset(to_source, null);
        var cssom_text = try arena.alloc([]const u8, cssom.items.len);
        for (cssom.items, 0..) |rule, i| cssom_text[i] = try rule.serialize(arena);
        var parsed_text = try arena.alloc([]const u8, source.flat.items.len);
        for (source.flat.items, 0..) |rule, i| parsed_text[i] = try rule.serialize(arena);
        try lcs(arena, cssom_text, parsed_text, to_source);
        return .{ .cssom = cssom.items, .to_source = to_source, .source = source };
    }

    /// The text's line structure, into `arena`.
    pub fn lines(self: *const Sheet, arena: Allocator) Allocator.Error!Lines {
        return Lines.init(arena, self.text);
    }

    /// A source range as the protocol's (BuildSourceRangeObject).
    pub fn range(self: *const Sheet, arena: Allocator, r: Range) Allocator.Error!C.SourceRange {
        const l = try self.lines(arena);
        return protocolRange(&l, r);
    }
};

/// The page's flat rules (CSSOM order) and, for each, the index of its
/// source data, when it has one.
pub const Mapping = struct {
    cssom: []const *Rule,
    to_source: []const ?usize,
    source: *css_source.SheetSource,

    /// `rule`'s source data (Blink's SourceDataForRule).
    pub fn sourceFor(self: *const Mapping, rule: *const Rule) ?*css_source.RuleData {
        for (self.cssom, 0..) |r, i| {
            if (r != rule) continue;
            const index = self.to_source[i] orelse return null;
            return &self.source.data.items[index];
        }
        return null;
    }

    /// The page's rule the source data at `index` stands for (Blink's
    /// RuleForSourceData).
    pub fn ruleFor(self: *const Mapping, index: usize) ?*Rule {
        for (self.to_source, 0..) |s, i| if (s == index) return self.cssom[i];
        return null;
    }
};

/// Blink's CollectFlatRules over a page rule tree: pre-order, the rules
/// FlattenSourceData lists (css_source.zig `listed`).
fn flatten(arena: Allocator, out: *std.ArrayList(*Rule), rule: *Rule) Allocator.Error!void {
    switch (rule.kind()) {
        .namespace, .layer_statement, .page, .margin => return,
        else => {},
    }
    try out.append(arena, rule);
    if (rule.children()) |list| for (list.items) |child| try flatten(arena, out, child);
}

/// InspectorDiff::FindLCSMapping: the longest common subsequence of two
/// text lists, `a`'s index to `b`'s.
fn lcs(arena: Allocator, a: []const []const u8, b: []const []const u8, out: []?usize) Allocator.Error!void {
    @memset(out, null);
    // The usual case: the same rules.
    if (a.len == b.len) {
        var same = true;
        for (a, b) |x, y| if (!std.mem.eql(u8, x, y)) {
            same = false;
            break;
        };
        if (same) {
            for (out, 0..) |*o, i| o.* = i;
            return;
        }
    }
    const width = b.len + 1;
    const table = try arena.alloc(u32, (a.len + 1) * width);
    @memset(table, 0);
    var i: usize = a.len;
    while (i > 0) {
        i -= 1;
        var j: usize = b.len;
        while (j > 0) {
            j -= 1;
            table[i * width + j] = if (std.mem.eql(u8, a[i], b[j]))
                table[(i + 1) * width + j + 1] + 1
            else
                @max(table[(i + 1) * width + j], table[i * width + j + 1]);
        }
    }
    var x: usize = 0;
    var y: usize = 0;
    while (x < a.len and y < b.len) {
        if (std.mem.eql(u8, a[x], b[y])) {
            out[x] = y;
            x += 1;
            y += 1;
        } else if (table[(x + 1) * width + y] >= table[x * width + y + 1]) {
            x += 1;
        } else {
            y += 1;
        }
    }
}

pub fn protocolRange(l: *const Lines, r: Range) C.SourceRange {
    const start = l.position(r.start);
    const end = l.position(r.end);
    return .{ .startLine = start.line, .startColumn = start.column, .endLine = end.line, .endColumn = end.column };
}

/// Blink's UpdateText: an inspector sheet's text (kept by DevTools; empty
/// until set), a style element's text content, the text the sheet was
/// parsed from (kept while DevTools has adopted the Browser: sheet.zig), or
/// else the sheet's rules serialized (CollectStyleSheetRules). OWNED.
pub fn initialText(allocator: Allocator, record: *SheetRecord, origin: Origin) Allocator.Error![]u8 {
    if (origin == .inspector) return allocator.dupe(u8, record.text orelse "");
    if (record.owner_node) |owner| if (isStyleElement(owner)) return textContent(allocator, owner);
    if (record.text) |text| return allocator.dupe(u8, text);
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    if (record.rules) |list| for (list.items) |rule| {
        const text = try rule.serialize(allocator);
        defer allocator.free(text);
        try out.appendSlice(allocator, text);
        try out.append(allocator, '\n');
    };
    return out.toOwnedSlice(allocator);
}

fn isStyleElement(element: *runtime.Instance) bool {
    const data = dom.element_data.of(element) orelse return false;
    return std.ascii.eqlIgnoreCase(data.localName(), "style");
}

/// An element's text content (its Text children's data, in order: a style
/// element's sheet text, HTML "the style element"'s child text content).
fn textContent(allocator: Allocator, element: *runtime.Instance) Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    const node = dom.instance_bridge.getNodeBase(element) orelse return out.toOwnedSlice(allocator);
    var child = node.firstChild();
    while (child) |c| : (child = c.next_sibling) {
        if (c.node_type != dom.NodeBase.TEXT_NODE) continue;
        const instance = c.registeredInstance() orelse continue;
        if (dom.character_data.dataOf(instance)) |data| try out.appendSlice(allocator, data);
    }
    return out.toOwnedSlice(allocator);
}

/// FindMagicComment: the value of the last `/*# name=value */` (or `//#`)
/// comment of `text`, or null.
pub fn magicComment(text: []const u8, name: []const u8) ?[]const u8 {
    var found: ?[]const u8 = null;
    var at: usize = 0;
    while (std.mem.indexOfPos(u8, text, at, "/*")) |open| {
        const close = std.mem.indexOfPos(u8, text, open + 2, "*/") orelse break;
        at = close + 2;
        var body = text[open + 2 .. close];
        if (body.len < 2 or !(body[0] == '#' or body[0] == '@') or !(body[1] == ' ' or body[1] == '\t')) continue;
        body = std.mem.trimStart(u8, body[2..], " \t");
        if (!std.mem.startsWith(u8, body, name)) continue;
        body = body[name.len..];
        if (body.len == 0 or body[0] != '=') continue;
        const value = std.mem.trim(u8, body[1..], " \t\n\r");
        if (value.len == 0 or std.mem.indexOfAny(u8, value, " \t\n\r\"'") != null) continue;
        found = value;
    }
    return found;
}

test "lcs maps equal lists one to one and finds a rule inserted in the page" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var out: [3]?usize = undefined;
    try lcs(arena, &.{ "a", "b", "c" }, &.{ "a", "b", "c" }, &out);
    try std.testing.expectEqualSlices(?usize, &.{ 0, 1, 2 }, &out);
    try lcs(arena, &.{ "x", "a", "c" }, &.{ "a", "b", "c" }, &out);
    try std.testing.expectEqualSlices(?usize, &.{ null, 0, 2 }, &out);
}

test "magic comments: the last sourceURL wins, a malformed one does not count" {
    try std.testing.expectEqualStrings("b.css", magicComment("/*# sourceURL=a.css */ x {} /*# sourceURL=b.css */", "sourceURL").?);
    try std.testing.expectEqual(@as(?[]const u8, null), magicComment("/* sourceURL=a.css */", "sourceURL"));
}
