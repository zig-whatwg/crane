//! A connection's outbound FIFO, and a session's link to it.
//!
//! Everything a session sends - responses and events - is produced on the
//! thread of the target it belongs to (the devtools thread for the browser
//! target and tab targets, a Browser's thread for page targets) and appended
//! here; the connection's writer thread takes the messages in order and
//! writes them (tmp/plans/cdp-part1-design.md 2.2: "per-session order is
//! production order"). Chrome does the same through DevToolsSession's
//! client, which posts each message to the IO thread's socket in order
//! (content/browser/devtools/devtools_http_handler.cc, SendOverWebSocket).
//!
//! Both are reference counted: a Browser thread may still hold a session's
//! link after the connection has gone; what it sends then is dropped.

const std = @import("std");
const Allocator = std.mem.Allocator;

fn futexIo() std.Io {
    return std.Io.Threaded.global_single_threaded.io();
}

/// One queued write.
pub const Item = struct {
    /// OWNED (allocated with the queue's allocator).
    bytes: []u8,
    kind: Kind,

    pub const Kind = enum {
        /// A protocol message: the writer frames it for its transport (a
        /// WebSocket text frame, or the pipe's NUL terminator).
        message,
        /// Bytes written as they are (an HTTP response, a control frame).
        raw,
    };
};

/// What `takeAll` found besides the items.
pub const State = struct {
    /// Closed: the items were dropped; the writer stops.
    closed: bool,
    /// Finishing: write what was taken, then stop once nothing is left.
    finishing: bool,
};

/// A connection's outbound messages, oldest first. Any thread may push; one
/// thread (the connection's writer) takes.
pub const Outbound = struct {
    /// Thread-safe: messages are made on one thread and freed on another.
    allocator: Allocator,
    mutex: std.Io.Mutex = .init,
    queue: std.ArrayList(Item) = .empty,
    /// Set when the connection ends: pushes are dropped from then on.
    closed: bool = false,
    /// Set by `finish`: what is queued is written, later pushes dropped.
    finishing: bool = false,
    refs: std.atomic.Value(u32) = .init(1),
    /// Bumped by every push, `finish` and `close`: the futex word the writer
    /// waits on.
    wake: std.atomic.Value(u32) = .init(0),

    pub fn create(allocator: Allocator) Allocator.Error!*Outbound {
        const self = try allocator.create(Outbound);
        self.* = .{ .allocator = allocator };
        return self;
    }

    pub fn retain(self: *Outbound) *Outbound {
        _ = self.refs.fetchAdd(1, .monotonic);
        return self;
    }

    pub fn release(self: *Outbound) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        for (self.queue.items) |item| self.allocator.free(item.bytes);
        self.queue.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// Append a protocol message, which the queue OWNS from here (allocated
    /// with `allocator`). Dropped, and freed, once the connection is closing.
    pub fn push(self: *Outbound, message: []u8) void {
        self.pushItem(.{ .bytes = message, .kind = .message });
    }

    /// Append bytes written as they are (OWNED, as `push`).
    pub fn pushRaw(self: *Outbound, bytes: []u8) void {
        self.pushItem(.{ .bytes = bytes, .kind = .raw });
    }

    fn pushItem(self: *Outbound, item: Item) void {
        self.pushItemUnless(null, item);
    }

    /// `push` for a session's link (`SessionLink.send`): dropped, and freed,
    /// once `ended` is set too. Read under the queue's lock, which
    /// `SessionLink.end` sets it under, so the message is queued before
    /// anything the ending thread queues after the end, or not at all
    /// (GH #613: an answer queued after its session's detachedFromTarget).
    fn pushLinked(self: *Outbound, ended: *const std.atomic.Value(bool), message: []u8) void {
        self.pushItemUnless(ended, .{ .bytes = message, .kind = .message });
    }

    fn pushItemUnless(self: *Outbound, ended: ?*const std.atomic.Value(bool), item: Item) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        const link_ended = if (ended) |flag| flag.load(.acquire) else false;
        if (self.closed or self.finishing or link_ended) {
            std.Io.Threaded.mutexUnlock(&self.mutex);
            self.allocator.free(item.bytes);
            return;
        }
        self.queue.append(self.allocator, item) catch {
            std.Io.Threaded.mutexUnlock(&self.mutex);
            // Out of memory: the message is lost, as a write that failed is.
            self.allocator.free(item.bytes);
            return;
        };
        std.Io.Threaded.mutexUnlock(&self.mutex);
        self.wakeWriter();
    }

    fn wakeWriter(self: *Outbound) void {
        _ = self.wake.fetchAdd(1, .release);
        futexIo().futexWake(u32, &self.wake.raw, 1);
    }

    /// The writer: move every queued item into `out` (in order; the caller
    /// owns them) and say whether the queue is closing.
    pub fn takeAll(self: *Outbound, out: *std.ArrayList(Item)) Allocator.Error!State {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        try out.appendSlice(self.allocator, self.queue.items);
        self.queue.clearRetainingCapacity();
        return .{ .closed = self.closed, .finishing = self.finishing };
    }

    /// The writer, with nothing to write: block until a push, `finish`,
    /// `close`, or `timeout_ns` (null: none). Spurious returns are allowed.
    pub fn wait(self: *Outbound, timeout_ns: ?u64) void {
        const seen = self.wake.load(.acquire);
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        const ready = self.queue.items.len != 0 or self.closed or self.finishing;
        std.Io.Threaded.mutexUnlock(&self.mutex);
        if (ready) return;
        const timeout: std.Io.Timeout = if (timeout_ns) |ns| .{ .duration = .{
            .raw = .fromNanoseconds(ns),
            .clock = .awake,
        } } else .none;
        futexIo().futexWaitTimeout(u32, &self.wake.raw, seen, timeout) catch {};
    }

    /// Write what is queued, then end (an HTTP response, a Browser.close
    /// reply before the process ends). Later pushes are dropped.
    pub fn finish(self: *Outbound) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        self.finishing = true;
        std.Io.Threaded.mutexUnlock(&self.mutex);
        self.wakeWriter();
    }

    /// The connection ended: drop what is queued and every later push.
    pub fn close(self: *Outbound) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        self.closed = true;
        for (self.queue.items) |item| self.allocator.free(item.bytes);
        self.queue.clearRetainingCapacity();
        std.Io.Threaded.mutexUnlock(&self.mutex);
        self.wakeWriter();
    }

    pub fn isClosed(self: *Outbound) bool {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.closed;
    }
};

