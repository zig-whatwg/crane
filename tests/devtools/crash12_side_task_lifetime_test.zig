//! A task the remote end posts to a Browser's thread never outlives what it
//! reads (GH #199, lane crash12).
//!
//! The remote end's record of a Browser (devtools BrowserSide) and the
//! server itself are freed by Server.stop once the side's uninstall has run
//! on the Browser's thread (browser_side.uninstallAndWaitAborting, then
//! Server.freeContext). The tasks the DevTools thread posts to that thread -
//! Target.closeTarget's close, createTarget's tab, activateTarget,
//! Security.setIgnoreCertificateErrors, Browser.getWindowForTarget, the
//! popup hold - read the side (its allocator, at least) and createTarget's
//! reads the server. Each was posted before the uninstall and was taken to
//! run before it. Two orders break that:
//! - the uninstall is a session message, which a pause of the Browser's
//!   thread runs ahead of every ordinary task (the CPU throttle's debt,
//!   BrowserPause.pauseUntilDeadline, as Chrome's inspector tasks interrupt
//!   a throttled main thread; a debugger pause);
//! - a task the DevTools thread runs after StopTask in the same batch posts
//!   one after the uninstall: CreatedTab, for a tab Target.closeTarget
//!   cancelled before its Browser had made it (G7's crash in CI at
//!   c34e17d7d: a protection fault in CloseTabTask.run's free, its side
//!   freed and poisoned).
//! And after Target.disposeBrowserContext the context's Browser host itself
//! is freed while the DevTools thread may still post through it.
//!
//! Each test puts the Browser's thread or the DevTools thread where the
//! order happens (a gate task, the throttle's long debt) and runs under the
//! poisoning DebugAllocator: before the fix each faulted reading freed
//! memory.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const platform = @import("platform");
const give_up = @import("give_up");
const cdp = @import("cdp_client.zig");
const site_mod = @import("cdpt2_site.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

fn nowMs() i64 {
    return platform.monotonicMillis();
}

fn sleepMs(ms: u64) void {
    platform.sleepThread(ms * std.time.ns_per_ms);
}

/// Wait until `flag` is set, until the give-up limit.
fn waitFor(flag: *const std.atomic.Value(bool)) !void {
    const deadline = give_up.Deadline.default();
    while (!flag.load(.acquire)) {
        if (deadline.expired()) return error.NeverSet;
        sleepMs(1);
    }
}

fn connectBrowser(allocator: std.mem.Allocator, server: *devtools.Server) !*cdp.Client {
    var path_buffer: [96]u8 = undefined;
    const path = try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()});
    const client = try cdp.Client.openWebSocket(allocator, server.port, path, null);
    if (client.upgrade_status != 101) return error.UpgradeRefused;
    return client;
}

/// A task that holds the Browser's thread until the test opens it (or 20 s
/// pass: the test then fails instead of hanging).
const Gate = struct {
    entered: std.atomic.Value(bool) = .init(false),
    open: std.atomic.Value(bool) = .init(false),
    timed_out: std.atomic.Value(bool) = .init(false),

    fn hold(self: *Gate, host: *BrowserHost) !void {
        if (!host.post(self, run, drop)) return error.BrowserGone;
        try waitFor(&self.entered);
    }

    fn run(context: ?*anyopaque, _: *Browser) void {
        const self: *Gate = @ptrCast(@alignCast(context.?));
        self.entered.store(true, .release);
        const deadline = give_up.Deadline.default();
        while (!self.open.load(.acquire)) {
            if (deadline.expired()) {
                self.timed_out.store(true, .release);
                return;
            }
            sleepMs(1);
        }
    }

    fn drop(context: ?*anyopaque) void {
        const self: *Gate = @ptrCast(@alignCast(context.?));
        self.entered.store(true, .release);
    }
};

fn noop(_: ?*anyopaque, _: *Browser) void {}

/// The id of the first target of `kind` Target.getTargets lists, OWNED.
fn firstTargetOf(allocator: std.mem.Allocator, client: *cdp.Client, kind: []const u8) ![]u8 {
    const listed = try client.call("Target.getTargets", "{}", "");
    defer listed.deinit();
    for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
        if (std.mem.eql(u8, cdp.stringAt(info, "type").?, kind)) return allocator.dupe(u8, cdp.stringAt(info, "targetId").?);
    }
    return error.NoTarget;
}

