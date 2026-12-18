//! window.find(): search the document's rendered text for a string and
//! select the match.
//!
//! No specification defines it. All three browsers ship it with one
//! signature - find(string, caseSensitive, backwards, wrap, wholeWord,
//! searchInFrames, showDialog), every argument optional (Blink
//! core/frame/window.idl, Gecko dom/webidl/Window.webidl, WebKit
//! page/DOMWindow.idl) - so golden rule 2's no-spec case applies: what they
//! do. The algorithm is Blink's (LocalDOMWindow::find -> Editor::FindString
//! -> Editor::FindRangeOfString -> FindBuffer::FindMatchInRange,
//! core/editing/editor.cc and core/editing/finder/find_buffer.cc at
//! chromium ff9fc9b21d25; reproduced, not copied), which WebKit's
//! DOMWindow::find -> Editor::findString shares:
//!
//!   - an empty string finds nothing; searchInFrames and showDialog are
//!     ignored (Blink: "FIXME (13016)"; WebKit ignores them too);
//!   - the search runs from the selection's end to the document's end
//!     (backwards: from its start to the selection's start, the last match),
//!     the whole document when there is no selection, and the whole document
//!     again when `wrap` is set and nothing was found;
//!   - the match is selected (base at its start, extent at its end), and
//!     a failed search leaves the selection alone; no selectstart fires
//!     (Blink FrameSelection::SetSelectionAndEndTyping, WebKit
//!     FrameSelection::setSelection: a selection set by the page);
//!   - the text searched is the rendered text, one inline formatting context
//!     at a time (a match never crosses a block), white space collapsed as
//!     CSS collapses it, a <br> a line feed, a replaced or ignored element
//!     (img, iframe, video, audio, script, style, a menu-list select, ...:
//!     FindBuffer::ShouldIgnoreContents) a character no string matches, and
//!     display:none, visibility other than visible, inert and
//!     content-visibility:hidden contents left out;
//!   - case-insensitive unless asked, curly quotes folded to straight ones and
//!     soft hyphens ignored on both sides (FoldQuoteMarksAndSoftHyphens);
//!     wholeWord requires a word boundary at both ends (TextSearcherIcu's
//!     IsWholeWordMatch).
//!
//! What Crane answers without layout (stated, golden rule 2's means): Blink
//! reads its blocks, collapsed white space and visibility off the layout tree
//! (OffsetMapping, LayoutBlockFlow). Crane reads them off computed style - a
//! new inline formatting context wherever an element's computed display is
//! not inline-level flow (block, inline-block, flex, grid, table parts, text
//! controls), white space per the parent's computed white-space-collapse,
//! "has a box" as computed display. Blink's ICU collation at primary strength
//! also folds diacritics ("FindInPageAsymmetricDiacriticSearch"); Crane folds
//! case only (Unicode default case folding of single code points). The
//! document's light tree is searched in tree order: text inside a shadow tree
//! is not (a Selection holds no range there), and slotted content is searched
//! where it sits in the light tree. SVG text renders only inside an <svg>
//! root's text content elements.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const infra = @import("infra");
const dom = @import("dom");
const NodeBase = dom.NodeBase;
const Keyword = dom.style.css.style_values.Keyword;

const Instance = runtime.Instance;
const log = std.log.scoped(.find_in_page);

const html_namespace = "http://www.w3.org/1999/xhtml";
const svg_namespace = "http://www.w3.org/2000/svg";

/// find()'s boolean arguments that change the search.
pub const Options = struct {
    case_sensitive: bool = false,
    backwards: bool = false,
    wrap: bool = false,
    whole_word: bool = false,
};

/// window.find(string, ...) for `window`: whether a match was found and
/// selected.
pub fn find(window: *Instance, string: []const u8, options: Options) bool {
    // Blink FindRangeOfString: "if (target.empty()) return nullptr".
    if (string.len == 0) return false;
    // LocalDOMWindow::find: "if (!IsCurrentlyDisplayedInFrame()) return false".
    const document = interfaces.Window.get_document(window) catch return false;
    if ((interfaces.Document.get_defaultView(document) catch null) == null) return false;
    const allocator = document.ctx.allocator;
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    return findIn(arena, document, string, options) catch |err| {
        log.debug("find: {}", .{err});
        return false;
    };
}

