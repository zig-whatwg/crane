//! A Profile's thread (lane conc1 B5c-1, GH #208; tmp/plans/conc1-design.md
//! section 13, [ruling conc1-35]): where what the Profile keeps runs its
//! timed work, apart from any one Browser - Chrome's browser process, whose
//! storage commit timers and memory-pressure listeners outlive each of a
//! BrowserContext's renderers.
//!
//! Two kinds of work, one at a time, on the one thread:
//! - the profile directory's commit timers (storage.profile.CommitTimer: a
//!   localStorage area's commit, the cookie jar's, the HTTP cache's), armed
//!   from any Browser's thread and run here once due. A callback runs with
//!   no lock of this thread held: one that takes its store's lock never
//!   nests inside this thread's, whose holders (`arm`) may hold a store's;
//! - the memory pressure the Profile's Browsers and its heap report
//!   (`relieve`): the Profile's HTTP cache gives memory back. A heap's
//!   pressure hook may call it from inside an allocation, so it only stores
//!   a level and wakes the thread - no lock, no allocation.
//!
//! Made and started by Profile.create, before any Browser; stopped at the
//! Profile's last release, after the profile directory's final flush: a
//! timer still armed then is dropped (its `drop`), the flush having written
//! what it would have.

const std = @import("std");
const invariant = @import("invariant");
const platform = @import("platform");
const runtime = @import("runtime");
const storage = @import("storage");

