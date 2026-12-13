//! A target's own WebSocket (/devtools/page/<id>) ends with its target (GH
//! #423, found by lane cdp417 while reproducing GH #417).
//!
//! The connection's session - its implicit one, which messages name by
//! leaving "sessionId" out - is freed when its target goes (removeTarget ->
//! detach). Before this the connection stayed open and kept pointing at the
//! freed session: its next message was dispatched on freed memory (a release
//! console faulted on the devtools thread in dispatch.sendError, 22 of 40
//! short runs; tmp/cdp417-runs/F1), and a client that kept such sockets open
//! leaked a descriptor and two threads per closed target.
//!
//! Chrome 157.0.8103.51, raw-CDP probe tmp/probes/cdp417/probe1.mjs ->
//! result-chrome-1.txt: a page socket whose target Target.closeTarget closes
//! (sent on the browser socket, or on the page socket itself) receives
//! Inspector.detached {reason: "target_closed"} and then the TCP end - no
//! WebSocket close frame. A command sent on it after closeTarget is never
//! answered. DevToolsHttpHandler's DevToolsAgentHostClientImpl::
//! AgentHostClosed sends that event and closes the connection
//! (ServerWrapper::Close; content/browser/devtools/devtools_http_handler.cc,
//! BSD-3). Chrome sends Inspector.detached {reason: "Render process gone."}
//! first, from RenderFrameDevToolsAgentHost::RenderProcessExited: its tab's
//! renderer process ends. No renderer ends when a Crane tab closes (a
//! renderer is a Browser on a thread of its own, which keeps running), so
//! that one has no counterpart here.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const platform = @import("platform");
const cdp = @import("cdp_client.zig");

const BrowserHost = browser_mod.BrowserHost;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// How long any one wait lasts at most: a loaded host still answers well
/// within it, and a hang fails the test instead of holding the launcher.
const wait_ms: i64 = 20_000;

const Fixture = struct {
    host: *BrowserHost,
    server: *devtools.Server,
    browser: *cdp.Client,

    fn start(allocator: std.mem.Allocator) !Fixture {
        const host = try BrowserHost.start(allocator, .{});
        errdefer host.stop();
        _ = try host.createTab(.{});
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        errdefer server.stop();
        var path_buffer: [96]u8 = undefined;
        const path = try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()});
        const browser = try cdp.Client.openWebSocket(allocator, server.port, path, null);
        errdefer browser.close();
        if (browser.upgrade_status != 101) return error.UpgradeRefused;
        return .{ .host = host, .server = server, .browser = browser };
    }

    fn stop(self: *Fixture) void {
        self.browser.close();
        self.server.stop();
        self.host.stop();
    }

    /// Target.createTarget(about:blank): the new page target's id.
    fn createTarget(self: *Fixture, id_buffer: *[32]u8) ![]const u8 {
        const created = try self.browser.call("Target.createTarget", "{\"url\":\"about:blank\"}", "");
        defer created.deinit();
        const id = cdp.stringAt(created.value, "result.targetId") orelse return error.NoTargetId;
        if (id.len != id_buffer.len) return error.BadTargetId;
        @memcpy(id_buffer, id);
        return id_buffer;
    }

    fn closeTarget(self: *Fixture, id: []const u8) !void {
        var params_buffer: [96]u8 = undefined;
        const params = try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{id});
        const closed = try self.browser.call("Target.closeTarget", params, "");
        defer closed.deinit();
        if (cdp.at(closed.value, "result.success") == null) return error.CloseRefused;
    }

    /// A WebSocket to the target's own endpoint.
    fn openPage(self: *Fixture, allocator: std.mem.Allocator, id: []const u8) !*cdp.Client {
        var path_buffer: [96]u8 = undefined;
        const path = try std.fmt.bufPrint(&path_buffer, "/devtools/page/{s}", .{id});
        const page = try cdp.Client.openWebSocket(allocator, self.server.port, path, null);
        errdefer page.close();
        if (page.upgrade_status != 101) return error.UpgradeRefused;
        return page;
    }

    /// The server still answers on the browser socket (a round trip that the
    /// devtools thread answers itself).
    fn expectAlive(self: *Fixture) !void {
        const version = try self.browser.call("Browser.getVersion", "{}", "");
        defer version.deinit();
        try testing.expectEqualStrings("Crane/0.1", cdp.stringAt(version.value, "result.product").?);
    }
};

