//! A hyperlink-auditing ping is a keepalive request outside its document's
//! cancellation (ruling flakes8-1, html.hyperlink_auditing): window.stop()
//! aborts the document, and the ping's fetch goes on. Blink's window.stop()
//! reaches ResourceFetcher::StopFetching, which stops every loader but the
//! keepalive ones, and PingLoader::SendLinkAuditPing makes the ping
//! keepalive; WebKit's PingLoader::startPingLoad sets keepAlive; Gecko's
//! SendPing gives the ping's channel a load group of its own, which the
//! docshell's Stop() never reaches. The ping's response is ignored, so only
//! its AsyncFetch shows it: counted here before the network pump can settle
//! it. The test began (b85864c60, 2026-10-07) as "window stop synchronously
//! ends a started hyperlink audit transport", when a ping was cancelled with
//! its document; lane flakes8 turned it around with the ruling.
const std = @import("std");
const browser_mod = @import("browser");

test "window stop leaves a started hyperlink audit transport in flight: a ping is a keepalive request (ruling flakes8-1)" {
    const Run = struct {
        failure: ?anyerror = null,

        fn thread(self: *@This()) void {
            self.body() catch |err| {
                self.failure = err;
            };
        }

        fn body(_: *@This()) !void {
            const allocator = std.testing.allocator;
            var browser = try browser_mod.Browser.init(allocator, .{ .snapshot_path = "" });
            defer browser.deinit();
            try browser.navigate("about:blank", .window);
            const page = browser.current_context orelse return error.TestUnexpectedResult;
            try page.loadHTML("<!doctype html><link rel=\"icon\" href=\"data:,\"><body></body>", .{ .base_url = "http://127.0.0.1:65533/start" });
            // The window agent's fetches and their scheduler.
            const fetches = &browser.agent_host.fetches;
            const scheduler = &fetches.scheduler;
            const before = fetches.inFlight();
            const transfers_before = scheduler.inFlight();
            try page.runScript(
                \\const link = document.createElement('a');
                \\link.href = '#followed';
                \\link.setAttribute('ping', 'http://127.0.0.1:65533/ping');
                \\link.click();
            );
            // The client has started its transport, even if the endpoint
            // refuses it when the network next pumps. Nothing is pumped here.
            try std.testing.expectEqual(before + 1, fetches.inFlight());
            try std.testing.expectEqual(transfers_before + 1, scheduler.inFlight());
            // The document's abort leaves the ping.
            try page.runScript("window.stop()");
            try std.testing.expectEqual(before + 1, fetches.inFlight());
            try std.testing.expectEqual(transfers_before + 1, scheduler.inFlight());
            // Refused when the network pumps: over, and nothing is left in
            // flight. Bounded only to stop a test that never gets there.
            var turns: usize = 0;
            while (fetches.inFlight() != before) : (turns += 1) {
                if (turns >= 3_000) return error.PingNeverEnded;
                _ = try browser.runEventLoopBlocking(10);
            }
            try std.testing.expectEqual(transfers_before, scheduler.inFlight());
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}
