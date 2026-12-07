//! JavaScript interop for the Streams implementation, over the engine
//! protocol (`@import("engine")`).
//!
//! The Streams algorithms are written in terms of four JavaScript notions -
//! values, promises you can settle, reactions to a promise, and invoking an
//! author callback - and each needs one exact behaviour that the older
//! streams code approximated (errors became TypeError strings, `start()` ran
//! with `this` undefined). This file is that behaviour, once, on engine
//! operations: no engine handle type appears here or in its consumers.
//!
//! ## Values
//!
//! A `Value` is an engine value together with the realm it belongs to, so the
//! realm-less `clone(v)` and `dispose(v)` keep working: holding a value needs
//! a realm (`engine.retainValue`), and a JavaScriptCore value always pairs
//! with its context anyway. A comment on each function says who owns what it
//! returns; "owned" means the caller disposes it exactly once. Disposing a
//! primitive, or a platform object named by `.instance`, does nothing -
//! neither holds an engine resource - so every Value may be disposed alike.
//!
//! ## Lifetime of the objects the reactions point at
//!
//! Streams objects reach each other through Zig pointers, and a streams
//! object lives exactly as long as its wrapper: the wrappers are weak, as any
//! platform object's, and the collector frees an instance with its wrapper.
//! So every pointer that must stay valid is one of two things
//! (tmp/plans/streams-lifetime-design.md; Blink's core/streams classes
//! Trace() the same members):
//! - a traced edge (engine.traceChild): between the objects of one stream - a
//!   stream and its controller, its reader, a BYOB request - and from a
//!   controller to what its algorithms close over; peers die together;
//! - a `Hold` (below): pending work - a reaction, a pipe, a tee, an iterator,
//!   a network source - keeps what it will touch until it ends, given back
//!   in exactly one of its ends. A new stream is held by its setup, then by
//!   its start reaction until start's promise settles (a microtask at the
//!   soonest), so whoever made it has it by then.
//! The JavaScript values a controller runs (an underlying source's
//! callbacks and `this`, a size function) are traced from it too
//! (`TracedAlgorithms`): a strong handle on a closure that reaches the
//! controller would keep the whole stream for its realm's life.

const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const engine = @import("engine");

/// An engine value and the realm it belongs to.
pub const Value = struct {
    value: runtime.JSValue,
    realm: runtime.Context,
};

pub const Error = error{
    /// A JavaScript exception is pending; the binding lets it propagate
    /// instead of throwing a second one.
    ExceptionPending,
    NoIsolate,
    NoContext,
    OutOfMemory,
    /// The engine refused to create a value or run a call (termination, no
    /// realm behind the context, out of handles).
    V8Failure,
};

/// An engine failure as this file's error: what is pending stays pending,
/// anything else is a failure to act.
pub fn fromEngineError(err: engine.Error) Error {
    return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.ExceptionPending => error.ExceptionPending,
        else => error.V8Failure,
    };
}

/// An engine result as a Value of `realm`: the Owned's value, now the Value's
/// holder's to dispose.
fn adopt(realm: runtime.Context, owned: engine.Owned) Value {
    return .{ .value = owned.take(), .realm = realm };
}

