//! The tree part of take_snapshot: a frame's AXNode objects (CDP's
//! Accessibility.getFullAXTree answer) as Puppeteer keeps them, which nodes
//! a snapshot keeps, and the order it numbers them in. Translated from
//! puppeteer-core 25.17.0's lib/puppeteer/cdp/Accessibility.js
//! (Accessibility.snapshot with includeIframes, AXNode: isInteresting,
//! isLeafNode, isControl, isLandmark, createTree; Copyright 2018 Google Inc.,
//! Apache-2.0) and chrome-devtools-mcp-v1.13.0's src/TextSnapshot.ts (the
//! numbering's walk; Copyright 2025 Google LLC, Apache-2.0).
//! THIRD_PARTY_NOTICES.md.
//!
//! The answer is read from its text in one pass (`readAnswer`, GitHub #618)
//! into the fields Puppeteer's AXNode and AXNode.serialize read (`Payload`),
//! the rest skipped: projection pushdown, the method of Mison (Li et al.,
//! "Mison: A Fast JSON Parser for Data Analytics", VLDB 2017), with
//! std.json's own scanner. Puppeteer JSON.parses the whole message; building
//! JSON values of it here (an object map per object, every string copied)
//! was 72-76% of the snapshot's cost over the tree. Strings point into the
//! text, which the caller keeps for as long as the tree.
//!
//! std only, so the MCP server (snapshot.zig, which serializes and prints
//! the kept nodes) and the differential suite's harness (tools/mcp_diff,
//! which replays Google's numbering on Chrome's tree) share one copy of the
//! rules.

const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const Scanner = std.json.Scanner;

/// What Puppeteer reads of one CDP AXNode: `nodeId`, `ignored`, `role`,
/// `name`, `value` and `description` (an AXValue's `value`), each
/// property's `name` and `value.value`, `childIds` and `backendDOMNodeId`.
/// A key that is missing, or not of its type, reads as JavaScript's
/// undefined does in those reads.
pub const Payload = struct {
    /// `nodeId` ("" when not a string).
    node_id: []const u8 = "",
    /// `!!ignored`.
    ignored: bool = false,
    /// `role.value`, when a string.
    role: ?[]const u8 = null,
    name: AXValue = .{},
    value: AXValue = .{},
    description: AXValue = .{},
    /// The object items of `properties`, in order.
    properties: []const Property = &.{},
    /// The string items of `childIds`, in order.
    child_ids: []const []const u8 = &.{},
    /// `backendDOMNodeId`, when a nonzero integer.
    backend_node_id: ?i64 = null,
};

/// An AXValue field of an AXNode: whether it is an object, and its `value`
/// (null: undefined).
pub const AXValue = struct {
    object: bool = false,
    value: ?std.json.Value = null,

    /// `value` when a string.
    pub fn string(self: AXValue) ?[]const u8 {
        const v = self.value orelse return null;
        return if (v == .string) v.string else null;
    }
};

/// An AXProperty: its `name` ("" when not a string) and `value.value`
/// (null: undefined).
pub const Property = struct {
    name: []const u8 = "",
    value: ?std.json.Value = null,
};

