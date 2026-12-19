//! kit/html_layout: THE HTML HEADLESS RENDERER'S LAYOUT - an approximate
//! CSS layout behind the platform's layout protocol (docs/platform-
//! protocol.md 6.9; tmp/plans/geo-design.md; GitHub #53, #511).
//!
//! The user, 2026-12-15: approximate geometry is on in every build, and it
//! is the HTML headless renderer's, not Crane's - native UI renderers
//! (SwiftUI, Jetpack Compose) answer the same protocol with their own
//! geometry, and 0.4 lifts this module out as its own engine. So:
//!
//! - Only the platform adapters import this module (`kit_html_layout`); the
//!   build rejects an import from anywhere else (check-impls-boundary's
//!   html_layout cases). Crane core reaches it only through `platform`.
//! - It imports std, `platform` (types only) and nothing of Crane: it reads
//!   the tree and the computed values through the LayoutSource Crane gives
//!   each Browser (source.zig) and keeps node ids, never node pointers.
//! - HTML's rendering section (replaced elements' sizes, form controls,
//!   <br>) is applied here (box_tree.zig, replaced.zig), never in Crane.
//!
//! A Browser's `Layout` keeps, per document, the box tree built from the
//! input revision it was laid out at, and updates it in place: Crane reports
//! each change while the document is laid out (protocol 6.9 invalidateLayout;
//! GitHub #547), and a read lays out again only what the reports reach
//! (incremental.zig) - the whole document when the revision's document part
//! moved (a style sheet, a media query, the viewport) or its tree part moved
//! with nothing reported (the net: `full_passes` counts it). In a Debug
//! build every incremental layout is checked against a whole-document one
//! (verify.zig). A document's state ends with `discardLayout` or the Browser.
//!
//! Phase 2: box generation, block and inline layout, T1 text, replaced
//! elements and form controls, hit testing. Flex, grid, positioning, floats
//! and tables are approximated (block.zig) until phase 3; scrolling and
//! transforms are phase 4's.

const std = @import("std");
const builtin = @import("builtin");
const platform = @import("platform");

pub const box_tree = @import("box_tree.zig");
pub const block = @import("block.zig");
pub const inline_layout = @import("inline.zig");
pub const text_metrics = @import("text_metrics.zig");
pub const replaced = @import("replaced.zig");
pub const fragments = @import("fragments.zig");
pub const hit_test = @import("hit_test.zig");
pub const source = @import("source.zig");
pub const style = @import("style.zig");
pub const incremental = @import("incremental.zig");
pub const verify = @import("verify.zig");

const LayoutNode = platform.LayoutNode;
const BrowserPlatform = platform.BrowserPlatform;
const Allocator = std.mem.Allocator;

/// A change Crane reported (invalidateLayout), read by the next layout.
pub const Report = struct {
    node: LayoutNode,
    reason: platform.InvalidationReason,
    /// `.inserted` and `.removed`: the node inserted into or removed from
    /// `node`; `.none` for one that makes no box, and for every other reason.
    child: LayoutNode = .none,
};

/// What the incremental layout's checks of reported styles came to, over a
/// Browser's layouts (GitHub #637).
pub const Rechecks = struct {
    /// The node's style, its pseudo-elements' and their generated text read
    /// again in full and compared with its boxes'.
    full: u64 = 0,
    /// The source answered that no value a box reads changed
    /// (LayoutSource.styleChanged): nothing read.
    skipped: u64 = 0,
};

/// One document's layout: its box tree and what it was built from.
pub const DocumentLayout = struct {
    /// What a layout pass reads into and works in: child lists, copies, the
    /// incremental pass's sets. Reset when the pass is done.
    scratch: std.heap.ArenaAllocator,
    /// The formatting contexts' working arenas (block.Scratch), kept across
    /// passes: a read after a one-line change lays out one context, and
    /// making its arena again would cost more than laying it out.
    contexts: block.Scratch,
    /// The source revision the tree was laid out at; null before the first.
    revision: ?platform.LayoutRevision = null,
    tree: box_tree.Tree = .{},
    frame: fragments.Frame = .{ .viewport = .{}, .quirks = .no_quirks },
    /// The changes reported since the last layout, in order.
    reports: std.ArrayList(Report) = .empty,
    /// More were reported than an incremental layout is worth: the next is
    /// the whole document's.
    reports_overflowed: bool = false,

    fn init(allocator: Allocator) DocumentLayout {
        return .{ .scratch = .init(allocator), .contexts = .init(allocator) };
    }

    fn deinit(self: *DocumentLayout, allocator: Allocator) void {
        self.tree.deinit(allocator);
        self.reports.deinit(allocator);
        self.scratch.deinit();
        self.contexts.deinit();
    }

    /// The reports past which the next layout is the whole document's.
    fn reportLimit(self: *const DocumentLayout) usize {
        return @max(1024, self.tree.liveCount());
    }
};

