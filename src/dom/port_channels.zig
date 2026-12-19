//! Message channels whose two ends may live on two threads.
//!
//! HTML's MessagePorts come in entangled pairs; each has a port message queue
//! and, once it is enabled, the event loop of the port's realm runs one task
//! per queued message (HTML 9.4.4). A port can be transferred to a realm of
//! another agent - a worker's, on a thread of its own (docs/instances.md,
//! "Decisions") - and its queue and entanglement go with it. So the state the
//! two ports share cannot belong to either port's thread: it is a `Channel`,
//! one per entangled pair, with one mutex for both ends - Blink keeps the
//! same split, a MessagePortDescriptor (the channel's end, which crosses
//! threads) beside the MessagePort object (which does not).
//!
//! An `End` is one side: its queue, whether the queue is enabled, and its
//! owner - the platform object that receives what arrives there (a
//! MessagePort; a Worker's implicit port), with the TaskSink of that object's
//! event loop. The owner is thread-affine: it is dereferenced only by tasks
//! run on its sink's thread. Every other field is the channel's, under its
//! mutex.
//!
//! - post: the message joins the peer end's queue; if the peer has an owner,
//!   is enabled and has no notification pending, a "has messages" task goes
//!   to the owner's sink. That task, on the owner's thread, hands the owner
//!   ONE message (HTML: one task per message) and posts itself again while
//!   more remain.
//! - ship (the transfer steps): the end's owner is unbound - its epoch moves
//!   on, so a notification already in flight finds nothing - and the end
//!   travels inside a PortMessage, to any thread.
//! - receive (the transfer-receiving steps): a new owner binds the end, its
//!   queue disabled until that owner enables it.
//! - disentangle: the channel is no longer entangled; the peer's owner, if
//!   any, gets a `close` task on its sink.
//! - discard: the end's holder lets it go - disentangled, its queue dropped.
//!
//! Lifetime: the channel counts one reference per end still held (by an
//! owner, or inside a message in flight) and one per task in flight. A task
//! that never runs is dropped by its sink, which releases its reference: no
//! notification outlives the loop it was posted to with anything of it.
//!
//! Everything a message carries is engine-neutral: the serialization's bytes,
//! the transferred ArrayBuffers' contents (copied), the transferred platform
//! objects' data holders (`TransferDataHolder`: channel ends - a port's own,
//! a stream's cross-realm transform's). Its memory is the channel's
//! allocator's, which must be thread-safe: the receiving thread frees what
//! the sending thread made.
//!
//! Which memory that is (`allocatorFor`; lane conc1 B6a-1, [ruling
//! conc1-45]): the channel must outlive the Browsers of both its ends, and
//! every message the Browser of neither. A Browser with no Profile keeps
//! both ends of each of its channels - nothing it makes reaches another
//! Browser - so its channels are its own heap's, as they always were. The
//! Browsers of a Profile share its shared workers (html
//! SharedWorkerManager), which outlive the Browser whose page made them: an
//! end - a SharedWorker's port, a MessageChannel's or a stream's port
//! transferred to the worker - may live on in the worker, or reach another
//! Browser through it, after its maker's Browser ended. So a Profile
//! Browser's channels are the Profile's heap's, every message on one is
//! serialized there (the MessagePort post message steps), and what a
//! message holds of its sender's memory is copied there: a Blob's data
//! (dom.blob_bytes.attachmentsForProfile, as BroadcastChannel's deliveries
//! since lane conc1 B4/B5a) and a transferred ImageBitmap's or
//! OffscreenCanvas's (`TransferDataHolder.rehome`). Chrome has no such edge:
//! a MessagePort is a mojo pipe, its messages copied into the receiving
//! process (mojo/public/cpp/bindings/message.h; Chromium, BSD-3: the
//! design, not the code).

const std = @import("std");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const TaskSink = runtime.TaskSink;
const image_bitmaps = @import("image_bitmaps.zig");
const browser_state = @import("browser_state.zig");

