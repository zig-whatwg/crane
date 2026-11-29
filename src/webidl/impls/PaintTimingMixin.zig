//! Implementation for PaintTimingMixin interface
//!
//! Spec: https://w3c.github.io/paint-timing/#painttimingmixin
//!
//! The mixin's members are implemented once, here, for every interface that
//! includes it: an entry's paint timing info is its own type's, which this
//! reads through `dom.performance_timeline` (PerformanceLongAnimationFrameTiming
//! installs `paint_timing_info`). PerformancePaintTiming reports no paint yet
//! (`needs-renderer`, dom.frame_timing's note): its members stay as they
//! were - paintTime not implemented, presentationTime null.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const PaintTimingMixin = interfaces.PaintTimingMixin;
const performance_timeline = @import("dom").performance_timeline;

pub const State = PaintTimingMixin.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    const instance = try runtime.Instance.init(allocator, StateType, vtable, ctx);
    // TODO: Initialize your instance state here if needed
    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    // TODO: Clean up your instance resources here
    _ = instance; // GC layer handles slab freeing - do NOT call runtime.Instance.deinit()
}

/// Getter for paintTime: this's paint timing info's rendering update end
/// time (Paint Timing 4.1).
pub fn get_paintTime(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    const times = performance_timeline.paintTimesOf(instance) orelse return error.NotImplemented;
    return times.paint_time;
}

/// Getter for presentationTime: this's paint timing info's
/// implementation-defined presentation time, or null.
pub fn get_presentationTime(instance: *runtime.Instance) anyerror!?typedefs.DOMHighResTimeStamp {
    const times = performance_timeline.paintTimesOf(instance) orelse return null;
    return times.presentation_time;
}