/// One AXNode of a frame's tree, as Puppeteer's AXNode keeps it.
pub const AX = struct {
    payload: *const Payload,
    children: std.ArrayList(*AX) = .empty,
    /// An Iframe's own frame's tree (populateIframes: its content frame),
    /// and what a snapshot keeps of it.
    frame_tree: ?*AX = null,
    frame_kept: ?*Kept = null,
    role: []const u8,
    name: []const u8,
    description: []const u8,
    ignored: bool,
    richly_editable: bool = false,
    editable: bool = false,
    focusable: bool = false,
    hidden: bool = false,
    busy: bool = false,
    modal: bool = false,
    has_errormessage: bool = false,
    has_details: bool = false,
    roledescription: bool = false,
    /// `#live`: truthy and not "off".
    live: bool = false,
    cached_focusable_child: ?bool = null,
    /// The frame's loader (Puppeteer's realm.environment._loaderId) and id.
    loader_id: []const u8,
    frame_id: []const u8,

    fn init(payload: *const Payload, loader_id: []const u8, frame_id: []const u8) AX {
        var self: AX = .{
            .payload = payload,
            .role = payload.role orelse "Unknown",
            .name = payload.name.string() orelse "",
            .description = payload.description.string() orelse "",
            .ignored = payload.ignored,
            .loader_id = loader_id,
            .frame_id = frame_id,
        };
        for (payload.properties) |property| {
            const name = property.name;
            const value = property.value;
            if (eql(name, "editable")) {
                self.richly_editable = value != null and value.? == .string and eql(value.?.string, "richtext");
                self.editable = true;
            }
            if (eql(name, "focusable")) self.focusable = truthy(value);
            if (eql(name, "hidden")) self.hidden = truthy(value);
            if (eql(name, "busy")) self.busy = truthy(value);
            if (eql(name, "live")) self.live = truthy(value) and !(value.? == .string and eql(value.?.string, "off"));
            if (eql(name, "modal")) self.modal = truthy(value);
            if (eql(name, "roledescription")) self.roledescription = truthy(value);
            if (eql(name, "errormessage")) self.has_errormessage = true;
            if (eql(name, "details")) self.has_details = true;
        }
        return self;
    }

    fn isPlainTextField(self: *const AX) bool {
        if (self.richly_editable) return false;
        if (self.editable) return true;
        return eql(self.role, "textbox") or eql(self.role, "searchbox");
    }

    fn isTextOnlyObject(self: *const AX) bool {
        return oneOf(self.role, &.{ "LineBreak", "text", "InlineTextBox", "StaticText" });
    }

    fn hasFocusableChild(self: *AX) bool {
        if (self.cached_focusable_child) |c| return c;
        var found = false;
        for (self.children.items) |child| {
            if (child.focusable or child.hasFocusableChild()) {
                found = true;
                break;
            }
        }
        self.cached_focusable_child = found;
        return found;
    }

    pub fn isLeafNode(self: *AX) bool {
        if (self.children.items.len == 0) return true;
        // Children used as implementation details are exposed as a leaf.
        if (self.isPlainTextField() or self.isTextOnlyObject()) return true;
        // Roles whose children are only presentational.
        if (oneOf(self.role, &.{ "doc-cover", "graphics-symbol", "img", "image", "Meter", "scrollbar", "slider", "separator", "progressbar" })) return true;
        if (self.hasFocusableChild()) return false;
        if (eql(self.role, "heading") and self.name.len != 0) return true;
        return false;
    }

    pub fn isControl(self: *const AX) bool {
        return oneOf(self.role, &.{ "button", "checkbox", "ColorWell", "combobox", "DisclosureTriangle", "listbox", "menu", "menubar", "menuitem", "menuitemcheckbox", "menuitemradio", "radio", "scrollbar", "searchbox", "slider", "spinbutton", "switch", "tab", "textbox", "tree", "treeitem" });
    }

    fn isLandmark(self: *const AX) bool {
        return oneOf(self.role, &.{ "banner", "complementary", "contentinfo", "form", "main", "navigation", "region", "search" });
    }

    pub fn isInteresting(self: *AX, inside_control: bool) bool {
        if (eql(self.role, "Ignored") or self.hidden or self.ignored) return false;
        if (self.isLandmark()) return true;
        if (self.focusable or self.richly_editable or self.busy or self.live or self.modal or self.has_errormessage or self.has_details or self.roledescription) return true;
        // Not focusable but a control's role.
        if (self.isControl()) return true;
        // A control's non-focusable descendant.
        if (inside_control) return false;
        return self.isLeafNode() and (self.name.len != 0 or self.description.len != 0);
    }

    /// `payload.backendDOMNodeId`, when it names a node.
    pub fn backendNodeId(self: *const AX) ?i64 {
        return self.payload.backend_node_id;
    }
};

/// A node a snapshot keeps (Puppeteer's serializeTree output, before
/// serialize): its kept descendants, then its frame's snapshot.
pub const Kept = struct {
    ax: *AX,
    children: std.ArrayList(*Kept) = .empty,
    frame: ?*Kept = null,
};

pub fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

fn oneOf(role: []const u8, roles: []const []const u8) bool {
    for (roles) |r| if (eql(role, r)) return true;
    return false;
}

pub fn str(value: ?std.json.Value) []const u8 {
    const v = value orelse return "";
    return if (v == .string) v.string else "";
}

/// JavaScript truthiness (`!!value`; null is undefined).
pub fn truthy(value: ?std.json.Value) bool {
    const v = value orelse return false;
    return switch (v) {
        .null => false,
        .bool => |b| b,
        .integer => |i| i != 0,
        .float => |f| f != 0 and !std.math.isNan(f),
        .number_string => |s| s.len != 0,
        .string => |s| s.len != 0,
        .array, .object => true,
    };
}

// ----------------------------------------------------------------------
// The answer's text, read in one pass
// ----------------------------------------------------------------------

