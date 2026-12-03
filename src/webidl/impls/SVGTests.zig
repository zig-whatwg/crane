//! Implementation for SVGTests interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const dom = @import("dom");
const SVGTests = interfaces.SVGTests;

pub const State = SVGTests.State;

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

/// SVG 2 types.html 4.7.2: requiredExtensions reflects the
/// requiredExtensions attribute (struct.html 5.6.4: a list of URL tokens
/// separated by spaces), an SVGStringList made per call and kept by the
/// generated [SameObject] cache (same_object_children.zig: made per miss).
pub fn get_requiredExtensions(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return stringList(instance, &dom.svg_lists.required_extensions);
}

/// systemLanguage reflects the systemLanguage attribute (struct.html
/// 5.6.5: "a set of comma-separated tokens").
pub fn get_systemLanguage(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return stringList(instance, &dom.svg_lists.system_language);
}

fn stringList(element: *runtime.Instance, descriptor: *const dom.svg_lists.StringDescriptor) !*runtime.Instance {
    return interfaces.SVGStringList.initWith(element.ctx.allocator, element.ctx, .{
        .reflected_element = element,
        .reflected = descriptor,
    });
}
