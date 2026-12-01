//! Writable streams: the internal slots and abstract operations of
//! WHATWG Streams § 5 (WritableStream, WritableStreamDefaultWriter,
//! WritableStreamDefaultController).
//!
//! The spec's abstract operations reach across all three classes' slots, so
//! they live here, once, and the three impl files are thin IDL shells over
//! them - no impl calls another impl. Step numbers are the spec's.
//!
//! Values and promises go through `streams_js.zig`; see its header for the
//! one-handle-kind rule and why the objects reactions point at stay valid.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const js = @import("streams_js.zig");
const engine = @import("engine");

const Value = js.Value;
const Realm = js.Realm;
const Deferred = js.Deferred;

// ============================================================================
// Internal slots
// ============================================================================

pub const StreamState = enum { writable, closed, erroring, errored };

/// § 5.2.2 "pending abort request". Its promise is handed out
/// (WritableStreamAbort step 12) and read again only while it is the
/// pending request (step 5), always pending then: its capability holds it
/// (Deferred.pendingPromise). Its [[reason]] is traced from the stream
/// (js.slot.pending_abort_reason; `pendingAbortReason`) - Blink's
/// PendingAbortRequest::Trace visits resolver_ and reason_
/// (writable_stream.cc). Each was a strong hold: an abort waiting for a
/// write that never settles kept a reason that reaches its stream, and the
/// stream - its document destroyed - kept its realm (lane leak2).
pub const PendingAbortRequest = struct {
    promise: Deferred,
    /// [[reason]] is not undefined: kept in the stream's slot.
    has_reason: bool,
    was_already_erroring: bool,
};

/// § 5.2.2 WritableStream internal slots.
pub const Stream = struct {
    allocator: std.mem.Allocator,
    /// The WritableStream these are the slots of.
    instance: *runtime.Instance,
    state: StreamState = .writable,
    /// [[storedError]] is set: traced from `instance` (js.slot.stored_error;
    /// `storedError`), as a ReadableStream's is - never held strongly.
    has_stored_error: bool = false,
    writer: ?*runtime.Instance = null,
    controller: ?*runtime.Instance = null,
    /// The write and close requests' promises are handed out (Writable-
    /// StreamAddWriteRequest, WritableStreamClose) and only settled here:
    /// while one is pending its capability holds it, and nothing else does
    /// (Deferred.takePromise; lane leak2).
    in_flight_write_request: ?Deferred = null,
    close_request: ?Deferred = null,
    in_flight_close_request: ?Deferred = null,
    pending_abort_request: ?PendingAbortRequest = null,
    write_requests: std.ArrayList(Deferred) = .empty,
    backpressure: bool = false,
    /// HTML [[Detached]] (a transferable object's): set once the stream is
    /// transferred (StructuredSerializeWithTransfer step 5.6); its transfer
    /// pipe may end and release its lock, but it never transfers again.
    detached: bool = false,
    pub fn deinit(self: *Stream) void {
        clearStoredError(self);
        if (self.in_flight_write_request) |d| d.deinit();
        if (self.close_request) |d| d.deinit();
        if (self.in_flight_close_request) |d| d.deinit();
        if (self.pending_abort_request) |r| {
            r.promise.deinit();
            if (r.has_reason) js.forgetTraced(self.instance, js.slot.pending_abort_reason);
        }
        for (self.write_requests.items) |d| d.deinit();
        self.write_requests.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// VTable.trace_held_nodes (runtime.lifetime.heldNodesOf): the pending
    /// promises of the stream's requests - [[writeRequests]],
    /// [[inFlightWriteRequest]], [[closeRequest]], [[inFlightCloseRequest]],
    /// [[pendingAbortRequest]]'s - traced from the stream, never roots
    /// (Blink: WritableStream::Trace visits each, PendingAbortRequest::Trace
    /// its resolver_; lane leak2). A request settles in its slot and leaves
    /// it after, so no settle finds its promise collected; one that leaves
    /// unsettled (an abort request handed to its reaction) is made strong
    /// first.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = streamOf(instance) orelse return;
        for (self.write_requests.items) |*request| request.traceCapability(tracer);
        if (self.in_flight_write_request) |*request| request.traceCapability(tracer);
        if (self.close_request) |*request| request.traceCapability(tracer);
        if (self.in_flight_close_request) |*request| request.traceCapability(tracer);
        if (self.pending_abort_request) |*request| request.promise.traceCapability(tracer);
    }
};

/// stream.[[storedError]], OWNED (dispose it): undefined when none is kept -
/// never set, cleared, or its stream's realm gone.
pub fn storedError(stream: *const Stream) Value {
    const realm: Realm = .{ .ctx = stream.instance.ctx };
    if (stream.has_stored_error) {
        if (js.readTraced(realm, stream.instance, js.slot.stored_error)) |e| return e;
    }
    return .{ .value = .undefined, .realm = stream.instance.ctx };
}

/// Set stream.[[storedError]] to `e` (BORROWED), traced from the stream. One
/// that could not be kept (out of memory) reads as undefined, never as an
/// older error: the slot is ended.
fn setStoredError(stream: *Stream, e: Value) void {
    stream.has_stored_error = true;
    js.keepTracedChecked(stream.instance, js.slot.stored_error, e) catch clearStoredError(stream);
}

/// Set stream.[[storedError]] to undefined.
fn clearStoredError(stream: *Stream) void {
    if (!stream.has_stored_error) return;
    js.forgetTraced(stream.instance, js.slot.stored_error);
    stream.has_stored_error = false;
}

/// § 5.3.2 WritableStreamDefaultWriter internal slots.
pub const Writer = struct {
    allocator: std.mem.Allocator,
    /// The writer these are the slots of.
    instance: *runtime.Instance,
    stream: ?*runtime.Instance = null,
    /// [[closedPromise]] and [[readyPromise]]: each traced from `instance`
    /// once set (`setClosedPromise`, `setReadyPromise`; js.slot).
    closed_promise: ?Deferred = null,
    ready_promise: ?Deferred = null,

    pub fn deinit(self: *Writer) void {
        if (self.closed_promise) |d| d.deinit();
        if (self.ready_promise) |d| d.deinit();
        self.allocator.destroy(self);
    }

    /// VTable.trace_held_nodes (runtime.lifetime.heldNodesOf): a pending
    /// [[closedPromise]]'s and [[readyPromise]]'s capabilities, traced from
    /// the writer (Blink: WritableStreamDefaultWriter::Trace visits
    /// closed_resolver_ and ready_resolver_; lane leak2).
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = writerOf(instance) orelse return;
        if (self.closed_promise) |*closed| closed.traceCapability(tracer);
        if (self.ready_promise) |*ready| ready.traceCapability(tracer);
    }
};

/// writer.[[closedPromise]] becomes `promise`, traced from the writer - its
/// capability too while it is pending; the promise it replaces, if any,
/// leaves the slot before it is let go, since the writer's trace reads the
/// slot and tracing the new one can collect.
fn setClosedPromise(writer: *Writer, promise: Deferred) void {
    const old = writer.closed_promise;
    writer.closed_promise = null;
    if (old) |o| o.deinit();
    var traced = promise;
    traced.traceFrom(writer.instance, js.slot.closed_promise);
    traced.keepCapabilityTraced(writer.instance);
    writer.closed_promise = traced;
}

/// writer.[[readyPromise]] becomes `promise`, as `setClosedPromise`.
fn setReadyPromise(writer: *Writer, promise: Deferred) void {
    const old = writer.ready_promise;
    writer.ready_promise = null;
    if (old) |o| o.deinit();
    var traced = promise;
    traced.traceFrom(writer.instance, js.slot.ready_promise);
    traced.keepCapabilityTraced(writer.instance);
    writer.ready_promise = traced;
}

/// The underlying sink's algorithms (§ 5.4.2 [[writeAlgorithm]] etc.): either
/// author callbacks (`UnderlyingSink`) or engine-provided ones.
pub const Sink = struct {
    ctx: ?*anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        /// startAlgorithm. Its completion is returned as-is: a throw is the
        /// setup's abrupt completion. Both arms owned.
        start: *const fn (ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance) js.Error!js.Completion,
        /// writeAlgorithm, closeAlgorithm, abortAlgorithm: owned promises.
        write: *const fn (ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance, chunk: Value) js.Error!Value,
        close: *const fn (ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance) js.Error!Value,
        abort: *const fn (ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance, reason: Value) js.Error!Value,
        /// Release what `ctx` owns. Runs once, at ClearAlgorithms or teardown.
        deinit: *const fn (ctx: ?*anyopaque, allocator: std.mem.Allocator) void,
        /// The controller takes the algorithms over, before start runs: it
        /// traces what they close over (the dictionary's values; a
        /// TransformStream). Null for algorithms that close over nothing
        /// script can reach.
        /// Fails when the controller could not keep what the sink's
        /// algorithms run on (lane traceerr1): the setup fails.
        attach: ?*const fn (ctx: ?*anyopaque, controller: *runtime.Instance) error{OutOfMemory}!void = null,
    };
};

