//! An idle remote end makes no syscalls (lane tpc, main 2026-11-22 6:07 AM
//! ET): with no client, the acceptor thread blocks in one wait until a
//! connection comes or the server stops - as Chrome's DevToolsHttpHandler's
//! socket watcher on its IO thread's message loop wakes only for a
//! connection or a quit - and Server.stop wakes that wait. Before, the
//! acceptor waited 200 ms at a time to look at whether it was stopping: five
//! wakeups a second for the server's whole life.
//!
//! The measure is Server.accept_waits: how many waits the acceptor began.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const platform = @import("platform");
const give_up = @import("give_up");

const BrowserHost = browser_mod.BrowserHost;

test "an idle devtools server's acceptor makes one wait and no more, and stop ends it at once" {
    const allocator = testing.allocator;
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    var stopped = false;
    defer if (!stopped) server.stop();

    // The acceptor's first wait, however late a loaded host starts its
    // thread (before, a 700 ms sleep alone read 0 when it had not yet).
    const deadline: give_up.Deadline = .default();
    while (server.accept_waits.load(.acquire) == 0) {
        try deadline.check("the acceptor's first wait");
        platform.sleepThread(std.time.ns_per_ms);
    }
    // Then idle for 700 ms: a polling acceptor (200 ms waits) would begin
    // three or four more. An absence check - a stalled host only hides a
    // poll, it never fails an acceptor that blocks.
    platform.sleepThread(700 * std.time.ns_per_ms);
    try testing.expectEqual(@as(u32, 1), server.accept_waits.load(.acquire));

    // Stop wakes the blocked wait (it would block for ever otherwise: the
    // test hangs to its timeout).
    server.stop();
    stopped = true;
}