/// The realm a streams object runs in.
pub const Realm = struct {
    ctx: runtime.Context,

    pub fn of(instance: *const runtime.Instance) Error!Realm {
        return ofContext(instance.ctx);
    }

    /// A realm with no engine realm behind it (retired, or never made) runs
    /// nothing.
    pub fn ofContext(ctx: runtime.Context) Error!Realm {
        if (ctx.engine_ctx == null) return error.NoContext;
        return .{ .ctx = ctx };
    }

    // ------------------------------------------------------------------
    // Values
    // ------------------------------------------------------------------

    /// Owned (a primitive: nothing to dispose).
    pub fn undefinedValue(self: Realm) Error!Value {
        return .{ .value = .undefined, .realm = self.ctx };
    }

    /// Owned (a primitive).
    pub fn number(self: Realm, n: f64) Value {
        return .{ .value = .{ .number = n }, .realm = self.ctx };
    }

    /// Owned.
    pub fn string(self: Realm, s: []const u8) Error!Value {
        const held = engine.retainValue(self.ctx, runtime.JSValue.fromStringRef(s)) catch |err| return fromEngineError(err);
        return adopt(self.ctx, held);
    }

    /// Owned copy of a value the binding handed in. The binding never
    /// disposes a `runtime.JSValue` argument's handle, and impl-to-impl
    /// callers keep theirs, so the argument is treated as BORROWED and held
    /// anew. A platform object is held as its wrapper, in its relevant realm.
    pub fn fromRuntime(self: Realm, value: runtime.JSValue) Error!Value {
        const held = engine.retainValue(self.ctx, value) catch |err| return fromEngineError(err);
        return adopt(self.ctx, held);
    }

    /// Owned; `.undefined` when the optional argument was not passed.
    pub fn fromOptional(self: Realm, value: anytype) Error!Value {
        return if (value.was_passed) self.fromRuntime(value.value) else self.undefinedValue();
    }

    /// `instance` as a Value - an argument to a call, which the engine
    /// converts to its wrapper there. Makes no wrapper: one made and let go
    /// here could be collected before anything held it (lesson "a wrapper
    /// made and released before you take your hold"); the instance must be
    /// kept by an edge or a `Hold` while the Value is used. Borrowed:
    /// disposing it does nothing.
    pub fn instanceValue(self: Realm, object: *runtime.Instance) Value {
        return .{ .value = .{ .instance = object }, .realm = self.ctx };
    }

    // ------------------------------------------------------------------
    // Errors
    // ------------------------------------------------------------------

    /// Owned: a new TypeError of this realm.
    pub fn typeError(self: Realm, message: []const u8) Error!Value {
        const e = engine.createSimpleException(self.ctx, .TypeError, message) catch |err| return fromEngineError(err);
        return adopt(self.ctx, e);
    }

    /// Owned: a new RangeError of this realm.
    pub fn rangeError(self: Realm, message: []const u8) Error!Value {
        const e = engine.createSimpleException(self.ctx, .RangeError, message) catch |err| return fromEngineError(err);
        return adopt(self.ctx, e);
    }

    /// Throw `value` into the calling script. Returns the error an impl
    /// returns so the binding leaves the exception in flight.
    pub fn throwValue(self: Realm, value: Value) error{ExceptionPending} {
        engine.throwValue(self.ctx, value.value) catch {};
        return error.ExceptionPending;
    }

    // ------------------------------------------------------------------
    // Calls
    // ------------------------------------------------------------------

    /// WebIDL "invoke a callback function" with "rethrow", through
    /// `Callback`'s generated invoker (a `callbacks.call` module of a callback
    /// whose return type is `any`: the start algorithms' callbacks): call
    /// `function` with `this` (undefined when null) and `args`, converted by
    /// the generated invoker in F's realm, and return its completion. Both
    /// arms are owned.
    pub fn invokeAny(self: Realm, comptime Callback: type, function: Value, this: ?Value, args: Callback.Args) Error!Completion {
        if (comptime Callback.Return != runtime.JSValue) @compileError("invokeAny is for a callback returning any");
        // Borrowed for the call: the function stays its holder's.
        const callback = self.callbackOf(function);
        const returned = Callback.invoke(self.ctx, &callback, thisOf(this), args, .rethrow, self.ctx.allocator) catch |err|
            return fromEngineError(err);
        return switch (returned) {
            // `any`: the held value IS its handle, which the Value takes.
            .normal => |held| .{ .normal = adopt(self.ctx, held.js) },
            .throw => |e| .{ .thrown = adopt(self.ctx, e) },
        };
    }

    /// Adopt an `engine.Owned` value (e.g. a Promise from a generated callback
    /// invoker) as a streams `Value` of this realm.
    pub fn adoptOwned(self: Realm, owned: engine.Owned) Value {
        return adopt(self.ctx, owned);
    }

    /// Borrow `function` as an `engine.CallbackFunction` with this realm as
    /// its callback context.
    pub fn callbackOf(self: Realm, function: Value) engine.CallbackFunction {
        return .{ .function = .{ .value = function.value }, .context = self.ctx };
    }

    /// Convert an optional streams `this` value into `engine.CallbackThis`.
    pub fn thisOf(this: ?Value) engine.CallbackThis {
        return if (this) |t| .{ .value = t.value } else .undefined;
    }

    // ------------------------------------------------------------------
    // Promises
    // ------------------------------------------------------------------

    /// WebIDL "a promise resolved with" (3.2.24.1): always a new promise,
    /// resolved with `value` - so a thenable is adopted and TransformStream's
    /// startPromise vs cancelPromise microtask order matches WHATWG Streams.
    /// Owned.
    pub fn promiseResolvedWith(self: Realm, value: Value) Error!Value {
        const promise = engine.createResolvedPromise(self.ctx, value.value) catch |err| return fromEngineError(err);
        return adopt(self.ctx, promise);
    }

    /// Owned.
    pub fn promiseResolvedWithUndefined(self: Realm) Error!Value {
        return self.promiseResolvedWith(try self.undefinedValue());
    }

    /// WebIDL "a promise rejected with". Owned.
    pub fn promiseRejectedWith(self: Realm, reason: Value) Error!Value {
        const promise = engine.createRejectedPromise(self.ctx, reason.value) catch |err| return fromEngineError(err);
        return adopt(self.ctx, promise);
    }

    /// Owned: a promise rejected with a new TypeError.
    pub fn promiseRejectedWithTypeError(self: Realm, message: []const u8) Error!Value {
        const err = try self.typeError(message);
        defer dispose(err);
        return self.promiseRejectedWith(err);
    }

    /// WebIDL "react to" `promise`. `ctx` must stay valid until one of the
    /// handlers runs. The settled value is borrowed by the handler, as a
    /// Value of the realm the reaction runs in - the one it was made in.
    ///
    /// Exactly one of `on_fulfilled`, `on_rejected` and `on_dropped` runs
    /// (engine.PromiseReactionSteps): `on_dropped` when the reaction ends
    /// without a handler - its realm ended first, or the collector took the
    /// promise unsettled. Whatever `ctx` owns or holds - its memory, a `Hold`
    /// on the streams object it points at - is let go at the end of each
    /// handler and by `on_dropped`. On an error none of them runs: `ctx`
    /// stays the caller's. A `ctx` that is a streams object itself goes
    /// through `reactHolding`, which holds it.
    pub fn react(
        self: Realm,
        promise: Value,
        comptime Ctx: type,
        ctx: *Ctx,
        comptime on_fulfilled: fn (*Ctx, Value) void,
        comptime on_rejected: fn (*Ctx, Value) void,
        comptime on_dropped: fn (*Ctx) void,
    ) Error!void {
        const Steps = struct {
            const steps: engine.PromiseReactionSteps = .{
                .fulfilled = fulfilled,
                .rejected = rejected,
                .dropped = dropped,
            };

            /// The reaction's function was made in the reacting realm, so
            /// that is the current realm while it runs.
            fn realmOfReaction() ?runtime.Context {
                return engine.currentRealm();
            }

            fn fulfilled(data: ?*anyopaque, value: runtime.JSValue) void {
                const realm = realmOfReaction() orelse return dropped(data);
                on_fulfilled(@ptrCast(@alignCast(data.?)), .{ .value = value, .realm = realm });
            }

            fn rejected(data: ?*anyopaque, reason: runtime.JSValue) void {
                const realm = realmOfReaction() orelse return dropped(data);
                on_rejected(@ptrCast(@alignCast(data.?)), .{ .value = reason, .realm = realm });
            }

            fn dropped(data: ?*anyopaque) void {
                on_dropped(@ptrCast(@alignCast(data.?)));
            }
        };
        engine.reactToPromise(self.ctx, promise.value, &Steps.steps, ctx) catch |err| return fromEngineError(err);
    }

    /// `react` with steps on `object` - a controller, a stream - that the
    /// reaction HOLDS until it ends: the steps run with it alive however
    /// little else reaches it, and a reaction that never runs (its promise
    /// collected unsettled, its realm ended) gives it back. A step is skipped
    /// for an object its own realm's end freed meanwhile.
    ///
    /// The promise is usually script's (a source's start() or pull(), a
    /// sink's write()): until script settles it nothing else may reach the
    /// stream, and the step must still find it.
    ///
    /// `keeper`, when given, is where `object` keeps the hold while it lasts,
    /// so that it can give it back early (`ReactionHold.giveEarly`) once the
    /// steps can do nothing observable - a readable controller's pull and
    /// start once its algorithms are cleared: a TransformStream's readable
    /// side pulls on a promise that stays pending after the stream closes.
    pub fn reactHolding(
        self: Realm,
        promise: Value,
        object: *runtime.Instance,
        keeper: ?*?*ReactionHold,
        comptime on_fulfilled: fn (*runtime.Instance, Value) void,
        comptime on_rejected: fn (*runtime.Instance, Value) void,
    ) Error!void {
        const Held = struct {
            reaction_hold: ReactionHold,
            allocator: std.mem.Allocator,

            fn finish(held: *@This()) void {
                const allocator = held.allocator;
                held.reaction_hold.give();
                allocator.destroy(held);
            }

            fn fulfilled(held: *@This(), value: Value) void {
                defer held.finish();
                if (held.reaction_hold.hold.alive()) on_fulfilled(held.reaction_hold.hold.instance, value);
            }

            fn rejected(held: *@This(), reason: Value) void {
                defer held.finish();
                if (held.reaction_hold.hold.alive()) on_rejected(held.reaction_hold.hold.instance, reason);
            }
        };
        const held = try self.ctx.allocator.create(Held);
        const hold = Hold.take(object) catch |err| {
            self.ctx.allocator.destroy(held);
            return err;
        };
        held.* = .{ .reaction_hold = .{ .hold = hold, .keeper = keeper }, .allocator = self.ctx.allocator };
        if (keeper) |k| k.* = &held.reaction_hold;
        self.react(promise, Held, held, Held.fulfilled, Held.rejected, Held.finish) catch |err| {
            held.finish();
            return err;
        };
    }
};

/// A reaction's hold (`Realm.reactHolding`) that its object may give back
/// before the reaction ends. Given exactly once: by the reaction's end, or
/// earlier by its object - after which the object may be collected, and the
/// reaction's steps, which check the hold's liveness, skip it.
pub const ReactionHold = struct {
    hold: Hold,
    given: bool = false,
    /// Where the object keeps this while it is held (a controller's field);
    /// cleared when it is given. Read only while not given - while the hold
    /// keeps the object, and the field with it, alive.
    keeper: ?*?*ReactionHold = null,

    fn give(self: *ReactionHold) void {
        if (self.given) return;
        self.given = true;
        if (self.keeper) |k| {
            if (k.* == self) k.* = null;
        }
        self.hold.give();
    }

    /// The object's early give of the hold `at` keeps, if one is: the
    /// reaction's steps can no longer do anything observable.
    pub fn giveEarly(at: *?*ReactionHold) void {
        const reaction_hold = at.* orelse return;
        reaction_hold.give();
    }
};

