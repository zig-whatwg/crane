//! Transform streams: the internal slots and abstract operations of WHATWG
//! Streams § 6 (TransformStream, TransformStreamDefaultController), and
//! § 9.3's "set up a TransformStream" for other specifications.
//!
//! The writable side is a WritableStream whose sink is this file's default
//! sink algorithms (§ 6.4.3); the readable side is a ReadableStream whose
//! source is the default source algorithms (§ 6.4.4). Step numbers are the
//! spec's.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const callbacks = @import("callbacks");
const js = @import("streams_js.zig");
const sw = @import("streams_writable.zig");
const srd = @import("streams_readable.zig");
const engine = @import("engine");
const Hook = @import("hook.zig").Hook;
const List = @import("hook.zig").List;

const Value = js.Value;
const Realm = js.Realm;
const Deferred = js.Deferred;

// ============================================================================
// Internal slots
// ============================================================================

/// § 6.2.2 TransformStream internal slots. [[controller]], [[readable]] and
/// [[writable]] are traced edges (js.slot), and each of them keeps this
/// stream back: a script that keeps only `readable` keeps the transform it
/// pulls through.
pub const Stream = struct {
    allocator: std.mem.Allocator,
    /// The TransformStream these are the slots of: the owner of
    /// [[backpressureChangePromise]]'s capability.
    instance: *runtime.Instance,
    /// [[backpressure]]; null is the spec's initial undefined.
    backpressure: ?bool = null,
    /// [[backpressureChangePromise]]: handed over (Deferred.takePromise) as
    /// soon as it is made, since it is read again only while pending - it is
    /// resolved and replaced in one step (TransformStreamSetBackpressure) -
    /// through its capability (Deferred.pendingPromise). A Deferred's own
    /// hold on it was a root a write waiting for backpressure that never
    /// changes kept, with its realm (lane leak2); Blink traces it
    /// (TransformStream::Trace visits backpressure_change_promise_).
    backpressure_change_promise: ?Deferred = null,
    controller: ?*runtime.Instance = null,
    readable: ?*runtime.Instance = null,
    writable: ?*runtime.Instance = null,
    /// The startPromise both sides' start algorithms return - BORROWED from
    /// the constructor for InitializeTransformStream's duration (`initialize`),
    /// null after. It is no internal slot of the stream (Streams 6.2.2):
    /// InitializeTransformStream step 1's start algorithm closes over it, and
    /// each side runs that algorithm once, in its setup. Kept here for the
    /// stream's life (a strong handle), a startPromise that never settled -
    /// start() threw, or returned a promise that never settles - kept itself
    /// alive through the stream, whose sides' start reactions hold their
    /// controllers until it settles: the whole stream, eight platform
    /// objects, stayed until the realm ended (lane ctor1,
    /// tests/v8/ctor1_transform_stream_start_test.zig).
    start_promise: ?Deferred = null,
    /// HTML [[Detached]]: set once the stream is transferred
    /// (StructuredSerializeWithTransfer step 5.6).
    detached: bool = false,

    pub fn deinit(self: *Stream) void {
        if (self.backpressure_change_promise) |d| d.deinit();
        self.allocator.destroy(self);
    }

    /// VTable.trace_held_nodes (runtime.lifetime.heldNodesOf): a pending
    /// [[backpressureChangePromise]]'s capability, traced from the stream -
    /// Blink: TransformStream::Trace visits backpressure_change_promise_
    /// (lane leak2).
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = streamOf(instance) orelse return;
        if (self.backpressure_change_promise) |*change| change.traceCapability(tracer);
    }
};

/// The transformer's algorithms (§ 6.3.2 [[transformAlgorithm]] etc.).
/// Each returns an owned promise.
pub const Transformer = struct {
    ctx: ?*anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        transform: *const fn (ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance, chunk: Value) js.Error!Value,
        flush: *const fn (ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance) js.Error!Value,
        cancel: *const fn (ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance, reason: Value) js.Error!Value,
        deinit: *const fn (ctx: ?*anyopaque, allocator: std.mem.Allocator) void,
        /// The controller takes the algorithms over: it traces what they
        /// close over (a JavaScript transformer's values). Null for native
        /// algorithms.
        /// Fails when the controller could not keep what the transformer's
        /// algorithms run on (lane traceerr1): the setup fails.
        attach: ?*const fn (ctx: ?*anyopaque, controller: *runtime.Instance) error{OutOfMemory}!void = null,
    };
};

/// § 6.3.2 TransformStreamDefaultController internal slots.
pub const Controller = struct {
    allocator: std.mem.Allocator,
    /// The controller these are the slots of: the owner of [[finishPromise]]
    /// and of the reason its steps carry (js.slot.finish_promise,
    /// js.slot.finish_reason).
    instance: *runtime.Instance,
    /// Kept by a traced edge (js.slot.stream), as the stream keeps this.
    stream: *runtime.Instance,
    /// Null once ClearAlgorithms has run.
    transformer: ?Transformer,
    /// [[finishPromise]], traced from the controller (Deferred.traceFrom):
    /// "if it is not undefined, return it" reads it settled too.
    finish_promise: ?Deferred = null,

    pub fn deinit(self: *Controller) void {
        clearAlgorithms(self);
        if (self.finish_promise) |d| d.deinit();
        self.allocator.destroy(self);
    }

    /// VTable.trace_held_nodes (runtime.lifetime.heldNodesOf): a pending
    /// [[finishPromise]]'s capability, traced from the controller (lane
    /// leak2).
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = controllerOf(instance) orelse return;
        if (self.finish_promise) |*finish| finish.traceCapability(tracer);
    }
};

pub fn streamOf(instance: *runtime.Instance) ?*Stream {
    const state = instance.stateAs(interfaces.TransformStream.State) orelse return null;
    return state.own._internal;
}