/// The memory a channel `realm` makes lives in (the file's header): its
/// Browser's Profile's heap when the Browser shares one, else the realm's
/// own - a Browser with no Profile is byte for byte as before.
pub fn allocatorFor(realm: runtime.Context) Allocator {
    // The realm's Browser's cache of the Profile's heap (GH #413, route A of
    // [ruling conc1-56]): its posts and deliveries on its own thread take no
    // lock; still the Profile's memory, which `sameMemory` compares by engine.
    return browser_state.profileMemoryOf(realm) orelse realm.allocator;
}

/// Whether memory of `a` and of `b` is one heap's - any general allocator
/// over one heap frees what another made (runtime.heap.general.engineOf) -
/// or the same allocator: what a message carries in `a` needs no copy to
/// live as long as memory of `b`.
pub fn sameMemory(a: Allocator, b: Allocator) bool {
    if (runtime.heap.general.engineOf(a)) |engine| return runtime.heap.general.engineOf(b) == engine;
    return a.ptr == b.ptr and a.vtable == b.vtable;
}

const log = std.log.scoped(.port_channels);

/// A transferred platform object's data holder (HTML 2.7.8
/// StructuredSerializeWithTransfer step 5.5: what its transfer steps put in
/// dataHolder, which its transfer-receiving steps take back in the receiving
/// realm). Every holder is free of any realm, agent or thread and crosses all
/// three inside a PortMessage - channel ends, or plain data:
/// - a MessagePort's own end (its port message queue and its entanglement,
///   HTML 9.4.3's transfer steps);
/// - a ReadableStream's or WritableStream's [[port]] (Streams 4.2.6 and 5.2.5
///   step 9: StructuredSerializeWithTransfer(port2, « port2 »), whose only
///   content is port2's own end - the other end of the channel its
///   cross-realm transform listens on);
/// - a TransformStream's [[readable]] and [[writable]] (Streams 6.2.5 steps
///   5-6), each a stream's holder;
/// - an ImageBitmap's bitmap data and an OffscreenCanvas's dimensions
///   (dom.image_bitmaps), in memory of the sending realm's allocator, or of
///   the message's (`rehome`).
/// HELD by whoever has it: received (`dom.transferables.receive`), or
/// discarded - its ends' entangled ports then hear `close`.
pub const TransferDataHolder = union(enum) {
    message_port: *End,
    readable_stream: *End,
    writable_stream: *End,
    transform_stream: struct { readable: *End, writable: *End },
    /// An ImageBitmap's [[BitmapData]] (HTML 8.11.2): plain pixels.
    image_bitmap: *image_bitmaps.Bitmap,
    /// An OffscreenCanvas's [[Width]], [[Height]], [[Language]] and
    /// [[Direction]] (HTML 4.12.5.3).
    offscreen_canvas: *image_bitmaps.CanvasHolder,

    /// The holder, in memory that lives as long as `allocator`'s - a
    /// message's, its channel's: an ImageBitmap's pixels and an
    /// OffscreenCanvas's dimensions made in the sending realm's memory are
    /// copied there, the originals freed (port_channels' header; [ruling
    /// conc1-45]). A channel end needs no copy: its channel is of the
    /// message's memory already (`allocatorFor`). On failure the holder is
    /// as it was.
    pub fn rehome(self: *TransferDataHolder, allocator: Allocator) error{OutOfMemory}!void {
        switch (self.*) {
            .image_bitmap => |bitmap| {
                if (sameMemory(bitmap.allocator, allocator)) return;
                const copy = try bitmap.clone(allocator);
                bitmap.destroy();
                self.* = .{ .image_bitmap = copy };
            },
            .offscreen_canvas => |canvas| {
                if (sameMemory(canvas.allocator, allocator)) return;
                const copy = try canvas.clone(allocator);
                canvas.destroy();
                self.* = .{ .offscreen_canvas = copy };
            },
            .message_port, .readable_stream, .writable_stream, .transform_stream => {},
        }
    }

    /// Let the holder go: no realm will receive it.
    pub fn discard(self: TransferDataHolder) void {
        switch (self) {
            .message_port, .readable_stream, .writable_stream => |end| end.discard(),
            .transform_stream => |sides| {
                sides.readable.discard();
                sides.writable.discard();
            },
            .image_bitmap => |bitmap| bitmap.destroy(),
            .offscreen_canvas => |holder| holder.destroy(),
        }
    }
};

