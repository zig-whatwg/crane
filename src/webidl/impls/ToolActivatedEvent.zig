//! Implementation for ToolActivatedEvent interface
//!
//! TODO(WebMCP): https://webmachinelearning.github.io/webmcp/ section
//! 4.3.1. ToolActivatedEvent Interface (#tool-activated-event): the event ModelContext fires when an agent
//! activates or cancels a registered tool. Deferred with the rest of WebMCP:
//! ModelContext is a stub (Crane has no agent to register tools with), so no
//! such event is ever fired. Until then the constructor and the getter report
//! error.NotImplemented rather than make an event that reads nothing.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const mixins = @import("mixins");
const ToolActivatedEvent = interfaces.ToolActivatedEvent;

pub const State = ToolActivatedEvent.State;

pub const ImplError = error{
    NotImplemented,
};

/// Internal state for implementation-specific data
/// Implementations can replace this with a real struct containing:
/// - Private data not exposed via WebIDL attributes
/// - Cached computations, buffers, etc.
pub const InternalState = struct {};

// Construction and destruction: the generated interface's chain runs the
// parent interface's steps. For state of this interface's own, define
//
//   pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void
//   pub fn deinitOwn(instance: *runtime.Instance) void
//
// (run after and before the parent's), and list what it is given at
// construction in `pub const construction_args = .{"name"};`.

/// The constructor steps, with `instance` as this: the generated
/// constructor made it (WebIDL 3.7.1 step 1.8) and frees it whole when a
/// step fails - never release it here.
pub fn call_constructor(instance: *runtime.Instance, @"type": runtime.DOMString, eventInitDict: webidl.Opt(dictionaries.ToolActivatedEventInit)) !void {
    _ = instance;
    _ = @"type";
    _ = eventInitDict;
    return error.NotImplemented;
}

/// Getter for toolName
pub fn get_toolName(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return error.NotImplemented;
}
