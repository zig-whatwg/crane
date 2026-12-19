//! Long Animation Frames (queue item 269, the second path): a DevTools session
//! message run inside the CPU throttle's pause.
//!
//! Emulation.setCPUThrottlingRate makes every task owe a pause of (rate - 1)
//! times its work, paid after the task's microtask checkpoint
//! (event_loop.throttleAfterWork); the session messages posted meanwhile run
//! inside that pause (BrowserPause.pauseUntilDeadline), as Chrome's
//! inspector tasks still run while its ThreadCPUThrottler holds the main
//! thread. A message that runs script there - Runtime.evaluate dispatching an
//! event - opened a Long Animation Frames script entry point for the
//! event's listener, but no microtask checkpoint followed the message: the
//! listener was nested in the evaluation, and the pause runs messages, not
//! tasks. So "script" stayed on the frame's style and layout stack, and the
//! throttled task's end ("record task end time", no rendering update
//! coming) ended a frame of 50 ms or more with it there: "queue a long
//! animation frame entry" step 1 panicked (src/dom/frame_timing.zig). Had a
//! rendering update been coming, update the rendering steps 20-21 would
//! have found it instead. A session message run as its own task gets the
//! task's checkpoint; one run inside the pause must get the same.
const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const replay = @import("cdpr_replay.zig");
const cdp = @import("cdp_client.zig");
const browser_mod = @import("browser");
const devtools = @import("devtools");

const BrowserHost = browser_mod.BrowserHost;
const LeakChecked = replay.LeakChecked;

/// A page that keeps the loop busy with tasks of its own - a chain of
/// posted messages, 30 ms of work each, so the 4x throttle pauses about 90
/// ms after each - and whose button has a listener for "x269" that runs 60
/// ms. Nothing asks for a rendering update.
const page_url = "data:text/html,<title>throttle</title><button id=b>b</button><script>" ++
    "globalThis.fired = 0; globalThis.go = true;" ++
    "const busy = (ms) => { const t = performance.now(); while (performance.now() - t < ms) {} };" ++
    "document.getElementById('b').addEventListener('x269', () => { busy(60); fired += 1; });" ++
    "addEventListener('message', () => { busy(30); if (go) postMessage('', '*'); });" ++
    "</script>";

fn evaluate(client: *cdp.Client, session: []const u8, allocator: std.mem.Allocator, expression: []const u8) !std.json.Parsed(std.json.Value) {
    const params = try std.fmt.allocPrint(allocator, "{{\"expression\":{f},\"returnByValue\":true}}", .{std.json.fmt(expression, .{})});
    defer allocator.free(params);
    return client.call("Runtime.evaluate", params, session);
}

test "an evaluate run inside the CPU throttle's pause fires a 60 ms listener: the throttled task's long frame ends without a frame-timing panic" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();

    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    const loaded = try host.navigate(allocator, tab, page_url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) });
    allocator.free(loaded);
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer server.stop();
    var path_buf: [96]u8 = undefined;
    const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buf, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
    defer client.close();

    var targets = try client.call("Target.getTargets", "{}", "");
    defer targets.deinit();
    const infos = cdp.at(targets.value, "result.targetInfos").?.array.items;
    try testing.expect(infos.len > 0);
    const target_id = cdp.stringAt(infos[infos.len - 1], "targetId").?;
    var params_buf: [160]u8 = undefined;
    var attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buf, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target_id}), "");
    defer attached.deinit();
    const session = cdp.stringAt(attached.value, "result.sessionId").?;
    var enabled = try client.call("Runtime.enable", "{}", session);
    enabled.deinit();

    // The page's own chain of tasks starts, then the throttle.
    var started = try evaluate(client, session, allocator, "postMessage('', '*'); true");
    started.deinit();
    var throttled = try client.call("Emulation.setCPUThrottlingRate", "{\"rate\":4}", session);
    defer throttled.deinit();
    try testing.expect(cdp.at(throttled.value, "error") == null);

    // Each evaluate arrives while the loop pays a task's debt, and runs there.
    for (0..4) |_| {
        var fired = try evaluate(client, session, allocator, "document.getElementById('b').dispatchEvent(new Event('x269')); fired");
        defer fired.deinit();
        try testing.expect(cdp.at(fired.value, "result.exceptionDetails") == null);
    }

    var stopped = try evaluate(client, session, allocator, "go = false; fired");
    defer stopped.deinit();
    var unthrottled = try client.call("Emulation.setCPUThrottlingRate", "{\"rate\":1}", session);
    unthrottled.deinit();
    const count = cdp.at(stopped.value, "result.result.value") orelse return error.NoValue;
    try testing.expectEqual(@as(i64, 4), count.integer);
}