pub const ProfileThread = struct {
    /// A Profile's (runtime.BrowserScope.ScopeOwner): each Browser of the
    /// Profile reaches it through its scope, to report memory pressure.
    pub const scope_owner = .profile;

    allocator: std.mem.Allocator,
    /// Guards `timers`, `next_id` and `state`. Never held across a callback.
    mutex: std.Io.Mutex = .init,
    /// Bumped by every arm, relief and stop: the word the thread waits on.
    work: std.atomic.Value(u32) = .init(0),
    /// The pressure level to answer next (a MemoryPressureLevel's value; 0:
    /// none). Atomic: `relieve` takes no lock.
    pressure: std.atomic.Value(u8) = .init(0),
    timers: std.ArrayListUnmanaged(Timer) = .empty,
    next_id: u64 = 1,
    state: State = .idle,
    thread: ?platform.Thread = null,
    /// What the Profile does under pressure (Profile.create sets it before
    /// `start`): its HTTP cache gives memory back.
    on_pressure: ?OnPressure = null,

    const State = enum { idle, running, stopped };

    pub const OnPressure = struct {
        context: *anyopaque,
        call: *const fn (context: *anyopaque, level: platform.MemoryPressureLevel) void,
    };

    const Timer = struct {
        id: u64,
        due_ns: i128,
        run: *const fn (?*anyopaque) void,
        data: ?*anyopaque,
        drop: *const fn (?*anyopaque) void,
    };

    /// A BrowserScope supplement's init: no thread yet (`start`).
    pub fn init(allocator: std.mem.Allocator) ProfileThread {
        return .{ .allocator = allocator };
    }

    /// With the Profile's scope: stopped already at its last release; a
    /// Profile whose start failed stops it here.
    pub fn deinit(self: *ProfileThread) void {
        self.stop();
        self.timers.deinit(self.allocator);
    }

    /// Start the thread (Profile.create).
    pub fn start(self: *ProfileThread) platform.Error!void {
        lock(&self.mutex);
        invariant.assert(self.state == .idle, @src());
        self.state = .running;
        unlock(&self.mutex);
        self.thread = platform.spawnThread(.{ .name = .from("crane-profile"), .qos = .utility }, threadMain, self) catch |err| {
            lock(&self.mutex);
            self.state = .idle;
            unlock(&self.mutex);
            return err;
        };
    }

    /// Stop: nothing more runs, and the thread is joined; each timer still
    /// armed is dropped here. Stopping twice, or one never started, does
    /// nothing more.
    pub fn stop(self: *ProfileThread) void {
        lock(&self.mutex);
        if (self.state == .stopped) {
            unlock(&self.mutex);
            return;
        }
        self.state = .stopped;
        const left = self.timers;
        self.timers = .empty;
        unlock(&self.mutex);
        self.wake();
        if (self.thread) |thread| platform.joinThread(thread);
        self.thread = null;
        var dropped = left;
        for (dropped.items) |timer| timer.drop(timer.data);
        dropped.deinit(self.allocator);
    }

    /// The profile directory's commit timers, on this thread.
    pub fn commitTimer(self: *ProfileThread) storage.profile.CommitTimer {
        return .{ .context = self, .arm = arm, .cancel = cancel, .post = post };
    }

    /// Memory pressure at `level` (a Browser's platform event, the Profile
    /// heap's hook): answered on this thread. Any thread, inside an
    /// allocation too: an atomic store and a wake.
    pub fn relieve(self: *ProfileThread, level: platform.MemoryPressureLevel) void {
        if (level == .normal) return;
        const value: u8 = @backingInt(level);
        var seen = self.pressure.load(.acquire);
        while (seen < value) seen = self.pressure.cmpxchgWeak(seen, value, .acq_rel, .acquire) orelse break;
        self.wake();
    }

    /// The Profile heap's pressure hook (runtime.heap.Engine.pressure_hook):
    /// a partition passed 90% of its address space - answered as critical.
    pub fn heapPressure(context: *anyopaque, partition: runtime.heap.PartitionId) void {
        _ = partition;
        const self: *ProfileThread = @ptrCast(@alignCast(context));
        self.relieve(.critical);
    }

    fn selfOf(context: *anyopaque) *ProfileThread {
        return @ptrCast(@alignCast(context));
    }

    /// CommitTimer.arm: any thread. 0 when the thread has stopped (the
    /// caller still owns `data`).
    fn arm(context: *anyopaque, ms: u64, run: *const fn (?*anyopaque) void, data: ?*anyopaque, drop: *const fn (?*anyopaque) void) u64 {
        const self = selfOf(context);
        const due = @as(i128, platform.monotonicNow().ns) + @as(i128, ms) * std.time.ns_per_ms;
        lock(&self.mutex);
        if (self.state != .running) {
            unlock(&self.mutex);
            return 0;
        }
        const id = self.next_id;
        self.timers.append(self.allocator, .{ .id = id, .due_ns = due, .run = run, .data = data, .drop = drop }) catch {
            unlock(&self.mutex);
            return 0;
        };
        self.next_id += 1;
        unlock(&self.mutex);
        self.wake();
        return id;
    }

    /// CommitTimer.cancel: any thread; true only when it will never run.
    fn cancel(context: *anyopaque, id: u64) bool {
        const self = selfOf(context);
        lock(&self.mutex);
        defer unlock(&self.mutex);
        for (self.timers.items, 0..) |timer, i| if (timer.id == id) {
            _ = self.timers.swapRemove(i);
            return true;
        };
        return false;
    }

    /// CommitTimer.post: any thread; takes `data` whatever happens.
    fn post(context: *anyopaque, ms: u64, run: *const fn (?*anyopaque) void, data: ?*anyopaque, drop: *const fn (?*anyopaque) void) void {
        if (arm(context, ms, run, data, drop) == 0) drop(data);
    }

    fn wake(self: *ProfileThread) void {
        _ = self.work.fetchAdd(1, .release);
        futexIo().futexWake(u32, &self.work.raw, 1);
    }

    fn threadMain(context: ?*anyopaque) callconv(.c) void {
        const self: *ProfileThread = @ptrCast(@alignCast(context.?));
        while (true) {
            // The word first: work posted after the look below has bumped
            // it, and the wait returns at once.
            const seen = self.work.load(.acquire);
            const level = self.pressure.swap(0, .acq_rel);
            if (level != 0) if (self.on_pressure) |hook| hook.call(hook.context, @fromBackingInt(@intCast(level)));
            const now = @as(i128, platform.monotonicNow().ns);
            var due: ?Timer = null;
            var next_due: ?i128 = null;
            lock(&self.mutex);
            if (self.state == .stopped) {
                unlock(&self.mutex);
                return;
            }
            for (self.timers.items, 0..) |timer, i| {
                if (timer.due_ns <= now) {
                    due = self.timers.swapRemove(i);
                    break;
                }
                next_due = if (next_due) |n| @min(n, timer.due_ns) else timer.due_ns;
            }
            unlock(&self.mutex);
            if (due) |timer| {
                timer.run(timer.data);
                continue;
            }
            const timeout: std.Io.Timeout = if (next_due) |n| .{ .duration = .{ .raw = .fromNanoseconds(@intCast(@max(n - now, 0))), .clock = .awake } } else .none;
            futexIo().futexWaitTimeout(u32, &self.work.raw, seen, timeout) catch {};
        }
    }
};

