//! Implementation for SVGAnimatedPoints interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const dom = @import("dom");
const SVGAnimatedPoints = interfaces.SVGAnimatedPoints;

pub const State = SVGAnimatedPoints.State;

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

/// SVG 2 shapes.html 10.8.5: points is an SVGPointList that reflects the
/// points attribute's base value, made per call and kept by the generated
/// [SameObject] cache (same_object_children.zig: made per miss).
pub fn get_points(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return pointList(instance, false);
}

/// animatedPoints reflects the animated value, read only (ruling
/// svgtyped1-1), a list distinct from points ("must be distinct, even if
/// there is no animation currently affecting the attribute").
pub fn get_animatedPoints(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return pointList(instance, true);
}

fn pointList(element: *runtime.Instance, read_only: bool) !*runtime.Instance {
    return interfaces.SVGPointList.initWith(element.ctx.allocator, element.ctx, .{
        .reflected_element = element,
        .reflected = &dom.svg_lists.points,
        .read_only = read_only,
    });
}
