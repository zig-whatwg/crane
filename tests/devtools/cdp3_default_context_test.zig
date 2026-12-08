//! A page session's Runtime commands with no context id run in its tab's top
//! frame's main world, whatever its frames and the Browser's other tabs do
//! (GH #213, lane cdp3).
//!
//! Chrome: V8's Runtime agent resolves a command with no executionContextId
//! and no uniqueContextId through ensureContext, which asks the client's
//! ensureDefaultContextInGroup (v8 src/inspector/v8-runtime-agent-impl.cc;
//! evaluate, compileScript, runScript - callFunctionOn names an object or a
//! context, or V8 refuses it), and Blink answers the group's local root
//! frame's main world
//! (third_party/blink/renderer/core/inspector/main_thread_debugger.cc
//! MainThreadDebugger::ensureDefaultContextInGroup and ContextGroupId: the
//! frame's LocalFrameRoot) - never a child frame's, whatever order the
//! contexts were made in. Every frame's main world still says
//! auxData.isDefault true (MainThreadDebugger::ContextCreated).
//!
//! What broke: every frame's main world was registered as its group's
//! default, the V8 adapter answered the first such realm of the group in its
//! agent-wide list, and that list is edited by swapping the last entry into
//! a removed one's slot - so when another tab's realm went (its navigation
//! clears its group, its close ends its realms), a loading frame of this tab
//! could move ahead of its top frame, and the tab's commands ran in the
//! frame (the conc1 probe: 10 of 60 page loads with 5 tabs at a time).

const std = @import("std");
const testing = std.testing;
const cdp = @import("cdp_client.zig");
const replay = @import("cdpr_replay.zig");
const platform = @import("platform");

const Parsed = std.json.Parsed(std.json.Value);

/// What a probe answers: "top" in the tab's top frame, else the frame's URL.
const probe = "window === top ? 'top' : 'frame ' + location.href";

fn sleepMs(ms: u64) void {
    platform.sleepThread(ms * std.time.ns_per_ms);
}

/// `method`'s answer, OWNED; a CDP error fails the test, printed.
fn send(client: *cdp.Client, method: []const u8, params: []const u8, session: []const u8) !Parsed {
    const answer = try client.call(method, params, session);
    errdefer answer.deinit();
    if (cdp.at(answer.value, "error")) |err| {
        std.debug.print("{s} failed: {f}\n", .{ method, std.json.fmt(err, .{}) });
        return error.CommandFailed;
    }
    return answer;
}

/// A page target and its flat session (both OWNED).
const Tab = struct {
    target: []u8,
    session: []u8,

    fn deinit(self: *Tab, allocator: std.mem.Allocator) void {
        allocator.free(self.target);
        allocator.free(self.session);
    }
};

fn attach(client: *cdp.Client, allocator: std.mem.Allocator, target: []const u8) !Tab {
    var buffer: [160]u8 = undefined;
    const attached = try send(client, "Target.attachToTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target}), "");
    defer attached.deinit();
    const session = cdp.stringAt(attached.value, "result.sessionId") orelse return error.NotAttached;
    const owned_target = try allocator.dupe(u8, target);
    errdefer allocator.free(owned_target);
    return .{ .target = owned_target, .session = try allocator.dupe(u8, session) };
}

/// The Fixture's first tab (the console's), attached.
fn firstTab(client: *cdp.Client, allocator: std.mem.Allocator) !Tab {
    const listed = try send(client, "Target.getTargets", "{}", "");
    defer listed.deinit();
    for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
        if (std.mem.eql(u8, cdp.stringAt(info, "type").?, "page")) return attach(client, allocator, cdp.stringAt(info, "targetId").?);
    }
    return error.NoTarget;
}

/// A new tab on about:blank (Target.createTarget), attached.
fn newTab(client: *cdp.Client, allocator: std.mem.Allocator) !Tab {
    const made = try send(client, "Target.createTarget", "{\"url\":\"about:blank\"}", "");
    defer made.deinit();
    return attach(client, allocator, cdp.stringAt(made.value, "result.targetId").?);
}

/// Page.navigate `tab` to `url` (no `"` or `\` in it); its answer comes
/// after the commit, so the commit's context changes are done.
fn navigate(client: *cdp.Client, tab: *const Tab, url: []const u8) !void {
    var buffer: [1024]u8 = undefined;
    const navigated = try send(client, "Page.navigate", try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\"}}", .{url}), tab.session);
    defer navigated.deinit();
    if (cdp.stringAt(navigated.value, "result.errorText")) |text| {
        std.debug.print("Page.navigate {s}: {s}\n", .{ url, text });
        return error.NavigationFailed;
    }
}

