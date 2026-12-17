//! Lane bfh1 batch 2 (GitHub #534): a page of a tab the host made, kept in
//! the back/forward cache and shown again by a traversal, as the clients
//! that drive Crane over CDP wait for it. A restore loads nothing - the kept
//! document's load ran when it first loaded - so no Page.loadEventFired and
//! no lifecycle "load" come again; Chrome for Testing 157 sends none either
//! (wpt-results/lanes/bfh1/evidence/cdp-restore-probe/: four restores, each
//! frameStartedNavigating, frameStartedLoading, frameStoppedLoading, the
//! contexts again, pageshow, then frameNavigated type
//! BackForwardCacheRestore). Crane reports a restore as a commit (lifecycle
//! init with the restored document's loaderId, executionContextsCleared,
//! frameNavigated), then the page's pageshow, then frameStoppedLoading;
//! Chrome's own order is GitHub #567.
//!
//! - Puppeteer's goBack/goForward (LifecycleWatcher with waitUntil "load";
//!   puppeteer aee14430ade2, packages/puppeteer-core/src/cdp/
//!   LifecycleWatcher.ts #checkLifecycleComplete, Frame.ts
//!   _onLifecycleEvent and _onLoadingStopped) end when the main frame's
//!   lifecycle has "load" - a Page.lifecycleEvent "load", or
//!   Page.frameStoppedLoading, which adds it - and either its loaderId (its
//!   last lifecycle "init"'s) is not the one the wait began with, or the
//!   frame was swapped (Page.frameNavigated type BackForwardCacheRestore).
//!   The CDP test replays that rule over what a restore sends.
//! - Crane's MCP server's navigate_page back/forward (src/devtools/mcp/
//!   tools/pages.zig: Puppeteer's goBack/goForward, then WaitForHelper's
//!   wait for the navigation it saw start) end at that same point. The MCP
//!   test asserts each answer and that none of the server's waits ran out
//!   (Session.given_up_waits): an order, counted, never a time
//!   (tests/AGENTS.md).

const std = @import("std");
const testing = std.testing;
const Allocator = std.mem.Allocator;
const cdp = @import("cdp_client.zig");
const replay = @import("cdpr_replay.zig");
const Harness = @import("mcp1_harness.zig").Harness;
const LoopbackListener = @import("loopback_listener").LoopbackListener;
const give_up = @import("give_up");

// ============================================================================
// The site: two pages the back/forward cache may keep
// ============================================================================

/// A page that records each pageshow's `persisted` (`shown`) and logs it:
/// served with no Cache-Control, so that nothing but the cache's own rules
/// decides whether it is kept.
fn markup(comptime name: []const u8) []const u8 {
    return "<!doctype html><title>" ++ name ++ "</title><script>var shown = []; addEventListener('pageshow', (e) => { shown.push(e.persisted); console.log('pageshow ' + e.persisted); });</script><p>" ++ name;
}

/// A loopback HTTP server for /a.html and /b.html, answering each request on
/// a thread of its own with `Connection: close` (cdpr_replay.Site's shape,
/// over tests/support/loopback_listener.zig).
const Site = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),

    fn start(allocator: Allocator) !*Site {
        const self = try allocator.create(Site);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    /// Stop accepting, join, close - in that order - then wait out the
    /// requests being answered.
    fn stop(self: *Site) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        self.allocator.destroy(self);
    }

    /// `http://127.0.0.1:<port><path>`, in `arena`.
    fn url(self: *const Site, arena: Allocator, path: []const u8) ![]const u8 {
        return std.fmt.allocPrint(arena, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    fn serve(self: *Site) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const thread = std.Thread.spawn(.{}, answerAndClose, .{ self, stream }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            thread.detach();
        }
    }

    fn answerAndClose(self: *Site, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);
        answer(stream) catch {};
    }

    fn answer(stream: std.Io.net.Stream) !void {
        var input: [8192]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        const body: ?[]const u8 = if (std.mem.eql(u8, target, "/a.html"))
            comptime markup("a")
        else if (std.mem.eql(u8, target, "/b.html"))
            comptime markup("b")
        else
            null;
        var output: [1024]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        const out = &writer.interface;
        if (body) |text| {
            try out.print("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nConnection: close\r\n\r\n", .{text.len});
            try out.writeAll(text);
        } else {
            try out.writeAll("HTTP/1.1 404 Not Found\r\nContent-Type: text/plain\r\nContent-Length: 9\r\nConnection: close\r\n\r\nnot found");
        }
        try out.flush();
    }
};

