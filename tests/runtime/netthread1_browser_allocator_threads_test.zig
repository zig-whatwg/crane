//! The Browser's allocator, called from its network thread (lane netthread1,
//! [ruling netthread1-1] condition (a)).
//!
//! The network thread allocates through its NetworkContext's allocator,
//! which is the BrowserScope's - and Browser.init makes that the WINDOW
//! agent's cache allocator (`scope.useGeneralAllocator(window_cache
//! .allocator())`). So one AgentCache's allocator is called at once by its
//! owner thread, the window agent's (the cache, no lock), and by the network
//! thread (heap.general's agentAlloc / agentFree on a thread that is not the
//! owner: the engine's shared path, under each partition's lock). Blocks cross
//! both ways: a response body the network thread received is freed by the
//! agent once it has handed it on, and what the agent gave the thread (a
//! request's copy) is freed there. A body grows as it arrives, so growth in
//! place (a bytes large run's resize) and moves happen on both threads too.
//!
//! hard1b_general_engine_test.zig proves the engine's own allocator across
//! threads and two caches freeing each other's blocks; this is the third
//! shape - ONE cache's allocator from two threads at once. Under
//! ThreadSanitizer a race on a span entry, a bucket list or the cache is a
//! report; in every build the heap's own checks (`.report`) must name no
//! violation and the leak report no block.
//!
//! Like hard1b's tests it needs a rung with general pools (the full one); a
//! smaller rung keeps general memory on the host allocator and skips here.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const BrowserScope = runtime.BrowserScope;
const heap = runtime.heap;

fn generalEngine(scope: *BrowserScope) !*heap.Engine {
    const engine = try scope.heapEngine();
    if (!engine.heap.general_pools) return error.SkipZigTest;
    return engine;
}

/// Blocks one side hands the other to free, behind a lock - the shape of
/// the network thread's Exchange: what one thread made and the other frees.
const Handoff = struct {
    mutex: std.Io.Mutex = .init,
    bytes: std.ArrayListUnmanaged([]u8) = .empty,
    words: std.ArrayListUnmanaged([]usize) = .empty,
    /// The giving side is done: once the lists are empty, nothing more comes.
    closed: std.atomic.Value(bool) = .init(false),

    fn give(self: *Handoff, b: []u8, w: []usize) !void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        try self.bytes.append(testing.allocator, b);
        try self.words.append(testing.allocator, w);
    }

    /// Free, with `allocator`, everything handed over so far. Whether the
    /// giver has finished and nothing is left.
    fn drain(self: *Handoff, allocator: std.mem.Allocator) bool {
        const closed = self.closed.load(.acquire);
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        var bytes = self.bytes;
        var words = self.words;
        self.bytes = .empty;
        self.words = .empty;
        std.Io.Threaded.mutexUnlock(&self.mutex);
        for (bytes.items) |b| allocator.free(b);
        for (words.items) |w| allocator.free(w);
        const empty = bytes.items.len == 0 and words.items.len == 0;
        bytes.deinit(testing.allocator);
        words.deinit(testing.allocator);
        return closed and empty;
    }

    fn deinit(self: *Handoff) void {
        self.bytes.deinit(testing.allocator);
        self.words.deinit(testing.allocator);
    }
};

/// One side's work: `rounds` times, a body grown piece by piece (small
/// pieces, then a large run, now and then past a megabyte), a few records,
/// half of it handed to the other side and half freed here; and whatever
/// the other side handed over, freed here.
const Side = struct {
    allocator: std.mem.Allocator,
    give_to: *Handoff,
    take_from: *Handoff,
    rounds: usize,
    seed: u64,
    failed: ?anyerror = null,

    fn run(self: *Side) void {
        self.work() catch |err| {
            self.failed = err;
        };
        self.give_to.closed.store(true, .release);
        while (!self.take_from.drain(self.allocator)) std.Thread.yield() catch {};
    }

    fn work(self: *Side) !void {
        var prng: std.Random.DefaultPrng = .init(self.seed);
        const random = prng.random();
        var piece: [4096]u8 = undefined;
        for (0..self.rounds) |round| {
            // A body as the network thread collects one: appended to as it
            // arrives, growing in place where it can.
            var body: std.ArrayListUnmanaged(u8) = .empty;
            errdefer body.deinit(self.allocator);
            const pieces = 1 + random.uintLessThan(usize, if (round % 16 == 15) 400 else 24);
            for (0..pieces) |_| {
                const n = 1 + random.uintLessThan(usize, piece.len);
                @memset(piece[0..n], @truncate(round));
                try body.appendSlice(self.allocator, piece[0..n]);
            }
            const bytes = try body.toOwnedSlice(self.allocator);
            errdefer self.allocator.free(bytes);
            // A record of pointers' size (the objects partition).
            const words = try self.allocator.alloc(usize, 1 + random.uintLessThan(usize, 64));
            errdefer self.allocator.free(words);
            @memset(words, round);
            if (round % 2 == 0) {
                try self.give_to.give(bytes, words);
            } else {
                self.allocator.free(bytes);
                self.allocator.free(words);
            }
            _ = self.take_from.drain(self.allocator);
        }
    }
};

test "one agent cache's allocator called at once by its owner and by the network thread, blocks freed both ways: no violation, nothing left" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try generalEngine(&scope);
    engine.checks = .report;
    // The window agent's cache, attached on this thread as Browser.init
    // attaches it on the Browser's: this thread is its owner.
    const cache = try engine.attachAgent();
    var attached = true;
    defer if (attached) engine.detachAgent(cache);
    const browser_allocator = cache.allocator();

    var to_agent: Handoff = .{};
    defer to_agent.deinit();
    var to_network: Handoff = .{};
    defer to_network.deinit();
    const rounds = 600;
    var network: Side = .{ .allocator = browser_allocator, .give_to = &to_agent, .take_from = &to_network, .rounds = rounds, .seed = 0x6e6574 };
    var agent: Side = .{ .allocator = browser_allocator, .give_to = &to_network, .take_from = &to_agent, .rounds = rounds, .seed = 0x6167656e74 };

    const thread = try std.Thread.spawn(.{}, Side.run, .{&network});
    agent.run();
    thread.join();

    try testing.expectEqual(@as(?anyerror, null), network.failed);
    try testing.expectEqual(@as(?anyerror, null), agent.failed);
    try testing.expectEqual(@as(?heap.Violation, null), engine.takeViolation());
    // The cache's own free lists hold blocks for its next allocations: let
    // them go before counting what is left (hard1b's agents detach first too).
    engine.detachAgent(cache);
    attached = false;
    const Count = struct {
        fn line(_: void, _: heap.LeakLine) void {}
    };
    try testing.expectEqual(@as(usize, 0), engine.leakReport({}, Count.line));
}