/// What came on a socket within a wait.
const Arrival = union(enum) {
    /// A message, OWNED.
    message: []u8,
    /// The TCP end (no close frame).
    end,
    /// A WebSocket close frame.
    close_frame,
    /// Nothing within the wait.
    nothing,
};

/// The next thing `client` receives, if it comes within `ms`.
fn receiveWithin(client: *cdp.Client, ms: i64) !Arrival {
    const deadline = platform.monotonicMillis() + ms;
    while (true) {
        // Something read already (a whole frame may wait in `pending`).
        if (client.queued.items.len == 0 and client.pending.items.len == 0) {
            const left = deadline - platform.monotonicMillis();
            if (left <= 0) return .nothing;
            var ready: [1]std.posix.pollfd = .{.{ .fd = client.transport.socket.socket.handle, .events = std.posix.POLL.IN, .revents = 0 }};
            const n = std.posix.poll(&ready, @intCast(@min(left, 200))) catch 0;
            if (n == 0) continue;
        }
        const got = client.receive() catch |err| switch (err) {
            error.Closed => return .close_frame,
            else => return .end,
        };
        return if (got) |message| .{ .message = message } else .end;
    }
}

/// The page socket hears Inspector.detached {reason: target_closed}, then
/// the TCP end - Chrome's order (result-chrome-1.txt) - each within the
/// wait. `answers_allowed`: answers to commands sent before the close may
/// come first (a command the close overtook is dropped, never answered
/// after the event).
fn expectDetachedThenEnd(client: *cdp.Client, allocator: std.mem.Allocator) !void {
    var saw_detached = false;
    while (true) {
        switch (try receiveWithin(client, wait_ms)) {
            .message => |text| {
                defer allocator.free(text);
                const parsed = try std.json.parseFromSlice(std.json.Value, allocator, text, .{});
                defer parsed.deinit();
                const method = cdp.stringAt(parsed.value, "method") orelse {
                    // An answer: only before the event.
                    if (saw_detached) {
                        std.debug.print("an answer after Inspector.detached: {s}\n", .{text});
                        return error.AnswerAfterDetached;
                    }
                    continue;
                };
                if (!std.mem.eql(u8, method, "Inspector.detached")) {
                    if (saw_detached) return error.EventAfterDetached;
                    continue;
                }
                try testing.expectEqualStrings("target_closed", cdp.stringAt(parsed.value, "params.reason").?);
                if (saw_detached) return error.DetachedTwice;
                saw_detached = true;
            },
            .end => {
                if (!saw_detached) return error.EndedWithoutDetached;
                return;
            },
            // Chrome sends none: ServerWrapper::Close ends the TCP connection.
            .close_frame => return error.CloseFrame,
            .nothing => {
                std.debug.print("the page socket: {s} in {d} ms\n", .{ if (saw_detached) "no end after Inspector.detached" else "no Inspector.detached", wait_ms });
                return error.NothingInTime;
            },
        }
    }
}

test "a /devtools/page/<id> socket hears Inspector.detached (target_closed) and is closed when Target.closeTarget closes its target" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var fx = try Fixture.start(allocator);
    defer fx.stop();

    var id_buffer: [32]u8 = undefined;
    const id = try fx.createTarget(&id_buffer);
    const page = try fx.openPage(allocator, id);
    defer page.close();
    // The socket's own session answers while its target stands.
    const two = try page.call("Runtime.evaluate", "{\"expression\":\"1+1\",\"returnByValue\":true}", "");
    defer two.deinit();
    try testing.expectEqual(@as(i64, 2), cdp.at(two.value, "result.result.value").?.integer);

    try fx.closeTarget(id);
    try expectDetachedThenEnd(page, allocator);
    try fx.expectAlive();
}

test "Target.closeTarget sent on the page socket itself: answered, then Inspector.detached (target_closed) and the end" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var fx = try Fixture.start(allocator);
    defer fx.stop();

    var id_buffer: [32]u8 = undefined;
    const id = try fx.createTarget(&id_buffer);
    const page = try fx.openPage(allocator, id);
    defer page.close();
    var params_buffer: [96]u8 = undefined;
    const params = try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{id});
    // The Target domain answers on every session (Chrome: result-chrome-1.txt B).
    const closed = try page.call("Target.closeTarget", params, "");
    defer closed.deinit();
    try testing.expect(cdp.at(closed.value, "result.success").?.bool);
    try expectDetachedThenEnd(page, allocator);
    try fx.expectAlive();
}

