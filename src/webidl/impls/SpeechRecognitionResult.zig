//! Implementation for SpeechRecognitionResult interface

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const SpeechRecognitionResult = interfaces.SpeechRecognitionResult;

pub const State = SpeechRecognitionResult.State;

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

/// Getter for length
pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for isFinal
pub fn get_isFinal(instance: *runtime.Instance) anyerror!bool {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: item
pub fn call_item(instance: *runtime.Instance, index: u32) anyerror!?*runtime.Instance {
    _ = instance;
    _ = index;
    return error.NotImplemented;
}

/// Getter for speechStartTime.
/// TODO(Web Speech API): https://webaudio.github.io/web-speech-api/ 4.1.8
/// "SpeechRecognitionResult" (#speechreco-result): the result's speech start
/// and end times. Crane has no speech recognizer, so no result is ever made
/// and every member here reports error.NotImplemented.
pub fn get_speechStartTime(instance: *runtime.Instance) anyerror!f64 {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for speechEndTime. TODO(Web Speech API): see get_speechStartTime.
pub fn get_speechEndTime(instance: *runtime.Instance) anyerror!f64 {
    _ = instance;
    return error.NotImplemented;
}