/// [[strategySizeAlgorithm]]
pub const SizeAlgorithm = union(enum) {
    /// ExtractSizeAlgorithm without strategy["size"]: returns 1.
    one,
    /// strategy["size"], owned - until its controller takes it over
    /// (`traceSizeAlgorithm`).
    callback: Value,
    /// strategy["size"], a value traced from its controller (js.slot.size):
    /// a size function whose closure reaches the stream goes with it, where
    /// a strong handle kept both for the realm's life.
    traced,
    /// Set to undefined by ClearAlgorithms.
    cleared,

    /// The controller takes `self` over, when it is set up: a callback
    /// becomes a value traced from `controller`. One that could not be kept
    /// stays a callback, owned (the setup fails; ClearAlgorithms or the
    /// controller's teardown releases it).
    pub fn trace(self: *SizeAlgorithm, controller: *runtime.Instance) error{OutOfMemory}!void {
        switch (self.*) {
            .callback => |f| {
                try js.keepTracedChecked(controller, js.slot.size, f);
                js.dispose(f);
                self.* = .traced;
            },
            else => {},
        }
    }

    /// The function to call for a chunk, owned (dispose it); null for an
    /// algorithm that returns 1 - none given, or cleared.
    pub fn function(self: SizeAlgorithm, realm: Realm, controller: *runtime.Instance) ?Value {
        return switch (self) {
            .one, .cleared => null,
            .callback => |f| js.clone(f) catch null,
            .traced => js.readTraced(realm, controller, js.slot.size),
        };
    }

    /// ClearAlgorithms' "set [[strategySizeAlgorithm]] to undefined".
    pub fn clear(self: *SizeAlgorithm, controller: *runtime.Instance) void {
        switch (self.*) {
            .callback => |f| js.dispose(f),
            .traced => js.forgetTraced(controller, js.slot.size),
            else => {},
        }
        self.* = .cleared;
    }
};

/// § 8.1 value-with-size of a writable controller's [[queue]]: a chunk,
/// traced from the controller (js.ListValue; `Controller.traceHeldNodes`) -
/// never held strongly - or the close sentinel.
pub const QueueEntry = union(enum) {
    chunk: struct { value: js.ListValue, size: f64 },
    close_sentinel,
};

/// § 5.4.2 WritableStreamDefaultController internal slots.
pub const Controller = struct {
    allocator: std.mem.Allocator,
    /// The controller these are the slots of: the owner of its traced
    /// algorithms and edges.
    instance: *runtime.Instance,
    /// Kept by a traced edge (js.slot.stream), as the stream keeps this.
    stream: *runtime.Instance,
    /// Null once ClearAlgorithms has run.
    sink: ?Sink,
    size_algorithm: SizeAlgorithm = .one,
    strategy_hwm: f64,
    queue: std.ArrayList(QueueEntry) = .empty,
    queue_total_size: f64 = 0,
    started: bool = false,
    /// [[abortController]], kept by a traced edge (js.slot.abort_controller);
    /// the AbortController keeps its signal (its own edge once the signal is
    /// handed out). Two strong handles held them before - for the realm's
    /// life, with the controller.
    abort_controller: ?*runtime.Instance = null,

    pub fn deinit(self: *Controller) void {
        clearAlgorithms(self);
        resetQueue(self);
        self.queue.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// VTable.trace_held_nodes (runtime.lifetime.heldNodesOf): the chunks in
    /// [[queue]], traced from the controller's wrapper's anchor (Blink:
    /// WritableStreamDefaultController::Trace visits queue_,
    /// QueueWithSizes::ValueSizePair::Trace its value_ - chromium
    /// third_party/blink/renderer/core/streams/queue_with_sizes.cc). A
    /// strong handle per chunk kept a chunk that reaches its stream, the
    /// stream with it, and - its document destroyed with a write in flight -
    /// its realm (lane leak2).
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = controllerOf(instance) orelse return;
        for (self.queue.items) |entry| switch (entry) {
            .chunk => |c| c.value.trace(tracer),
            .close_sentinel => {},
        };
    }
};

// ============================================================================
// Slot access (brand-checked)
// ============================================================================

pub fn streamOf(instance: *runtime.Instance) ?*Stream {
    const state = instance.stateAs(interfaces.WritableStream.State) orelse return null;
    return state.own._internal;
}

pub fn writerOf(instance: *runtime.Instance) ?*Writer {
    const state = instance.stateAs(interfaces.WritableStreamDefaultWriter.State) orelse return null;
    return state.own._internal;
}

pub fn controllerOf(instance: *runtime.Instance) ?*Controller {
    const state = instance.stateAs(interfaces.WritableStreamDefaultController.State) orelse return null;
    return state.own._internal;
}

fn streamSlots(instance: *runtime.Instance) *Stream {
    return streamOf(instance).?;
}

fn controllerSlots(instance: *runtime.Instance) *Controller {
    return controllerOf(instance).?;
}

/// Hand `value` (owned, kept nowhere else) to script as the call's result:
/// the binding releases it once it has set it.
pub fn give(value: Value) runtime.JSValue {
    return js.toReturnOwned(value);
}

// ============================================================================
// Underlying sink from an author object (§ 5.4.4 SetUpWritableStreamDefault-
// ControllerFromUnderlyingSink steps 2-9)
// ============================================================================

/// The UnderlyingSink dictionary (§ 5.2.3), converted, plus the object itself
/// as the callbacks' "callback this value".
///
/// Owned values until the controller takes the algorithms over (`attach`,
/// setUpController, once start has run); then write, close and abort - and
/// `this`, when one of them is present - are values traced from it (js.slot),
/// read for each call and let go by ClearAlgorithms, as the readable side's
/// UnderlyingSource, for the same reason: a sink whose closure keeps its
/// controller kept the whole stream for the realm's life through a strong
/// handle. `start` runs once, before, with the values as they are.
pub const UnderlyingSink = struct {
    this: ?Value = null,
    start: ?Value = null,
    write: ?Value = null,
    close: ?Value = null,
    abort: ?Value = null,
    /// The controller that traces the values, once attached.
    controller: ?*runtime.Instance = null,
    /// Which members are traced from `controller` (bit per Member).
    traced: u8 = 0,

    const members = [_]Member{ .this, .start, .write, .close, .abort };

    const Member = enum(u3) { this, start, write, close, abort };

    fn bit(member: Member) u8 {
        return @as(u8, 1) << @backingInt(member);
    }

    fn slotOf(member: Member) engine.TracedSlot {
        return switch (member) {
            .this => js.slot.this,
            .start => js.slot.start,
            .write => js.slot.write,
            .close => js.slot.close,
            .abort => js.slot.abort,
        };
    }

    fn field(self: *UnderlyingSink, member: Member) *?Value {
        return switch (member) {
            .this => &self.this,
            .start => &self.start,
            .write => &self.write,
            .close => &self.close,
            .abort => &self.abort,
        };
    }

    /// `member`, owned for one call (dispose it); null when absent.
    fn get(self: *UnderlyingSink, realm: Realm, member: Member) ?Value {
        if (self.traced & bit(member) != 0) return js.readTraced(realm, self.controller.?, slotOf(member));
        const value = self.field(member).* orelse return null;
        return js.clone(value) catch null;
    }

    fn release(self: *UnderlyingSink) void {
        for (members) |member| {
            if (self.traced & bit(member) != 0) js.forgetTraced(self.controller.?, slotOf(member)) else js.disposeOptional(self.field(member));
        }
        self.traced = 0;
        self.controller = null;
    }

    fn attachErased(ctx: ?*anyopaque, controller: *runtime.Instance) error{OutOfMemory}!void {
        const self: *UnderlyingSink = @ptrCast(@alignCast(ctx.?));
        self.controller = controller;
        // start has run: nothing keeps it.
        js.disposeOptional(&self.start);
        // `this` only for the calls that use it.
        if (self.write == null and self.close == null and self.abort == null) js.disposeOptional(&self.this);
        for (members) |member| {
            if (self.field(member).*) |value| {
                // One that could not be kept stays the dictionary's (the
                // setup fails, and `release` disposes it).
                try js.keepTracedChecked(controller, slotOf(member), value);
                js.dispose(value);
                self.field(member).* = null;
                self.traced |= bit(member);
            }
        }
    }

    fn deinitErased(ctx: ?*anyopaque, allocator: std.mem.Allocator) void {
        const self: *UnderlyingSink = @ptrCast(@alignCast(ctx.?));
        self.release();
        allocator.destroy(self);
    }

    /// Runs before `attach`: the dictionary's own values, borrowed.
    fn startErased(ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance) js.Error!js.Completion {
        const self: *UnderlyingSink = @ptrCast(@alignCast(ctx.?));
        // Step 2: an algorithm that returns undefined.
        const start_fn = self.start orelse return .{ .normal = try realm.undefinedValue() };
        // Step 6: invoke start with « controller », exception behavior
        // "rethrow", callback this value underlyingSink.
        return realm.invokeAny(callbacks.call.UnderlyingSinkStartCallback, start_fn, self.this, .{ .controller = controller });
    }

    fn writeErased(ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance, chunk: Value) js.Error!Value {
        const self: *UnderlyingSink = @ptrCast(@alignCast(ctx.?));
        // Step 3: an algorithm that returns a promise resolved with undefined.
        const write_fn = self.get(realm, .write) orelse return realm.promiseResolvedWithUndefined();
        defer js.dispose(write_fn);
        const this = self.get(realm, .this);
        defer if (this) |t| js.dispose(t);
        // Step 7: invoke write with « chunk, controller ».
        const cb = realm.callbackOf(write_fn);
        const promise = callbacks.call.UnderlyingSinkWriteCallback.invoke(realm.ctx, &cb, Realm.thisOf(this), .{ .chunk = chunk.value, .controller = controller }) catch |err|
            return js.fromEngineError(err);
        return realm.adoptOwned(promise);
    }

    fn closeErased(ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance) js.Error!Value {
        _ = controller;
        const self: *UnderlyingSink = @ptrCast(@alignCast(ctx.?));
        // Steps 4 and 8: invoke close with « ».
        const close_fn = self.get(realm, .close) orelse return realm.promiseResolvedWithUndefined();
        defer js.dispose(close_fn);
        const this = self.get(realm, .this);
        defer if (this) |t| js.dispose(t);
        const cb = realm.callbackOf(close_fn);
        const promise = callbacks.call.UnderlyingSinkCloseCallback.invoke(realm.ctx, &cb, Realm.thisOf(this), .{}) catch |err|
            return js.fromEngineError(err);
        return realm.adoptOwned(promise);
    }

    fn abortErased(ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance, reason: Value) js.Error!Value {
        _ = controller;
        const self: *UnderlyingSink = @ptrCast(@alignCast(ctx.?));
        // Steps 5 and 9: invoke abort with « reason ».
        const abort_fn = self.get(realm, .abort) orelse return realm.promiseResolvedWithUndefined();
        defer js.dispose(abort_fn);
        const this = self.get(realm, .this);
        defer if (this) |t| js.dispose(t);
        const cb = realm.callbackOf(abort_fn);
        const promise = callbacks.call.UnderlyingSinkAbortCallback.invoke(realm.ctx, &cb, Realm.thisOf(this), .{ .reason = .passed(reason.value) }) catch |err|
            return js.fromEngineError(err);
        return realm.adoptOwned(promise);
    }

    const vtable = Sink.VTable{
        .start = startErased,
        .write = writeErased,
        .close = closeErased,
        .abort = abortErased,
        .deinit = deinitErased,
        .attach = attachErased,
    };
};