/// One message on its way: what the message port post message steps
/// serialized (step 5), with the transferred platform objects' data
/// holders. OWNED by the queue it waits on, then by the receiver.
pub const PortMessage = struct {
    allocator: Allocator,
    /// The engine's serialization. Owned.
    serialized: []u8,
    /// Each transferred ArrayBuffer's contents, in transfer-list order. Owned.
    array_buffers: [][]u8,
    /// OWNED shared backing stores; safe to release on any drop thread.
    shared_memory: ?*runtime.SharedMemory = null,
    /// OWNED sidecar attachments (e.g. file-backed BlobData handles); safe to
    /// release on any drop thread.
    attachments: ?*runtime.SerializedAttachments = null,
    /// The transferred platform objects' data holders, in transfer-list order
    /// (StructuredSerializeWithTransfer's [[TransferDataHolders]]): held by
    /// this message until the receiver takes them (`takeHolders`), discarded
    /// with it otherwise.
    holders: []TransferDataHolder,

    /// A message of `result` (taken: its serialization and buffers - its
    /// platform object list is the caller's) and `holders` (taken).
    pub fn create(allocator: Allocator, result: *runtime.SerializedWithTransfer, holders: []TransferDataHolder) Allocator.Error!*PortMessage {
        const self = try allocator.create(PortMessage);
        self.* = .{
            .allocator = allocator,
            .serialized = result.serialized,
            .array_buffers = result.array_buffers,
            .shared_memory = result.shared_memory,
            .attachments = result.attachments,
            .holders = holders,
        };
        result.serialized = &.{};
        result.array_buffers = &.{};
        result.shared_memory = null;
        result.attachments = null;
        return self;
    }

    /// The bytes the message holds beyond itself: its serialization and the
    /// transferred ArrayBuffers' contents - what a suspended worker's hold
    /// budget charges it (`End.post`, GitHub #633).
    pub fn byteSize(self: *const PortMessage) u64 {
        var bytes: u64 = self.serialized.len;
        for (self.array_buffers) |contents| bytes += contents.len;
        return bytes;
    }

    /// The data holders, which the caller now holds (each one to receive or
    /// discard). OWNED slice (`allocator`).
    pub fn takeHolders(self: *PortMessage) []TransferDataHolder {
        const holders = self.holders;
        self.holders = &.{};
        return holders;
    }

    /// Free the message, discarding any data holder still in it.
    pub fn destroy(self: *PortMessage) void {
        for (self.holders) |holder| holder.discard();
        self.allocator.free(self.holders);
        self.allocator.free(self.serialized);
        for (self.array_buffers) |contents| self.allocator.free(contents);
        self.allocator.free(self.array_buffers);
        if (self.shared_memory) |memory| memory.release();
        if (self.attachments) |attachments| attachments.release();
        self.allocator.destroy(self);
    }
};

/// What an owner does with what reaches its end. Both run on the owner's
/// sink's thread, as tasks of its loop; `receiver` and `generation` are what
/// the owner bound (`Owner`).
pub const ReceiverHooks = struct {
    /// A message waits at the end: take it with `delivery.next()` - or not,
    /// when the receiver cannot run the task now (its document is not fully
    /// active); it stays queued then.
    deliver: *const fn (receiver: *anyopaque, generation: u64, delivery: *Delivery) void,
    /// The entangled end was disentangled (HTML "disentangle" step 4: fire
    /// `close` at the other port).
    closed: *const fn (receiver: *anyopaque, generation: u64) void,
};

/// The platform object an end delivers to, while one has it.
pub const Owner = struct {
    /// Its event loop's inbox. The end holds a reference while bound.
    sink: *TaskSink,
    /// Thread-affine: dereferenced only on `sink`'s thread, by the hooks.
    receiver: *anyopaque,
    /// The receiver's slab generation (or any stamp the hooks check): a
    /// collected receiver's slot can be reissued.
    generation: u64,
    hooks: *const ReceiverHooks,
    /// The receiver's relevant global when it is a Window, captured on the
    /// receiver's own thread as it binds the end
    /// (runtime.global_tasks.crossThreadGlobal); none for a worker's realm.
    /// Every task posted for this owner names it (runtime.CrossThreadTask.
    /// global): HTML's port message queue task is a global task of the
    /// port's relevant global - kept while the page is cached, dropped once
    /// it is gone. Copied by posters, never dereferenced but on the owner's
    /// thread, by its loop.
    global: runtime.global_tasks.CrossThreadGlobal = .none,
};