/// The traced edges and values of streams objects (engine.TracedSlot), one
/// per member - Blink's Trace() of the same members: a ReadableStream visits
/// readable_stream_controller_ and reader_, a reader its
/// owner_readable_stream_, a controller its stream and its algorithms
/// (core/streams). Names are per owner; the namespace is streams code's alone
/// (no streams interface has a [SameObject] attribute).
pub const slot = struct {
    /// A stream's [[controller]]; a TransformStream's [[controller]]; a BYOB
    /// request's [[controller]].
    pub const controller: engine.TracedSlot = .{ .name = "streams:controller" };
    /// A ReadableStream's [[reader]].
    pub const reader: engine.TracedSlot = .{ .name = "streams:reader" };
    /// A WritableStream's [[writer]].
    pub const writer: engine.TracedSlot = .{ .name = "streams:writer" };
    /// A controller's, a reader's or a writer's [[stream]].
    pub const stream: engine.TracedSlot = .{ .name = "streams:stream" };
    /// A byte controller's [[byobRequest]].
    pub const byob_request: engine.TracedSlot = .{ .name = "streams:byobRequest" };
    /// The platform object a controller's algorithms close over: a
    /// TransformStream (both its sides), a tee's source stream (both
    /// branches), a Blob (its stream()).
    pub const source: engine.TracedSlot = .{ .name = "streams:source" };
    /// The TransformStream of a TextDecoderStream, TextEncoderStream,
    /// CompressionStream or DecompressionStream (their [[transform]]).
    pub const transform_stream: engine.TracedSlot = .{ .name = "streams:transformStream" };
    /// A TransformStream's [[readable]] and [[writable]].
    pub const readable: engine.TracedSlot = .{ .name = "streams:readable" };
    pub const writable: engine.TracedSlot = .{ .name = "streams:writable" };
    /// A tee's branches, kept by its source stream (Blink's TeeEngine traces
    /// both; an unread branch lives as long as its source, as in Chrome).
    pub const tee_branch1: engine.TracedSlot = .{ .name = "streams:teeBranch1" };
    pub const tee_branch2: engine.TracedSlot = .{ .name = "streams:teeBranch2" };
    /// A writable controller's [[abortController]].
    pub const abort_controller: engine.TracedSlot = .{ .name = "streams:abortController" };
    /// A cross-realm transform's (Streams 8.2): its controller keeps the
    /// MessagePort its algorithms post to, and the port keeps the controller
    /// its message handler runs - Blink's CrossRealmTransformReadable and
    /// ...Writable trace message_port_ and controller_, its listeners the
    /// transform (core/streams/transferable_streams.cc).
    pub const port: engine.TracedSlot = .{ .name = "streams:port" };
    pub const cross_realm_controller: engine.TracedSlot = .{ .name = "streams:crossRealmController" };
    /// A stream's [[storedError]], a ReadableStream's or a WritableStream's
    /// (Blink's ReadableStream::Trace and WritableStream::Trace visit
    /// stored_error_). An error routinely reaches its stream - through its
    /// stack trace's closures, or a property - so a strong handle on it kept
    /// an errored stream, and every realm its error reached, for its realm's
    /// life (lane rc10: streams/readable-byte-streams/crashtests/
    /// from-cross-realm-error.html).
    pub const stored_error: engine.TracedSlot = .{ .name = "streams:storedError" };
    /// A reader's or a writer's [[closedPromise]], and a writer's
    /// [[readyPromise]] (Blink: ReadableStreamGenericReader::Trace visits
    /// closed_resolver_, WritableStreamDefaultWriter::Trace closed_resolver_
    /// and ready_resolver_): the promise a Deferred keeps once its object
    /// traces it (`Deferred.traceFrom`).
    pub const closed_promise: engine.TracedSlot = .{ .name = "streams:closedPromise" };
    pub const ready_promise: engine.TracedSlot = .{ .name = "streams:readyPromise" };
    /// A ReadableStreamBYOBRequest's [[view]] (Blink:
    /// ReadableStreamBYOBRequest::Trace visits view_).
    pub const view: engine.TracedSlot = .{ .name = "streams:view" };
    /// A WritableStream's [[pendingAbortRequest]]'s [[reason]] (Blink:
    /// WritableStream::PendingAbortRequest::Trace visits reason_,
    /// writable_stream.cc). Lane leak2: a strong handle on it kept an
    /// aborting stream, and its realm once detached, while a write stayed in
    /// flight.
    pub const pending_abort_reason: engine.TracedSlot = .{ .name = "streams:pendingAbortReason" };
    /// A tee's cancelPromise and its two cancel reasons, kept by the teed
    /// stream - a tee locks its stream for good, so one tee per stream
    /// (Blink: TeeEngine::Trace and ByteStreamTeeEngine::Trace visit
    /// cancel_promise_ and reason_[0..1], tee_engine.h,
    /// byte_stream_tee_engine.h).
    pub const tee_cancel_promise: engine.TracedSlot = .{ .name = "streams:tee:cancelPromise" };
    pub const tee_reason1: engine.TracedSlot = .{ .name = "streams:tee:reason1" };
    pub const tee_reason2: engine.TracedSlot = .{ .name = "streams:tee:reason2" };
    /// A TransformStreamDefaultController's [[finishPromise]], and the
    /// reason its abort or cancel steps carry to the reaction that settles
    /// it (Blink keeps the reason in that reaction's callable, a traced
    /// member).
    pub const finish_promise: engine.TracedSlot = .{ .name = "streams:finishPromise" };
    pub const finish_reason: engine.TracedSlot = .{ .name = "streams:finishReason" };
    /// ReadableStreamPipeTo's shutdown error, kept by the pipe's reader - a
    /// reader the pipe acquired for itself (Blink: PipeToEngine::Trace
    /// visits shutdown_error_, pipe_to_engine.h).
    pub const pipe_error: engine.TracedSlot = .{ .name = "streams:pipe:error" };
    /// The algorithms' JavaScript values: the underlying source's, sink's or
    /// transformer's `this` and callbacks, and the strategy's size function.
    pub const this: engine.TracedSlot = .{ .name = "streams:algorithms:this" };
    pub const start: engine.TracedSlot = .{ .name = "streams:algorithms:start" };
    pub const pull: engine.TracedSlot = .{ .name = "streams:algorithms:pull" };
    pub const cancel: engine.TracedSlot = .{ .name = "streams:algorithms:cancel" };
    pub const write: engine.TracedSlot = .{ .name = "streams:algorithms:write" };
    pub const close: engine.TracedSlot = .{ .name = "streams:algorithms:close" };
    pub const abort: engine.TracedSlot = .{ .name = "streams:algorithms:abort" };
    pub const transform: engine.TracedSlot = .{ .name = "streams:algorithms:transform" };
    pub const flush: engine.TracedSlot = .{ .name = "streams:algorithms:flush" };
    pub const size: engine.TracedSlot = .{ .name = "streams:algorithms:size" };
};

