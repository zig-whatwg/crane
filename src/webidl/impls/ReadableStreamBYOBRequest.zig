//! ReadableStreamBYOBRequest Implementation
//!
//! WHATWG Streams Standard § 4.8: https://streams.spec.whatwg.org/#rs-byob-request-class
//!
//! The IDL surface only; the slots and algorithms are in `streams_readable.zig`.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const js = @import("dom").streams_js;
const srd = @import("dom").streams_readable;

pub const State = interfaces.ReadableStreamBYOBRequest.State;
pub const InternalState = srd.ByobRequest;

pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    return runtime.Instance.init(allocator, StateType, vtable, ctx);
}

pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |slots| {
        state.own._internal = null;
        slots.deinit();
    }
}

/// `view` - § 4.8.3: Return this.[[view]]. The IDL type is `Uint8Array?`
/// (the view is always the Uint8Array ReadableByteStreamControllerGetBYOBRequest
/// constructs), which binds as a JSValue. The request traces its view
/// (js.slot.view): a read of the slot goes back, handed to the binding.
pub fn get_view(instance: *runtime.Instance) anyerror!?runtime.JSValue {
    const request = srd.byobRequestOf(instance) orelse return error.TypeError;
    const view = srd.viewOf(request) orelse return null;
    return js.toReturnOwned(view);
}

/// `respond(bytesWritten)` - § 4.8.3.
pub fn call_respond(instance: *runtime.Instance, bytesWritten: u64) anyerror!void {
    const request = srd.byobRequestOf(instance) orelse return error.TypeError;
    // Step 1: an invalidated request is a TypeError.
    const controller = request.controller orelse return error.TypeError;
    // Step 2: so is one whose buffer was detached.
    const view = srd.viewOf(request) orelse return error.TypeError;
    defer js.dispose(view);
    const info = js.describeView(view) orelse return error.TypeError;
    if (info.buffer_detached) return error.TypeError;
    // Step 5: Perform ? ReadableByteStreamControllerRespond(controller, bytesWritten).
    try srd.byteRespond(try js.Realm.of(instance), controller, bytesWritten);
}

/// `respondWithNewView(view)` - § 4.8.3.
pub fn call_respondWithNewView(instance: *runtime.Instance, view: typedefs.ArrayBufferView) anyerror!void {
    // The IDL value is a reference to the view object, BORROWED for the call
    // (the binding releases it); the response keeps only the buffer it
    // transfers.
    const view_js = js.adoptHandle(try js.Realm.of(instance), view.jsHandle() orelse return error.TypeError);
    const request = srd.byobRequestOf(instance) orelse return error.TypeError;
    // Step 1
    const controller = request.controller orelse return error.TypeError;
    // Step 2: a detached view is a TypeError.
    const info = js.describeView(view_js) orelse return error.TypeError;
    if (info.buffer_detached) return error.TypeError;
    // Step 3: Return ? ReadableByteStreamControllerRespondWithNewView(controller, view).
    try srd.byteRespondWithNewView(try js.Realm.of(instance), controller, view_js);
}