/// Convert `underlyingSink` (§ 5.2.4 constructor steps 1-3) to the
/// UnderlyingSink dictionary - WebIDL § 3.2.18: members in lexicographic
/// order (abort, close, start, type, write), each read with Get, undefined
/// meaning absent, callback members required to be callable.
/// On error.ExceptionPending the exception is already thrown.
pub fn convertUnderlyingSink(realm: Realm, allocator: std.mem.Allocator, object: ?Value) js.Error!*UnderlyingSink {
    const dict = try allocator.create(UnderlyingSink);
    dict.* = .{};
    errdefer {
        dict.release();
        allocator.destroy(dict);
    }
    // Step 1: a missing underlyingSink is null, and null converts to the
    // default dictionary.
    const obj = object orelse return dict;
    dict.this = try js.clone(obj);
    if (!js.isObject(obj)) return dict;

    dict.abort = try js.getCallbackMember(realm, obj, "abort");
    dict.close = try js.getCallbackMember(realm, obj, "close");
    dict.start = try js.getCallbackMember(realm, obj, "start");
    // Step 3: if underlyingSinkDict["type"] exists, throw a RangeError.
    if (try js.getMember(realm, obj, "type")) |type_value| {
        js.dispose(type_value);
        const err = try realm.rangeError("WritableStream type must be undefined");
        defer js.dispose(err);
        return realm.throwValue(err);
    }
    dict.write = try js.getCallbackMember(realm, obj, "write");
    return dict;
}

pub fn sinkFromUnderlyingSink(dict: *UnderlyingSink) Sink {
    return .{ .ctx = dict, .vtable = &UnderlyingSink.vtable };
}

// ============================================================================
// Queuing strategy (§ 7.4 / § 8.1)
// ============================================================================

/// ExtractHighWaterMark(strategy, defaultHWM)
pub fn extractHighWaterMark(strategy: dictionaries.QueuingStrategy, default_hwm: f64) error{RangeError}!f64 {
    // Step 1: If strategy["highWaterMark"] does not exist, return defaultHWM.
    const hwm = strategy.highWaterMark orelse return default_hwm;
    // Step 3: If highWaterMark is NaN or highWaterMark < 0, throw a RangeError.
    if (std.math.isNan(hwm) or hwm < 0) return error.RangeError;
    return hwm;
}

/// ExtractSizeAlgorithm(strategy). `size` is the dictionary's callback
/// member, BORROWED for the call: it is kept here (`keep`) for its callback
/// context, and the algorithm keeps its own handle in the callback's realm.
pub fn extractSizeAlgorithm(strategy: dictionaries.QueuingStrategy) js.Error!SizeAlgorithm {
    const size = strategy.size orelse return .one;
    const callback = size.keep();
    defer callback.release();
    // The callback context - the incumbent realm when it was converted - or
    // the realm of the constructor running now.
    const realm_context = callback.context orelse engine.currentRealm() orelse return error.NoContext;
    const realm = try Realm.ofContext(realm_context);
    return .{ .callback = try realm.fromRuntime(callback.function.value) };
}

/// IsNonNegativeNumber(v), for a size already known to be a Number.
fn isNonNegativeNumber(v: f64) bool {
    return !std.math.isNan(v) and v >= 0;
}

fn resetQueue(controller: *Controller) void {
    for (controller.queue.items) |entry| switch (entry) {
        .chunk => |c| c.value.release(),
        .close_sentinel => {},
    };
    controller.queue.clearRetainingCapacity();
    controller.queue_total_size = 0;
}

/// DequeueValue(container)
fn dequeueValue(controller: *Controller) QueueEntry {
    // Steps 1-3: remove the first value-with-size.
    const entry = controller.queue.orderedRemove(0);
    // Step 4: subtract its size.
    const size = switch (entry) {
        .chunk => |c| c.size,
        .close_sentinel => 0,
    };
    controller.queue_total_size -= size;
    // Step 5: rounding errors can leave the total a hair below zero.
    if (controller.queue_total_size < 0) controller.queue_total_size = 0;
    return entry;
}

// ============================================================================
// § 5.5.1 Working with writable streams
// ============================================================================

/// InitializeWritableStream(stream): a new instance with fresh slots.
pub fn newStream(ctx: runtime.Context) !*runtime.Instance {
    const instance = try interfaces.WritableStream.init(ctx.allocator, ctx);
    errdefer runtime.Instance.deinit(instance);
    const slots = try ctx.allocator.create(Stream);
    // Steps 1-4: writable, every slot undefined, no write requests, no
    // backpressure.
    slots.* = .{ .allocator = ctx.allocator, .instance = instance };
    instance.getState(interfaces.WritableStream.State).own._internal = slots;
    return instance;
}

/// IsWritableStreamLocked(stream)
pub fn isLocked(stream: *Stream) bool {
    return stream.writer != null;
}

/// AcquireWritableStreamDefaultWriter(stream)
pub fn acquireWriter(realm: Realm, stream_instance: *runtime.Instance) !*runtime.Instance {
    // Step 1: Let writer be a new WritableStreamDefaultWriter.
    const writer = try newWriter(stream_instance.ctx);
    errdefer runtime.Instance.deinit(writer);
    // Step 2: Perform ? SetUpWritableStreamDefaultWriter(writer, stream).
    try setUpWriter(realm, writer, stream_instance);
    return writer;
}

pub fn newWriter(ctx: runtime.Context) !*runtime.Instance {
    const instance = try interfaces.WritableStreamDefaultWriter.init(ctx.allocator, ctx);
    errdefer runtime.Instance.deinit(instance);
    const slots = try ctx.allocator.create(Writer);
    slots.* = .{ .allocator = ctx.allocator, .instance = instance };
    instance.getState(interfaces.WritableStreamDefaultWriter.State).own._internal = slots;
    return instance;
}

/// SetUpWritableStreamDefaultWriter(writer, stream)
pub fn setUpWriter(realm: Realm, writer_instance: *runtime.Instance, stream_instance: *runtime.Instance) !void {
    const writer = writerOf(writer_instance).?;
    const stream = streamSlots(stream_instance);
    // Step 1: If ! IsWritableStreamLocked(stream) is true, throw a TypeError.
    if (isLocked(stream)) return error.TypeError;
    // Steps 2-3: Set writer.[[stream]] to stream and stream.[[writer]] to
    // writer - each keeping the other.
    try js.traceBoth(stream_instance, js.slot.writer, writer_instance, js.slot.stream);
    writer.stream = stream_instance;
    stream.writer = writer_instance;
    // Step 4: Let state be stream.[[state]].
    // Each promise is traced from the writer, which its stream's edge
    // wrapped above.
    switch (stream.state) {
        // Step 5
        .writable => {
            // 5.1-5.2: a pending ready promise under backpressure, else resolved.
            setReadyPromise(writer, if (!closeQueuedOrInFlight(stream) and stream.backpressure)
                try Deferred.init(realm)
            else
                try Deferred.initResolved(realm));
            // 5.3
            setClosedPromise(writer, try Deferred.init(realm));
        },
        // Step 6
        .erroring => {
            // 6.1-6.2
            const stored_error = storedError(stream);
            defer js.dispose(stored_error);
            setReadyPromise(writer, try Deferred.initRejected(realm, stored_error));
            writer.ready_promise.?.markHandled();
            // 6.3
            setClosedPromise(writer, try Deferred.init(realm));
        },
        // Step 7
        .closed => {
            setReadyPromise(writer, try Deferred.initResolved(realm));
            setClosedPromise(writer, try Deferred.initResolved(realm));
        },
        // Step 8
        .errored => {
            // 8.2-8.6
            const stored_error = storedError(stream);
            defer js.dispose(stored_error);
            setReadyPromise(writer, try Deferred.initRejected(realm, stored_error));
            writer.ready_promise.?.markHandled();
            setClosedPromise(writer, try Deferred.initRejected(realm, stored_error));
            writer.closed_promise.?.markHandled();
        },
    }
}