/// `navigate`, then the tab's load event (Page enabled on it).
fn navigateAndLoad(client: *cdp.Client, tab: *const Tab, url: []const u8) !void {
    _ = client.dropQueued("Page.loadEventFired");
    try navigate(client, tab, url);
    const loaded = try client.waitEventOn("Page.loadEventFired", tab.session);
    loaded.deinit();
}

/// The Runtime commands that take the session's default context when they
/// name none (V8's ensureContext).
const Way = enum { evaluate, compile_and_run };

/// What `probe` answers in `tab` sent `way` with no context id, OWNED.
fn answerOf(client: *cdp.Client, allocator: std.mem.Allocator, tab: *const Tab, way: Way) ![]u8 {
    var buffer: [512]u8 = undefined;
    const answer = switch (way) {
        .evaluate => try send(client, "Runtime.evaluate", try std.fmt.bufPrint(&buffer, "{{\"expression\":\"{s}\",\"returnByValue\":true}}", .{probe}), tab.session),
        .compile_and_run => blk: {
            const compiled = try send(client, "Runtime.compileScript", try std.fmt.bufPrint(&buffer, "{{\"expression\":\"{s}\",\"sourceURL\":\"cdp3-probe.js\",\"persistScript\":true}}", .{probe}), tab.session);
            defer compiled.deinit();
            const script = cdp.stringAt(compiled.value, "result.scriptId") orelse return error.NotCompiled;
            break :blk try send(client, "Runtime.runScript", try std.fmt.bufPrint(&buffer, "{{\"scriptId\":\"{s}\",\"returnByValue\":true}}", .{script}), tab.session);
        },
    };
    defer answer.deinit();
    if (cdp.at(answer.value, "result.exceptionDetails")) |details| {
        std.debug.print("{t} threw: {f}\n", .{ way, std.json.fmt(details, .{}) });
        return error.ProbeThrew;
    }
    return allocator.dupe(u8, cdp.stringAt(answer.value, "result.result.value") orelse return error.NoValue);
}

/// Every way answers "top" in `tab`.
fn expectTop(client: *cdp.Client, allocator: std.mem.Allocator, tab: *const Tab) !void {
    for ([_]Way{ .evaluate, .compile_and_run }) |way| {
        const answer = try answerOf(client, allocator, tab, way);
        defer allocator.free(answer);
        if (!std.mem.eql(u8, answer, "top")) std.debug.print("{t} with no context id ran in a frame: {s}\n", .{ way, answer });
        try testing.expectEqualStrings("top", answer);
    }
}

/// A top document with frames of every kind: its initial about:blank
/// (script reaches it, so its context is made), srcdoc, an opaque data:
/// document and two cross-origin http documents (the top is opaque), one of
/// them streamed (`replay.Site.streamed_gap_ms`).
fn framesPage(site: *const replay.Site, buffer: []u8) ![]const u8 {
    var frame_buffer: [96]u8 = undefined;
    var streamed_buffer: [96]u8 = undefined;
    const frame = try site.url(&frame_buffer, "/frame.html");
    const streamed = try site.url(&streamed_buffer, "/streamed.html");
    return std.fmt.bufPrint(buffer, "data:text/html,<title>top</title>" ++
        "<iframe src='about:blank'></iframe>" ++
        "<iframe srcdoc='<p>srcdoc</p>'></iframe>" ++
        "<iframe src='data:text/html,<p>opaque</p>'></iframe>" ++
        "<iframe src='{s}'></iframe>" ++
        "<iframe src='{s}'></iframe>" ++
        "<script>frames[0].document.title = 'blank';</script>", .{ frame, streamed });
}

