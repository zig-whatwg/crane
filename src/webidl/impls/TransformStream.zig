//! TransformStream Implementation
//!
//! WHATWG Streams Standard § 6.2: https://streams.spec.whatwg.org/#ts-class
//!
//! The IDL surface only; the slots and algorithms are in `streams_transform.zig`.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const webidl = @import("webidl");
const engine = @import("engine");
const callbacks = @import("callbacks");
const js = @import("dom").streams_js;
const sw = @import("dom").streams_writable;
const st = @import("dom").streams_transform;

pub const State = interfaces.TransformStream.State;
pub const InternalState = st.Stream;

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

/// `new TransformStream(transformer, writableStrategy, readableStrategy)` - § 6.2.4.
pub fn call_constructor(ctx: runtime.Context, transformer: webidl.Opt(runtime.JSValue), writableStrategy: webidl.Opt(dictionaries.QueuingStrategy), readableStrategy: webidl.Opt(dictionaries.QueuingStrategy)) !*runtime.Instance {
    const writable_strategy = if (writableStrategy.was_passed) writableStrategy.value else dictionaries.QueuingStrategy{};
    const readable_strategy = if (readableStrategy.was_passed) readableStrategy.value else dictionaries.QueuingStrategy{};
    // Each strategy's `size` callback is BORROWED for the call, as every
    // converted value is: the binding releases it when the constructor
    // returns, and only ExtractSizeAlgorithm keeps it - step 6 the
    // readable's, step 8 the writable's.
    const realm = try js.Realm.ofContext(ctx);

    // Step 1: If transformer is missing, set it to null. It is typed
    // `object`: undefined is "missing", any other non-object throws.
    var transformer_object: ?js.Value = null;
    defer js.disposeOptional(&transformer_object);
    if (transformer.was_passed) switch (transformer.value) {
        .undefined => {},
        .handle => {
            const value = try realm.fromRuntime(transformer.value);
            if (!js.isObject(value)) {
                js.dispose(value);
                return error.TypeError;
            }
            transformer_object = value;
        },
        else => return error.TypeError,
    };

    // Steps 2-4: convert; readableType or writableType is a RangeError.
    const dict = try st.convertTransformer(realm, ctx.allocator, transformer_object);
    var owned_dict: ?*st.JsTransformer = dict;
    errdefer if (owned_dict) |d| st.JsTransformer.vtable.deinit(d, ctx.allocator);
    // transformerDict["start"] stays the constructor's, for steps 12-13: the
    // controller takes the other members over at step 11, and start() itself
    // may clear them (controller.terminate(), controller.error()), freeing
    // the dictionary under a call that still used it (lane crashes9). Gecko's
    // constructor invokes its local transformerDict.mStart with
    // transformerObj (dom/streams/TransformStream.cpp, step 12); Blink calls
    // "start" on the transformer object, CallOrNoop1(script_state,
    // transformer, "start", ...) (core/streams/transform_stream.cc,
    // InitInternal).
    const start_callback = dict.takeStart();
    defer if (start_callback) |f| js.dispose(f);

    // Steps 5-8: the two strategies. ExtractSizeAlgorithm keeps its
    // callback, and releases it itself if it fails.
    const readable_hwm = try sw.extractHighWaterMark(readable_strategy, 0);
    var readable_size = try sw.extractSizeAlgorithm(readable_strategy);
    errdefer if (readable_size == .callback) js.dispose(readable_size.callback);
    const writable_hwm = try sw.extractHighWaterMark(writable_strategy, 1);
    var writable_size = try sw.extractSizeAlgorithm(writable_strategy);
    errdefer if (writable_size == .callback) js.dispose(writable_size.callback);

    // Step 9: Let startPromise be a new promise. The constructor's own: no
    // internal slot of the stream holds it (6.2.2), so it goes when the
    // constructor returns, settled (steps 12-13) or not (start() threw) -
    // after that only the sides' start reactions wait on it, and they go
    // with it once nothing else reaches the stream. Kept by the stream (a
    // strong handle), one that never settled kept the whole stream until
    // its realm ended (tests/v8/ctor1_transform_stream_start_test.zig).
    const start_promise = try js.Deferred.init(realm);
    defer start_promise.deinit();

    // Step 10: Perform ! InitializeTransformStream(this, startPromise, ...).
    const instance = try st.newStream(ctx);
    // Until it is returned, the construction is the stream's only owner: a
    // failed step frees it whole when no wrapper took it. Once the sides'
    // setup traced it (InitializeTransformStream), it is its wrapper's, and
    // goes with everything it reaches when script lets go - a controller
    // start() kept still works on it meanwhile (Instance.releaseIfUnwrapped).
    const instance_generation = runtime.SlabAllocator.generationOf(instance);
    errdefer instance.releaseIfUnwrapped(instance_generation);
    const sizes_taken = .{ writable_size, readable_size };
    writable_size = .one;
    readable_size = .one;
    try st.initialize(realm, instance, start_promise, writable_hwm, sizes_taken[0], readable_hwm, sizes_taken[1]);

    // Step 11: Perform ? SetUpTransformStreamDefaultControllerFromTransformer(this, transformer, transformerDict).
    const controller = try st.newController(ctx, instance, .{ .ctx = dict, .vtable = &st.JsTransformer.vtable });
    owned_dict = null;
    // The same for the controller: whole when its setup did not wrap it.
    const controller_generation = runtime.SlabAllocator.generationOf(controller);
    errdefer controller.releaseIfUnwrapped(controller_generation);
    try st.setUpController(realm, instance, controller);

    // Step 12: If transformerDict["start"] exists, then resolve startPromise
    // with the result of invoking transformerDict["start"] with argument list
    // « this.[[controller]] » and callback this value transformer - the
    // constructor's own values; the dictionary is the controller's now.
    // Step 13: Otherwise, resolve startPromise with undefined.
    if (start_callback) |start_fn| {
        switch (try realm.invokeAny(callbacks.call.TransformerStartCallback, start_fn, transformer_object, .{ .controller = controller })) {
            .normal => |v| {
                defer js.dispose(v);
                start_promise.resolve(realm, v);
            },
            .thrown => |e| {
                defer js.dispose(e);
                return realm.throwValue(e);
            },
        }
    } else {
        start_promise.resolveUndefined(realm);
    }
    return instance;
}

/// `readable` - § 6.2.4: Return this.[[readable]].
pub fn get_readable(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const stream = st.streamOf(instance) orelse return error.TypeError;
    return stream.readable orelse error.InvalidStateError;
}

/// `writable` - § 6.2.4: Return this.[[writable]].
pub fn get_writable(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const stream = st.streamOf(instance) orelse return error.TypeError;
    return stream.writable orelse error.InvalidStateError;
}