fn findIn(arena: std.mem.Allocator, document: *Instance, string: []const u8, options: Options) !bool {
    const pattern = try foldPattern(arena, string, options.case_sensitive);
    if (pattern.len == 0) return false;
    const document_node = dom.instance_bridge.getNodeBase(document) orelse return false;

    var collector = Collector{ .allocator = arena, .case_sensitive = options.case_sensitive };
    {
        // GitHub #597: every style the collection reads, through one reader
        // (closed before the selection moves).
        var styles = dom.style.engine.TreeStyleReader.init(document.ctx.allocator);
        defer styles.deinit();
        const styles_scope = styles.open(document);
        defer styles_scope.close();
        try collector.collect(document_node);
    }

    const selection = (try interfaces.Document.call_getSelection(document)) orelse return false;
    const reference = try referenceRange(selection);

    // FindRangeOfString: the search range is the selection's end to the
    // document's end (backwards: the document's start to the selection's
    // start), the whole document without a selection; then, when nothing
    // is found and `wrap` is set, the whole document.
    const found = search(&collector, pattern, options, reference) orelse
        (if (options.wrap and reference != null) search(&collector, pattern, options, null) else null) orelse
        return false;

    const start = collector.pos.items[found.start];
    const end = collector.pos.items[found.end - 1];
    const start_node = instanceOf(start.node.?) orelse return false;
    const end_node = instanceOf(end.node.?) orelse return false;
    // FindString: SetSelectionAndEndTyping(SetBaseAndExtent(match)).
    try interfaces.Selection.call_setBaseAndExtent(selection, start_node, start.start, end_node, end.end);
    return true;
}

/// The selection's range as boundary points, or null when it has none.
const Reference = struct { start: Point, end: Point };
const Point = struct { node: *NodeBase, offset: u32 };

fn referenceRange(selection: *Instance) !?Reference {
    if ((try interfaces.Selection.get_rangeCount(selection)) == 0) return null;
    const range = try interfaces.Selection.call_getRangeAt(selection, 0);
    const bounds = dom.range_boundaries.of(range) orelse return null;
    const start = dom.instance_bridge.getNodeBase(bounds.start_container) orelse return null;
    const end = dom.instance_bridge.getNodeBase(bounds.end_container) orelse return null;
    if (!start.isConnected() or !end.isConnected()) return null;
    return .{ .start = .{ .node = start, .offset = bounds.start_offset }, .end = .{ .node = end, .offset = bounds.end_offset } };
}

const Match = struct { start: usize, end: usize };

/// The first match at or after `reference`'s end (backwards: the last one
/// ending at or before its start), anywhere without a reference.
fn search(collector: *const Collector, pattern: []const u21, options: Options, reference: ?Reference) ?Match {
    const chars = collector.chars.items;
    if (pattern.len > chars.len) return null;
    var last: ?Match = null;
    var index: usize = 0;
    while (index + pattern.len <= chars.len) : (index += 1) {
        if (!std.mem.eql(u21, chars[index..][0..pattern.len], pattern)) continue;
        const match: Match = .{ .start = index, .end = index + pattern.len };
        if (!collector.validMatch(match)) continue;
        if (options.whole_word and !collector.wholeWord(match)) continue;
        if (options.backwards) {
            if (reference) |ref| {
                const end = collector.pos.items[match.end - 1];
                if (position(end.node.?, end.end, ref.start.node, ref.start.offset) == .after) break;
            }
            last = match;
            continue;
        }
        if (reference) |ref| {
            const start = collector.pos.items[match.start];
            if (position(start.node.?, start.start, ref.end.node, ref.end.offset) == .before) continue;
        }
        return match;
    }
    return last;
}