// ============================================================================
// Crane's MCP server: navigate_page back and forward
// ============================================================================

fn expectFirstLine(text: []const u8, want: []const u8) !void {
    const end = std.mem.indexOfScalar(u8, text, '\n') orelse text.len;
    try testing.expectEqualStrings(want, text[0..end]);
}

/// navigate_page `type` (back or forward) with a timeout that is a give-up
/// limit, not a bound: a wait that ends at its event ends long before it.
fn traverse(h: *Harness, kind: []const u8) ![]const u8 {
    const arena = h.arena.allocator();
    const r = try h.tool("navigate_page", try std.fmt.allocPrint(arena, "{{\"pageId\":1,\"type\":\"{s}\",\"timeout\":{d}}}", .{ kind, give_up.default_ms }));
    return r.text;
}

/// The page's `shown`, joined: "false,true" for a page loaded, then shown
/// again from the back/forward cache.
fn shown(h: *Harness) ![]const u8 {
    const r = try h.tool("evaluate_script", "{\"pageId\":1,\"function\":\"() => shown.join()\"}");
    try testing.expect(!r.is_error);
    return r.text;
}

test "navigate_page back and forward between pages the back/forward cache keeps: each answers when the kept page shows again, as Puppeteer's goBack resolves on a restore, with no wait of the server's running out" {
    var h: Harness = .{};
    try h.start();
    defer h.stop();
    const site = try Site.start(testing.allocator);
    defer site.stop();
    const arena = h.arena.allocator();
    const a = try site.url(arena, "/a.html");
    const b = try site.url(arena, "/b.html");

    var r = try h.tool("navigate_page", try std.fmt.allocPrint(arena, "{{\"pageId\":1,\"url\":\"{s}\"}}", .{a}));
    try expectFirstLine(r.text, try std.fmt.allocPrint(arena, "Successfully navigated to {s}.", .{a}));
    r = try h.tool("navigate_page", try std.fmt.allocPrint(arena, "{{\"pageId\":1,\"url\":\"{s}\"}}", .{b}));
    try expectFirstLine(r.text, try std.fmt.allocPrint(arena, "Successfully navigated to {s}.", .{b}));

    const session = h.mcp_server.session;
    // Back: a is shown again from the cache. Its answer comes at the
    // restore's frameStoppedLoading - goBack's wait, then WaitForHelper's
    // for the navigation it saw start - with neither waiting out its time.
    session.given_up_waits = 0;
    try expectFirstLine(try traverse(&h, "back"), try std.fmt.allocPrint(arena, "Successfully navigated back to {s}.", .{a}));
    try testing.expectEqual(@as(u32, 0), session.given_up_waits);
    try testing.expect(std.mem.indexOf(u8, try shown(&h), "false,true") != null);

    // Forward: b, kept when the traversal left it, likewise.
    session.given_up_waits = 0;
    try expectFirstLine(try traverse(&h, "forward"), try std.fmt.allocPrint(arena, "Successfully navigated forward to {s}.", .{b}));
    try testing.expectEqual(@as(u32, 0), session.given_up_waits);
    try testing.expect(std.mem.indexOf(u8, try shown(&h), "false,true") != null);
}

// ============================================================================
// Puppeteer's rule over the CDP events of a restore
// ============================================================================