/// `owner` and `member` keep each other: two traced edges, `member` in
/// `owner`'s `to_member` and `owner` in `member`'s `to_owner` - a stream and
/// its controller, its reader. They are kept whole while anything reaches
/// either, and collected together otherwise.
///
/// The edges make both wrappers, and the wrapper cache owns both from then
/// on. A wrapper the engine could not cache (out of memory: the edge is
/// silently not drawn) leaves its object owned by nobody, so that is
/// error.OutOfMemory - the caller's failure path frees what is unwrapped,
/// as a failed `wrap` once made it (tests/v8/sa_transform_setup_oom_test.zig
/// fails each allocation of a setup in turn).
pub fn traceBoth(owner: *runtime.Instance, to_member: engine.TracedSlot, member: *runtime.Instance, to_owner: engine.TracedSlot) error{OutOfMemory}!void {
    // An edge that could not be drawn is reported (lane traceerr1), as an
    // unwrapped object is: the edge's own failure was silent.
    engine.traceChildChecked(owner, member, to_member) catch return error.OutOfMemory;
    engine.traceChildChecked(member, owner, to_owner) catch return error.OutOfMemory;
    if (!engine.hasWrapper(owner) or !engine.hasWrapper(member)) return error.OutOfMemory;
}

/// End both edges `traceBoth` drew (a reader released, a BYOB request
/// invalidated).
pub fn forgetBoth(owner: *runtime.Instance, to_member: engine.TracedSlot, member: *runtime.Instance, to_owner: engine.TracedSlot) void {
    engine.forgetTracedChild(owner, to_member);
    engine.forgetTracedChild(member, to_owner);
}

/// A counted keep on a streams object (engine.keepPlatformObjectAlive) for
/// work still pending that will touch it - a reaction, a pipe, a tee, an
/// async iterator, a network source: its wrapper is held whatever script
/// holds, so the collector leaves it and everything it traces alone. Exactly
/// one `give` per `take` (a counted keep: one owner's extra release would end
/// another's). Blink keeps pending work's objects through traced members of
/// the reactions themselves (pipe_to_engine.cc); a hold is the root form of
/// that, given back when the work ends.
///
/// A hold keeps its object from the collector, not from its realm's end
/// (lesson "a traced edge keeps an object from the collector, not from its
/// realm's end" holds for holds too): work in one realm on another realm's
/// stream asks `alive` before it touches it, and `give` never reaches a freed
/// one.
///
/// `take` fails, holding nothing, when the engine could not record the keep
/// (engine.keepPlatformObjectAliveChecked: an object with no wrapper yet is
/// kept in a table of its realm's; lane traceerr1). The work does not start
/// then: one that ran on an object nothing kept would touch it after a
/// collection freed it, and its `give` would end another owner's keep.
pub const Hold = struct {
    instance: *runtime.Instance,
    generation: u64,

    pub fn take(object: *runtime.Instance) error{OutOfMemory}!Hold {
        engine.keepPlatformObjectAliveChecked(object) catch return error.OutOfMemory;
        return .{ .instance = object, .generation = runtime.SlabAllocator.generationOf(object) };
    }

    /// A hold on each of `objects`, or none: those taken before a failure are
    /// given back.
    pub fn takeAll(comptime n: usize, objects: [n]*runtime.Instance) error{OutOfMemory}![n]Hold {
        var holds: [n]Hold = undefined;
        for (objects, 0..) |object, i| {
            holds[i] = take(object) catch |err| {
                for (holds[0..i]) |hold| hold.give();
                return err;
            };
        }
        return holds;
    }

    /// Still the object `take` held: its realm has not ended and freed it.
    pub fn alive(self: Hold) bool {
        return runtime.SlabAllocator.generationOf(self.instance) == self.generation;
    }

    /// A keep has no end left to give once the collector took its realm: the
    /// realm was detached, nothing reached it, and its wrappers went with it
    /// - work a destroyed document never finished, whose reaction is dropped
    /// only at that realm's end (lane leak2: once a stalled read, write,
    /// pipe, tee or transform no longer rooted its realm, every such hold
    /// came back here after the collection). Releasing then would end
    /// another owner's keep, or none - same_object.Pin's rule (lane
    /// hleakoac1).
    ///
    /// Why the realm's end is the only way this hold's wrapper can be gone
    /// (so `engineGone` answers what engine.hasWrapper did, for a held
    /// object): THE EDGE IS THIS HOLD'S OWN KEEP. `take` counted a keep on
    /// the object's wrapper record (engine.keepPlatformObjectAliveChecked),
    /// and until this `give` ends it that keep holds the wrapper: while the
    /// realm is attached the wrapper cache holds a kept wrapper strongly (a
    /// root), and once the realm is detached WrapperCache.detach / syncEntry
    /// keep every kept wrapper from the realm's global object - an edge the
    /// global dies with, and the global dies only when the collector takes
    /// the realm, which protocol_realms.realmCollected records in that
    /// collection's first pass (`engine_gone`), before any reaction is
    /// dropped (their second pass, or the realm's end task). A realm that
    /// ends instead (its document destroyed in place) drains its reactions
    /// before its cache lets its wrappers go (context_manager
    /// removeContextByKey), so a give there finds its keep. Two loads, where
    /// a wrapper lookup on every reaction's end was a cost of its own (lane
    /// leak2's cost pair: streams.enqueue-read instructions).
    /// tests/html/leak2_streams_value_cycles_test.zig "a pull reaction
    /// whose stream script dropped ends ..." pins the attached half;
    /// leak2_detached_streams_realm_test.zig the collected one.
    pub fn give(self: Hold) void {
        if (!self.alive()) return;
        if (self.instance.ctx.engineGone()) return;
        engine.releasePlatformObject(self.instance);
    }
};

/// Keep `value` - a JavaScript value a streams object runs or hands to
/// script, such as an underlying source's pull() - as a value traced from
/// `owner` (engine.traceValueChecked), in slot `at`: it lives as long as
/// `owner` does, and a value that reaches back to `owner` (a source whose
/// closure keeps its controller) goes with it. `value` stays its holder's. A
/// strong handle instead kept the closure, and through it the whole stream,
/// for the realm's life.
///
/// error.OutOfMemory when the value could not be kept (a platform object
/// whose wrapper could not be recorded, or a value that could not wait for
/// `owner`'s wrapper): the slot keeps what it kept before, so the caller
/// either fails its step or ends the slot (`forgetTraced`) - a reader must
/// never find an older value there as if it were this one (lane traceerr1's
/// rule for a traced edge that can fail; lane leak2).
pub fn keepTracedChecked(owner: *runtime.Instance, at: engine.TracedSlot, value: Value) error{OutOfMemory}!void {
    engine.traceValueChecked(owner, value.value, at) catch return error.OutOfMemory;
}

/// `keepTracedChecked`, or, when the value could not be kept, the slot
/// ended: a reader then finds no value (undefined, or null where the slot's
/// reader says so) - never an older one.
pub fn keepTracedOrForget(owner: *runtime.Instance, at: engine.TracedSlot, value: Value) void {
    keepTracedChecked(owner, at, value) catch forgetTraced(owner, at);
}

/// The value `keepTraced` keeps in `owner`'s slot `at`, as a Value of `realm`.
/// Owned (dispose it); null when the slot holds none.
pub fn readTraced(realm: Realm, owner: *runtime.Instance, at: engine.TracedSlot) ?Value {
    const held = engine.tracedValue(owner, at) orelse return null;
    return adopt(realm.ctx, held);
}

/// End `keepTraced`'s value in `owner`'s slot `at` (ClearAlgorithms).
pub fn forgetTraced(owner: *runtime.Instance, at: engine.TracedSlot) void {
    engine.forgetTracedChild(owner, at);
}

