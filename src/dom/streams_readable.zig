//! Readable streams: the internal slots and abstract operations of WHATWG
//! Streams § 4 - ReadableStream, its two readers, its two controllers and
//! ReadableStreamBYOBRequest - plus ReadableStreamPipeTo, the tees and async
//! iteration.
//!
//! The spec's abstract operations reach across all of these classes' slots,
//! so they live here, once, and the impl files are thin IDL shells over them;
//! no impl calls another impl. Step numbers are the spec's.
//!
//! Values and promises go through `streams_js.zig`; see its header for the
//! one-handle-kind rule. Writable-side operations used by pipeTo come from
//! `streams_writable.zig`.

const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const typedefs = @import("typedefs");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const js = @import("streams_js.zig");
const engine = @import("engine");
const sw = @import("streams_writable.zig");
/// DOM § 3.3's hook: pipeTo adds an abort algorithm to its signal.
const abort_algorithms = @import("abort_algorithms.zig");

const Value = js.Value;
const Realm = js.Realm;
const Deferred = js.Deferred;
const ViewKind = js.ViewKind;

// ============================================================================
// Internal slots
// ============================================================================

pub const StreamState = enum { readable, closed, errored };

/// § 4.2.2 ReadableStream internal slots.
pub const Stream = struct {
    allocator: std.mem.Allocator,
    /// The ReadableStream these are the slots of.
    instance: *runtime.Instance,
    state: StreamState = .readable,
    /// [[storedError]] is set: traced from `instance` (js.slot.stored_error;
    /// `storedError`), never held strongly - an error that reaches its stream
    /// (its stack's closures, a property) kept both for the realm's life.
    has_stored_error: bool = false,
    /// A ReadableStreamDefaultReader or ReadableStreamBYOBReader instance;
    /// a traced edge both ways (js.slot.reader, js.slot.stream) while set.
    reader: ?*runtime.Instance = null,
    /// A ReadableStreamDefaultController or ReadableByteStreamController
    /// instance; a traced edge both ways (js.slot.controller, .stream).
    controller: ?*runtime.Instance = null,
    disturbed: bool = false,
    /// HTML [[Detached]] (a transferable object's): set once the stream is
    /// transferred (StructuredSerializeWithTransfer step 5.6); its transfer
    /// pipe may end and release its lock, but it never transfers again.
    detached: bool = false,

    pub fn deinit(self: *Stream) void {
        if (self.has_stored_error) js.forgetTraced(self.instance, js.slot.stored_error);
        self.allocator.destroy(self);
    }
};

/// stream.[[storedError]], OWNED (dispose it): undefined when none is kept -
/// never set, or its stream's realm gone.
pub fn storedError(stream: *const Stream) Value {
    const realm: Realm = .{ .ctx = stream.instance.ctx };
    if (stream.has_stored_error) {
        if (js.readTraced(realm, stream.instance, js.slot.stored_error)) |e| return e;
    }
    return .{ .value = .undefined, .realm = stream.instance.ctx };
}

/// A read request's hooks for the promise it settles, if it has one (a
/// read() promise; an async iterator's next()): kept traced from the reader
/// while the request is in its [[readRequests]] - Blink's
/// DefaultReaderReadRequest is a Member of read_requests_ and traces its
/// resolver_ (readable_stream_default_reader.cc) - and made strong again the
/// moment it leaves the list unsettled (js.Deferred.holdCapabilityStrongly;
/// lane leak2, ruling leak2-2). Null for a request that settles no promise
/// (a pipe's, a tee's).
pub const RequestPromiseHooks = struct {
    /// Appended to `reader`'s list: its capability is kept traced by it.
    keep: *const fn (ctx: *anyopaque, reader: *runtime.Instance) void,
    /// The reader's traceHeldNodes, in the collection's atomic pause.
    trace: *const fn (ctx: *anyopaque, tracer: *engine.Tracer) void,
    /// Out of the list, before any of its steps runs.
    hold_strongly: *const fn (ctx: *anyopaque) void,
};

/// § 4.4.2 read request: exactly one of the steps runs, once, and it owns
/// `ctx` from then on. `drop` releases `ctx` when none will (teardown).
pub const ReadRequest = struct {
    ctx: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        chunk: *const fn (ctx: *anyopaque, realm: Realm, chunk: Value) void,
        close: *const fn (ctx: *anyopaque, realm: Realm) void,
        err: *const fn (ctx: *anyopaque, realm: Realm, e: Value) void,
        drop: *const fn (ctx: *anyopaque) void,
        promise: ?*const RequestPromiseHooks = null,
    };

    fn holdStrongly(self: ReadRequest) void {
        if (self.vtable.promise) |hooks| hooks.hold_strongly(self.ctx);
    }
};

/// § 4.5.2 read-into request. `close` receives a view or undefined.
pub const ReadIntoRequest = struct {
    ctx: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        chunk: *const fn (ctx: *anyopaque, realm: Realm, chunk: Value) void,
        close: *const fn (ctx: *anyopaque, realm: Realm, chunk: ?Value) void,
        err: *const fn (ctx: *anyopaque, realm: Realm, e: Value) void,
        drop: *const fn (ctx: *anyopaque) void,
        promise: ?*const RequestPromiseHooks = null,
    };

    fn holdStrongly(self: ReadIntoRequest) void {
        if (self.vtable.promise) |hooks| hooks.hold_strongly(self.ctx);
    }
};

/// Every request of `requests` - just taken out of a reader's list -
/// holds its promise strongly before any of their steps runs: one request's
/// steps run script (resolving with a result object reads `then`), which can
/// collect, and the others are traced by nothing any more.
fn holdRequestsStrongly(comptime Request: type, requests: []const Request) void {
    for (requests) |r| r.holdStrongly();
}

pub const ReaderKind = enum { default, byob };

/// § 4.3.2 / 4.4.2 / 4.5.2 reader internal slots, for both reader classes.
pub const Reader = struct {
    allocator: std.mem.Allocator,
    /// The reader these are the slots of.
    instance: *runtime.Instance,
    kind: ReaderKind,
    stream: ?*runtime.Instance = null,
    closed_promise: ?Deferred = null,
    read_requests: std.ArrayList(ReadRequest) = .empty,
    read_into_requests: std.ArrayList(ReadIntoRequest) = .empty,

    pub fn deinit(self: *Reader) void {
        for (self.read_requests.items) |r| r.vtable.drop(r.ctx);
        self.read_requests.deinit(self.allocator);
        for (self.read_into_requests.items) |r| r.vtable.drop(r.ctx);
        self.read_into_requests.deinit(self.allocator);
        if (self.closed_promise) |d| d.deinit();
        self.allocator.destroy(self);
    }

    /// VTable.trace_held_nodes (runtime.lifetime.heldNodesOf): the pending
    /// promises the reader keeps - [[closedPromise]] and its read requests'
    /// - traced, never roots (Blink: ReadableStreamGenericReader::Trace
    /// visits closed_resolver_, ReadableStreamDefaultReader::Trace and
    /// ReadableStreamBYOBReader::Trace their read requests, each tracing its
    /// resolver; lane leak2).
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = readerOf(instance) orelse return;
        if (self.closed_promise) |*closed| closed.traceCapability(tracer);
        for (self.read_requests.items) |r| if (r.vtable.promise) |hooks| hooks.trace(r.ctx, tracer);
        for (self.read_into_requests.items) |r| if (r.vtable.promise) |hooks| hooks.trace(r.ctx, tracer);
    }
};

/// The underlying source's algorithms (§ 4.6.2 [[pullAlgorithm]] etc.):
/// author callbacks or engine-provided ones.
pub const Source = struct {
    ctx: ?*anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        /// startAlgorithm; a throw is the setup's abrupt completion. Both arms owned.
        start: *const fn (ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance) js.Error!js.Completion,
        /// pullAlgorithm and cancelAlgorithm: owned promises.
        pull: *const fn (ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance) js.Error!Value,
        cancel: *const fn (ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance, reason: Value) js.Error!Value,
        deinit: *const fn (ctx: ?*anyopaque, allocator: std.mem.Allocator) void,
        /// The controller takes the algorithms over, before start runs: it
        /// traces what they close over (js.slot.source; the dictionary's
        /// values, `UnderlyingSource`), so they live as long as it does and
        /// no longer than that. Null for algorithms that close over nothing
        /// script can reach.
        /// Fails when the controller could not keep what the source's
        /// algorithms run on (lane traceerr1): the setup fails.
        attach: ?*const fn (ctx: ?*anyopaque, controller: *runtime.Instance) error{OutOfMemory}!void = null,
        /// The controller's traceHeldNodes, while it has the algorithms:
        /// what they close over that the engine keeps traced from the
        /// controller (ReadableStream.from's iterator record,
        /// engine.keepIteratorRecordTraced). In the collection's atomic
        /// pause. Null for algorithms that keep nothing so.
        trace: ?*const fn (ctx: ?*anyopaque, tracer: *engine.Tracer) void = null,
    };
};

/// § 8.1 value-with-size: a chunk in a default controller's [[queue]],
/// traced from the controller (js.ListValue; `DefaultController.
/// traceHeldNodes`) - never held strongly.
pub const QueueItem = struct { value: js.ListValue, size: f64 };

/// § 4.6.2 ReadableStreamDefaultController internal slots.
pub const DefaultController = struct {
    allocator: std.mem.Allocator,
    /// The controller these are the slots of: the owner of its traced
    /// algorithms (ClearAlgorithms ends them).
    instance: *runtime.Instance,
    /// Kept by a traced edge (js.slot.stream), as the stream keeps this.
    stream: *runtime.Instance,
    /// [[pullAlgorithm]] and [[cancelAlgorithm]]; null once cleared.
    source: ?Source,
    size_algorithm: sw.SizeAlgorithm = .one,
    strategy_hwm: f64,
    /// The hold of the pending pull reaction (js.ReactionHold): given back
    /// by ClearAlgorithms if still pending - its steps do nothing a closed,
    /// errored or canceled stream shows, and a pull may wait on a promise
    /// that never settles (a TransformStream's readable side pulls on its
    /// backpressure promise). The start reaction keeps its hold to the end:
    /// it is what keeps a new stream for its maker (setup).
    pull_reaction: ?*js.ReactionHold = null,
    /// [[queue]]: each chunk traced from this controller (`traceHeldNodes`),
    /// as Blink's controller traces its QueueWithSizes (lane leak2).
    queue: std.ArrayList(QueueItem) = .empty,
    queue_total_size: f64 = 0,
    started: bool = false,
    close_requested: bool = false,
    pull_again: bool = false,
    pulling: bool = false,
    /// The chunks [[PullSteps]] has dequeued and has yet to hand to their
    /// read request - its pull runs script between the two - a stack of the
    /// steps' own frames, newest first, traced as the queue is (`Dequeued`).
    dequeued: ?*Dequeued = null,

    pub fn deinit(self: *DefaultController) void {
        defaultClearAlgorithms(self);
        defaultResetQueue(self);
        self.queue.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// VTable.trace_held_nodes (runtime.lifetime.heldNodesOf): the chunks in
    /// [[queue]], traced from the controller's wrapper's anchor (Blink:
    /// ReadableStreamDefaultController::Trace visits queue_,
    /// QueueWithSizes::ValueSizePair::Trace its value_ - chromium
    /// third_party/blink/renderer/core/streams/queue_with_sizes.cc).
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = defaultControllerOf(instance) orelse return;
        for (self.queue.items) |item| item.value.trace(tracer);
        var dequeued = self.dequeued;
        while (dequeued) |d| : (dequeued = d.next) d.value.trace(tracer);
        if (self.source) |source| if (source.vtable.trace) |trace| trace(source.ctx, tracer);
    }
};

/// A chunk [[PullSteps]] took out of [[queue]] (DequeueValue, step 2.1),
/// kept traced from its controller - on a frame of the steps' own stack,
/// linked from `DefaultController.dequeued` - until step 2.4 hands it to the
/// read request: the pull of step 2.3 runs script in between, which can
/// collect, and a chunk out of the queue would be traced by nothing (lesson
/// architecture-a-traced-hold-no-trace-reaches-is-emptied-though-script-
/// holds-its-value). A strong hold for those steps instead cost a handle
/// made and ended per chunk read (lane leak2's cost pair:
/// streams.enqueue-read +5.4% instructions). Nested steps (a pull that
/// reads) push and pop in turn.
pub const Dequeued = struct {
    value: js.ListValue,
    next: ?*Dequeued,
};

pub const ReaderType = enum { default, byob, none };

/// A byte controller's ArrayBuffer - a pull-into descriptor's, a queue
/// entry's: traced from the controller while it is in the controller's lists
/// (Blink: ReadableByteStreamController::Trace visits pending_pull_intos_ and
/// queue_, PullIntoDescriptor::Trace and QueueEntry::Trace their buffer -
/// core/streams/readable_byte_stream_controller.cc), held strongly once taken
/// out of them for the steps that consume it.
///
/// Held strongly in the lists, a buffer kept its realm - for a BYOB read the
/// reader's, whose view's buffer was transferred - for as long as the
/// controller lived, and the controller lived while anything of that realm
/// reached its stream: an opener's module scope reading a popup's byte stream
/// kept both realms (lane rc10: streams/readable-byte-streams/crashtests/
/// from-cross-realm.html, (Global handles) -> ArrayBuffer in a heap
/// snapshot). A descriptor or entry out of the lists is traced by nothing,
/// so it holds its buffer strongly until it is consumed: a full collection
/// while the steps run would otherwise empty the hold.
pub const BufferRef = union(enum) {
    /// OWNED: a strong hold.
    strong: Value,
    /// OWNED: traced from the controller (ByteController.traceHeldNodes).
    traced: Traced,

    pub const Traced = struct { hold: engine.TracedValueHold, realm: runtime.Context };

    /// The buffer, BORROWED while this lives.
    pub fn get(self: BufferRef) Value {
        return switch (self) {
            .strong => |v| v,
            .traced => |t| .{ .value = t.hold.value(), .realm = t.realm },
        };
    }

    pub fn release(self: BufferRef) void {
        switch (self) {
            .strong => |v| js.dispose(v),
            .traced => |t| t.hold.release(),
        }
    }

    /// Into the controller `owner`'s lists: traced from it. Out of memory, it
    /// stays a strong hold - a root, as it always was.
    fn toTraced(self: *BufferRef, owner: *runtime.Instance) void {
        const v = switch (self.*) {
            .strong => |v| v,
            .traced => return,
        };
        const hold = engine.keepValueTracedFor(owner, v.realm, v.value) catch return;
        js.dispose(v);
        self.* = .{ .traced = .{ .hold = hold, .realm = v.realm } };
    }

    /// Out of the lists: a strong hold of its own. Out of memory, it stays
    /// traced.
    fn toStrong(self: *BufferRef) void {
        const t = switch (self.*) {
            .traced => |t| t,
            .strong => return,
        };
        const held = js.clone(.{ .value = t.hold.value(), .realm = t.realm }) catch return;
        t.hold.release();
        self.* = .{ .strong = held };
    }

    fn trace(self: BufferRef, tracer: *engine.Tracer) void {
        switch (self) {
            .strong => {},
            .traced => |t| t.hold.trace(tracer),
        }
    }

    /// Release this buffer and hold `moved` (OWNED) in its place, as it was
    /// held: traced from `owner` when it was traced.
    fn replace(self: *BufferRef, owner: *runtime.Instance, moved: Value) void {
        const was_traced = self.* == .traced;
        self.release();
        self.* = .{ .strong = moved };
        if (was_traced) self.toTraced(owner);
    }
};

/// § 4.7.2 pull-into descriptor.
pub const PullInto = struct {
    /// Its ArrayBuffer (`BufferRef`).
    buffer: BufferRef,
    buffer_byte_length: usize,
    byte_offset: usize,
    byte_length: usize,
    bytes_filled: usize,
    minimum_fill: usize,
    element_size: usize,
    view_kind: ViewKind,
    reader_type: ReaderType,
};

/// § 4.7.2 readable byte stream queue entry.
pub const ByteEntry = struct {
    /// Its ArrayBuffer (`BufferRef`).
    buffer: BufferRef,
    byte_offset: usize,
    byte_length: usize,
};

