//! A post a Browser that has ended refuses has already dropped its task (GH
//! #420, lane crash420): BrowserHost.post and its session-message variants
//! run the task's `drop` themselves when they refuse it, so the poster owns
//! nothing after the call - no second free, no second answer. A crashed
//! renderer's Browser ends on its own thread (GH #418) while the devtools
//! thread may still post to it: the paths below freed their task twice there
//! (lesson debugging-a-refused-post-has-already-dropped-its-task.md).

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

const mb = 1024 * 1024;
const runaway_page = "data:text/html,<script>function step() { return Promise.resolve().then(step) } step()</script>";

/// A Browser whose page ran out of its heap: it crashed and ended.
fn crashedHost(allocator: std.mem.Allocator) !*BrowserHost {
    const host = try BrowserHost.start(allocator, .{ .js_memory_limit = 48 * mb });
    errdefer host.stop();
    const tabs = try host.listTabs(allocator);
    defer Browser.freeTabs(allocator, tabs);
    if (host.navigate(allocator, tabs[0].id, runaway_page, .{ .wait = .none, .timeout_ms = 1_000 })) |url| allocator.free(url) else |_| {}
    host.waitEnded();
    try testing.expect(host.crashReason() != null);
    return host;
}

test "a page session's message posted to a Browser that crashed is refused once: the task freed by the refusal alone" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try crashedHost(allocator);
    defer host.stop();
    const Sink = struct {
        fn post(_: *anyopaque, _: *devtools.BrowserSide, _: devtools.browser_side.TargetEvent) void {}
    };
    var unused: u8 = 0;
    var context_id: [32]u8 = undefined;
    @memset(&context_id, 'C');
    const side = try devtools.BrowserSide.create(allocator, host, 0x420, context_id, .{ .context = &unused, .post = Sink.post });
    defer side.release();
    const out = try devtools.outbound.Outbound.create(allocator);
    defer out.release();
    const link = try devtools.outbound.SessionLink.create(allocator, out, "S");
    defer link.release();
    const page = try devtools.PageSession.allocate(allocator, link, 1, devtools.ids.Token.of(1, 1));
    defer page.discard();
    const raw = "{\"id\":1,\"method\":\"Runtime.evaluate\",\"params\":{\"expression\":\"1\"}}";
    try testing.expectError(error.BrowserGone, devtools.browser_side.MessageTask.post(side, page, raw));
    try testing.expectError(error.BrowserGone, devtools.browser_side.MessageTask.postUrgent(side, page, raw));
}

test "Browser.getWindowForTarget on a crashed tab is answered once, never twice" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const profile = try browser_mod.Profile.create(allocator, .{});
    defer profile.release();
    const config: browser_mod.BrowserConfig = .{ .profile = profile, .js_memory_limit = 48 * mb };
    const host = try BrowserHost.start(allocator, config);
    defer host.stop();
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host, .default_profile = profile, .renderer_limit = 1, .context_config = config });
    defer server.stop();
    var path_buffer: [96]u8 = undefined;
    const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
    defer client.close();
    const listed = try client.call("Target.getTargets", "{}", "");
    defer listed.deinit();
    var target: []const u8 = "";
    for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
        if (std.mem.eql(u8, cdp.stringAt(info, "type").?, "page")) target = cdp.stringAt(info, "targetId").?;
    }
    var buffer: [256]u8 = undefined;
    const attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target}), "");
    defer attached.deinit();
    const session = cdp.stringAt(attached.value, "result.sessionId").?;
    (try client.call("Page.navigate", "{\"url\":\"" ++ runaway_page ++ "\"}", session)).deinit();
    (try client.waitEvent("Inspector.targetCrashed")).deinit();
    // The crashed Browser's whole end: a post to it is refused from now on.
    host.waitEnded();
    const window = try client.call("Browser.getWindowForTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{target}), "");
    defer window.deinit();
    // A second command's answer comes next: no second answer to the first.
    const after = try client.call("Target.getTargets", "{}", "");
    defer after.deinit();
    for (client.queued.items) |text| {
        var answered_twice_buffer: [32]u8 = undefined;
        const needle = try std.fmt.bufPrint(&answered_twice_buffer, "{{\"id\":{d},", .{cdp.at(window.value, "id").?.integer});
        try testing.expect(!std.mem.startsWith(u8, text, needle));
    }
}
