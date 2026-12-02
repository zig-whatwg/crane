//! Implementation for SpeechGrammarList interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const SpeechGrammarList = interfaces.SpeechGrammarList;

pub const State = SpeechGrammarList.State;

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

/// Constructor implementation
/// This is called when the interface is constructed from JavaScript
pub fn call_constructor(instance: *runtime.Instance) !void {
    _ = instance;
    // TODO: Implement constructor logic with parameters
}

/// Getter for length
pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: item
pub fn call_item(instance: *runtime.Instance, index: u32) anyerror!?*runtime.Instance {
    _ = instance;
    _ = index;
    return error.NotImplemented;
}

/// Operation: addFromUri (addFromURI until @webref/idl@3.86.0).
/// TODO(Web Speech API): https://webaudio.github.io/web-speech-api/ 4.1 "The
/// SpeechRecognition Interface" - grammars feed a recognizer Crane does not
/// have, so this reports error.NotImplemented.
pub fn call_addFromUri(instance: *runtime.Instance, src: runtime.DOMString, weight: webidl.Opt(f32)) anyerror!void {
    _ = instance;
    _ = src;
    _ = weight;
    return error.NotImplemented;
}

/// Operation: addFromString
pub fn call_addFromString(instance: *runtime.Instance, string: runtime.DOMString, weight: webidl.Opt(f32)) anyerror!void {
    _ = instance;
    _ = string;
    _ = weight;
    return error.NotImplemented;
}