fn expectNoError(parsed: std.json.Parsed(std.json.Value)) !void {
    defer parsed.deinit();
    if (cdp.at(parsed.value, "error")) |err| {
        std.debug.print("unexpected error: {f}\n", .{std.json.fmt(err, .{})});
        return error.CommandFailed;
    }
}

// ============================================================================
// The G7 order: a cancelled tab made after the server's stop began
// ============================================================================

/// DevTools thread: holds it until the server's stop has posted StopTask
/// behind this task, then (1) posts `GateBrowser` behind StopTask, (2) lets
/// the Browser make the tab closeTarget cancelled - its CreatedTab follows
/// StopTask too - and (3) waits until it has. The next batch is StopTask,
/// GateBrowser, the tab's tab_created and CreatedTab, in that order.
const HoldDevtools = struct {
    host: *BrowserHost,
    making_gate: *Gate,
    late_gate: *Gate,
    held: *std.atomic.Value(bool),

    pub fn run(self: *HoldDevtools, server: *devtools.Server) void {
        self.held.store(true, .release);
        const deadline = give_up.Deadline.default();
        while (!(server.stopping.load(.acquire) and server.inbox.hasPosted())) {
            if (deadline.expired()) return;
            sleepMs(1);
        }
        _ = server.postTask(GateBrowser, .{ .host = self.host, .gate = self.late_gate });
        self.making_gate.open.store(true, .release);
        self.host.call(null, noop) catch {};
    }

    pub fn drop(_: *HoldDevtools, _: std.mem.Allocator) void {}
};

/// DevTools thread, after StopTask's uninstall: hold the Browser's thread,
/// so what CreatedTab posts next is still queued when the stop frees the
/// side.
const GateBrowser = struct {
    host: *BrowserHost,
    gate: *Gate,

    pub fn run(self: *GateBrowser, _: *devtools.Server) void {
        _ = self.host.post(self.gate, Gate.run, Gate.drop);
    }

    pub fn drop(_: *GateBrowser, _: std.mem.Allocator) void {}
};

const StopInThread = struct {
    fn run(server: *devtools.Server) void {
        server.stop();
    }
};