/// The Fixture's first tab (A) and a second tab (B) showing `framesPage`,
/// loaded, Page enabled on both and Runtime on B (compileScript and
/// runScript ask for it).
const TwoTabs = struct {
    fx: *replay.Fixture,
    site: *replay.Site,
    a: Tab,
    b: Tab,

    fn start(allocator: std.mem.Allocator, wait_for_load: bool) !TwoTabs {
        const fx = try replay.Fixture.start(allocator);
        errdefer fx.stop();
        const site = try replay.Site.start(allocator);
        errdefer site.stop();
        const client = fx.client;
        var a = try firstTab(client, allocator);
        errdefer a.deinit(allocator);
        var b = try newTab(client, allocator);
        errdefer b.deinit(allocator);
        (try send(client, "Page.enable", "{}", a.session)).deinit();
        (try send(client, "Page.enable", "{}", b.session)).deinit();
        (try send(client, "Runtime.enable", "{}", b.session)).deinit();
        var page_buffer: [1024]u8 = undefined;
        const page = try framesPage(site, &page_buffer);
        if (wait_for_load) try navigateAndLoad(client, &b, page) else {
            _ = client.dropQueued("Page.loadEventFired");
            try navigate(client, &b, page);
        }
        return .{ .fx = fx, .site = site, .a = a, .b = b };
    }

    fn stop(self: *TwoTabs, allocator: std.mem.Allocator) void {
        self.a.deinit(allocator);
        self.b.deinit(allocator);
        self.fx.stop();
        self.site.stop();
    }
};

test "another tab's navigation clears its contexts: in a tab with loaded frames, evaluate and compileScript+runScript with no context id run in its top frame" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var tabs = try TwoTabs.start(allocator, true);
    defer tabs.stop(allocator);
    const client = tabs.fx.client;

    try expectTop(client, allocator, &tabs.b);
    // Tab A's commit clears A's group of the inspector's contexts.
    try navigateAndLoad(client, &tabs.a, "data:text/html,<p>a</p>");
    try expectTop(client, allocator, &tabs.b);
    try navigateAndLoad(client, &tabs.a, "data:text/html,<p>a2</p>");
    try expectTop(client, allocator, &tabs.b);
}

test "another tab closes: in a tab with loaded frames, every command with no context id runs in its top frame, as its contexts go and after" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var tabs = try TwoTabs.start(allocator, true);
    defer tabs.stop(allocator);
    const client = tabs.fx.client;

    var buffer: [160]u8 = undefined;
    (try send(client, "Target.closeTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{tabs.a.target}), "")).deinit();
    // The closed tab's realms end as it goes: ask through it and after.
    for (0..10) |_| {
        try expectTop(client, allocator, &tabs.b);
        sleepMs(20);
    }
}

test "frames load (initial about:blank, srcdoc, opaque data:, cross-origin http, one streamed) while another tab navigates: every command with no context id runs in the top frame" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    // B committed; its http frames are still loading (one is streamed).
    var tabs = try TwoTabs.start(allocator, false);
    defer tabs.stop(allocator);
    const client = tabs.fx.client;

    var url_buffer: [64]u8 = undefined;
    for (0..6) |i| {
        try expectTop(client, allocator, &tabs.b);
        try navigate(client, &tabs.a, try std.fmt.bufPrint(&url_buffer, "data:text/html,<p>a{d}</p>", .{i}));
        try expectTop(client, allocator, &tabs.b);
        sleepMs(replay.Site.streamed_gap_ms / 6);
    }
    // Every frame loaded: still the top.
    const loaded = try client.waitEventOn("Page.loadEventFired", tabs.b.session);
    loaded.deinit();
    try navigate(client, &tabs.a, "data:text/html,<p>after</p>");
    try expectTop(client, allocator, &tabs.b);
}