/// A value a streams object keeps in one of its lists - a chunk in a
/// controller's [[queue]] - traced from that object, never held strongly:
/// the object's InternalState declares `traceHeldNodes`
/// (runtime.lifetime.heldNodesOf), which calls `trace` for each, from its
/// wrapper's anchor. Blink: QueueWithSizes::ValueSizePair holds a
/// TraceWrapperV8Reference<v8::Value> its Trace visits, and both
/// controllers' Trace visit their queue_ (chromium
/// third_party/blink/renderer/core/streams/queue_with_sizes.cc,
/// readable_stream_default_controller.cc, writable_stream_default_
/// controller.cc; main 466b3eef72dad0c76853558ba4b7cb56109f21bf).
///
/// A strong handle per chunk was a root: a chunk that reaches its stream (an
/// object script tagged with it, a closure) kept the stream for its realm's
/// life, and once the realm was detached - its document destroyed with the
/// chunk still queued - any queued chunk kept the realm, because a handle to
/// any object of a realm reaches its native context (lane leak2, queue 34).
///
/// OWNED: `release` or `take` exactly once. A value out of its list is no
/// longer traced: the steps that go on using it after they dequeue it
/// (`take`) hold it strongly until they are done, or a collection on the way
/// could empty the hold.
pub const ListValue = struct {
    hold: engine.TracedValueHold,
    realm: runtime.Context,

    /// `value` (BORROWED) kept for `owner`'s list (engine.keepValueTraced).
    /// `owner` - a controller - has its wrapper already: its setup's edges
    /// (traceBoth with its stream) make it before any chunk can be enqueued,
    /// so no unwrapped-owner registration is asked for - keepValueTracedFor's
    /// wrapper cache lookup per chunk was a cost of its own (lane leak2's cost
    /// pair, streams.enqueue-read). Out of memory, nothing is kept.
    pub fn keep(owner: *runtime.Instance, value: Value) Error!ListValue {
        _ = owner;
        const hold = engine.keepValueTraced(value.realm, value.value) catch |err| return fromEngineError(err);
        return .{ .hold = hold, .realm = value.realm };
    }

    /// The value, BORROWED while this is in its owner's list.
    pub fn get(self: ListValue) Value {
        return .{ .value = self.hold.value(), .realm = self.realm };
    }

    /// A strong hold of the value, OWNED, for steps that use it once it is
    /// out of the list; this hold is left as it is (the caller ends it once
    /// the value is out of the list).
    pub fn holdStrongly(self: ListValue) Error!Value {
        return clone(self.get());
    }

    pub fn release(self: ListValue) void {
        self.hold.release();
    }

    /// From the owner's `traceHeldNodes`, in the collection's atomic pause.
    pub fn trace(self: ListValue, tracer: *engine.Tracer) void {
        self.hold.trace(tracer);
    }
};

/// Result objects, arrays and microtasks.
pub const ResultOrder = enum {
    /// A ReadableStreamReadResult dictionary: members in lexicographic order.
    dictionary,
    /// ECMAScript CreateIterResultObject(value, done).
    iterator,
};

/// `{ value, done }` in `order`. Owned.
pub fn resultObject(realm: Realm, value: Value, done: bool, order: ResultOrder) Error!Value {
    const done_member: engine.DictionaryMember = .{ .name = "done", .value = .{ .boolean = done } };
    const value_member: engine.DictionaryMember = .{ .name = "value", .value = value.value };
    const members: [2]engine.DictionaryMember = switch (order) {
        .dictionary => .{ done_member, value_member },
        .iterator => .{ value_member, done_member },
    };
    const object = engine.createDictionaryObject(realm.ctx, &members) catch |err| return fromEngineError(err);
    return adopt(realm.ctx, object);
}

/// CreateArrayFromList(values). Owned.
pub fn arrayFrom(realm: Realm, values: []const Value) Error!Value {
    var buffer: [8]runtime.JSValue = undefined;
    if (values.len > buffer.len) return error.V8Failure;
    for (values, 0..) |v, i| buffer[i] = v.value;
    const array = engine.createSequenceOfValues(realm.ctx, buffer[0..values.len]) catch |err| return fromEngineError(err);
    return adopt(realm.ctx, array);
}

/// HTML "queue a microtask" running `callback(ctx)` - or, when it never runs,
/// `dropped(ctx)`, so that whatever `ctx` holds is let go either way. A realm
/// microtask (engine.queueRealmMicrotask): `dropped` runs when the realm ends
/// with it queued, or when the agent's queue is discarded under it (a
/// terminated checkpoint: a worker's termination, a script deadline).
///
/// `dropped` is required. This used engine.queueMicrotask, which has no
/// dropped end, and the data of every microtask that never ran leaked - lane
/// leaks1: fetch_body's read loop (the WPT runner's three empty-stack
/// reports, FileAPI/BlobURL/cross-partition.https.html) and the tees' chunk
/// steps (tests/v8/microtask_dropped_end_test.zig).
pub fn queueMicrotask(realm: Realm, comptime Ctx: type, ctx: *Ctx, comptime callback: fn (*Ctx) void, comptime dropped: fn (*Ctx) void) void {
    const Steps = struct {
        fn run(data: ?*anyopaque, _: runtime.JSValue) void {
            callback(@ptrCast(@alignCast(data.?)));
        }

        fn drop(data: ?*anyopaque) void {
            dropped(@ptrCast(@alignCast(data.?)));
        }

        const steps: engine.PromiseReactionSteps = .{ .fulfilled = run, .dropped = drop };
    };
    const queued: engine.Error!void = if (realm.ctx.agent != null) engine.queueRealmMicrotask(realm.ctx, &Steps.steps, ctx) else error.NotSupported;
    queued catch |err| switch (err) {
        // The realm's end is under way, or its agent is being stopped: the
        // steps would run in nothing.
        error.OperationFailed => dropped(ctx),
        // No microtask queue behind the realm (an engine without one; a
        // realm with no engine, a unit test's) or no memory: run the steps
        // now. Later than a microtask would be never happens, so the read
        // loop they continue does not stall; the cost is that they run inside
        // the caller's steps instead of after them.
        else => callback(ctx),
    };
}

/// Owned boolean (a primitive).
pub fn boolean(realm: Realm, b: bool) Error!Value {
    return .{ .value = .{ .boolean = b }, .realm = realm.ctx };
}

// ============================================================================
// ArrayBuffers and views (Streams § 8.3)
// ============================================================================

/// An ArrayBufferView's kind, by its constructor ([[TypedArrayName]], or a
/// DataView).
pub const ViewKind = enum {
    int8,
    uint8,
    uint8_clamped,
    int16,
    uint16,
    int32,
    uint32,
    float32,
    float64,
    bigint64,
    biguint64,
    data_view,
    float16,

    /// Element size from the typed array constructors table (1 for DataView).
    pub fn elementSize(self: ViewKind) usize {
        return switch (self) {
            .int8, .uint8, .uint8_clamped, .data_view => 1,
            .int16, .uint16, .float16 => 2,
            .int32, .uint32, .float32 => 4,
            .float64, .bigint64, .biguint64 => 8,
        };
    }

    fn toEngine(self: ViewKind) engine.ViewType {
        return switch (self) {
            .int8 => .int8_array,
            .uint8 => .uint8_array,
            .uint8_clamped => .uint8_clamped_array,
            .int16 => .int16_array,
            .uint16 => .uint16_array,
            .int32 => .int32_array,
            .uint32 => .uint32_array,
            .float32 => .float32_array,
            .float64 => .float64_array,
            .bigint64 => .bigint64_array,
            .biguint64 => .biguint64_array,
            .data_view => .data_view,
            .float16 => .float16_array,
        };
    }

    fn fromEngine(view_type: engine.ViewType) ViewKind {
        return switch (view_type) {
            .int8_array => .int8,
            .uint8_array => .uint8,
            .uint8_clamped_array => .uint8_clamped,
            .int16_array => .int16,
            .uint16_array => .uint16,
            .int32_array => .int32,
            .uint32_array => .uint32,
            .float32_array => .float32,
            .float64_array => .float64,
            .bigint64_array => .bigint64,
            .biguint64_array => .biguint64,
            .data_view => .data_view,
            .float16_array => .float16,
        };
    }
};

