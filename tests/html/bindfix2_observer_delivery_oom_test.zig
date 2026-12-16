//! ResizeObserver and IntersectionObserver free each entry exactly once on
//! every path out of out of memory in their delivery (lane bindfix2,
//! [ruling bindfix2-1]; lane leaks6 fixed the same for MutationObserver).
//!
//! Both made their entries into a sequence first
//! (engine.createSequenceOfPlatformObjects) and, when that failed, freed EVERY
//! entry - but wrapping goes entry by entry, and an entry wrapped before the
//! failure is the wrapper cache's, which frees it again when its wrapper goes:
//! a double free. MutationObserver's records had the same fault until leaks6
//! (freeUnwrapped). The observers now hand their entries to their generated
//! callback invokers, which convert the sequence in F's realm (WebIDL invoke
//! steps 5 and 10) and fail the call when a wrap fails; after the call, on
//! every path, only the entries still unwrapped are freed.
//!
//! The sweep, as leaks6's: forty observed targets, so their entries' wraps
//! need more than one of the wrapper cache's record chunks and some round's
//! failure lands between two wraps. Each round makes a fresh observer of all
//! forty, then fails the i-th allocation of the Browser's general memory from
//! there on - the rendering update, the gathering, the entries, the wraps, the
//! callback - and every one after it, until the round ends. The Browser
//! allocates from a FailingAllocator over a DebugAllocator, on its agent's
//! thread (AgentThreadFailures; another thread's from the DebugAllocator
//! alone): a double free is
//! the DebugAllocator's error report (or a crash), a dropped entry its leak
//! report at the end. Before the sweep, a control: forty entries delivered in
//! one call. After it, a fresh observer still delivers.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const Browser = @import("browser").Browser;
const loop_settle = @import("loop_settle.zig");
const give_up = @import("give_up");
const oom_round = @import("oom_round.zig");

const page_url = "https://bindfix2.test/page.html";
const targets = 40;

fn ignoreReport(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

fn evaluate(realm: runtime.Context, allocator: std.mem.Allocator, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, allocator, .{ .report = ignoreReport });
}

fn expectAnswer(realm: runtime.Context, allocator: std.mem.Allocator, source: []const u8, want: []const u8) !void {
    const got = try evaluate(realm, allocator, source);
    defer allocator.free(got);
    if (!std.mem.eql(u8, want, got)) std.debug.print("{s}\n  answered {s}\n", .{ source, got });
    try testing.expectEqualStrings(want, got);
}

const Kind = enum {
    resize,
    intersection,

    /// A fresh observer of every target, as `globalThis.o`.
    fn observeAll(kind: Kind) []const u8 {
        return switch (kind) {
            .resize => "globalThis.o = new ResizeObserver(entries => { calls++; seen += entries.length; }); targets.forEach(t => o.observe(t)); 'ok'",
            .intersection => "globalThis.o = new IntersectionObserver(entries => { calls++; seen += entries.length; }); targets.forEach(t => o.observe(t)); 'ok'",
        };
    }
};

fn page() []const u8 {
    comptime var html: []const u8 = "<!doctype html><body>";
    inline for (0..targets) |i| html = html ++ std.fmt.comptimePrint("<div style='width: {d}px; height: 10px'></div>", .{i + 1});
    return html;
}

/// The Browser's general memory (.host): an allocation on the agent's
/// thread - the sweep's, which makes the Browser and turns its loop - goes
/// through `failing`, which the rounds arm; any other thread's goes
/// straight to `parent`, the thread-safe DebugAllocator under it. Other
/// threads allocate from a Browser's general memory by contract - its
/// network thread's favicon fetch from the first settle on - and a
/// FailingAllocator counts and indexes with no lock (TSan: a data race in
/// FailingAllocator.free). Only the agent's thread fails, which is what the
/// rounds are for: the rendering update, the gathering, the entries, the
/// wraps and the callback all run there, and a round's i-th allocation is
/// then the same one run to run, as it was not while the network thread's
/// counted too. A mutex around the FailingAllocator would make its counts
/// safe, but still race oom_round's unlocked arm and disarm, and land a
/// round's failure on the network thread by timing.
const AgentThreadFailures = struct {
    failing: std.testing.FailingAllocator,
    parent: std.mem.Allocator,
    thread: std.Thread.Id,

    /// On the agent's thread.
    fn init(parent: std.mem.Allocator) AgentThreadFailures {
        return .{ .failing = .init(parent, .{}), .parent = parent, .thread = std.Thread.getCurrentId() };
    }

    /// Must not move once called: the allocator points into it.
    fn allocator(self: *AgentThreadFailures) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn route(ctx: *anyopaque) std.mem.Allocator {
        const self: *AgentThreadFailures = @ptrCast(@alignCast(ctx));
        return if (std.Thread.getCurrentId() == self.thread) self.failing.allocator() else self.parent;
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret: usize) ?[*]u8 {
        return route(ctx).rawAlloc(len, alignment, ret);
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) bool {
        return route(ctx).rawResize(memory, alignment, new_len, ret);
    }

    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) ?[*]u8 {
        return route(ctx).rawRemap(memory, alignment, new_len, ret);
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret: usize) void {
        route(ctx).rawFree(memory, alignment, ret);
    }
};

