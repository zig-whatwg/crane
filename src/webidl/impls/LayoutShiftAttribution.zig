//! Implementation for LayoutShiftAttribution interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const LayoutShiftAttribution = interfaces.LayoutShiftAttribution;

pub const State = LayoutShiftAttribution.State;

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

/// Getter for node
pub fn get_node(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = instance;
    return null;
}

/// Getter for previousRect
pub fn get_previousRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for currentRect
pub fn get_currentRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: toJSON - the default toJSON steps (specs/supplementary/
/// layout-shift-attribution-tojson.idl: Chrome's toJSON, which the
/// integrator's ruling of 2:54 PM ET 2026-11-28 follows over webref's IDL):
/// previousRect and currentRect, whose DOMRectReadOnly has a toJSON of its
/// own; node is no JSON type. As Chrome's LayoutShiftAttribution::
/// toJSONForBinding builds it (third_party/blink/renderer/core/timing/
/// layout_shift_attribution.cc at 0fcbac3e6eb0, BSD-3-Clause; read, not
/// copied). Through the generated getters, as DOMQuad's toJSON reads its
/// points.
pub fn call_toJSON(instance: *runtime.Instance) anyerror!interfaces.LayoutShiftAttribution.LayoutShiftAttributionToJSON {
    return .{
        .previousRect = try interfaces.LayoutShiftAttribution.get_previousRect(instance),
        .currentRect = try interfaces.LayoutShiftAttribution.get_currentRect(instance),
    };
}
