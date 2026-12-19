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
//! "Mison: A Fast JSON Parser for Data Analytics", VLDB 2017). Puppeteer
//! JSON.parses the whole message; building JSON values of it here (an object
//! map per object, every string copied) was 72-76% of the snapshot's cost
//! over the tree. What is skipped is passed over by its structure, never
//! tokenized (`Reader`: On-demand's skip, and its contract); what is read is
//! decoded by std.json. Strings point into the text, which the caller keeps
//! for as long as the tree.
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
// The answer's text, read by its structure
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
/// (those, and everything else, are in `arena`); what is read is decoded as
/// std.json decodes it. What is skipped is passed over by its structure
/// (`Reader`: the On-demand contract). Text that is not one JSON object is an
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
    var reader: Reader = .{ .arena = arena, .text = text, .stats = stats };
    return answerOf(arena, &reader);
}

/// Read a JSON array of AXNodes (`text`, as an answer's `result.nodes`):
/// its object items, in order.
pub fn readNodes(arena: Allocator, text: []const u8) ReadError![]const Payload {
    var stats: ReadStats = .{};
    var reader: Reader = .{ .arena = arena, .text = text, .stats = &stats };
    return nodesOf(arena, &reader);
}

// The fields read, over either source: `Reader` (the answer's structure) or,
// in tests, `ScannerReader` (std.json's scanner, every byte tokenized: the
// reference the reader is checked against).

fn answerOf(arena: Allocator, r: anytype) ReadError!Answer {
    if (!try r.beginDocument(.object)) return error.UnexpectedToken;
    var nodes: ?[]const Payload = null;
    var failed: ?[]const u8 = null;
    var members: Members = .{};
    while (try r.key(&members)) |k| {
        if (eql(k, "error")) {
            failed = try readError(r);
        } else if (eql(k, "result")) {
            nodes = try readResult(arena, r);
        } else try r.skipValue();
    }
    try r.endDocument();
    if (failed) |message| return .{ .failed = message };
    return .{ .nodes = nodes };
}

fn nodesOf(arena: Allocator, r: anytype) ReadError![]const Payload {
    const nodes = (try readNodeArray(arena, r)) orelse return error.UnexpectedToken;
    try r.endDocument();
    return nodes;
}

fn readError(r: anytype) ReadError![]const u8 {
    var message: []const u8 = "error";
    if (!try r.enterObject()) return message;
    var members: Members = .{};
    while (try r.key(&members)) |k| {
        if (eql(k, "message")) {
            message = (try r.readString()) orelse "error";
        } else try r.skipValue();
    }
    return message;
}

fn readResult(arena: Allocator, r: anytype) ReadError!?[]const Payload {
    var nodes: ?[]const Payload = null;
    if (!try r.enterObject()) return null;
    var members: Members = .{};
    while (try r.key(&members)) |k| {
        if (eql(k, "nodes")) {
            nodes = try readNodeArray(arena, r);
        } else try r.skipValue();
    }
    return nodes;
}

/// The next value's object items as AXNodes, or null (skipped) when it is
/// not an array.
fn readNodeArray(arena: Allocator, r: anytype) ReadError!?[]const Payload {
    if (!try r.enterArray()) return null;
    var nodes: std.ArrayList(Payload) = .empty;
    var items: Items = .{};
    while (try r.more(&items)) {
        if (!try r.enterObject()) continue;
        try nodes.append(arena, try readNode(arena, r));
    }
    return nodes.items;
}

/// An AXNode's fields; its '{' is read.
fn readNode(arena: Allocator, r: anytype) ReadError!Payload {
    var node: Payload = .{};
    var members: Members = .{};
    while (try r.key(&members)) |k| {
        if (eql(k, "nodeId")) {
            node.node_id = (try r.readString()) orelse "";
        } else if (eql(k, "ignored")) {
            node.ignored = truthy(try r.readValue());
        } else if (eql(k, "role")) {
            node.role = (try readAXValue(r)).string();
        } else if (eql(k, "name")) {
            node.name = try readAXValue(r);
        } else if (eql(k, "value")) {
            node.value = try readAXValue(r);
        } else if (eql(k, "description")) {
            node.description = try readAXValue(r);
        } else if (eql(k, "properties")) {
            node.properties = try readProperties(arena, r);
        } else if (eql(k, "childIds")) {
            node.child_ids = try readChildIds(arena, r);
        } else if (eql(k, "backendDOMNodeId")) {
            const id = try r.readValue();
            node.backend_node_id = if (id == .integer and id.integer != 0) id.integer else null;
        } else try r.skipValue();
    }
    return node;
}

