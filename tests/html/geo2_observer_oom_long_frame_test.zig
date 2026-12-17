//! The observers' out-of-memory delivery sweep (bindfix2_observer_delivery_
//! oom_test.zig, whose rounds this repeats) with every frame of the sweep 75 ms
//! or longer: a requestAnimationFrame callback spins, so each rendering update is a
//! long animation frame and "queue a long animation frame entry" checks the
//! frame's style and layout stack (Long Animation Frames, step 1's assertion;
//! src/dom/frame_timing.zig queueLongAnimationFrameEntry). A failure path that
//! opens a user callback's pending script (LoAF "record timing info for user
//! callback": "script" pushed) and returns before the checkpoint that
//! finishes it leaves "script" on the stack; with short frames nothing reads
//! the stack, so the bindfix2 sweep passed while lane geo2's macOS gate
//! (5a4fac189, loaded, longer frames) crashed in it once (GH issue: see the
//! lane's report). Every round here reads it.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const Browser = @import("browser").Browser;
const loop_settle = @import("loop_settle.zig");
const oom_round = @import("oom_round.zig");

const page_url = "https://geo2-loaf.test/page.html";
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

fn sweep(kind: Kind, rounds: usize) !void {
    var debug: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    var leaked = false;
    defer if (leaked) std.debug.print("the sweep's Browser leaked\n", .{});
    {
        var failing = std.testing.FailingAllocator.init(debug.allocator(), .{});
        // The failures are injected through the allocator given to
        // Browser.init: the Browser's general memory is that allocator's
        // (.host) - the wrapper cache's records among it.
        const browser = try Browser.init(failing.allocator(), .{ .snapshot_path = "", .general_memory = .host });
        defer browser.deinit();
        try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const context = browser.current_context orelse return error.NoPage;
        try context.loadHTML(comptime page(), .{ .base_url = page_url });
        try loop_settle.settle(browser);
        const realm = browser.getRealm() orelse return error.NoRealm;
        const allocator = std.heap.c_allocator;

        try expectAnswer(realm, allocator, "globalThis.targets = [...document.querySelectorAll('div')]; globalThis.calls = 0; globalThis.seen = 0; String(targets.length)", std.fmt.comptimePrint("{d}", .{targets}));

        // Every frame of the sweep is a long animation frame: a
        // requestAnimationFrame callback spins while `spin` is true - a count,
        // not a clock (lint_test_clocks): 150 million additions are 75 ms or
        // more on the pool's fastest host, past the 50 ms that makes a frame
        // long.
        try expectAnswer(realm, allocator, "globalThis.spin = false; globalThis.spinning = false; globalThis.frame = () => { if (!spin) { spinning = false; return; } let x = 0; for (let i = 0; i < 1.5e8; i++) x += i; globalThis.sink = x; requestAnimationFrame(frame); }; globalThis.startSpin = () => { spin = true; if (!spinning) { spinning = true; requestAnimationFrame(frame); } }; 'ok'", "ok");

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
            try expectAnswer(realm, allocator, "startSpin(); 'ok'", "ok");
            oom_round.arm(&failing, round);
            oom_round.run(browser, &failing);
            const induced = oom_round.disarm(&failing);
            try expectAnswer(realm, allocator, "spin = false; 'ok'", "ok");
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

/// SKIPPED, handed to a crash lane ([ruling geo2-25]): the sweep found two
/// out-of-memory crashes, both fixed in lane geo2 - #554 (a callback's timing
/// entry opened before its arguments converted, never finished; its narrow
/// test is tests/v8/loaf1_protocol_test.zig's) and #555
/// (PerformanceLongAnimationFrameTiming.create freed its scripts twice when
/// initializeEntry failed) - but with every frame 75 ms or longer each round
/// takes frames, and a round per allocation of the delivery passes the
/// launcher's 300 s on a loaded host (linux-1, 16 copies at once and alone
/// after #555: every run timed out, none crashed). A crash lane makes it
/// fast enough to gate (fewer long frames, or a frame clock the test drives)
/// and keeps it on until it finds nothing more.
const skipped = true;

fn onThread(kind: Kind) !void {
    if (skipped) return error.SkipZigTest;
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
    try onThread(.resize);
}

test "geo2 IntersectionObserver: an out-of-memory delivery in a long animation frame leaves nothing on the frame's style and layout stack" {
    try onThread(.intersection);
}