/// The end's state, read under the lock for a decision on the owner's thread
/// (a port's pending activity).
pub const EndState = struct {
    enabled: bool,
    entangled: bool,
    queued: usize,
};

pub const Channel = struct {
    allocator: Allocator,
    /// Protects every field of both ends and `entangled`. Never held across
    /// a post to a sink, a task's steps, or a message's destruction.
    mutex: std.Io.Mutex = .init,
    /// One per end still held, one per task in flight.
    refs: std.atomic.Value(u32) = .init(2),
    entangled: bool = true,
    ends: [2]End,

    /// A new channel, its two ends entangled and held by the caller (each
    /// to bind, or to discard).
    pub fn create(allocator: Allocator) Allocator.Error!*Channel {
        const self = try allocator.create(Channel);
        self.* = .{
            .allocator = allocator,
            .ends = .{ .{ .channel = self, .side = 0 }, .{ .channel = self, .side = 1 } },
        };
        return self;
    }

    pub fn end(self: *Channel, side: u1) *End {
        return &self.ends[side];
    }

    fn retain(self: *Channel) void {
        _ = self.refs.fetchAdd(1, .monotonic);
    }

    fn release(self: *Channel) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        // Both ends discarded and no task in flight: nothing can reach it.
        for (&self.ends) |*e| {
            invariant.assert(e.queue.items.len == 0, @src());
            invariant.assert(e.owner == null, @src());
            e.queue.deinit(self.allocator);
        }
        self.allocator.destroy(self);
    }

    fn lock(self: *Channel) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
    }

    fn unlock(self: *Channel) void {
        std.Io.Threaded.mutexUnlock(&self.mutex);
    }
};

