//! The observers' out-of-memory delivery sweep (bindfix2_observer_delivery_
//! oom_test.zig, whose rounds this repeats) with every frame of every round a
//! long animation frame, so "queue a long animation frame entry" checks the
//! frame's style and layout stack (Long Animation Frames, its step 1's
//! assertion; src/dom/frame_timing.zig queueLongAnimationFrameEntry) and makes
//! the frame's entry, scripts and all, under out of memory. A failure path that
//! opens a user callback's pending script (LoAF "record timing info for user
//! callback": "script" pushed) and returns before the checkpoint that
//! finishes it leaves "script" on the stack; with short frames nothing reads
//! the stack, so the bindfix2 sweep passed while lane geo2's macOS gate
//! (5a4fac189, loaded, longer frames) crashed in it once. This sweep found
//! GitHub #554 (a callback's entry point opened before its arguments
//! converted) and #555 (PerformanceLongAnimationFrameTiming.create freed its
//! scripts twice when initializeEntry failed).
//!
//! The frames are long on the Browser's virtual clock (GitHub #558, #573): a
//! built-in the test defines, `advanceClock(ms)`, moves the clock while a
//! script runs, as real time moves under a long script, so a frame is long
//! and its scripts listed (5 ms or more: #555 needs a frame with scripts)
//! with no real time passing. They were spun in real time (150 million
//! additions in each animation frame callback): 100 ms a frame on the
//! fastest host, so a round per allocation took minutes.
//!
//! Each round runs a BOUNDED chain of three frames: the frame of the
//! observer's delivery (ResizeObserver's in its rendering update,
//! IntersectionObserver's computed there), the frame its notify task lands
//! in, and one more. Each frame's animation frame callback moves the clock 60
//! ms and, until the third, requests the next frame and queues a timer that
//! moves the clock 60 ms before that frame's rendering update - so a frame
//! is long when either ran with memory, whatever failed before it. Then the
//! loop goes idle and the round ends (oom_round.run). The chain this sweep
//! had re-armed itself until the round ended, and every long frame
//! allocates (its entry), so every round failed some later frame's
//! allocation: no round ever failed nothing, and the sweep could never end
//! (measured: 2000 rounds, SweepDidNotEnd). A chain whose
//! requestAnimationFrame failed under out of memory also stayed dead with
//! its flag set, so every later round ran short frames, silently. Now every
//! round starts its own chain and checks that it did, and a round that fails
//! nothing must have run the whole chain: three frames, each long, and one
//! delivery.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const html = @import("html");
const platform = @import("platform");
const Browser = @import("browser").Browser;
const give_up = @import("give_up");
const loop_settle = @import("loop_settle.zig");
const oom_round = @import("oom_round.zig");
const AgentThreadFailures = @import("agent_thread_failures.zig").AgentThreadFailures;

const is_testing = std.mem.eql(u8, platform.name, "testing");

const page_url = "https://geo2-loaf.test/page.html";
const targets = 40;

/// The frames of a round's chain.
const chain_frames = 3;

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

/// `advanceClock(ms)`: the testing platform's advanceClock for the Browser
/// whose platform state is `data`, from inside a script. It allocates
/// nothing, so it cannot fail under the sweep's failures.
fn advanceSteps(data: ?*anyopaque, args: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    const browser_platform: *platform.BrowserPlatform = @ptrCast(@alignCast(data.?));
    if (args.len == 0) return runtime.EngineError.TypeError;
    const ms = switch (args[0]) {
        .number => |n| n,
        else => return runtime.EngineError.TypeError,
    };
    if (!(ms > 0) or ms > 1_000) return runtime.EngineError.TypeError;
    platform.adapter.advanceClock(browser_platform, @intFromFloat(ms * std.time.ns_per_ms));
    return .undefined;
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
    comptime var markup: []const u8 = "<!doctype html><body>";
    inline for (0..targets) |i| markup = markup ++ std.fmt.comptimePrint("<div style='width: {d}px; height: 10px'></div>", .{i + 1});
    return markup;
}

/// The chain: `startFrames()` requests its first frame (answering the
/// request's id); each frame's callback counts itself in `frames`, moves the
/// clock 60 ms (a listed script: the frame long from its rendering update's
/// animation frame callbacks on) and, until the chain's last frame, requests
/// the next and queues `stretch`, a timer that moves the clock 60 ms in a
/// task before that frame's rendering update (the frame long from there on).
const chain_script = std.fmt.comptimePrint(
    \\globalThis.frames = 0;
    \\globalThis.framesLeft = 0;
    \\globalThis.stretch = () => advanceClock(60);
    \\globalThis.frame = () => {{
    \\  frames++;
    \\  advanceClock(60);
    \\  if (--framesLeft > 0) {{ requestAnimationFrame(frame); setTimeout(stretch, 0); }}
    \\}};
    \\globalThis.startFrames = () => {{ framesLeft = {d}; return requestAnimationFrame(frame); }};
    \\'ok'
, .{chain_frames});