pub fn controllerOf(instance: *runtime.Instance) ?*Controller {
    const state = instance.stateAs(interfaces.TransformStreamDefaultController.State) orelse return null;
    return state.own._internal;
}

fn streamSlots(instance: *runtime.Instance) *Stream {
    return streamOf(instance).?;
}

// ============================================================================
// Transformer from an author object (§ 6.4.2 SetUpTransformStreamDefault-
// ControllerFromTransformer steps 2-7)
// ============================================================================

/// The Transformer dictionary, converted, plus the object itself as the
/// callbacks' "callback this value".
///
/// Owned values until the controller takes the algorithms over (`attach`,
/// setUpController); then transform, flush and cancel - and `this`, when one
/// of them is present - are values traced from it (js.slot), read for each
/// call and let go by ClearAlgorithms, as an UnderlyingSource's: a
/// transformer whose closure keeps its controller kept the whole transform
/// stream for the realm's life through a strong handle.
///
/// `start` is not one of the controller's algorithms: the constructor takes
/// it out (`takeStart`) before the controller takes the rest over, and
/// invokes it itself (steps 12-13) with the transformer as `this`. start()
/// may clear the algorithms - controller.terminate() and controller.error()
/// run ClearAlgorithms, which frees this dictionary - so nothing of the
/// constructor's call may live here (lane crashes9: the constructor read
/// this dictionary after start() had freed it).
pub const JsTransformer = struct {
    this: ?Value = null,
    start: ?Value = null,
    transform: ?Value = null,
    flush: ?Value = null,
    cancel: ?Value = null,
    /// The controller that traces the values, once attached.
    controller: ?*runtime.Instance = null,
    /// Which members are traced from `controller` (bit per Member).
    traced: u8 = 0,

    const members = [_]Member{ .this, .start, .transform, .flush, .cancel };

    const Member = enum(u3) { this, start, transform, flush, cancel };

    fn bit(member: Member) u8 {
        return @as(u8, 1) << @backingInt(member);
    }

    fn slotOf(member: Member) engine.TracedSlot {
        return switch (member) {
            .this => js.slot.this,
            .start => js.slot.start,
            .transform => js.slot.transform,
            .flush => js.slot.flush,
            .cancel => js.slot.cancel,
        };
    }

    fn field(self: *JsTransformer, member: Member) *?Value {
        return switch (member) {
            .this => &self.this,
            .start => &self.start,
            .transform => &self.transform,
            .flush => &self.flush,
            .cancel => &self.cancel,
        };
    }

    /// `member`, owned for one call (dispose it); null when absent.
    fn get(self: *JsTransformer, realm: Realm, member: Member) ?Value {
        if (self.traced & bit(member) != 0) return js.readTraced(realm, self.controller.?, slotOf(member));
        const value = self.field(member).* orelse return null;
        return js.clone(value) catch null;
    }

    fn release(self: *JsTransformer) void {
        for (members) |member| {
            if (self.traced & bit(member) != 0) js.forgetTraced(self.controller.?, slotOf(member)) else js.disposeOptional(self.field(member));
        }
        self.traced = 0;
        self.controller = null;
    }

    fn usesThis(self: *const JsTransformer) bool {
        return self.transform != null or self.flush != null or self.cancel != null or self.traced & (bit(.transform) | bit(.flush) | bit(.cancel)) != 0;
    }

    fn attachErased(ctx: ?*anyopaque, controller: *runtime.Instance) error{OutOfMemory}!void {
        const self: *JsTransformer = @ptrCast(@alignCast(ctx.?));
        self.controller = controller;
        // start is the constructor's (`takeStart`), never the controller's.
        js.disposeOptional(&self.start);
        for ([_]Member{ .transform, .flush, .cancel }) |member| try self.traceMember(member);
        // `this` for the calls that use it.
        try self.settleThis();
    }

    /// A member that could not be kept stays the dictionary's (the setup
    /// fails, and `release` disposes it).
    fn traceMember(self: *JsTransformer, member: Member) error{OutOfMemory}!void {
        const value = self.field(member).* orelse return;
        try js.keepTracedChecked(self.controller.?, slotOf(member), value);
        js.dispose(value);
        self.field(member).* = null;
        self.traced |= bit(member);
    }

    /// `this` traced if a traced algorithm calls with it, else let go.
    fn settleThis(self: *JsTransformer) error{OutOfMemory}!void {
        if (self.usesThis()) try self.traceMember(.this) else js.disposeOptional(&self.this);
    }

    fn deinitErased(ctx: ?*anyopaque, allocator: std.mem.Allocator) void {
        const self: *JsTransformer = @ptrCast(@alignCast(ctx.?));
        self.release();
        allocator.destroy(self);
    }

    /// transformerDict["start"], owned by the caller from here (dispose it):
    /// the constructor's, for steps 12-13. Taken before the controller takes
    /// the algorithms over (SetUpTransformStreamDefaultControllerFromTransformer,
    /// step 11), so that the call to it uses nothing ClearAlgorithms frees.
    /// Gecko's constructor invokes its local transformerDict.mStart with
    /// transformerObj (dom/streams/TransformStream.cpp,
    /// TransformStream::Constructor step 12); Blink calls "start" on the
    /// transformer object itself, CallOrNoop1(script_state, transformer,
    /// "start", ...) (core/streams/transform_stream.cc,
    /// TransformStream::InitInternal) - neither through the controller's
    /// algorithms.
    pub fn takeStart(self: *JsTransformer) ?Value {
        const start_fn = self.start;
        self.start = null;
        return start_fn;
    }

    fn transformErased(ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance, chunk: Value) js.Error!Value {
        const self: *JsTransformer = @ptrCast(@alignCast(ctx.?));
        // Step 5: invoke transform with « chunk, controller ».
        const f = self.get(realm, .transform) orelse return defaultTransform(realm, controller, chunk);
        defer js.dispose(f);
        const this = self.get(realm, .this);
        defer if (this) |t| js.dispose(t);
        const cb = realm.callbackOf(f);
        const promise = callbacks.call.TransformerTransformCallback.invoke(realm.ctx, &cb, Realm.thisOf(this), .{ .chunk = chunk.value, .controller = controller }) catch |err|
            return js.fromEngineError(err);
        return realm.adoptOwned(promise);
    }

    fn flushErased(ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance) js.Error!Value {
        const self: *JsTransformer = @ptrCast(@alignCast(ctx.?));
        // Steps 3 and 6: invoke flush with « controller ».
        const f = self.get(realm, .flush) orelse return realm.promiseResolvedWithUndefined();
        defer js.dispose(f);
        const this = self.get(realm, .this);
        defer if (this) |t| js.dispose(t);
        const cb = realm.callbackOf(f);
        const promise = callbacks.call.TransformerFlushCallback.invoke(realm.ctx, &cb, Realm.thisOf(this), .{ .controller = controller }) catch |err|
            return js.fromEngineError(err);
        return realm.adoptOwned(promise);
    }

    fn cancelErased(ctx: ?*anyopaque, realm: Realm, _: *runtime.Instance, reason: Value) js.Error!Value {
        const self: *JsTransformer = @ptrCast(@alignCast(ctx.?));
        // Steps 4 and 7: invoke cancel with « reason ».
        const f = self.get(realm, .cancel) orelse return realm.promiseResolvedWithUndefined();
        defer js.dispose(f);
        const this = self.get(realm, .this);
        defer if (this) |t| js.dispose(t);
        const cb = realm.callbackOf(f);
        const promise = callbacks.call.TransformerCancelCallback.invoke(realm.ctx, &cb, Realm.thisOf(this), .{ .reason = reason.value }) catch |err|
            return js.fromEngineError(err);
        return realm.adoptOwned(promise);
    }

    pub const vtable = Transformer.VTable{
        .transform = transformErased,
        .flush = flushErased,
        .cancel = cancelErased,
        .deinit = deinitErased,
        .attach = attachErased,
    };
};