/// DOM's boundary point position over NodeBase links (both points are in
/// the document's tree).
fn position(node_a: *NodeBase, offset_a: u32, node_b: *NodeBase, offset_b: u32) dom.boundary_points.Position {
    return dom.boundary_points.position(BoundaryTree, node_a, offset_a, node_b, offset_b);
}

const BoundaryTree = struct {
    pub const Node = *NodeBase;
    pub fn parent(node: Node) ?Node {
        return node.parent_node;
    }
    pub fn index(node: Node) u32 {
        return @intCast(node.index());
    }
};

// ============================================================================
// Text
// ============================================================================

/// A buffer character's source: a span of a text node in UTF-16 code units,
/// or none for a character that stands for an element (a <br>'s line feed,
/// a replaced element) or a boundary.
const Pos = struct { node: ?*NodeBase, start: u32 = 0, end: u32 = 0 };

/// Separates two inline formatting contexts: outside Unicode, so no pattern
/// character equals it and no match crosses it.
const block_boundary: u21 = 0x110000;
/// An ignored element's character constant (Blink's kNonCharacter).
const non_character: u21 = 0xFFFF;
const soft_hyphen: u21 = 0x00AD;

const WhiteSpace = enum { collapse, discard, preserve, preserve_breaks, preserve_spaces };

/// An element the walk is inside.
const Frame = struct {
    node: *NodeBase,
    /// Its text renders: visible, not inert, and (for SVG) a text content
    /// element inside an <svg>.
    renders_text: bool,
    white_space: WhiteSpace,
    /// It starts an inline formatting context of its own: leaving it ends one.
    block: bool,
    /// Inside an <svg> root (SVG elements outside one render nothing).
    in_svg: bool,
    /// Inside an SVG text content element (<text>, <tspan>, <textPath>).
    in_svg_text: bool,
};