/// An AXValue: its `value` (its `type`, `sources` and `relatedNodes`
/// skipped).
fn readAXValue(r: anytype) ReadError!AXValue {
    var out: AXValue = .{};
    if (!try r.enterObject()) return out;
    out.object = true;
    var members: Members = .{};
    while (try r.key(&members)) |k| {
        if (eql(k, "value")) {
            out.value = try r.readValue();
        } else try r.skipValue();
    }
    return out;
}

fn readProperties(arena: Allocator, r: anytype) ReadError![]const Property {
    if (!try r.enterArray()) return &.{};
    var list: std.ArrayList(Property) = .empty;
    var items: Items = .{};
    while (try r.more(&items)) {
        if (!try r.enterObject()) continue;
        var property: Property = .{};
        var members: Members = .{};
        while (try r.key(&members)) |k| {
            if (eql(k, "name")) {
                property.name = (try r.readString()) orelse "";
            } else if (eql(k, "value")) {
                // The AXValue's own value; undefined when it is not an
                // object.
                const v = try readAXValue(r);
                property.value = if (v.object) v.value else null;
            } else try r.skipValue();
        }
        try list.append(arena, property);
    }
    return list.items;
}

fn readChildIds(arena: Allocator, r: anytype) ReadError![]const []const u8 {
    if (!try r.enterArray()) return &.{};
    var ids: std.ArrayList([]const u8) = .empty;
    var items: Items = .{};
    while (try r.more(&items)) {
        if (try r.readString()) |id| try ids.append(arena, id);
    }
    return ids.items;
}

/// Where an object's members are: before its first, or after one.
const Members = struct { first: bool = true };
/// Where an array's items are: before its first, or after one.
const Items = struct { first: bool = true };