/// Step 2: the default transformAlgorithm - enqueue the chunk unchanged.
fn defaultTransform(realm: Realm, controller: *runtime.Instance, chunk: Value) js.Error!Value {
    // 2.1 Let result be TransformStreamDefaultControllerEnqueue(controller, chunk).
    if (try controllerEnqueueCompletion(realm, controller, chunk)) |e| {
        defer js.dispose(e);
        // 2.2 An abrupt completion is a rejected promise.
        return realm.promiseRejectedWith(e);
    }
    // 2.3
    return realm.promiseResolvedWithUndefined();
}

/// Convert `transformer` to the Transformer dictionary (members in
/// lexicographic order: cancel, flush, readableType, start, transform,
/// writableType). Steps 3-4 of the constructor: a present readableType or
/// writableType is a RangeError.
pub fn convertTransformer(realm: Realm, allocator: std.mem.Allocator, object: ?Value) js.Error!*JsTransformer {
    const dict = try allocator.create(JsTransformer);
    dict.* = .{};
    errdefer {
        dict.release();
        allocator.destroy(dict);
    }
    const obj = object orelse return dict;
    dict.this = try js.clone(obj);
    if (!js.isObject(obj)) return dict;
    dict.cancel = try js.getCallbackMember(realm, obj, "cancel");
    dict.flush = try js.getCallbackMember(realm, obj, "flush");
    if (try js.getMember(realm, obj, "readableType")) |v| {
        js.dispose(v);
        const e = try realm.rangeError("Invalid readableType specified");
        defer js.dispose(e);
        return realm.throwValue(e);
    }
    dict.start = try js.getCallbackMember(realm, obj, "start");
    dict.transform = try js.getCallbackMember(realm, obj, "transform");
    if (try js.getMember(realm, obj, "writableType")) |v| {
        js.dispose(v);
        const e = try realm.rangeError("Invalid writableType specified");
        defer js.dispose(e);
        return realm.throwValue(e);
    }
    return dict;
}

// ============================================================================
// § 6.4.1 Working with transform streams
// ============================================================================

pub fn newStream(ctx: runtime.Context) !*runtime.Instance {
    const instance = try interfaces.TransformStream.init(ctx.allocator, ctx);
    errdefer runtime.Instance.deinit(instance);
    const slots = try ctx.allocator.create(Stream);
    slots.* = .{ .allocator = ctx.allocator, .instance = instance };
    instance.getState(interfaces.TransformStream.State).own._internal = slots;
    return instance;
}

/// InitializeTransformStream(stream, startPromise, writableHighWaterMark,
/// writableSizeAlgorithm, readableHighWaterMark, readableSizeAlgorithm).
/// `start_promise` is borrowed: both sides' setups run the start algorithm
/// that returns it (step 1) here, and the stream keeps it no longer.
pub fn initialize(
    realm: Realm,
    stream_instance: *runtime.Instance,
    start_promise: Deferred,
    writable_hwm: f64,
    writable_size: sw.SizeAlgorithm,
    readable_hwm: f64,
    readable_size: sw.SizeAlgorithm,
) !void {
    const stream = streamSlots(stream_instance);
    // Step 1: Let startAlgorithm be an algorithm that returns startPromise -
    // run by each side's setup below, once (`startAlgorithm`), and never
    // after.
    stream.start_promise = start_promise;
    defer stream.start_promise = null;
    // Both sides keep this stream (their controllers trace it, `attachSide`)
    // and it keeps both: each side's start reaction holds its controller
    // until a microtask at the soonest, so the new stream is its maker's by
    // then (until the first side's setup traces it, it has no wrapper to be
    // collected with).
    // Steps 1-5: the writable side, whose sink is this stream.
    stream.writable = try sw.createWritableStream(realm, stream_instance.ctx, .{ .ctx = stream_instance, .vtable = &sink_vtable }, writable_hwm, writable_size);
    try engine.traceChildChecked(stream_instance, stream.writable.?, js.slot.writable);
    // Steps 6-8: the readable side, whose source is this stream.
    stream.readable = try srd.createReadableStream(realm, stream_instance.ctx, .{ .ctx = stream_instance, .vtable = &source_vtable }, readable_hwm, readable_size);
    try engine.traceChildChecked(stream_instance, stream.readable.?, js.slot.readable);
    // The sides' controllers traced this stream, which made its wrapper; one
    // the engine could not cache leaves it nobody's (the caller frees it).
    if (!engine.hasWrapper(stream_instance)) return error.OutOfMemory;
    // Steps 9-10: backpressure starts undefined and is set to true.
    stream.backpressure = null;
    setBackpressure(realm, stream, true);
    // Step 11: Set stream.[[controller]] to undefined.
    stream.controller = null;
}