/// What an Accessibility.getFullAXTree answer says.
pub const Answer = union(enum) {
    /// `result.nodes`; null when the answer has no such array.
    nodes: ?[]const Payload,
    /// An error answer: `error.message` ("error" when it is not a string,
    /// or the error not an object).
    failed: []const u8,
};

/// std.json's own errors for a scanner (UnexpectedToken: text of another
/// shape).
pub const ReadError = std.json.ParseError(Scanner);

/// Read a CDP answer's whole message, `text`, for its `error` or its
/// `result.nodes`, keys in any order (a repeated key: the last), every other
/// key skipped. Strings point into `text`, unless they had escapes to decode
/// (those, and everything else, are in `arena`); decoded as std.json decodes
/// them - it is std.json's scanner. Text that is not one JSON object is an
/// error.
pub fn readAnswer(arena: Allocator, text: []const u8) ReadError!Answer {
    var stats: ReadStats = .{};
    return readAnswerStats(arena, text, &stats);
}

/// Debug builds: what a read did with the answer's bytes - those it passed
/// over without tokenizing them (a value Puppeteer never reads), and those
/// it decoded (zero outside Debug).
pub const ReadStats = struct {
    skipped_bytes: usize = 0,
    decoded_bytes: usize = 0,
};

/// `readAnswer`, counting into `stats` (Debug).
pub fn readAnswerStats(arena: Allocator, text: []const u8, stats: *ReadStats) ReadError!Answer {
    _ = stats;
    var scanner = Scanner.initCompleteInput(arena, text);
    defer scanner.deinit();
    if (try scanner.next() != .object_begin) return error.UnexpectedToken;
    var nodes: ?[]const Payload = null;
    var failed: ?[]const u8 = null;
    while (try key(arena, &scanner)) |k| {
        if (eql(k, "error")) {
            failed = try readError(arena, &scanner);
        } else if (eql(k, "result")) {
            nodes = try readResult(arena, &scanner);
        } else try scanner.skipValue();
    }
    if (try scanner.next() != .end_of_document) return error.UnexpectedToken;
    if (failed) |message| return .{ .failed = message };
    return .{ .nodes = nodes };
}

/// Read a JSON array of AXNodes (`text`, as an answer's `result.nodes`):
/// its object items, in order.
pub fn readNodes(arena: Allocator, text: []const u8) ReadError![]const Payload {
    var scanner = Scanner.initCompleteInput(arena, text);
    defer scanner.deinit();
    const nodes = (try readNodeArray(arena, &scanner)) orelse return error.UnexpectedToken;
    if (try scanner.next() != .end_of_document) return error.UnexpectedToken;
    return nodes;
}

/// The next key of the object being read, or null at its end.
fn key(arena: Allocator, scanner: *Scanner) ReadError!?[]const u8 {
    return switch (try scanner.nextAllocMax(arena, .alloc_if_needed, scanner.input.len)) {
        .object_end => null,
        .string, .allocated_string => |s| s,
        else => error.UnexpectedToken,
    };
}

/// Whether the next value is an object; if not, it is skipped.
fn enterObject(scanner: *Scanner) ReadError!bool {
    if (try scanner.peekNextTokenType() != .object_begin) {
        try scanner.skipValue();
        return false;
    }
    _ = try scanner.next();
    return true;
}

/// Whether the next value is an array; if not, it is skipped.
fn enterArray(scanner: *Scanner) ReadError!bool {
    if (try scanner.peekNextTokenType() != .array_begin) {
        try scanner.skipValue();
        return false;
    }
    _ = try scanner.next();
    return true;
}

/// Whether the array being read has another item (false: its end, taken).
fn more(scanner: *Scanner) ReadError!bool {
    if (try scanner.peekNextTokenType() != .array_end) return true;
    _ = try scanner.next();
    return false;
}

/// The next value as std.json reads it into a Value (`.alloc_if_needed`:
/// a string with no escape points into the text).
fn readValue(arena: Allocator, scanner: *Scanner) ReadError!std.json.Value {
    switch (try scanner.peekNextTokenType()) {
        .string => return switch (try scanner.nextAllocMax(arena, .alloc_if_needed, scanner.input.len)) {
            .string, .allocated_string => |s| .{ .string = s },
            else => error.UnexpectedToken,
        },
        .number => return switch (try scanner.nextAllocMax(arena, .alloc_if_needed, scanner.input.len)) {
            .number, .allocated_number => |n| std.json.Value.parseFromNumberSlice(n),
            else => error.UnexpectedToken,
        },
        // An object, an array, true, false or null: as std.json reads it.
        else => return std.json.Value.jsonParse(arena, scanner, .{ .max_value_len = scanner.input.len }),
    }
}

