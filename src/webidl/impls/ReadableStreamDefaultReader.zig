//! ReadableStreamDefaultReader Implementation
//!
//! WHATWG Streams Standard § 4.4: https://streams.spec.whatwg.org/#default-reader-class
//!
//! The IDL surface only; the slots and algorithms are in `streams_readable.zig`.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const webidl = @import("webidl");
const js = @import("dom").streams_js;
const srd = @import("dom").streams_readable;
const sw = @import("dom").streams_writable;

pub const State = interfaces.ReadableStreamDefaultReader.State;
pub const InternalState = srd.Reader;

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

/// `new ReadableStreamDefaultReader(stream)` - § 4.4.3:
/// Perform ? SetUpReadableStreamDefaultReader(this, stream).
pub fn call_constructor(ctx: runtime.Context, stream: *runtime.Instance) !*runtime.Instance {
    _ = srd.streamOf(stream) orelse return error.TypeError;
    const realm = try js.Realm.ofContext(ctx);
    const reader = try srd.newReader(ctx, .default);
    errdefer runtime.Instance.deinit(reader);
    try srd.setUpDefaultReader(realm, reader, stream);
    return reader;
}

/// `read()` - § 4.4.3.
pub fn call_read(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const reader = srd.readerOf(instance) orelse return error.TypeError;
    const realm = try js.Realm.of(instance);
    // Step 1: a released reader rejects with a TypeError.
    if (reader.stream == null)
        return sw.give(try realm.promiseRejectedWithTypeError("The reader has been released"));
    // Steps 2-3: a promise, and a read request that settles it.
    const request = try srd.PromiseReadRequest.create(realm, reader.allocator);
    // The request only settles it: handed out, held by nothing else while
    // it waits (lane leak2).
    const promise = request.takePromise();
    // Step 4: Perform ! ReadableStreamDefaultReaderRead(this, readRequest).
    srd.defaultReaderRead(realm, reader, request.asReadRequest());
    // Step 5: Return promise.
    return sw.give(promise);
}

/// `releaseLock()` - § 4.4.3.
pub fn call_releaseLock(instance: *runtime.Instance) anyerror!void {
    const reader = srd.readerOf(instance) orelse return error.TypeError;
    // Step 1: If this.[[stream]] is undefined, return.
    if (reader.stream == null) return;
    // Step 2: Perform ! ReadableStreamDefaultReaderRelease(this).
    srd.defaultReaderRelease(try js.Realm.of(instance), instance);
}