/// What a session sends through: its connection's FIFO and its id (empty for
/// the browser session, which messages name by leaving "sessionId" out).
/// Reference counted, so a `Reply` kept by a handler stays valid after the
/// session has ended - its answer is then dropped.
pub const SessionLink = struct {
    allocator: Allocator,
    outbound: *Outbound,
    id_buffer: [32]u8 = undefined,
    id_len: u8 = 0,
    /// Set when the session detaches: nothing more is sent.
    ended: std.atomic.Value(bool) = .init(false),
    /// True only for an in-process client (`LocalLink`: Crane's MCP server);
    /// never set for WebSocket or pipe CDP clients.
    is_local: bool = false,
    refs: std.atomic.Value(u32) = .init(1),
    /// A page half's link (GH #420): the ids of the commands the devtools
    /// thread sent through it that have no answer yet, in the order they
    /// were sent (`expect`), each forgotten when its answer passes `send`.
    /// What is left when the page's renderer crashes is Chrome's
    /// DevToolsSession pending_messages_ at RenderProcessExited: answered
    /// "Target crashed" when the tab is reloaded (devtools_session.cc
    /// ClearPendingMessages). Under `expect_lock`; empty unless `tracks`.
    tracks: bool = false,
    expect_lock: std.Io.Mutex = .init,
    expected: std.ArrayListUnmanaged(i64) = .empty,

    pub fn create(allocator: Allocator, outbound: *Outbound, session_id: []const u8) Allocator.Error!*SessionLink {
        std.debug.assert(session_id.len <= 32);
        const self = try allocator.create(SessionLink);
        self.* = .{ .allocator = allocator, .outbound = outbound.retain() };
        @memcpy(self.id_buffer[0..session_id.len], session_id);
        self.id_len = @intCast(session_id.len);
        return self;
    }

    pub fn retain(self: *SessionLink) *SessionLink {
        _ = self.refs.fetchAdd(1, .monotonic);
        return self;
    }

    pub fn release(self: *SessionLink) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        self.expected.deinit(self.allocator);
        self.outbound.release();
        self.allocator.destroy(self);
    }

    pub fn sessionId(self: *const SessionLink) []const u8 {
        return self.id_buffer[0..self.id_len];
    }

    /// Send `message` (OWNED, allocated with `allocator`) unless the
    /// session has ended. A tracking link forgets the id a response answers
    /// (`expected`); an ended link forgets nothing.
    pub fn send(self: *SessionLink, message: []u8) void {
        if (self.ended.load(.acquire)) {
            self.allocator.free(message);
            return;
        }
        if (self.tracks) if (responseId(message)) |id| self.answered(id);
        self.outbound.pushLinked(&self.ended, message);
    }

    /// Any thread, before the command goes to whoever answers it: `id`
    /// awaits its answer on this link. A no-op unless `tracks`. False when
    /// there was no memory to note it (the command is answered as ever; a
    /// crash then leaves it unanswered).
    pub fn expect(self: *SessionLink, id: i64) bool {
        if (!self.tracks) return true;
        std.Io.Threaded.mutexLockUncancelable(&self.expect_lock);
        defer std.Io.Threaded.mutexUnlock(&self.expect_lock);
        self.expected.append(self.allocator, id) catch return false;
        return true;
    }

    /// `id`'s answer will not come through this link (it went elsewhere).
    pub fn answered(self: *SessionLink, id: i64) void {
        std.Io.Threaded.mutexLockUncancelable(&self.expect_lock);
        defer std.Io.Threaded.mutexUnlock(&self.expect_lock);
        for (self.expected.items, 0..) |e, i| if (e == id) {
            _ = self.expected.orderedRemove(i);
            return;
        };
    }

    /// The ids still awaiting an answer, in the order they were expected,
    /// moved to `out` (allocated with `allocator`); none are left here.
    pub fn takeExpected(self: *SessionLink, allocator: Allocator, out: *std.ArrayListUnmanaged(i64)) Allocator.Error!void {
        std.Io.Threaded.mutexLockUncancelable(&self.expect_lock);
        defer std.Io.Threaded.mutexUnlock(&self.expect_lock);
        try out.appendSlice(allocator, self.expected.items);
        self.expected.clearRetainingCapacity();
    }

    /// The id of the response `message` is - Crane's encoders and V8's
    /// inspector both write a response's "id" first - or null for an event.
    pub fn responseId(message: []const u8) ?i64 {
        const prefix = "{\"id\":";
        if (!std.mem.startsWith(u8, message, prefix)) return null;
        var stop: usize = prefix.len;
        if (stop < message.len and message[stop] == '-') stop += 1;
        while (stop < message.len and std.ascii.isDigit(message[stop])) stop += 1;
        return std.fmt.parseInt(i64, message[prefix.len..stop], 10) catch null;
    }

    /// Nothing more is sent. Set under the queue's lock, where `send`
    /// reads it as it queues: a message another thread sends is queued
    /// before what this thread queues after the end - the detachedFromTarget
    /// that follows a page half's end - or dropped (GH #613).
    pub fn end(self: *SessionLink) void {
        std.Io.Threaded.mutexLockUncancelable(&self.outbound.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.outbound.mutex);
        self.ended.store(true, .release);
    }
};