/// § 4.7.2 ReadableByteStreamController internal slots.
pub const ByteController = struct {
    allocator: std.mem.Allocator,
    /// The controller these are the slots of (see DefaultController).
    instance: *runtime.Instance,
    /// Kept by a traced edge (js.slot.stream), as the stream keeps this.
    stream: *runtime.Instance,
    source: ?Source,
    strategy_hwm: f64,
    /// As DefaultController's.
    pull_reaction: ?*js.ReactionHold = null,
    queue: std.ArrayList(ByteEntry) = .empty,
    queue_total_size: usize = 0,
    started: bool = false,
    close_requested: bool = false,
    pull_again: bool = false,
    pulling: bool = false,
    auto_allocate_chunk_size: ?u64 = null,
    byob_request: ?*runtime.Instance = null,
    pending_pull_intos: std.ArrayList(PullInto) = .empty,

    pub fn deinit(self: *ByteController) void {
        byteClearAlgorithms(self);
        byteResetQueue(self);
        self.queue.deinit(self.allocator);
        for (self.pending_pull_intos.items) |p| p.buffer.release();
        self.pending_pull_intos.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// VTable.trace_held_nodes (runtime.lifetime.heldNodesOf): the buffers
    /// in the controller's lists, traced from its wrapper's anchor.
    pub fn traceHeldNodes(instance: *runtime.Instance, tracer: *engine.Tracer) void {
        const self = byteControllerOf(instance) orelse return;
        for (self.pending_pull_intos.items) |p| p.buffer.trace(tracer);
        for (self.queue.items) |entry| entry.buffer.trace(tracer);
    }

    /// Append `descriptor` to [[pendingPullIntos]]; its buffer is traced
    /// from the controller from then on. On failure it stays the caller's.
    fn appendPullInto(self: *ByteController, descriptor: PullInto) error{OutOfMemory}!void {
        try self.pending_pull_intos.append(self.allocator, descriptor);
        self.pending_pull_intos.items[self.pending_pull_intos.items.len - 1].buffer.toTraced(self.instance);
    }

    /// Append `entry` to [[queue]], as `appendPullInto`.
    fn appendEntry(self: *ByteController, entry: ByteEntry) error{OutOfMemory}!void {
        try self.queue.append(self.allocator, entry);
        self.queue.items[self.queue.items.len - 1].buffer.toTraced(self.instance);
    }

    /// Remove [[queue]]'s first entry, its buffer held strongly by the caller.
    fn shiftEntry(self: *ByteController) ByteEntry {
        var entry = self.queue.orderedRemove(0);
        entry.buffer.toStrong();
        return entry;
    }
};

/// § 4.8.2 ReadableStreamBYOBRequest internal slots.
pub const ByobRequest = struct {
    allocator: std.mem.Allocator,
    /// The ReadableStreamBYOBRequest these are the slots of.
    instance: *runtime.Instance,
    controller: ?*runtime.Instance = null,
    /// [[view]] is set: traced from `instance` (js.slot.view; `viewOf`),
    /// never held strongly - the view of a pull-into descriptor's buffer,
    /// an ArrayBuffer of the reader's realm, kept that realm for as long as
    /// the request lived (lane rc10: streams/readable-byte-streams/
    /// crashtests/from-cross-realm.html). Unset once invalidated.
    has_view: bool = false,

    pub fn deinit(self: *ByobRequest) void {
        if (self.has_view) js.forgetTraced(self.instance, js.slot.view);
        self.allocator.destroy(self);
    }
};

/// request.[[view]], OWNED (dispose it); null once the request is
/// invalidated, or its view could not be read (its realm gone).
pub fn viewOf(request: *const ByobRequest) ?Value {
    if (!request.has_view) return null;
    return js.readTraced(.{ .ctx = request.instance.ctx }, request.instance, js.slot.view);
}

// ============================================================================
// Slot access (brand-checked)
// ============================================================================

pub fn streamOf(instance: *runtime.Instance) ?*Stream {
    const state = instance.stateAs(interfaces.ReadableStream.State) orelse return null;
    return state.own._internal;
}

pub fn readerOf(instance: *runtime.Instance) ?*Reader {
    if (instance.stateAs(interfaces.ReadableStreamDefaultReader.State)) |st| return st.own._internal;
    if (instance.stateAs(interfaces.ReadableStreamBYOBReader.State)) |st| return st.own._internal;
    return null;
}

pub fn defaultControllerOf(instance: *runtime.Instance) ?*DefaultController {
    const state = instance.stateAs(interfaces.ReadableStreamDefaultController.State) orelse return null;
    return state.own._internal;
}

pub fn byteControllerOf(instance: *runtime.Instance) ?*ByteController {
    const state = instance.stateAs(interfaces.ReadableByteStreamController.State) orelse return null;
    return state.own._internal;
}

pub fn byobRequestOf(instance: *runtime.Instance) ?*ByobRequest {
    const state = instance.stateAs(interfaces.ReadableStreamBYOBRequest.State) orelse return null;
    return state.own._internal;
}

fn streamSlots(instance: *runtime.Instance) *Stream {
    return streamOf(instance).?;
}

fn readerSlots(instance: *runtime.Instance) *Reader {
    return readerOf(instance).?;
}

// ============================================================================
// Underlying source from an author object
// (§ 4.9.4 SetUpReadableStreamDefaultControllerFromUnderlyingSource steps 2-7,
//  § 4.9.5 SetUpReadableByteStreamControllerFromUnderlyingSource steps 2-8)
// ============================================================================

/// The UnderlyingSource dictionary (§ 4.2.3), converted, plus the object
/// itself as the callbacks' "callback this value".
///
/// Owned values until a controller takes the algorithms over (`attach`, in
/// SetUp*Controller once start has run); from then on pull and cancel - and
/// `this`, when either is present - are values traced from that controller
/// (js.slot), read for each call and let go by ClearAlgorithms. A source
/// whose closure keeps its controller is the usual shape
/// (`start(c) { this.c = c }`), and a strong handle on it kept the closure -
/// and through it the stream - for the realm's life. `start` runs once,
/// before the controller takes the rest, with the values as they are: it is
/// never traced.
pub const UnderlyingSource = struct {
    this: ?Value = null,
    start: ?Value = null,
    pull: ?Value = null,
    cancel: ?Value = null,
    /// type is "bytes".
    bytes: bool = false,
    auto_allocate_chunk_size: ?u64 = null,
    /// The controller that traces the values, once attached.
    controller: ?*runtime.Instance = null,
    /// Which members are traced from `controller` (bit per Member).
    traced: u8 = 0,

    const members = [_]Member{ .this, .start, .pull, .cancel };

    const Member = enum(u3) { this, start, pull, cancel };

    fn bit(member: Member) u8 {
        return @as(u8, 1) << @backingInt(member);
    }

    fn slotOf(member: Member) engine.TracedSlot {
        return switch (member) {
            .this => js.slot.this,
            .start => js.slot.start,
            .pull => js.slot.pull,
            .cancel => js.slot.cancel,
        };
    }

    fn field(self: *UnderlyingSource, member: Member) *?Value {
        return switch (member) {
            .this => &self.this,
            .start => &self.start,
            .pull => &self.pull,
            .cancel => &self.cancel,
        };
    }

    /// `member`, owned for one call (dispose it); null when absent.
    fn get(self: *UnderlyingSource, realm: Realm, member: Member) ?Value {
        if (self.traced & bit(member) != 0) return js.readTraced(realm, self.controller.?, slotOf(member));
        const value = self.field(member).* orelse return null;
        return js.clone(value) catch null;
    }

    fn release(self: *UnderlyingSource) void {
        for (members) |member| {
            if (self.traced & bit(member) != 0) js.forgetTraced(self.controller.?, slotOf(member)) else js.disposeOptional(self.field(member));
        }
        self.traced = 0;
        self.controller = null;
    }

    fn attachErased(ctx: ?*anyopaque, controller: *runtime.Instance) error{OutOfMemory}!void {
        const self: *UnderlyingSource = @ptrCast(@alignCast(ctx.?));
        self.controller = controller;
        // start has run: nothing keeps it.
        js.disposeOptional(&self.start);
        // `this` only for the calls that use it.
        if (self.pull == null and self.cancel == null) js.disposeOptional(&self.this);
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
        const self: *UnderlyingSource = @ptrCast(@alignCast(ctx.?));
        self.release();
        allocator.destroy(self);
    }

    /// Runs before `attach`: the dictionary's own values, borrowed.
    fn startErased(ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance) js.Error!js.Completion {
        const self: *UnderlyingSource = @ptrCast(@alignCast(ctx.?));
        // An algorithm that returns undefined, unless start exists: invoke it
        // with « controller » and callback this value underlyingSource.
        const start_fn = self.start orelse return .{ .normal = try realm.undefinedValue() };
        const controller_arg: typedefs.ReadableStreamController = if (controller.stateAs(interfaces.ReadableByteStreamController.State) != null)
            .{ .readable_byte_stream_controller = controller }
        else
            .{ .readable_stream_default_controller = controller };
        return realm.invokeAny(callbacks.call.UnderlyingSourceStartCallback, start_fn, self.this, .{ .controller = controller_arg });
    }

    fn pullErased(ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance) js.Error!Value {
        const self: *UnderlyingSource = @ptrCast(@alignCast(ctx.?));
        const pull_fn = self.get(realm, .pull) orelse return realm.promiseResolvedWithUndefined();
        defer js.dispose(pull_fn);
        const this = self.get(realm, .this);
        defer if (this) |t| js.dispose(t);
        const cb = realm.callbackOf(pull_fn);
        const controller_arg: typedefs.ReadableStreamController = if (controller.stateAs(interfaces.ReadableByteStreamController.State) != null)
            .{ .readable_byte_stream_controller = controller }
        else
            .{ .readable_stream_default_controller = controller };
        const promise = callbacks.call.UnderlyingSourcePullCallback.invoke(realm.ctx, &cb, Realm.thisOf(this), .{ .controller = controller_arg }) catch |err|
            return js.fromEngineError(err);
        return realm.adoptOwned(promise);
    }

    fn cancelErased(ctx: ?*anyopaque, realm: Realm, controller: *runtime.Instance, reason: Value) js.Error!Value {
        _ = controller;
        const self: *UnderlyingSource = @ptrCast(@alignCast(ctx.?));
        const cancel_fn = self.get(realm, .cancel) orelse return realm.promiseResolvedWithUndefined();
        defer js.dispose(cancel_fn);
        const this = self.get(realm, .this);
        defer if (this) |t| js.dispose(t);
        const cb = realm.callbackOf(cancel_fn);
        const promise = callbacks.call.UnderlyingSourceCancelCallback.invoke(realm.ctx, &cb, Realm.thisOf(this), .{ .reason = .passed(reason.value) }) catch |err|
            return js.fromEngineError(err);
        return realm.adoptOwned(promise);
    }

    const vtable = Source.VTable{
        .start = startErased,
        .pull = pullErased,
        .cancel = cancelErased,
        .deinit = deinitErased,
        .attach = attachErased,
    };
};

/// Convert `underlyingSource` to the UnderlyingSource dictionary (WebIDL
/// § 3.2.18: members in lexicographic order - autoAllocateChunkSize, cancel,
/// pull, start, type - each read with Get, undefined meaning absent).
pub fn convertUnderlyingSource(realm: Realm, allocator: std.mem.Allocator, object: ?Value) js.Error!*UnderlyingSource {
    const dict = try allocator.create(UnderlyingSource);
    dict.* = .{};
    errdefer {
        dict.release();
        allocator.destroy(dict);
    }
    const obj = object orelse return dict;
    dict.this = try js.clone(obj);
    if (!js.isObject(obj)) return dict;

    // [EnforceRange] unsigned long long autoAllocateChunkSize
    if (try js.getMember(realm, obj, "autoAllocateChunkSize")) |v| {
        defer js.dispose(v);
        // ToNumber: a throwing valueOf is the conversion's abrupt completion,
        // pending for the binding.
        const n = engine.convertToUnrestrictedDouble(realm.ctx, js.toReturn(v)) catch |err| return js.fromEngineError(err);
        // [EnforceRange]: NaN and ±∞ throw; then truncate; out of range throws.
        if (std.math.isNan(n) or std.math.isInf(n)) return throwTypeError(realm, "autoAllocateChunkSize is not a finite number");
        const t = @trunc(n);
        if (t < 0 or t > 9007199254740991) return throwTypeError(realm, "autoAllocateChunkSize is out of range");
        dict.auto_allocate_chunk_size = @intFromFloat(t);
    }
    dict.cancel = try js.getCallbackMember(realm, obj, "cancel");
    dict.pull = try js.getCallbackMember(realm, obj, "pull");
    dict.start = try js.getCallbackMember(realm, obj, "start");
    // ReadableStreamType type: an enum value, so ToString then match.
    if (try js.getMember(realm, obj, "type")) |v| {
        defer js.dispose(v);
        const text = engine.convertToDOMString(realm.ctx, js.toReturn(v), allocator) catch |err| return js.fromEngineError(err);
        defer allocator.free(text);
        if (!std.mem.eql(u8, text, "bytes")) return throwTypeError(realm, "The type of an underlying source must be \"bytes\"");
        dict.bytes = true;
    }
    return dict;
}

fn throwTypeError(realm: Realm, message: []const u8) js.Error {
    const err = realm.typeError(message) catch |e| return e;
    defer js.dispose(err);
    return realm.throwValue(err);
}

pub fn sourceFromUnderlyingSource(dict: *UnderlyingSource) Source {
    return .{ .ctx = dict, .vtable = &UnderlyingSource.vtable };
}

// ============================================================================
// Queue-with-sizes (§ 8.1) for the default controller
// ============================================================================

fn defaultResetQueue(c: *DefaultController) void {
    for (c.queue.items) |item| item.value.release();
    c.queue.clearRetainingCapacity();
    c.queue_total_size = 0;
}

fn byteResetQueue(c: *ByteController) void {
    for (c.queue.items) |entry| entry.buffer.release();
    c.queue.clearRetainingCapacity();
    c.queue_total_size = 0;
}

// ============================================================================
// § 4.9.1 Working with readable streams
// ============================================================================

/// InitializeReadableStream(stream) on a new instance.
pub fn newStream(ctx: runtime.Context) !*runtime.Instance {
    const instance = try interfaces.ReadableStream.init(ctx.allocator, ctx);
    errdefer runtime.Instance.deinit(instance);
    const slots = try ctx.allocator.create(Stream);
    // Steps 1-3: readable, no reader, no stored error, not disturbed.
    slots.* = .{ .allocator = ctx.allocator, .instance = instance };
    instance.getState(interfaces.ReadableStream.State).own._internal = slots;
    return instance;
}

/// IsReadableStreamLocked(stream)
pub fn isLocked(stream: *const Stream) bool {
    return stream.reader != null;
}

/// AcquireReadableStreamDefaultReader(stream)
pub fn acquireDefaultReader(realm: Realm, stream_instance: *runtime.Instance) !*runtime.Instance {
    const reader = try newReader(stream_instance.ctx, .default);
    errdefer runtime.Instance.deinit(reader);
    try setUpDefaultReader(realm, reader, stream_instance);
    return reader;
}

/// AcquireReadableStreamBYOBReader(stream)
pub fn acquireByobReader(realm: Realm, stream_instance: *runtime.Instance) !*runtime.Instance {
    const reader = try newReader(stream_instance.ctx, .byob);
    errdefer runtime.Instance.deinit(reader);
    try setUpByobReader(realm, reader, stream_instance);
    return reader;
}

pub fn newReader(ctx: runtime.Context, kind: ReaderKind) !*runtime.Instance {
    const instance = switch (kind) {
        .default => try interfaces.ReadableStreamDefaultReader.init(ctx.allocator, ctx),
        .byob => try interfaces.ReadableStreamBYOBReader.init(ctx.allocator, ctx),
    };
    errdefer runtime.Instance.deinit(instance);
    const slots = try ctx.allocator.create(Reader);
    slots.* = .{ .allocator = ctx.allocator, .instance = instance, .kind = kind };
    switch (kind) {
        .default => instance.getState(interfaces.ReadableStreamDefaultReader.State).own._internal = slots,
        .byob => instance.getState(interfaces.ReadableStreamBYOBReader.State).own._internal = slots,
    }
    return instance;
}

/// CreateReadableStream(startAlgorithm, pullAlgorithm, cancelAlgorithm,
/// highWaterMark, sizeAlgorithm). Wrapped before it is returned, so the
/// wrapper cache owns it like one script made.
///
/// `source` and `size` are this call's, failure included - every caller
/// leaves them to it: the controller owns them once it exists (ClearAlgorithms
/// or its teardown releases them), and they are released here if it never
/// does. What is not wrapped when a step fails - a wrap that failed
/// (template_registry.wrapInstanceAsV8Object) - is freed here, since nothing
/// else will; what is wrapped is the wrapper cache's.
pub fn createReadableStream(realm: Realm, ctx: runtime.Context, source: Source, hwm: f64, size: sw.SizeAlgorithm) !*runtime.Instance {
    var owns_algorithms = true;
    errdefer if (owns_algorithms) {
        source.vtable.deinit(source.ctx, ctx.allocator);
        if (size == .callback) js.dispose(size.callback);
    };
    // Steps 4-5: a new, initialized ReadableStream.
    const stream_instance = try newStream(ctx);
    const stream_generation = runtime.SlabAllocator.generationOf(stream_instance);
    errdefer stream_instance.releaseIfUnwrapped(stream_generation);
    // Steps 6-7: a new controller, set up with the given algorithms (which
    // wraps the stream; its start reaction holds it for its maker).
    const controller = try newDefaultController(ctx, stream_instance, source, hwm, size);
    owns_algorithms = false;
    const controller_generation = runtime.SlabAllocator.generationOf(controller);
    errdefer controller.releaseIfUnwrapped(controller_generation);
    try setUpDefaultController(realm, stream_instance, controller);
    return stream_instance;
}

/// CreateReadableByteStream(startAlgorithm, pullAlgorithm, cancelAlgorithm).
/// Wrapped before it is returned, as createReadableStream's is.
///
/// `source` is this call's, failure included, as createReadableStream's: on
/// failure its algorithms are cleared before this returns - its deinit runs
/// once, and nothing made here keeps it - so a caller that frees itself after
/// a failed setup (fetch_body's PipeStream, Blob's BlobStream) frees it once.
/// It had no failure path: a setup that failed after its controller existed
/// (its start promise or reaction refused - a terminating agent, a realm
/// whose end is under way) left the controller holding the source its caller
/// then freed, and whoever tore the controller down later - the wrapper
/// cache, or the realm's orphan sweep for one whose wrap made no wrapper (a
/// wrap under termination answers undefined) - freed it again (lane leaks1: a
/// double free of PipeStream in FileAPI/BlobURL/cross-partition.https.html);
/// one nobody tore down leaked. What is not wrapped is freed here; what is
/// wrapped is the wrapper cache's.
pub fn createReadableByteStream(realm: Realm, ctx: runtime.Context, source: Source) !*runtime.Instance {
    var owns_algorithms = true;
    errdefer if (owns_algorithms) source.vtable.deinit(source.ctx, ctx.allocator);
    const stream_instance = try newStream(ctx);
    const stream_generation = runtime.SlabAllocator.generationOf(stream_instance);
    errdefer stream_instance.releaseIfUnwrapped(stream_generation);
    // Step 4: SetUpReadableByteStreamController(..., 0, undefined).
    const controller = try newByteController(ctx, stream_instance, source, 0, null);
    owns_algorithms = false;
    const controller_generation = runtime.SlabAllocator.generationOf(controller);
    errdefer controller.releaseIfUnwrapped(controller_generation);
    // First of the two (errdefers run last-declared first): a wrapped
    // controller outlives the failure as the wrapper cache's, and must not
    // keep the source; an unwrapped one is released just after, its
    // algorithms already cleared.
    errdefer byteClearAlgorithms(byteControllerOf(controller).?);
    try setUpByteController(realm, stream_instance, controller);
    return stream_instance;
}

/// ReadableStreamCancel(stream, reason). Returns an owned promise.
pub fn cancel(realm: Realm, stream_instance: *runtime.Instance, reason: Value) js.Error!Value {
    const stream = streamSlots(stream_instance);
    // Step 1: Set stream.[[disturbed]] to true.
    stream.disturbed = true;
    // Step 2: closed: resolved with undefined.
    if (stream.state == .closed) return realm.promiseResolvedWithUndefined();
    // Step 3: errored: rejected with the stored error.
    if (stream.state == .errored) {
        const stored_error = storedError(stream);
        defer js.dispose(stored_error);
        return realm.promiseRejectedWith(stored_error);
    }
    // Step 4: Perform ! ReadableStreamClose(stream).
    close(realm, stream_instance);
    // Step 6: a BYOB reader's pending reads complete with undefined.
    if (stream.reader) |reader_instance| {
        const reader = readerSlots(reader_instance);
        if (reader.kind == .byob) {
            var requests = reader.read_into_requests;
            reader.read_into_requests = .empty;
            defer requests.deinit(reader.allocator);
            holdRequestsStrongly(ReadIntoRequest, requests.items);
            for (requests.items) |r| r.vtable.close(r.ctx, realm, null);
        }
    }
    // Step 7: Let sourceCancelPromise be ! stream.[[controller]].[[CancelSteps]](reason).
    const source_cancel_promise = try cancelSteps(realm, stream.controller.?, reason);
    defer js.dispose(source_cancel_promise);
    // Step 8: react with a fulfillment step that returns undefined.
    return transformToUndefined(realm, stream.allocator, source_cancel_promise);
}

/// "Reacting to" `promise` with a fulfillment step that returns undefined:
/// a new promise that fulfills with undefined or rejects with the reason.
/// The reaction only settles it: it is handed out (Deferred.takePromise), and
/// while it waits only its capability keeps it - one a destroyed document's
/// never-settling cancel kept, with its realm, by a hold of its own (lane
/// leak2).
fn transformToUndefined(realm: Realm, allocator: std.mem.Allocator, promise: Value) js.Error!Value {
    var deferred = try Deferred.init(realm);
    const result = deferred.takePromise();
    const ctx = allocator.create(DeferredHolder) catch |err| {
        deferred.deinit();
        js.dispose(result);
        return err;
    };
    ctx.* = .{ .deferred = deferred, .allocator = allocator, .realm = realm };
    realm.react(promise, DeferredHolder, ctx, DeferredHolder.fulfillUndefined, DeferredHolder.rejectWith, DeferredHolder.finish) catch {
        deferred.resolveUndefined(realm);
        ctx.finish();
    };
    return result;
}

/// A heap Deferred settled by one reaction.
const DeferredHolder = struct {
    deferred: Deferred,
    allocator: std.mem.Allocator,
    realm: Realm,

    fn finish(self: *DeferredHolder) void {
        self.deferred.deinit();
        self.allocator.destroy(self);
    }

    fn fulfillUndefined(self: *DeferredHolder, _: Value) void {
        self.deferred.resolveUndefined(self.realm);
        self.finish();
    }

    fn rejectWith(self: *DeferredHolder, reason: Value) void {
        self.deferred.reject(self.realm, reason);
        self.finish();
    }
};

/// ReadableStreamClose(stream)
pub fn close(realm: Realm, stream_instance: *runtime.Instance) void {
    const stream = streamSlots(stream_instance);
    // Step 1: Assert: stream.[[state]] is "readable".
    // Step 2: Set stream.[[state]] to "closed".
    stream.state = .closed;
    // Steps 3-4: nothing more without a reader.
    const reader_instance = stream.reader orelse return;
    const reader = readerSlots(reader_instance);
    // Step 5: Resolve reader.[[closedPromise]] with undefined.
    if (reader.closed_promise) |closed| closed.resolveUndefined(realm);
    // Step 6: a default reader's pending reads complete as closed.
    if (reader.kind == .default) {
        var requests = reader.read_requests;
        reader.read_requests = .empty;
        defer requests.deinit(reader.allocator);
        holdRequestsStrongly(ReadRequest, requests.items);
        for (requests.items) |r| r.vtable.close(r.ctx, realm);
    }
}

/// ReadableStreamError(stream, e)
pub fn errorStream(realm: Realm, stream_instance: *runtime.Instance, e: Value) void {
    const stream = streamSlots(stream_instance);
    // Steps 1-2: Assert readable; set errored.
    stream.state = .errored;
    // Step 3: Set stream.[[storedError]] to e - traced from the stream. One
    // that could not be kept (out of memory) reads as undefined: a stream
    // errors once, so the slot holds no older error.
    stream.has_stored_error = if (js.keepTracedChecked(stream_instance, js.slot.stored_error, e)) true else |_| false;
    // Steps 4-5: nothing more without a reader.
    const reader_instance = stream.reader orelse return;
    const reader = readerSlots(reader_instance);
    // Steps 6-7: reject reader.[[closedPromise]] with e, marked handled.
    if (reader.closed_promise) |closed| {
        closed.reject(realm, e);
        closed.markHandled();
    }
    // Steps 8-9: error the pending requests.
    switch (reader.kind) {
        .default => defaultReaderErrorReadRequests(realm, reader, e),
        .byob => byobReaderErrorReadIntoRequests(realm, reader, e),
    }
}

// ============================================================================
// § 4.9.2 Interfacing with controllers
// ============================================================================

/// ReadableStreamAddReadIntoRequest(stream, readRequest)
fn addReadIntoRequest(stream: *Stream, request: ReadIntoRequest) void {
    const reader = readerSlots(stream.reader.?);
    reader.read_into_requests.append(reader.allocator, request) catch return request.vtable.drop(request.ctx);
    // In the list: its promise is the reader's to trace.
    if (request.vtable.promise) |hooks| hooks.keep(request.ctx, stream.reader.?);
}

/// ReadableStreamAddReadRequest(stream, readRequest)
fn addReadRequest(stream: *Stream, request: ReadRequest) void {
    const reader = readerSlots(stream.reader.?);
    reader.read_requests.append(reader.allocator, request) catch return request.vtable.drop(request.ctx);
    // In the list: its promise is the reader's to trace.
    if (request.vtable.promise) |hooks| hooks.keep(request.ctx, stream.reader.?);
}

/// ReadableStreamFulfillReadIntoRequest(stream, chunk, done)
fn fulfillReadIntoRequest(realm: Realm, stream: *Stream, chunk: Value, done: bool) void {
    const reader = readerSlots(stream.reader.?);
    // Steps 4-5: take the first request.
    if (reader.read_into_requests.items.len == 0) return;
    const request = reader.read_into_requests.orderedRemove(0);
    request.holdStrongly();
    // Steps 6-7
    if (done) request.vtable.close(request.ctx, realm, chunk) else request.vtable.chunk(request.ctx, realm, chunk);
}

/// ReadableStreamFulfillReadRequest(stream, chunk, done)
fn fulfillReadRequest(realm: Realm, stream: *Stream, chunk: Value, done: bool) void {
    const reader = readerSlots(stream.reader.?);
    if (reader.read_requests.items.len == 0) return;
    const request = reader.read_requests.orderedRemove(0);
    request.holdStrongly();
    if (done) request.vtable.close(request.ctx, realm) else request.vtable.chunk(request.ctx, realm, chunk);
}

/// ReadableStreamGetNumReadIntoRequests(stream)
fn getNumReadIntoRequests(stream: *const Stream) usize {
    return readerSlots(stream.reader.?).read_into_requests.items.len;
}

/// ReadableStreamGetNumReadRequests(stream)
fn getNumReadRequests(stream: *const Stream) usize {
    return readerSlots(stream.reader.?).read_requests.items.len;
}

/// ReadableStreamHasBYOBReader(stream)
fn hasByobReader(stream: *const Stream) bool {
    const reader = stream.reader orelse return false;
    return readerSlots(reader).kind == .byob;
}

/// ReadableStreamHasDefaultReader(stream)
fn hasDefaultReader(stream: *const Stream) bool {
    const reader = stream.reader orelse return false;
    return readerSlots(reader).kind == .default;
}

// ============================================================================
// § 4.9.3 Readers
// ============================================================================

/// ReadableStreamReaderGenericCancel(reader, reason). Owned promise.
pub fn readerGenericCancel(realm: Realm, reader: *Reader, reason: Value) js.Error!Value {
    // Steps 1-3: Return ! ReadableStreamCancel(stream, reason).
    return cancel(realm, reader.stream.?, reason);
}

/// ReadableStreamReaderGenericInitialize(reader, stream)
fn readerGenericInitialize(realm: Realm, reader_instance: *runtime.Instance, stream_instance: *runtime.Instance) js.Error!void {
    const reader = readerSlots(reader_instance);
    const stream = streamSlots(stream_instance);
    // Steps 1-2: link them - each keeps the other (Blink: the stream traces
    // reader_, the reader its owner_readable_stream_). The reader's wrapper is
    // made here if script has not seen it: a reader a native path acquires
    // (pipeTo, a tee, a body's consumption) is then the wrapper cache's, kept
    // by its stream.
    try js.traceBoth(stream_instance, js.slot.reader, reader_instance, js.slot.stream);
    reader.stream = stream_instance;
    stream.reader = reader_instance;
    // Steps 3-5: the closed promise follows the stream's state.
    var closed = switch (stream.state) {
        .readable => try Deferred.init(realm),
        .closed => try Deferred.initResolved(realm),
        .errored => blk: {
            const stored_error = storedError(stream);
            defer js.dispose(stored_error);
            const d = try Deferred.initRejected(realm, stored_error);
            d.markHandled();
            break :blk d;
        },
    };
    // Kept traced from the reader (js.slot.closed_promise), which its stream's
    // edge wrapped above - pending, its capability too (lane leak2).
    closed.traceFrom(reader_instance, js.slot.closed_promise);
    closed.keepCapabilityTraced(reader_instance);
    reader.closed_promise = closed;
}

/// ReadableStreamReaderGenericRelease(reader)
fn readerGenericRelease(realm: Realm, reader_instance: *runtime.Instance) void {
    const reader = readerSlots(reader_instance);
    // Steps 1-3: Assert: stream is not undefined and stream.[[reader]] is reader.
    const stream_instance = reader.stream.?;
    const stream = streamSlots(stream_instance);
    const released = realm.typeError("Reader was released") catch null;
    defer if (released) |e| js.dispose(e);
    if (released) |e| {
        // Step 4: readable: reject the pending closed promise.
        if (stream.state == .readable and reader.closed_promise != null and reader.closed_promise.?.isPending()) {
            reader.closed_promise.?.reject(realm, e);
        } else if (Deferred.initRejected(realm, e)) |fresh_promise| {
            // Step 5: otherwise a new promise rejected with a TypeError, in
            // the old one's slot.
            var fresh = fresh_promise;
            // Out of the slot before it ends: the reader's trace reads the
            // slot, and traceFrom below can collect.
            const old = reader.closed_promise;
            reader.closed_promise = null;
            if (old) |o| o.deinit();
            fresh.traceFrom(reader_instance, js.slot.closed_promise);
            reader.closed_promise = fresh;
        } else |_| {}
    }
    // Step 6: Set [[PromiseIsHandled]] to true.
    if (reader.closed_promise) |closed| closed.markHandled();
    // Step 7: Perform ! stream.[[controller]].[[ReleaseSteps]]().
    releaseSteps(stream.controller.?);
    // Steps 8-9: unlink - and neither keeps the other any more.
    stream.reader = null;
    reader.stream = null;
    js.forgetBoth(stream_instance, js.slot.reader, reader_instance, js.slot.stream);
}

/// ReadableStreamBYOBReaderErrorReadIntoRequests(reader, e)
fn byobReaderErrorReadIntoRequests(realm: Realm, reader: *Reader, e: Value) void {
    var requests = reader.read_into_requests;
    reader.read_into_requests = .empty;
    defer requests.deinit(reader.allocator);
    holdRequestsStrongly(ReadIntoRequest, requests.items);
    for (requests.items) |r| r.vtable.err(r.ctx, realm, e);
}

/// ReadableStreamBYOBReaderRead(reader, view, min, readIntoRequest).
/// `view` is borrowed.
pub fn byobReaderRead(realm: Realm, reader: *Reader, view: Value, min: u64, request: ReadIntoRequest) void {
    const stream_instance = reader.stream.?;
    const stream = streamSlots(stream_instance);
    // Step 3: Set stream.[[disturbed]] to true.
    stream.disturbed = true;
    // Step 4: errored: the error steps, given the stored error.
    if (stream.state == .errored) {
        const stored_error = storedError(stream);
        defer js.dispose(stored_error);
        request.vtable.err(request.ctx, realm, stored_error);
        return;
    }
    // Step 5: Perform ! ReadableByteStreamControllerPullInto(controller, view, min, readIntoRequest).
    bytePullInto(realm, stream.controller.?, view, min, request);
}

/// ReadableStreamBYOBReaderRelease(reader)
pub fn byobReaderRelease(realm: Realm, reader_instance: *runtime.Instance) void {
    // Step 1
    readerGenericRelease(realm, reader_instance);
    // Steps 2-3: pending reads reject with a TypeError.
    const e = realm.typeError("Reader was released") catch return;
    defer js.dispose(e);
    byobReaderErrorReadIntoRequests(realm, readerSlots(reader_instance), e);
}

/// ReadableStreamDefaultReaderErrorReadRequests(reader, e)
fn defaultReaderErrorReadRequests(realm: Realm, reader: *Reader, e: Value) void {
    var requests = reader.read_requests;
    reader.read_requests = .empty;
    defer requests.deinit(reader.allocator);
    holdRequestsStrongly(ReadRequest, requests.items);
    for (requests.items) |r| r.vtable.err(r.ctx, realm, e);
}

/// ReadableStreamDefaultReaderRead(reader, readRequest)
pub fn defaultReaderRead(realm: Realm, reader: *Reader, request: ReadRequest) void {
    const stream_instance = reader.stream.?;
    const stream = streamSlots(stream_instance);
    // Step 3: Set stream.[[disturbed]] to true.
    stream.disturbed = true;
    switch (stream.state) {
        // Step 4
        .closed => request.vtable.close(request.ctx, realm),
        // Step 5
        .errored => {
            const stored_error = storedError(stream);
            defer js.dispose(stored_error);
            request.vtable.err(request.ctx, realm, stored_error);
        },
        // Step 6: Perform ! stream.[[controller]].[[PullSteps]](readRequest).
        .readable => pullSteps(realm, stream.controller.?, request),
    }
}

/// ReadableStreamDefaultReaderRelease(reader)
pub fn defaultReaderRelease(realm: Realm, reader_instance: *runtime.Instance) void {
    // Step 1
    readerGenericRelease(realm, reader_instance);
    // Steps 2-3: pending reads reject with a TypeError.
    const e = realm.typeError("Reader was released") catch return;
    defer js.dispose(e);
    defaultReaderErrorReadRequests(realm, readerSlots(reader_instance), e);
}

/// SetUpReadableStreamBYOBReader(reader, stream)
pub fn setUpByobReader(realm: Realm, reader_instance: *runtime.Instance, stream_instance: *runtime.Instance) !void {
    const stream = streamSlots(stream_instance);
    // Step 1: A locked stream is a TypeError.
    if (isLocked(stream)) return error.TypeError;
    // Step 2: So is one that is not a byte stream.
    if (byteControllerOf(stream.controller.?) == null) return error.TypeError;
    // Steps 3-4
    try readerGenericInitialize(realm, reader_instance, stream_instance);
}

/// SetUpReadableStreamDefaultReader(reader, stream)
pub fn setUpDefaultReader(realm: Realm, reader_instance: *runtime.Instance, stream_instance: *runtime.Instance) !void {
    const stream = streamSlots(stream_instance);
    // Step 1: A locked stream is a TypeError.
    if (isLocked(stream)) return error.TypeError;
    // Steps 2-3
    try readerGenericInitialize(realm, reader_instance, stream_instance);
}

// ============================================================================
// Controller internal methods, dispatched on the controller class
// (§ 4.6.4 / § 4.7.4 [[CancelSteps]], [[PullSteps]], [[ReleaseSteps]])
// ============================================================================

fn cancelSteps(realm: Realm, controller: *runtime.Instance, reason: Value) js.Error!Value {
    if (defaultControllerOf(controller)) |c| {
        // § 4.6.4 steps 1-4
        defaultResetQueue(c);
        const result = blk: {
            const s = c.source orelse break :blk realm.promiseResolvedWithUndefined();
            break :blk s.vtable.cancel(s.ctx, realm, controller, reason);
        };
        defaultClearAlgorithms(c);
        return result;
    }
    const c = byteControllerOf(controller).?;
    // § 4.7.4 steps 1-5
    byteClearPendingPullIntos(c);
    byteResetQueue(c);
    const result = blk: {
        const s = c.source orelse break :blk realm.promiseResolvedWithUndefined();
        break :blk s.vtable.cancel(s.ctx, realm, controller, reason);
    };
    byteClearAlgorithms(c);
    return result;
}

fn pullSteps(realm: Realm, controller: *runtime.Instance, request: ReadRequest) void {
    if (defaultControllerOf(controller)) |c| return defaultPullSteps(realm, controller, c, request);
    bytePullSteps(realm, controller, byteControllerOf(controller).?, request);
}

fn releaseSteps(controller: *runtime.Instance) void {
    // § 4.6.4 [[ReleaseSteps]]: return.
    const c = byteControllerOf(controller) orelse return;
    // § 4.7.4 [[ReleaseSteps]]: keep only the first pending pull-into, detached
    // from any reader.
    if (c.pending_pull_intos.items.len == 0) return;
    c.pending_pull_intos.items[0].reader_type = .none;
    for (c.pending_pull_intos.items[1..]) |p| p.buffer.release();
    c.pending_pull_intos.shrinkRetainingCapacity(1);
}

/// § 4.6.4 [[PullSteps]](readRequest)
fn defaultPullSteps(realm: Realm, controller_instance: *runtime.Instance, c: *DefaultController, request: ReadRequest) void {
    const stream_instance = c.stream;
    // Step 2: take a queued chunk if there is one.
    if (c.queue.items.len > 0) {
        // 2.1 Let chunk be ! DequeueValue(this). Out of [[queue]] the chunk
        // stays traced from the controller, on this frame (`Dequeued`),
        // until its chunk steps have it: the pull below runs script.
        const item = c.queue.orderedRemove(0);
        var dequeued: Dequeued = .{ .value = item.value, .next = c.dequeued };
        c.dequeued = &dequeued;
        defer {
            c.dequeued = dequeued.next;
            dequeued.value.release();
        }
        c.queue_total_size -= item.size;
        if (c.queue_total_size < 0) c.queue_total_size = 0;
        // 2.2-2.3: close once drained after a close request, else pull.
        if (c.close_requested and c.queue.items.len == 0) {
            defaultClearAlgorithms(c);
            close(realm, stream_instance);
        } else {
            defaultCallPullIfNeeded(realm, controller_instance);
        }
        // 2.4 Perform readRequest's chunk steps, given chunk.
        request.vtable.chunk(request.ctx, realm, dequeued.value.get());
        return;
    }
    // Step 3: otherwise wait for one.
    addReadRequest(streamSlots(stream_instance), request);
    defaultCallPullIfNeeded(realm, controller_instance);
}

// ============================================================================
// § 4.9.4 Default controllers
// ============================================================================

pub fn newDefaultController(ctx: runtime.Context, stream_instance: *runtime.Instance, source: Source, hwm: f64, size: sw.SizeAlgorithm) !*runtime.Instance {
    const instance = try interfaces.ReadableStreamDefaultController.init(ctx.allocator, ctx);
    errdefer runtime.Instance.deinit(instance);
    const slots = try ctx.allocator.create(DefaultController);
    slots.* = .{ .allocator = ctx.allocator, .instance = instance, .stream = stream_instance, .source = source, .size_algorithm = size, .strategy_hwm = hwm };
    instance.getState(interfaces.ReadableStreamDefaultController.State).own._internal = slots;
    return instance;
}

/// ReadableStreamDefaultControllerCallPullIfNeeded(controller)
fn defaultCallPullIfNeeded(realm: Realm, controller_instance: *runtime.Instance) void {
    const c = defaultControllerOf(controller_instance).?;
    // Steps 1-2
    if (!defaultShouldCallPull(c)) return;
    // Step 3: a pull in progress runs again when it finishes.
    if (c.pulling) {
        c.pull_again = true;
        return;
    }
    // Step 5: Set controller.[[pulling]] to true.
    c.pulling = true;
    // Step 6: Let pullPromise be the result of performing the pull algorithm.
    const pull_promise = blk: {
        const s = c.source orelse break :blk realm.promiseResolvedWithUndefined();
        break :blk s.vtable.pull(s.ctx, realm, controller_instance);
    } catch return;
    defer js.dispose(pull_promise);
    // Steps 7-8, holding the controller until the pull's promise settles:
    // script's pull() may hand back a promise only a timer reaches.
    realm.reactHolding(pull_promise, controller_instance, &c.pull_reaction, onDefaultPullFulfilled, onDefaultPullRejected) catch {};
}

fn onDefaultPullFulfilled(controller_instance: *runtime.Instance, _: Value) void {
    const c = defaultControllerOf(controller_instance) orelse return;
    const realm = Realm.of(controller_instance) catch return;
    // 7.1 Set controller.[[pulling]] to false.
    c.pulling = false;
    // 7.2 Pull again if asked to meanwhile.
    if (c.pull_again) {
        c.pull_again = false;
        defaultCallPullIfNeeded(realm, controller_instance);
    }
}

fn onDefaultPullRejected(controller_instance: *runtime.Instance, e: Value) void {
    const realm = Realm.of(controller_instance) catch return;
    // 8.1 Perform ! ReadableStreamDefaultControllerError(controller, e).
    defaultControllerError(realm, controller_instance, e);
}

/// ReadableStreamDefaultControllerShouldCallPull(controller)
fn defaultShouldCallPull(c: *DefaultController) bool {
    const stream = streamSlots(c.stream);
    // Step 2
    if (!defaultCanCloseOrEnqueue(c)) return false;
    // Step 3
    if (!c.started) return false;
    // Step 4: a reader waiting for a chunk.
    if (isLocked(stream) and hasDefaultReader(stream) and getNumReadRequests(stream) > 0) return true;
    // Steps 5-8: room in the queue.
    return (defaultGetDesiredSize(c) orelse 0) > 0;
}

/// ReadableStreamDefaultControllerClearAlgorithms(controller)
fn defaultClearAlgorithms(c: *DefaultController) void {
    // A pending pull reaction keeps the controller no longer.
    js.ReactionHold.giveEarly(&c.pull_reaction);
    // Steps 1-2: drop the pull and cancel algorithms.
    if (c.source) |s| s.vtable.deinit(s.ctx, c.allocator);
    c.source = null;
    // Step 3: drop the size algorithm.
    c.size_algorithm.clear(c.instance);
}

/// ReadableStreamDefaultControllerClose(controller)
pub fn defaultControllerClose(realm: Realm, controller_instance: *runtime.Instance) void {
    const c = defaultControllerOf(controller_instance).?;
    // Step 1
    if (!defaultCanCloseOrEnqueue(c)) return;
    // Step 3: Set controller.[[closeRequested]] to true.
    c.close_requested = true;
    // Step 4: close now when nothing is queued.
    if (c.queue.items.len == 0) {
        defaultClearAlgorithms(c);
        close(realm, c.stream);
    }
}

/// ReadableStreamDefaultControllerEnqueue(controller, chunk), throwing its
/// abrupt completion into script (error.ExceptionPending): for the IDL method.
pub fn defaultControllerEnqueue(realm: Realm, controller_instance: *runtime.Instance, chunk: Value) js.Error!void {
    if (try defaultControllerEnqueueCompletion(realm, controller_instance, chunk)) |e| {
        defer js.dispose(e);
        return realm.throwValue(e);
    }
}

/// ReadableStreamDefaultControllerEnqueue(controller, chunk), returning its
/// abrupt completion's value (owned), or null. A throwing size algorithm, or
/// a size EnqueueValueWithSize refuses, errors the stream first.
pub fn defaultControllerEnqueueCompletion(realm: Realm, controller_instance: *runtime.Instance, chunk: Value) js.Error!?Value {
    const c = defaultControllerOf(controller_instance).?;
    // Step 1
    if (!defaultCanCloseOrEnqueue(c)) return null;
    const stream = streamSlots(c.stream);
    // Step 3: a waiting reader takes the chunk directly.
    if (isLocked(stream) and hasDefaultReader(stream) and getNumReadRequests(stream) > 0) {
        fulfillReadRequest(realm, stream, chunk, false);
    } else {
        // 4.1 Let result be the size algorithm's completion for chunk.
        const size_fn = c.size_algorithm.function(realm, controller_instance);
        defer if (size_fn) |f| js.dispose(f);
        const chunk_size: f64 = if (size_fn) |f| blk: {
            const cb = realm.callbackOf(f);
            const returned = callbacks.call.QueuingStrategySize.invoke(realm.ctx, &cb, .undefined, .{ .chunk = chunk.value }, .rethrow, realm.ctx.allocator) catch |err|
                return js.fromEngineError(err);
            switch (returned) {
                .normal => |held| {
                    defer held.release(realm.ctx.allocator);
                    break :blk held.value;
                },
                // 4.2 An abrupt completion (from the call or from WebIDL 3.12
                // step 13's ToNumber conversion inside the callback's realm)
                // errors the controller and is returned.
                .throw => |e| {
                    const thrown = realm.adoptOwned(e);
                    defaultControllerError(realm, controller_instance, thrown);
                    return thrown;
                },
            }
        } else 1;
        // 4.4 EnqueueValueWithSize: a size that is not a finite
        // non-negative number is a RangeError.
        if (std.math.isNan(chunk_size) or chunk_size < 0 or std.math.isInf(chunk_size)) {
            const e = try realm.rangeError("The chunk size must be a finite, non-negative number");
            // 4.5 Error the controller and return the completion.
            defaultControllerError(realm, controller_instance, e);
            return e;
        }
        // EnqueueValueWithSize step 4: the chunk, traced from the
        // controller from here on (js.ListValue).
        const value = try js.ListValue.keep(controller_instance, chunk);
        c.queue.append(c.allocator, .{ .value = value, .size = chunk_size }) catch {
            value.release();
            return error.OutOfMemory;
        };
        c.queue_total_size += chunk_size;
    }
    // Step 5: Perform ! ReadableStreamDefaultControllerCallPullIfNeeded(controller).
    defaultCallPullIfNeeded(realm, controller_instance);
    return null;
}

/// ReadableStreamDefaultControllerError(controller, e)
pub fn defaultControllerError(realm: Realm, controller_instance: *runtime.Instance, e: Value) void {
    const c = defaultControllerOf(controller_instance).?;
    // Step 2: only a readable stream.
    if (streamSlots(c.stream).state != .readable) return;
    // Steps 3-5
    defaultResetQueue(c);
    defaultClearAlgorithms(c);
    errorStream(realm, c.stream, e);
}

/// ReadableStreamDefaultControllerGetDesiredSize(controller)
pub fn defaultGetDesiredSize(c: *const DefaultController) ?f64 {
    return switch (streamSlots(c.stream).state) {
        .errored => null,
        .closed => 0,
        .readable => c.strategy_hwm - c.queue_total_size,
    };
}

/// ReadableStreamDefaultControllerHasBackpressure(controller)
pub fn defaultHasBackpressure(c: *DefaultController) bool {
    return !defaultShouldCallPull(c);
}

/// ReadableStreamDefaultControllerCanCloseOrEnqueue(controller)
pub fn defaultCanCloseOrEnqueue(c: *const DefaultController) bool {
    return !c.close_requested and streamSlots(c.stream).state == .readable;
}

/// SetUpReadableStreamDefaultController(stream, controller, ...). The
/// algorithms and strategy are already in the controller's slots.
pub fn setUpDefaultController(realm: Realm, stream_instance: *runtime.Instance, controller_instance: *runtime.Instance) js.Error!void {
    const stream = streamSlots(stream_instance);
    const c = defaultControllerOf(controller_instance).?;
    // Steps 2-7: queue empty, flags false; strategy and algorithms in place.
    defaultResetQueue(c);
    // Step 8: Set stream.[[controller]] to controller - the two keep each
    // other (Blink: ReadableStream::Trace visits readable_stream_controller_,
    // the controller its stream). The controller's wrapper, made here, is
    // what start() receives.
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
    try c.size_algorithm.trace(controller_instance);
    // Step 9: Let startResult be the result of performing startAlgorithm.
    const s = c.source.?;
    const start_value = switch (try s.vtable.start(s.ctx, realm, controller_instance)) {
        .normal => |v| v,
        .thrown => |e| {
            defer js.dispose(e);
            return realm.throwValue(e);
        },
    };
    defer js.dispose(start_value);
    // The controller takes the other algorithms over once start has run
    // (start may have cleared them: c.source is null then).
    try takeAlgorithms(c.source, controller_instance);
    // Step 10: Let startPromise be a promise resolved with startResult.
    const start_promise = try realm.promiseResolvedWith(start_value);
    defer js.dispose(start_promise);
    // Steps 11-12, holding the controller until start's promise settles.
    try realm.reactHolding(start_promise, controller_instance, null, onDefaultStartFulfilled, onDefaultStartRejected);
}

/// The controller takes `source`'s algorithms over (Source.attach).
fn takeAlgorithms(source: ?Source, controller_instance: *runtime.Instance) error{OutOfMemory}!void {
    const s = source orelse return;
    if (s.vtable.attach) |attach| try attach(s.ctx, controller_instance);
}

fn onDefaultStartFulfilled(controller_instance: *runtime.Instance, _: Value) void {
    const c = defaultControllerOf(controller_instance) orelse return;
    const realm = Realm.of(controller_instance) catch return;
    // 11.1 Set controller.[[started]] to true.
    c.started = true;
    // 11.4 Perform ! ReadableStreamDefaultControllerCallPullIfNeeded(controller).
    defaultCallPullIfNeeded(realm, controller_instance);
}

fn onDefaultStartRejected(controller_instance: *runtime.Instance, r: Value) void {
    const realm = Realm.of(controller_instance) catch return;
    // 12.1 Perform ! ReadableStreamDefaultControllerError(controller, r).
    defaultControllerError(realm, controller_instance, r);
}

// ============================================================================
// § 4.9.5 Byte stream controllers
// ============================================================================

pub fn newByteController(ctx: runtime.Context, stream_instance: *runtime.Instance, source: Source, hwm: f64, auto_allocate_chunk_size: ?u64) !*runtime.Instance {
    const instance = try interfaces.ReadableByteStreamController.init(ctx.allocator, ctx);
    errdefer runtime.Instance.deinit(instance);
    const slots = try ctx.allocator.create(ByteController);
    slots.* = .{
        .allocator = ctx.allocator,
        .instance = instance,
        .stream = stream_instance,
        .source = source,
        .strategy_hwm = hwm,
        .auto_allocate_chunk_size = auto_allocate_chunk_size,
    };
    instance.getState(interfaces.ReadableByteStreamController.State).own._internal = slots;
    return instance;
}

/// SetUpReadableByteStreamController(stream, controller, ...). The
/// algorithms, strategy and autoAllocateChunkSize are already in place.
pub fn setUpByteController(realm: Realm, stream_instance: *runtime.Instance, controller_instance: *runtime.Instance) js.Error!void {
    const stream = streamSlots(stream_instance);
    const c = byteControllerOf(controller_instance).?;
    // Steps 3-12: flags false, no BYOB request, empty queue and pull-intos.
    byteResetQueue(c);
    // Step 13: Set stream.[[controller]] to controller; the two keep each
    // other.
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
    // Step 14: Let startResult be the result of performing startAlgorithm.
    const s = c.source.?;
    const start_value = switch (try s.vtable.start(s.ctx, realm, controller_instance)) {
        .normal => |v| v,
        .thrown => |e| {
            defer js.dispose(e);
            return realm.throwValue(e);
        },
    };
    defer js.dispose(start_value);
    // The controller takes the other algorithms over once start has run.
    try takeAlgorithms(c.source, controller_instance);
    // Step 15: Let startPromise be a promise resolved with startResult.
    const start_promise = try realm.promiseResolvedWith(start_value);
    defer js.dispose(start_promise);
    // Steps 16-17, holding the controller until start's promise settles.
    try realm.reactHolding(start_promise, controller_instance, null, onByteStartFulfilled, onByteStartRejected);
}

fn onByteStartFulfilled(controller_instance: *runtime.Instance, _: Value) void {
    const c = byteControllerOf(controller_instance) orelse return;
    const realm = Realm.of(controller_instance) catch return;
    // 16.1 Set controller.[[started]] to true.
    c.started = true;
    // 16.4 Perform ! ReadableByteStreamControllerCallPullIfNeeded(controller).
    byteCallPullIfNeeded(realm, controller_instance);
}

fn onByteStartRejected(controller_instance: *runtime.Instance, r: Value) void {
    const realm = Realm.of(controller_instance) catch return;
    // 17.1 Perform ! ReadableByteStreamControllerError(controller, r).
    byteControllerError(realm, controller_instance, r);
}

/// ReadableByteStreamControllerCallPullIfNeeded(controller)
fn byteCallPullIfNeeded(realm: Realm, controller_instance: *runtime.Instance) void {
    const c = byteControllerOf(controller_instance).?;
    // Steps 1-2
    if (!byteShouldCallPull(c)) return;
    // Step 3
    if (c.pulling) {
        c.pull_again = true;
        return;
    }
    // Step 5
    c.pulling = true;
    // Step 6
    const pull_promise = blk: {
        const s = c.source orelse break :blk realm.promiseResolvedWithUndefined();
        break :blk s.vtable.pull(s.ctx, realm, controller_instance);
    } catch return;
    defer js.dispose(pull_promise);
    // Steps 7-8, holding the controller until the pull's promise settles.
    realm.reactHolding(pull_promise, controller_instance, &c.pull_reaction, onBytePullFulfilled, onBytePullRejected) catch {};
}

fn onBytePullFulfilled(controller_instance: *runtime.Instance, _: Value) void {
    const c = byteControllerOf(controller_instance) orelse return;
    const realm = Realm.of(controller_instance) catch return;
    // 7.1-7.2
    c.pulling = false;
    if (c.pull_again) {
        c.pull_again = false;
        byteCallPullIfNeeded(realm, controller_instance);
    }
}

fn onBytePullRejected(controller_instance: *runtime.Instance, e: Value) void {
    const realm = Realm.of(controller_instance) catch return;
    // 8.1
    byteControllerError(realm, controller_instance, e);
}

/// ReadableByteStreamControllerClearAlgorithms(controller)
fn byteClearAlgorithms(c: *ByteController) void {
    // A pending pull reaction keeps the controller no longer.
    js.ReactionHold.giveEarly(&c.pull_reaction);
    if (c.source) |s| s.vtable.deinit(s.ctx, c.allocator);
    c.source = null;
}

/// ReadableByteStreamControllerClearPendingPullIntos(controller)
fn byteClearPendingPullIntos(c: *ByteController) void {
    // Step 1
    byteInvalidateByobRequest(c);
    // Step 2
    for (c.pending_pull_intos.items) |p| p.buffer.release();
    c.pending_pull_intos.clearRetainingCapacity();
}

/// ReadableByteStreamControllerClose(controller). A misaligned pending
/// read errors the stream and is thrown (error.ExceptionPending).
pub fn byteControllerClose(realm: Realm, controller_instance: *runtime.Instance) js.Error!void {
    const c = byteControllerOf(controller_instance).?;
    const stream = streamSlots(c.stream);
    // Step 2
    if (c.close_requested or stream.state != .readable) return;
    // Step 3: queued bytes close once drained.
    if (c.queue_total_size > 0) {
        c.close_requested = true;
        return;
    }
    // Step 4: a partially filled element cannot be completed.
    if (c.pending_pull_intos.items.len > 0) {
        const first = c.pending_pull_intos.items[0];
        if (first.bytes_filled % first.element_size != 0) {
            const e = try realm.typeError("Insufficient bytes to fill elements in the given buffer");
            defer js.dispose(e);
            byteControllerError(realm, controller_instance, e);
            return realm.throwValue(e);
        }
    }
    // Steps 5-6
    byteClearAlgorithms(c);
    close(realm, c.stream);
}

/// ReadableByteStreamControllerCommitPullIntoDescriptor(stream, pullIntoDescriptor).
/// Consumes the descriptor's buffer.
fn byteCommitPullIntoDescriptor(realm: Realm, stream: *Stream, descriptor: PullInto) void {
    // Steps 1-4: done when the stream is closed.
    const done = stream.state == .closed;
    // Step 5
    const filled_view = byteConvertPullIntoDescriptor(descriptor) orelse return;
    defer js.dispose(filled_view);
    // Steps 6-7
    switch (descriptor.reader_type) {
        .default => fulfillReadRequest(realm, stream, filled_view, done),
        .byob => fulfillReadIntoRequest(realm, stream, filled_view, done),
        .none => {},
    }
}

/// ReadableByteStreamControllerConvertPullIntoDescriptor(pullIntoDescriptor).
/// Consumes the descriptor's buffer; returns an owned view.
fn byteConvertPullIntoDescriptor(descriptor: PullInto) ?Value {
    defer descriptor.buffer.release();
    // Step 5: Let buffer be ! TransferArrayBuffer(pullIntoDescriptor's buffer).
    const buffer = js.transferBuffer(descriptor.buffer.get()) orelse return null;
    defer js.dispose(buffer);
    // Step 6: Construct(view constructor, « buffer, byte offset, bytesFilled ÷ elementSize »).
    return js.newView(descriptor.view_kind, buffer, descriptor.byte_offset, descriptor.bytes_filled / descriptor.element_size) catch null;
}

/// ReadableByteStreamControllerEnqueue(controller, chunk). `chunk` is
/// borrowed. A failed transfer is thrown (error.ExceptionPending).
pub fn byteControllerEnqueue(realm: Realm, controller_instance: *runtime.Instance, chunk: Value) js.Error!void {
    const c = byteControllerOf(controller_instance).?;
    const stream = streamSlots(c.stream);
    // Step 2
    if (c.close_requested or stream.state != .readable) return;
    // Steps 3-5
    const info = js.describeView(chunk) orelse return throwTypeError(realm, "chunk is not an ArrayBufferView");
    const buffer = try js.viewBuffer(chunk);
    defer js.dispose(buffer);
    // Step 6: a detached buffer is a TypeError.
    if (js.isDetachedBuffer(buffer)) return throwTypeError(realm, "chunk's buffer is detached");
    // Step 7: Let transferredBuffer be ? TransferArrayBuffer(buffer).
    const transferred = js.transferBuffer(buffer) orelse return throwTypeError(realm, "chunk's buffer cannot be transferred");
    var transferred_owned = true;
    defer if (transferred_owned) js.dispose(transferred);
    // Step 8: the first pending pull-into gives up its buffer.
    if (c.pending_pull_intos.items.len > 0) {
        const first = &c.pending_pull_intos.items[0];
        // 8.2
        if (js.isDetachedBuffer(first.buffer.get())) return throwTypeError(realm, "The BYOB request's buffer has been detached");
        // 8.3
        byteInvalidateByobRequest(c);
        // 8.4
        const moved = js.transferBuffer(first.buffer.get()) orelse return throwTypeError(realm, "The BYOB request's buffer cannot be transferred");
        first.buffer.replace(c.instance, moved);
        // 8.5
        if (first.reader_type == .none) try byteEnqueueDetachedPullIntoToQueue(realm, controller_instance, c);
    }
    if (hasDefaultReader(stream)) {
        // 9.1
        byteProcessReadRequestsUsingQueue(realm, c);
        if (getNumReadRequests(stream) == 0) {
            // 9.2
            byteEnqueueChunkToQueue(c, transferred, info.byte_offset, info.byte_length);
            transferred_owned = false;
        } else {
            // 9.3.2: a default-reader pull-into is superseded by this chunk.
            if (c.pending_pull_intos.items.len > 0) {
                const shifted = byteShiftPendingPullInto(c);
                shifted.buffer.release();
            }
            // 9.3.3-9.3.4
            const view = try js.newView(.uint8, transferred, info.byte_offset, info.byte_length);
            defer js.dispose(view);
            fulfillReadRequest(realm, stream, view, false);
        }
    } else if (hasByobReader(stream)) {
        // 10.1
        byteEnqueueChunkToQueue(c, transferred, info.byte_offset, info.byte_length);
        transferred_owned = false;
        // 10.2-10.3
        var filled = byteProcessPullIntoDescriptorsUsingQueue(c);
        defer filled.deinit(c.allocator);
        for (filled.items) |d| byteCommitPullIntoDescriptor(realm, stream, d);
    } else {
        // 11.2
        byteEnqueueChunkToQueue(c, transferred, info.byte_offset, info.byte_length);
        transferred_owned = false;
    }
    // Step 12
    byteCallPullIfNeeded(realm, controller_instance);
}

/// ReadableByteStreamControllerEnqueueChunkToQueue(controller, buffer, byteOffset, byteLength).
/// Takes ownership of `buffer`.
fn byteEnqueueChunkToQueue(c: *ByteController, buffer: Value, byte_offset: usize, byte_length: usize) void {
    c.appendEntry(.{ .buffer = .{ .strong = buffer }, .byte_offset = byte_offset, .byte_length = byte_length }) catch {
        js.dispose(buffer);
        return;
    };
    c.queue_total_size += byte_length;
}

/// ReadableByteStreamControllerEnqueueClonedChunkToQueue(controller, buffer, byteOffset, byteLength)
fn byteEnqueueClonedChunkToQueue(realm: Realm, controller_instance: *runtime.Instance, c: *ByteController, buffer: Value, byte_offset: usize, byte_length: usize) js.Error!void {
    // Step 1: Let cloneResult be CloneArrayBuffer(buffer, byteOffset, byteLength, %ArrayBuffer%).
    const clone_buffer = js.allocateBufferIn(realm, byte_length) orelse {
        const e = try realm.rangeError("Array buffer allocation failed");
        defer js.dispose(e);
        // Step 2: error the controller and return the completion.
        byteControllerError(realm, controller_instance, e);
        return realm.throwValue(e);
    };
    if (js.bufferBytes(buffer)) |src| {
        if (js.bufferBytes(clone_buffer)) |dst| {
            if (byte_offset + byte_length <= src.len) @memcpy(dst[0..byte_length], src[byte_offset..][0..byte_length]);
        }
    }
    // Step 3
    byteEnqueueChunkToQueue(c, clone_buffer, 0, byte_length);
}

/// ReadableByteStreamControllerEnqueueDetachedPullIntoToQueue(controller, pullIntoDescriptor)
fn byteEnqueueDetachedPullIntoToQueue(realm: Realm, controller_instance: *runtime.Instance, c: *ByteController) js.Error!void {
    const first = c.pending_pull_intos.items[0];
    // Step 2
    if (first.bytes_filled > 0) try byteEnqueueClonedChunkToQueue(realm, controller_instance, c, first.buffer.get(), first.byte_offset, first.bytes_filled);
    // Step 3
    const shifted = byteShiftPendingPullInto(c);
    shifted.buffer.release();
}

/// ReadableByteStreamControllerError(controller, e)
pub fn byteControllerError(realm: Realm, controller_instance: *runtime.Instance, e: Value) void {
    const c = byteControllerOf(controller_instance).?;
    // Step 2
    if (streamSlots(c.stream).state != .readable) return;
    // Steps 3-6
    byteClearPendingPullIntos(c);
    byteResetQueue(c);
    byteClearAlgorithms(c);
    errorStream(realm, c.stream, e);
}

/// ReadableByteStreamControllerFillHeadPullIntoDescriptor(controller, size, pullIntoDescriptor)
fn byteFillHeadPullIntoDescriptor(descriptor: *PullInto, size: usize) void {
    descriptor.bytes_filled += size;
}

/// ReadableByteStreamControllerFillPullIntoDescriptorFromQueue(controller, pullIntoDescriptor)
fn byteFillPullIntoDescriptorFromQueue(c: *ByteController, descriptor: *PullInto) bool {
    // Steps 1-2
    const max_bytes_to_copy = @min(c.queue_total_size, descriptor.byte_length - descriptor.bytes_filled);
    const max_bytes_filled = descriptor.bytes_filled + max_bytes_to_copy;
    // Steps 3-4
    var total_remaining = max_bytes_to_copy;
    var ready = false;
    // Steps 7-9: only whole elements, and at least the minimum fill.
    const remainder = max_bytes_filled % descriptor.element_size;
    const max_aligned = max_bytes_filled - remainder;
    if (max_aligned >= descriptor.minimum_fill) {
        total_remaining = max_aligned - descriptor.bytes_filled;
        ready = true;
    }
    const dest = js.bufferBytes(descriptor.buffer.get()) orelse return ready;
    // Step 11
    while (total_remaining > 0 and c.queue.items.len > 0) {
        const head = &c.queue.items[0];
        const bytes_to_copy = @min(total_remaining, head.byte_length);
        const dest_start = descriptor.byte_offset + descriptor.bytes_filled;
        // 11.7-11.8: CanCopyDataBlockBytes, then CopyDataBlockBytes.
        if (js.bufferBytes(head.buffer.get())) |src| {
            if (dest_start + bytes_to_copy <= dest.len and head.byte_offset + bytes_to_copy <= src.len) {
                @memcpy(dest[dest_start..][0..bytes_to_copy], src[head.byte_offset..][0..bytes_to_copy]);
            }
        }
        // 11.9-11.10
        if (head.byte_length == bytes_to_copy) {
            const entry = c.shiftEntry();
            entry.buffer.release();
        } else {
            head.byte_offset += bytes_to_copy;
            head.byte_length -= bytes_to_copy;
        }
        // 11.11-11.13
        c.queue_total_size -= bytes_to_copy;
        byteFillHeadPullIntoDescriptor(descriptor, bytes_to_copy);
        total_remaining -= bytes_to_copy;
    }
    // Step 13
    return ready;
}

/// ReadableByteStreamControllerFillReadRequestFromQueue(controller, readRequest)
fn byteFillReadRequestFromQueue(realm: Realm, c: *ByteController, request: ReadRequest) void {
    // Steps 2-4
    const entry = c.shiftEntry();
    defer entry.buffer.release();
    c.queue_total_size -= entry.byte_length;
    // Step 5
    byteHandleQueueDrain(realm, c);
    // Steps 6-7
    const view = js.newView(.uint8, entry.buffer.get(), entry.byte_offset, entry.byte_length) catch return request.vtable.drop(request.ctx);
    defer js.dispose(view);
    request.vtable.chunk(request.ctx, realm, view);
}

/// ReadableByteStreamControllerGetBYOBRequest(controller)
pub fn byteGetByobRequest(realm: Realm, controller_instance: *runtime.Instance) ?*runtime.Instance {
    // The request's wrapper is made by its edge from the controller, in its
    // relevant realm.
    _ = realm;
    const c = byteControllerOf(controller_instance).?;
    // Step 1
    if (c.byob_request == null and c.pending_pull_intos.items.len > 0) {
        const first = c.pending_pull_intos.items[0];
        // 1.2 Construct(%Uint8Array%, « buffer, byteOffset + bytesFilled, byteLength − bytesFilled »)
        const view = js.newView(.uint8, first.buffer.get(), first.byte_offset + first.bytes_filled, first.byte_length - first.bytes_filled) catch return null;
        defer js.dispose(view);
        // 1.3-1.6
        const request = interfaces.ReadableStreamBYOBRequest.init(c.allocator, controller_instance.ctx) catch return null;
        const slots = c.allocator.create(ByobRequest) catch {
            runtime.Instance.deinit(request);
            return null;
        };
        slots.* = .{ .allocator = c.allocator, .instance = request, .controller = controller_instance };
        request.getState(interfaces.ReadableStreamBYOBRequest.State).own._internal = slots;
        // The controller and its request keep each other until it is
        // invalidated; the edge makes the request's wrapper, the cache's -
        // one the engine could not cache is nobody's, and freed here.
        const request_generation = runtime.SlabAllocator.generationOf(request);
        js.traceBoth(controller_instance, js.slot.byob_request, request, js.slot.controller) catch {
            request.releaseIfUnwrapped(request_generation);
            return null;
        };
        // Its view, traced from the request's wrapper (just made). A view
        // that could not be kept leaves no request: its edges end, and its
        // wrapper, nobody's then, goes with the next collection.
        js.keepTracedChecked(request, js.slot.view, view) catch {
            js.forgetBoth(controller_instance, js.slot.byob_request, request, js.slot.controller);
            return null;
        };
        slots.has_view = true;
        c.byob_request = request;
    }
    // Step 2
    return c.byob_request;
}

/// ReadableByteStreamControllerGetDesiredSize(controller)
pub fn byteGetDesiredSize(c: *const ByteController) ?f64 {
    return switch (streamSlots(c.stream).state) {
        .errored => null,
        .closed => 0,
        .readable => c.strategy_hwm - @as(f64, @floatFromInt(c.queue_total_size)),
    };
}

/// ReadableByteStreamControllerHandleQueueDrain(controller)
fn byteHandleQueueDrain(realm: Realm, c: *ByteController) void {
    // Step 2: drained after a close request: close.
    if (c.queue_total_size == 0 and c.close_requested) {
        byteClearAlgorithms(c);
        close(realm, c.stream);
    } else {
        // Step 3
        const controller_instance = streamSlots(c.stream).controller.?;
        byteCallPullIfNeeded(realm, controller_instance);
    }
}

/// ReadableByteStreamControllerInvalidateBYOBRequest(controller)
fn byteInvalidateByobRequest(c: *ByteController) void {
    const request_instance = c.byob_request orelse return;
    if (byobRequestOf(request_instance)) |request| {
        // Steps 2-3
        request.controller = null;
        if (request.has_view) js.forgetTraced(request.instance, js.slot.view);
        request.has_view = false;
    }
    // Step 4 - and neither keeps the other any more.
    c.byob_request = null;
    js.forgetBoth(c.instance, js.slot.byob_request, request_instance, js.slot.controller);
}

/// ReadableByteStreamControllerProcessPullIntoDescriptorsUsingQueue(controller).
/// The returned descriptors are shifted off the queue and owned by the caller.
fn byteProcessPullIntoDescriptorsUsingQueue(c: *ByteController) std.ArrayList(PullInto) {
    var filled: std.ArrayList(PullInto) = .empty;
    // Step 3
    while (c.pending_pull_intos.items.len > 0) {
        if (c.queue_total_size == 0) break;
        const descriptor = &c.pending_pull_intos.items[0];
        if (byteFillPullIntoDescriptorFromQueue(c, descriptor)) {
            const shifted = byteShiftPendingPullInto(c);
            filled.append(c.allocator, shifted) catch shifted.buffer.release();
        }
    }
    return filled;
}

/// ReadableByteStreamControllerProcessReadRequestsUsingQueue(controller)
fn byteProcessReadRequestsUsingQueue(realm: Realm, c: *ByteController) void {
    const stream = streamSlots(c.stream);
    const reader = readerSlots(stream.reader.?);
    // Step 3
    while (reader.read_requests.items.len > 0) {
        if (c.queue_total_size == 0) return;
        const request = reader.read_requests.orderedRemove(0);
        request.holdStrongly();
        byteFillReadRequestFromQueue(realm, c, request);
    }
}

/// ReadableByteStreamControllerPullInto(controller, view, min, readIntoRequest).
/// `view` is borrowed.
fn bytePullInto(realm: Realm, controller_instance: *runtime.Instance, view: Value, min: u64, request: ReadIntoRequest) void {
    const c = byteControllerOf(controller_instance).?;
    const stream = streamSlots(c.stream);
    // Steps 2-4: element size and constructor from the view's kind.
    const info = js.describeView(view) orelse {
        const e = realm.typeError("view is not an ArrayBufferView") catch return request.vtable.drop(request.ctx);
        defer js.dispose(e);
        return request.vtable.err(request.ctx, realm, e);
    };
    const element_size = info.kind.elementSize();
    // Step 5: Let minimumFill be min × elementSize.
    const minimum_fill: usize = @as(usize, @intCast(min)) * element_size;
    // Steps 10-12: Let bufferResult be TransferArrayBuffer(view.[[ViewedArrayBuffer]]).
    const view_buffer = js.viewBuffer(view) catch return request.vtable.drop(request.ctx);
    defer js.dispose(view_buffer);
    const buffer = js.transferBuffer(view_buffer) orelse {
        // Step 11: an abrupt completion goes to the error steps.
        const e = realm.typeError("The view's buffer cannot be transferred") catch return request.vtable.drop(request.ctx);
        defer js.dispose(e);
        return request.vtable.err(request.ctx, realm, e);
    };
    // Step 13
    var descriptor = PullInto{
        .buffer = .{ .strong = buffer },
        .buffer_byte_length = info.buffer_byte_length,
        .byte_offset = info.byte_offset,
        .byte_length = info.byte_length,
        .bytes_filled = 0,
        .minimum_fill = minimum_fill,
        .element_size = element_size,
        .view_kind = info.kind,
        .reader_type = .byob,
    };
    // Step 14: behind other pending reads.
    if (c.pending_pull_intos.items.len > 0) {
        c.appendPullInto(descriptor) catch {
            descriptor.buffer.release();
            return request.vtable.drop(request.ctx);
        };
        addReadIntoRequest(stream, request);
        return;
    }
    // Step 15: closed: an empty view of the same kind, as a close.
    if (stream.state == .closed) {
        defer js.dispose(buffer);
        const empty = js.newView(info.kind, buffer, info.byte_offset, 0) catch return request.vtable.drop(request.ctx);
        defer js.dispose(empty);
        return request.vtable.close(request.ctx, realm, empty);
    }
    // Step 16: fill from queued bytes.
    if (c.queue_total_size > 0) {
        if (byteFillPullIntoDescriptorFromQueue(c, &descriptor)) {
            // 16.1
            const filled_view = byteConvertPullIntoDescriptor(descriptor) orelse return request.vtable.drop(request.ctx);
            defer js.dispose(filled_view);
            byteHandleQueueDrain(realm, c);
            return request.vtable.chunk(request.ctx, realm, filled_view);
        }
        // 16.2: nothing more is coming.
        if (c.close_requested) {
            descriptor.buffer.release();
            const e = realm.typeError("Insufficient bytes to fill elements in the given buffer") catch return request.vtable.drop(request.ctx);
            defer js.dispose(e);
            byteControllerError(realm, controller_instance, e);
            return request.vtable.err(request.ctx, realm, e);
        }
    }
    // Steps 17-19
    c.appendPullInto(descriptor) catch {
        descriptor.buffer.release();
        return request.vtable.drop(request.ctx);
    };
    addReadIntoRequest(stream, request);
    byteCallPullIfNeeded(realm, controller_instance);
}

/// § 4.7.4 [[PullSteps]](readRequest)
fn bytePullSteps(realm: Realm, controller_instance: *runtime.Instance, c: *ByteController, request: ReadRequest) void {
    const stream = streamSlots(c.stream);
    // Step 3: take queued bytes.
    if (c.queue_total_size > 0) return byteFillReadRequestFromQueue(realm, c, request);
    // Step 5: auto-allocate a buffer for the source to fill.
    if (c.auto_allocate_chunk_size) |size| {
        const buffer = js.allocateBufferIn(realm, @intCast(size)) orelse {
            const e = realm.rangeError("Array buffer allocation failed") catch return request.vtable.drop(request.ctx);
            defer js.dispose(e);
            return request.vtable.err(request.ctx, realm, e);
        };
        c.appendPullInto(.{
            .buffer = .{ .strong = buffer },
            .buffer_byte_length = @intCast(size),
            .byte_offset = 0,
            .byte_length = @intCast(size),
            .bytes_filled = 0,
            .minimum_fill = 1,
            .element_size = 1,
            .view_kind = .uint8,
            .reader_type = .default,
        }) catch {
            js.dispose(buffer);
            return request.vtable.drop(request.ctx);
        };
    }
    // Steps 6-7
    addReadRequest(stream, request);
    byteCallPullIfNeeded(realm, controller_instance);
}

/// ReadableByteStreamControllerRespond(controller, bytesWritten). Throws
/// (error.ExceptionPending) per steps 4-5.
pub fn byteRespond(realm: Realm, controller_instance: *runtime.Instance, bytes_written: u64) js.Error!void {
    const c = byteControllerOf(controller_instance).?;
    if (c.pending_pull_intos.items.len == 0) return throwTypeError(realm, "There is no pending read to respond to");
    const first = &c.pending_pull_intos.items[0];
    const state = streamSlots(c.stream).state;
    if (state == .closed) {
        // Step 4
        if (bytes_written != 0) return throwTypeError(realm, "bytesWritten must be 0 when the stream is closed");
    } else {
        // Step 5
        if (bytes_written == 0) return throwTypeError(realm, "bytesWritten must be greater than 0 when the stream is readable");
        if (first.bytes_filled + bytes_written > first.byte_length) {
            const e = try realm.rangeError("bytesWritten out of range");
            defer js.dispose(e);
            return realm.throwValue(e);
        }
    }
    // Step 6: Set firstDescriptor's buffer to ! TransferArrayBuffer(its buffer).
    const moved = js.transferBuffer(first.buffer.get()) orelse return throwTypeError(realm, "The BYOB request's buffer cannot be transferred");
    first.buffer.replace(c.instance, moved);
    // Step 7
    try byteRespondInternal(realm, controller_instance, @intCast(bytes_written));
}

/// ReadableByteStreamControllerRespondInClosedState(controller, firstDescriptor)
fn byteRespondInClosedState(realm: Realm, c: *ByteController) void {
    const stream = streamSlots(c.stream);
    // Step 2: a detached pull-into just goes.
    if (c.pending_pull_intos.items[0].reader_type == .none) {
        const shifted = byteShiftPendingPullInto(c);
        shifted.buffer.release();
    }
    // Step 4: each BYOB read completes, empty.
    if (hasByobReader(stream)) {
        var filled: std.ArrayList(PullInto) = .empty;
        defer filled.deinit(c.allocator);
        while (filled.items.len < getNumReadIntoRequests(stream) and c.pending_pull_intos.items.len > 0) {
            filled.append(c.allocator, byteShiftPendingPullInto(c)) catch break;
        }
        for (filled.items) |d| byteCommitPullIntoDescriptor(realm, stream, d);
    }
}

/// ReadableByteStreamControllerRespondInReadableState(controller, bytesWritten, pullIntoDescriptor)
fn byteRespondInReadableState(realm: Realm, controller_instance: *runtime.Instance, c: *ByteController, bytes_written: usize) js.Error!void {
    const stream = streamSlots(c.stream);
    const descriptor = &c.pending_pull_intos.items[0];
    // Step 2
    byteFillHeadPullIntoDescriptor(descriptor, bytes_written);
    // Step 3: a detached pull-into feeds the queue.
    if (descriptor.reader_type == .none) {
        try byteEnqueueDetachedPullIntoToQueue(realm, controller_instance, c);
        var filled = byteProcessPullIntoDescriptorsUsingQueue(c);
        defer filled.deinit(c.allocator);
        for (filled.items) |d| byteCommitPullIntoDescriptor(realm, stream, d);
        return;
    }
    // Step 4: not yet at the minimum fill: wait for more.
    if (descriptor.bytes_filled < descriptor.minimum_fill) return;
    // Step 5
    var shifted = byteShiftPendingPullInto(c);
    // Steps 6-8: a trailing partial element goes back to the queue.
    const remainder = shifted.bytes_filled % shifted.element_size;
    if (remainder > 0) {
        const end = shifted.byte_offset + shifted.bytes_filled;
        byteEnqueueClonedChunkToQueue(realm, controller_instance, c, shifted.buffer.get(), end - remainder, remainder) catch |err| {
            shifted.buffer.release();
            return err;
        };
    }
    shifted.bytes_filled -= remainder;
    // Step 9
    var filled = byteProcessPullIntoDescriptorsUsingQueue(c);
    defer filled.deinit(c.allocator);
    // Steps 10-11
    byteCommitPullIntoDescriptor(realm, stream, shifted);
    for (filled.items) |d| byteCommitPullIntoDescriptor(realm, stream, d);
}

/// ReadableByteStreamControllerRespondInternal(controller, bytesWritten)
fn byteRespondInternal(realm: Realm, controller_instance: *runtime.Instance, bytes_written: usize) js.Error!void {
    const c = byteControllerOf(controller_instance).?;
    // Step 3
    byteInvalidateByobRequest(c);
    // Steps 4-6
    if (streamSlots(c.stream).state == .closed) {
        byteRespondInClosedState(realm, c);
    } else {
        try byteRespondInReadableState(realm, controller_instance, c, bytes_written);
    }
    // Step 7
    byteCallPullIfNeeded(realm, controller_instance);
}

/// ReadableByteStreamControllerRespondWithNewView(controller, view). `view`
/// is borrowed. Throws (error.ExceptionPending) per steps 5-9.
pub fn byteRespondWithNewView(realm: Realm, controller_instance: *runtime.Instance, view: Value) js.Error!void {
    const c = byteControllerOf(controller_instance).?;
    if (c.pending_pull_intos.items.len == 0) return throwTypeError(realm, "There is no pending read to respond to");
    const info = js.describeView(view) orelse return throwTypeError(realm, "view is not an ArrayBufferView");
    const first = &c.pending_pull_intos.items[0];
    // Steps 5-6
    if (streamSlots(c.stream).state == .closed) {
        if (info.byte_length != 0) return throwTypeError(realm, "The view's length must be 0 when the stream is closed");
    } else {
        if (info.byte_length == 0) return throwTypeError(realm, "The view's length must be greater than 0 when the stream is readable");
    }
    // Steps 7-9
    if (first.byte_offset + first.bytes_filled != info.byte_offset) return throwRange(realm, "The region specified by view does not match byobRequest");
    if (first.buffer_byte_length != info.buffer_byte_length) return throwRange(realm, "The buffer of view has different capacity than byobRequest");
    if (first.bytes_filled + info.byte_length > first.byte_length) return throwRange(realm, "The region specified by view is larger than byobRequest");
    // Steps 10-11: Set firstDescriptor's buffer to ? TransferArrayBuffer(view.[[ViewedArrayBuffer]]).
    const view_buffer = try js.viewBuffer(view);
    defer js.dispose(view_buffer);
    const moved = js.transferBuffer(view_buffer) orelse return throwTypeError(realm, "The view's buffer cannot be transferred");
    first.buffer.replace(c.instance, moved);
    // Step 12
    try byteRespondInternal(realm, controller_instance, info.byte_length);
}

fn throwRange(realm: Realm, message: []const u8) js.Error {
    const e = realm.rangeError(message) catch |err| return err;
    defer js.dispose(e);
    return realm.throwValue(e);
}

/// ReadableByteStreamControllerShiftPendingPullInto(controller)
fn byteShiftPendingPullInto(c: *ByteController) PullInto {
    // Out of the list: its buffer held strongly by the caller (BufferRef).
    var descriptor = c.pending_pull_intos.orderedRemove(0);
    descriptor.buffer.toStrong();
    return descriptor;
}

/// ReadableByteStreamControllerShouldCallPull(controller)
fn byteShouldCallPull(c: *ByteController) bool {
    const stream = streamSlots(c.stream);
    // Steps 2-4
    if (stream.state != .readable or c.close_requested or !c.started) return false;
    // Steps 5-6: a reader waiting.
    if (hasDefaultReader(stream) and getNumReadRequests(stream) > 0) return true;
    if (hasByobReader(stream) and getNumReadIntoRequests(stream) > 0) return true;
    // Steps 7-10
    return (byteGetDesiredSize(c) orelse 0) > 0;
}

// ============================================================================
// Read requests backed by a promise (the public read() methods)
// ============================================================================

/// A read request that settles a promise with a ReadableStreamReadResult.
pub const PromiseReadRequest = struct {
    deferred: Deferred,
    allocator: std.mem.Allocator,

    pub fn create(realm: Realm, allocator: std.mem.Allocator) !*PromiseReadRequest {
        const self = try allocator.create(PromiseReadRequest);
        errdefer allocator.destroy(self);
        self.* = .{ .deferred = try Deferred.init(realm), .allocator = allocator };
        return self;
    }

    /// The read's promise, OWNED, for read() to return: handed out
    /// (Deferred.takePromise), the request only settles it. A read nothing
    /// fulfils - its stream's document destroyed - kept the promise, and
    /// with it the realm, by a strong hold of its own; while it waits only
    /// its capability keeps it now (lane leak2; Blink's
    /// DefaultReaderReadRequest traces its resolver,
    /// readable_stream_default_reader.cc).
    pub fn takePromise(self: *PromiseReadRequest) Value {
        return self.deferred.takePromise();
    }

    fn finish(self: *PromiseReadRequest) void {
        self.deferred.deinit();
        self.allocator.destroy(self);
    }

    fn settle(self: *PromiseReadRequest, realm: Realm, value: Value, done: bool) void {
        if (js.resultObject(realm, value, done, .dictionary)) |result| {
            defer js.dispose(result);
            self.deferred.resolve(realm, result);
        } else |_| {}
        self.finish();
    }

    fn chunk(ctx: *anyopaque, realm: Realm, value: Value) void {
        const self: *PromiseReadRequest = @ptrCast(@alignCast(ctx));
        self.settle(realm, value, false);
    }

    fn closeDefault(ctx: *anyopaque, realm: Realm) void {
        const self: *PromiseReadRequest = @ptrCast(@alignCast(ctx));
        const undef = realm.undefinedValue() catch return self.finish();
        defer js.dispose(undef);
        self.settle(realm, undef, true);
    }

    fn closeByob(ctx: *anyopaque, realm: Realm, value: ?Value) void {
        const self: *PromiseReadRequest = @ptrCast(@alignCast(ctx));
        if (value) |v| return self.settle(realm, v, true);
        const undef = realm.undefinedValue() catch return self.finish();
        defer js.dispose(undef);
        self.settle(realm, undef, true);
    }

    fn err(ctx: *anyopaque, realm: Realm, e: Value) void {
        const self: *PromiseReadRequest = @ptrCast(@alignCast(ctx));
        self.deferred.reject(realm, e);
        self.finish();
    }

    fn drop(ctx: *anyopaque) void {
        const self: *PromiseReadRequest = @ptrCast(@alignCast(ctx));
        self.finish();
    }

    fn keepTraced(ctx: *anyopaque, reader: *runtime.Instance) void {
        const self: *PromiseReadRequest = @ptrCast(@alignCast(ctx));
        self.deferred.keepCapabilityTraced(reader);
    }

    fn trace(ctx: *anyopaque, tracer: *engine.Tracer) void {
        const self: *PromiseReadRequest = @ptrCast(@alignCast(ctx));
        self.deferred.traceCapability(tracer);
    }

    fn holdStrongly(ctx: *anyopaque) void {
        const self: *PromiseReadRequest = @ptrCast(@alignCast(ctx));
        self.deferred.holdCapabilityStrongly();
    }

    const promise_hooks = RequestPromiseHooks{ .keep = keepTraced, .trace = trace, .hold_strongly = holdStrongly };
    const read_vtable = ReadRequest.VTable{ .chunk = chunk, .close = closeDefault, .err = err, .drop = drop, .promise = &promise_hooks };
    const read_into_vtable = ReadIntoRequest.VTable{ .chunk = chunk, .close = closeByob, .err = err, .drop = drop, .promise = &promise_hooks };

    pub fn asReadRequest(self: *PromiseReadRequest) ReadRequest {
        return .{ .ctx = self, .vtable = &read_vtable };
    }

    pub fn asReadIntoRequest(self: *PromiseReadRequest) ReadIntoRequest {
        return .{ .ctx = self, .vtable = &read_into_vtable };
    }
};

// ============================================================================
// ReadableStreamPipeTo (§ 4.9.1)
// ============================================================================

const PipeState = struct {
    allocator: std.mem.Allocator,
    source: *runtime.Instance,
    dest: *runtime.Instance,
    reader: *runtime.Instance,
    writer: *runtime.Instance,
    /// The pipe's own holds on the four (js.Hold), for as long as this
    /// state lives: its steps run from reactions, read requests and
    /// microtasks V8 cannot see into, while script may reach neither stream
    /// (`src.pipeTo(dest)` with both dropped runs to its end). Blink's
    /// PipeToEngine traces the same members from its reactions. A pipe whose
    /// work can never finish - an unread pipeThrough - is held until its realm
    /// ends; collecting it waits for reactions that trace instead of hold
    /// (tmp/plans/streams-lifetime-design.md section 5).
    holds: [4]js.Hold,
    prevent_close: bool,
    prevent_abort: bool,
    prevent_cancel: bool,
    signal: ?*runtime.Instance,
    shutting_down: bool = false,
    /// A write was made. The pipe keeps no write's promise: shutdown's "wait
    /// until every chunk that has been read has been written" reads dest's
    /// last pending write request (`pipeAfterWrites`). Kept here, the last
    /// write's promise was a strong hold that a write a destroyed document
    /// never finishes kept, with its realm (lane leak2).
    wrote: bool = false,
    /// Owned until the queued write takes it, or its reaction is dropped.
    pending_chunk: ?Value = null,
    /// A chunk has been read but its queued write has not started yet.
    write_pending: bool = false,
    shutdown_waiting_for_chunk: bool = false,
    /// Step 13's promise, handed out (Deferred.takePromise): only its
    /// capability keeps it while the pipe runs.
    promise: Deferred,
    /// Pending reactions, read requests and the pipe itself, each holding one reference.
    refs: usize = 1,
    /// A shutdown action to run once writes finish, and whether an error
    /// goes with it: the error is traced from the pipe's reader
    /// (js.slot.pipe_error; `pipeError`) - Blink's PipeToEngine traces its
    /// shutdown_error_ - never held strongly.
    pending_action: ?Action = null,
    has_error: bool = false,
    finalized: bool = false,
    /// abortAlgorithm is on the signal and holds a reference.
    abort_registered: bool = false,
    /// Bumped by every write, so a wait for writes can tell one started meanwhile.
    write_count: usize = 0,
    waited_write_count: usize = 0,

    const Action = enum { abort_dest, cancel_source, close_dest, abort_both, none };

    /// `holds` is source, dest, reader, writer: the reader's.
    const reader_hold = 2;

    fn retain(self: *PipeState) *PipeState {
        self.refs += 1;
        return self;
    }

    fn release(self: *PipeState) void {
        self.refs -= 1;
        if (self.refs > 0) return;
        js.disposeOptional(&self.pending_chunk);
        self.promise.deinit();
        const holds = self.holds;
        self.allocator.destroy(self);
        for (holds) |hold| hold.give();
    }
};

/// ReadableStreamPipeTo(source, dest, preventClose, preventAbort, preventCancel, signal).
/// Returns an owned promise.
pub fn pipeTo(
    realm: Realm,
    source: *runtime.Instance,
    dest: *runtime.Instance,
    prevent_close: bool,
    prevent_abort: bool,
    prevent_cancel: bool,
    signal: ?*runtime.Instance,
) js.Error!Value {
    const allocator = streamSlots(source).allocator;
    // Steps 9-10: Acquire the reader and the writer.
    const reader = acquireDefaultReader(realm, source) catch return error.V8Failure;
    const writer = sw.acquireWriter(realm, dest) catch {
        defaultReaderRelease(realm, reader);
        return error.V8Failure;
    };
    // Step 11: Set source.[[disturbed]] to true.
    streamSlots(source).disturbed = true;
    // Steps 12-13
    const promise = try Deferred.init(realm);
    // The pipe's objects are held for its length (lane traceerr1: or the pipe
    // does not start).
    const holds = js.Hold.takeAll(4, .{ source, dest, reader, writer }) catch |err| {
        promise.deinit();
        return err;
    };
    const state = allocator.create(PipeState) catch |err| {
        for (holds) |hold| hold.give();
        promise.deinit();
        return err;
    };
    state.* = .{
        .allocator = allocator,
        .source = source,
        .dest = dest,
        .reader = reader,
        .writer = writer,
        .prevent_close = prevent_close,
        .prevent_abort = prevent_abort,
        .prevent_cancel = prevent_cancel,
        .signal = signal,
        .holds = holds,
        .promise = promise,
    };
    // The pipe only settles its promise: handed out.
    const result = state.promise.takePromise();

    // Step 14: the signal.
    if (signal) |sig| {
        if (interfaces.AbortSignal.get_aborted(sig) catch false) {
            // 14.2 If signal is aborted, perform abortAlgorithm and return promise.
            pipeAbortAlgorithm(state);
            state.release();
            return result;
        }
        // 14.3 Add abortAlgorithm to signal.
        if (abort_algorithms.add(sig, .{ .ctx = state.retain(), .run = pipeAbortAlgorithmErased, .drop = pipeAbortDropped })) |_| {
            state.abort_registered = true;
        } else |_| {
            state.refs -= 1;
        }
    }

    // Step 15, "errors must be propagated forward".
    const source_slots = streamSlots(source);
    if (source_slots.state == .errored) {
        const stored_error = storedError(source_slots);
        defer js.dispose(stored_error);
        pipeSourceErrored(state, stored_error);
    } else if (readerSlots(reader).closed_promise) |closed| {
        reactToClosed(realm, closed, state, pipeIgnore, onPipeSourceErrored);
    }
    // "Errors must be propagated backward".
    const dest_slots = sw.streamOf(dest).?;
    if (dest_slots.state == .errored) {
        const stored_error = sw.storedError(dest_slots);
        defer js.dispose(stored_error);
        pipeDestErrored(state, stored_error);
    } else if (sw.writerOf(writer).?.closed_promise) |closed| {
        reactToClosed(realm, closed, state, pipeIgnore, onPipeDestErrored);
    }
    // "Closing must be propagated forward".
    if (source_slots.state == .closed) {
        pipeSourceClosed(state);
    } else if (readerSlots(reader).closed_promise) |closed| {
        reactToClosed(realm, closed, state, onPipeSourceClosed, pipeIgnore);
    }
    // "Closing must be propagated backward".
    if (sw.closeQueuedOrInFlight(dest_slots) or dest_slots.state == .closed) {
        const dest_closed = try realm.typeError("the destination writable stream closed before all data could be piped to it");
        defer js.dispose(dest_closed);
        if (!prevent_cancel) {
            pipeShutdownWithAction(state, .cancel_source, dest_closed);
        } else {
            pipeShutdown(state, dest_closed);
        }
    }
    // The pipe loop.
    pipeStep(state);
    state.release();
    return result;
}

fn pipeIgnore(state: *PipeState, _: Value) void {
    state.release();
}

/// A pipe reaction that ended without a step (its realm ended first, or
/// its promise was collected unsettled): the reference it held goes.
fn pipeDropped(state: *PipeState) void {
    state.release();
}

/// "Errors must be propagated forward".
/// React to a reader's or writer's [[closedPromise]], or a writer's
/// [[readyPromise]], for the pipe (its promise read from the object's slot
/// for the reaction).
fn reactToClosed(realm: Realm, closed: Deferred, state: *PipeState, comptime on_fulfilled: fn (*PipeState, Value) void, comptime on_rejected: fn (*PipeState, Value) void) void {
    const promise = closed.promiseOf() orelse return;
    defer js.dispose(promise);
    realm.react(promise, PipeState, state.retain(), on_fulfilled, on_rejected, pipeDropped) catch {
        state.refs -= 1;
    };
}

fn pipeSourceErrored(state: *PipeState, stored_error: Value) void {
    if (!state.prevent_abort) {
        pipeShutdownWithAction(state, .abort_dest, stored_error);
    } else {
        pipeShutdown(state, stored_error);
    }
}

/// "Errors must be propagated backward".
fn pipeDestErrored(state: *PipeState, stored_error: Value) void {
    if (!state.prevent_cancel) {
        pipeShutdownWithAction(state, .cancel_source, stored_error);
    } else {
        pipeShutdown(state, stored_error);
    }
}

/// "Closing must be propagated forward".
fn pipeSourceClosed(state: *PipeState) void {
    if (!state.prevent_close) {
        pipeShutdownWithAction(state, .close_dest, null);
    } else {
        pipeShutdown(state, null);
    }
}

fn onPipeSourceErrored(state: *PipeState, e: Value) void {
    defer state.release();
    pipeSourceErrored(state, e);
}

fn onPipeDestErrored(state: *PipeState, e: Value) void {
    defer state.release();
    pipeDestErrored(state, e);
}

fn onPipeSourceClosed(state: *PipeState, _: Value) void {
    defer state.release();
    pipeSourceClosed(state);
}

/// The signal went away unaborted - its realm ended - and discarded the
/// algorithm unrun: the reference it held is ours to end, and there is
/// nothing left to remove it from.
fn pipeAbortDropped(ctx: *anyopaque) void {
    const state: *PipeState = @ptrCast(@alignCast(ctx));
    state.abort_registered = false;
    state.release();
}

fn pipeAbortAlgorithmErased(ctx: *anyopaque) void {
    const state: *PipeState = @ptrCast(@alignCast(ctx));
    // The signal ran and dropped the algorithm: its reference is ours to end.
    state.abort_registered = false;
    pipeAbortAlgorithm(state);
    state.release();
}

/// Step 14.1: the abort algorithm.
fn pipeAbortAlgorithm(state: *PipeState) void {
    const realm = Realm.of(state.source) catch return;
    // 14.1.1 Let error be signal's abort reason.
    // The getter's result is a hold of ours; the Value takes its own.
    const reason: engine.Owned = .{ .value = interfaces.AbortSignal.get_reason(state.signal.?) catch runtime.JSValue.jsUndefined };
    defer reason.release();
    const err = realm.fromRuntime(reason.value) catch return;
    defer js.dispose(err);
    // 14.1.2-14.1.5: abort dest and/or cancel source, per the prevent flags.
    const action: PipeState.Action = if (!state.prevent_abort and !state.prevent_cancel)
        .abort_both
    else if (!state.prevent_abort)
        .abort_dest
    else if (!state.prevent_cancel)
        .cancel_source
    else
        .none;
    pipeShutdownWithAction(state, action, err);
}

/// One iteration of step 15's loop: "Backpressure must be enforced: while
/// WritableStreamDefaultWriterGetDesiredSize(writer) is <= 0 or is null, the
/// user agent must not read from reader." So the pipe waits for the writer's
/// ready promise only while the desired size is <= 0, and otherwise reads at
/// once - as Blink (PipeToEngine::HandleNextEvent, core/streams/
/// pipe_to_engine.cc) and Gecko (PipeToPump::Read, dom/streams/
/// ReadableStreamPipeTo.cpp) both do; step 15 leaves the timing to the
/// implementation ("in parallel but not really"). Waiting a microtask for an
/// already-resolved ready promise let a new source's start reaction run
/// first: its pull ran with no read pending, and the pipe's read then pulled
/// again - one pull too many, which streams/transferable/readable-stream.html
/// ('cancel should be propagated to the original', 'cancel should abort a
/// pending read()') counts: Chrome 158, Firefox 160 and Safari 27.2 pass both.
/// A null desired size (the destination errored, or an abort is queued) is
/// left to the writer's closed-promise reaction, as both engines leave it.
fn pipeStep(state: *PipeState) void {
    if (state.shutting_down) return;
    const writer = sw.writerOf(state.writer) orelse return;
    if (writer.stream == null) return;
    const desired = sw.writerGetDesiredSize(writer) orelse return;
    if (desired > 0) return pipeRead(state);
    const realm = Realm.of(state.source) catch return;
    const ready = writer.ready_promise orelse return;
    reactToClosed(realm, ready, state, pipeReadyFulfilled, pipeIgnore);
}

/// The writer is ready: the loop's next turn asks the desired size again.
fn pipeReadyFulfilled(state: *PipeState, _: Value) void {
    defer state.release();
    pipeStep(state);
}

/// Read one chunk from the source.
fn pipeRead(state: *PipeState) void {
    if (state.shutting_down) return;
    const realm = Realm.of(state.source) catch return;
    const reader = readerOf(state.reader) orelse return;
    if (reader.stream == null) return;
    defaultReaderRead(realm, reader, .{ .ctx = state.retain(), .vtable = &pipe_read_vtable });
}

const pipe_read_vtable = ReadRequest.VTable{
    .chunk = pipeReadChunk,
    .close = pipeReadClose,
    .err = pipeReadError,
    .drop = pipeReadDrop,
};

fn pipeReadChunk(ctx: *anyopaque, realm: Realm, chunk: Value) void {
    const state: *PipeState = @ptrCast(@alignCast(ctx));
    defer state.release();
    // Step 15, "shutdown must stop activity": a pending read fulfilled
    // after shutdown does not start another write.
    if (state.shutting_down) return;
    // Step 15's asynchronous activity: enqueue must return before author
    // write code runs. Blink's PipeToReadRequest::ChunkSteps likewise queues
    // the write and retains its chunk (core/streams/pipe_to_engine.cc).
    // All three browsers pass streams/piping/general-addition.any.js:
    // https://wpt.fyi/results/streams/piping/general-addition.any.html
    invariant.assert(!state.write_pending, @src());
    state.pending_chunk = js.clone(chunk) catch return;
    state.write_pending = true;
    // The realm microtask contract forbids a checkpoint inside the handoff,
    // including for a native producer with no JavaScript frame on the stack.
    // Exactly one run/drop owns this reference. On failure the engine took
    // nothing; release the same chunk and reference without running script.
    engine.queueRealmMicrotask(realm.ctx, &pipe_continue_steps, state.retain()) catch {
        pipeContinueDropped(state);
    };
}

const pipe_continue_steps: engine.PromiseReactionSteps = .{
    .fulfilled = pipeContinue,
    .dropped = pipeContinueDropped,
};

fn pipeContinue(ctx: ?*anyopaque, _: runtime.JSValue) void {
    const state: *PipeState = @ptrCast(@alignCast(ctx.?));
    defer state.release();
    const chunk = state.pending_chunk.?;
    state.pending_chunk = null;
    // Step 15, shutdown step 3: only the queued interval is pending here.
    // With no newer spec involved, follow Blink and WebKit: both clear their
    // pending-read flag before invoking the sink and install the last-write
    // promise afterward. A first write that synchronously aborts therefore
    // allows cancellation before that write settles (Q7, engine-source evidence).
    // Blink PipeToEngine::ReadRequestChunkStepsBody :365-377;
    // WebKit StreamPipeToState::doWrite :393-400, waitForPendingReadAndWrite :602-663.
    state.write_pending = false;
    defer {
        if (state.shutdown_waiting_for_chunk) {
            state.shutdown_waiting_for_chunk = false;
            pipeAfterWrites(state);
        } else {
            pipeStep(state);
        }
    }
    defer js.dispose(chunk);
    // Step 15 permits only already-read chunks during shutdown, and only
    // while the destination is writable (shutdown step 3).
    if (state.finalized or (state.shutting_down and !state.shutdown_waiting_for_chunk)) return;
    const realm = Realm.of(state.source) catch return;
    // Write the chunk; the write's outcome is observed through dest's state.
    const writer = sw.writerOf(state.writer) orelse return;
    if (writer.stream != null) {
        if (sw.writerWrite(realm, writer, chunk)) |write_promise| {
            engine.markPromiseAsHandled(write_promise.realm, write_promise.value);
            js.dispose(write_promise);
            state.wrote = true;
            state.write_count += 1;
        } else |_| {}
    }
}

fn pipeContinueDropped(ctx: ?*anyopaque) void {
    const state: *PipeState = @ptrCast(@alignCast(ctx.?));
    js.disposeOptional(&state.pending_chunk);
    state.write_pending = false;
    state.shutdown_waiting_for_chunk = false;
    state.release();
}

fn pipeReadClose(ctx: *anyopaque, _: Realm) void {
    const state: *PipeState = @ptrCast(@alignCast(ctx));
    state.release();
}

fn pipeReadError(ctx: *anyopaque, _: Realm, _: Value) void {
    const state: *PipeState = @ptrCast(@alignCast(ctx));
    state.release();
}

fn pipeReadDrop(ctx: *anyopaque) void {
    const state: *PipeState = @ptrCast(@alignCast(ctx));
    state.release();
}

/// "Shutdown with an action".
fn pipeShutdownWithAction(state: *PipeState, action: PipeState.Action, original_error: ?Value) void {
    // Steps 1-2
    if (state.shutting_down) return;
    state.shutting_down = true;
    state.pending_action = action;
    if (original_error) |e| pipeKeepError(state, e);
    // Step 3: let queued writes finish first while dest is writable.
    pipeAfterWrites(state);
}

/// Keep the shutdown's error for the steps after the writes: traced from
/// the pipe's reader, which the pipe holds for its length and acquired for
/// itself (js.slot.pipe_error). One that could not be kept (out of memory)
/// is lost, as a failed hold of it always was: the pipe then finalizes with
/// none.
fn pipeKeepError(state: *PipeState, e: Value) void {
    if (!state.holds[PipeState.reader_hold].alive()) return;
    js.keepTracedChecked(state.reader, js.slot.pipe_error, e) catch return;
    state.has_error = true;
}

/// The shutdown's error, OWNED (dispose it), or null when it has none:
/// undefined when its reader's slot could not be read.
fn pipeError(state: *PipeState) ?Value {
    if (!state.has_error or !state.holds[PipeState.reader_hold].alive()) return null;
    const realm: Realm = .{ .ctx = state.reader.ctx };
    return js.readTraced(realm, state.reader, js.slot.pipe_error) orelse .{ .value = .undefined, .realm = realm.ctx };
}

/// "Shutdown".
fn pipeShutdown(state: *PipeState, err: ?Value) void {
    if (state.shutting_down) return;
    state.shutting_down = true;
    state.pending_action = null;
    if (err) |e| pipeKeepError(state, e);
    pipeAfterWrites(state);
}

/// Step 3 of both shutdowns: wait for every read chunk to be written while
/// dest is writable and not closing, then continue.
fn pipeAfterWrites(state: *PipeState) void {
    const realm = Realm.of(state.source) catch return;
    const dest = sw.streamOf(state.dest).?;
    if (dest.state == .writable and !sw.closeQueuedOrInFlight(dest)) {
        // Step 3.1: an already-read chunk may still await its microtask.
        // Step 3.2 resumes once that promise is installed, not the prior
        // write's promise. WebKit's StreamPipeToState similarly waits for
        // a fulfilled read before its pending write and shutdown action.
        if (state.write_pending) {
            state.shutdown_waiting_for_chunk = true;
            return;
        }
        if (state.wrote) {
            // 3.2 "Wait until every chunk that has been read has been
            // written (i.e. the corresponding promises have settled)". The
            // pipe holds dest's writer, so no write request of dest is
            // anyone's but the pipe's: the last one still pending is its
            // last write, and none pending means every write has settled -
            // waited for through a promise resolved with undefined, the one
            // microtask a reaction to the settled last write took when the
            // pipe kept that promise (Blink keeps it traced:
            // PipeToEngine::Trace visits last_write_, pipe_to_engine.h).
            const last = sw.lastPendingWritePromise(dest) catch {
                pipeDoTheRest(state);
                return;
            };
            const w = last orelse (realm.promiseResolvedWithUndefined() catch {
                pipeDoTheRest(state);
                return;
            });
            defer js.dispose(w);
            state.waited_write_count = state.write_count;
            realm.react(w, PipeState, state.retain(), pipeWriteSettled, pipeWriteSettled, pipeDropped) catch {
                state.refs -= 1;
                pipeDoTheRest(state);
            };
            return;
        }
    }
    pipeDoTheRest(state);
}

fn pipeWriteSettled(state: *PipeState, _: Value) void {
    defer state.release();
    // Another write may have started meanwhile; wait for that one too.
    if (state.write_count != state.waited_write_count) return pipeAfterWrites(state);
    pipeDoTheRest(state);
}

/// Steps 4-6 of "shutdown with an action", or step 4 of "shutdown".
fn pipeDoTheRest(state: *PipeState) void {
    const realm = Realm.of(state.source) catch return;
    const err = pipeError(state);
    defer if (err) |e| js.dispose(e);
    const action = state.pending_action orelse {
        pipeFinalize(state, err);
        return;
    };
    const p: ?Value = switch (action) {
        .abort_dest => blk: {
            const e = err orelse break :blk null;
            break :blk sw.abort(realm, state.dest, e) catch null;
        },
        .cancel_source => blk: {
            const e = err orelse break :blk null;
            break :blk cancel(realm, state.source, e) catch null;
        },
        .close_dest => sw.writerCloseWithErrorPropagation(realm, sw.writerOf(state.writer).?) catch null,
        .abort_both => pipeAbortBoth(realm, state, err),
        .none => realm.promiseResolvedWithUndefined() catch null,
    };
    const promise = p orelse {
        pipeFinalize(state, err);
        return;
    };
    defer js.dispose(promise);
    // Steps 5-6: finalize with the original error, or the action's error.
    realm.react(promise, PipeState, state.retain(), pipeActionFulfilled, pipeActionRejected, pipeDropped) catch {
        state.refs -= 1;
        pipeFinalize(state, err);
    };
}

/// "Getting a promise to wait for all" of the abort algorithm's actions.
fn pipeAbortBoth(realm: Realm, state: *PipeState, err: ?Value) ?Value {
    const e = err orelse (realm.undefinedValue() catch return null);
    defer if (err == null) js.dispose(e);
    const dest = sw.streamOf(state.dest).?;
    const source = streamSlots(state.source);
    const a = if (dest.state == .writable) sw.abort(realm, state.dest, e) catch null else realm.promiseResolvedWithUndefined() catch null;
    const b = if (source.state == .readable) cancel(realm, state.source, e) catch null else realm.promiseResolvedWithUndefined() catch null;
    return waitForAll(realm, state.allocator, &.{ a, b });
}

/// WebIDL "get a promise for waiting for all" of `promises` (each owned and
/// consumed). Owned result.
fn waitForAll(realm: Realm, allocator: std.mem.Allocator, promises: []const ?Value) ?Value {
    const all = allocator.create(WaitAll) catch return null;
    all.* = .{ .deferred = Deferred.init(realm) catch {
        allocator.destroy(all);
        return null;
    }, .allocator = allocator, .realm = realm, .remaining = 1 };
    for (promises) |maybe| {
        const p = maybe orelse continue;
        defer js.dispose(p);
        all.remaining += 1;
        realm.react(p, WaitAll, all, WaitAll.fulfilled, WaitAll.rejected, WaitAll.done) catch {
            all.remaining -= 1;
        };
    }
    // Handed out: the reactions only settle it (Deferred.takePromise).
    const result = all.deferred.takePromise();
    WaitAll.fulfilled(all, undefined);
    return result;
}

const WaitAll = struct {
    deferred: Deferred,
    allocator: std.mem.Allocator,
    realm: Realm,
    remaining: usize,
    rejected_once: bool = false,

    fn done(self: *WaitAll) void {
        self.remaining -= 1;
        if (self.remaining > 0) return;
        self.deferred.deinit();
        self.allocator.destroy(self);
    }

    fn fulfilled(self: *WaitAll, _: Value) void {
        if (self.remaining == 1 and !self.rejected_once) self.deferred.resolveUndefined(self.realm);
        self.done();
    }

    fn rejected(self: *WaitAll, reason: Value) void {
        if (!self.rejected_once) {
            self.rejected_once = true;
            self.deferred.reject(self.realm, reason);
        }
        self.done();
    }
};

fn pipeActionFulfilled(state: *PipeState, _: Value) void {
    defer state.release();
    const err = pipeError(state);
    defer if (err) |e| js.dispose(e);
    pipeFinalize(state, err);
}

fn pipeActionRejected(state: *PipeState, new_error: Value) void {
    defer state.release();
    pipeFinalize(state, new_error);
}

/// "Finalize", optionally with an error.
fn pipeFinalize(state: *PipeState, err: ?Value) void {
    if (state.finalized) return;
    state.finalized = true;
    const realm = Realm.of(state.source) catch return;
    // Step 1: Perform ! WritableStreamDefaultWriterRelease(writer).
    if (sw.writerOf(state.writer)) |w| {
        if (w.stream != null) sw.writerRelease(realm, state.writer);
    }
    // Steps 2-3: release the reader.
    if (readerOf(state.reader)) |r| {
        if (r.stream != null) defaultReaderRelease(realm, state.reader);
    }
    // Step 4: remove abortAlgorithm from signal, ending its reference.
    if (state.signal) |sig| {
        if (state.abort_registered) {
            state.abort_registered = false;
            abort_algorithms.remove(sig, state);
            state.release();
        }
    }
    // Steps 5-6
    if (err) |e| state.promise.reject(realm, e) else state.promise.resolveUndefined(realm);
    // The error has done its work: the reader keeps it no more.
    if (state.has_error and state.holds[PipeState.reader_hold].alive()) js.forgetTraced(state.reader, js.slot.pipe_error);
    state.has_error = false;
}

// ============================================================================
// ReadableStreamDefaultTee (§ 4.9.1)
// ============================================================================

const DefaultTee = struct {
    allocator: std.mem.Allocator,
    stream: *runtime.Instance,
    reader: *runtime.Instance,
    clone_for_branch2: bool,
    reading: bool = false,
    read_again: bool = false,
    canceled1: bool = false,
    canceled2: bool = false,
    branch1: ?*runtime.Instance = null,
    branch2: ?*runtime.Instance = null,
    cancel_promise: Deferred,
    /// The reaction to the reader's [[closedPromise]] holds the source
    /// stream (and through its edges the reader and both branches) until it
    /// ends: it errors the branches when the source errors, and the source
    /// may be reached by nothing else then.
    closed_hold: ?js.Hold = null,
    /// Holders of this state, each letting go once: each branch's source
    /// (until its algorithms are cleared - closed, errored or cancelled), the
    /// reaction to the reader's closed promise, a read in flight, a chunk's
    /// queued microtask, and `defaultTee` while it builds the branches. The
    /// last to let go frees it - mirroring PipeState.
    refs: usize = 1,

    fn retain(self: *DefaultTee) *DefaultTee {
        self.refs += 1;
        return self;
    }

    fn release(self: *DefaultTee) void {
        releaseTee(DefaultTee, self);
    }
};

/// Let go of a tee's state; the last holder frees it.
/// Its reasons and cancelPromise stay in the teed stream's slots - the
/// stream may be gone already (the branches and the stream are collected
/// together) - and go with its wrapper.
fn releaseTee(comptime T: type, state: *T) void {
    state.refs -= 1;
    if (state.refs > 0) return;
    state.cancel_promise.deinit();
    state.allocator.destroy(state);
}

/// A tee branch's source: pull and cancel route to the shared tee state.
const TeeBranch = struct {
    tee: *anyopaque,
    second: bool,
    byte: bool,

    fn start(_: ?*anyopaque, realm: Realm, _: *runtime.Instance) js.Error!js.Completion {
        return .{ .normal = try realm.undefinedValue() };
    }

    fn pull(ctx: ?*anyopaque, realm: Realm, _: *runtime.Instance) js.Error!Value {
        const self: *TeeBranch = @ptrCast(@alignCast(ctx.?));
        if (self.byte) {
            byteTeePull(realm, @ptrCast(@alignCast(self.tee)), self.second);
        } else {
            defaultTeePull(realm, @ptrCast(@alignCast(self.tee)));
        }
        return realm.promiseResolvedWithUndefined();
    }

    fn cancelBranch(ctx: ?*anyopaque, realm: Realm, _: *runtime.Instance, reason: Value) js.Error!Value {
        const self: *TeeBranch = @ptrCast(@alignCast(ctx.?));
        if (self.byte) return teeCancel(ByteTee, realm, @ptrCast(@alignCast(self.tee)), self.second, reason);
        return teeCancel(DefaultTee, realm, @ptrCast(@alignCast(self.tee)), self.second, reason);
    }

    fn deinitBranch(ctx: ?*anyopaque, allocator: std.mem.Allocator) void {
        const self: *TeeBranch = @ptrCast(@alignCast(ctx.?));
        const state = self.tee;
        const byte = self.byte;
        allocator.destroy(self);
        // This branch no longer reaches the tee's state.
        if (byte) releaseTee(ByteTee, @ptrCast(@alignCast(state))) else releaseTee(DefaultTee, @ptrCast(@alignCast(state)));
    }

    /// The branch's controller keeps the tee's source stream, which its pull
    /// reads (Blink: a branch's algorithms trace the TeeEngine, which traces
    /// the stream); the source keeps the branches back (`teeBranches`).
    fn attach(ctx: ?*anyopaque, controller: *runtime.Instance) error{OutOfMemory}!void {
        const self: *TeeBranch = @ptrCast(@alignCast(ctx.?));
        const source = if (self.byte) @as(*ByteTee, @ptrCast(@alignCast(self.tee))).stream else @as(*DefaultTee, @ptrCast(@alignCast(self.tee))).stream;
        engine.traceChildChecked(controller, source, js.slot.source) catch return error.OutOfMemory;
    }

    const vtable = Source.VTable{ .start = start, .pull = pull, .cancel = cancelBranch, .deinit = deinitBranch, .attach = attach };
};

/// ReadableStreamTee(stream, cloneForBranch2).
/// Returns the two branches.
pub fn tee(realm: Realm, stream_instance: *runtime.Instance, clone_for_branch2: bool) ![2]*runtime.Instance {
    const stream = streamSlots(stream_instance);
    // Step 3: a byte stream tees as bytes.
    if (byteControllerOf(stream.controller.?) != null) return byteTee(realm, stream_instance);
    return defaultTee(realm, stream_instance, clone_for_branch2);
}

fn defaultTee(realm: Realm, stream_instance: *runtime.Instance, clone_for_branch2: bool) ![2]*runtime.Instance {
    const allocator = streamSlots(stream_instance).allocator;
    // Step 3: Let reader be ? AcquireReadableStreamDefaultReader(stream).
    const reader = try acquireDefaultReader(realm, stream_instance);
    // Steps 4-12. cancelPromise is traced from the teed stream, as its
    // reasons are (`teeCancel`).
    var cancel_promise = try Deferred.init(realm);
    cancel_promise.traceFrom(stream_instance, js.slot.tee_cancel_promise);
    const state = allocator.create(DefaultTee) catch |err| {
        cancel_promise.deinit();
        return err;
    };
    state.* = .{ .allocator = allocator, .stream = stream_instance, .reader = reader, .clone_for_branch2 = clone_for_branch2, .cancel_promise = cancel_promise };
    // Building the branches holds the state; each branch and the reaction
    // below hold their own from here.
    defer state.release();
    // Steps 16-18: the branches.
    state.branch1 = try createReadableStream(realm, stream_instance.ctx, try teeSource(allocator, state, false, false), 1, .one);
    state.branch2 = try createReadableStream(realm, stream_instance.ctx, try teeSource(allocator, state, true, false), 1, .one);
    try teeBranches(stream_instance, state.branch1.?, state.branch2.?);
    // Step 19: upon rejection of reader.[[closedPromise]], error both branches.
    if (readerSlots(reader).closed_promise) |closed| {
        const closed_promise = closed.promiseOf() orelse return error.OutOfMemory;
        defer js.dispose(closed_promise);
        state.closed_hold = try js.Hold.take(stream_instance);
        realm.react(closed_promise, DefaultTee, state.retain(), defaultTeeClosedFulfilled, defaultTeeClosedRejected, defaultTeeDropped) catch |err| {
            giveClosedHold(state);
            state.release();
            return err;
        };
    }
    // Step 20
    return .{ state.branch1.?, state.branch2.? };
}

/// The source stream keeps both branches (Blink's TeeEngine traces
/// branch_[0] and branch_[1]): the tee enqueues into them for as long as the
/// source lives, and an unread branch lives as long as its source, as in
/// Chrome. The branches keep the source back (`TeeBranch.attach`).
/// Fails when an edge could not be drawn (lane traceerr1): the tee fails.
fn teeBranches(source: *runtime.Instance, branch1: *runtime.Instance, branch2: *runtime.Instance) error{OutOfMemory}!void {
    engine.traceChildChecked(source, branch1, js.slot.tee_branch1) catch return error.OutOfMemory;
    engine.traceChildChecked(source, branch2, js.slot.tee_branch2) catch return error.OutOfMemory;
}

/// End the closed reaction's hold on the source, once.
fn giveClosedHold(state: *DefaultTee) void {
    const hold = state.closed_hold orelse return;
    state.closed_hold = null;
    hold.give();
}

/// A branch's source, holding the tee's state until the branch's algorithms
/// are cleared (`TeeBranch.deinitBranch`).
fn teeSource(allocator: std.mem.Allocator, state: anytype, second: bool, byte: bool) !Source {
    const branch = try allocator.create(TeeBranch);
    branch.* = .{ .tee = state.retain(), .second = second, .byte = byte };
    return .{ .ctx = branch, .vtable = &TeeBranch.vtable };
}

fn defaultTeeClosedFulfilled(state: *DefaultTee, _: Value) void {
    giveClosedHold(state);
    state.release();
}

/// The closed reaction ended without a step: its reference goes.
fn defaultTeeDropped(state: *DefaultTee) void {
    giveClosedHold(state);
    state.release();
}

fn defaultTeeClosedRejected(state: *DefaultTee, r: Value) void {
    defer {
        giveClosedHold(state);
        state.release();
    }
    const realm = Realm.of(state.stream) catch return;
    // 19.1-19.3
    defaultControllerError(realm, streamSlots(state.branch1.?).controller.?, r);
    defaultControllerError(realm, streamSlots(state.branch2.?).controller.?, r);
    if (!state.canceled1 or !state.canceled2) state.cancel_promise.resolveUndefined(realm);
}

/// Step 13: pullAlgorithm.
fn defaultTeePull(realm: Realm, state: *DefaultTee) void {
    // 13.1 Already reading: read again afterwards.
    if (state.reading) {
        state.read_again = true;
        return;
    }
    // 13.2
    state.reading = true;
    // 13.3-13.4 - the read holds the state until one of its steps runs.
    const reader = readerOf(state.reader) orelse return;
    if (reader.stream == null) return;
    defaultReaderRead(realm, reader, .{ .ctx = state.retain(), .vtable = &default_tee_read_vtable });
}

const default_tee_read_vtable = ReadRequest.VTable{
    .chunk = defaultTeeChunk,
    .close = defaultTeeClose,
    .err = defaultTeeError,
    .drop = defaultTeeDrop,
};

fn defaultTeeDrop(ctx: *anyopaque) void {
    const state: *DefaultTee = @ptrCast(@alignCast(ctx));
    state.release();
}

const TeeChunk = struct {
    state: *DefaultTee,
    chunk: Value,
    /// The source stream - and through its edges both branches - until the
    /// microtask has enqueued the chunk into them.
    hold: js.Hold,

    /// Its microtask never ran (js.queueMicrotask): the chunk, the task and
    /// its hold on the tee go.
    fn dropped(task: *TeeChunk) void {
        const state = task.state;
        const hold = task.hold;
        js.dispose(task.chunk);
        state.allocator.destroy(task);
        state.release();
        hold.give();
    }
};

fn defaultTeeChunk(ctx: *anyopaque, realm: Realm, chunk: Value) void {
    const state: *DefaultTee = @ptrCast(@alignCast(ctx));
    // 1. Queue a microtask for the rest. The read's hold on the state passes
    // to the microtask.
    // A chunk whose stream could not be held is dropped, as one with no
    // memory for its task (lane traceerr1).
    const hold = js.Hold.take(state.stream) catch return state.release();
    const task = state.allocator.create(TeeChunk) catch {
        hold.give();
        return state.release();
    };
    task.* = .{ .state = state, .chunk = js.clone(chunk) catch {
        state.allocator.destroy(task);
        hold.give();
        return state.release();
    }, .hold = hold };
    js.queueMicrotask(realm, TeeChunk, task, defaultTeeChunkMicrotask, TeeChunk.dropped);
}

fn defaultTeeChunkMicrotask(task: *TeeChunk) void {
    const state = task.state;
    const hold = task.hold;
    defer {
        js.dispose(task.chunk);
        state.allocator.destroy(task);
        state.release();
        hold.give();
    }
    if (!hold.alive()) return;
    const realm = Realm.of(state.stream) catch return;
    // 1.1 Set readAgain to false.
    state.read_again = false;
    // 1.2-1.3 Clone before either enqueue, so an abrupt completion errors
    // both branches before either receives the chunk. Chrome and Safari
    // implement this for Fetch bodies; Firefox still shares the chunk.
    // https://wpt.fyi/results/fetch/api/response/response-clone.any.html?sha=df642c4142
    // Blink's TeeEngine::ChunkStepsBody uses this same completion boundary.
    var clone = TeeClone{ .realm = realm.ctx, .chunk = task.chunk.value };
    defer if (clone.value) |value| value.release();
    if (!state.canceled2 and state.clone_for_branch2) {
        const failure = engine.completionOf(realm.ctx, TeeClone.steps, &clone) catch return;
        if (failure) |exception| {
            defer exception.release();
            const reason = Value{ .value = exception.value, .realm = realm.ctx };
            defaultControllerError(realm, streamSlots(state.branch1.?).controller.?, reason);
            defaultControllerError(realm, streamSlots(state.branch2.?).controller.?, reason);
            const canceled = cancel(realm, state.stream, reason) catch return;
            defer js.dispose(canceled);
            state.cancel_promise.resolve(realm, canceled);
            return;
        }
    }
    // 1.4-1.5 Enqueue the chunk to each branch not canceled.
    if (!state.canceled1) {
        if (defaultControllerEnqueueCompletion(realm, streamSlots(state.branch1.?).controller.?, task.chunk) catch null) |e| js.dispose(e);
    }
    if (!state.canceled2) {
        const chunk2 = if (clone.value) |value| Value{ .value = value.value, .realm = realm.ctx } else task.chunk;
        if (defaultControllerEnqueueCompletion(realm, streamSlots(state.branch2.?).controller.?, chunk2) catch null) |e| js.dispose(e);
    }
    // 1.6-1.7
    state.reading = false;
    if (state.read_again) defaultTeePull(realm, state);
}

/// Streams StructuredClone: non-storage serialization and deserialization
/// in the current realm. An empty transfer list neither detaches buffers
/// nor transfers platform objects. The result belongs to the chunk step.
const TeeClone = struct {
    realm: runtime.Context,
    chunk: runtime.JSValue,
    value: ?engine.Owned = null,

    fn steps(data: ?*anyopaque) engine.Error!void {
        const self: *TeeClone = @ptrCast(@alignCast(data.?));
        var serialized = try engine.structuredSerializeWithTransfer(self.realm, self.chunk, &.{}, noTransfer, null, self.realm.allocator);
        defer serialized.deinit(self.realm.allocator);
        self.value = try engine.structuredDeserializeWithOptions(self.realm, serialized.serialized, .{ .array_buffers = serialized.array_buffers, .shared_memory = serialized.shared_memory, .attachments = serialized.attachments });
    }

    fn noTransfer(_: ?*anyopaque, _: *runtime.Instance) runtime.TransferableState {
        return .not_transferable;
    }
};

fn defaultTeeClose(ctx: *anyopaque, realm: Realm) void {
    const state: *DefaultTee = @ptrCast(@alignCast(ctx));
    defer state.release();
    // Close steps 1-4
    state.reading = false;
    if (!state.canceled1) defaultControllerClose(realm, streamSlots(state.branch1.?).controller.?);
    if (!state.canceled2) defaultControllerClose(realm, streamSlots(state.branch2.?).controller.?);
    if (!state.canceled1 or !state.canceled2) state.cancel_promise.resolveUndefined(realm);
}

fn defaultTeeError(ctx: *anyopaque, _: Realm, _: Value) void {
    const state: *DefaultTee = @ptrCast(@alignCast(ctx));
    // Error steps 1: Set reading to false.
    state.reading = false;
    state.release();
}

/// Steps 14-15 (cancel1Algorithm / cancel2Algorithm), for both tee kinds.
fn teeCancel(comptime T: type, realm: Realm, state: *T, second: bool, reason: Value) js.Error!Value {
    // 1-2: record this branch's cancelation - its reason traced from the
    // teed stream, which the branch keeps (TeeBranch.attach): Blink's
    // TeeEngine traces reason_[0..1] (tee_engine.h). A strong hold of it
    // kept, through a branch canceled while the other waits, the stream
    // and - its document destroyed - its realm (lane leak2).
    try js.keepTracedChecked(state.stream, if (second) js.slot.tee_reason2 else js.slot.tee_reason1, reason);
    if (second) state.canceled2 = true else state.canceled1 = true;
    // 3: both canceled: cancel the stream with the composite reason.
    if (state.canceled1 and state.canceled2) {
        const reason1 = teeReason(realm, state.stream, js.slot.tee_reason1);
        defer js.dispose(reason1);
        const reason2 = teeReason(realm, state.stream, js.slot.tee_reason2);
        defer js.dispose(reason2);
        const composite = try js.arrayFrom(realm, &.{ reason1, reason2 });
        defer js.dispose(composite);
        const cancel_result = try cancel(realm, state.stream, composite);
        defer js.dispose(cancel_result);
        state.cancel_promise.resolve(realm, cancel_result);
    }
    // 4: Return cancelPromise.
    return state.cancel_promise.promiseOf() orelse error.OutOfMemory;
}

/// A tee's cancel reason from its stream's `at` slot, OWNED: undefined when
/// the slot holds none.
fn teeReason(realm: Realm, stream_instance: *runtime.Instance, at: engine.TracedSlot) Value {
    return js.readTraced(realm, stream_instance, at) orelse .{ .value = .undefined, .realm = realm.ctx };
}

// ============================================================================
// ReadableByteStreamTee (§ 4.9.1)
// ============================================================================

const ByteTee = struct {
    allocator: std.mem.Allocator,
    stream: *runtime.Instance,
    reader: *runtime.Instance,
    reading: bool = false,
    read_again_for_branch1: bool = false,
    read_again_for_branch2: bool = false,
    canceled1: bool = false,
    canceled2: bool = false,
    branch1: ?*runtime.Instance = null,
    branch2: ?*runtime.Instance = null,
    cancel_promise: Deferred,
    /// Holders, as DefaultTee's - with a reaction per reader it has had
    /// (forwardReaderError), and BYOB reads in flight.
    refs: usize = 1,

    fn retain(self: *ByteTee) *ByteTee {
        self.refs += 1;
        return self;
    }

    fn release(self: *ByteTee) void {
        releaseTee(ByteTee, self);
    }
};

fn byteTee(realm: Realm, stream_instance: *runtime.Instance) ![2]*runtime.Instance {
    const allocator = streamSlots(stream_instance).allocator;
    // Step 3
    const reader = try acquireDefaultReader(realm, stream_instance);
    // Steps 4-13. cancelPromise is traced from the teed stream, as
    // defaultTee's.
    var cancel_promise = try Deferred.init(realm);
    cancel_promise.traceFrom(stream_instance, js.slot.tee_cancel_promise);
    const state = allocator.create(ByteTee) catch |err| {
        cancel_promise.deinit();
        return err;
    };
    state.* = .{ .allocator = allocator, .stream = stream_instance, .reader = reader, .cancel_promise = cancel_promise };
    // Building the branches holds the state; each branch and each reaction
    // hold their own from here.
    defer state.release();
    // Steps 21-23
    state.branch1 = try createReadableByteStream(realm, stream_instance.ctx, try teeSource(allocator, state, false, true));
    state.branch2 = try createReadableByteStream(realm, stream_instance.ctx, try teeSource(allocator, state, true, true));
    try teeBranches(stream_instance, state.branch1.?, state.branch2.?);
    // Step 24: Perform forwardReaderError, given reader.
    byteTeeForwardReaderError(realm, state, reader);
    // Step 25
    return .{ state.branch1.?, state.branch2.? };
}

const ForwardError = struct {
    state: *ByteTee,
    this_reader: *runtime.Instance,
    /// The source stream (and through its edges the branches), and
    /// thisReader - a reader the tee released may have no other keeper, and
    /// a freed one's address reissued to the next reader would pass step
    /// 14.1.1's identity test - until the reaction ends.
    holds: [2]js.Hold,

    /// The record, its holds and its reference on the tee go.
    fn finish(ctx: *ForwardError) void {
        const state = ctx.state;
        const holds = ctx.holds;
        state.allocator.destroy(ctx);
        state.release();
        for (holds) |hold| hold.give();
    }
};

/// Step 14: forwardReaderError(thisReader).
fn byteTeeForwardReaderError(realm: Realm, state: *ByteTee, this_reader: *runtime.Instance) void {
    const closed = readerSlots(this_reader).closed_promise orelse return;
    const closed_promise = closed.promiseOf() orelse return;
    defer js.dispose(closed_promise);
    const ctx = state.allocator.create(ForwardError) catch return;
    // Not forwarded when its objects could not be held (lane traceerr1), as
    // with no memory for its record.
    const holds = js.Hold.takeAll(2, .{ state.stream, this_reader }) catch {
        state.allocator.destroy(ctx);
        return;
    };
    ctx.* = .{ .state = state.retain(), .this_reader = this_reader, .holds = holds };
    realm.react(closed_promise, ForwardError, ctx, forwardErrorFulfilled, forwardErrorRejected, forwardErrorDropped) catch ctx.finish();
}

fn forwardErrorFulfilled(ctx: *ForwardError, _: Value) void {
    ctx.finish();
}

/// The reaction ended without a step: its record goes.
fn forwardErrorDropped(ctx: *ForwardError) void {
    ctx.finish();
}

fn forwardErrorRejected(ctx: *ForwardError, r: Value) void {
    const state = ctx.state;
    defer ctx.finish();
    if (!ctx.holds[0].alive()) return;
    // 14.1.1 If thisReader is not reader, return.
    if (ctx.this_reader != state.reader) return;
    const realm = Realm.of(state.stream) catch return;
    // 14.1.2-14.1.4
    byteControllerError(realm, streamSlots(state.branch1.?).controller.?, r);
    byteControllerError(realm, streamSlots(state.branch2.?).controller.?, r);
    if (!state.canceled1 or !state.canceled2) state.cancel_promise.resolveUndefined(realm);
}

/// Steps 17-18: pull1Algorithm / pull2Algorithm.
fn byteTeePull(realm: Realm, state: *ByteTee, second: bool) void {
    // 1: already reading: read again for this branch afterwards.
    if (state.reading) {
        if (second) state.read_again_for_branch2 = true else state.read_again_for_branch1 = true;
        return;
    }
    // 2
    state.reading = true;
    // 3-5: a BYOB request on this branch means a BYOB read into its view.
    const branch = if (second) state.branch2.? else state.branch1.?;
    const byob_request = byteGetByobRequest(realm, streamSlots(branch).controller.?);
    if (byob_request) |req| {
        if (byobRequestOf(req)) |slots| {
            if (viewOf(slots)) |view| {
                defer js.dispose(view);
                return byteTeePullWithByobReader(realm, state, view, second);
            }
        }
    }
    byteTeePullWithDefaultReader(realm, state);
}

/// Step 15: pullWithDefaultReader.
fn byteTeePullWithDefaultReader(realm: Realm, state: *ByteTee) void {
    // 15.1: switch from a BYOB reader back to a default reader.
    if (readerOf(state.reader)) |r| {
        if (r.kind == .byob) {
            byobReaderRelease(realm, state.reader);
            state.reader = acquireDefaultReader(realm, state.stream) catch return;
            byteTeeForwardReaderError(realm, state, state.reader);
        }
    }
    // 15.2-15.3 - the read holds the state until one of its steps runs.
    const reader = readerOf(state.reader) orelse return;
    if (reader.stream == null) return;
    defaultReaderRead(realm, reader, .{ .ctx = state.retain(), .vtable = &byte_tee_read_vtable });
}

const byte_tee_read_vtable = ReadRequest.VTable{
    .chunk = byteTeeDefaultChunk,
    .close = byteTeeDefaultClose,
    .err = byteTeeError,
    .drop = byteTeeDrop,
};

fn byteTeeDrop(ctx: *anyopaque) void {
    const state: *ByteTee = @ptrCast(@alignCast(ctx));
    state.release();
}

const ByteTeeChunk = struct {
    state: *ByteTee,
    chunk: Value,
    /// The source stream - and through its edges both branches - until the
    /// microtask has run.
    hold: js.Hold,
    /// For a BYOB read: which branch it filled.
    for_branch2: bool = false,
    byob: bool = false,

    /// Its microtask never ran (js.queueMicrotask): the chunk, the task and
    /// its hold on the tee go.
    fn dropped(task: *ByteTeeChunk) void {
        const state = task.state;
        const hold = task.hold;
        js.dispose(task.chunk);
        state.allocator.destroy(task);
        state.release();
        hold.give();
    }
};

fn byteTeeDefaultChunk(ctx: *anyopaque, realm: Realm, chunk: Value) void {
    const state: *ByteTee = @ptrCast(@alignCast(ctx));
    // The read's hold on the state passes to the microtask. A chunk whose
    // stream could not be held is dropped (lane traceerr1).
    const hold = js.Hold.take(state.stream) catch return state.release();
    const task = state.allocator.create(ByteTeeChunk) catch {
        hold.give();
        return state.release();
    };
    task.* = .{ .state = state, .chunk = js.clone(chunk) catch {
        state.allocator.destroy(task);
        hold.give();
        return state.release();
    }, .hold = hold };
    js.queueMicrotask(realm, ByteTeeChunk, task, byteTeeDefaultChunkMicrotask, ByteTeeChunk.dropped);
}

/// CloneAsUint8Array(O). Owned.
fn cloneAsUint8Array(view: Value) ?Value {
    const info = js.describeView(view) orelse return null;
    const buffer = js.viewBuffer(view) catch return null;
    defer js.dispose(buffer);
    const clone_buffer = js.allocateBufferIn(.{ .ctx = view.realm }, info.byte_length) orelse return null;
    defer js.dispose(clone_buffer);
    if (js.bufferBytes(buffer)) |src| {
        if (js.bufferBytes(clone_buffer)) |dst| {
            if (info.byte_offset + info.byte_length <= src.len) @memcpy(dst[0..info.byte_length], src[info.byte_offset..][0..info.byte_length]);
        }
    }
    return js.newView(.uint8, clone_buffer, 0, info.byte_length) catch null;
}

fn byteTeeDefaultChunkMicrotask(task: *ByteTeeChunk) void {
    const state = task.state;
    const hold = task.hold;
    defer {
        js.dispose(task.chunk);
        state.allocator.destroy(task);
        state.release();
        hold.give();
    }
    if (!hold.alive()) return;
    const realm = Realm.of(state.stream) catch return;
    // 1.1-1.2
    state.read_again_for_branch1 = false;
    state.read_again_for_branch2 = false;
    // 1.3-1.4: the second branch gets a copy unless one is canceled.
    var chunk2: Value = task.chunk;
    var chunk2_owned = false;
    if (!state.canceled1 and !state.canceled2) {
        if (cloneAsUint8Array(task.chunk)) |copy| {
            chunk2 = copy;
            chunk2_owned = true;
        }
    }
    defer if (chunk2_owned) js.dispose(chunk2);
    // 1.5-1.6
    if (!state.canceled1) byteControllerEnqueue(realm, streamSlots(state.branch1.?).controller.?, task.chunk) catch {};
    if (!state.canceled2) byteControllerEnqueue(realm, streamSlots(state.branch2.?).controller.?, chunk2) catch {};
    // 1.7-1.9
    state.reading = false;
    if (state.read_again_for_branch1) {
        byteTeePull(realm, state, false);
    } else if (state.read_again_for_branch2) {
        byteTeePull(realm, state, true);
    }
}

fn byteTeeDefaultClose(ctx: *anyopaque, realm: Realm) void {
    const state: *ByteTee = @ptrCast(@alignCast(ctx));
    defer state.release();
    // Close steps 1-6
    state.reading = false;
    const c1 = streamSlots(state.branch1.?).controller.?;
    const c2 = streamSlots(state.branch2.?).controller.?;
    if (!state.canceled1) byteControllerClose(realm, c1) catch {};
    if (!state.canceled2) byteControllerClose(realm, c2) catch {};
    if (byteControllerOf(c1).?.pending_pull_intos.items.len > 0) byteRespond(realm, c1, 0) catch {};
    if (byteControllerOf(c2).?.pending_pull_intos.items.len > 0) byteRespond(realm, c2, 0) catch {};
    if (!state.canceled1 or !state.canceled2) state.cancel_promise.resolveUndefined(realm);
}

fn byteTeeError(ctx: *anyopaque, _: Realm, _: Value) void {
    const state: *ByteTee = @ptrCast(@alignCast(ctx));
    state.reading = false;
    state.release();
}

const ByobTeeRead = struct {
    state: *ByteTee,
    for_branch2: bool,
};

/// Step 16: pullWithBYOBReader(view, forBranch2). `view` is borrowed.
fn byteTeePullWithByobReader(realm: Realm, state: *ByteTee, view: Value, for_branch2: bool) void {
    // 16.1: switch to a BYOB reader.
    if (readerOf(state.reader)) |r| {
        if (r.kind == .default) {
            defaultReaderRelease(realm, state.reader);
            state.reader = acquireByobReader(realm, state.stream) catch return;
            byteTeeForwardReaderError(realm, state, state.reader);
        }
    }
    const reader = readerOf(state.reader) orelse return;
    if (reader.stream == null) return;
    // The read holds the state until one of its steps runs.
    const ctx = state.allocator.create(ByobTeeRead) catch return;
    ctx.* = .{ .state = state.retain(), .for_branch2 = for_branch2 };
    // 16.5 Perform ! ReadableStreamBYOBReaderRead(reader, view, 1, readIntoRequest).
    byobReaderRead(realm, reader, view, 1, .{ .ctx = ctx, .vtable = &byob_tee_read_vtable });
}

const byob_tee_read_vtable = ReadIntoRequest.VTable{
    .chunk = byobTeeChunk,
    .close = byobTeeClose,
    .err = byobTeeError,
    .drop = byobTeeDrop,
};

fn byobTeeDrop(ctx: *anyopaque) void {
    const read: *ByobTeeRead = @ptrCast(@alignCast(ctx));
    const state = read.state;
    state.allocator.destroy(read);
    state.release();
}

fn byobTeeChunk(ctx: *anyopaque, realm: Realm, chunk: Value) void {
    const read: *ByobTeeRead = @ptrCast(@alignCast(ctx));
    const state = read.state;
    const for_branch2 = read.for_branch2;
    state.allocator.destroy(read);
    // The read's hold on the state passes to the microtask. A chunk whose
    // stream could not be held is dropped (lane traceerr1).
    const hold = js.Hold.take(state.stream) catch return state.release();
    const task = state.allocator.create(ByteTeeChunk) catch {
        hold.give();
        return state.release();
    };
    task.* = .{ .state = state, .chunk = js.clone(chunk) catch {
        state.allocator.destroy(task);
        hold.give();
        return state.release();
    }, .hold = hold, .for_branch2 = for_branch2, .byob = true };
    js.queueMicrotask(realm, ByteTeeChunk, task, byobTeeChunkMicrotask, ByteTeeChunk.dropped);
}

fn byobTeeChunkMicrotask(task: *ByteTeeChunk) void {
    const state = task.state;
    const hold = task.hold;
    defer {
        js.dispose(task.chunk);
        state.allocator.destroy(task);
        state.release();
        hold.give();
    }
    if (!hold.alive()) return;
    const realm = Realm.of(state.stream) catch return;
    // 1.1-1.2
    state.read_again_for_branch1 = false;
    state.read_again_for_branch2 = false;
    // 1.3-1.4
    const byob_branch = if (task.for_branch2) state.branch2.? else state.branch1.?;
    const other_branch = if (task.for_branch2) state.branch1.? else state.branch2.?;
    const byob_canceled = if (task.for_branch2) state.canceled2 else state.canceled1;
    const other_canceled = if (task.for_branch2) state.canceled1 else state.canceled2;
    const byob_controller = streamSlots(byob_branch).controller.?;
    const other_controller = streamSlots(other_branch).controller.?;
    if (!other_canceled) {
        // 1.5: clone for the other branch.
        const cloned = cloneAsUint8Array(task.chunk) orelse return;
        defer js.dispose(cloned);
        if (!byob_canceled) byteRespondWithNewView(realm, byob_controller, task.chunk) catch {};
        byteControllerEnqueue(realm, other_controller, cloned) catch {};
    } else if (!byob_canceled) {
        // 1.6
        byteRespondWithNewView(realm, byob_controller, task.chunk) catch {};
    }
    // 1.7-1.9
    state.reading = false;
    if (state.read_again_for_branch1) {
        byteTeePull(realm, state, false);
    } else if (state.read_again_for_branch2) {
        byteTeePull(realm, state, true);
    }
}

fn byobTeeClose(ctx: *anyopaque, realm: Realm, chunk: ?Value) void {
    const read: *ByobTeeRead = @ptrCast(@alignCast(ctx));
    const state = read.state;
    const for_branch2 = read.for_branch2;
    state.allocator.destroy(read);
    defer state.release();
    // Close steps 1-7
    state.reading = false;
    const byob_branch = if (for_branch2) state.branch2.? else state.branch1.?;
    const other_branch = if (for_branch2) state.branch1.? else state.branch2.?;
    const byob_canceled = if (for_branch2) state.canceled2 else state.canceled1;
    const other_canceled = if (for_branch2) state.canceled1 else state.canceled2;
    const byob_controller = streamSlots(byob_branch).controller.?;
    const other_controller = streamSlots(other_branch).controller.?;
    if (!byob_canceled) byteControllerClose(realm, byob_controller) catch {};
    if (!other_canceled) byteControllerClose(realm, other_controller) catch {};
    if (chunk) |view| {
        if (!byob_canceled) byteRespondWithNewView(realm, byob_controller, view) catch {};
        if (!other_canceled and byteControllerOf(other_controller).?.pending_pull_intos.items.len > 0) byteRespond(realm, other_controller, 0) catch {};
    }
    if (!byob_canceled or !other_canceled) state.cancel_promise.resolveUndefined(realm);
}

fn byobTeeError(ctx: *anyopaque, _: Realm, _: Value) void {
    const read: *ByobTeeRead = @ptrCast(@alignCast(ctx));
    const state = read.state;
    state.reading = false;
    state.allocator.destroy(read);
    state.release();
}

// ============================================================================
// Async iteration (§ 4.2.5) over WebIDL's asynchronous iterator objects: the
// engine keeps the object's ongoing promise and is finished (WebIDL 3.7.10),
// and calls these steps for "get the next iteration result" and the
// asynchronous iterator return.
// ============================================================================

pub const AsyncIterator = struct {
    allocator: std.mem.Allocator,
    reader: *runtime.Instance,
    /// The iterator keeps its reader - and through the reader's edge, while
    /// it is not released, the stream - for as long as the iterator object
    /// lives (Blink: the IterationSource traces reader_): script may hold
    /// nothing but the iterator.
    reader_hold: js.Hold,
    prevent_cancel: bool,
};

const async_iterator_steps: engine.AsyncIteratorSteps = .{
    .next = iteratorNextSteps,
    .@"return" = iteratorReturnSteps,
    .finalize = iteratorFinalize,
};

/// The asynchronous iterator initialization steps, and the iterator object.
/// Returns an owned object.
pub fn values(realm: Realm, stream_instance: *runtime.Instance, prevent_cancel: bool) !Value {
    const allocator = streamSlots(stream_instance).allocator;
    // Steps 1-2: Let reader be ? AcquireReadableStreamDefaultReader(stream).
    const reader = try acquireDefaultReader(realm, stream_instance);
    const it = try allocator.create(AsyncIterator);
    const reader_hold = js.Hold.take(reader) catch |err| {
        allocator.destroy(it);
        return err;
    };
    // Steps 3-4
    it.* = .{ .allocator = allocator, .reader = reader, .reader_hold = reader_hold, .prevent_cancel = prevent_cancel };
    const object = engine.createAsyncIterator(realm.ctx, &async_iterator_steps, it) catch |err| {
        it.reader_hold.give();
        allocator.destroy(it);
        return js.fromEngineError(err);
    };
    return .{ .value = object.take(), .realm = realm.ctx };
}

/// The iterator object was collected, or its realm ended: its hold on the
/// reader goes (after the collection - the steps' `finalize` never runs
/// inside it - so the release may touch the engine).
fn iteratorFinalize(data: ?*anyopaque) void {
    const it: *AsyncIterator = @ptrCast(@alignCast(data.?));
    const hold = it.reader_hold;
    it.allocator.destroy(it);
    hold.give();
}

/// § 4.2.5 "get the next iteration result": a promise for `{ value, done }`.
fn iteratorNextSteps(data: ?*anyopaque) engine.Error!engine.Owned {
    const it: *AsyncIterator = @ptrCast(@alignCast(data.?));
    // The reader is the iterator's (held); its stream only while not released.
    if (!it.reader_hold.alive()) return error.OperationFailed;
    const realm = Realm.of(it.reader) catch return error.OperationFailed;
    // Step 3: Let promise be a new promise - handed out (step 6), the read
    // request only settles it (Deferred.takePromise).
    var deferred = Deferred.init(realm) catch return error.OperationFailed;
    const promise = deferred.takePromise();
    // Step 1: Let reader be iterator's reader.
    const reader = readerOf(it.reader) orelse {
        deferred.deinit();
        js.dispose(promise);
        return error.OperationFailed;
    };
    // Step 2 asserts the reader still has its stream; one released under the
    // iterator rejects instead.
    if (reader.stream == null) {
        if (realm.typeError("The iterator's reader was released")) |e| {
            defer js.dispose(e);
            deferred.reject(realm, e);
        } else |_| {}
        deferred.deinit();
        return .{ .value = promise.value };
    }
    const step = it.allocator.create(IterStep) catch {
        deferred.deinit();
        js.dispose(promise);
        return error.OutOfMemory;
    };
    step.* = .{ .allocator = it.allocator, .reader = it.reader, .deferred = deferred };
    // Steps 4-5: Perform ! ReadableStreamDefaultReaderRead(reader, readRequest).
    defaultReaderRead(realm, reader, .{ .ctx = step, .vtable = &iter_read_vtable });
    // Step 6: Return promise.
    return .{ .value = promise.value };
}

/// § 4.2.5 the asynchronous iterator return steps, given `arg`: a promise.
/// WebIDL then fulfills with `{ value: arg, done: true }`.
fn iteratorReturnSteps(data: ?*anyopaque, arg: runtime.JSValue) engine.Error!engine.Owned {
    const it: *AsyncIterator = @ptrCast(@alignCast(data.?));
    if (!it.reader_hold.alive()) return error.OperationFailed;
    const realm = Realm.of(it.reader) catch return error.OperationFailed;
    // Step 1: Let reader be iterator's reader.
    const reader_instance = it.reader;
    const reader = readerOf(reader_instance) orelse return error.OperationFailed;
    // Step 2 asserts the reader still has its stream; one already released
    // has nothing to cancel.
    if (reader.stream == null) {
        const resolved = realm.promiseResolvedWithUndefined() catch return error.OperationFailed;
        return .{ .value = resolved.value };
    }
    // Step 4: If iterator's prevent cancel is false:
    if (!it.prevent_cancel) {
        const reason: Value = .{ .value = arg, .realm = realm.ctx };
        // 4.1 Let result be ! ReadableStreamReaderGenericCancel(reader, arg).
        const result = readerGenericCancel(realm, reader, reason) catch return error.OperationFailed;
        // 4.2 Perform ! ReadableStreamDefaultReaderRelease(reader).
        defaultReaderRelease(realm, reader_instance);
        // 4.3 Return result.
        return .{ .value = result.value };
    }
    // Step 5: Perform ! ReadableStreamDefaultReaderRelease(reader).
    defaultReaderRelease(realm, reader_instance);
    // Step 6: Return a promise resolved with undefined.
    const resolved = realm.promiseResolvedWithUndefined() catch return error.OperationFailed;
    return .{ .value = resolved.value };
}

/// The read request of "get the next iteration result". It holds the reader,
/// not the iterator: the iterator object can be collected while its read is
/// pending.
const IterStep = struct {
    allocator: std.mem.Allocator,
    reader: *runtime.Instance,
    deferred: Deferred,

    fn finish(self: *IterStep) void {
        self.deferred.deinit();
        self.allocator.destroy(self);
    }

    fn resolveResult(self: *IterStep, realm: Realm, value: Value, done: bool) void {
        if (js.resultObject(realm, value, done, .iterator)) |r| {
            defer js.dispose(r);
            self.deferred.resolve(realm, r);
        } else |_| {}
    }

    // chunk steps: resolve promise with chunk - { value: chunk, done: false }.
    fn readChunk(ctx: *anyopaque, realm: Realm, chunk: Value) void {
        const self: *IterStep = @ptrCast(@alignCast(ctx));
        self.resolveResult(realm, chunk, false);
        self.finish();
    }

    // close steps: release the reader; resolve promise with end of iteration.
    fn readClose(ctx: *anyopaque, realm: Realm) void {
        const self: *IterStep = @ptrCast(@alignCast(ctx));
        defaultReaderRelease(realm, self.reader);
        if (realm.undefinedValue()) |undef| {
            self.resolveResult(realm, undef, true);
        } else |_| {}
        self.finish();
    }

    // error steps: release the reader; reject promise with e.
    fn readError(ctx: *anyopaque, realm: Realm, e: Value) void {
        const self: *IterStep = @ptrCast(@alignCast(ctx));
        defaultReaderRelease(realm, self.reader);
        self.deferred.reject(realm, e);
        self.finish();
    }

    fn readDrop(ctx: *anyopaque) void {
        const self: *IterStep = @ptrCast(@alignCast(ctx));
        self.finish();
    }

    /// Its promise is next()'s result: the reader traces it while the
    /// request waits in [[readRequests]] (RequestPromiseHooks).
    fn keepTraced(ctx: *anyopaque, reader: *runtime.Instance) void {
        const self: *IterStep = @ptrCast(@alignCast(ctx));
        self.deferred.keepCapabilityTraced(reader);
    }

    fn trace(ctx: *anyopaque, tracer: *engine.Tracer) void {
        const self: *IterStep = @ptrCast(@alignCast(ctx));
        self.deferred.traceCapability(tracer);
    }

    fn holdStrongly(ctx: *anyopaque) void {
        const self: *IterStep = @ptrCast(@alignCast(ctx));
        self.deferred.holdCapabilityStrongly();
    }

    const promise_hooks = RequestPromiseHooks{ .keep = keepTraced, .trace = trace, .hold_strongly = holdStrongly };
};

const iter_read_vtable = ReadRequest.VTable{
    .chunk = IterStep.readChunk,
    .close = IterStep.readClose,
    .err = IterStep.readError,
    .drop = IterStep.readDrop,
    .promise = &IterStep.promise_hooks,
};

// ============================================================================
// Engine-provided sources (CreateReadableStream for Zig callers)
// ============================================================================

/// A source whose start does nothing and whose pull and cancel resolve.
pub const noop_source = Source{ .ctx = null, .vtable = &noop_source_vtable };

const noop_source_vtable = Source.VTable{
    .start = struct {
        fn f(_: ?*anyopaque, realm: Realm, _: *runtime.Instance) js.Error!js.Completion {
            return .{ .normal = try realm.undefinedValue() };
        }
    }.f,
    .pull = struct {
        fn f(_: ?*anyopaque, realm: Realm, _: *runtime.Instance) js.Error!Value {
            return realm.promiseResolvedWithUndefined();
        }
    }.f,
    .cancel = struct {
        fn f(_: ?*anyopaque, realm: Realm, _: *runtime.Instance, _: Value) js.Error!Value {
            return realm.promiseResolvedWithUndefined();
        }
    }.f,
    .deinit = struct {
        fn f(_: ?*anyopaque, _: std.mem.Allocator) void {}
    }.f,
};
