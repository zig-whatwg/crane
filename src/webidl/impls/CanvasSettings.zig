//! Implementation for CanvasSettings interface
//!
//! HTML 4.12.5.1.2: the settings a 2D context was created with (alpha,
//! desynchronized, color space, color type, will read frequently), kept in
//! its dom.canvas_2d state by "initialize a CanvasSettings output bitmap".

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const dom = @import("dom");
const CanvasSettings = interfaces.CanvasSettings;

pub const State = CanvasSettings.State;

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

/// Operation: getContextAttributes - return <<[ "alpha" -> this's alpha,
/// "desynchronized" -> this's desynchronized, "colorSpace" -> this's color
/// space, "toneMapping" -> ..., "colorType" -> this's color type,
/// "willReadFrequently" -> this's will read frequently ]>>. (The tone
/// mapping is not in the IDL Crane's bindings are generated from.)
pub fn call_getContextAttributes(instance: *runtime.Instance) anyerror!dictionaries.CanvasRenderingContext2DSettings {
    const state = dom.canvas_2d.stateOf(instance) orelse return error.InvalidStateError;
    const settings = state.settings;
    return .{
        .alpha = settings.alpha,
        .desynchronized = settings.desynchronized,
        .colorSpace = settings.color_space,
        .colorType = settings.color_type,
        .willReadFrequently = settings.will_read_frequently,
    };
}