test "G7's order: a tab closed before its Browser made it, made after the server's stop began, with the DevTools thread's StopTask ahead of its CreatedTab - the tab is closed, and no close reads the freed context" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const before = try host.listTabs(allocator);
    const tabs_before = before.len;
    Browser.freeTabs(allocator, before);

    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    var server_stopped = false;
    defer if (!server_stopped) server.stop();
    const client = try connectBrowser(allocator, server);
    var client_closed = false;
    defer if (!client_closed) client.close();

    // The Browser's thread is busy: createTarget's tab waits to be made.
    var making_gate: Gate = .{};
    var late_gate: Gate = .{};
    defer {
        making_gate.open.store(true, .release);
        late_gate.open.store(true, .release);
    }
    try making_gate.hold(host);
    const created = try client.call("Target.createTarget", "{\"url\":\"about:blank\"}", "");
    defer created.deinit();
    const page_id = cdp.stringAt(created.value, "result.targetId").?;
    var params_buffer: [96]u8 = undefined;
    // Closed before it was made: the making is cancelled (Server.cancelPendingTab).
    try expectNoError(try client.call("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{page_id}), ""));

    var held: std.atomic.Value(bool) = .init(false);
    try testing.expect(server.postTask(HoldDevtools, .{ .host = host, .making_gate = &making_gate, .late_gate = &late_gate, .held = &held }));
    try waitFor(&held);
    const stopper = try std.Thread.spawn(.{}, StopInThread.run, .{server});
    stopper.join();
    server_stopped = true;
    client.close();
    client_closed = true;
    try testing.expect(!making_gate.timed_out.load(.acquire));
    try waitFor(&late_gate.entered);

    // The close CreatedTab posted runs now, the side freed.
    late_gate.open.store(true, .release);
    const after = try host.listTabs(allocator);
    defer Browser.freeTabs(allocator, after);
    try testing.expect(!late_gate.timed_out.load(.acquire));
    // The tab the client closed is closed.
    try testing.expectEqual(tabs_before, after.len);
}

// ============================================================================
// The throttle's order: the uninstall runs inside the debt's pause, ahead of
// the tasks posted before it
// ============================================================================

/// A task of `busy_ms` work: with the rate at 1000 the loop owes a pause of
/// ~999 times it after it (capped at 10 s: event_loop.max_throttle_debt_ns),
/// and the session messages posted meanwhile run inside that pause.
const Busy = struct {
    done: std.atomic.Value(bool) = .init(false),
    const busy_ms = 30;

    fn run(context: ?*anyopaque, _: *Browser) void {
        const self: *Busy = @ptrCast(@alignCast(context.?));
        const until = nowMs() + busy_ms;
        while (nowMs() < until) {}
        self.done.store(true, .release);
    }

    fn drop(context: ?*anyopaque) void {
        const self: *Busy = @ptrCast(@alignCast(context.?));
        self.done.store(true, .release);
    }
};

/// A Browser, a server on it, a client attached to its first page with the
/// CPU throttled 1000x, and the Browser's thread paying a ~10 s debt.
const Throttled = struct {
    allocator: std.mem.Allocator,
    host: *BrowserHost,
    server: ?*devtools.Server,
    client: ?*cdp.Client,
    page_id: []u8,
    tabs_before: usize,

    fn start(allocator: std.mem.Allocator) !Throttled {
        const host = try BrowserHost.start(allocator, .{});
        errdefer host.stop();
        const before = try host.listTabs(allocator);
        const tabs_before = before.len;
        Browser.freeTabs(allocator, before);
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        errdefer server.stop();
        const client = try connectBrowser(allocator, server);
        errdefer client.close();
        const page_id = try firstTargetOf(allocator, client, "page");
        errdefer allocator.free(page_id);
        var params_buffer: [160]u8 = undefined;
        const attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{page_id}), "");
        defer attached.deinit();
        const session = cdp.stringAt(attached.value, "result.sessionId") orelse return error.NotAttached;
        try expectNoError(try client.call("Emulation.setCPUThrottlingRate", "{\"rate\":1000}", session));
        // A task of the loop's own: the debt it owes is paid as a pause.
        var busy: Busy = .{};
        if (!host.post(&busy, Busy.run, Busy.drop)) return error.BrowserGone;
        try waitFor(&busy.done);
        return .{ .allocator = allocator, .host = host, .server = server, .client = client, .page_id = page_id, .tabs_before = tabs_before };
    }

    /// The server stops inside the pause (its uninstall a session message
    /// the pause runs), then the debt ends as the host's stop ends it, and
    /// the tasks posted before the uninstall run. Returns the tab count then.
    fn stopServerThenRunQueued(self: *Throttled) !usize {
        self.server.?.stop();
        self.server = null;
        self.client.?.close();
        self.client = null;
        self.host.pause.?.interruptThrottle();
        const after = try self.host.listTabs(self.allocator);
        defer Browser.freeTabs(self.allocator, after);
        return after.len;
    }

    fn deinit(self: *Throttled) void {
        if (self.client) |c| c.close();
        if (self.server) |s| s.stop();
        self.allocator.free(self.page_id);
        self.host.stop();
    }

    fn targetParams(self: *Throttled, buffer: []u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "{{\"targetId\":\"{s}\"}}", .{self.page_id});
    }
};

test "Target.closeTarget while the CPU throttle's debt holds the Browser, then the server's stop: the close runs after the context is freed, reads none of it, and the tab is closed" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var t = try Throttled.start(gpa.allocator());
    defer t.deinit();
    var buffer: [128]u8 = undefined;
    try expectNoError(try t.client.?.call("Target.closeTarget", try t.targetParams(&buffer), ""));
    try testing.expectEqual(t.tabs_before - 1, try t.stopServerThenRunQueued());
}

test "Target.createTarget while the CPU throttle's debt holds the Browser, then the server's stop: the tab is made after the server is freed, and nothing reads the server" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var t = try Throttled.start(gpa.allocator());
    defer t.deinit();
    try expectNoError(try t.client.?.call("Target.createTarget", "{\"url\":\"about:blank\"}", ""));
    try testing.expectEqual(t.tabs_before + 1, try t.stopServerThenRunQueued());
}