/// WritableStreamAbort(stream, reason). Returns an owned promise.
pub fn abort(realm: Realm, stream_instance: *runtime.Instance, reason_in: Value) js.Error!Value {
    const stream = streamSlots(stream_instance);
    // Step 1: If state is "closed" or "errored", return a promise resolved
    // with undefined.
    if (stream.state == .closed or stream.state == .errored) return realm.promiseResolvedWithUndefined();
    // Step 2: Signal abort on stream.[[controller]].[[abortController]] with
    // reason.
    signalAbort(realm, controllerSlots(stream.controller.?), reason_in);
    // Step 3-4: re-check - signalling abort ran author code.
    const state = stream.state;
    if (state == .closed or state == .errored) return realm.promiseResolvedWithUndefined();
    // Step 5: If a pending abort request exists, return its promise - still
    // pending: it leaves the stream before it settles.
    if (stream.pending_abort_request) |request| return request.promise.pendingPromise() orelse error.OutOfMemory;
    // Step 6: Assert: state is "writable" or "erroring".
    // Steps 7-8: an abort of a stream already erroring does not replace its
    // error: the reason becomes undefined.
    const was_already_erroring = state == .erroring;
    // Step 9: Let promise be a new promise - handed out at step 12.
    var promise = try Deferred.init(realm);
    errdefer promise.deinit();
    // Step 10: Set stream.[[pendingAbortRequest]] - its reason traced from
    // the stream (an undefined one is no value to keep).
    if (!was_already_erroring) try js.keepTracedChecked(stream_instance, js.slot.pending_abort_reason, reason_in);
    const result = promise.takePromise();
    promise.keepCapabilityTraced(stream_instance);
    stream.pending_abort_request = .{ .promise = promise, .has_reason = !was_already_erroring, .was_already_erroring = was_already_erroring };
    // Step 11: If wasAlreadyErroring is false, perform ! WritableStreamStartErroring(stream, reason).
    if (!was_already_erroring) startErroring(realm, stream_instance, reason_in);
    // Step 12: Return promise.
    return result;
}

/// stream.[[pendingAbortRequest]]'s [[reason]], OWNED (dispose it):
/// undefined when it has none, or its slot could not be read.
fn pendingAbortReason(stream: *const Stream, request: PendingAbortRequest) Value {
    const realm: Realm = .{ .ctx = stream.instance.ctx };
    if (request.has_reason) {
        if (js.readTraced(realm, stream.instance, js.slot.pending_abort_reason)) |reason| return reason;
    }
    return .{ .value = .undefined, .realm = realm.ctx };
}

/// The pending abort request has left the stream: its slot ends.
fn forgetPendingAbortReason(stream: *Stream, request: PendingAbortRequest) void {
    if (request.has_reason) js.forgetTraced(stream.instance, js.slot.pending_abort_reason);
}

/// WritableStreamClose(stream). Returns an owned promise.
pub fn close(realm: Realm, stream_instance: *runtime.Instance) js.Error!Value {
    const stream = streamSlots(stream_instance);
    // Steps 1-2: closed or errored streams reject with a TypeError.
    if (stream.state == .closed or stream.state == .errored)
        return realm.promiseRejectedWithTypeError("The stream is closed or errored");
    // Steps 3-4: Assert: writable or erroring, and no close queued or in flight.
    // Step 5: Let promise be a new promise - handed out at step 10.
    var promise = try Deferred.init(realm);
    const result = promise.takePromise();
    // Step 6: Set stream.[[closeRequest]] to promise - its pending
    // capability traced from the stream (lane leak2).
    promise.keepCapabilityTraced(stream_instance);
    stream.close_request = promise;
    // Steps 7-8: a close releases backpressure on the writer.
    if (stream.writer) |writer_instance| {
        if (stream.backpressure and stream.state == .writable) {
            if (writerOf(writer_instance).?.ready_promise) |ready| ready.resolveUndefined(realm);
        }
    }
    // Step 9: Perform ! WritableStreamDefaultControllerClose(stream.[[controller]]).
    controllerClose(realm, stream.controller.?);
    // Step 10: Return promise.
    return result;
}

// ============================================================================
// § 5.5.2 Interfacing with controllers
// ============================================================================

/// WritableStreamAddWriteRequest(stream). Returns an owned promise.
fn addWriteRequest(realm: Realm, stream: *Stream) js.Error!Value {
    // Steps 1-2: Assert: locked and writable.
    // Step 3: Let promise be a new promise - handed out at step 5.
    var promise = try Deferred.init(realm);
    errdefer promise.deinit();
    const result = promise.takePromise();
    errdefer js.dispose(result);
    // Step 4: Append promise to stream.[[writeRequests]] - its pending
    // capability traced from the stream from here on (lane leak2).
    try stream.write_requests.append(stream.allocator, promise);
    stream.write_requests.items[stream.write_requests.items.len - 1].keepCapabilityTraced(stream.instance);
    // Step 5: Return promise.
    return result;
}

/// The promise of the last of stream's write requests - the in-flight one
/// when none is queued - OWNED (dispose it); null when there is none: every
/// write has settled, since a request leaves these slots as it settles
/// (WritableStreamFinishInFlightWrite, ...WithError, FinishErroring step 6).
/// For ReadableStreamPipeTo's "wait until every chunk that has been read has
/// been written": the pipe holds the stream's writer, so every write request
/// is the pipe's own.
pub fn lastPendingWritePromise(stream: *const Stream) error{OutOfMemory}!?Value {
    const last = if (stream.write_requests.items.len > 0)
        stream.write_requests.items[stream.write_requests.items.len - 1]
    else
        stream.in_flight_write_request orelse return null;
    return last.pendingPromise() orelse error.OutOfMemory;
}

/// WritableStreamCloseQueuedOrInFlight(stream)
pub fn closeQueuedOrInFlight(stream: *const Stream) bool {
    return stream.close_request != null or stream.in_flight_close_request != null;
}

/// WritableStreamDealWithRejection(stream, error)
fn dealWithRejection(realm: Realm, stream_instance: *runtime.Instance, err: Value) void {
    const stream = streamSlots(stream_instance);
    // Step 2: If state is "writable", start erroring and return.
    if (stream.state == .writable) {
        startErroring(realm, stream_instance, err);
        return;
    }
    // Step 3: Assert: state is "erroring".
    // Step 4: Perform ! WritableStreamFinishErroring(stream).
    finishErroring(realm, stream_instance);
}

/// WritableStreamFinishErroring(stream)
fn finishErroring(realm: Realm, stream_instance: *runtime.Instance) void {
    const stream = streamSlots(stream_instance);
    // Steps 1-2: Assert: erroring, and no operation marked in flight.
    // Step 3: Set stream.[[state]] to "errored".
    stream.state = .errored;
    // Step 4: Perform ! stream.[[controller]].[[ErrorSteps]]().
    errorSteps(controllerSlots(stream.controller.?));
    // Step 5: Let storedError be stream.[[storedError]].
    const stored_error = storedError(stream);
    defer js.dispose(stored_error);
    // Step 6: Reject every write request with storedError - each in the
    // list, which the stream's trace reads, and each ended only once the list
    // is empty (lane leak2).
    for (stream.write_requests.items) |request| request.reject(realm, stored_error);
    // Step 7: Set stream.[[writeRequests]] to an empty list.
    var rejected = stream.write_requests;
    stream.write_requests = .empty;
    for (rejected.items) |request| request.deinit();
    rejected.clearRetainingCapacity();
    stream.write_requests = rejected;
    // Step 8: If there is no pending abort request, reject the close and
    // closed promises and return.
    const abort_request = stream.pending_abort_request orelse {
        rejectCloseAndClosedPromiseIfNeeded(realm, stream);
        return;
    };
    // Steps 9-10: take the abort request - its promise held strongly first:
    // out of the stream nothing traces it, and it waits for the abort
    // algorithm's promise (lane leak2).
    var abort_promise = abort_request.promise;
    abort_promise.holdCapabilityStrongly();
    stream.pending_abort_request = null;
    // Step 11: an abort of a stream that was already erroring rejects with
    // the stored error.
    if (abort_request.was_already_erroring) {
        abort_request.promise.reject(realm, stored_error);
        abort_request.promise.deinit();
        forgetPendingAbortReason(stream, abort_request);
        rejectCloseAndClosedPromiseIfNeeded(realm, stream);
        return;
    }
    // Step 12: Let promise be ! stream.[[controller]].[[AbortSteps]](reason).
    const reason = pendingAbortReason(stream, abort_request);
    defer js.dispose(reason);
    forgetPendingAbortReason(stream, abort_request);
    const promise = abortSteps(realm, stream.controller.?, reason) catch {
        abort_request.promise.deinit();
        return;
    };
    defer js.dispose(promise);
    // Steps 13-14: settle the abort request's promise with the abort
    // algorithm's outcome, then reject the close and closed promises.
    const reaction = stream.allocator.create(AbortReaction) catch {
        abort_request.promise.deinit();
        return;
    };
    // A stream that could not be held is not reacted for (lane traceerr1),
    // as with no memory for the reaction.
    const hold = js.Hold.take(stream_instance) catch {
        stream.allocator.destroy(reaction);
        abort_request.promise.deinit();
        return;
    };
    reaction.* = .{ .hold = hold, .request = abort_request.promise, .allocator = stream.allocator };
    realm.react(promise, AbortReaction, reaction, AbortReaction.onFulfilled, AbortReaction.onRejected, AbortReaction.dropped) catch reaction.dropped();
}