/// The answer's text read by its STRUCTURE (GitHub #618): the values
/// Puppeteer's AXNode reads are decoded as std.json decodes them; every
/// other value - name sources, chromeRole, ignoredReasons, parentId,
/// frameId, each AXValue's type, most of an answer's bytes - is passed over
/// without being tokenized, 16 bytes at a time to the next byte that
/// matters (a quote, a bracket, a backslash), its depth counted. This is
/// the skip of On-demand JSON (Keiser and Lemire, "On-demand JSON: A better
/// way to parse documents?", Software: Practice and Experience 54(6), 2024),
/// whose structural characters are simdjson's stage 1 (Langdale and Lemire,
/// "Parsing Gigabytes of JSON per Second", VLDB Journal 28(6), 2019), done
/// in one pass with no index: a getFullAXTree answer is read once, and
/// a fifth of it is decoded.
///
/// ITS CONTRACT IS ON-DEMAND'S, NOT A VALIDATOR'S. A value the reader
/// decodes is checked by std.json in full. A value it passes over is
/// checked for STRUCTURE only: its brackets balance and pair, its strings
/// end, their escapes are JSON's and hold no control byte, a scalar is made
/// of a scalar's bytes - but its commas, colons, number grammar and UTF-8
/// are not checked, so text std.json refuses can read as an answer when
/// the fault is inside a skipped value. The answers it reads are Crane's
/// own CDP encoder's (json_rpc.Compiled, which Debug builds check against
/// std.json.Stringify) and Chrome's; whatever it is given, a fault is an
/// error or the same answer, never a read out of bounds (the byte-flip fuzz
/// below). Use std.json to validate.
const Reader = struct {
    arena: Allocator,
    text: []const u8,
    at: usize = 0,
    stats: *ReadStats,

    /// Nesting a skipped value may have: deeper is an error.
    const max_depth = 1024;

    /// The next byte that is not JSON whitespace (`at` moves to it).
    fn peek(self: *Reader) ReadError!u8 {
        while (self.at < self.text.len) : (self.at += 1) {
            switch (self.text[self.at]) {
                ' ', '\t', '\n', '\r' => {},
                else => |c| return c,
            }
        }
        return error.UnexpectedEndOfInput;
    }

    fn beginDocument(self: *Reader, comptime kind: enum { object, array }) ReadError!bool {
        if (try self.peek() != (if (kind == .object) '{' else '[')) return false;
        self.at += 1;
        return true;
    }

    /// After the document's value: whitespace, then its end.
    fn endDocument(self: *Reader) ReadError!void {
        _ = self.peek() catch |err| switch (err) {
            error.UnexpectedEndOfInput => return,
            else => return err,
        };
        return error.SyntaxError;
    }

    /// The object's next key (its ':' taken), or null at its '}' (taken).
    fn key(self: *Reader, members: *Members) ReadError!?[]const u8 {
        var c = try self.peek();
        if (c == '}') {
            self.at += 1;
            return null;
        }
        if (!members.first) {
            if (c != ',') return error.SyntaxError;
            self.at += 1;
            c = try self.peek();
        }
        members.first = false;
        if (c != '"') return error.SyntaxError;
        const start = self.at;
        try self.passString();
        const token = self.text[start..self.at];
        // A key with no escape is its bytes; one with an escape decoded.
        const name = if (std.mem.indexOfScalar(u8, token, '\\') == null) token[1 .. token.len - 1] else try self.decodeString(token);
        if (try self.peek() != ':') return error.SyntaxError;
        self.at += 1;
        return name;
    }

    /// Whether the array has another item (false: its ']', taken).
    fn more(self: *Reader, items: *Items) ReadError!bool {
        const c = try self.peek();
        if (c == ']') {
            self.at += 1;
            return false;
        }
        if (!items.first) {
            if (c != ',') return error.SyntaxError;
            self.at += 1;
        }
        items.first = false;
        return true;
    }

    /// Whether the next value is an object ('{' taken); if not, skipped.
    fn enterObject(self: *Reader) ReadError!bool {
        if (try self.peek() != '{') {
            try self.skipValue();
            return false;
        }
        self.at += 1;
        return true;
    }

    /// Whether the next value is an array ('[' taken); if not, skipped.
    fn enterArray(self: *Reader) ReadError!bool {
        if (try self.peek() != '[') {
            try self.skipValue();
            return false;
        }
        self.at += 1;
        return true;
    }

    /// The next value, passed over by its structure.
    fn skipValue(self: *Reader) ReadError!void {
        _ = try self.peek();
        const start = self.at;
        try self.passValue();
        if (builtin.mode == .debug) self.stats.skipped_bytes += self.at - start;
    }

    fn passValue(self: *Reader) ReadError!void {
        switch (self.text[self.at]) {
            '"' => try self.passString(),
            '{', '[' => try self.passContainer(),
            else => try self.passScalar(),
        }
    }

    /// From a string's opening quote to past its closing one. Its escapes
    /// are JSON's (`\uXXXX` with four hex digits) and it holds no control
    /// byte; its UTF-8 is not checked.
    fn passString(self: *Reader) ReadError!void {
        const t = self.text;
        var i = self.at + 1;
        while (true) {
            i = nextInString(t, i) orelse return error.UnexpectedEndOfInput;
            switch (t[i]) {
                '"' => {
                    self.at = i + 1;
                    return;
                },
                '\\' => i = try escapeEnd(t, i),
                else => return error.SyntaxError,
            }
        }
    }

    /// From an object's or an array's opening bracket to past its closing
    /// one: each closing bracket the kind its opening one was, every string
    /// passed as `passString` passes it, a backslash outside a string an
    /// error.
    fn passContainer(self: *Reader) ReadError!void {
        const t = self.text;
        // One bit per open level: set for an object.
        var kinds: [max_depth / 8]u8 = undefined;
        var depth: usize = 0;
        var i = self.at;
        while (true) {
            i = nextStructural(t, i) orelse return error.UnexpectedEndOfInput;
            const c = t[i];
            switch (c) {
                '"' => {
                    self.at = i;
                    try self.passString();
                    i = self.at;
                },
                '{', '[' => {
                    if (depth == max_depth) return error.SyntaxError;
                    const bit: u8 = @as(u8, 1) << @intCast(depth % 8);
                    if (c == '{') kinds[depth / 8] |= bit else kinds[depth / 8] &= ~bit;
                    depth += 1;
                    i += 1;
                },
                '}', ']' => {
                    // `depth` is 1 or more: the first byte is an opening
                    // bracket, and the level a closing one ends returns.
                    if (depth == 0) return error.SyntaxError;
                    depth -= 1;
                    const object = kinds[depth / 8] & (@as(u8, 1) << @intCast(depth % 8)) != 0;
                    if (object != (c == '}')) return error.SyntaxError;
                    i += 1;
                    if (depth == 0) {
                        self.at = i;
                        return;
                    }
                },
                // A backslash outside a string.
                else => return error.SyntaxError,
            }
        }
    }

    /// A number, true, false or null: a byte such a value starts with, then
    /// the bytes such values are made of (its grammar is not checked).
    fn passScalar(self: *Reader) ReadError!void {
        const t = self.text;
        var i = self.at;
        switch (t[i]) {
            '-', '0'...'9', 't', 'f', 'n' => {},
            else => return error.SyntaxError,
        }
        i += 1;
        while (i < t.len) : (i += 1) switch (t[i]) {
            '0'...'9', 'a'...'z', 'A'...'Z', '.', '+', '-' => {},
            else => break,
        };
        self.at = i;
    }

    /// The next value when a string (decoded as std.json decodes it), else
    /// skipped.
    fn readString(self: *Reader) ReadError!?[]const u8 {
        if (try self.peek() != '"') {
            try self.skipValue();
            return null;
        }
        return try self.stringValue();
    }

    fn stringValue(self: *Reader) ReadError![]const u8 {
        const start = self.at;
        try self.passString();
        const token = self.text[start..self.at];
        const body = token[1 .. token.len - 1];
        // Printable ASCII with no escape is what std.json decodes it to.
        if (printableAscii(body)) {
            if (builtin.mode == .debug) self.stats.decoded_bytes += token.len;
            return body;
        }
        return self.decodeString(token);
    }

    /// A string token (its quotes included), decoded by std.json's scanner:
    /// a string with no escape points into the text.
    fn decodeString(self: *Reader, token: []const u8) ReadError![]const u8 {
        if (builtin.mode == .debug) self.stats.decoded_bytes += token.len;
        var scanner = Scanner.initCompleteInput(self.arena, token);
        defer scanner.deinit();
        return switch (try scanner.nextAllocMax(self.arena, .alloc_if_needed, token.len)) {
            .string, .allocated_string => |s| s,
            else => error.UnexpectedToken,
        };
    }

    /// The next value as std.json reads it into a Value: its extent found
    /// by structure, then decoded by std.json in full.
    fn readValue(self: *Reader) ReadError!std.json.Value {
        if (try self.peek() == '"') return .{ .string = try self.stringValue() };
        const start = self.at;
        try self.passValue();
        const token = self.text[start..self.at];
        if (builtin.mode == .debug) self.stats.decoded_bytes += token.len;
        var scanner = Scanner.initCompleteInput(self.arena, token);
        defer scanner.deinit();
        const value = try valueOf(self.arena, &scanner);
        if (try scanner.next() != .end_of_document) return error.UnexpectedToken;
        return value;
    }
};