test "Target.activateTarget while the CPU throttle's debt holds the Browser, then the server's stop: the activation runs after the context is freed and reads none of it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var t = try Throttled.start(gpa.allocator());
    defer t.deinit();
    var buffer: [128]u8 = undefined;
    try expectNoError(try t.client.?.call("Target.activateTarget", try t.targetParams(&buffer), ""));
    try testing.expectEqual(t.tabs_before, try t.stopServerThenRunQueued());
}

test "Security.setIgnoreCertificateErrors while the CPU throttle's debt holds the Browser, then the server's stop: the setting runs after the context is freed and reads none of it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var t = try Throttled.start(gpa.allocator());
    defer t.deinit();
    try expectNoError(try t.client.?.call("Security.setIgnoreCertificateErrors", "{\"ignore\":true}", ""));
    try testing.expectEqual(t.tabs_before, try t.stopServerThenRunQueued());
}

test "Browser.getWindowForTarget while the CPU throttle's debt holds the Browser, then the server's stop: the window task runs after the context is freed and reads none of it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var t = try Throttled.start(gpa.allocator());
    defer t.deinit();
    // Answered from the Browser's thread, after the debt: sent, not waited for.
    var buffer: [160]u8 = undefined;
    try t.client.?.sendText(try std.fmt.bufPrint(&buffer, "{{\"id\":9001,\"method\":\"Browser.getWindowForTarget\",\"params\":{{\"targetId\":\"{s}\"}}}}", .{t.page_id}));
    // A DevTools-thread round trip: the window task is posted by now.
    try expectNoError(try t.client.?.call("Browser.getVersion", "{}", ""));
    try testing.expectEqual(t.tabs_before, try t.stopServerThenRunQueued());
}

test "Target.setAutoAttach waiting for the debugger while the CPU throttle's debt holds the Browser, then the server's stop: the popup holds it posts run after the context is freed and read none of it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var t = try Throttled.start(gpa.allocator());
    defer t.deinit();
    // The hold for popups (HoldPopupsTask), and the stop's detach lets it go
    // again (another, posted before the uninstall).
    try expectNoError(try t.client.?.call("Target.setAutoAttach", "{\"autoAttach\":true,\"waitForDebuggerOnStart\":true,\"flatten\":true}", ""));
    try testing.expectEqual(t.tabs_before, try t.stopServerThenRunQueued());
}

// ============================================================================
// A disposed context's Browser host is freed: nothing posts through it
// ============================================================================

/// DevTools thread: holds it until the client's disposeBrowserContext has
/// arrived behind this task, then lets the context's Browser make the tab
/// closeTarget cancelled and waits until it has - its CreatedTab comes after
/// the dispose, which stops and frees the Browser's host.
const HoldForDispose = struct {
    host: *BrowserHost,
    making_gate: *Gate,
    held: *std.atomic.Value(bool),

    pub fn run(self: *HoldForDispose, server: *devtools.Server) void {
        self.held.store(true, .release);
        const deadline = give_up.Deadline.default();
        while (!server.inbox.hasPosted()) {
            if (deadline.expired()) return;
            sleepMs(1);
        }
        self.making_gate.open.store(true, .release);
        self.host.call(null, noop) catch {};
    }

    pub fn drop(_: *HoldForDispose, _: std.mem.Allocator) void {}
};

/// The answer to command `id`, reading the wire (and what is queued) until
/// it comes. Other messages stay queued.
fn answerOf(client: *cdp.Client, id: i64) !std.json.Parsed(std.json.Value) {
    var prefix_buffer: [32]u8 = undefined;
    const prefix = try std.fmt.bufPrint(&prefix_buffer, "{{\"id\":{d},", .{id});
    while (true) {
        for (client.queued.items, 0..) |text, i| {
            if (!std.mem.startsWith(u8, text, prefix)) continue;
            const owned = client.queued.orderedRemove(i);
            defer client.allocator.free(owned);
            return std.json.parseFromSlice(std.json.Value, client.allocator, owned, .{});
        }
        const reply = try client.call("Browser.getVersion", "{}", "");
        reply.deinit();
    }
}

