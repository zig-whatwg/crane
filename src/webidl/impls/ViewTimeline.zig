//! Implementation for ViewTimeline interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const ViewTimeline = interfaces.ViewTimeline;

pub const State = ViewTimeline.State;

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

/// Constructor implementation. Since @webref/idl@3.86.0 the options are
/// required, and so is their subject: the generated conversion throws the
/// TypeError for a missing one.
/// TODO(Scroll-driven Animations): https://drafts.csswg.org/scroll-animations-1/
/// 3.3.2 "The ViewTimeline Interface" (#viewtimeline-interface) - a view
/// progress timeline reads its subject's scroll geometry, which needs layout
/// (0.2); the constructor keeps its object and the getters report
/// error.NotImplemented until then.
pub fn call_constructor(instance: *runtime.Instance, options: dictionaries.ViewTimelineOptions) !void {
    _ = instance;
    _ = options;
}

/// Getter for subject
pub fn get_subject(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for startOffset
pub fn get_startOffset(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for endOffset
pub fn get_endOffset(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}