/// What an ArrayBufferView is, and the buffer it views.
pub const ViewInfo = struct {
    kind: ViewKind,
    byte_offset: usize,
    byte_length: usize,
    /// [[ArrayLength]], or the byte length for a DataView.
    length: usize,
    /// The viewed buffer's byte length: 0 when it is detached.
    buffer_byte_length: usize,
    buffer_detached: bool,
    buffer_shared: bool,
};

pub fn describeView(view: Value) ?ViewInfo {
    const description = engine.describeArrayBufferView(view.realm, view.value) orelse return null;
    const kind = ViewKind.fromEngine(description.view_type);
    var buffer_byte_length: usize = 0;
    if (!description.detached) {
        if (engine.getViewedArrayBuffer(view.realm, view.value)) |buffer| {
            defer buffer.release();
            if (engine.borrowArrayBufferBytes(view.realm, buffer.value)) |bytes| buffer_byte_length = bytes.len;
        } else |_| {}
    }
    return .{
        .kind = kind,
        .byte_offset = description.byte_offset,
        .byte_length = description.byte_length,
        .length = description.byte_length / kind.elementSize(),
        .buffer_byte_length = buffer_byte_length,
        .buffer_detached = description.detached,
        .buffer_shared = description.shared,
    };
}

/// view.[[ViewedArrayBuffer]]. Owned.
pub fn viewBuffer(view: Value) Error!Value {
    const buffer = engine.getViewedArrayBuffer(view.realm, view.value) catch |err| return fromEngineError(err);
    return adopt(view.realm, buffer);
}

/// Construct(ctor-of-kind, « buffer, byteOffset, length »): `length` in
/// elements (bytes for a DataView). Owned.
pub fn newView(kind: ViewKind, buffer: Value, byte_offset: usize, length: usize) Error!Value {
    const view = engine.createArrayBufferView(buffer.realm, kind.toEngine(), buffer.value, byte_offset, length) catch |err|
        return fromEngineError(err);
    return adopt(buffer.realm, view);
}

/// TransferArrayBuffer(O). Owned; null when it cannot be transferred.
pub fn transferBuffer(buffer: Value) ?Value {
    const transferred = engine.transferArrayBuffer(buffer.realm, buffer.value) catch return null;
    return adopt(buffer.realm, transferred);
}

pub fn canTransferBuffer(buffer: Value) bool {
    return engine.canTransferArrayBuffer(buffer.realm, buffer.value);
}

pub fn isDetachedBuffer(buffer: Value) bool {
    return engine.isDetachedBuffer(buffer.realm, buffer.value);
}

/// The bytes of an ArrayBuffer, borrowed until script next runs or the
/// buffer detaches; null when detached.
pub fn bufferBytes(buffer: Value) ?[]u8 {
    return engine.borrowArrayBufferBytes(buffer.realm, buffer.value);
}

/// AllocateArrayBuffer(%ArrayBuffer% of `realm`, n). Owned; null on
/// allocation failure.
pub fn allocateBufferIn(realm: Realm, byte_length: usize) ?Value {
    const buffer = engine.allocateArrayBuffer(realm.ctx, byte_length) catch return null;
    return adopt(realm.ctx, buffer);
}

/// The completion of a call: a normal return value or a thrown value.
pub const Completion = union(enum) {
    normal: Value,
    thrown: Value,

    pub fn deinit(self: Completion) void {
        switch (self) {
            .normal, .thrown => |v| dispose(v),
        }
    }
};