/// The next value as std.json reads it into a Value (`.alloc_if_needed`:
/// a string with no escape points into the text).
fn valueOf(arena: Allocator, scanner: *Scanner) ReadError!std.json.Value {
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

const ByteVector = @Vector(16, u8);

fn splat(c: u8) ByteVector {
    return @splat(c);
}

/// 1 where `cond` holds, else 0: compares joined as integers.
fn flags(cond: @Vector(16, bool)) ByteVector {
    return @select(u8, cond, splat(1), splat(0));
}

/// The first index from `i` holding a byte a string's skip stops at: a
/// quote, a backslash or a control byte.
fn nextInString(t: []const u8, from: usize) ?usize {
    var i = from;
    while (i + 16 <= t.len) : (i += 16) {
        const chunk: ByteVector = t[i..][0..16].*;
        const hits = flags(chunk == splat('"')) | flags(chunk == splat('\\')) | flags(chunk < splat(0x20));
        if (std.simd.firstTrue(hits != splat(0))) |k| return i + k;
    }
    while (i < t.len) : (i += 1) switch (t[i]) {
        '"', '\\', 0...0x1f => return i,
        else => {},
    };
    return null;
}

/// The first index from `i` holding a byte a container's skip stops at: a
/// quote, a bracket or a backslash.
fn nextStructural(t: []const u8, from: usize) ?usize {
    var i = from;
    while (i + 16 <= t.len) : (i += 16) {
        const chunk: ByteVector = t[i..][0..16].*;
        const hits = flags(chunk == splat('"')) | flags(chunk == splat('\\')) |
            flags(chunk == splat('[')) | flags(chunk == splat(']')) | flags(chunk == splat('{')) | flags(chunk == splat('}'));
        if (std.simd.firstTrue(hits != splat(0))) |k| return i + k;
    }
    while (i < t.len) : (i += 1) switch (t[i]) {
        '"', '\\', '{', '}', '[', ']' => return i,
        else => {},
    };
    return null;
}

/// Past the escape at `t[i]` (a backslash): `\"`, `\\`, `\/`, `\b`, `\f`,
/// `\n`, `\r`, `\t` or `\u` with four hex digits.
fn escapeEnd(t: []const u8, i: usize) ReadError!usize {
    if (i + 1 >= t.len) return error.UnexpectedEndOfInput;
    switch (t[i + 1]) {
        '"', '\\', '/', 'b', 'f', 'n', 'r', 't' => return i + 2,
        'u' => {
            if (i + 6 > t.len) return error.UnexpectedEndOfInput;
            for (t[i + 2 .. i + 6]) |h| if (!std.ascii.isHex(h)) return error.SyntaxError;
            return i + 6;
        },
        else => return error.SyntaxError,
    }
}

fn printableAscii(text: []const u8) bool {
    for (text) |c| if (c < 0x20 or c > 0x7e or c == '\\') return false;
    return true;
}

/// The reference the reader is checked against (tests): std.json's
/// scanner, every byte tokenized - batch 1's reader, with one fix the fuzz
/// found: the scanner's peekNextTokenType names a closing bracket without
/// checking it closes what is open, and its skipValue of a closing token is
/// unreachable, so a value expected where `}`, `]` or the end stood panicked
/// (in batch 1's production reader too, on such text). Here that is an
/// error, as `Reader` makes it.
const ScannerReader = struct {
    arena: Allocator,
    scanner: Scanner,

    /// The next token's type, when it can start a value.
    fn valueType(self: *ScannerReader) ReadError!std.json.TokenType {
        return switch (try self.scanner.peekNextTokenType()) {
            .object_end, .array_end, .end_of_document => error.UnexpectedToken,
            else => |t| t,
        };
    }

    fn beginDocument(self: *ScannerReader, comptime kind: enum { object, array }) ReadError!bool {
        if (kind == .object) return try self.scanner.next() == .object_begin;
        return self.enterArray();
    }

    fn endDocument(self: *ScannerReader) ReadError!void {
        if (try self.scanner.next() != .end_of_document) return error.UnexpectedToken;
    }

    fn key(self: *ScannerReader, _: *Members) ReadError!?[]const u8 {
        return switch (try self.scanner.nextAllocMax(self.arena, .alloc_if_needed, self.scanner.input.len)) {
            .object_end => null,
            .string, .allocated_string => |s| s,
            else => error.UnexpectedToken,
        };
    }

    fn more(self: *ScannerReader, _: *Items) ReadError!bool {
        switch (try self.scanner.peekNextTokenType()) {
            .array_end => {
                _ = try self.scanner.next();
                return false;
            },
            .object_end, .end_of_document => return error.UnexpectedToken,
            else => return true,
        }
    }

    fn enterObject(self: *ScannerReader) ReadError!bool {
        if (try self.valueType() != .object_begin) {
            try self.scanner.skipValue();
            return false;
        }
        _ = try self.scanner.next();
        return true;
    }

    fn enterArray(self: *ScannerReader) ReadError!bool {
        if (try self.valueType() != .array_begin) {
            try self.scanner.skipValue();
            return false;
        }
        _ = try self.scanner.next();
        return true;
    }

    fn skipValue(self: *ScannerReader) ReadError!void {
        _ = try self.valueType();
        try self.scanner.skipValue();
    }

    fn readString(self: *ScannerReader) ReadError!?[]const u8 {
        if (try self.valueType() != .string) {
            try self.scanner.skipValue();
            return null;
        }
        return switch (try self.scanner.nextAllocMax(self.arena, .alloc_if_needed, self.scanner.input.len)) {
            .string, .allocated_string => |s| s,
            else => error.UnexpectedToken,
        };
    }

    fn readValue(self: *ScannerReader) ReadError!std.json.Value {
        _ = try self.valueType();
        return valueOf(self.arena, &self.scanner);
    }
};

/// `readAnswer` by the reference (tests).
fn referenceAnswer(arena: Allocator, text: []const u8) ReadError!Answer {
    var reader: ScannerReader = .{ .arena = arena, .scanner = Scanner.initCompleteInput(arena, text) };
    defer reader.scanner.deinit();
    return answerOf(arena, &reader);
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

/// `answer` as JSON text: two answers are the same when these are (tests).
fn answerText(arena: Allocator, answer: Answer) ![]const u8 {
    return std.json.Stringify.valueAlloc(arena, answer, .{});
}

/// A reading: the answer's JSON text, or the error's name (tests).
fn readingOf(arena: Allocator, text: []const u8, comptime reference: bool) ![]const u8 {
    const answer = (if (reference) referenceAnswer(arena, text) else readAnswer(arena, text)) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return std.fmt.allocPrint(arena, "error.{s}", .{@errorName(err)}),
    };
    return answerText(arena, answer);
}

test "the reader reads every answer above as std.json's scanner reads it" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const texts = [_][]const u8{
        try sampleAnswer(arena, 40),
        "{\"id\":4,\"result\":{\"other\":[1,{\"a\":[]}],\"nodes\":[{\"childIds\":[\"2\",\"x\",3],\"backendDOMNodeId\":7,\"name\":{\"value\":\"T\",\"sources\":[{\"v\":\"[{\\\"\"}]},\"properties\":[{\"value\":{\"value\":true},\"name\":\"focusable\"},7,{\"value\":{\"type\":\"token\"}}],\"role\":{\"value\":\"heading\"},\"ignored\":false,\"nodeId\":\"1\"},\"not a node\",{\"nodeId\":3,\"ignored\":1,\"role\":\"button\",\"backendDOMNodeId\":1.5,\"properties\":{},\"childIds\":\"2\"}]},\"sessionId\":\"S\"}",
        "{\"id\":1,\"error\":{\"code\":-32000,\"message\":\"Frame not found\"}}",
        "{\"error\":{\"message\":5},\"id\":1}",
        "{\"error\":\"x\",\"result\":{\"nodes\":[]}}",
        "{\"id\":1,\"result\":{}}",
        "{\"id\":1,\"result\":{\"nodes\":{}}}",
        "{\"id\":1,\"result\":[]}",
        " \t\n{ \"result\" : { \"nodes\" : [ { \"nodeId\" : \"1\" , \"name\" : { \"value\" : [ 1 , { \"a\" : null } ] } } ] } } \r\n",
        "{\"result\":{\"nod\\u0065s\":[{\"node\\u0049d\":\"7\",\"ign\\\"ored\":true}]}}",
        "{\"result\":{\"nodes\":[{\"nodeId\":\"caf\\u00e9 \\ud83d\\ude00\",\"name\":{\"value\":\"raw caf\xc3\xa9\"},\"properties\":[{\"name\":\"a\\/b\",\"value\":{\"value\":-1.5e3}}]}]}}",
        "[]",
        "{\"id\":1,",
        "",
        "{\"result\":{\"nodes\":[{\"nodeId\":\"\\ud83d\"}]}}",
        "{\"result\":{\"nodes\":[]}} x",
        "{\"result\":{\"nodes\":[]},}",
        "{\"result\":{\"nodes\":[1,]}}",
        "{\"result\" {\"nodes\":[]}}",
    };
    for (texts) |text| {
        const want = try readingOf(arena, text, true);
        const got = try readingOf(arena, text, false);
        if (!std.mem.eql(u8, want, got)) std.debug.print("text: {s}\n reference: {s}\n reader:    {s}\n", .{ text, want, got });
        try std.testing.expectEqualStrings(want, got);
    }
}