/// TransformStreamError(stream, e)
pub fn errorStream(realm: Realm, stream_instance: *runtime.Instance, e: Value) void {
    const stream = streamSlots(stream_instance);
    // Step 1: Perform ! ReadableStreamDefaultControllerError(stream.[[readable]].[[controller]], e).
    if (stream.readable) |r| srd.defaultControllerError(realm, srd.streamOf(r).?.controller.?, e);
    // Step 2: Perform ! TransformStreamErrorWritableAndUnblockWrite(stream, e).
    errorWritableAndUnblockWrite(realm, stream_instance, e);
}

/// TransformStreamErrorWritableAndUnblockWrite(stream, e)
fn errorWritableAndUnblockWrite(realm: Realm, stream_instance: *runtime.Instance, e: Value) void {
    const stream = streamSlots(stream_instance);
    // Step 1: Perform ! TransformStreamDefaultControllerClearAlgorithms(stream.[[controller]]).
    if (stream.controller) |c| clearAlgorithms(controllerOf(c).?);
    // Step 2: Perform ! WritableStreamDefaultControllerErrorIfNeeded(stream.[[writable]].[[controller]], e).
    if (stream.writable) |w| sw.controllerErrorIfNeeded(realm, sw.streamOf(w).?.controller.?, e);
    // Step 3: Perform ! TransformStreamUnblockWrite(stream).
    unblockWrite(realm, stream);
}

/// TransformStreamSetBackpressure(stream, backpressure)
fn setBackpressure(realm: Realm, stream: *Stream, backpressure: bool) void {
    // Step 2: resolve the current change promise - in its slot, which the
    // stream's trace reads: it leaves the slot before it ends, and before the
    // new one, whose making can collect, is made.
    if (stream.backpressure_change_promise) |d| {
        d.resolveUndefined(realm);
        stream.backpressure_change_promise = null;
        d.deinit();
    }
    // Step 3: Set stream.[[backpressureChangePromise]] to a new promise -
    // handed over: while it is pending its capability holds it, traced from
    // the stream (lane leak2).
    stream.backpressure_change_promise = Deferred.init(realm) catch null;
    if (stream.backpressure_change_promise) |*d| {
        d.handOver();
        d.keepCapabilityTraced(stream.instance);
    }
    // Step 4
    stream.backpressure = backpressure;
}

/// TransformStreamUnblockWrite(stream)
fn unblockWrite(realm: Realm, stream: *Stream) void {
    if (stream.backpressure == true) setBackpressure(realm, stream, false);
}

// ============================================================================
// § 6.4.2 Default controllers
// ============================================================================

pub fn newController(ctx: runtime.Context, stream_instance: *runtime.Instance, transformer: Transformer) !*runtime.Instance {
    const instance = try interfaces.TransformStreamDefaultController.init(ctx.allocator, ctx);
    errdefer runtime.Instance.deinit(instance);
    const slots = try ctx.allocator.create(Controller);
    slots.* = .{ .allocator = ctx.allocator, .instance = instance, .stream = stream_instance, .transformer = transformer };
    instance.getState(interfaces.TransformStreamDefaultController.State).own._internal = slots;
    return instance;
}

/// SetUpTransformStreamDefaultController(stream, controller, ...)
pub fn setUpController(realm: Realm, stream_instance: *runtime.Instance, controller_instance: *runtime.Instance) !void {
    _ = realm;
    // Steps 3-7: link them - each keeps the other; the algorithms are in the
    // controller's slots, and it takes them over (their values traced).
    streamSlots(stream_instance).controller = controller_instance;
    js.traceBoth(stream_instance, js.slot.controller, controller_instance, js.slot.stream) catch |err| {
        streamSlots(stream_instance).controller = null;
        return err;
    };
    const c = controllerOf(controller_instance).?;
    if (c.transformer) |t| if (t.vtable.attach) |attach| try attach(t.ctx, controller_instance);
}

/// TransformStreamDefaultControllerClearAlgorithms(controller)
fn clearAlgorithms(c: *Controller) void {
    if (c.transformer) |t| t.vtable.deinit(t.ctx, c.allocator);
    c.transformer = null;
}