fn createContext(client: *cdp.Client, server: *devtools.Server, id_buffer: []u8) !struct { id: []const u8, host: *BrowserHost } {
    const created = try client.call("Target.createBrowserContext", "{}", "");
    defer created.deinit();
    const id = cdp.stringAt(created.value, "result.browserContextId").?;
    @memcpy(id_buffer[0..id.len], id);
    const context = server.findContext(id) orelse return error.NoContext;
    return .{ .id = id_buffer[0..id.len], .host = context.host };
}

test "a tab of a created context closed before it was made, then the context disposed: its making ends after the context's Browser host is freed, and nothing posts through it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer server.stop();
    const client = try connectBrowser(allocator, server);
    defer client.close();

    var id_buffer: [64]u8 = undefined;
    const context = try createContext(client, server, &id_buffer);
    var making_gate: Gate = .{};
    defer making_gate.open.store(true, .release);
    try making_gate.hold(context.host);
    var params_buffer: [160]u8 = undefined;
    const created = try client.call("Target.createTarget", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"about:blank\",\"browserContextId\":\"{s}\"}}", .{context.id}), "");
    defer created.deinit();
    const page_id = cdp.stringAt(created.value, "result.targetId").?;
    try expectNoError(try client.call("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{page_id}), ""));

    var held: std.atomic.Value(bool) = .init(false);
    try testing.expect(server.postTask(HoldForDispose, .{ .host = context.host, .making_gate = &making_gate, .held = &held }));
    try waitFor(&held);
    try client.sendText(try std.fmt.bufPrint(&params_buffer, "{{\"id\":9002,\"method\":\"Target.disposeBrowserContext\",\"params\":{{\"browserContextId\":\"{s}\"}}}}", .{context.id}));
    try expectNoError(try answerOf(client, 9002));
    // The DevTools thread ran the CreatedTab that followed the dispose.
    try expectNoError(try client.call("Browser.getVersion", "{}", ""));
    try testing.expect(!making_gate.timed_out.load(.acquire));
}

/// Opens `gate` after `ms` (a thread of its own).
const OpenLater = struct {
    fn run(gate: *Gate, ms: u64) void {
        sleepMs(ms);
        gate.open.store(true, .release);
    }
};

/// Server.stop on a thread of its own, with a watchdog: a stop that has not
/// returned in 15 s is a hang the test cannot clean up after - it ends the
/// process, naming it.
const WatchedStop = struct {
    done: std.atomic.Value(bool) = .init(false),

    fn run(self: *WatchedStop, server: *devtools.Server) void {
        server.stop();
        self.done.store(true, .release);
    }

    fn stop(self: *WatchedStop, server: *devtools.Server) !void {
        const thread = try std.Thread.spawn(.{}, run, .{ self, server });
        const deadline = give_up.Deadline.default();
        while (!self.done.load(.acquire)) {
            if (deadline.expired()) @panic("Server.stop has not returned in 60 s: the DevTools thread is stuck (a renewal through a freed Browser host locks a freed mutex)");
            sleepMs(5);
        }
        thread.join();
    }
};

test "a tab of a created context closed while its Browser is busy, then the server stopped: the close's abort watch renews nothing through the context's stopped Browser host" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    var server_stopped = false;
    defer if (!server_stopped) server.stop();
    const client = try connectBrowser(allocator, server);
    defer client.close();

    var id_buffer: [64]u8 = undefined;
    const context = try createContext(client, server, &id_buffer);
    var params_buffer: [160]u8 = undefined;
    const created = try client.call("Target.createTarget", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"about:blank\",\"browserContextId\":\"{s}\"}}", .{context.id}), "");
    defer created.deinit();
    const page_id = cdp.stringAt(created.value, "result.targetId").?;
    // The tab is made, and the DevTools thread knows it (its CreatedTab ran).
    try context.host.call(null, noop);
    try expectNoError(try client.call("Browser.getVersion", "{}", ""));

    // The context's Browser is busy: the close's abort stays undecided, so
    // its watch renews it every abort_renew_ms (Server.watchAbort).
    var busy: Gate = .{};
    defer busy.open.store(true, .release);
    try busy.hold(context.host);
    try expectNoError(try client.call("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{page_id}), ""));
    // The server's stop waits on that Browser for its uninstall, then stops
    // and frees its host; the watch is still listed when StopTask's batch
    // ends and the DevTools thread checks it.
    const opener = try std.Thread.spawn(.{}, OpenLater.run, .{ &busy, 300 });
    var stop: WatchedStop = .{};
    try stop.stop(server);
    server_stopped = true;
    opener.join();
    try testing.expect(!busy.timed_out.load(.acquire));
}

// ============================================================================
// One red per task type the side's holders cover
// ============================================================================

/// The loop throttled 1000x by a host command (what Emulation.
/// setCPUThrottlingRate sets), then a task of 30 ms: the loop pays a ~10 s
/// debt as a pause, which runs the session messages posted meanwhile.
const HostThrottle = struct {
    fn setRate(_: ?*anyopaque, b: *Browser) void {
        if (b.event_loop) |loop| loop.setCpuThrottlingRate(1000.0);
    }

    fn start(host: *BrowserHost) !void {
        try host.call(null, setRate);
        var busy: Busy = .{};
        if (!host.post(&busy, Busy.run, Busy.drop)) return error.BrowserGone;
        try waitFor(&busy.done);
    }
};

test "Runtime.runIfWaitingForDebugger on a held tab's session while the CPU throttle's debt holds the Browser, then the server's stop: the release runs after the context is freed and reads none of it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    var server_stopped = false;
    defer if (!server_stopped) server.stop();
    const client = try connectBrowser(allocator, server);
    var client_closed = false;
    defer if (!client_closed) client.close();

    // Puppeteer's launch: tab targets attached, waiting for the debugger.
    try expectNoError(try client.call("Target.setAutoAttach", "{\"autoAttach\":true,\"waitForDebuggerOnStart\":true,\"flatten\":true,\"filter\":[{\"type\":\"page\",\"exclude\":true},{}]}", ""));
    _ = client.dropQueued("Target.attachedToTarget");
    try expectNoError(try client.call("Target.createTarget", "{\"url\":\"about:blank\"}", ""));
    const tab = blk: while (true) {
        const attached = try client.waitEvent("Target.attachedToTarget");
        if (std.mem.eql(u8, cdp.stringAt(attached.value, "params.targetInfo.type").?, "tab")) break :blk attached;
        attached.deinit();
    };
    defer tab.deinit();
    try testing.expect(cdp.at(tab.value, "params.waitingForDebugger").?.bool);
    const tab_session = cdp.stringAt(tab.value, "params.sessionId").?;
    // The tab is made, held for the debugger.
    try host.call(null, noop);

    try HostThrottle.start(host);
    // Answered on the DevTools thread; the release (ReleaseTask) waits out
    // the debt behind the pause.
    try expectNoError(try client.call("Runtime.runIfWaitingForDebugger", "{}", tab_session));
    server.stop();
    server_stopped = true;
    client.close();
    client_closed = true;
    host.pause.?.interruptThrottle();
    const after = try host.listTabs(allocator);
    Browser.freeTabs(allocator, after);
}