fn lock(mutex: *std.Io.Mutex) void {
    std.Io.Threaded.mutexLockUncancelable(mutex);
}

fn unlock(mutex: *std.Io.Mutex) void {
    std.Io.Threaded.mutexUnlock(mutex);
}

/// The futex calls' `Io` (storage.StorageSequence's choice).
fn futexIo() std.Io {
    return std.Io.Threaded.global_single_threaded.io();
}

test "a Profile's thread runs a timer once due, on its own thread, and a cancelled one never; stop drops what is left" {
    var thread = ProfileThread.init(std.testing.allocator);
    defer thread.deinit();
    try thread.start();
    const Seen = struct {
        ran: std.atomic.Value(u32) = .init(0),
        dropped: std.atomic.Value(u32) = .init(0),
        fn run(data: ?*anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(data.?));
            _ = self.ran.fetchAdd(1, .acq_rel);
        }
        fn drop(data: ?*anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(data.?));
            _ = self.dropped.fetchAdd(1, .acq_rel);
        }
    };
    var soon: Seen = .{};
    var cancelled: Seen = .{};
    var never: Seen = .{};
    const timers = thread.commitTimer();
    try std.testing.expect(timers.arm(timers.context, 10, Seen.run, &soon, Seen.drop) != 0);
    const id = timers.arm(timers.context, 10, Seen.run, &cancelled, Seen.drop);
    try std.testing.expect(timers.cancel(timers.context, id));
    timers.post(timers.context, 60_000, Seen.run, &never, Seen.drop);
    var tries: usize = 0;
    while (soon.ran.load(.acquire) == 0 and tries < 500) : (tries += 1) std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
    try std.testing.expectEqual(@as(u32, 1), soon.ran.load(.acquire));
    thread.stop();
    try std.testing.expectEqual(@as(u32, 0), cancelled.ran.load(.acquire));
    try std.testing.expectEqual(@as(u32, 0), never.ran.load(.acquire));
    try std.testing.expectEqual(@as(u32, 1), never.dropped.load(.acquire));
    // Stopped: nothing is armed any more.
    try std.testing.expectEqual(@as(u64, 0), timers.arm(timers.context, 0, Seen.run, &never, Seen.drop));
}

test "a Profile's thread answers memory pressure on its own thread, the highest level asked" {
    var thread = ProfileThread.init(std.testing.allocator);
    defer thread.deinit();
    const Heard = struct {
        level: std.atomic.Value(u8) = .init(0),
        fn call(context: *anyopaque, level: platform.MemoryPressureLevel) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            self.level.store(@backingInt(level), .release);
        }
    };
    var heard: Heard = .{};
    thread.on_pressure = .{ .context = &heard, .call = Heard.call };
    try thread.start();
    thread.relieve(.critical);
    var tries: usize = 0;
    while (heard.level.load(.acquire) == 0 and tries < 500) : (tries += 1) std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
    try std.testing.expectEqual(@as(u8, @backingInt(platform.MemoryPressureLevel.critical)), heard.level.load(.acquire));
}