/// Puppeteer's CdpFrame, the part of the main frame its LifecycleWatcher
/// reads: the loaderId of its last lifecycle "init" and whether its
/// lifecycle has "load" since (Frame.ts _onLifecycleEvent: "init" sets the
/// loaderId and clears the set; _onLoadingStopped adds DOMContentLoaded and
/// load). Strings are BORROWED from the recorder's log.
const PuppeteerFrame = struct {
    id: []const u8,
    /// The page session it hears.
    session: []const u8,
    loader_id: []const u8 = "",
    load: bool = false,
    /// How much of the log it has heard.
    heard: usize = 0,

    /// The frame's state after every message of its session the log holds.
    fn catchUp(self: *PuppeteerFrame, rec: *const replay.Recorder) void {
        while (self.heard < rec.log.items.len) : (self.heard += 1) self.apply(rec.at(self.heard));
    }

    /// The frame's state after `message`.
    fn apply(self: *PuppeteerFrame, message: std.json.Value) void {
        if (!std.mem.eql(u8, cdp.stringAt(message, "sessionId") orelse "", self.session)) return;
        const method = cdp.stringAt(message, "method") orelse return;
        const frame_id = cdp.stringAt(message, "params.frameId") orelse return;
        if (!std.mem.eql(u8, frame_id, self.id)) return;
        if (std.mem.eql(u8, method, "Page.lifecycleEvent")) {
            const name = cdp.stringAt(message, "params.name") orelse return;
            if (std.mem.eql(u8, name, "init")) {
                self.loader_id = cdp.stringAt(message, "params.loaderId") orelse "";
                self.load = false;
            }
            if (std.mem.eql(u8, name, "load")) self.load = true;
        } else if (std.mem.eql(u8, method, "Page.frameStoppedLoading")) {
            self.load = true;
        }
    }
};

/// LifecycleWatcher(frame, ["load"]) for a navigation: the loaderId it began
/// with, and whether the frame was swapped (a frameNavigated of type
/// BackForwardCacheRestore: #navigated -> #frameSwapped).
const Watcher = struct {
    initial_loader_id: []const u8,
    swapped: bool = false,

    /// Whether the new-document navigation it waits for resolved with
    /// `message` (#checkLifecycleComplete, after the frame applied it).
    fn resolvedWith(self: *Watcher, frame: *const PuppeteerFrame, message: std.json.Value) bool {
        const method = cdp.stringAt(message, "method") orelse "";
        if (std.mem.eql(u8, method, "Page.frameNavigated")) {
            const id = cdp.stringAt(message, "params.frame.id") orelse "";
            const kind = cdp.stringAt(message, "params.type") orelse "";
            if (std.mem.eql(u8, id, frame.id) and std.mem.eql(u8, kind, "BackForwardCacheRestore")) self.swapped = true;
        }
        return frame.load and (self.swapped or !std.mem.eql(u8, frame.loader_id, self.initial_loader_id));
    }
};

/// The first Runtime.consoleAPICalled on `session` at or after `from` whose
/// first argument is `text`.
fn awaitConsole(rec: *replay.Recorder, session: []const u8, from: usize, text: []const u8) !usize {
    var i = from;
    while (true) {
        const index = try rec.awaitEvent("Runtime.consoleAPICalled", session, i, &.{});
        const args = cdp.at(rec.at(index), "params.args") orelse return error.MissingField;
        if (args == .array and args.array.items.len > 0) {
            if (cdp.stringAt(args.array.items[0], "value")) |value| if (std.mem.eql(u8, value, text)) return index;
        }
        i = index + 1;
    }
}

