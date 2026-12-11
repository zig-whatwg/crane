//! Implementation for VisualViewport interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const dom = @import("dom");
const VisualViewport = interfaces.VisualViewport;

pub const State = VisualViewport.State;

pub const ImplError = error{};

pub const InternalState = struct {};

/// The Window whose associated Document's viewport this is: the object's
/// relevant global (Window.get_visualViewport makes it in that Window's
/// realm).
fn windowOf(instance: *runtime.Instance) ?*runtime.Instance {
    if (!instance.ctx.isWindow()) return null;
    const record = instance.ctx.getRealm() orelse return null;
    return @ptrCast(@alignCast(record.global_object orelse return null));
}

/// Step 1 of every getter: "If the visual viewport's associated document is
/// not fully active, return 0." The Window when its Document is fully
/// active; null otherwise.
fn activeWindow(instance: *runtime.Instance) ?*runtime.Instance {
    const window = windowOf(instance) orelse return null;
    const document = interfaces.Window.get_document(window) catch return null;
    if (!dom.document_activity.fullyActive(document, runtime.SlabAllocator.generationOf(document))) return null;
    return window;
}

// Crane presents nothing and has no pinch zoom: the visual viewport is the
// layout viewport - its origin, its size, its scroll position - and no
// classic scrollbar is rendered beside it.

/// CSSOM View 12.1 offsetLeft: "2. Otherwise, return the offset of the left
/// edge of the visual viewport from the left edge of the layout viewport" -
/// 0: the two are one.
pub fn get_offsetLeft(instance: *runtime.Instance) anyerror!f64 {
    _ = activeWindow(instance) orelse return 0;
    return 0;
}

/// offsetTop: as offsetLeft, for the top edges - 0.
pub fn get_offsetTop(instance: *runtime.Instance) anyerror!f64 {
    _ = activeWindow(instance) orelse return 0;
    return 0;
}

/// pageLeft: "2. Otherwise, return the offset of the left edge of the visual
/// viewport from the left edge of the initial containing block of the layout
/// viewport's document" - the layout viewport's own offset, its scroll
/// position: scrollX.
pub fn get_pageLeft(instance: *runtime.Instance) anyerror!f64 {
    const window = activeWindow(instance) orelse return 0;
    return interfaces.Window.get_scrollX(window);
}

/// pageTop: as pageLeft, for the top edges - scrollY.
pub fn get_pageTop(instance: *runtime.Instance) anyerror!f64 {
    const window = activeWindow(instance) orelse return 0;
    return interfaces.Window.get_scrollY(window);
}

/// width: "2. Otherwise, return the width of the visual viewport excluding
/// the width of any rendered vertical classic scrollbar that is fixed to the
/// visual viewport" - the layout viewport's width, innerWidth (CSSOM View 4:
/// "the viewport width including the size of a rendered scroll bar"), with
/// no scrollbar rendered to take away.
pub fn get_width(instance: *runtime.Instance) anyerror!f64 {
    const window = activeWindow(instance) orelse return 0;
    return @floatFromInt(try interfaces.Window.get_innerWidth(window));
}

/// height: as width, for the height - innerHeight.
pub fn get_height(instance: *runtime.Instance) anyerror!f64 {
    const window = activeWindow(instance) orelse return 0;
    return @floatFromInt(try interfaces.Window.get_innerHeight(window));
}

/// scale: "1. If the visual viewport's associated document is not fully
/// active, return 0 and abort these steps. 2. If there is no output device,
/// return 1 and abort these steps." Crane presents to no output device: 1.
///
/// Golden rule 2 [ruling survey1-7], step 1: for an inactive document
/// (a removed iframe's window) Chrome 157 returns 0, Firefox 161 and Safari
/// 27.0 return 1 (probed 2026-12-10); no newer spec is involved (the step
/// is the 2018 WICG draft's), so the majority's 1. Width, height and the
/// offsets read 0 there in all three, as the spec says.
pub fn get_scale(instance: *runtime.Instance) anyerror!f64 {
    _ = instance;
    return 1;
}

// onresize, onscroll and onscrollend are event handler IDL attributes, which
// the generated interface runs through dom.event_handlers itself.