/// TransformStreamDefaultControllerEnqueue(controller, chunk), returning its
/// abrupt completion's value (owned) instead of throwing it.
pub fn controllerEnqueueCompletion(realm: Realm, controller_instance: *runtime.Instance, chunk: Value) js.Error!?Value {
    const c = controllerOf(controller_instance).?;
    const stream = streamSlots(c.stream);
    // Step 2: Let readableController be stream.[[readable]].[[controller]].
    const readable_controller = srd.streamOf(stream.readable.?).?.controller.?;
    // Step 3: a readable side that cannot take a chunk is a TypeError.
    if (!srd.defaultCanCloseOrEnqueue(srd.defaultControllerOf(readable_controller).?)) {
        return try realm.typeError("Readable side is not in a state that permits enqueue");
    }
    // Step 4: Let enqueueResult be ReadableStreamDefaultControllerEnqueue(readableController, chunk).
    if (try srd.defaultControllerEnqueueCompletion(realm, readable_controller, chunk)) |e| {
        defer js.dispose(e);
        // 5.1 Perform ! TransformStreamErrorWritableAndUnblockWrite(stream, enqueueResult.[[Value]]).
        errorWritableAndUnblockWrite(realm, c.stream, e);
        // 5.2 Throw stream.[[readable]].[[storedError]].
        const readable = srd.streamOf(stream.readable.?).?;
        if (!readable.has_stored_error) return try js.clone(e);
        return srd.storedError(readable);
    }
    // Steps 6-7: publish backpressure.
    const backpressure = srd.defaultHasBackpressure(srd.defaultControllerOf(readable_controller).?);
    if (stream.backpressure == null or backpressure != stream.backpressure.?) setBackpressure(realm, stream, true);
    return null;
}

/// TransformStreamDefaultControllerError(controller, e)
pub fn controllerError(realm: Realm, controller_instance: *runtime.Instance, e: Value) void {
    errorStream(realm, controllerOf(controller_instance).?.stream, e);
}

/// TransformStreamDefaultControllerPerformTransform(controller, chunk). Owned promise.
fn performTransform(realm: Realm, controller_instance: *runtime.Instance, chunk: Value) js.Error!Value {
    const c = controllerOf(controller_instance).?;
    // Step 1: Let transformPromise be the result of the transform algorithm.
    const transform_promise = blk: {
        const t = c.transformer orelse break :blk try realm.promiseResolvedWithUndefined();
        break :blk try t.vtable.transform(t.ctx, realm, controller_instance, chunk);
    };
    defer js.dispose(transform_promise);
    // Step 2: react with rejection steps that error the stream and rethrow.
    const holder = try c.allocator.create(TransformReaction);
    const hold = js.Hold.take(c.stream) catch |err| {
        c.allocator.destroy(holder);
        return err;
    };
    holder.* = .{ .deferred = Deferred.init(realm) catch |err| {
        hold.give();
        c.allocator.destroy(holder);
        return err;
    }, .stream = c.stream, .hold = hold, .allocator = c.allocator, .realm = realm };
    // The reaction only settles it: handed out.
    const result = holder.deferred.takePromise();
    realm.react(transform_promise, TransformReaction, holder, TransformReaction.fulfilled, TransformReaction.rejected, TransformReaction.finish) catch {
        holder.deferred.resolveUndefined(realm);
        holder.finish();
    };
    return result;
}

const TransformReaction = struct {
    deferred: Deferred,
    stream: *runtime.Instance,
    /// The transform stream, until the transform's promise settles.
    hold: js.Hold,
    allocator: std.mem.Allocator,
    realm: Realm,

    fn finish(self: *TransformReaction) void {
        const hold = self.hold;
        self.deferred.deinit();
        self.allocator.destroy(self);
        hold.give();
    }

    fn fulfilled(self: *TransformReaction, _: Value) void {
        self.deferred.resolveUndefined(self.realm);
        self.finish();
    }

    fn rejected(self: *TransformReaction, r: Value) void {
        // 2.1 Perform ! TransformStreamError(controller.[[stream]], r).
        if (self.hold.alive()) errorStream(self.realm, self.stream, r);
        // 2.2 Throw r.
        self.deferred.reject(self.realm, r);
        self.finish();
    }
};

/// TransformStreamDefaultControllerTerminate(controller)
pub fn controllerTerminate(realm: Realm, controller_instance: *runtime.Instance) js.Error!void {
    const c = controllerOf(controller_instance).?;
    const stream = streamSlots(c.stream);
    // Steps 2-3: close the readable side.
    srd.defaultControllerClose(realm, srd.streamOf(stream.readable.?).?.controller.?);
    // Steps 4-5: error the writable side with a TypeError.
    const e = try realm.typeError("TransformStream terminated");
    defer js.dispose(e);
    errorWritableAndUnblockWrite(realm, c.stream, e);
}

/// ReadableStreamDefaultControllerGetDesiredSize of the readable side.
pub fn controllerDesiredSize(controller_instance: *runtime.Instance) ?f64 {
    const c = controllerOf(controller_instance).?;
    const stream = streamSlots(c.stream);
    const readable_controller = srd.streamOf(stream.readable.?).?.controller.?;
    return srd.defaultGetDesiredSize(srd.defaultControllerOf(readable_controller).?);
}

// ============================================================================
// § 6.4.3 Default sinks and § 6.4.4 default sources
// ============================================================================

fn startAlgorithm(ctx: ?*anyopaque, _: Realm, _: *runtime.Instance) js.Error!js.Completion {
    const stream_instance: *runtime.Instance = @ptrCast(@alignCast(ctx.?));
    // InitializeTransformStream step 1: an algorithm that returns startPromise.
    const d = streamSlots(stream_instance).start_promise.?;
    return .{ .normal = try js.clone(d.promise) };
}

/// TransformStreamDefaultSinkWriteAlgorithm(stream, chunk). `writable_controller`
/// is the writable side's controller, whose write in flight this is.
fn sinkWrite(ctx: ?*anyopaque, realm: Realm, writable_controller: *runtime.Instance, chunk: Value) js.Error!Value {
    const stream_instance: *runtime.Instance = @ptrCast(@alignCast(ctx.?));
    const stream = streamSlots(stream_instance);
    // Step 2
    const controller = stream.controller.?;
    // Step 3: wait out backpressure first.
    if (stream.backpressure == true) {
        // 3.1 Let backpressureChangePromise be stream.[[backpressureChangePromise]]
        // - pending (TransformStreamSetBackpressure replaces it as it
        // resolves it).
        const change = stream.backpressure_change_promise.?.pendingPromise() orelse return error.OutOfMemory;
        defer js.dispose(change);
        var deferred = try Deferred.init(realm);
        const wait = stream.allocator.create(BackpressureWait) catch |err| {
            deferred.deinit();
            return err;
        };
        const hold = js.Hold.take(stream_instance) catch |err| {
            stream.allocator.destroy(wait);
            deferred.deinit();
            return err;
        };
        // The reaction only settles its promise: handed out.
        const result = deferred.takePromise();
        wait.* = .{ .deferred = deferred, .stream = stream_instance, .controller = controller, .writable_controller = writable_controller, .hold = hold, .allocator = stream.allocator, .realm = realm };
        // 3.3 React to backpressureChangePromise.
        realm.react(change, BackpressureWait, wait, BackpressureWait.fulfilled, BackpressureWait.rejected, BackpressureWait.finish) catch {
            wait.finish();
        };
        return result;
    }
    // Step 4
    return performTransform(realm, controller, chunk);
}