fn sweep(kind: Kind, rounds: usize) !void {
    var debug: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    var leaked = false;
    defer if (leaked) std.debug.print("the sweep's Browser leaked\n", .{});
    {
        var memory: AgentThreadFailures = .init(debug.allocator());
        const failing = &memory.failing;
        // The failures are injected through the allocator given to
        // Browser.init: the Browser's general memory is that allocator's
        // (.host) - the wrapper cache's records among it - and fails on the
        // agent's thread alone (AgentThreadFailures).
        const browser = try Browser.init(memory.allocator(), .{ .snapshot_path = "", .general_memory = .host });
        defer browser.deinit();
        try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const context = browser.current_context orelse return error.NoPage;
        try context.loadHTML(comptime page(), .{ .base_url = page_url });
        try loop_settle.settle(browser);
        // The realm of the initial about:blank document the load replaced
        // ends only once the collector takes it (the engine's detached
        // realms: protocol_realms realmCollected queues its end as a task),
        // and its end releases that document. A sweep that starts before
        // then has one of its rounds refuse that document's teardown push -
        // the round fails every allocation - which leaves it to the final
        // sweep, by design (refcount_teardown.settle), and the agent's end
        // reports it alive: not this test's subject. So the page settles
        // first: collected, and the realm's end run (GH #201: since every
        // loop sleeps, that collection came later, inside a round 8 times in
        // 50 under CPU starvation).
        try settleDetachedRealms(browser);
        const realm = browser.getRealm() orelse return error.NoRealm;
        const allocator = std.heap.c_allocator;

        try expectAnswer(realm, allocator, "globalThis.targets = [...document.querySelectorAll('div')]; globalThis.calls = 0; globalThis.seen = 0; String(targets.length)", std.fmt.comptimePrint("{d}", .{targets}));

        // The control: every target's entry, in one call.
        try expectAnswer(realm, allocator, kind.observeAll(), "ok");
        try loop_settle.settle(browser);
        try expectAnswer(realm, allocator, "calls + ',' + seen", std.fmt.comptimePrint("1,{d}", .{targets}));
        try expectAnswer(realm, allocator, "o.disconnect(); o = null; 'ok'", "ok");

        // Each round fails the i-th allocation from the observer's first
        // rendering update on, and every one after it, until that work has
        // run (oom_round: the next rendering update is a frame clock timer
        // the loop waits for). It was a 50 ms turn, which a loaded host
        // could end before the rendering update even began - a round that
        // failed nothing ended the sweep after two rounds (lane flakes4,
        // queue 92: "the sweep ended after 2 rounds").
        var round: usize = 0;
        while (round < rounds) : (round += 1) {
            try expectAnswer(realm, allocator, kind.observeAll(), "ok");
            const calls_before = try evaluate(realm, allocator, "String(calls)");
            defer allocator.free(calls_before);
            oom_round.arm(failing, round);
            oom_round.run(browser, failing);
            const induced = oom_round.disarm(failing);
            // A round that failed nothing ends the sweep only if it ran its
            // work: the observer delivered, one call more.
            if (!induced) {
                const calls_now = try evaluate(realm, allocator, "String(calls)");
                defer allocator.free(calls_now);
                const before_n = std.fmt.parseInt(usize, calls_before, 10) catch return error.RoundRanNothing;
                const now_n = std.fmt.parseInt(usize, calls_now, 10) catch return error.RoundRanNothing;
                if (now_n != before_n + 1) {
                    std.debug.print("round {d} failed nothing and delivered {d} call(s), not 1\n", .{ round, now_n - before_n });
                    return error.RoundRanNothing;
                }
            }
            // Whatever the round left pending is delivered now.
            try loop_settle.settle(browser);
            try expectAnswer(realm, allocator, "o.disconnect(); o = null; 'ok'", "ok");
            // A sweep past the last allocation fails nothing.
            if (!induced) break;
        } else return error.SweepDidNotEnd;
        if (round < 3) {
            std.debug.print("the sweep ended after {d} rounds\n", .{round});
            return error.SweepFailedNothing;
        }

        // After the sweep, a fresh observer still delivers every entry.
        try expectAnswer(realm, allocator, "calls = 0; seen = 0; 'ok'", "ok");
        try expectAnswer(realm, allocator, kind.observeAll(), "ok");
        try loop_settle.settle(browser);
        try expectAnswer(realm, allocator, "calls + ',' + seen", std.fmt.comptimePrint("1,{d}", .{targets}));
        try expectAnswer(realm, allocator, "o.disconnect(); o = null; 'ok'", "ok");
    }
    leaked = debug.deinit() == .leak;
    if (leaked) return error.Leaked;
}

/// Until the agent holds no detached realm: each collected by a full
/// collection and its end - a task of the loop - run. The give-up turns one
/// that never goes into a failure.
fn settleDetachedRealms(browser: *Browser) !void {
    const agent = browser.getAgent() orelse return error.NoAgent;
    const deadline: give_up.Deadline = .default();
    while (engine.heapStatistics(agent).detached_realm_count != 0) {
        if (deadline.expired()) return error.DetachedRealmNeverCollected;
        engine.requestGarbageCollection(agent);
        try loop_settle.settle(browser);
    }
}

fn onThread(kind: Kind) !void {
    const Run = struct {
        fn run(k: Kind, failure: *?anyerror) void {
            sweep(k, 2000) catch |err| {
                std.debug.print("the sweep failed: {s}\n", .{@errorName(err)});
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{ kind, &failure });
    thread.join();
    if (failure) |err| return err;
}

test "bindfix2 ResizeObserver: an out-of-memory delivery frees each entry once and drops none" {
    try onThread(.resize);
}

test "bindfix2 IntersectionObserver: an out-of-memory delivery frees each entry once and drops none" {
    try onThread(.intersection);
}
