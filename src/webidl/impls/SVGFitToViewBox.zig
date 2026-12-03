//! Implementation for SVGFitToViewBox interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SVGFitToViewBox = interfaces.SVGFitToViewBox;

pub const State = SVGFitToViewBox.State;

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

/// SVG 2 types.html 4.7.3: viewBox reflects the viewBox attribute, an
/// SVGAnimatedRect (4.6.8) made per call and kept by the generated
/// [SameObject] cache.
pub fn get_viewBox(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedRect.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
    });
}

/// SVG 2 types.html 4.7.3: preserveAspectRatio reflects the
/// preserveAspectRatio attribute, an SVGAnimatedPreserveAspectRatio
/// (coords.html 8.15.5) made per call and kept by the generated
/// [SameObject] cache.
pub fn get_preserveAspectRatio(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.SVGAnimatedPreserveAspectRatio.initWith(instance.ctx.allocator, instance.ctx, .{
        .reflected_element = instance,
    });
}