/// Step 3.3's reaction. It keeps no chunk: the chunk it transforms is the
/// writable side's write in flight, at the head of that controller's
/// [[queue]] until the write settles, where the fulfillment steps read it
/// (sw.inFlightChunk). Blink's ResponseFunction traces its chunk_
/// (transform_stream.cc); a strong hold of it here was a root that a write
/// waiting for backpressure that never changes - nothing reads the readable
/// side - kept, with its realm once its document was destroyed (lane
/// leak2).
const BackpressureWait = struct {
    deferred: Deferred,
    stream: *runtime.Instance,
    controller: *runtime.Instance,
    /// The writable side's controller, kept by the stream's edges while the
    /// hold below keeps the stream.
    writable_controller: *runtime.Instance,
    /// The transform stream (and through its edge its controller) until
    /// backpressure changes. A write nobody relieves - the readable side
    /// never read - holds it until its realm ends (design section 4).
    hold: js.Hold,
    allocator: std.mem.Allocator,
    realm: Realm,

    fn finish(self: *BackpressureWait) void {
        const hold = self.hold;
        self.deferred.deinit();
        self.allocator.destroy(self);
        hold.give();
    }

    /// 3.3 fulfillment steps.
    fn fulfilled(self: *BackpressureWait, _: Value) void {
        defer self.finish();
        if (!self.hold.alive()) return;
        const realm = self.realm;
        const writable = sw.streamOf(streamSlots(self.stream).writable.?).?;
        // 3.3.3 erroring: throw its stored error.
        if (writable.state == .erroring) {
            const stored_error = sw.storedError(writable);
            defer js.dispose(stored_error);
            self.deferred.reject(realm, stored_error);
            return;
        }
        // 3.3.5 Return ! TransformStreamDefaultControllerPerformTransform(controller, chunk).
        const chunk = sw.inFlightChunk(self.writable_controller) orelse return self.deferred.resolveUndefined(realm);
        defer js.dispose(chunk);
        const p = performTransform(realm, self.controller, chunk) catch {
            self.deferred.resolveUndefined(realm);
            return;
        };
        defer js.dispose(p);
        self.deferred.resolve(realm, p);
    }

    fn rejected(self: *BackpressureWait, r: Value) void {
        self.deferred.reject(self.realm, r);
        self.finish();
    }
};

/// TransformStreamDefaultSinkAbortAlgorithm(stream, reason)
fn sinkAbort(ctx: ?*anyopaque, realm: Realm, _: *runtime.Instance, reason: Value) js.Error!Value {
    const stream_instance: *runtime.Instance = @ptrCast(@alignCast(ctx.?));
    return finishWith(realm, stream_instance, .abort, reason);
}

/// TransformStreamDefaultSinkCloseAlgorithm(stream)
fn sinkClose(ctx: ?*anyopaque, realm: Realm, _: *runtime.Instance) js.Error!Value {
    const stream_instance: *runtime.Instance = @ptrCast(@alignCast(ctx.?));
    return finishWith(realm, stream_instance, .close, null);
}

/// TransformStreamDefaultSourceCancelAlgorithm(stream, reason)
fn sourceCancel(ctx: ?*anyopaque, realm: Realm, _: *runtime.Instance, reason: Value) js.Error!Value {
    const stream_instance: *runtime.Instance = @ptrCast(@alignCast(ctx.?));
    return finishWith(realm, stream_instance, .cancel, reason);
}

/// TransformStreamDefaultSourcePullAlgorithm(stream)
fn sourcePull(ctx: ?*anyopaque, realm: Realm, _: *runtime.Instance) js.Error!Value {
    const stream_instance: *runtime.Instance = @ptrCast(@alignCast(ctx.?));
    const stream = streamSlots(stream_instance);
    // Step 3: Perform ! TransformStreamSetBackpressure(stream, false).
    setBackpressure(realm, stream, false);
    // Step 4: Return stream.[[backpressureChangePromise]] - pending: step 3
    // just made it.
    return stream.backpressure_change_promise.?.pendingPromise() orelse error.OutOfMemory;
}

const FinishKind = enum { abort, close, cancel };