/// The next value when a string, else skipped.
fn readString(arena: Allocator, scanner: *Scanner) ReadError!?[]const u8 {
    if (try scanner.peekNextTokenType() != .string) {
        try scanner.skipValue();
        return null;
    }
    return switch (try scanner.nextAllocMax(arena, .alloc_if_needed, scanner.input.len)) {
        .string, .allocated_string => |s| s,
        else => error.UnexpectedToken,
    };
}

fn readError(arena: Allocator, scanner: *Scanner) ReadError![]const u8 {
    var message: []const u8 = "error";
    if (!try enterObject(scanner)) return message;
    while (try key(arena, scanner)) |k| {
        if (eql(k, "message")) {
            message = (try readString(arena, scanner)) orelse "error";
        } else try scanner.skipValue();
    }
    return message;
}

fn readResult(arena: Allocator, scanner: *Scanner) ReadError!?[]const Payload {
    var nodes: ?[]const Payload = null;
    if (!try enterObject(scanner)) return null;
    while (try key(arena, scanner)) |k| {
        if (eql(k, "nodes")) {
            nodes = try readNodeArray(arena, scanner);
        } else try scanner.skipValue();
    }
    return nodes;
}

/// The next value's object items as AXNodes, or null (skipped) when it is
/// not an array.
fn readNodeArray(arena: Allocator, scanner: *Scanner) ReadError!?[]const Payload {
    if (!try enterArray(scanner)) return null;
    var nodes: std.ArrayList(Payload) = .empty;
    while (try more(scanner)) {
        if (!try enterObject(scanner)) continue;
        try nodes.append(arena, try readNode(arena, scanner));
    }
    return nodes.items;
}

/// An AXNode's fields; its object_begin is read.
fn readNode(arena: Allocator, scanner: *Scanner) ReadError!Payload {
    var node: Payload = .{};
    while (try key(arena, scanner)) |k| {
        if (eql(k, "nodeId")) {
            node.node_id = (try readString(arena, scanner)) orelse "";
        } else if (eql(k, "ignored")) {
            node.ignored = truthy(try readValue(arena, scanner));
        } else if (eql(k, "role")) {
            node.role = (try readAXValue(arena, scanner)).string();
        } else if (eql(k, "name")) {
            node.name = try readAXValue(arena, scanner);
        } else if (eql(k, "value")) {
            node.value = try readAXValue(arena, scanner);
        } else if (eql(k, "description")) {
            node.description = try readAXValue(arena, scanner);
        } else if (eql(k, "properties")) {
            node.properties = try readProperties(arena, scanner);
        } else if (eql(k, "childIds")) {
            node.child_ids = try readChildIds(arena, scanner);
        } else if (eql(k, "backendDOMNodeId")) {
            const id = try readValue(arena, scanner);
            node.backend_node_id = if (id == .integer and id.integer != 0) id.integer else null;
        } else try scanner.skipValue();
    }
    return node;
}

/// An AXValue: its `value` (its `type`, `sources` and `relatedNodes`
/// skipped).
fn readAXValue(arena: Allocator, scanner: *Scanner) ReadError!AXValue {
    var out: AXValue = .{};
    if (!try enterObject(scanner)) return out;
    out.object = true;
    while (try key(arena, scanner)) |k| {
        if (eql(k, "value")) {
            out.value = try readValue(arena, scanner);
        } else try scanner.skipValue();
    }
    return out;
}

fn readProperties(arena: Allocator, scanner: *Scanner) ReadError![]const Property {
    if (!try enterArray(scanner)) return &.{};
    var list: std.ArrayList(Property) = .empty;
    while (try more(scanner)) {
        if (!try enterObject(scanner)) continue;
        var property: Property = .{};
        while (try key(arena, scanner)) |k| {
            if (eql(k, "name")) {
                property.name = (try readString(arena, scanner)) orelse "";
            } else if (eql(k, "value")) {
                // The AXValue's own value; undefined when it is not an
                // object.
                const v = try readAXValue(arena, scanner);
                property.value = if (v.object) v.value else null;
            } else try scanner.skipValue();
        }
        try list.append(arena, property);
    }
    return list.items;
}