test "the reader passes over a skipped value's quotes, escapes and brackets at every offset of its 16-byte steps" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const tails = [_][]const u8{ "\\\"", "\\\\", "\\\\\\\"", "\\u005d", "]", "}", "[{", "\\/" };
    for (0..40) |pad| for (tails) |tail| {
        const filler = try arena.alloc(u8, pad);
        @memset(filler, 'a');
        const text = try std.fmt.allocPrint(arena, "{{\"skip\":[\"{s}{s}\",{{\"k\":\"{s}{s}\"}}],\"result\":{{\"nodes\":[{{\"nodeId\":\"{s}{s}\"}}]}}}}", .{ filler, tail, tail, filler, filler, tail });
        const want = try readingOf(arena, text, true);
        const got = try readingOf(arena, text, false);
        try std.testing.expectEqualStrings(want, got);
    };
}

test "every proper prefix of an answer is an error, never a read past its end" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const text = try sampleAnswer(arena, 3);
    for (0..text.len) |n| {
        if (readAnswer(arena, text[0..n])) |_| {
            std.debug.print("a prefix of {d} bytes read as an answer\n", .{n});
            return error.TestUnexpectedResult;
        } else |err| if (err == error.OutOfMemory) return err;
    }
}

test "the On-demand contract: a fault std.json refuses inside a skipped value reads as the answer, outside one it is an error" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // Inside a skipped value: a missing comma, a bad number, invalid UTF-8.
    for ([_][]const u8{ "[1 2]", "{\"a\" 1}", "01.", "\"\xff\"" }) |fault| {
        const text = try std.fmt.allocPrint(arena, "{{\"x\":{s},\"result\":{{\"nodes\":[{{\"nodeId\":\"1\"}}]}}}}", .{fault});
        try std.testing.expect(std.mem.startsWith(u8, try readingOf(arena, text, true), "error."));
        try std.testing.expectEqualStrings("{\"nodes\":[{\"node_id\":\"1\",\"ignored\":false,\"role\":null,\"name\":{\"object\":false,\"value\":null},\"value\":{\"object\":false,\"value\":null},\"description\":{\"object\":false,\"value\":null},\"properties\":[],\"child_ids\":[],\"backend_node_id\":null}]}", try readingOf(arena, text, false));
    }
    // Its structure is checked: unpaired brackets, an unended string, a bad
    // escape, a control byte, a backslash outside a string.
    for ([_][]const u8{ "[1}", "{\"a\":[}", "\"abc", "\"\\x\"", "\"a\x01\"", "[\\]", "[1,{]" }) |fault| {
        const text = try std.fmt.allocPrint(arena, "{{\"x\":{s},\"result\":{{\"nodes\":[]}}}}", .{fault});
        try std.testing.expect(std.mem.startsWith(u8, try readingOf(arena, text, false), "error."));
    }
}