/// The rendered text of a document as one buffer of (folded) code points,
/// each mapped to its source, blocks separated by `block_boundary`.
const Collector = struct {
    allocator: std.mem.Allocator,
    case_sensitive: bool,
    chars: std.ArrayListUnmanaged(u21) = .empty,
    pos: std.ArrayListUnmanaged(Pos) = .empty,
    /// A collapsible space not yet added: it is added only before more text
    /// on the same line (trailing spaces of a line are removed).
    pending_space: ?Pos = null,
    /// At the start of a line: collapsible spaces are removed.
    line_start: bool = true,
    frames: std.ArrayListUnmanaged(Frame) = .empty,

    fn collect(self: *Collector, document: *NodeBase) !void {
        var current: ?*NodeBase = document.firstChild();
        while (current) |node| {
            const entered = try self.visit(node);
            if (entered) {
                if (node.firstChild()) |child| {
                    current = child;
                    continue;
                }
                try self.leave();
            }
            // The next node in tree order, leaving the frames whose
            // subtrees end here (every ancestor below the document was
            // entered: only an entered element's children are walked).
            var at = node;
            current = null;
            while (true) {
                if (at.next_sibling) |sibling| {
                    current = sibling;
                    break;
                }
                const parent = at.parent_node orelse break;
                if (parent == document) break;
                try self.leave();
                at = parent;
            }
        }
        try self.boundary();
    }

    /// Visit `node`; true when it is an element whose children are walked
    /// (a frame was pushed for it).
    fn visit(self: *Collector, node: *NodeBase) !bool {
        switch (node.node_type) {
            NodeBase.TEXT_NODE, NodeBase.CDATA_SECTION_NODE => {
                const frame = self.top() orelse return false;
                if (!frame.renders_text) return false;
                const instance = instanceOf(node) orelse return false;
                const data = dom.character_data.dataOf(instance) orelse return false;
                try self.text(node, data, frame.white_space);
                return false;
            },
            NodeBase.ELEMENT_NODE => return try self.element(node),
            // Comments and processing instructions: no text, no boundary
            // (Blink ShouldIgnoreContents for comments; CharConstantForNode
            // gives a non-HTML node none).
            else => return false,
        }
    }

    fn element(self: *Collector, node: *NodeBase) !bool {
        const instance = instanceOf(node) orelse return false;
        const names = dom.node_creation.elementNames(instance) orelse return false;
        const namespace = names.namespace orelse "";
        const parent = self.top();
        const in_svg = if (parent) |p| p.in_svg else false;
        const is_svg = std.mem.eql(u8, namespace, svg_namespace);
        var svg_root = false;
        if (is_svg) {
            // An SVG element renders only inside an <svg> root (or as one).
            if (std.mem.eql(u8, names.local_name, "svg")) svg_root = true else if (!in_svg) return false;
            if (!svgRendersChildren(names.local_name)) return false;
        }
        // No computed style: not in the flat tree, or display:none above.
        const hold = (try dom.style.computedStyle(instance, null)) orelse return false;
        defer hold.release();
        const style = hold.style;
        const display = style.display();
        if (display.box == .none) return false;
        const is_html = std.mem.eql(u8, namespace, html_namespace);
        if (is_html) {
            // Text controls: their text is in a user-agent shadow tree a
            // Selection cannot hold; they are find boundaries
            // (IsExplicitFindBoundary).
            if (eql(names.local_name, "input") or eql(names.local_name, "textarea")) {
                try self.boundary();
                return false;
            }
            if (ignoresContents(instance, names.local_name)) {
                // FindBuffer::ReplaceNodeWithCharConstants.
                if (eql(names.local_name, "br")) {
                    try self.forcedBreak(.{ .node = null });
                } else if (!eql(names.local_name, "wbr")) {
                    try self.atomic();
                }
                return false;
            }
        }
        const block = startsBlock(display);
        if (block) try self.boundary();
        const in_svg_text = (if (parent) |p| p.in_svg_text else false) or
            (is_svg and (eql(names.local_name, "text") or eql(names.local_name, "textPath")));
        const svg_context = in_svg or svg_root;
        // Under an <svg> root, text renders only in text content elements
        // (an HTML element there renders nothing); a foreignObject goes back
        // to CSS boxes.
        const foreign_object = is_svg and eql(names.local_name, "foreignObject");
        const text_allowed = if (svg_context and !foreign_object) in_svg_text else true;
        try self.frames.append(self.allocator, .{
            .node = node,
            .renders_text = text_allowed and style.keyword(.visibility) == .visible and style.keyword(.interactivity) != .inert,
            .white_space = whiteSpaceOf(style.keyword(.white_space_collapse)),
            .block = block,
            .in_svg = svg_context and !foreign_object,
            .in_svg_text = in_svg_text,
        });
        // CSS Contain 2: content-visibility:hidden skips the contents (a
        // display lock find-in-page does not activate).
        if (dom.style.content_visibility.contentsSkipped(instance, style) or node.firstChild() == null) {
            try self.leave();
            return false;
        }
        return true;
    }

    fn leave(self: *Collector) !void {
        const frame = self.frames.pop() orelse return;
        if (frame.block) try self.boundary();
    }

    fn top(self: *Collector) ?*Frame {
        if (self.frames.items.len == 0) return null;
        return &self.frames.items[self.frames.items.len - 1];
    }

    /// The end of an inline formatting context.
    fn boundary(self: *Collector) !void {
        self.pending_space = null;
        self.line_start = true;
        const items = self.chars.items;
        if (items.len != 0 and items[items.len - 1] == block_boundary) return;
        try self.add(block_boundary, .{ .node = null });
    }

    /// A forced line break: a <br>, or a preserved segment break.
    fn forcedBreak(self: *Collector, at: Pos) !void {
        self.pending_space = null;
        try self.add('\n', at);
        self.line_start = true;
    }

    /// An inline element whose contents are not searched.
    fn atomic(self: *Collector) !void {
        try self.flushSpace();
        try self.add(non_character, .{ .node = null });
        self.line_start = false;
    }

    fn flushSpace(self: *Collector) !void {
        if (self.pending_space) |space| {
            self.pending_space = null;
            try self.add(' ', space);
        }
    }

    fn add(self: *Collector, char: u21, at: Pos) !void {
        try self.chars.append(self.allocator, char);
        try self.pos.append(self.allocator, at);
    }

    /// A text node's characters, white space processed per `mode` (CSS Text
    /// 3 section 4.1.1, collapsing across inline element boundaries).
    fn text(self: *Collector, node: *NodeBase, data: []const u8, mode: WhiteSpace) !void {
        const view = std.unicode.Wtf8View.init(data) catch return;
        var iterator = view.iterator();
        var unit: u32 = 0;
        while (iterator.nextCodepoint()) |cp| {
            const width: u32 = if (cp >= 0x10000) 2 else 1;
            const at: Pos = .{ .node = node, .start = unit, .end = unit + width };
            unit += width;
            if (cp == soft_hyphen) continue;
            const space = cp == ' ' or cp == '\t' or cp == '\n' or cp == '\r' or cp == 0x0C;
            if (!space) {
                try self.flushSpace();
                try self.add(foldChar(cp, self.case_sensitive), at);
                self.line_start = false;
                continue;
            }
            switch (mode) {
                .discard => {},
                .collapse => self.collapsible(at),
                .preserve_breaks => if (cp == '\n') try self.forcedBreak(at) else self.collapsible(at),
                .preserve => if (cp == '\n') try self.forcedBreak(at) else {
                    try self.flushSpace();
                    try self.add(' ', at);
                    self.line_start = false;
                },
                .preserve_spaces => {
                    try self.flushSpace();
                    try self.add(' ', at);
                    self.line_start = false;
                },
            }
        }
    }

    fn collapsible(self: *Collector, at: Pos) void {
        if (self.line_start or self.pending_space != null) return;
        // A space after a space already added (an inline boundary between
        // them) collapses too.
        const items = self.chars.items;
        if (items.len != 0 and items[items.len - 1] == ' ') return;
        self.pending_space = at;
    }

    /// Blink's IsInvalidMatch: a match must start and end in text.
    fn validMatch(self: *const Collector, match: Match) bool {
        return self.pos.items[match.start].node != null and self.pos.items[match.end - 1].node != null;
    }

    /// IsWholeWordMatch's question, by character classes: a word boundary
    /// before the match and after it (CJK ideographs start a word anywhere).
    fn wholeWord(self: *const Collector, match: Match) bool {
        const chars = self.chars.items;
        const first = chars[match.start];
        if (!isCjk(first) and match.start > 0 and isWordChar(chars[match.start - 1]) and isWordChar(first)) return false;
        if (match.end < chars.len and isWordChar(chars[match.end]) and isWordChar(chars[match.end - 1])) return false;
        return true;
    }
};

fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

fn instanceOf(node: *NodeBase) ?*Instance {
    return dom.instance_bridge.getInstanceTyped(Instance, node);
}

/// Whether an element of computed `display` starts an inline formatting
/// context of its own (Blink: a separate LayoutBlockFlow; GetFirstBlockLevel
/// AncestorInclusive / IsInSameUninterruptedBlock): anything but inline-level
/// flow, display: contents, and ruby's internal boxes.
fn startsBlock(display: dom.style.css.style_values.Display) bool {
    return switch (display.box) {
        .none, .contents => false,
        .internal => switch (display.internal) {
            .ruby_base, .ruby_text, .ruby_base_container, .ruby_text_container => false,
            else => true,
        },
        .normal => display.outer != .inline_ or (display.inner != .flow and display.inner != .ruby),
    };
}

fn whiteSpaceOf(keyword: Keyword) WhiteSpace {
    return switch (keyword) {
        .discard => .discard,
        .preserve, .break_spaces => .preserve,
        .preserve_breaks => .preserve_breaks,
        .preserve_spaces => .preserve_spaces,
        else => .collapse,
    };
}

/// FindBuffer::ShouldIgnoreContents for an HTML element: one with no end
/// tag but input (void elements), and iframe, img, meter, object, progress,
/// a menu-list select, style, script, video and audio.
fn ignoresContents(element: *Instance, local_name: []const u8) bool {
    inline for (.{
        "area",   "base",  "basefont", "bgsound", "br",    "col", "embed",  "frame", "hr",     "img",      "keygen",
        "link",   "meta",  "param",    "source",  "track", "wbr", "iframe", "meter", "object", "progress", "style",
        "script", "video", "audio",
    }) |name| {
        if (eql(local_name, name)) return true;
    }
    if (eql(local_name, "select")) {
        // HTMLSelectElement::UsesMenuList: no multiple attribute and a
        // display size of 1 (size absent, unparsable, or at most 1).
        const data = dom.element_data.of(element) orelse return true;
        if (dom.element_data.hasAttribute(data, "multiple")) return false;
        const size = std.fmt.parseInt(u32, std.mem.trim(u8, dom.element_data.getAttributeValue(data, "size", null), " \t\n\r\x0C"), 10) catch 0;
        return size <= 1;
    }
    return false;
}