fn readChildIds(arena: Allocator, scanner: *Scanner) ReadError![]const []const u8 {
    if (!try enterArray(scanner)) return &.{};
    var ids: std.ArrayList([]const u8) = .empty;
    while (try more(scanner)) {
        if (try readString(arena, scanner)) |id| try ids.append(arena, id);
    }
    return ids.items;
}

/// AXNode.createTree: the nodes by id, children from childIds; the root is
/// the first node.
pub fn createTree(arena: Allocator, nodes: []const Payload, loader_id: []const u8, frame_id: []const u8) !?*AX {
    var by_id: std.StringArrayHashMapUnmanaged(*AX) = .empty;
    try by_id.ensureTotalCapacity(arena, nodes.len);
    for (nodes) |*payload| {
        const ax = try arena.create(AX);
        ax.* = AX.init(payload, loader_id, frame_id);
        try by_id.put(arena, payload.node_id, ax);
    }
    for (by_id.values()) |ax| {
        for (ax.payload.child_ids) |child_id| {
            if (by_id.get(child_id)) |child| try ax.children.append(arena, child);
        }
    }
    if (by_id.count() == 0) return null;
    return by_id.values()[0];
}

/// The tree's Iframe nodes that have a DOM node, depth first
/// (populateIframes' walk): the caller gives each its frame's tree.
pub fn iframes(arena: Allocator, root: *AX, out: *std.ArrayList(*AX)) !void {
    if (eql(root.payload.role orelse "", "Iframe") and root.backendNodeId() != null) try out.append(arena, root);
    for (root.children.items) |child| try iframes(arena, child, out);
}

/// The end of Accessibility.snapshot: each Iframe's own frame's snapshot
/// first (populateIframes, with the same options), then the nodes kept -
/// all of them when `verbose`, else the interesting ones and the Iframes
/// with a snapshot - and the first of what serializeTree returns.
pub fn keptTree(arena: Allocator, root: *AX, verbose: bool) !?*Kept {
    var frames: std.ArrayList(*AX) = .empty;
    try iframes(arena, root, &frames);
    for (frames.items) |iframe| {
        if (iframe.frame_tree) |tree| iframe.frame_kept = try keptTree(arena, tree, verbose);
    }
    if (verbose) {
        const all = try build(arena, root, null);
        return if (all.len > 0) all[0] else null;
    }
    var interesting: std.AutoHashMapUnmanaged(*AX, void) = .empty;
    try collectInteresting(arena, &interesting, root, false);
    const kept = try build(arena, root, &interesting);
    return if (kept.len > 0) kept[0] else null;
}

fn collectInteresting(arena: Allocator, set: *std.AutoHashMapUnmanaged(*AX, void), node: *AX, inside_control: bool) !void {
    if (node.isInteresting(inside_control) or node.frame_kept != null) try set.put(arena, node, {});
    if (node.isLeafNode()) return;
    const inside = inside_control or node.isControl();
    for (node.children.items) |child| try collectInteresting(arena, set, child, inside);
}

/// serializeTree: a kept node with its kept descendants, or - for one not
/// kept - its kept descendants in its place.
fn build(arena: Allocator, node: *AX, interesting: ?*std.AutoHashMapUnmanaged(*AX, void)) ![]*Kept {
    var children: std.ArrayList(*Kept) = .empty;
    for (node.children.items) |child| try children.appendSlice(arena, try build(arena, child, interesting));
    if (interesting) |set| if (!set.contains(node)) return children.items;
    const kept = try arena.create(Kept);
    kept.* = .{ .ax = node, .children = children, .frame = node.frame_kept };
    const one = try arena.alloc(*Kept, 1);
    one[0] = kept;
    return one;
}

/// TextSnapshot.create's walk: the kept nodes in the order assignIds
/// numbers them - pre-order, a node's children then its frame's snapshot,
/// layout-only InlineTextBox children (and what is under them) left out.
pub fn numberingOrder(arena: Allocator, kept: *Kept, out: *std.ArrayList(*Kept)) !void {
    try out.append(arena, kept);
    for (kept.children.items) |child| {
        if (eql(child.ax.role, "InlineTextBox")) continue;
        try numberingOrder(arena, child, out);
    }
    if (kept.frame) |frame| if (!eql(frame.ax.role, "InlineTextBox")) try numberingOrder(arena, frame, out);
}