/// Fuzz: a random answer (tests). Each skipped member's value range is put
/// in `skipped`.
const Generator = struct {
    random: std.Random,
    arena: Allocator,
    out: std.ArrayList(u8) = .empty,
    skipped: std.ArrayList([2]usize) = .empty,

    fn ws(g: *Generator) !void {
        if (g.random.uintLessThan(u8, 8) == 0) try g.out.appendSlice(g.arena, (" \t\n\r")[0 .. g.random.uintLessThan(usize, 4) + 1]);
    }

    fn string(g: *Generator) !void {
        return g.stringAfter("");
    }

    /// A random string starting with `prefix` (an object's keys are made
    /// unique by theirs: std.json refuses a repeated key in a value it reads).
    fn stringAfter(g: *Generator, prefix: []const u8) !void {
        const pieces = [_][]const u8{ "a", "Zz", " ", "\\\"", "\\\\", "\\/", "\\n", "\\u00e9", "\\uD83D\\uDE00", "[", "]", "{", "}", ",", ":", "\xc3\xa9", "0123456789abcdef" };
        try g.out.append(g.arena, '"');
        try g.out.appendSlice(g.arena, prefix);
        for (0..g.random.uintLessThan(usize, 12)) |_| try g.out.appendSlice(g.arena, pieces[g.random.uintLessThan(usize, pieces.len)]);
        try g.out.append(g.arena, '"');
    }

    fn value(g: *Generator, depth: usize) !void {
        try g.ws();
        switch (g.random.uintLessThan(u8, if (depth > 3) 5 else 7)) {
            0 => try g.string(),
            1 => try g.out.print(g.arena, "{d}", .{g.random.int(i32)}),
            2 => try g.out.print(g.arena, "{d}.{d}e-{d}", .{ g.random.uintLessThan(u16, 100), g.random.int(u8), g.random.uintLessThan(u8, 5) }),
            3 => try g.out.appendSlice(g.arena, (&[_][]const u8{ "true", "false", "null" })[g.random.uintLessThan(usize, 3)]),
            4 => try g.string(),
            5 => {
                try g.out.append(g.arena, '[');
                for (0..g.random.uintLessThan(usize, 4)) |i| {
                    if (i != 0) try g.out.append(g.arena, ',');
                    try g.value(depth + 1);
                }
                try g.ws();
                try g.out.append(g.arena, ']');
            },
            else => {
                try g.out.append(g.arena, '{');
                for (0..g.random.uintLessThan(usize, 4)) |i| {
                    if (i != 0) try g.out.append(g.arena, ',');
                    try g.ws();
                    try g.stringAfter((&[_][]const u8{ "0", "1", "2", "3" })[i]);
                    try g.out.append(g.arena, ':');
                    try g.value(depth + 1);
                }
                try g.ws();
                try g.out.append(g.arena, '}');
            },
        }
        try g.ws();
    }

    /// A member no read takes: its value's range recorded.
    fn skippedMember(g: *Generator) !void {
        const names = [_][]const u8{ "sources", "chromeRole", "parentId", "frameId", "ignoredReasons", "type", "x" };
        try g.out.print(g.arena, "\"{s}\":", .{names[g.random.uintLessThan(usize, names.len)]});
        try g.ws();
        const start = g.out.items.len;
        try g.value(0);
        try g.skipped.append(g.arena, .{ start, g.out.items.len });
    }

    fn axValue(g: *Generator) !void {
        if (g.random.uintLessThan(u8, 6) == 0) return g.value(2);
        try g.out.append(g.arena, '{');
        try g.out.appendSlice(g.arena, "\"type\":\"computedString\",");
        if (g.random.boolean()) {
            try g.skippedMember();
            try g.out.append(g.arena, ',');
        }
        try g.out.appendSlice(g.arena, "\"value\":");
        try g.value(2);
        try g.out.append(g.arena, '}');
    }

    fn node(g: *Generator, n: usize) !void {
        try g.out.append(g.arena, '{');
        const fields = 9;
        var order: [fields]u8 = .{ 0, 1, 2, 3, 4, 5, 6, 7, 8 };
        g.random.shuffle(u8, &order);
        for (order, 0..) |field, i| {
            if (i != 0) try g.out.append(g.arena, ',');
            try g.ws();
            switch (field) {
                0 => try g.out.print(g.arena, "\"nodeId\":\"{d}\"", .{n}),
                1 => try g.out.appendSlice(g.arena, if (g.random.boolean()) "\"ignored\":true" else "\"ignored\":false"),
                2 => {
                    try g.out.appendSlice(g.arena, "\"role\":");
                    try g.axValue();
                },
                3 => {
                    try g.out.appendSlice(g.arena, "\"name\":");
                    try g.axValue();
                },
                4 => {
                    try g.out.appendSlice(g.arena, "\"properties\":[");
                    for (0..g.random.uintLessThan(usize, 4)) |k| {
                        if (k != 0) try g.out.append(g.arena, ',');
                        try g.out.appendSlice(g.arena, "{\"name\":");
                        try g.string();
                        try g.out.appendSlice(g.arena, ",\"value\":");
                        try g.axValue();
                        try g.out.append(g.arena, '}');
                    }
                    try g.out.append(g.arena, ']');
                },
                5 => try g.out.print(g.arena, "\"childIds\":[\"{d}\",\"{d}\"]", .{ n + 1, n + 2 }),
                6 => try g.out.print(g.arena, "\"backendDOMNodeId\":{d}", .{n * 3}),
                else => try g.skippedMember(),
            }
            try g.ws();
        }
        try g.out.append(g.arena, '}');
    }

    fn answer(g: *Generator) ![]const u8 {
        try g.out.appendSlice(g.arena, "{\"id\":3,");
        try g.skippedMember();
        try g.out.appendSlice(g.arena, ",\"result\":{\"nodes\":[");
        for (0..g.random.uintLessThan(usize, 6) + 1) |n| {
            if (n != 0) try g.out.append(g.arena, ',');
            try g.node(n);
        }
        try g.out.appendSlice(g.arena, "]},");
        try g.skippedMember();
        try g.out.append(g.arena, '}');
        return g.out.items;
    }
};