test "pushed messages come out in order and a closed queue drops pushes" {
    const out = try Outbound.create(std.testing.allocator);
    defer out.release();
    out.push(try std.testing.allocator.dupe(u8, "one"));
    out.pushRaw(try std.testing.allocator.dupe(u8, "two"));
    var taken: std.ArrayList(Item) = .empty;
    defer {
        for (taken.items) |m| std.testing.allocator.free(m.bytes);
        taken.deinit(std.testing.allocator);
    }
    const state = try out.takeAll(&taken);
    try std.testing.expect(!state.closed and !state.finishing);
    try std.testing.expectEqual(@as(usize, 2), taken.items.len);
    try std.testing.expectEqualStrings("one", taken.items[0].bytes);
    try std.testing.expectEqual(Item.Kind.raw, taken.items[1].kind);
    out.close();
    out.push(try std.testing.allocator.dupe(u8, "late"));
    var after: std.ArrayList(Item) = .empty;
    defer after.deinit(std.testing.allocator);
    try std.testing.expect((try out.takeAll(&after)).closed);
    try std.testing.expectEqual(@as(usize, 0), after.items.len);
}

test "finish keeps what is queued and drops later pushes" {
    const out = try Outbound.create(std.testing.allocator);
    defer out.release();
    out.push(try std.testing.allocator.dupe(u8, "reply"));
    out.finish();
    out.push(try std.testing.allocator.dupe(u8, "late"));
    var taken: std.ArrayList(Item) = .empty;
    defer {
        for (taken.items) |m| std.testing.allocator.free(m.bytes);
        taken.deinit(std.testing.allocator);
    }
    const state = try out.takeAll(&taken);
    try std.testing.expect(state.finishing);
    try std.testing.expectEqual(@as(usize, 1), taken.items.len);
}