/// The three algorithms that settle controller.[[finishPromise]]: the sink's
/// abort (§ 6.4.3) and close, and the source's cancel (§ 6.4.4).
fn finishWith(realm: Realm, stream_instance: *runtime.Instance, kind: FinishKind, reason: ?Value) js.Error!Value {
    const stream = streamSlots(stream_instance);
    const c = controllerOf(stream.controller.?).?;
    // Step 2: already finishing: the same promise.
    if (c.finish_promise) |f| return f.promiseOf() orelse error.OutOfMemory;
    // Step 4: Let controller.[[finishPromise]] be a new promise, traced from
    // the controller (step 2 reads it again, settled or not).
    c.finish_promise = try Deferred.init(realm);
    c.finish_promise.?.traceFrom(c.instance, js.slot.finish_promise);
    c.finish_promise.?.keepCapabilityTraced(c.instance);
    // Step 5: Let the algorithm's promise be the result of cancel or flush.
    const p = blk: {
        const t = c.transformer orelse break :blk try realm.promiseResolvedWithUndefined();
        break :blk switch (kind) {
            .abort, .cancel => try t.vtable.cancel(t.ctx, realm, stream.controller.?, reason.?),
            .close => try t.vtable.flush(t.ctx, realm, stream.controller.?),
        };
    };
    defer js.dispose(p);
    // Step 6: Perform ! TransformStreamDefaultControllerClearAlgorithms(controller).
    clearAlgorithms(c);
    // Step 7: react. The reason its steps use is traced from the controller
    // until they run (js.slot.finish_reason): Blink's reaction traces it, as
    // a member of its callable; a strong hold of it was a root a flush or
    // cancel that never settles kept, with its realm (lane leak2). The
    // controller sets a finish going once ([[finishPromise]], step 2), so
    // the slot is this reaction's.
    const reaction = try stream.allocator.create(FinishReaction);
    if (reason) |r| js.keepTracedChecked(c.instance, js.slot.finish_reason, r) catch |err| {
        stream.allocator.destroy(reaction);
        return err;
    };
    const hold = js.Hold.take(stream_instance) catch |err| {
        if (reason != null) js.forgetTraced(c.instance, js.slot.finish_reason);
        stream.allocator.destroy(reaction);
        return err;
    };
    reaction.* = .{ .stream = stream_instance, .controller = c.instance, .kind = kind, .has_reason = reason != null, .hold = hold, .allocator = stream.allocator, .realm = realm };
    realm.react(p, FinishReaction, reaction, FinishReaction.fulfilled, FinishReaction.rejected, FinishReaction.finish) catch reaction.finish();
    // Step 8: Return controller.[[finishPromise]].
    return c.finish_promise.?.promiseOf() orelse error.OutOfMemory;
}

const FinishReaction = struct {
    stream: *runtime.Instance,
    /// The stream's controller, the reason's keeper - kept by the stream's
    /// edge while the hold below keeps the stream.
    controller: *runtime.Instance,
    kind: FinishKind,
    /// A reason was given (abort, cancel): it is in the controller's
    /// js.slot.finish_reason (`reason`).
    has_reason: bool,
    /// The transform stream, until the flush or cancel promise settles.
    hold: js.Hold,
    allocator: std.mem.Allocator,
    realm: Realm,

    fn finish(self: *FinishReaction) void {
        const hold = self.hold;
        // The reason has done its work. A stream its realm's end freed has
        // no slot left to end.
        if (self.has_reason and hold.alive()) js.forgetTraced(self.controller, js.slot.finish_reason);
        self.allocator.destroy(self);
        hold.give();
    }

    /// The reason the abort or cancel steps use, OWNED (dispose it):
    /// undefined when its slot could not be read.
    fn reason(self: *FinishReaction) Value {
        return js.readTraced(self.realm, self.controller, js.slot.finish_reason) orelse .{ .value = .undefined, .realm = self.realm.ctx };
    }

    fn finishPromise(self: *FinishReaction) ?Deferred {
        const stream = streamSlots(self.stream);
        return controllerOf(stream.controller.?).?.finish_promise;
    }

    /// 7.1: the algorithm's promise was fulfilled.
    fn fulfilled(self: *FinishReaction, _: Value) void {
        defer self.finish();
        if (!self.hold.alive()) return;
        const realm = self.realm;
        const stream = streamSlots(self.stream);
        const finish_promise = self.finishPromise() orelse return;
        switch (self.kind) {
            .abort, .close => {
                const readable = srd.streamOf(stream.readable.?).?;
                // 7.1.1 An errored readable side rejects with its error.
                if (readable.state == .errored) {
                    const stored_error = srd.storedError(readable);
                    defer js.dispose(stored_error);
                    return finish_promise.reject(realm, stored_error);
                }
                // 7.1.2 Otherwise error (abort) or close (close) it, and resolve.
                const readable_controller = readable.controller.?;
                if (self.kind == .abort) {
                    const r = self.reason();
                    defer js.dispose(r);
                    srd.defaultControllerError(realm, readable_controller, r);
                } else {
                    srd.defaultControllerClose(realm, readable_controller);
                }
                finish_promise.resolveUndefined(realm);
            },
            .cancel => {
                const writable = sw.streamOf(stream.writable.?).?;
                // 7.1.1 An errored writable side rejects with its error.
                if (writable.state == .errored) {
                    const stored_error = sw.storedError(writable);
                    defer js.dispose(stored_error);
                    return finish_promise.reject(realm, stored_error);
                }
                // 7.1.2 Otherwise error it if needed, unblock, and resolve.
                const r = self.reason();
                defer js.dispose(r);
                sw.controllerErrorIfNeeded(realm, writable.controller.?, r);
                unblockWrite(realm, stream);
                finish_promise.resolveUndefined(realm);
            },
        }
    }

    /// 7.2: the algorithm's promise was rejected with r.
    fn rejected(self: *FinishReaction, r: Value) void {
        defer self.finish();
        if (!self.hold.alive()) return;
        const realm = self.realm;
        const stream = streamSlots(self.stream);
        const finish_promise = self.finishPromise() orelse return;
        switch (self.kind) {
            .abort, .close => srd.defaultControllerError(realm, srd.streamOf(stream.readable.?).?.controller.?, r),
            .cancel => {
                sw.controllerErrorIfNeeded(realm, sw.streamOf(stream.writable.?).?.controller.?, r);
                unblockWrite(realm, stream);
            },
        }
        finish_promise.reject(realm, r);
    }
};

const sink_vtable = sw.Sink.VTable{
    .start = startAlgorithm,
    .write = sinkWrite,
    .close = sinkClose,
    .abort = sinkAbort,
    .deinit = noDeinit,
    .attach = attachSide,
};