const AbortReaction = struct {
    /// The stream, until the abort algorithm's promise settles.
    hold: js.Hold,
    request: Deferred,
    /// The stream's: a dropped end must not read the stream for it.
    allocator: std.mem.Allocator,

    fn finish(self: *AbortReaction, outcome: ?Value) void {
        if (!self.hold.alive()) return self.dropped();
        const stream_instance = self.hold.instance;
        const realm = Realm.of(stream_instance) catch return self.dropped();
        // 13.1 resolve / 14.1 reject the abort request's promise.
        if (outcome) |reason| self.request.reject(realm, reason) else self.request.resolveUndefined(realm);
        // 13.2 / 14.2
        rejectCloseAndClosedPromiseIfNeeded(realm, streamSlots(stream_instance));
        self.dropped();
    }

    fn onFulfilled(self: *AbortReaction, _: Value) void {
        self.finish(null);
    }

    fn onRejected(self: *AbortReaction, reason: Value) void {
        self.finish(reason);
    }

    /// Ended without a step (its realm ended first, or the promise was
    /// collected unsettled), or after one: what it holds goes. It may run
    /// in the same collection's second pass as the stream's teardown, so it
    /// reads nothing of the stream.
    fn dropped(self: *AbortReaction) void {
        const hold = self.hold;
        self.request.deinit();
        self.allocator.destroy(self);
        hold.give();
    }
};

/// WritableStreamFinishInFlightClose(stream)
fn finishInFlightClose(realm: Realm, stream_instance: *runtime.Instance) void {
    const stream = streamSlots(stream_instance);
    // Steps 1-3: resolve and clear the in-flight close request.
    // (Settled in its slot, which the stream's trace reads, then cleared.)
    const request = stream.in_flight_close_request.?;
    request.resolveUndefined(realm);
    stream.in_flight_close_request = null;
    request.deinit();
    // Step 4-5: Assert: writable or erroring.
    // Step 6: An erroring stream that closes anyway drops its error and
    // resolves a pending abort.
    if (stream.state == .erroring) {
        clearStoredError(stream);
        if (stream.pending_abort_request) |abort_request| {
            abort_request.promise.resolveUndefined(realm);
            stream.pending_abort_request = null;
            abort_request.promise.deinit();
            forgetPendingAbortReason(stream, abort_request);
        }
    }
    // Step 7: Set stream.[[state]] to "closed".
    stream.state = .closed;
    // Steps 8-9: resolve the writer's closed promise.
    if (stream.writer) |writer_instance| {
        if (writerOf(writer_instance).?.closed_promise) |closed| closed.resolveUndefined(realm);
    }
}

/// WritableStreamFinishInFlightCloseWithError(stream, error)
fn finishInFlightCloseWithError(realm: Realm, stream_instance: *runtime.Instance, err: Value) void {
    const stream = streamSlots(stream_instance);
    // Steps 1-3: reject and clear the in-flight close request.
    // (Each settled in its slot, which the stream's trace reads, then
    // cleared.)
    const request = stream.in_flight_close_request.?;
    request.reject(realm, err);
    stream.in_flight_close_request = null;
    request.deinit();
    // Step 5: reject a pending abort with the same error.
    if (stream.pending_abort_request) |abort_request| {
        abort_request.promise.reject(realm, err);
        stream.pending_abort_request = null;
        abort_request.promise.deinit();
        forgetPendingAbortReason(stream, abort_request);
    }
    // Step 6: Perform ! WritableStreamDealWithRejection(stream, error).
    dealWithRejection(realm, stream_instance, err);
}

/// WritableStreamFinishInFlightWrite(stream)
fn finishInFlightWrite(realm: Realm, stream: *Stream) void {
    // Steps 1-3: resolve and clear the in-flight write request.
    // (Settled in its slot, which the stream's trace reads, then cleared.)
    const request = stream.in_flight_write_request.?;
    request.resolveUndefined(realm);
    stream.in_flight_write_request = null;
    request.deinit();
}

/// WritableStreamFinishInFlightWriteWithError(stream, error)
fn finishInFlightWriteWithError(realm: Realm, stream_instance: *runtime.Instance, err: Value) void {
    const stream = streamSlots(stream_instance);
    // Steps 1-3: reject and clear the in-flight write request.
    // (Settled in its slot, which the stream's trace reads, then cleared.)
    const request = stream.in_flight_write_request.?;
    request.reject(realm, err);
    stream.in_flight_write_request = null;
    request.deinit();
    // Step 5: Perform ! WritableStreamDealWithRejection(stream, error).
    dealWithRejection(realm, stream_instance, err);
}

/// WritableStreamHasOperationMarkedInFlight(stream)
fn hasOperationMarkedInFlight(stream: *const Stream) bool {
    return stream.in_flight_write_request != null or stream.in_flight_close_request != null;
}

/// WritableStreamMarkCloseRequestInFlight(stream)
fn markCloseRequestInFlight(stream: *Stream) void {
    stream.in_flight_close_request = stream.close_request;
    stream.close_request = null;
}

/// WritableStreamMarkFirstWriteRequestInFlight(stream)
fn markFirstWriteRequestInFlight(stream: *Stream) void {
    stream.in_flight_write_request = stream.write_requests.orderedRemove(0);
}

/// WritableStreamRejectCloseAndClosedPromiseIfNeeded(stream)
fn rejectCloseAndClosedPromiseIfNeeded(realm: Realm, stream: *Stream) void {
    // Step 1: Assert: stream.[[state]] is "errored".
    if (!stream.has_stored_error) return;
    const stored_error = storedError(stream);
    defer js.dispose(stored_error);
    // Step 2: reject and clear a queued close request.
    if (stream.close_request) |request| {
        request.reject(realm, stored_error);
        stream.close_request = null;
        request.deinit();
    }
    // Steps 3-4: reject the writer's closed promise, marked handled.
    if (stream.writer) |writer_instance| {
        if (writerOf(writer_instance).?.closed_promise) |closed| {
            closed.reject(realm, stored_error);
            closed.markHandled();
        }
    }
}

/// WritableStreamStartErroring(stream, reason)
fn startErroring(realm: Realm, stream_instance: *runtime.Instance, reason: Value) void {
    const stream = streamSlots(stream_instance);
    // Steps 1-4: Assert: no stored error, writable, has a controller.
    const controller = controllerSlots(stream.controller.?);
    // Step 5: Set stream.[[state]] to "erroring".
    stream.state = .erroring;
    // Step 6: Set stream.[[storedError]] to reason.
    setStoredError(stream, reason);
    // Steps 7-8: reject the writer's ready promise.
    if (stream.writer) |writer_instance| writerEnsureReadyPromiseRejected(realm, writerOf(writer_instance).?, reason);
    // Step 9: finish erroring now when nothing is in flight and the sink has
    // started.
    if (!hasOperationMarkedInFlight(stream) and controller.started) finishErroring(realm, stream_instance);
}

/// WritableStreamUpdateBackpressure(stream, backpressure)
fn updateBackpressure(realm: Realm, stream: *Stream, backpressure: bool) void {
    // Steps 1-2: Assert: writable, no close queued or in flight.
    // Steps 3-4: a change of backpressure replaces or resolves the ready
    // promise.
    if (stream.writer) |writer_instance| {
        if (backpressure != stream.backpressure) {
            const writer = writerOf(writer_instance).?;
            if (backpressure) {
                // 4.1: Set writer.[[readyPromise]] to a new promise.
                if (Deferred.init(realm)) |fresh| setReadyPromise(writer, fresh) else |_| {}
            } else {
                // 4.2: Resolve writer.[[readyPromise]] with undefined.
                if (writer.ready_promise) |ready| ready.resolveUndefined(realm);
            }
        }
    }
    // Step 5: Set stream.[[backpressure]] to backpressure.
    stream.backpressure = backpressure;
}

// ============================================================================
// § 5.5.3 Writers
// ============================================================================

/// WritableStreamDefaultWriterAbort(writer, reason)
pub fn writerAbort(realm: Realm, writer: *Writer, reason: Value) js.Error!Value {
    // Steps 1-3: Return ! WritableStreamAbort(stream, reason).
    return abort(realm, writer.stream.?, reason);
}

/// WritableStreamDefaultWriterClose(writer)
pub fn writerClose(realm: Realm, writer: *Writer) js.Error!Value {
    // Steps 1-3: Return ! WritableStreamClose(stream).
    return close(realm, writer.stream.?);
}