test "a session link outlives its session; an ended link sends nothing" {
    const out = try Outbound.create(std.testing.allocator);
    defer out.release();
    const link = try SessionLink.create(std.testing.allocator, out, "ABC");
    const kept = link.retain();
    link.release();
    try std.testing.expectEqualStrings("ABC", kept.sessionId());
    kept.end();
    kept.send(try std.testing.allocator.dupe(u8, "dropped"));
    kept.release();
    var taken: std.ArrayList(Item) = .empty;
    defer taken.deinit(std.testing.allocator);
    _ = try out.takeAll(&taken);
    try std.testing.expectEqual(@as(usize, 0), taken.items.len);
}

test "a link ended on one thread while another sends on it: what it sent is queued before what the ending thread queues next, or not at all (GH #613)" {
    const Sender = struct {
        fn run(link: *SessionLink, started: *std.atomic.Value(bool)) void {
            started.store(true, .release);
            for (0..64) |i| {
                const message = std.fmt.allocPrint(std.testing.allocator, "{{\"id\":{d},\"result\":{{}}}}", .{i}) catch return;
                link.send(message);
            }
        }
    };
    for (0..200) |_| {
        const out = try Outbound.create(std.testing.allocator);
        defer out.release();
        const link = try SessionLink.create(std.testing.allocator, out, "S");
        defer link.release();
        var started: std.atomic.Value(bool) = .init(false);
        const sender = try std.Thread.spawn(.{}, Sender.run, .{ link, &started });
        while (!started.load(.acquire)) std.atomic.spinLoopHint();
        // The devtools thread's detach: the page half's link ends, then the
        // event is queued.
        link.end();
        out.push(try std.testing.allocator.dupe(u8, "detachedFromTarget"));
        sender.join();
        var taken: std.ArrayList(Item) = .empty;
        defer {
            for (taken.items) |m| std.testing.allocator.free(m.bytes);
            taken.deinit(std.testing.allocator);
        }
        _ = try out.takeAll(&taken);
        try std.testing.expectEqualStrings("detachedFromTarget", taken.items[taken.items.len - 1].bytes);
    }
}

test "a tracking link forgets each id its response answers, keeps the rest in order, and an ended link forgets nothing (GH #420)" {
    const out = try Outbound.create(std.testing.allocator);
    defer out.release();
    const link = try SessionLink.create(std.testing.allocator, out, "S");
    defer link.release();
    link.tracks = true;
    for ([_]i64{ 3, 4, 5, 6 }) |id| try std.testing.expect(link.expect(id));
    link.send(try std.testing.allocator.dupe(u8, "{\"id\":4,\"result\":{},\"sessionId\":\"S\"}"));
    // An event naming an id of its own answers nothing.
    link.send(try std.testing.allocator.dupe(u8, "{\"method\":\"Runtime.executionContextCreated\",\"params\":{\"context\":{\"id\":5}}}"));
    link.end();
    link.send(try std.testing.allocator.dupe(u8, "{\"id\":6,\"result\":{}}"));
    var left: std.ArrayListUnmanaged(i64) = .empty;
    defer left.deinit(std.testing.allocator);
    try link.takeExpected(std.testing.allocator, &left);
    try std.testing.expectEqualSlices(i64, &.{ 3, 5, 6 }, left.items);
    var taken: std.ArrayList(Item) = .empty;
    defer {
        for (taken.items) |m| std.testing.allocator.free(m.bytes);
        taken.deinit(std.testing.allocator);
    }
    _ = try out.takeAll(&taken);
    try std.testing.expectEqual(@as(usize, 2), taken.items.len);
}
