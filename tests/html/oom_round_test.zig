//! tests/html/oom_round.zig's own tests (lane flakes4, queue 92): a round of
//! an out-of-memory sweep runs the work it is meant to fail, however late in
//! wall time that work comes - a timer, the next rendering update - and is
//! never ended by a fixed short turn. The failure is armed far past the work
//! here, so each test checks only that the round ran it.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const oom_round = @import("oom_round.zig");
const AgentThreadFailures = @import("agent_thread_failures.zig").AgentThreadFailures;

/// Run `body` on a thread of its own: each test starts its own Browser, and a
/// test directory is one process (AGENTS.md "A test directory is one
/// executable").
fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| {
        std.debug.print("failed with {s}\n", .{@errorName(err)});
        return err;
    }
}

fn expectEval(page: *browser_mod.Context, source: []const u8, expected: []const u8) !void {
    const got = try page.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, got, expected)) std.debug.print("{s}\n  expected: {s}\n  got:      {s}\n", .{ source, expected, got });
    try testing.expectEqualStrings(expected, got);
}

/// A failure index no round here reaches: the work is all that runs.
const never: usize = 1 << 40;

/// A Browser on a FailingAllocator, showing `markup`; `body` gets both. The
/// FailingAllocator serves the agent's thread alone (AgentThreadFailures,
/// GitHub #524): the Browser's other threads allocate from its memory too.
fn withPage(markup: []const u8, comptime body: fn (*std.testing.FailingAllocator, *browser_mod.Browser, *browser_mod.Context) anyerror!void) !void {
    var memory: AgentThreadFailures = .init(testing.allocator, .{});
    const failing = &memory.failing;
    const browser = try browser_mod.Browser.init(memory.allocator(), .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(markup, .{ .base_url = "https://example.test/page.html" });
    try @import("loop_settle.zig").settle(browser);
    try body(failing, browser, page);
}

fn laterTimer(failing: *std.testing.FailingAllocator, browser: *browser_mod.Browser, page: *browser_mod.Context) !void {
    // The old round, a 50 ms turn, ends before a timer due 200 ms later:
    // a timer cannot fire early, so this is not a matter of the host's speed.
    try page.runScript("globalThis.early = 0; setTimeout(() => { early = 1; }, 200);");
    _ = try browser.runEventLoopBlocking(50);
    try expectEval(page, "String(early)", "0");
    // A round runs until the loop has nothing left to do: the timer too.
    try page.runScript("globalThis.done = 0; setTimeout(() => { done = 1; }, 200);");
    oom_round.arm(failing, never);
    oom_round.run(browser, failing);
    try testing.expect(!oom_round.disarm(failing));
    try expectEval(page, "String(done) + ',' + String(early)", "1,1");
}

test "a round whose work is a timer due later runs it, where a 50 ms turn did not" {
    try onFreshThread(struct {
        fn body() !void {
            try withPage("<!doctype html><body>", laterTimer);
        }
    }.body);
}

fn nextRenderingUpdate(failing: *std.testing.FailingAllocator, browser: *browser_mod.Browser, page: *browser_mod.Context) !void {
    // IntersectionObserver's first delivery comes from the next rendering
    // update (HTML "update the rendering" step 19, "run the update
    // intersection observations steps"): work of a later frame.
    oom_round.arm(failing, never);
    page.runScript("globalThis.calls = 0; new IntersectionObserver(() => { calls++; }).observe(document.querySelector('div'));") catch {};
    oom_round.run(browser, failing);
    try testing.expect(!oom_round.disarm(failing));
    try expectEval(page, "String(calls)", "1");
}

test "a round whose work is the next rendering update (an IntersectionObserver's first delivery) runs it" {
    try onFreshThread(struct {
        fn body() !void {
            try withPage("<!doctype html><body><div style='width: 10px; height: 10px'></div>", nextRenderingUpdate);
        }
    }.body);
}

fn animationFrame(failing: *std.testing.FailingAllocator, browser: *browser_mod.Browser, page: *browser_mod.Context) !void {
    oom_round.arm(failing, never);
    page.runScript("globalThis.frames_run = 0; requestAnimationFrame(() => { frames_run++; requestAnimationFrame(() => { frames_run++; }); });") catch {};
    oom_round.run(browser, failing);
    try testing.expect(!oom_round.disarm(failing));
    // Two frames, the second requested from the first.
    try expectEval(page, "String(frames_run)", "2");
}

test "a round whose work is two animation frames runs both" {
    try onFreshThread(struct {
        fn body() !void {
            try withPage("<!doctype html><body>", animationFrame);
        }
    }.body);
}