/// A Browser's layout: what the adapter keeps in its per-Browser state.
pub const Layout = struct {
    allocator: Allocator,
    source: ?platform.LayoutSource = null,
    /// Per document id: an array map, which deletes by swapping (documents
    /// come and go all session: a std HashMap would fill with tombstones).
    documents: std.AutoArrayHashMapUnmanaged(u64, *DocumentLayout) = .empty,
    /// How many times a document was laid out, whole or in part. Only a
    /// geometry read lays one out (`ensure`, from the 6.9 reads): never a
    /// rendering update, so a headless page that reads no geometry pays for
    /// no boxes ([ruling geo2-28]). The testing platform's `layoutPasses`
    /// reads it.
    passes: u64 = 0,
    /// The passes that laid out the whole document (the first, a document-
    /// wide change, or a change nothing reported): a test of a reported
    /// change reads that it laid out only what changed.
    full_passes: u64 = 0,
    /// Each incremental layout compared with a whole-document one (verify.zig;
    /// a difference panics): on in Debug builds - the tests and the bug-
    /// finding WPT run.
    verify_incremental: bool = builtin.mode == .debug,
    /// The comparisons made.
    verifications: u64 = 0,
    /// How each reported style was checked (incremental.zig `recheck`;
    /// GitHub #637): what a test reads to see that a change reaching no box
    /// value (a colour) costs no style read in full.
    rechecks: Rechecks = .{},

    pub fn init(allocator: Allocator) Layout {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Layout) void {
        for (self.documents.values()) |doc| {
            doc.deinit(self.allocator);
            self.allocator.destroy(doc);
        }
        self.documents.deinit(self.allocator);
    }

    pub fn setSource(self: *Layout, layout_source: platform.LayoutSource) void {
        self.source = layout_source;
    }

    /// Crane reported a change (protocol 6.9 invalidateLayout): the next
    /// read lays out what it reaches. Nothing is kept for a document not
    /// laid out yet: its first read lays it all out.
    pub fn invalidate(self: *Layout, document: LayoutNode, node: LayoutNode, reason: platform.InvalidationReason, child: LayoutNode) void {
        const doc = self.documents.get(document.id) orelse return;
        if (doc.reports_overflowed) return;
        if (doc.reports.items.len >= doc.reportLimit()) return self.overflow(doc);
        doc.reports.append(self.allocator, .{ .node = node, .reason = reason, .child = child }) catch self.overflow(doc);
    }

    fn overflow(self: *Layout, doc: *DocumentLayout) void {
        _ = self;
        doc.reports_overflowed = true;
        doc.reports.clearRetainingCapacity();
    }

    pub fn discard(self: *Layout, document: LayoutNode) void {
        const entry = self.documents.fetchSwapRemove(document.id) orelse return;
        entry.value.deinit(self.allocator);
        self.allocator.destroy(entry.value);
    }

    /// `document`'s layout, laid out again first if its input moved; null
    /// with no source, or when it cannot be made (out of memory: the
    /// document then reads as having no boxes).
    pub fn ensure(self: *Layout, document: LayoutNode) ?*DocumentLayout {
        const src = self.source orelse return null;
        if (document.id == 0) return null;
        const now = source.revision(src, document);
        const entry = self.documents.getOrPut(self.allocator, document.id) catch return null;
        if (!entry.found_existing) {
            const doc = self.allocator.create(DocumentLayout) catch {
                _ = self.documents.swapRemove(document.id);
                return null;
            };
            doc.* = .init(self.allocator);
            entry.value_ptr.* = doc;
        }
        const doc = entry.value_ptr.*;
        if (doc.revision) |was| {
            if (was.tree == now.tree and was.document == now.document and doc.reports.items.len == 0 and !doc.reports_overflowed) return doc;
        }
        self.passes += 1;
        // One pass, one extent of reads (protocol 6.9 LayoutSource.beginPass;
        // GitHub #586): the incremental layout, its Debug verification's
        // whole layout, or the whole layout - and the revision read after it.
        if (src.beginPass) |begin| begin(src.context, document);
        defer if (src.endPass) |end| end(src.context, document);
        defer {
            doc.reports.clearRetainingCapacity();
            doc.reports_overflowed = false;
            _ = doc.scratch.reset(.{ .retain_with_limit = 64 * 1024 });
            doc.contexts.trim(8 * 1024);
        }
        // The whole document: its first layout, a document-wide change, more
        // reports than are worth reading, or the tree's version moved with no
        // report (a change went unreported: the net).
        const whole = doc.revision == null or doc.revision.?.document != now.document or doc.reports_overflowed or doc.reports.items.len == 0 or doc.tree.root == box_tree.none;
        if (!whole) {
            if (incremental.relayout(doc, self.allocator, src, document, &self.rechecks)) {
                if (self.verify_incremental) self.check(doc, src, document);
                // An incremental pass reads styles that are built already:
                // the revision it started from is the one it read (a
                // generation it moved anyway lays the next read out whole).
                doc.revision = now;
                return doc;
            } else |err| switch (err) {
                // What the pass met is the whole document's to lay out.
                error.Whole => {},
                error.OutOfMemory => return self.failed(doc),
            }
        }
        self.full_passes += 1;
        layOut(doc, self.allocator, src, document) catch return self.failed(doc);
        doc.revision = laidOutAt(src, document);
        return doc;
    }

    /// The revision a layout's reads left: a style read builds what it
    /// first needs (the style engine's sheets move its generation then), so
    /// what the layout read is the source as it is after it, not before.
    fn laidOutAt(src: platform.LayoutSource, document: LayoutNode) platform.LayoutRevision {
        return source.revision(src, document);
    }

    /// Out of memory part way: no boxes until the next try.
    fn failed(self: *Layout, doc: *DocumentLayout) *DocumentLayout {
        doc.tree.clear(self.allocator);
        doc.revision = null;
        return doc;
    }

    /// Debug builds: `doc`, laid out incrementally, against a whole-document
    /// layout of the same input. The reads of the second layout resolve no
    /// style the first did not (it read every changed one): what they would
    /// report is dropped.
    fn check(self: *Layout, doc: *DocumentLayout, src: platform.LayoutSource, document: LayoutNode) void {
        const kept = doc.reports.items.len;
        defer doc.reports.shrinkRetainingCapacity(kept);
        var whole: DocumentLayout = .init(self.allocator);
        defer whole.deinit(self.allocator);
        layOut(&whole, self.allocator, src, document) catch return;
        self.verifications += 1;
        var message: [512]u8 = undefined;
        var at: verify.At = .{};
        if (verify.differsAt(&doc.tree, &whole.tree, &message, &at)) |difference| {
            const Names = struct {
                src: platform.LayoutSource,
                pub fn of(names: @This(), node: LayoutNode) []const u8 {
                    if (node.id == 0) return "(anonymous)";
                    var namespace: platform.LayoutNamespace = .other;
                    return switch (names.src.kind(names.src.context, node)) {
                        .text => "#text",
                        .before => "::before",
                        .after => "::after",
                        .marker => "::marker",
                        else => names.src.name(names.src.context, node, &namespace).slice(),
                    };
                }
            };
            var detail: [8192]u8 = undefined;
            var writer: std.Io.Writer = .fixed(&detail);
            verify.describe(&doc.tree, &whole.tree, at, Names{ .src = src }, &writer);
            std.debug.panic("html_layout: an incremental layout differs from the whole document's: {s}\n{s}", .{ difference, writer.buffered() });
        }
    }

    fn boxOf(self: *Layout, document: LayoutNode, node: LayoutNode) ?struct { *DocumentLayout, box_tree.Index } {
        const doc = self.ensure(document) orelse return null;
        const index = doc.tree.of(node) orelse return null;
        return .{ doc, index };
    }

    pub fn layoutBox(self: *Layout, document: LayoutNode, node: LayoutNode) ?platform.BoxMetrics {
        const doc, const index = self.boxOf(document, node) orelse return null;
        return fragments.metrics(&doc.tree, doc.frame, index);
    }

    pub fn clientRects(self: *Layout, document: LayoutNode, node: LayoutNode, allocator: Allocator) platform.Error![]platform.Rect {
        const doc, const index = self.boxOf(document, node) orelse return allocator.alloc(platform.Rect, 0);
        return fragments.clientRects(&doc.tree, doc.frame, index, allocator) catch error.OutOfMemory;
    }

    pub fn hitTest(self: *Layout, document: LayoutNode, point: platform.Point, allocator: Allocator) platform.Error![]LayoutNode {
        const doc = self.ensure(document) orelse return allocator.alloc(LayoutNode, 0);
        // CSSOM View 5 step 1: a point outside the viewport hits nothing.
        if (point.x < 0 or point.y < 0 or point.x >= doc.frame.viewport.width or point.y >= doc.frame.viewport.height or doc.tree.root == box_tree.none)
            return allocator.alloc(LayoutNode, 0);
        if (doc.tree.paint_order == null) doc.tree.paint_order = hit_test.paintOrder(&doc.tree, self.allocator) catch return error.OutOfMemory;
        var hits: std.ArrayList(LayoutNode) = .empty;
        defer hits.deinit(allocator);
        const page: platform.Point = .{ .x = point.x + doc.frame.scroll.x, .y = point.y + doc.frame.scroll.y };
        hit_test.hit(&doc.tree, doc.tree.paint_order.?, page, allocator, &hits) catch return error.OutOfMemory;
        return hits.toOwnedSlice(allocator) catch error.OutOfMemory;
    }

    pub fn isRendered(self: *Layout, document: LayoutNode, node: LayoutNode) bool {
        return self.boxOf(document, node) != null;
    }
};