/// A promise together with the capability to settle it - the spec's
/// "a new promise", later "resolve"d or "reject"ed.
///
/// [[PromiseState]] has no engine operation (JavaScriptCore has none): a
/// Deferred's promise is settled only through the Deferred, so the Deferred
/// records it, in a cell of its own that its copies share.
///
/// Settling also releases the capability: a settled Deferred never settles
/// again, so its resolver and the capability's promise - two of the three
/// handles a pending Deferred holds - are released then, and a settled one
/// keeps its own hold on the promise alone. Every copy carries the same
/// capability and reads the shared cell before touching it: settled means
/// released (resolve, reject and deinit leave it alone). The cell stays one
/// byte: a capability in it put every Deferred in a larger size class of the
/// allocator, whose buckets the streams' churn mapped and unmapped (lane
/// leakcheck1's gc_bench: +17-23% instructions per Response.text()). Streams
/// objects keep their promises for as long as they live (a reader's
/// [[closedPromise]], a writer's [[readyPromise]]), so the two counted per
/// settled promise per live stream
/// (tests/v8/streams_settled_promise_handles_test.zig).
pub const Deferred = struct {
    /// OWNED while the promise is pending; released by the settle that
    /// sets `settled` (or by deinit, if none did).
    capability: engine.PromiseCapability,
    /// Owned: the Deferred's own hold on the promise, which outlives the
    /// capability (`deinitResolverOnly` keeps it for the caller).
    promise: Value,
    /// Whether resolve or reject has run, and whether the capability has
    /// been released (at the end of that settle). Allocated with
    /// `allocator`; shared by every copy.
    settled: *Cell,
    allocator: std.mem.Allocator,
    /// The streams object that keeps the promise, and where (`traceFrom`):
    /// `promise` holds no handle then - only its realm - and every read of
    /// the promise goes through the object's slot (`promiseOf`).
    traced: ?Traced = null,

    pub const Traced = struct {
        owner: *runtime.Instance,
        slot: engine.TracedSlot,
    };

    /// The state every copy of a Deferred reads. Two bytes, in the
    /// allocator's smallest class, as the one-byte flag it replaces.
    pub const Cell = struct {
        /// resolve or reject has run (or is running: set first, as the
        /// resolving functions set alreadyResolved).
        settled: bool = false,
        /// The capability has been released - by the settle's end, or by
        /// deinit. A capability kept traced (`keepCapabilityTraced`) is
        /// traced until then, the settle's own run included: resolving can
        /// allocate (reaction jobs, a thenable's `then`), and a collection
        /// there must not empty the hold before the settle has read it back
        /// for its object's slot (lane leak2).
        released: bool = false,
    };

    pub fn init(realm: Realm) Error!Deferred {
        var capability = engine.createPromise(realm.ctx) catch |err| return fromEngineError(err);
        errdefer engine.releasePromiseCapability(&capability);
        const promise = engine.retainValue(realm.ctx, capability.promiseValue().?) catch |err| return fromEngineError(err);
        errdefer promise.release();
        const allocator = realm.ctx.allocator;
        const settled = try allocator.create(Cell);
        settled.* = .{};
        return .{
            .capability = capability,
            .promise = adopt(realm.ctx, promise),
            .settled = settled,
            .allocator = allocator,
        };
    }

    /// A new promise already resolved with undefined.
    pub fn initResolved(realm: Realm) Error!Deferred {
        var d = try init(realm);
        d.resolve(realm, try realm.undefinedValue());
        return d;
    }

    /// A new promise already rejected with `reason`.
    pub fn initRejected(realm: Realm, reason: Value) Error!Deferred {
        var d = try init(realm);
        d.reject(realm, reason);
        return d;
    }

    /// Settling an already-settled promise is a no-op, as in the spec.
    pub fn resolve(self: Deferred, realm: Realm, value: Value) void {
        _ = realm;
        self.settle(.resolve, value);
    }

    pub fn resolveUndefined(self: Deferred, realm: Realm) void {
        self.resolve(realm, .{ .value = .undefined, .realm = realm.ctx });
    }

    pub fn reject(self: Deferred, realm: Realm, reason: Value) void {
        _ = realm;
        self.settle(.reject, reason);
    }

    /// Resolve or reject the promise once, then release the capability.
    /// Settled is recorded BEFORE the engine settles it, as the resolving
    /// functions set alreadyResolved before anything else (ECMAScript
    /// CreateResolvingFunctions, 27.2.1.3): resolving with an object reads its
    /// `then`, which runs script, and a settle that script reaches is a
    /// no-op - never a second settle of a promise already resolved with a
    /// thenable, nor a second release of the capability. An engine failure
    /// (a terminating agent) leaves the promise pending and settleable.
    fn settle(self: Deferred, how: enum { resolve, reject }, value: Value) void {
        if (self.settled.settled) return;
        self.settled.settled = true;
        var capability = self.capability;
        const done = switch (how) {
            .resolve => engine.resolvePromise(&capability, value.value),
            .reject => engine.rejectPromise(&capability, value.value),
        };
        done catch {
            self.settled.settled = false;
            return;
        };
        // A traced promise goes into its object's slot now, while the
        // capability still holds it (`traceFrom`): from here on only the
        // slot does. One that could not be kept leaves the slot empty, never
        // holding the promise it replaces: a reader then finds none
        // (`promiseOf` answers null) rather than an older one.
        if (self.traced) |t| {
            if (capability.promiseValue()) |promise| keepTracedOrForget(t.owner, t.slot, .{ .value = promise, .realm = self.promise.realm }) else forgetTraced(t.owner, t.slot);
        }
        engine.releasePromiseCapability(&capability);
        self.settled.released = true;
    }

    /// [[PromiseState]] is "pending".
    pub fn isPending(self: Deferred) bool {
        return !self.settled.settled;
    }

    /// From now on `owner` keeps the promise, and the Deferred lets go of its
    /// own hold: a streams object's promise slot - a reader's or a writer's
    /// [[closedPromise]], a writer's [[readyPromise]] - lives as long as its
    /// object, as the object's algorithms do, and a promise whose result (a
    /// stored error) or reactions reach back to the object no longer keeps it
    /// from the collector. While the promise is pending its capability holds
    /// it (realm-tagged: protocol_realms weakens it at the realm's detach),
    /// and it is read from there; it goes into `owner`'s slot `at` - traced
    /// (keepTraced) - when it settles (`settle`), or now if it has. `owner`
    /// is wrapped already (every streams object is, from its setup:
    /// traceBoth).
    ///
    /// The slot is never emptied: a later promise of the same slot takes it
    /// over when it settles, and it goes with the object's wrapper. Setting
    /// and deleting a private property per promise - a writer's
    /// [[readyPromise]] is replaced at every change of backpressure - cost a
    /// pipe ~6% more instructions (lane rc10's cost pair, streams.pipe-
    /// through-decoder and streams.transform-chain); a pending promise read
    /// from its capability costs nothing extra.
    pub fn traceFrom(self: *Deferred, owner: *runtime.Instance, at: engine.TracedSlot) void {
        if (self.traced != null) return;
        if (self.settled.settled) keepTracedOrForget(owner, at, self.promise);
        dispose(self.promise);
        self.promise = .{ .value = .undefined, .realm = self.promise.realm };
        self.traced = .{ .owner = owner, .slot = at };
    }

    /// The promise has been handed out - a method's return value, a pull's
    /// result - and from here on the Deferred only settles it: it lets go of
    /// its own hold. While the promise is pending its capability holds it
    /// (realm-tagged: protocol_realms weakens it at the realm's detach), and
    /// once it is settled nothing here does - whoever it was handed to
    /// keeps it. A handed-over Deferred's promise is read only while it is
    /// pending (`pendingPromise`; `promiseOf` and `markHandled` read it so
    /// too); `deinit` stays as it was.
    ///
    /// A Deferred's own hold is a strong engine handle, and a read a
    /// destroyed document never finishes keeps its Deferred: a body read's
    /// promise (fetch_body.FullRead) and its stream's pull promise
    /// (fetch_body.PipeStream) rooted the realm of a closed popup for the
    /// Browser's life (lane hleakoac1), and so did every streams promise a
    /// stalled read, write, pipe, tee or transform kept (lane leak2).
    /// `traceFrom` would also do, at the price of a private property set per
    /// settled promise, for a slot nothing reads.
    pub fn handOver(self: *Deferred) void {
        dispose(self.takePromise());
    }

    /// The promise as a result to hand out - a method's return value, a
    /// reaction's result - OWNED by the caller: the Deferred's own hold,
    /// moved, so no second handle is made, and the Deferred handed over
    /// (`handOver`) from here on. The spec's "a new promise" that an
    /// algorithm returns and only settles afterwards is this.
    pub fn takePromise(self: *Deferred) Value {
        invariant.assert(self.traced == null, @src());
        const promise = self.promise;
        self.promise = .{ .value = .undefined, .realm = promise.realm };
        return promise;
    }

    /// Whether the promise was handed over (`takePromise`, `handOver`): the
    /// Deferred holds it no more.
    fn handedOver(self: Deferred) bool {
        return self.traced == null and self.promise.value == .undefined;
    }

    /// The promise while it is pending, OWNED (dispose it): a hold of its
    /// capability's promise - the capability holds it until it settles.
    /// Null once it has settled (a handed-over Deferred keeps nothing then),
    /// or out of memory. For a promise handed out and read again only while
    /// pending: a WritableStream's [[pendingAbortRequest]]'s (WritableStream-
    /// Abort step 5: it leaves the slot before it settles), a
    /// TransformStream's [[backpressureChangePromise]] (resolved and
    /// replaced in one step, TransformStreamSetBackpressure).
    pub fn pendingPromise(self: Deferred) ?Value {
        if (self.settled.settled) return null;
        const promise = self.capability.promiseValue() orelse return null;
        return clone(.{ .value = promise, .realm = self.promise.realm }) catch null;
    }

    /// From now on `owner` keeps the pending promise's capability as its
    /// member, traced from it (engine.keepPromiseCapabilityTraced), and no
    /// longer as a root: `owner`'s InternalState traces it in its
    /// `traceHeldNodes` (`traceCapability`) for as long as it keeps this
    /// Deferred, settles it there, or makes it strong
    /// (`holdCapabilityStrongly`) before it lets it go unsettled - a read
    /// request taken out of [[readRequests]], an abort request handed to its
    /// reaction. Blink: ScriptPromiseResolverBase::Trace visits resolver_,
    /// and the resolver is a Member of the reader, the writer, the stream
    /// (lane leak2, ruling leak2-2). Out of memory, or an engine without it,
    /// the capability stays strong - a root while its realm is attached, as
    /// before. Every copy of the Deferred shares the capability's state.
    pub fn keepCapabilityTraced(self: *Deferred, owner: *runtime.Instance) void {
        if (self.settled.settled) return;
        engine.keepPromiseCapabilityTraced(owner, &self.capability) catch {};
    }

    /// The owner's `traceHeldNodes` step for this Deferred, in the
    /// collection's atomic pause: a pending capability kept traced is
    /// marked - until the capability is released (`Cell.released`), so
    /// through the settle that ends it too.
    pub fn traceCapability(self: *const Deferred, tracer: *engine.Tracer) void {
        if (self.settled.released) return;
        engine.tracePromiseCapability(tracer, &self.capability);
    }

    /// The Deferred leaves its owner's traced set before it settles: its
    /// capability holds its promise strongly again
    /// (engine.keepPromiseCapabilityStrong), before anything that could
    /// collect runs - a traced hold no trace reached is emptied by the next
    /// full collection, even while script holds the promise, and its settle
    /// would then do nothing. Out of memory, it stays traced: if a
    /// collection then comes before its settle, the promise never settles -
    /// an OUT-OF-MEMORY-ONLY outcome (ruling traceerr1-2's policy).
    pub fn holdCapabilityStrongly(self: *Deferred) void {
        if (self.settled.settled) return;
        engine.keepPromiseCapabilityStrong(&self.capability) catch {};
    }

    /// The promise, OWNED (dispose it): a second hold for an untraced
    /// Deferred; for a traced one, a hold of its capability's promise while
    /// pending and a read of its object's slot once settled; for a
    /// handed-over one, `pendingPromise`. Null when there is none to give
    /// (out of memory, the owner's realm went, or a handed-over promise
    /// settled).
    pub fn promiseOf(self: Deferred) ?Value {
        if (self.traced) |t| {
            if (!self.settled.settled) return self.pendingPromise();
            return readTraced(.{ .ctx = self.promise.realm }, t.owner, t.slot);
        }
        if (self.handedOver()) return self.pendingPromise();
        return clone(self.promise) catch null;
    }

    /// Set [[PromiseIsHandled]] to true. A handed-over promise that has
    /// settled is out of reach: whoever it was handed to marks it.
    pub fn markHandled(self: Deferred) void {
        if (self.traced != null or self.handedOver()) {
            if (!self.settled.settled) {
                const promise = self.capability.promiseValue() orelse return;
                return engine.markPromiseAsHandled(self.promise.realm, promise);
            }
            if (self.traced == null) return;
            const promise = self.promiseOf() orelse return;
            defer dispose(promise);
            engine.markPromiseAsHandled(promise.realm, promise.value);
            return;
        }
        engine.markPromiseAsHandled(self.promise.realm, self.promise.value);
    }

    /// The promise as the call's result, handed over (`toReturnOwned`): for a
    /// Deferred made for this call and kept nowhere once it returns. Only the
    /// promise is handed over: the caller still releases the rest
    /// (`deinitResolverOnly`).
    pub fn returnOwned(self: Deferred) runtime.JSValue {
        invariant.assert(self.traced == null and !self.handedOver(), @src());
        return toReturnOwned(self.promise);
    }

    /// A traced promise's slot is left as it is: the next promise of the
    /// slot takes it over when it settles, or it goes with its object
    /// (`traceFrom`).
    pub fn deinit(self: Deferred) void {
        self.deinitResolverOnly();
        if (self.traced == null) dispose(self.promise);
    }

    /// Release the capability, if the promise is still pending, and the
    /// cell, keeping `promise` for the caller.
    pub fn deinitResolverOnly(self: Deferred) void {
        if (!self.settled.settled) {
            var capability = self.capability;
            engine.releasePromiseCapability(&capability);
            self.settled.released = true;
        }
        self.allocator.destroy(self.settled);
    }
};