/// WritableStreamDefaultWriterCloseWithErrorPropagation(writer)
pub fn writerCloseWithErrorPropagation(realm: Realm, writer: *Writer) js.Error!Value {
    const stream = streamSlots(writer.stream.?);
    // Step 4: already closing or closed: resolved.
    if (closeQueuedOrInFlight(stream) or stream.state == .closed) return realm.promiseResolvedWithUndefined();
    // Step 5: errored: rejected with the stored error.
    if (stream.state == .errored) return rejectedWithStoredError(realm, stream);
    // Steps 6-7: Return ! WritableStreamDefaultWriterClose(writer).
    return writerClose(realm, writer);
}

/// A new promise rejected with stream.[[storedError]]. Owned.
fn rejectedWithStoredError(realm: Realm, stream: *const Stream) js.Error!Value {
    const stored_error = storedError(stream);
    defer js.dispose(stored_error);
    return realm.promiseRejectedWith(stored_error);
}

/// WritableStreamDefaultWriterEnsureClosedPromiseRejected(writer, error)
fn writerEnsureClosedPromiseRejected(realm: Realm, writer: *Writer, err: Value) void {
    // Steps 1-2: reject a pending promise, else replace it with a rejected one.
    if (writer.closed_promise != null and writer.closed_promise.?.isPending()) {
        writer.closed_promise.?.reject(realm, err);
    } else if (Deferred.initRejected(realm, err)) |fresh| {
        setClosedPromise(writer, fresh);
    } else |_| {}
    // Step 3: Set [[PromiseIsHandled]] to true.
    if (writer.closed_promise) |closed| closed.markHandled();
}

/// WritableStreamDefaultWriterEnsureReadyPromiseRejected(writer, error)
fn writerEnsureReadyPromiseRejected(realm: Realm, writer: *Writer, err: Value) void {
    // Steps 1-2: reject a pending promise, else replace it with a rejected one.
    if (writer.ready_promise != null and writer.ready_promise.?.isPending()) {
        writer.ready_promise.?.reject(realm, err);
    } else if (Deferred.initRejected(realm, err)) |fresh| {
        setReadyPromise(writer, fresh);
    } else |_| {}
    // Step 3: Set [[PromiseIsHandled]] to true.
    if (writer.ready_promise) |ready| ready.markHandled();
}

/// WritableStreamDefaultWriterGetDesiredSize(writer)
pub fn writerGetDesiredSize(writer: *Writer) ?f64 {
    const stream = streamSlots(writer.stream.?);
    // Step 3: errored or erroring: null.
    if (stream.state == .errored or stream.state == .erroring) return null;
    // Step 4: closed: 0.
    if (stream.state == .closed) return 0;
    // Step 5: Return ! WritableStreamDefaultControllerGetDesiredSize(controller).
    return getDesiredSize(controllerSlots(stream.controller.?));
}

/// WritableStreamDefaultWriterRelease(writer)
pub fn writerRelease(realm: Realm, writer_instance: *runtime.Instance) void {
    const writer = writerOf(writer_instance).?;
    // Steps 1-3: Assert: stream is not undefined and stream.[[writer]] is writer.
    const stream = streamSlots(writer.stream.?);
    // Step 4: Let releasedError be a new TypeError.
    const released_error = realm.typeError("Writer was released") catch return;
    defer js.dispose(released_error);
    // Steps 5-6
    writerEnsureReadyPromiseRejected(realm, writer, released_error);
    writerEnsureClosedPromiseRejected(realm, writer, released_error);
    // Step 7: Set stream.[[writer]] to undefined.
    const stream_instance = writer.stream.?;
    stream.writer = null;
    // Step 8: Set writer.[[stream]] to undefined - and neither keeps the
    // other any more.
    writer.stream = null;
    js.forgetBoth(stream_instance, js.slot.writer, writer_instance, js.slot.stream);
}

/// WritableStreamDefaultWriterWrite(writer, chunk). Returns an owned promise.
pub fn writerWrite(realm: Realm, writer: *Writer, chunk: Value) js.Error!Value {
    // Step 1: Let stream be writer.[[stream]].
    const stream_instance = writer.stream.?;
    const stream = streamSlots(stream_instance);
    // Step 3: Let controller be stream.[[controller]].
    const controller_instance = stream.controller.?;
    // Step 4: Let chunkSize be ! WritableStreamDefaultControllerGetChunkSize(controller, chunk).
    const chunk_size = getChunkSize(realm, controller_instance, chunk);
    // Step 5: The size algorithm can release the writer.
    if (writer.stream != stream_instance) return realm.promiseRejectedWithTypeError("Writer was released while writing");
    // Step 7: errored: rejected with the stored error.
    if (stream.state == .errored) return rejectedWithStoredError(realm, stream);
    // Step 8: closing or closed: rejected with a TypeError.
    if (closeQueuedOrInFlight(stream) or stream.state == .closed)
        return realm.promiseRejectedWithTypeError("The stream is closing or closed");
    // Step 9: erroring: rejected with the stored error.
    if (stream.state == .erroring) return rejectedWithStoredError(realm, stream);
    // Step 10: Assert: state is "writable".
    // Step 11: Let promise be ! WritableStreamAddWriteRequest(stream).
    const promise = try addWriteRequest(realm, stream);
    // Step 12: Perform ! WritableStreamDefaultControllerWrite(controller, chunk, chunkSize).
    controllerWrite(realm, controller_instance, chunk, chunk_size);
    // Step 13: Return promise.
    return promise;
}

// ============================================================================
// § 5.5.4 Default controllers
// ============================================================================

pub fn newController(ctx: runtime.Context, stream_instance: *runtime.Instance, sink: Sink, hwm: f64, size: SizeAlgorithm) !*runtime.Instance {
    const instance = try interfaces.WritableStreamDefaultController.init(ctx.allocator, ctx);
    errdefer runtime.Instance.deinit(instance);
    const slots = try ctx.allocator.create(Controller);
    slots.* = .{
        .allocator = ctx.allocator,
        .instance = instance,
        .stream = stream_instance,
        .sink = sink,
        .size_algorithm = size,
        .strategy_hwm = hwm,
    };
    instance.getState(interfaces.WritableStreamDefaultController.State).own._internal = slots;
    return instance;
}

/// SetUpWritableStreamDefaultController(stream, controller, startAlgorithm,
/// writeAlgorithm, closeAlgorithm, abortAlgorithm, highWaterMark,
/// sizeAlgorithm). The algorithms and strategy are already in the
/// controller's slots (newController). A throwing startAlgorithm is thrown
/// into script and reported as error.ExceptionPending.
pub fn setUpController(realm: Realm, stream_instance: *runtime.Instance, controller_instance: *runtime.Instance) js.Error!void {
    const stream = streamSlots(stream_instance);
    const controller = controllerSlots(controller_instance);
    // Steps 3-4: link stream and controller - each keeps the other. The
    // controller's wrapper, made here, is what start() receives.
    stream.controller = controller_instance;
    js.traceBoth(stream_instance, js.slot.controller, controller_instance, js.slot.stream) catch |err| {
        stream.controller = null;
        return err;
    };
    // Unwrapped until here, so nothing could collect them; from here the
    // setup holds the controller (and through its edge the stream), and the
    // start reaction holds it from the setup's end until start's promise
    // settles - a microtask at the soonest, so the new stream's maker has it
    // by then. Taken on the wrapper's own entry: a keep before the wrapper
    // existed would need an insert, which can fail.
    const setup_hold = try js.Hold.take(controller_instance);
    defer setup_hold.give();
    try controller.size_algorithm.trace(controller_instance);
    // Step 5: Perform ! ResetQueue(controller).
    resetQueue(controller);
    // Step 6: Set controller.[[abortController]] to a new AbortController,
    // kept by an edge from the controller - drawn in the step that makes the
    // wrapper, which nothing else holds (the worker variant of
    // encoding/streams/decode-bad-chunks.any.js once crashed on a wrapper
    // made and let go a step before its hold).
    controller.abort_controller = interfaces.AbortController.call_constructor(controller_instance.ctx) catch null;
    if (controller.abort_controller) |ac| {
        const ac_generation = runtime.SlabAllocator.generationOf(ac);
        // An edge that could not be drawn is no edge (lane traceerr1).
        const kept = if (engine.traceChildChecked(controller_instance, ac, js.slot.abort_controller)) |_| engine.hasWrapper(ac) else |_| false;
        if (!kept) {
            // No edge without a wrapper (a realm with no engine left): it
            // cannot stay this controller's, and nothing else frees it.
            controller.abort_controller = null;
            ac.releaseIfUnwrapped(ac_generation);
        }
    }
    // Step 7: Set controller.[[started]] to false.
    controller.started = false;
    // Steps 8-12: strategy and algorithms are already in place.
    // Steps 13-14: publish the initial backpressure.
    updateBackpressure(realm, stream, getBackpressure(controller));
    // Step 15: Let startResult be the result of performing startAlgorithm.
    // (This may throw an exception.)
    const sink = controller.sink.?;
    const start_result = try sink.vtable.start(sink.ctx, realm, controller_instance);
    const start_value = switch (start_result) {
        .normal => |v| v,
        .thrown => |e| {
            defer js.dispose(e);
            return realm.throwValue(e);
        },
    };
    defer js.dispose(start_value);
    // The controller takes the other algorithms over once start has run
    // (start may have cleared them: controller.sink is null then).
    if (controller.sink) |s| if (s.vtable.attach) |attach| try attach(s.ctx, controller_instance);
    // Step 16: Let startPromise be a promise resolved with startResult.
    const start_promise = try realm.promiseResolvedWith(start_value);
    defer js.dispose(start_promise);
    // Steps 17-18, holding the controller until start's promise settles.
    try realm.reactHolding(start_promise, controller_instance, null, onStartFulfilled, onStartRejected);
}