test "keptTree: interesting nodes, a control's text left out, an iframe's snapshot under its Iframe; numbering order" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const main =
        \\[{"nodeId":"1","role":{"type":"internalRole","value":"RootWebArea"},"name":{"type":"computedString","value":"T"},"properties":[{"name":"focusable","value":{"type":"booleanOrUndefined","value":true}}],"childIds":["2","4"],"backendDOMNodeId":1},
        \\ {"nodeId":"2","role":{"type":"role","value":"button"},"name":{"type":"computedString","value":"Go"},"childIds":["3"],"backendDOMNodeId":2},
        \\ {"nodeId":"3","role":{"type":"role","value":"StaticText"},"name":{"type":"computedString","value":"Go"},"childIds":[],"backendDOMNodeId":3},
        \\ {"nodeId":"4","role":{"type":"internalRole","value":"Iframe"},"childIds":[],"backendDOMNodeId":4}]
    ;
    const inner =
        \\[{"nodeId":"1","role":{"type":"internalRole","value":"RootWebArea"},"name":{"type":"computedString","value":"In"},"properties":[{"name":"focusable","value":{"type":"booleanOrUndefined","value":true}}],"childIds":["2"],"backendDOMNodeId":10},
        \\ {"nodeId":"2","role":{"type":"role","value":"StaticText"},"name":{"type":"computedString","value":"hi"},"childIds":["3"],"backendDOMNodeId":11},
        \\ {"nodeId":"3","role":{"type":"role","value":"InlineTextBox"},"name":{"type":"computedString","value":"hi"},"childIds":[]}]
    ;
    const root = (try createTree(arena, try readNodes(arena, main), "L", "F")).?;
    var frames: std.ArrayList(*AX) = .empty;
    try iframes(arena, root, &frames);
    try std.testing.expectEqual(@as(usize, 1), frames.items.len);
    frames.items[0].frame_tree = (try createTree(arena, try readNodes(arena, inner), "M", "G")).?;

    const kept = (try keptTree(arena, root, false)).?;
    var order: std.ArrayList(*Kept) = .empty;
    try numberingOrder(arena, kept, &order);
    var ids: std.ArrayList(i64) = .empty;
    for (order.items) |k| try ids.append(arena, k.ax.backendNodeId().?);
    // The button's text is a control's: not kept. The Iframe is, for its
    // snapshot.
    try std.testing.expectEqualSlices(i64, &.{ 1, 2, 4, 10, 11 }, ids.items);

    // Verbose keeps every node; the InlineTextBox is not numbered.
    frames.items[0].frame_kept = null;
    const all = (try keptTree(arena, root, true)).?;
    order.clearRetainingCapacity();
    try numberingOrder(arena, all, &order);
    ids.clearRetainingCapacity();
    for (order.items) |k| try ids.append(arena, k.ax.backendNodeId() orelse 0);
    try std.testing.expectEqualSlices(i64, &.{ 1, 2, 3, 4, 10, 11 }, ids.items);
}

