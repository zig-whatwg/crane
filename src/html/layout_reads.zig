//! An element's box, read from the renderer (docs/platform-protocol.md 6.9).
//!
//! Crane never computes a box itself (D3, the user 2026-11-09): every box a
//! geometry member reports is a READ on the rendering engine the compiled-in
//! platform plugs in, and with no `layout` capability no element has one. The
//! reads live here, once, so every member that asks gets the same box:
//! Element's client and bounding rects and client sizes, IntersectionObserver's
//! targetRect and ResizeObserver's sizes (GitHub #281, #320; [ruling
//! survey1-18]).
//!
//! Neither read is compiled into a build whose platform has no `layout`
//! capability (every platform Crane builds today): the branches that ask the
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
/// not connected, which no document lays out (the renderer is not asked), or
/// whose realm has no platform state.
pub fn clientRects(element: *runtime.Instance, allocator: std.mem.Allocator) ![]const Rect {
    if (platform.capabilities.layout == .unsupported) {
        return &.{};
    } else {
        if (!(interfaces.Node.get_isConnected(element) catch false)) return &.{};
        const browser = platform_state.of(element.ctx) orelse return &.{};
        const document = interfaces.Node.get_ownerDocument(element) catch null;
        return platform.clientRects(browser, dom.image_sources.layoutNode(document), dom.image_sources.layoutNode(element), allocator);
    }
}

/// The element's layout box (offset, client and scroll metrics), or null when
/// it has none - always, with no renderer.
pub fn layoutBox(element: *runtime.Instance) ?BoxMetrics {
    if (platform.capabilities.layout == .unsupported) {
        return null;
    } else {
        const browser = platform_state.of(element.ctx) orelse return null;
        const document = interfaces.Node.get_ownerDocument(element) catch null;
        return platform.layoutBox(browser, dom.image_sources.layoutNode(document), dom.image_sources.layoutNode(element));
    }
}