/// A round's chain, with memory: every frame long, with its callback a listed
/// script - what the sweep's frames rest on (a clock the frames do not read
/// would make none long).
const expect_long_frames = blk: {
    var text: []const u8 = std.fmt.comptimePrint("{d}", .{chain_frames});
    for (0..chain_frames) |_| text = text ++ ",true";
    break :blk text;
};

fn sweep(kind: Kind, rounds: usize) !void {
    var debug: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    var leaked = false;
    defer if (leaked) std.debug.print("the sweep's Browser leaked\n", .{});
    {
        // Outlives the realm it is defined on: the Browser ends first.
        var advance: runtime.BuiltinFunction = .{ .steps = advanceSteps, .data = null };
        var memory: AgentThreadFailures = .init(debug.allocator(), .{});
        const failing = &memory.failing;
        // The failures are injected through the allocator given to
        // Browser.init: the Browser's general memory is that allocator's
        // (.host) - the wrapper cache's records among it - and fails on the
        // agent's thread alone (AgentThreadFailures, GitHub #524). The
        // Browser's clock is virtual: it moves only when its loop is idle
        // and a timer is due, or when `advanceClock` moves it.
        const browser = try Browser.init(memory.allocator(), .{
            .snapshot_path = "",
            .general_memory = .host,
            .platform = .{ .virtual_clock = true },
        });
        defer browser.deinit();
        const state = browser.scope.existing(html.platform_state.PlatformState) orelse return error.NoPlatformState;
        advance.data = state.browser orelse return error.NoPlatformState;
        try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const context = browser.current_context orelse return error.NoPage;
        try context.loadHTML(comptime page(), .{ .base_url = page_url });
        try loop_settle.settle(browser);
        // The realm of the initial about:blank document the load replaced
        // ends only once the collector takes it; a sweep that starts before
        // then has one of its rounds refuse that document's teardown push
        // (bindfix2_observer_delivery_oom_test.zig, GH #201).
        try settleDetachedRealms(browser);
        const realm = browser.getRealm() orelse return error.NoRealm;
        const event_loop = browser.event_loop orelse return error.NoEventLoop;
        const allocator = std.heap.c_allocator;
        try engine.defineBuiltinFunction(realm, "advanceClock", 1, &advance);

        try expectAnswer(realm, allocator, "globalThis.targets = [...document.querySelectorAll('div')]; globalThis.calls = 0; globalThis.seen = 0; String(targets.length)", std.fmt.comptimePrint("{d}", .{targets}));
        try expectAnswer(realm, allocator, chain_script, "ok");

        // The control: every target's entry, in one call, over a chain of
        // long frames.
        try expectLongChain(browser, realm, allocator, kind);

        // Each round fails the i-th allocation from the observer's first
        // rendering update on, and every one after it, until that work has
        // run (oom_round: the turn in which the failure was induced ends the
        // round; what the loop still holds runs with memory again).
        // Rounds that left a callback, or a request for a frame, waiting once
        // the loop went idle with memory back (GitHub #574).
        var unarmed: usize = 0;
        var round: usize = 0;
        while (round < rounds) : (round += 1) {
            // The last round's chain has ended, run out or died: nothing is
            // left to run. A chain that died under out of memory is noticed
            // here only by what follows - each round starts its own.
            if (event_loop.hasPendingWork()) return error.RoundLeftWork;
            try expectAnswer(realm, allocator, kind.observeAll(), "ok");
            const before = try evaluate(realm, allocator, "calls + ',' + frames");
            defer allocator.free(before);
            // A new chain, its first frame requested: an id, not an error.
            try expectAnswer(realm, allocator, "typeof startFrames()", "number");
            oom_round.arm(failing, round);
            oom_round.run(browser, failing);
            const induced = oom_round.disarm(failing);
            // A round that failed nothing ends the sweep only if it ran its
            // work: one delivery more, and the whole chain.
            if (!induced) {
                const now = try evaluate(realm, allocator, "calls + ',' + frames");
                defer allocator.free(now);
                if (!ranWholeRound(before, now)) {
                    std.debug.print("round {d} failed nothing and ran from {s} to {s} (calls,frames), not one call and {d} frames more\n", .{ round, before, now, chain_frames });
                    return error.RoundRanNothing;
                }
            }
            // Whatever the round left pending runs now, with memory, in its
            // own round, so no round's chain runs into the next one's. A
            // frame clock whose timer or rendering task could not be made
            // under out of memory waits to arm, which the loop counts as
            // pending work and arms on its next turn (GitHub #574). Before
            // that fix it stayed unarmed and the chain's next callback - with
            // any observation waiting for a rendering update - waited for
            // the next request for a frame: a probe frame asked for here ran
            // it, and 1,183 of the ResizeObserver sweep's 1,398 rounds and
            // 130 of the IntersectionObserver sweep's 180 needed it. Now the
            // settle alone must leave nothing waiting: a round that does is
            // counted (the sweep fails on any), and its probe frame keeps the
            // rounds after it apart.
            try loop_settle.settle(browser);
            if (try leftWaiting(event_loop)) {
                unarmed += 1;
                try expectAnswer(realm, allocator, "typeof requestAnimationFrame(() => {})", "number");
                try loop_settle.settle(browser);
            }
            try expectAnswer(realm, allocator, "o.disconnect(); o = null; 'ok'", "ok");
            // A sweep past the last allocation fails nothing.
            if (!induced) break;
        } else return error.SweepDidNotEnd;
        if (round < 3) {
            std.debug.print("the sweep ended after {d} rounds\n", .{round});
            return error.SweepFailedNothing;
        }
        if (unarmed != 0) {
            std.debug.print("{d} of {d} rounds left work waiting for a frame once the loop went idle\n", .{ unarmed, round + 1 });
            return error.FrameClockLeftUnarmed;
        }

        // After the sweep, a fresh observer still delivers every entry, over
        // a chain of long frames.
        try expectAnswer(realm, allocator, "calls = 0; seen = 0; 'ok'", "ok");
        try expectLongChain(browser, realm, allocator, kind);
    }
    leaked = debug.deinit() == .leak;
    if (leaked) return error.Leaked;
}