test "readAnswer: an answer's nodes, keys in any order, the fields Puppeteer reads and nothing else; an error answer's message" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const text =
        \\{"id":4,"result":{"other":[1,{"a":[]}],"nodes":[
        \\ {"childIds":["2","x",3],"backendDOMNodeId":7,"chromeRole":{"type":"internalRole","value":144},
        \\  "name":{"type":"computedString","value":"Title","sources":[{"type":"attribute","attribute":"aria-label","superseded":true,"value":{"type":"string","value":"no"}}]},
        \\  "properties":[{"value":{"type":"booleanOrUndefined","value":true},"name":"focusable"},7,{"name":"level","value":{"type":"integer","value":2}},
        \\   {"name":"valuemin","value":{"type":"number","value":0.5}},{"name":"live","value":"polite"},{"value":{"type":"token"}}],
        \\  "role":{"type":"role","value":"heading"},"ignored":false,"nodeId":"1","frameId":"F1","parentId":"0"},
        \\ "not a node",
        \\ {"nodeId":"2","ignored":true,"ignoredReasons":[{"name":"uninteresting","value":{"type":"boolean","value":true}}],"role":{"type":"role","value":7},"description":"plain","value":{"type":"string"},"backendDOMNodeId":0},
        \\ {"nodeId":3,"ignored":1,"role":"button","backendDOMNodeId":1.5,"properties":{},"childIds":"2"}]},"sessionId":"S"}
    ;
    const answer = try readAnswer(arena, text);
    const nodes = answer.nodes.?;
    try std.testing.expectEqual(@as(usize, 3), nodes.len);
    const first = nodes[0];
    try std.testing.expectEqualStrings("1", first.node_id);
    try std.testing.expect(!first.ignored);
    try std.testing.expectEqualStrings("heading", first.role.?);
    try std.testing.expectEqualStrings("Title", first.name.string().?);
    try std.testing.expect(!first.value.object and !first.description.object);
    // The object properties, in order; a property whose value is no object
    // reads undefined, as one with no value.
    try std.testing.expectEqual(@as(usize, 5), first.properties.len);
    try std.testing.expectEqualStrings("focusable", first.properties[0].name);
    try std.testing.expect(first.properties[0].value.?.bool);
    try std.testing.expectEqual(@as(i64, 2), first.properties[1].value.?.integer);
    try std.testing.expectEqual(@as(f64, 0.5), first.properties[2].value.?.float);
    try std.testing.expectEqualStrings("live", first.properties[3].name);
    try std.testing.expect(first.properties[3].value == null);
    try std.testing.expectEqualStrings("", first.properties[4].name);
    try std.testing.expect(first.properties[4].value == null);
    try std.testing.expectEqual(@as(usize, 2), first.child_ids.len);
    try std.testing.expectEqualStrings("x", first.child_ids[1]);
    try std.testing.expectEqual(@as(?i64, 7), first.backend_node_id);
    // A role whose value is no string; an AXValue with no value; a zero
    // backendDOMNodeId names no node.
    try std.testing.expect(nodes[1].ignored and nodes[1].role == null);
    try std.testing.expect(!nodes[1].description.object);
    try std.testing.expect(nodes[1].value.object and nodes[1].value.value == null);
    try std.testing.expect(nodes[1].backend_node_id == null);
    // Wrong types read as undefined (`!!1` is true).
    try std.testing.expectEqualStrings("", nodes[2].node_id);
    try std.testing.expect(nodes[2].ignored and nodes[2].role == null and nodes[2].backend_node_id == null);
    try std.testing.expect(nodes[2].properties.len == 0 and nodes[2].child_ids.len == 0);

    // The error answer: its message, or "error".
    try std.testing.expectEqualStrings("Frame not found", (try readAnswer(arena, "{\"id\":1,\"error\":{\"code\":-32000,\"message\":\"Frame not found\"}}")).failed);
    try std.testing.expectEqualStrings("error", (try readAnswer(arena, "{\"error\":{\"message\":5},\"id\":1}")).failed);
    try std.testing.expectEqualStrings("error", (try readAnswer(arena, "{\"error\":\"x\",\"result\":{\"nodes\":[]}}")).failed);
    // No nodes array: no tree.
    try std.testing.expect((try readAnswer(arena, "{\"id\":1,\"result\":{}}")).nodes == null);
    try std.testing.expect((try readAnswer(arena, "{\"id\":1,\"result\":{\"nodes\":{}}}")).nodes == null);
    try std.testing.expect((try readAnswer(arena, "{\"id\":1,\"result\":[]}")).nodes == null);
    // Not one JSON object: an error.
    try std.testing.expectError(error.UnexpectedToken, readAnswer(arena, "[]"));
    try std.testing.expectError(error.UnexpectedEndOfInput, readAnswer(arena, "{\"id\":1,"));
}

test "readAnswer decodes every string escape exactly as std.json does, case by case" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // Each a JSON string's text: \uXXXX in both cases, a surrogate pair, \/,
    // the short escapes, NUL, raw UTF-8, and plain letters escaped.
    const cases = [_][]const u8{
        "\"plain\"",
        "\"caf\\u00e9\"",
        "\"\\u00E9\\u4e2D\"",
        "\"\\ud83d\\ude00 smile\"",
        "\"a\\/b\"",
        "\"\\\"q\\\\ \\b\\f\\n\\r\\t\"",
        "\"nul\\u0000end\"",
        "\"raw caf\xc3\xa9 \xf0\x9f\x98\x80\"",
        "\"\\u0041\\u0062c\"",
    };
    for (cases) |case| {
        const want = try std.json.parseFromSliceLeaky(std.json.Value, arena, case, .{});
        const text = try std.fmt.allocPrint(arena, "{{\"result\":{{\"nodes\":[{{\"nodeId\":{s},\"name\":{{\"value\":{s}}},\"properties\":[{{\"name\":{s},\"value\":{{\"value\":{s}}}}}],\"childIds\":[{s}]}}]}}}}", .{ case, case, case, case, case });
        const node = (try readAnswer(arena, text)).nodes.?[0];
        try std.testing.expectEqualStrings(want.string, node.node_id);
        try std.testing.expectEqualStrings(want.string, node.name.string().?);
        try std.testing.expectEqualStrings(want.string, node.properties[0].name);
        try std.testing.expectEqualStrings(want.string, node.properties[0].value.?.string);
        try std.testing.expectEqualStrings(want.string, node.child_ids[0]);
    }
    // A key spelled with an escape is that key.
    const keyed = (try readAnswer(arena, "{\"result\":{\"nod\\u0065s\":[{\"node\\u0049d\":\"7\"}]}}")).nodes.?;
    try std.testing.expectEqualStrings("7", keyed[0].node_id);
    // A lone surrogate is an error for std.json and the reader alike.
    try std.testing.expectError(error.SyntaxError, std.json.parseFromSliceLeaky(std.json.Value, arena, "\"\\ud83d\"", .{}));
    try std.testing.expectError(error.SyntaxError, readAnswer(arena, "{\"result\":{\"nodes\":[{\"nodeId\":\"\\ud83d\"}]}}"));
}