fn onStartFulfilled(controller_instance: *runtime.Instance, _: Value) void {
    const controller = controllerOf(controller_instance) orelse return;
    const realm = Realm.of(controller_instance) catch return;
    // 17.1 Assert: stream is writable or erroring.
    // 17.2 Set controller.[[started]] to true.
    controller.started = true;
    // 17.3 Perform ! WritableStreamDefaultControllerAdvanceQueueIfNeeded(controller).
    advanceQueueIfNeeded(realm, controller_instance);
}

fn onStartRejected(controller_instance: *runtime.Instance, reason: Value) void {
    const controller = controllerOf(controller_instance) orelse return;
    const realm = Realm.of(controller_instance) catch return;
    // 18.1 Assert: stream is writable or erroring.
    // 18.2 Set controller.[[started]] to true.
    controller.started = true;
    // 18.3 Perform ! WritableStreamDealWithRejection(stream, r).
    dealWithRejection(realm, controller.stream, reason);
}

/// WritableStreamDefaultControllerAdvanceQueueIfNeeded(controller)
fn advanceQueueIfNeeded(realm: Realm, controller_instance: *runtime.Instance) void {
    const controller = controllerSlots(controller_instance);
    const stream = streamSlots(controller.stream);
    // Step 2: If controller.[[started]] is false, return.
    if (!controller.started) return;
    // Step 3: If stream.[[inFlightWriteRequest]] is not undefined, return.
    if (stream.in_flight_write_request != null) return;
    // Steps 4-5: Assert: state is not "closed" or "errored".
    // Step 6: erroring: finish erroring and return.
    if (stream.state == .erroring) {
        finishErroring(realm, controller.stream);
        return;
    }
    // Step 7: If controller.[[queue]] is empty, return.
    if (controller.queue.items.len == 0) return;
    // Steps 8-10: process the value at the head of the queue.
    // Step 8: PeekQueueValue - the chunk stays at the head of [[queue]],
    // traced, until its write settles (ProcessWrite 4.4); BORROWED from it.
    switch (controller.queue.items[0]) {
        .close_sentinel => processClose(realm, controller_instance),
        .chunk => |c| processWrite(realm, controller_instance, c.value.get()),
    }
}

/// The chunk of the write in flight on the controller `controller_instance`,
/// OWNED (dispose it): the head of its [[queue]], where it stays until the
/// write settles - AdvanceQueueIfNeeded step 8 peeks it (PeekQueueValue) and
/// ProcessWrite dequeues it only on fulfilment (step 4.4), and ResetQueue
/// runs only once nothing is in flight (FinishErroring's assert). Blink
/// peeks it too (writable_stream_default_controller.cc AdvanceQueueIfNeeded,
/// queue_->PeekQueueValue; DequeueValue in ProcessWriteResolveFunction).
/// For a sink write algorithm that waits before it uses its chunk - a
/// TransformStream's under backpressure, a transferred stream's for the
/// other side's pull: they read it here when the wait ends, and hold nothing
/// meanwhile (a strong hold of it was a root a wait that never ends kept,
/// with its realm: lane leak2). Null when the head is no chunk, or out of
/// memory.
pub fn inFlightChunk(controller_instance: *runtime.Instance) ?Value {
    const controller = controllerOf(controller_instance) orelse return null;
    if (controller.queue.items.len == 0) return null;
    return switch (controller.queue.items[0]) {
        .chunk => |c| c.value.holdStrongly() catch null,
        .close_sentinel => null,
    };
}

/// WritableStreamDefaultControllerClearAlgorithms(controller)
pub fn clearAlgorithms(controller: *Controller) void {
    // Steps 1-3: drop the write, close and abort algorithms.
    if (controller.sink) |sink| sink.vtable.deinit(sink.ctx, controller.allocator);
    controller.sink = null;
    // Step 4: drop the size algorithm.
    controller.size_algorithm.clear(controller.instance);
}

/// WritableStreamDefaultControllerClose(controller)
fn controllerClose(realm: Realm, controller_instance: *runtime.Instance) void {
    const controller = controllerSlots(controller_instance);
    // Step 1: Perform ! EnqueueValueWithSize(controller, close sentinel, 0).
    controller.queue.append(controller.allocator, .close_sentinel) catch return;
    // Step 2: Perform ! WritableStreamDefaultControllerAdvanceQueueIfNeeded(controller).
    advanceQueueIfNeeded(realm, controller_instance);
}

/// WritableStreamDefaultControllerError(controller, error)
pub fn controllerError(realm: Realm, controller_instance: *runtime.Instance, err: Value) void {
    const controller = controllerSlots(controller_instance);
    // Step 2: Assert: stream.[[state]] is "writable".
    // Step 3: Perform ! WritableStreamDefaultControllerClearAlgorithms(controller).
    clearAlgorithms(controller);
    // Step 4: Perform ! WritableStreamStartErroring(stream, error).
    startErroring(realm, controller.stream, err);
}

/// WritableStreamDefaultControllerErrorIfNeeded(controller, error)
pub fn controllerErrorIfNeeded(realm: Realm, controller_instance: *runtime.Instance, err: Value) void {
    const controller = controllerSlots(controller_instance);
    if (streamSlots(controller.stream).state == .writable) controllerError(realm, controller_instance, err);
}

/// WritableStreamDefaultControllerGetBackpressure(controller)
fn getBackpressure(controller: *Controller) bool {
    return getDesiredSize(controller) <= 0;
}

/// WritableStreamDefaultControllerGetChunkSize(controller, chunk)
fn getChunkSize(realm: Realm, controller_instance: *runtime.Instance, chunk: Value) f64 {
    const controller = controllerSlots(controller_instance);
    // Step 1: undefined once cleared (the stream is no longer writable), and
    // none given: 1.
    const size_fn = controller.size_algorithm.function(realm, controller_instance) orelse return 1;
    defer js.dispose(size_fn);
    // Step 2: Let returnValue be the result of performing the size algorithm,
    // passing in chunk, and interpreting the result as a completion record.
    // Generated `QueuingStrategySize.invoke` converts the return to
    // `unrestricted double` inside the callback's associated realm (WebIDL
    // 3.12 step 13).
    const cb = realm.callbackOf(size_fn);
    const returned = callbacks.call.QueuingStrategySize.invoke(realm.ctx, &cb, .undefined, .{ .chunk = chunk.value }, .rethrow, realm.ctx.allocator) catch return 1;
    switch (returned) {
        .normal => |held| {
            defer held.release(realm.ctx.allocator);
            return held.value;
        },
        // Step 3: If returnValue is an abrupt completion, perform
        // ! WritableStreamDefaultControllerErrorIfNeeded(controller,
        // returnValue.[[Value]]) and return 1.
        .throw => |e| {
            const thrown = realm.adoptOwned(e);
            defer js.dispose(thrown);
            controllerErrorIfNeeded(realm, controller_instance, thrown);
            return 1;
        },
    }
}

/// WritableStreamDefaultControllerGetDesiredSize(controller)
fn getDesiredSize(controller: *const Controller) f64 {
    return controller.strategy_hwm - controller.queue_total_size;
}

/// WritableStreamDefaultControllerProcessClose(controller)
fn processClose(realm: Realm, controller_instance: *runtime.Instance) void {
    const controller = controllerSlots(controller_instance);
    const stream_instance = controller.stream;
    const stream = streamSlots(stream_instance);
    // Step 2: Perform ! WritableStreamMarkCloseRequestInFlight(stream).
    markCloseRequestInFlight(stream);
    // Step 3: Perform ! DequeueValue(controller).
    _ = dequeueValue(controller);
    // Step 4: Assert: controller.[[queue]] is empty.
    // Step 5: Let sinkClosePromise be the result of performing the close algorithm.
    const sink_close_promise = blk: {
        const sink = controller.sink orelse break :blk realm.promiseResolvedWithUndefined();
        break :blk sink.vtable.close(sink.ctx, realm, controller_instance);
    } catch return;
    defer js.dispose(sink_close_promise);
    // Step 6: Perform ! WritableStreamDefaultControllerClearAlgorithms(controller).
    clearAlgorithms(controller);
    // Steps 7-8, holding the stream until the sink's close settles.
    realm.reactHolding(sink_close_promise, stream_instance, null, onSinkCloseFulfilled, onSinkCloseRejected) catch {};
}

fn onSinkCloseFulfilled(stream_instance: *runtime.Instance, _: Value) void {
    const realm = Realm.of(stream_instance) catch return;
    // 7.1 Perform ! WritableStreamFinishInFlightClose(stream).
    finishInFlightClose(realm, stream_instance);
}

fn onSinkCloseRejected(stream_instance: *runtime.Instance, reason: Value) void {
    const realm = Realm.of(stream_instance) catch return;
    // 8.1 Perform ! WritableStreamFinishInFlightCloseWithError(stream, reason).
    finishInFlightCloseWithError(realm, stream_instance, reason);
}