/// SVG elements whose children can render: containers and text content
/// elements. The others (defs, title, desc, symbol, marker, pattern,
/// clipPath, mask, metadata, script, style, ...) render no text of theirs.
fn svgRendersChildren(local_name: []const u8) bool {
    inline for (.{ "svg", "g", "a", "switch", "text", "tspan", "textPath", "foreignObject" }) |name| {
        if (eql(local_name, name)) return true;
    }
    return false;
}

/// The pattern as the buffer's characters: soft hyphens dropped, quotes and
/// case folded.
fn foldPattern(arena: std.mem.Allocator, string: []const u8, case_sensitive: bool) ![]const u21 {
    var out: std.ArrayListUnmanaged(u21) = .empty;
    const view = std.unicode.Wtf8View.init(string) catch return &.{};
    var iterator = view.iterator();
    while (iterator.nextCodepoint()) |cp| {
        if (cp == soft_hyphen) continue;
        try out.append(arena, foldChar(cp, case_sensitive));
    }
    return out.items;
}

/// FoldQuoteMarksAndSoftHyphens' quotes (Hebrew gershayim and curly double
/// quotes to '"', geresh and curly single quotes to '\''), then, when the
/// search ignores case, Unicode default case folding of the code point
/// (a one-to-many folding such as U+00DF is left as it is).
fn foldChar(cp: u21, case_sensitive: bool) u21 {
    const quote: u21 = switch (cp) {
        0x05F4, 0x201C, 0x201D => '"',
        0x05F3, 0x2018, 0x2019 => '\'',
        else => cp,
    };
    if (case_sensitive) return quote;
    const folded = infra.unicode_case.fold(quote);
    return if (folded.len == 1) folded.points[0] else quote;
}

fn isWordChar(cp: u21) bool {
    if (cp == block_boundary or cp == non_character) return false;
    return infra.unicode_case.isWordCharacter(cp);
}

/// Blink's Character::IsCJKIdeographOrSymbol, the ranges that matter here.
fn isCjk(cp: u21) bool {
    return (cp >= 0x2E80 and cp <= 0x9FFF) or (cp >= 0xF900 and cp <= 0xFAFF) or (cp >= 0x20000 and cp <= 0x3FFFF);
}

test "foldChar folds quotes and case" {
    try std.testing.expectEqual(@as(u21, '"'), foldChar(0x201C, true));
    try std.testing.expectEqual(@as(u21, '\''), foldChar(0x2019, false));
    try std.testing.expectEqual(@as(u21, 'a'), foldChar('A', false));
    try std.testing.expectEqual(@as(u21, 'A'), foldChar('A', true));
    try std.testing.expectEqual(@as(u21, 0x00DF), foldChar(0x00DF, false));
}

test "startsBlock: inline flow continues the block" {
    const Display = dom.style.css.style_values.Display;
    try std.testing.expect(!startsBlock(Display.inline_flow));
    try std.testing.expect(startsBlock(Display.block_flow));
    try std.testing.expect(startsBlock(.{ .inner = .flow_root }));
    try std.testing.expect(!startsBlock(Display.contents));
}
