//! An element's box, read from the renderer (docs/platform-protocol.md 6.9).
//!
//! Crane never computes a box itself (D3, the user 2026-11-09): every box a
//! geometry member reports is a READ on the rendering engine the compiled-in
//! platform plugs in, and with no `layout` capability no element has one. The
//! reads live here, once, so every member that asks gets the same box:
//! Element's client and bounding rects and client sizes, IntersectionObserver's
//! targetRect and ResizeObserver's sizes (GitHub #281, #320; [ruling
//! survey1-18]), HTMLElement's offset metrics, and the hit test that
//! elementFromPoint, elementsFromPoint and CDP Input at a point read
//! (GitHub #511).
//!
//! No read is compiled into a build whose platform has no `layout`
//! capability (`-Dplatform-without=layout`; every built-in platform has the
//! HTML headless renderer's since GitHub #511): the branches that ask the
//! renderer are comptime-dead there, as the protocol's own gate requires.

const std = @import("std");
const runtime = @import("runtime");
const platform = @import("platform");
const dom = @import("dom");
const interfaces = @import("interfaces");
const platform_state = @import("platform_state.zig");

pub const Rect = platform.Rect;
pub const BoxMetrics = platform.BoxMetrics;

/// The element's client rects in content order - CSSOM View's getClientRects()
/// steps 2-3, a border-area rect per box fragment, or the SVG layout box's
/// bounding box - owned by the caller (free with `allocator`). Empty when the
/// element has no box: always, with no renderer, and for an element that is
/// not connected, which no document lays out, or whose document is not its
/// Window's (a document with no browsing context renders nothing: Blink
/// makes no LayoutObject for it), or whose realm has no platform state.
pub fn clientRects(element: *runtime.Instance, allocator: std.mem.Allocator) ![]const Rect {
    if (platform.capabilities.layout == .unsupported) {
        return &.{};
    } else {
        const browser, const document = laidOut(element) orelse return &.{};
        return platform.clientRects(browser, dom.layout_source.nodeId(document), dom.layout_source.nodeId(element), allocator);
    }
}

/// The element's layout box (offset, client and scroll metrics), or null when
/// it has none - always, with no renderer.
pub fn layoutBox(element: *runtime.Instance) ?BoxMetrics {
    if (platform.capabilities.layout == .unsupported) {
        return null;
    } else {
        const browser, const document = laidOut(element) orelse return null;
        return platform.layoutBox(browser, dom.layout_source.nodeId(document), dom.layout_source.nodeId(element));
    }
}

/// The Browser and the document `node` is laid out in: a connected node of
/// the document its Window shows.
fn laidOut(node: *runtime.Instance) ?struct { *platform.BrowserPlatform, *runtime.Instance } {
    // The node's own state, not its getters (isConnected, ownerDocument): a
    // read pays these on every call (GitHub #547). A Document has no owner
    // document: it is laid out by no read of its own.
    const base = dom.instance_bridge.getNodeBase(node) orelse return null;
    if (!base.is_connected or base.node_type == dom.NodeBase.DOCUMENT_NODE) return null;
    const document = (base.getNodeDocument() orelse return null).registeredInstance() orelse return null;
    const browser = shownDocument(document) orelse return null;
    return .{ browser, document };
}

/// The Browser of `document` when its Window shows it (a document with no
/// browsing context is laid out by no renderer). A read about it lays it
/// out: from here on its mutations are reported to the layout as they
/// happen (dom.refcount's layout watch; GitHub #547), so the next read lays
/// out what they reach.
fn shownDocument(document: *runtime.Instance) ?*platform.BrowserPlatform {
    const browser = platform_state.of(document.ctx) orelse return null;
    const window = dom.global_settings.liveGlobalOf(document.ctx) orelse return null;
    if (window.stateAs(interfaces.Window.State) == null) return null;
    const shown = interfaces.Window.get_document(window) catch return null;
    if (shown != document) return null;
    dom.refcount.watchLayout(document);
    return browser;
}

/// Tell the platform's layout that `element`'s box changed with nothing
/// in the DOM or the style moving (protocol 6.9 invalidateLayout): an
/// image's natural size arriving, an object deciding what it represents.
pub fn invalidate(element: *runtime.Instance) void {
    if (platform.capabilities.layout == .unsupported) {
        return;
    } else {
        const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return;
        const browser = platform_state.of(document.ctx) orelse return;
        platform.invalidateLayout(browser, dom.layout_source.nodeId(document), dom.layout_source.nodeId(element), .attribute, .none);
    }
}

/// CSSOM View 5's hit test at (`x`, `y`) of `document`'s viewport: the
/// elements whose boxes are there, topmost first, the root element last -
/// the renderer's answer (platform 6.9 hitTest), its ids resolved back to
/// nodes (dom.layout_source) - owned by the caller (free with `allocator`).
/// Empty with no renderer, for a document no Window shows, and for a point
/// outside the viewport.
pub fn hitTest(document: *runtime.Instance, x: f64, y: f64, allocator: std.mem.Allocator) ![]*runtime.Instance {
    if (platform.capabilities.layout == .unsupported) {
        return allocator.alloc(*runtime.Instance, 0);
    } else {
        const browser = shownDocument(document) orelse return allocator.alloc(*runtime.Instance, 0);
        const nodes = try platform.hitTest(browser, dom.layout_source.nodeId(document), .{ .x = x, .y = y }, allocator);
        defer allocator.free(nodes);
        var out: std.ArrayList(*runtime.Instance) = .empty;
        errdefer out.deinit(allocator);
        for (nodes) |id| if (dom.layout_source.nodeOf(document, id)) |node| try out.append(allocator, node);
        return out.toOwnedSlice(allocator);
    }
}