/// WritableStreamDefaultControllerProcessWrite(controller, chunk)
fn processWrite(realm: Realm, controller_instance: *runtime.Instance, chunk: Value) void {
    const controller = controllerSlots(controller_instance);
    const stream = streamSlots(controller.stream);
    // Step 2: Perform ! WritableStreamMarkFirstWriteRequestInFlight(stream).
    markFirstWriteRequestInFlight(stream);
    // Step 3: Let sinkWritePromise be the result of performing the write
    // algorithm, passing in chunk.
    const sink_write_promise = blk: {
        const sink = controller.sink orelse break :blk realm.promiseResolvedWithUndefined();
        break :blk sink.vtable.write(sink.ctx, realm, controller_instance, chunk);
    } catch return;
    defer js.dispose(sink_write_promise);
    // Steps 4-5, holding the controller until the sink's write settles.
    realm.reactHolding(sink_write_promise, controller_instance, null, onSinkWriteFulfilled, onSinkWriteRejected) catch {};
}

fn onSinkWriteFulfilled(controller_instance: *runtime.Instance, _: Value) void {
    const controller = controllerOf(controller_instance) orelse return;
    const realm = Realm.of(controller_instance) catch return;
    const stream = streamSlots(controller.stream);
    // 4.1 Perform ! WritableStreamFinishInFlightWrite(stream).
    finishInFlightWrite(realm, stream);
    // 4.2-4.3 Let state be stream.[[state]]; assert writable or erroring.
    const state = stream.state;
    // 4.4 Perform ! DequeueValue(controller).
    switch (dequeueValue(controller)) {
        .chunk => |c| c.value.release(),
        .close_sentinel => {},
    }
    // 4.5 Publish backpressure while still writable and not closing.
    if (!closeQueuedOrInFlight(stream) and state == .writable) {
        updateBackpressure(realm, stream, getBackpressure(controller));
    }
    // 4.6 Perform ! WritableStreamDefaultControllerAdvanceQueueIfNeeded(controller).
    advanceQueueIfNeeded(realm, controller_instance);
}

fn onSinkWriteRejected(controller_instance: *runtime.Instance, reason: Value) void {
    const controller = controllerOf(controller_instance) orelse return;
    const realm = Realm.of(controller_instance) catch return;
    // 5.1 If stream.[[state]] is "writable", clear the algorithms.
    if (streamSlots(controller.stream).state == .writable) clearAlgorithms(controller);
    // 5.2 Perform ! WritableStreamFinishInFlightWriteWithError(stream, reason).
    finishInFlightWriteWithError(realm, controller.stream, reason);
}

/// WritableStreamDefaultControllerWrite(controller, chunk, chunkSize)
fn controllerWrite(realm: Realm, controller_instance: *runtime.Instance, chunk: Value, chunk_size: f64) void {
    const controller = controllerSlots(controller_instance);
    // Step 1: Let enqueueResult be EnqueueValueWithSize(controller, chunk, chunkSize).
    // EnqueueValueWithSize steps 2-3: a size that is negative, NaN or +∞ is a
    // RangeError.
    if (!isNonNegativeNumber(chunk_size) or std.math.isInf(chunk_size)) {
        // Step 2: an abrupt completion errors the stream if needed.
        const err = realm.rangeError("The chunk size must be a finite, non-negative number") catch return;
        defer js.dispose(err);
        controllerErrorIfNeeded(realm, controller_instance, err);
        return;
    }
    // EnqueueValueWithSize step 4: the chunk, traced from the controller
    // from here on (js.ListValue).
    const value = js.ListValue.keep(controller_instance, chunk) catch return;
    controller.queue.append(controller.allocator, .{ .chunk = .{ .value = value, .size = chunk_size } }) catch {
        value.release();
        return;
    };
    controller.queue_total_size += chunk_size;
    // Steps 3-4: publish backpressure while writable and not closing.
    const stream = streamSlots(controller.stream);
    if (!closeQueuedOrInFlight(stream) and stream.state == .writable) {
        updateBackpressure(realm, stream, getBackpressure(controller));
    }
    // Step 5: Perform ! WritableStreamDefaultControllerAdvanceQueueIfNeeded(controller).
    advanceQueueIfNeeded(realm, controller_instance);
}

/// [[AbortSteps]](reason) - § 5.4.4. Returns an owned promise.
fn abortSteps(realm: Realm, controller_instance: *runtime.Instance, reason: Value) js.Error!Value {
    const controller = controllerSlots(controller_instance);
    // Step 1: Let result be the result of performing the abort algorithm.
    const result = blk: {
        const sink = controller.sink orelse break :blk realm.promiseResolvedWithUndefined();
        break :blk sink.vtable.abort(sink.ctx, realm, controller_instance, reason);
    };
    // Step 2: Perform ! WritableStreamDefaultControllerClearAlgorithms(controller).
    clearAlgorithms(controller);
    // Step 3: Return result.
    return result;
}

/// [[ErrorSteps]]() - § 5.4.4: Perform ! ResetQueue(this).
fn errorSteps(controller: *Controller) void {
    resetQueue(controller);
}

/// Signal abort on controller.[[abortController]] with reason (DOM § 3.2).
///
/// The signal keeps the reason as its [[abort reason]], a value traced from
/// its wrapper (AbortSignal's keepReason). A signal script never read has no
/// wrapper, and a value traced from an unwrapped owner waits for it STRONGLY
/// (engine.traceValueChecked): a reason that reaches its stream - an abort
/// waiting for a write that never settles - kept the stream for its realm's
/// life (lane leak2, tests/html/leak2_streams_value_cycles_test.zig). The
/// signal is made reachable from its controller first (the controller's
/// [SameObject] `signal` edge, AbortController.get_signal), so the reason
/// is kept by edges only - Blink's AbortSignal traces reason_ and its
/// controller signal_. Out of memory, the abort goes on with the reason
/// held as before.
fn signalAbort(realm: Realm, controller: *Controller, reason: Value) void {
    const ac = controller.abort_controller orelse return;
    _ = interfaces.AbortController.get_signal(ac) catch {};
    // Borrowed: the signal takes its own handle to the reason.
    _ = realm;
    const arg = webidl.Opt(runtime.JSValue).passed(js.toReturn(reason));
    interfaces.AbortController.call_abort(ac, arg) catch {};
}

// ============================================================================
// CreateWritableStream (§ 5.5.1), for engine-provided sinks
// ============================================================================

/// CreateWritableStream(startAlgorithm, writeAlgorithm, closeAlgorithm,
/// abortAlgorithm, highWaterMark, sizeAlgorithm). The stream is wrapped
/// before it is returned, so the wrapper cache owns it like one script made.
///
/// `sink` and `size` are this call's, failure included: the controller owns
/// them once it exists (ClearAlgorithms or its teardown releases them), and
/// they are released here if it never does. What is not wrapped when a step
/// fails - a wrap that failed (template_registry.wrapInstanceAsV8Object) - is
/// freed here, since nothing else will; what is wrapped is the wrapper
/// cache's.
pub fn createWritableStream(realm: Realm, ctx: runtime.Context, sink: Sink, hwm: f64, size: SizeAlgorithm) !*runtime.Instance {
    var owns_algorithms = true;
    errdefer if (owns_algorithms) {
        sink.vtable.deinit(sink.ctx, ctx.allocator);
        if (size == .callback) js.dispose(size.callback);
    };
    // Steps 2-3: Let stream be a new WritableStream; InitializeWritableStream.
    const stream_instance = try newStream(ctx);
    const stream_generation = runtime.SlabAllocator.generationOf(stream_instance);
    errdefer stream_instance.releaseIfUnwrapped(stream_generation);
    // Steps 4-5: a new controller, set up with the given algorithms (which
    // wraps the stream; its start reaction holds it for its maker).
    const controller_instance = try newController(ctx, stream_instance, sink, hwm, size);
    owns_algorithms = false;
    const controller_generation = runtime.SlabAllocator.generationOf(controller_instance);
    errdefer controller_instance.releaseIfUnwrapped(controller_generation);
    try setUpController(realm, stream_instance, controller_instance);
    return stream_instance;
}

/// Algorithms for a sink that accepts everything and does nothing: start
/// returns undefined and every other algorithm a promise resolved with
/// undefined. Used where the engine has no sink yet.
pub const noop_sink = Sink{ .ctx = null, .vtable = &noop_vtable };

const noop_vtable = Sink.VTable{
    .start = struct {
        fn f(_: ?*anyopaque, realm: Realm, _: *runtime.Instance) js.Error!js.Completion {
            return .{ .normal = try realm.undefinedValue() };
        }
    }.f,
    .write = struct {
        fn f(_: ?*anyopaque, realm: Realm, _: *runtime.Instance, _: Value) js.Error!Value {
            return realm.promiseResolvedWithUndefined();
        }
    }.f,
    .close = struct {
        fn f(_: ?*anyopaque, realm: Realm, _: *runtime.Instance) js.Error!Value {
            return realm.promiseResolvedWithUndefined();
        }
    }.f,
    .abort = struct {
        fn f(_: ?*anyopaque, realm: Realm, _: *runtime.Instance, _: Value) js.Error!Value {
            return realm.promiseResolvedWithUndefined();
        }
    }.f,
    .deinit = struct {
        fn f(_: ?*anyopaque, _: std.mem.Allocator) void {}
    }.f,
};