pub const End = struct {
    channel: *Channel,
    side: u1,
    /// The port message queue of this end, oldest first.
    queue: std.ArrayListUnmanaged(*PortMessage) = .empty,
    /// Enabled by its owner's start() (or onmessage); a received end starts
    /// disabled.
    enabled: bool = false,
    owner: ?Owner = null,
    /// A "has messages" task is posted and has not run.
    notify_pending: bool = false,
    /// Moves on whenever the owner changes: a task posted for an earlier
    /// owner finds a different epoch and does nothing.
    epoch: u64 = 0,
    /// Discarded: the holder let it go, and it holds a reference no longer.
    discarded: bool = false,

    fn peer(self: *End) *End {
        return &self.channel.ends[1 - self.side];
    }

    /// Bind `owner` (HTML's transfer-receiving steps, or a new port on a
    /// fresh channel): it receives what arrives here from now on, once it
    /// enables the queue. Takes a reference to `owner.sink`.
    pub fn bind(self: *End, owner: Owner) void {
        const channel = self.channel;
        _ = owner.sink.retain();
        channel.lock();
        const previous = self.owner;
        self.owner = owner;
        self.epoch +%= 1;
        self.notify_pending = false;
        self.enabled = false;
        channel.unlock();
        if (previous) |old| old.sink.release();
    }

    /// The owner lets go of the end without discarding it - it is shipped
    /// (the transfer steps), or its realm ends. A notification in flight for
    /// it finds nothing.
    pub fn unbind(self: *End) void {
        const channel = self.channel;
        channel.lock();
        const previous = self.owner;
        self.owner = null;
        self.epoch +%= 1;
        self.notify_pending = false;
        channel.unlock();
        if (previous) |old| old.sink.release();
    }

    /// Enable the end's queue (start()): what waits there - and what arrives
    /// later - is delivered to its owner.
    pub fn enable(self: *End) void {
        const channel = self.channel;
        channel.lock();
        self.enabled = true;
        const notify = self.claimNotify();
        channel.unlock();
        if (notify) |n| n.send();
    }

    /// The message port post message steps' step 7, from this end: `message`
    /// joins the queue of the end this one is entangled with. Taken: a
    /// message with nowhere to go - the channel is not entangled - is freed.
    pub fn post(self: *End, message: *PortMessage) void {
        const channel = self.channel;
        channel.lock();
        if (!channel.entangled or self.discarded) {
            channel.unlock();
            message.destroy();
            return;
        }
        const target = self.peer();
        target.queue.append(channel.allocator, message) catch {
            channel.unlock();
            log.warn("out of memory queueing a message; dropped", .{});
            message.destroy();
            return;
        };
        // A worker its page's back/forward cache keeps suspended holds what
        // reaches its ends (GitHub #633, [ruling bfw2-3]): the message is
        // charged to its hold budget here, where the queue grows - a flood
        // posts one "has messages" task, so the sink alone would see one
        // item. Past the budget, its loop is woken to answer the trip. The
        // bound owner's sink is the end's (a reference) while the lock is
        // held; charging and waking take no lock.
        if (target.owner) |owner| {
            if (owner.sink.chargeHeld(runtime.task_sink.hold_item_bytes + message.byteSize())) owner.sink.notify();
        }
        const notify = target.claimNotify();
        channel.unlock();
        if (notify) |n| n.send();
    }

    /// HTML "disentangle", from this end: the channel is no longer entangled,
    /// and the other end's owner is told so from a task of its own loop (its
    /// `closed` hook; no `close` event since whatwg/html#13016).
    /// Messages already queued stay where they are.
    pub fn disentangle(self: *End) void {
        const channel = self.channel;
        channel.lock();
        if (!channel.entangled) {
            channel.unlock();
            return;
        }
        channel.entangled = false;
        const other = self.peer();
        var close: ?Notify = null;
        if (other.owner) |owner| {
            if (!other.discarded) close = .{ .channel = channel, .side = other.side, .epoch = other.epoch, .sink = owner.sink.retain(), .global = owner.global, .kind = .close };
        }
        if (close != null) channel.retain();
        channel.unlock();
        if (close) |n| n.send();
    }

    /// The holder lets the end go for good: disentangled, unbound, its queue
    /// dropped, and its reference on the channel released. Call once.
    pub fn discard(self: *End) void {
        self.disentangle();
        const channel = self.channel;
        channel.lock();
        invariant.assert(!self.discarded, @src());
        self.discarded = true;
        const previous = self.owner;
        self.owner = null;
        self.epoch +%= 1;
        self.notify_pending = false;
        var queue = self.queue;
        self.queue = .empty;
        channel.unlock();
        if (previous) |old| old.sink.release();
        for (queue.items) |message| message.destroy();
        queue.deinit(channel.allocator);
        channel.release();
    }

    /// Drop every message queued at this end ("terminate a worker" step 4:
    /// empty the port message queue).
    pub fn clearQueue(self: *End) void {
        const channel = self.channel;
        channel.lock();
        var queue = self.queue;
        self.queue = .empty;
        channel.unlock();
        for (queue.items) |message| message.destroy();
        queue.deinit(channel.allocator);
    }

    /// The end's state now, for a decision its owner makes on its own thread.
    pub fn state(self: *End) EndState {
        const channel = self.channel;
        channel.lock();
        defer channel.unlock();
        return .{ .enabled = self.enabled, .entangled = channel.entangled, .queued = self.queue.items.len };
    }

    /// Whether `other` is the end this one is entangled with.
    pub fn isEntangledWith(self: *End, other: *End) bool {
        if (other.channel != self.channel or other.side == self.side) return false;
        const channel = self.channel;
        channel.lock();
        defer channel.unlock();
        return channel.entangled;
    }

    /// Under the lock: if this end should be told it has messages, mark the
    /// notification pending and return it (sent after the unlock).
    fn claimNotify(self: *End) ?Notify {
        if (self.notify_pending or !self.enabled or self.discarded) return null;
        if (self.queue.items.len == 0) return null;
        const owner = self.owner orelse return null;
        self.notify_pending = true;
        self.channel.retain();
        return .{ .channel = self.channel, .side = self.side, .epoch = self.epoch, .sink = owner.sink.retain(), .global = owner.global, .kind = .messages };
    }
};