test "a side's install posted while the CPU throttle's debt holds the Browser, overtaken by its uninstall: it installs nothing and reads no freed record" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    var context_id: [32]u8 = undefined;
    @memset(&context_id, 'C');
    const Sink = struct {
        posted: usize = 0,
        fn post(context: *anyopaque, side: *devtools.BrowserSide, event: devtools.browser_side.TargetEvent) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            self.posted += 1;
            switch (event) {
                .navigated => |navigated| side.allocator.free(navigated.url),
                .title_changed => |changed| side.allocator.free(changed.title),
                else => {},
            }
        }
    };
    var sink: Sink = .{};
    const side = try devtools.BrowserSide.create(allocator, host, 0xC0FFEE, context_id, .{ .context = &sink, .post = Sink.post });

    try HostThrottle.start(host);
    // The install (an ordinary task, Server.addContext's `.post`) waits out
    // the debt; the uninstall (a session message) runs inside the pause.
    try devtools.browser_side.InstallTask.post(side);
    devtools.browser_side.uninstallAndWait(side);
    // The server's reference goes (Server.freeContext).
    side.release();
    host.pause.?.interruptThrottle();
    const after = try host.listTabs(allocator);
    Browser.freeTabs(allocator, after);
    // Nothing listened: no tab of the Browser was reported.
    try testing.expectEqual(@as(usize, 0), sink.posted);
}