/// A getFullAXTree answer of `count` nodes as Crane's CDP encoder writes
/// one: every key the domain sends, the name's sources, chromeRole,
/// ignoredReasons, parentId and frameId among them (tests).
fn sampleAnswer(arena: Allocator, count: usize) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(arena, "{\"id\":7,\"result\":{\"nodes\":[");
    for (0..count) |i| {
        if (i != 0) try out.append(arena, ',');
        try out.print(arena, "{{\"nodeId\":\"{d}\",\"ignored\":{s},", .{ i + 1, if (i % 7 == 3) "true" else "false" });
        if (i % 7 == 3) try out.appendSlice(arena, "\"ignoredReasons\":[{\"name\":\"uninteresting\",\"value\":{\"type\":\"boolean\",\"value\":true}}],");
        try out.print(arena, "\"role\":{{\"type\":\"role\",\"value\":\"{s}\"}},\"chromeRole\":{{\"type\":\"internalRole\",\"value\":{d}}},", .{ if (i % 3 == 0) "paragraph" else "StaticText", 100 + i % 50 });
        try out.print(arena, "\"name\":{{\"type\":\"computedString\",\"value\":\"item {d} of the \\\"list\\\"\",\"sources\":[{{\"type\":\"relatedElement\",\"attribute\":\"aria-labelledby\"}},{{\"type\":\"attribute\",\"attribute\":\"aria-label\",\"superseded\":true}},{{\"type\":\"contents\",\"value\":{{\"type\":\"computedString\",\"value\":\"item {d} [a] {{b}}\"}}}},{{\"type\":\"attribute\",\"attribute\":\"title\"}}]}},", .{ i, i });
        try out.print(arena, "\"properties\":[{{\"name\":\"focusable\",\"value\":{{\"type\":\"booleanOrUndefined\",\"value\":{s}}}}},{{\"name\":\"level\",\"value\":{{\"type\":\"integer\",\"value\":{d}}}}}],", .{ if (i % 5 == 0) "true" else "false", 1 + i % 6 });
        try out.print(arena, "\"childIds\":[\"{d}\"],\"backendDOMNodeId\":{d},\"parentId\":\"{d}\",\"frameId\":\"6F5A2C0E9B1D4E7F8A3B2C1D0E9F8A7B\"}}", .{ i + 2, 1000 + i, i });
    }
    try out.appendSlice(arena, "]},\"sessionId\":\"8D2E1F3A4B5C6D7E8F9A0B1C2D3E4F5A\"}");
    return out.items;
}

test "readAnswer passes over the values Puppeteer never reads without tokenizing them: most of a getFullAXTree answer's bytes" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const text = try sampleAnswer(arena, 300);
    var stats: ReadStats = .{};
    const nodes = (try readAnswerStats(arena, text, &stats)).nodes.?;
    try std.testing.expectEqual(@as(usize, 300), nodes.len);
    try std.testing.expectEqualStrings("item 5 of the \"list\"", nodes[5].name.string().?);
    if (stats.skipped_bytes * 2 < text.len) std.debug.print("readAnswer: {d} of {d} bytes skipped untokenized, {d} decoded\n", .{ stats.skipped_bytes, text.len, stats.decoded_bytes });
    // Most bytes are values Puppeteer never reads (sources, chromeRole,
    // ignoredReasons, parentId, frameId, each AXValue's type): passed over,
    // never tokenized ...
    try std.testing.expect(stats.skipped_bytes * 2 >= text.len);
    // ... and what is decoded is the rest at most.
    try std.testing.expect(stats.decoded_bytes + stats.skipped_bytes <= text.len);
}
