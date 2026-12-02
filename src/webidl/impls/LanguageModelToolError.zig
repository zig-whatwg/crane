//! Implementation for LanguageModelToolError interface
//!
//! TODO(Prompt API): https://webmachinelearning.github.io/prompt-api/ section 3
//! "The API" (LanguageModelToolError): a tool call, or a tool's response, that the language
//! model exchanges with the page. Deferred with the rest of the Prompt API:
//! LanguageModel needs a language model the host supplies, and Crane has none,
//! so every LanguageModel member is a stub too. Until then the constructor
//! and the getters report error.NotImplemented rather than make an object
//! nothing can use.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const mixins = @import("mixins");
const LanguageModelToolError = interfaces.LanguageModelToolError;

pub const State = LanguageModelToolError.State;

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
pub fn call_constructor(instance: *runtime.Instance, init_data: dictionaries.LanguageModelToolErrorInit) !void {
    _ = instance;
    _ = init_data;
    return error.NotImplemented;
}

/// Getter for callId
pub fn get_callId(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for name
pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for errorMessage
pub fn get_errorMessage(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return error.NotImplemented;
}
