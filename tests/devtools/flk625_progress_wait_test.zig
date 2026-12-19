//! GH #631: a test's wait on a page's own progress (busynav1_stream.zig
//! `untilWork`, the busy-page tests' wait for `window.n`) tells a page that
//! STOPPED from one a starved host makes slow, as a host call does since GH
//! #616: it reads the Browser's thread, not only the count.
//!
//! On a starved host one unit of a page's work can outlast any fixed window
//! (lane flk613's census: one rendering update of /feed.html outlasted the
//! 30 s between two counts at background QoS, and the wait failed with "the
//! page stopped at 22 of 40"). Here the Browser's thread is kept working
//! without counting by the page itself: rounds of a script loop, each a task
//! of its own, with no count until the last - the thread runnable and using
//! CPU throughout, the count still, for many quiet limits.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const give_up = @import("give_up");
const fixture = @import("f3_worker_fixture.zig");
const stream_mod = @import("busynav1_stream.zig");

const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;
const LeakChecked = fixture.LeakChecked;

/// The quiet limit these tests give the wait: short, so a wait that counts
/// a working thread as stopped fails in a fraction of the page's rounds.
const quiet_ms: u64 = 300;

/// Rounds of a script loop started after the load event, each a task of its
/// own (the thread is between tasks between them, as a page's rendering
/// update and its scripts are), then the count: one unit (`rounds` 0: the
/// rounds never end).
fn roundsPage(comptime rounds: u32) []const u8 {
    return std.fmt.comptimePrint("data:text/html,<script>window.n=0;let left={d};const round=()=>{{let x=0;for(let i=0;i<1e8;i++)x+=i;window.x=x;if(left===0||--left>0)setTimeout(round,0);else window.n=1}};addEventListener('load',()=>setTimeout(round,0))</script>", .{rounds});
}

/// A page that counts nothing and does nothing more once loaded.
const idle_page = "data:text/html,<script>window.n=0</script>";

/// Load `url` in a fresh host whose calls give up on a stopped Browser
/// (GH #616), and wait for `work` units of its count with `limit_ms` on the
/// whole wait.
fn waitOn(url: []const u8, work: u32, limit_ms: u64) !void {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    stream_mod.giveUpWhenStopped(host);
    const tab = try host.createTab(.{});
    allocator.free(try host.navigate(allocator, tab, url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));
    const watch: BrowserHost.TestGiveUp = .{ .read = stream_mod.host_give_up.read, .quiet_ms = quiet_ms, .limit_ms = limit_ms };
    try stream_mod.untilWork(allocator, host, tab, work, watch);
}

fn threadReadable() bool {
    return give_up.threadState(@intCast(std.Thread.getCurrentId())) != null;
}

test "the progress wait goes on while the Browser's thread works, though the page counts nothing for many quiet limits (GH #631)" {
    if (!threadReadable()) return error.SkipZigTest;
    // Twenty rounds of a hundred million iterations: seconds of work, the
    // count still until the last.
    try waitOn(roundsPage(20), 1, give_up.host_call_limit_ms);
}

test "the progress wait on a page that counts nothing and whose Browser's thread waits gives up after the quiet limit: error.PageStoppedWorking (GH #631)" {
    if (!threadReadable()) return error.SkipZigTest;
    try testing.expectError(error.PageStoppedWorking, waitOn(idle_page, 1, give_up.host_call_limit_ms));
}

test "the progress wait on a page that works and never counts gives up at the whole limit: error.PageTooSlow (GH #631)" {
    if (!threadReadable()) return error.SkipZigTest;
    try testing.expectError(error.PageTooSlow, waitOn(roundsPage(0), 1, 3_000));
}

test "the busy-page tests' own progress wait on an idle page gives up as stopped after its 30 s quiet limit, not at its whole limit: an idle Browser's thread reads quiet (GH #631)" {
    if (!threadReadable()) return error.SkipZigTest;
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    stream_mod.giveUpWhenStopped(host);
    const tab = try host.createTab(.{});
    allocator.free(try host.navigate(allocator, tab, idle_page, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));
    // error.PageTooSlow here would be an idle loop whose thread never reads
    // quiet: every busy-page wait would then end only at the whole limit.
    // How long it took is the census's record (CRANE_GIVE_UP_LOG), not a
    // claim.
    try testing.expectError(error.PageStoppedWorking, stream_mod.untilWork(allocator, host, tab, 1, stream_mod.host_give_up));
}