// ============================================================================
// The Fetch interception's tasks (GH #199's last path, lane cdp3)
// ============================================================================

/// A Browser on its first tab showing a page of a loopback site, a server on
/// it, a client attached to that page with Fetch enabled as `fetch_enable`
/// says, and the page's fetch() of the site's /data.json held
/// (Fetch.requestPaused): `window.answer` is its text.
const HeldFetch = struct {
    allocator: std.mem.Allocator,
    site: *site_mod.Site,
    host: *BrowserHost,
    server: ?*devtools.Server,
    client: ?*cdp.Client,
    tab: Browser.TabId,
    page_id: []u8,
    session: []u8,
    request_id: []u8,

    fn start(allocator: std.mem.Allocator, fetch_enable: []const u8) !HeldFetch {
        const site = try site_mod.Site.start(allocator);
        errdefer site.stop();
        const host = try BrowserHost.start(allocator, .{});
        errdefer host.stop();
        const tabs = try host.listTabs(allocator);
        defer Browser.freeTabs(allocator, tabs);
        if (tabs.len == 0) return error.NoTab;
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        errdefer server.stop();
        const client = try connectBrowser(allocator, server);
        errdefer client.close();
        const page_id = try firstTargetOf(allocator, client, "page");
        errdefer allocator.free(page_id);
        var buffer: [256]u8 = undefined;
        const attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{page_id}), "");
        defer attached.deinit();
        const session = try allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId") orelse return error.NotAttached);
        errdefer allocator.free(session);
        // A document of the site's origin, so its fetch of /data.json is
        // same-origin (the site answers any other path with a text/plain
        // 404, a document all the same).
        var url_buffer: [96]u8 = undefined;
        try expectNoError(try client.call("Page.navigate", try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\"}}", .{try site.url(&url_buffer, "/page")}), session));
        try expectNoError(try client.call("Fetch.enable", fetch_enable, session));
        try expectNoError(try client.call("Runtime.evaluate", try std.fmt.bufPrint(&buffer, "{{\"expression\":\"window.answer = fetch('{s}').then(r => r.text()); 0\"}}", .{try site.url(&url_buffer, "/data.json")}), session));
        const paused = try client.waitEvent("Fetch.requestPaused");
        defer paused.deinit();
        const request_id = try allocator.dupe(u8, cdp.stringAt(paused.value, "params.requestId").?);
        return .{ .allocator = allocator, .site = site, .host = host, .server = server, .client = client, .tab = tabs[0].id, .page_id = page_id, .session = session, .request_id = request_id };
    }

    /// The server stops (inside the throttle's pause, its uninstall a session
    /// message the pause runs; the server lets go of the side), then the
    /// debt ends and the tasks posted before the uninstall run.
    fn stopServerThenRunQueued(self: *HeldFetch) !void {
        self.server.?.stop();
        self.server = null;
        self.client.?.close();
        self.client = null;
        self.host.pause.?.interruptThrottle();
        const after = try self.host.listTabs(self.allocator);
        Browser.freeTabs(self.allocator, after);
    }

    /// `window.answer`, settled: the RemoteValue's JSON, OWNED.
    fn answer(self: *HeldFetch) ![]u8 {
        const result = try self.host.evaluate(self.allocator, self.tab, "window.answer", .{ .await_promise = true }, give_up.hostCall(give_up.default_ms));
        return result.json;
    }

    fn deinit(self: *HeldFetch) void {
        if (self.client) |c| c.close();
        if (self.server) |s| s.stop();
        self.allocator.free(self.request_id);
        self.allocator.free(self.session);
        self.allocator.free(self.page_id);
        self.host.stop();
        self.site.stop();
    }

    fn decisionParams(self: *const HeldFetch, buffer: []u8, extra: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "{{\"requestId\":\"{s}\"{s}}}", .{ self.request_id, extra });
    }
};