/// A delivery in progress: the owner's hook takes the next message from it.
pub const Delivery = struct {
    end: *End,
    epoch: u64,
    taken: bool = false,

    /// The next message for the receiver - null when the end is no longer
    /// its own (shipped, discarded) or has none. Taken: the receiver frees it
    /// (`PortMessage.destroy`).
    pub fn next(self: *Delivery) ?*PortMessage {
        if (self.taken) return null;
        const channel = self.end.channel;
        channel.lock();
        defer channel.unlock();
        if (self.end.epoch != self.epoch or self.end.queue.items.len == 0) return null;
        self.taken = true;
        return self.end.queue.orderedRemove(0);
    }
};

/// A task for an end's owner, posted to its sink: "has messages", or the
/// peer's `close`. Holds a channel reference and a sink reference.
const Notify = struct {
    channel: *Channel,
    side: u1,
    epoch: u64,
    sink: *TaskSink,
    /// The owner's Window, as it bound the end (`Owner.global`).
    global: runtime.global_tasks.CrossThreadGlobal,
    kind: enum { messages, close },

    /// Post the task (outside the channel's lock). A closed sink drops it.
    fn send(self: Notify) void {
        const sink = self.sink;
        defer sink.release();
        const task = self.channel.allocator.create(Notify) catch {
            log.warn("out of memory notifying a port; dropped", .{});
            drop(self);
            return;
        };
        task.* = self;
        // HTML 9.4.4: the port message queue's task is a task of the port's
        // relevant global - a global task of its Window, which the window
        // event loop runs while that Window's Document is fully active, keeps
        // with the page while the back/forward cache holds it, and drops
        // once the page is gone ("destroy a document" step 5). A dropped one
        // frees only its references (`dropTask`): what the owner holds for
        // its pending activity - a MessagePort's keep, a Worker's - ends with
        // its document's destruction, never with a task (MessagePort
        // disentangleIn, Worker endWorkersOf; Blink's MessagePort::
        // ContextDestroyed and DedicatedWorker::ContextDestroyed, and its
        // ActiveScriptWrappableManager ScriptWrappableIsActive, which keeps
        // no wrapper of a destroyed context; WebKit's MessagePort::stop and
        // Worker::stop - lane keepdrop1, GitHub #136).
        _ = sink.post(.{ .run = run, .drop = dropTask, .data = task, .source = .port_message_queue, .global = self.global.global, .global_generation = self.global.generation });
    }

    fn run(data: ?*anyopaque) void {
        const task: *Notify = @ptrCast(@alignCast(data.?));
        const self = task.*;
        self.channel.allocator.destroy(task);
        defer self.channel.release();
        const channel = self.channel;
        const end = &channel.ends[self.side];

        channel.lock();
        const owner = if (end.epoch == self.epoch) end.owner else null;
        channel.unlock();
        const current = owner orelse return;

        switch (self.kind) {
            .close => current.hooks.closed(current.receiver, current.generation),
            .messages => {
                var delivery: Delivery = .{ .end = end, .epoch = self.epoch };
                current.hooks.deliver(current.receiver, current.generation, &delivery);
                // One message per task: while more wait, the next task goes
                // out; a receiver that took none leaves the queue to the next
                // post or enable, as a task that could not run does.
                channel.lock();
                var again: ?Notify = null;
                if (end.epoch == self.epoch) {
                    end.notify_pending = false;
                    if (delivery.taken) again = end.claimNotify();
                }
                channel.unlock();
                if (again) |n| n.send();
            },
        }
    }

    /// The task will never run - its sink closed, or its owner's Window is
    /// gone - on any thread: its references go, and the end may be told
    /// again by a later owner. It touches no owner: whatever the owner held
    /// for its pending activity ended with its document (`send`).
    fn dropTask(data: ?*anyopaque) void {
        const task: *Notify = @ptrCast(@alignCast(data.?));
        const self = task.*;
        self.channel.allocator.destroy(task);
        // `sink` was released by `send`.
        self.channel.release();
    }

    /// `send` could not even make the task.
    fn drop(self: Notify) void {
        const channel = self.channel;
        if (self.kind == .messages) {
            channel.lock();
            const end = &channel.ends[self.side];
            if (end.epoch == self.epoch) end.notify_pending = false;
            channel.unlock();
        }
        channel.release();
    }
};

// Single-thread ownership tests: tests/dom/bf1_port_channel_ownership_test.zig.