/// Build `doc`'s box tree from the source and lay it all out. `allocator`
/// is the Browser's general allocator.
fn layOut(doc: *DocumentLayout, allocator: Allocator, src: platform.LayoutSource, document: LayoutNode) Allocator.Error!void {
    doc.tree.clear(allocator);
    const reader: source.Reader = .{ .source = src, .scratch = doc.scratch.allocator() };
    const viewport = reader.viewportSize(document);
    const quirks = reader.quirksMode(document);
    doc.frame = .{ .viewport = viewport, .quirks = quirks };
    var builder: box_tree.Builder = .{ .allocator = allocator, .reader = reader, .tree = &doc.tree, .quirks = quirks };
    try builder.build(document);
    var ctx: block.Context = .{ .tree = &doc.tree, .reader = reader, .allocator = allocator, .scratch = &doc.contexts, .viewport = viewport, .quirks = quirks };
    try block.layoutDocument(&ctx);
}

/// The 6.9 operations over a Browser's `Layout`, for an adapter to alias:
/// `layoutOf` finds the Browser's Layout in its per-Browser state.
pub fn Operations(comptime layoutOf: fn (*BrowserPlatform) *Layout) type {
    return struct {
        pub fn layoutBox(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode) ?platform.BoxMetrics {
            return layoutOf(browser).layoutBox(document, node);
        }

        pub fn clientRects(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode, allocator: Allocator) platform.Error![]platform.Rect {
            return layoutOf(browser).clientRects(document, node, allocator);
        }

        pub fn hitTest(browser: *BrowserPlatform, document: LayoutNode, point: platform.Point, allocator: Allocator) platform.Error![]LayoutNode {
            return layoutOf(browser).hitTest(document, point, allocator);
        }

        pub fn isRendered(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode) bool {
            return layoutOf(browser).isRendered(document, node);
        }

        /// innerText needs no line geometry (geo-design 2.7): Crane's own
        /// rendered-text steps run on computed style.
        pub fn renderedText(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode, allocator: Allocator) platform.Error!?[]u8 {
            _ = .{ browser, document, node, allocator };
            return null;
        }

        /// Kept for the next read, which lays out what it reaches.
        pub fn invalidateLayout(browser: *BrowserPlatform, document: LayoutNode, node: LayoutNode, reason: platform.InvalidationReason, child: LayoutNode) void {
            layoutOf(browser).invalidate(document, node, reason, child);
        }

        pub fn forceLayout(browser: *BrowserPlatform, document: LayoutNode) void {
            _ = layoutOf(browser).ensure(document);
        }

        pub fn setLayoutSource(browser: *BrowserPlatform, layout_source: platform.LayoutSource) void {
            layoutOf(browser).setSource(layout_source);
        }

        pub fn discardLayout(browser: *BrowserPlatform, document: LayoutNode) void {
            layoutOf(browser).discard(document);
        }
    };
}

test {
    _ = text_metrics;
    _ = style;
    _ = replaced;
    _ = @import("layout_test.zig");
    _ = @import("incremental_test.zig");
    _ = @import("inv1_pass_hooks_test.zig");
}