/// Puppeteer's goBack (offset -1) or goForward (+1) - Page.getNavigationHistory,
/// then Page.navigateToHistoryEntry under a LifecycleWatcher begun before it
/// - over a traversal to a page the back/forward cache shows again. Returns
/// the method of the event the navigation resolved with.
fn traverseWithPuppeteersRule(arena: Allocator, rec: *replay.Recorder, frame: *PuppeteerFrame, offset: i64) ![]const u8 {
    const session = frame.session;
    const history = try rec.result(try rec.send("Page.getNavigationHistory", "{}", session));
    const index = history.object.get("currentIndex").?.integer + offset;
    const entry = history.object.get("entries").?.array.items[@intCast(index)];
    // The frame as Puppeteer knows it when the wait begins.
    frame.catchUp(rec);
    var watcher: Watcher = .{ .initial_loader_id = frame.loader_id };
    const from = rec.log.items.len;
    _ = try rec.send("Page.navigateToHistoryEntry", try std.fmt.allocPrint(arena, "{{\"entryId\":{d}}}", .{entry.object.get("id").?.integer}), session);
    // The kept page's pageshow (persisted), then a command its agent
    // answers after the traversal's task: every event the restore sent
    // comes before that answer.
    _ = try awaitConsole(rec, session, from, "pageshow true");
    const fence = try rec.awaitResponse(try rec.send("Runtime.evaluate", "{\"expression\":\"shown.join()\",\"returnByValue\":true}", session));
    try testing.expectEqualStrings("false,true", cdp.stringAt(rec.at(fence), "result.result.value") orelse "");
    var resolved_with: ?[]const u8 = null;
    while (frame.heard < fence) : (frame.heard += 1) {
        const message = rec.at(frame.heard);
        frame.apply(message);
        if (resolved_with == null and watcher.resolvedWith(frame, message)) resolved_with = cdp.stringAt(message, "method") orelse "?";
    }
    return resolved_with orelse error.NavigationNeverResolved;
}

test "Puppeteer's goBack and goForward resolve on a restore from the back/forward cache in a tab the host made: at frameStoppedLoading, after the restored document's lifecycle init with a loaderId of its own" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    // A Browser with one tab the host made (BrowserHost.createTab), the
    // remote end on it, and a client of its browser target.
    const fixture = try replay.Fixture.start(allocator);
    defer fixture.stop();
    const rec = &fixture.rec;

    const targets = try rec.result(try rec.send("Target.getTargets", "{}", ""));
    var target_id: []const u8 = "";
    for (targets.object.get("targetInfos").?.array.items) |info| {
        if (std.mem.eql(u8, info.object.get("type").?.string, "page")) target_id = info.object.get("targetId").?.string;
    }
    try testing.expect(target_id.len != 0);
    const attached = try rec.result(try rec.send("Target.attachToTarget", try std.fmt.allocPrint(arena, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target_id}), ""));
    const session = try arena.dupe(u8, attached.object.get("sessionId").?.string);
    // FrameManager.initialize's commands: Page.enable, the frame tree, the
    // lifecycle events, Runtime.enable.
    _ = try rec.awaitResponse(try rec.send("Page.enable", "{}", session));
    const tree = try rec.result(try rec.send("Page.getFrameTree", "{}", session));
    var frame: PuppeteerFrame = .{ .id = try arena.dupe(u8, cdp.stringAt(tree, "frameTree.frame.id") orelse return error.MissingField), .session = session };
    _ = try rec.awaitResponse(try rec.send("Page.setLifecycleEventsEnabled", "{\"enabled\":true}", session));
    _ = try rec.awaitResponse(try rec.send("Runtime.enable", "{}", session));

    for ([_][]const u8{ "/a.html", "/b.html" }) |path| {
        const from = rec.log.items.len;
        _ = try rec.result(try rec.send("Page.navigate", try std.fmt.allocPrint(arena, "{{\"url\":\"{s}\"}}", .{try site.url(arena, path)}), session));
        _ = try rec.awaitEvent("Page.loadEventFired", session, from, &.{});
    }

    // Back to a, then forward to b: each shown again from the cache, each
    // resolved by the restore's frameStoppedLoading - the 'load' it adds
    // after the lifecycle init that gave the frame the restored document's
    // own loaderId.
    try testing.expectEqualStrings("Page.frameStoppedLoading", try traverseWithPuppeteersRule(arena, rec, &frame, -1));
    try testing.expectEqualStrings("Page.frameStoppedLoading", try traverseWithPuppeteersRule(arena, rec, &frame, 1));
}