/// The window event loop (Browser.event_loop's type).
const EventLoop = std.meta.Child(std.meta.Child(@FieldType(Browser, "event_loop")));

/// Whether the loop, idle, still has work waiting for a frame: an animation
/// frame callback, or a document's request, on a frame clock with no timer
/// and no rendering task - a clock that did not arm and that nothing will
/// (GitHub #574).
fn leftWaiting(event_loop: *EventLoop) !bool {
    if (event_loop.hasPendingWork()) return error.LoopNeverSettled;
    for (event_loop.frame_clocks.items) |frames| {
        if (frames.timer_id != null or frames.rendering_task != null) continue;
        if (frames.pending.items.len != 0 or frames.requests.items.len != 0) return true;
    }
    return false;
}

/// Whether the round from `before` to `now` (each "calls,frames") delivered
/// once and ran the whole chain.
fn ranWholeRound(before: []const u8, now: []const u8) bool {
    const b = parsePair(before) orelse return false;
    const n = parsePair(now) orelse return false;
    return n[0] == b[0] + 1 and n[1] == b[1] + chain_frames;
}

fn parsePair(text: []const u8) ?[2]usize {
    var it = std.mem.splitScalar(u8, text, ',');
    const a = std.fmt.parseInt(usize, it.next() orelse return null, 10) catch return null;
    const b = std.fmt.parseInt(usize, it.next() orelse return null, 10) catch return null;
    return .{ a, b };
}

/// One delivery of every target's entry over a whole chain, every frame of
/// which is a long animation frame whose scripts are listed.
fn expectLongChain(browser: *Browser, realm: runtime.Context, allocator: std.mem.Allocator, kind: Kind) !void {
    try expectAnswer(realm, allocator, "globalThis.longFrames = []; globalThis.loaf = new PerformanceObserver(list => { for (const e of list.getEntries()) longFrames.push(e.duration >= 50 && e.scripts.length > 0); }); loaf.observe({ type: 'long-animation-frame' }); frames = 0; 'ok'", "ok");
    try expectAnswer(realm, allocator, kind.observeAll(), "ok");
    try expectAnswer(realm, allocator, "typeof startFrames()", "number");
    try loop_settle.settle(browser);
    try expectAnswer(realm, allocator, "calls + ',' + seen", std.fmt.comptimePrint("1,{d}", .{targets}));
    try expectAnswer(realm, allocator, "frames + ',' + longFrames.join()", expect_long_frames);
    try expectAnswer(realm, allocator, "loaf.disconnect(); loaf = null; o.disconnect(); o = null; 'ok'", "ok");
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

test "geo2 ResizeObserver: an out-of-memory delivery in a long animation frame leaves nothing on the frame's style and layout stack" {
    if (comptime !is_testing) return error.SkipZigTest;
    try onThread(.resize);
}

test "geo2 IntersectionObserver: an out-of-memory delivery in a long animation frame leaves nothing on the frame's style and layout stack" {
    if (comptime !is_testing) return error.SkipZigTest;
    try onThread(.intersection);
}