test "a tab's own top-level navigation: a command with no context id sent right after the new document's main world is announced runs in the new document" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var tabs = try TwoTabs.start(allocator, true);
    defer tabs.stop(allocator);
    const client = tabs.fx.client;

    _ = client.dropQueued("Runtime.executionContextCreated");
    // Not waiting for Page.navigate's answer: the probe goes as soon as the
    // new top document's main world is announced.
    var buffer: [512]u8 = undefined;
    try client.sendText(try std.fmt.bufPrint(&buffer, "{{\"id\":900001,\"method\":\"Page.navigate\",\"params\":{{\"url\":\"data:text/html,<title>second</title><iframe srcdoc='<p>x</p>'></iframe><iframe src='about:blank'></iframe><script>frames[1].document.title = 'x';</script>\"}},\"sessionId\":\"{s}\"}}", .{tabs.b.session}));
    while (true) {
        const created = try client.waitEventOn("Runtime.executionContextCreated", tabs.b.session);
        defer created.deinit();
        const frame = cdp.stringAt(created.value, "params.context.auxData.frameId") orelse continue;
        if (std.mem.eql(u8, frame, tabs.b.target) and cdp.at(created.value, "params.context.auxData.isDefault").?.bool) break;
    }
    const which = "window !== top ? 'frame ' + location.href : location.href.includes('second') ? 'new' : 'old ' + location.href";
    const evaluated = try send(client, "Runtime.evaluate", try std.fmt.bufPrint(&buffer, "{{\"expression\":\"{s}\",\"returnByValue\":true}}", .{which}), tabs.b.session);
    defer evaluated.deinit();
    try testing.expectEqualStrings("new", cdp.stringAt(evaluated.value, "result.result.value") orelse return error.NoValue);
    // And once its frames are there, and another tab's commit has cleared
    // that tab's contexts.
    const loaded = try client.waitEventOn("Page.loadEventFired", tabs.b.session);
    loaded.deinit();
    try navigateAndLoad(client, &tabs.a, "data:text/html,<p>a</p>");
    try expectTop(client, allocator, &tabs.b);
}

test "a tab still on its initial about:blank, no script run in it: evaluate with no context id runs in its top frame, before and after another tab's commit" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var tabs = try TwoTabs.start(allocator, true);
    defer tabs.stop(allocator);
    const client = tabs.fx.client;

    var c = try newTab(client, allocator);
    defer c.deinit(allocator);
    const where = "window === top ? location.href : 'frame ' + location.href";
    var buffer: [256]u8 = undefined;
    for (0..2) |round| {
        const evaluated = try send(client, "Runtime.evaluate", try std.fmt.bufPrint(&buffer, "{{\"expression\":\"{s}\",\"returnByValue\":true}}", .{where}), c.session);
        defer evaluated.deinit();
        try testing.expectEqualStrings("about:blank", cdp.stringAt(evaluated.value, "result.result.value") orelse return error.NoValue);
        if (round == 0) try navigateAndLoad(client, &tabs.a, "data:text/html,<p>a</p>");
    }
    try expectTop(client, allocator, &tabs.b);
}

test "a frame's main world is still announced with auxData.isDefault true, and a command given its context id runs in the frame" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var tabs = try TwoTabs.start(allocator, true);
    defer tabs.stop(allocator);
    const client = tabs.fx.client;

    // B's contexts were announced as its documents committed (Runtime was
    // enabled before the navigation): find a frame's main world.
    const context_id = while (true) {
        const created = try client.waitEventOn("Runtime.executionContextCreated", tabs.b.session);
        defer created.deinit();
        const frame = cdp.stringAt(created.value, "params.context.auxData.frameId") orelse continue;
        if (std.mem.eql(u8, frame, tabs.b.target)) continue;
        if (!std.mem.eql(u8, cdp.stringAt(created.value, "params.context.auxData.type").?, "default")) continue;
        try testing.expect(cdp.at(created.value, "params.context.auxData.isDefault").?.bool);
        break cdp.at(created.value, "params.context.id").?.integer;
    };
    var buffer: [256]u8 = undefined;
    const evaluated = try send(client, "Runtime.evaluate", try std.fmt.bufPrint(&buffer, "{{\"expression\":\"window === top\",\"contextId\":{d},\"returnByValue\":true}}", .{context_id}), tabs.b.session);
    defer evaluated.deinit();
    try testing.expect(!cdp.at(evaluated.value, "result.result.value").?.bool);
    try expectTop(client, allocator, &tabs.b);
}

test "callFunctionOn with no objectId and no context id is V8's own refusal, as in Chrome: it takes no default context" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var tabs = try TwoTabs.start(allocator, true);
    defer tabs.stop(allocator);
    const client = tabs.fx.client;

    // v8-runtime-agent-impl.cc V8RuntimeAgentImpl::callFunctionOn: none of
    // objectId, executionContextId, uniqueContextId - InvalidParams.
    const refused = try client.call("Runtime.callFunctionOn", "{\"functionDeclaration\":\"function() { return 1; }\",\"returnByValue\":true}", tabs.b.session);
    defer refused.deinit();
    try testing.expectEqual(@as(i64, -32602), cdp.at(refused.value, "error.code").?.integer);
    try testing.expectEqualStrings("Either objectId or executionContextId or uniqueContextId must be specified", cdp.stringAt(refused.value, "error.message").?);
}