const source_vtable = srd.Source.VTable{
    .start = startAlgorithm,
    .pull = sourcePull,
    .cancel = sourceCancel,
    .deinit = noDeinit,
    .attach = attachSide,
};

fn noDeinit(_: ?*anyopaque, _: std.mem.Allocator) void {}

/// A side's controller keeps the transform stream its algorithms run on
/// (`ctx`): `readable` alone keeps the transform it pulls through.
fn attachSide(ctx: ?*anyopaque, controller: *runtime.Instance) error{OutOfMemory}!void {
    const stream_instance: *runtime.Instance = @ptrCast(@alignCast(ctx.?));
    engine.traceChildChecked(controller, stream_instance, js.slot.source) catch return error.OutOfMemory;
}

/// newWithSides' edges: the stream keeps both sides, and each side's
/// controller the stream (lane traceerr1: any that fails fails the steps).
fn drawSideEdges(stream_instance: *runtime.Instance, readable: *runtime.Instance, writable: *runtime.Instance) engine.Error!void {
    try engine.traceChildChecked(stream_instance, writable, js.slot.writable);
    try engine.traceChildChecked(stream_instance, readable, js.slot.readable);
    if (srd.streamOf(readable)) |side| if (side.controller) |controller| try engine.traceChildChecked(controller, stream_instance, js.slot.source);
    if (sw.streamOf(writable)) |side| if (side.controller) |controller| try engine.traceChildChecked(controller, stream_instance, js.slot.source);
}

/// TransformStream's transfer-receiving steps 3-5 (§ 6.2.5): a new
/// TransformStream of `ctx` whose [[readable]] and [[writable]] are the sides
/// already received in this realm, with [[backpressure]],
/// [[backpressureChangePromise]] and [[controller]] undefined - no
/// transformer runs here; the transform happens where the original is. Each
/// side's controller keeps it, as an initialized stream's sides do
/// (`attachSide`), and that edge makes its wrapper: the wrapper cache owns it.
pub fn newWithSides(ctx: runtime.Context, readable: *runtime.Instance, writable: *runtime.Instance) !*runtime.Instance {
    const stream_instance = try newStream(ctx);
    const generation = runtime.SlabAllocator.generationOf(stream_instance);
    const stream = streamSlots(stream_instance);
    // Steps 3-4.
    stream.readable = readable;
    stream.writable = writable;
    // Step 5: backpressure, its promise and the controller stay undefined.
    drawSideEdges(stream_instance, readable, writable) catch |err| {
        stream_instance.releaseIfUnwrapped(generation);
        return err;
    };
    if (!engine.hasWrapper(stream_instance)) {
        stream_instance.releaseIfUnwrapped(generation);
        return error.OutOfMemory;
    }
    return stream_instance;
}

// ============================================================================
// § 9.3 "Set up a TransformStream" for other specifications
// ============================================================================

/// Set up a new TransformStream whose algorithms are `transformer`'s: HWM 1
/// and 0, size 1, startPromise resolved with undefined. The stream is
/// wrapped, so the wrapper cache owns it.
/// Ownership of `transformer` passes at this call, including on failure.
/// Failed setup destroys its native algorithms once. Objects already held by
/// the realm's wrapper cache remain its responsibility until realm teardown.
pub fn setUp(realm: Realm, ctx: runtime.Context, transformer: Transformer) !*runtime.Instance {
    var owns_transformer = true;
    errdefer if (owns_transformer) transformer.vtable.deinit(transformer.ctx, ctx.allocator);
    const stream_instance = try newStream(ctx);
    const stream_generation = runtime.SlabAllocator.generationOf(stream_instance);
    errdefer stream_instance.releaseIfUnwrapped(stream_generation);
    // Step 8: Let startPromise be a promise resolved with undefined - this
    // algorithm's own, as the constructor's is (`initialize` borrows it).
    const start = try Deferred.initResolved(realm);
    defer start.deinit();
    // Step 9: InitializeTransformStream(stream, startPromise, 1, size 1, 0, size 1).
    try initialize(realm, stream_instance, start, 1, .one, 0, .one);
    // Steps 10-11: a new controller with the given algorithms.
    const controller = try newController(ctx, stream_instance, transformer);
    owns_transformer = false;
    const controller_generation = runtime.SlabAllocator.generationOf(controller);
    errdefer {
        clearAlgorithms(controllerOf(controller).?);
        controller.releaseIfUnwrapped(controller_generation);
    }
    try setUpController(realm, stream_instance, controller);
    return stream_instance;
}

/// "Enqueue" `chunk` into a TransformStream (§ 9.3). Returns the abrupt
/// completion's value (owned), if any.
pub fn enqueue(realm: Realm, stream_instance: *runtime.Instance, chunk: Value) js.Error!?Value {
    return controllerEnqueueCompletion(realm, streamSlots(stream_instance).controller.?, chunk);
}

// ============================================================================
// GenericTransformStream mixin hook
// ============================================================================
// lint-impls: hook for CompressionStream, DecompressionStream, TextDecoderStream, TextEncoderStream

pub const GenericTransformGetter = *const fn (instance: *runtime.Instance) ?*runtime.Instance;

var generic_transform_getters: Hook(List(GenericTransformGetter, 8)) = .init(.empty);

/// Register a GenericTransformStream includer's backing-TransformStream getter
/// (called from its installHooks() at process start; idempotent).
pub fn installGenericTransform(getter: GenericTransformGetter) void {
    const list = generic_transform_getters.installing();
    if (!list.contains(getter)) list.append(getter);
}

/// Return the backing TransformStream of a GenericTransformStream includer,
/// or null if `instance` is not one of the registered includers or has no
/// backing transform.
pub fn genericTransformOf(instance: *runtime.Instance) ?*runtime.Instance {
    for (generic_transform_getters.read().slice()) |getter| {
        if (getter(instance)) |transform| return transform;
    }
    return null;
}