/// Owned: a second hold on `value`.
pub fn clone(value: Value) Error!Value {
    const held = engine.retainValue(value.realm, value.value) catch |err| return fromEngineError(err);
    return adopt(value.realm, held);
}

pub fn dispose(value: Value) void {
    engine.releaseValue(.{ .value = value.value });
}

pub fn disposeOptional(value: *?Value) void {
    if (value.*) |v| dispose(v);
    value.* = null;
}

/// The value BORROWED, as an engine operation takes it. Never an impl's
/// result: the binding releases what an impl returns - a value the impl keeps
/// goes back as `toReturnKept`, one made for the return as `toReturnOwned`.
pub fn toReturn(value: Value) runtime.JSValue {
    return (engine.Owned{ .value = value.value }).borrow();
}

/// A value the impl keeps (a stored promise), as the call's result: a hold of
/// the binding's own, which it releases once it is the result.
pub fn toReturnKept(value: Value) Error!runtime.JSValue {
    const held = engine.retainValue(value.realm, value.value) catch |err| return fromEngineError(err);
    return held.take();
}

/// A value made only to be returned, handed over: the binding releases it
/// once it is the call's result. Only for a value the impl keeps nowhere - a
/// stored promise (a writer's [[closeRequest]], say) must use `toReturnKept`,
/// or the binding frees it under its holder.
pub fn toReturnOwned(value: Value) runtime.JSValue {
    return value.value;
}

/// An IDL value's engine handle - an ArrayBufferView argument's, say - as a
/// Value of `realm`, owned: the caller disposes it, as the IDL value's owner
/// would have.
pub fn adoptHandle(realm: Realm, handle: *anyopaque) Value {
    return .{
        .value = .{ .handle = .{ .ptr = handle } },
        .realm = realm.ctx,
    };
}

/// The engine handle `value` is, BORROWED - for an IDL value that carries
/// one (an ArrayBufferView's `js`). Null for a value that is none (a
/// primitive, or a platform object named by `.instance`).
pub fn handleOf(value: Value) ?*anyopaque {
    return switch (value.value) {
        .handle => |h| h.ptr,
        else => null,
    };
}

pub fn isUndefined(value: Value) bool {
    return switch (value.value) {
        .undefined => true,
        .handle => engine.typeOf(value.realm, value.value) == .undefined,
        else => false,
    };
}

pub fn isFunction(value: Value) bool {
    return engine.isCallable(value.realm, value.value);
}

/// Type(value) is Object - functions included.
pub fn isObject(value: Value) bool {
    return switch (value.value) {
        .instance => true,
        .handle => engine.typeOf(value.realm, value.value) == .object,
        else => false,
    };
}

/// Read one member of a dictionary being converted from `object` (WebIDL
/// §3.2.18 step "Let jsMemberValue be ? Get(jsDict, key)"). Owned, and null
/// when the member is undefined - i.e. not present. A throwing getter leaves
/// its exception pending and returns error.ExceptionPending.
pub fn getMember(realm: Realm, object: Value, key: []const u8) Error!?Value {
    const member = engine.getProperty(realm.ctx, object.value, key) catch |err| return fromEngineError(err);
    const value = adopt(realm.ctx, member);
    if (isUndefined(value)) {
        dispose(value);
        return null;
    }
    return value;
}

/// A dictionary member whose type is a callback function: undefined means
/// absent, anything not callable is a TypeError (WebIDL §3.2.20). Owned.
pub fn getCallbackMember(realm: Realm, object: Value, key: []const u8) Error!?Value {
    const value = (try getMember(realm, object, key)) orelse return null;
    if (!isFunction(value)) {
        dispose(value);
        const err = try realm.typeError("dictionary member is not a function");
        defer dispose(err);
        return realm.throwValue(err);
    }
    return value;
}