test "a command on a page socket at 0-1000 ms after its target closed is never dispatched on the freed session (seeded)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var fx = try Fixture.start(allocator);
    defer fx.stop();

    // A fixed plan: the first rounds send at once, the rest at a seeded
    // delay up to 1000 ms - before, while and after the target goes.
    var prng = std.Random.DefaultPrng.init(0x417);
    const random = prng.random();
    const commands = [_][]const u8{
        "{\"id\":900,\"method\":\"Runtime.evaluate\",\"params\":{\"expression\":\"1+1\"}}",
        "{\"id\":901,\"method\":\"Page.enable\",\"params\":{}}",
        "{\"id\":902,\"method\":\"Page.navigate\",\"params\":{\"url\":\"about:blank\"}}",
        "{\"id\":903,\"method\":\"Target.getTargets\",\"params\":{}}",
    };
    const rounds = 24;
    for (0..rounds) |round| {
        var id_buffer: [32]u8 = undefined;
        const id = try fx.createTarget(&id_buffer);
        const page = try fx.openPage(allocator, id);
        defer page.close();
        // Attached on the Browser's thread before the close.
        const ready = try page.call("Runtime.evaluate", "{\"expression\":\"0\"}", "");
        ready.deinit();
        try fx.closeTarget(id);
        const delay_ms: u64 = if (round < 4) 0 else random.uintAtMost(u64, 1000);
        if (delay_ms > 0) platform.sleepThread(delay_ms * std.time.ns_per_ms);
        // A write after the server closed its end may fail: that is the
        // point - nothing on that socket is dispatched any more.
        page.sendText(commands[round % commands.len]) catch {};
        // Whatever comes is the event and the end, never an answer to the
        // late command (Chrome answers none: result-chrome-1.txt C).
        try expectDetachedThenEnd(page, allocator);
        try fx.expectAlive();
    }
}

/// Descriptors open in this process now (0..4095, probed with F_GETFD).
fn openDescriptorCount() usize {
    var count: usize = 0;
    var fd: std.c.fd_t = 0;
    while (fd < 4096) : (fd += 1) {
        if (std.c.fcntl(fd, std.c.F.GETFD) != -1) count += 1;
    }
    return count;
}

/// The server's connection threads, once the closed connections' have ended.
fn liveThreadsSettled(server: *devtools.Server, at_most: u32) u32 {
    const deadline = platform.monotonicMillis() + wait_ms;
    while (true) {
        const live = server.live_threads.load(.acquire);
        if (live <= at_most or platform.monotonicMillis() >= deadline) return live;
        platform.sleepThread(5 * std.time.ns_per_ms);
    }
}

test "page sockets a client keeps open over 120 closed targets: the server's descriptors and connection threads stay flat" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var fx = try Fixture.start(allocator);
    defer fx.stop();

    // The browser socket's reader and writer.
    const threads_before = liveThreadsSettled(fx.server, 2);
    try testing.expectEqual(@as(u32, 2), threads_before);
    const descriptors_before = openDescriptorCount();

    // The client keeps every page socket open (its own descriptors).
    const targets = 120;
    var kept: std.ArrayList(*cdp.Client) = .empty;
    defer {
        for (kept.items) |page| page.close();
        kept.deinit(allocator);
    }
    for (0..targets) |_| {
        var id_buffer: [32]u8 = undefined;
        const id = try fx.createTarget(&id_buffer);
        const page = try fx.openPage(allocator, id);
        kept.append(allocator, page) catch |err| {
            page.close();
            return err;
        };
        try fx.closeTarget(id);
        // The server ends its side; the client's side stays open.
        try expectDetachedThenEnd(page, allocator);
    }
    // The server holds none of them: its connection threads are the
    // browser socket's, and the only new descriptors are the client's.
    const threads_after = liveThreadsSettled(fx.server, threads_before);
    const descriptors_after = openDescriptorCount();
    if (threads_after != threads_before or descriptors_after > descriptors_before + targets + 4) {
        std.debug.print("connection threads {d} -> {d}; descriptors {d} -> {d} ({d} kept by the client)\n", .{ threads_before, threads_after, descriptors_before, descriptors_after, targets });
    }
    try testing.expectEqual(threads_before, threads_after);
    try testing.expect(descriptors_after <= descriptors_before + targets + 4);
    try fx.expectAlive();
}