test "Fetch.continueRequest on a page's held fetch while the CPU throttle's debt holds the Browser, then the server's stop: the decision's task runs after the server let go of the context, reads none of it freed, and the fetch goes on" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var held = try HeldFetch.start(gpa.allocator(), "{\"patterns\":[{\"urlPattern\":\"*data.json\"}]}");
    defer held.deinit();
    try HostThrottle.start(held.host);
    // Answered on the DevTools thread; its decision's task waits out the
    // debt behind the pause, which runs the uninstall first.
    var buffer: [256]u8 = undefined;
    try expectNoError(try held.client.?.call("Fetch.continueRequest", try held.decisionParams(&buffer, ""), held.session));
    try held.stopServerThenRunQueued();
    const answer = try held.answer();
    defer gpa.allocator().free(answer);
    try testing.expect(std.mem.indexOf(u8, answer, "network") != null);
}

test "Fetch.getResponseBody on a page's held response while the CPU throttle's debt holds the Browser, then the server's stop: the read's task runs after the server let go of the context, reads none of it freed, and the response goes on" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var held = try HeldFetch.start(gpa.allocator(), "{\"patterns\":[{\"urlPattern\":\"*data.json\",\"requestStage\":\"Response\"}]}");
    defer held.deinit();
    try HostThrottle.start(held.host);
    // Answered from the Browser thread once its task runs: not waited for.
    var buffer: [256]u8 = undefined;
    try held.client.?.sendText(try std.fmt.bufPrint(&buffer, "{{\"id\":900001,\"method\":\"Fetch.getResponseBody\",\"params\":{{\"requestId\":\"{s}\"}},\"sessionId\":\"{s}\"}}", .{ held.request_id, held.session }));
    // The DevTools thread reads a connection's messages in order: once this
    // is answered, the read's task is posted (behind the debt).
    try expectNoError(try held.client.?.call("Browser.getVersion", "{}", ""));
    try held.stopServerThenRunQueued();
    const answer = try held.answer();
    defer gpa.allocator().free(answer);
    try testing.expect(std.mem.indexOf(u8, answer, "network") != null);
}

test "Fetch.fulfillRequest on a page's held fetch while the CPU throttle's debt holds the Browser, then the server's stop: the fulfillment the client was answered ok for is the fetch's answer" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var held = try HeldFetch.start(gpa.allocator(), "{\"patterns\":[{\"urlPattern\":\"*data.json\"}]}");
    defer held.deinit();
    try HostThrottle.start(held.host);
    var buffer: [512]u8 = undefined;
    // body: base64("held")
    try expectNoError(try held.client.?.call("Fetch.fulfillRequest", try held.decisionParams(&buffer, ",\"responseCode\":200,\"responseHeaders\":[{\"name\":\"Content-Type\",\"value\":\"text/plain\"}],\"body\":\"aGVsZA==\""), held.session));
    try held.stopServerThenRunQueued();
    const answer = try held.answer();
    defer gpa.allocator().free(answer);
    try testing.expectEqualStrings("{\"type\":\"string\",\"value\":\"held\"}", answer);
}

test "a page's held fetch whose tab's close is queued inside the CPU throttle's pause ahead of Fetch.continueRequest's task, then the server's stop: the close destroys the fetch after the uninstall, and the decision touches neither the freed context nor the freed fetch" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var held = try HeldFetch.start(gpa.allocator(), "{\"patterns\":[{\"urlPattern\":\"*data.json\"}]}");
    defer held.deinit();
    try HostThrottle.start(held.host);
    var buffer: [256]u8 = undefined;
    // The close (an ordinary task) first, then the decision's task.
    try expectNoError(try held.client.?.call("Target.closeTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{held.page_id}), ""));
    try expectNoError(try held.client.?.call("Fetch.continueRequest", try held.decisionParams(&buffer, ""), held.session));
    try held.stopServerThenRunQueued();
    const after = try held.host.listTabs(gpa.allocator());
    defer Browser.freeTabs(gpa.allocator(), after);
    for (after) |t| try testing.expect(t.id != held.tab);
}