test "fuzz (seed 0x5eed0618): random answers read as std.json's scanner reads them; a byte flipped inside a skipped value reads as the scanner reads the text, or as the answer, or is an error" {
    var prng = std.Random.DefaultPrng.init(0x5eed0618);
    const random = prng.random();
    var flips: usize = 0;
    var flips_read: usize = 0;
    for (0..400) |_| {
        var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        var g: Generator = .{ .random = random, .arena = arena };
        const text = try g.answer();
        const original = try readingOf(arena, text, true);
        try std.testing.expect(!std.mem.startsWith(u8, original, "error."));
        try std.testing.expectEqualStrings(original, try readingOf(arena, text, false));
        // Flip one byte inside a skipped value, 20 times.
        for (0..20) |_| {
            const range = g.skipped.items[random.uintLessThan(usize, g.skipped.items.len)];
            if (range[1] == range[0]) continue;
            const flipped = try arena.dupe(u8, text);
            const at = range[0] + random.uintLessThan(usize, range[1] - range[0]);
            flipped[at] = random.int(u8);
            flips += 1;
            const got = try readingOf(arena, flipped, false);
            const reference = try readingOf(arena, flipped, true);
            if (std.mem.startsWith(u8, got, "error.")) {
                // An error only where std.json too refuses the text.
                if (!std.mem.startsWith(u8, reference, "error.")) std.debug.print("refused what std.json reads: {s}\n", .{flipped});
                try std.testing.expect(std.mem.startsWith(u8, reference, "error."));
                continue;
            }
            flips_read += 1;
            // What std.json reads, the same; else the answer it was.
            const want = if (std.mem.startsWith(u8, reference, "error.")) original else reference;
            if (!std.mem.eql(u8, want, got)) std.debug.print("flip at {d}: {s}\n", .{ at, flipped });
            try std.testing.expectEqualStrings(want, got);
        }
    }
    try std.testing.expect(flips > 4000 and flips_read > 0);
}
