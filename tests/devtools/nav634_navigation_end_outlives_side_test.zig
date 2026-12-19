//! A tab's navigation that ends while the remote end stops (GitHub #634).
//!
//! The remote end's record of a Browser (devtools BrowserSide) keeps each
//! tab's navigations in flight (held_commands.InFlight). Since GH #613 a
//! navigation's end reaches the sessions through their channel: the Browser's
//! thread marks it ended and posts a session message (domains/page.zig
//! NavigationEnd) that takes it out of the record when it runs. The server's
//! stop uninstalls the record through the same channel (browser_side.
//! uninstallAndWaitAborting) and then lets go of it (Server.freeContext), and
//! the embedder's own Browser runs on. So a navigation that ends while the
//! uninstall is queued queues its end behind it: the end runs - or, when the
//! Browser ends first, is dropped - after the server let go of the record.
//! It named the record and did not hold it: it read the freed record's
//! allocator to free itself (the crash in mcp4_network_rules_test, whose
//! Page.navigate failed just before its fixture stopped the server).
//!
//! Each test puts the Browser's thread where that order happens - held by a
//! task while the server's stop queues the uninstall, then a session message
//! behind the uninstall that waits until the stop has let go of the record -
//! and ends the navigation at the boundary after the held task (a 204 commits
//! nothing: its end comes at the boundary that takes its response, ahead of
//! every posted task; event_loop runBetweenTasks), so its end is queued last.
//! Under the poisoning DebugAllocator the end read the freed record before
//! the fix.

const std = @import("std");
const testing = std.testing;
const devtools = @import("devtools");
const platform = @import("platform");
const give_up = @import("give_up");
const browser_mod = @import("browser");
const replay = @import("cdpr_replay.zig");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const LeakChecked = replay.LeakChecked;

/// A loopback site whose `/gated-204` answer (204 No Content) waits until the
/// test releases it (the shape of fw2_navigate_holds_commands_test's site).
const GatedSite = struct {
    allocator: std.mem.Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    /// Gated requests that reached the site.
    arrived: std.atomic.Value(u32) = .init(0),
    /// Whether the gated answers may go.
    released: std.atomic.Value(bool) = .init(false),

    fn start(allocator: std.mem.Allocator) !*GatedSite {
        const self = try allocator.create(GatedSite);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    fn stop(self: *GatedSite) void {
        self.released.store(true, .release);
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        self.allocator.destroy(self);
    }

    fn url(self: *const GatedSite, buffer: []u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}/gated-204", .{self.listener.port()});
    }

    /// Wait until a gated request has arrived: the navigation that made it
    /// is past its request's start, so the record holds it.
    fn awaitArrived(self: *GatedSite) !void {
        const deadline: give_up.Deadline = .default();
        while (self.arrived.load(.acquire) == 0) {
            try deadline.check("the navigation's request at the site");
            platform.sleepThread(std.time.ns_per_ms);
        }
    }

    fn serve(self: *GatedSite) void {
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

    fn answerAndClose(self: *GatedSite, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        self.answer(stream) catch {};
        stream.close(std.testing.io);
    }

    fn answer(self: *GatedSite, stream: std.Io.net.Stream) !void {
        var input: [8192]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        _ = self.arrived.fetchAdd(1, .acq_rel);
        while (!self.released.load(.acquire)) {
            if (self.listener.isStopping()) return;
            platform.sleepThread(std.time.ns_per_ms);
        }
        var output: [256]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        try writer.interface.writeAll("HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n");
        try writer.interface.flush();
    }
};

/// The session messages queued on `host`'s Browser and not yet run.
fn queuedSessionMessages(host: *BrowserHost) usize {
    const pause = host.pause orelse return 0;
    std.Io.Threaded.mutexLockUncancelable(&pause.mutex);
    defer std.Io.Threaded.mutexUnlock(&pause.mutex);
    return pause.messages.items.len;
}

/// A task that holds the Browser's thread until the test lets it go and the
/// tab's navigation response waits at the network's door, so the task
/// boundary after it takes that response - and ends the navigation - before
/// it runs any session message posted while it held the thread.
const Blocker = struct {
    entered: std.atomic.Value(bool) = .init(false),
    go: std.atomic.Value(bool) = .init(false),
    /// The test is ending: return now.
    abandon: std.atomic.Value(bool) = .init(false),
    /// The response was waiting when it returned.
    news_seen: std.atomic.Value(bool) = .init(false),

    fn hold(self: *Blocker, host: *BrowserHost) !void {
        if (!host.post(self, run, drop)) return error.BrowserGone;
        const deadline: give_up.Deadline = .default();
        while (!self.entered.load(.acquire)) {
            try deadline.check("the blocking task to start");
            platform.sleepThread(std.time.ns_per_ms);
        }
    }

    fn run(context: ?*anyopaque, b: *Browser) void {
        const self: *Blocker = @ptrCast(@alignCast(context.?));
        self.entered.store(true, .release);
        const deadline: give_up.Deadline = .default();
        while (!self.abandon.load(.acquire) and !deadline.expired()) {
            if (self.go.load(.acquire)) {
                const loop = b.event_loop orelse return;
                const fetches = loop.fetches orelse return;
                if (fetches.hasNavigationNews()) {
                    self.news_seen.store(true, .release);
                    return;
                }
            }
            platform.sleepThread(100 * std.time.ns_per_us);
        }
    }

    fn drop(context: ?*anyopaque) void {
        const self: *Blocker = @ptrCast(@alignCast(context.?));
        self.entered.store(true, .release);
    }
};

/// The server's stop, on a thread of its own: it waits until the Browser's
/// thread has run the record's uninstall, then lets go of the record.
const Stopper = struct {
    server: *devtools.Server,
    thread: ?std.Thread = null,
    done: std.atomic.Value(bool) = .init(false),

    fn start(self: *Stopper) !void {
        self.thread = try std.Thread.spawn(.{}, run, .{self});
    }

    fn run(self: *Stopper) void {
        self.server.stop();
        self.done.store(true, .release);
    }

    fn join(self: *Stopper) void {
        if (self.thread) |t| t.join();
        self.thread = null;
    }
};

/// A session message queued behind the record's uninstall: it holds the
/// Browser's thread until the server's stop has let go of the record (and,
/// `until_pages_end`, until the test has ended the Browser's pages), so what
/// is queued behind it runs - or is dropped - on a record the server no
/// longer holds.
const AfterStop = struct {
    host: *BrowserHost,
    stopper: *const Stopper,
    until_pages_end: bool = false,
    pages_ended: std.atomic.Value(bool) = .init(false),
    abandon: std.atomic.Value(bool) = .init(false),
    ran: std.atomic.Value(bool) = .init(false),
    /// The stop had let go of the record when it returned.
    saw_stop: std.atomic.Value(bool) = .init(false),
    /// Session messages still queued behind it when it returned.
    behind: std.atomic.Value(usize) = .init(0),

    fn run(context: ?*anyopaque, _: *Browser) void {
        const self: *AfterStop = @ptrCast(@alignCast(context.?));
        defer self.ran.store(true, .release);
        const deadline: give_up.Deadline = .default();
        while (!self.abandon.load(.acquire) and !deadline.expired()) {
            if (self.stopper.done.load(.acquire)) {
                self.saw_stop.store(true, .release);
                self.behind.store(queuedSessionMessages(self.host), .release);
                if (!self.until_pages_end or self.pages_ended.load(.acquire)) return;
            }
            platform.sleepThread(100 * std.time.ns_per_us);
        }
    }

    fn drop(context: ?*anyopaque) void {
        _ = context;
    }

    fn awaitSawStop(self: *const AfterStop) !void {
        const deadline: give_up.Deadline = .default();
        while (!self.saw_stop.load(.acquire)) {
            try deadline.check("the session message behind the uninstall to see the server's stop");
            platform.sleepThread(std.time.ns_per_ms);
        }
    }
};

fn noop(_: ?*anyopaque, _: *Browser) void {}

/// The order both tests set up: the tab's navigation in flight, the
/// Browser's thread held, the server's stop on its own thread with the
/// record's uninstall queued, `after` queued behind it, then the response
/// let go and the thread with it. The navigation's end is then queued behind
/// `after`.
fn queueEndBehindTheStop(host: *BrowserHost, site: *GatedSite, blocker: *Blocker, stopper: *Stopper, after: *AfterStop) !void {
    try blocker.hold(host);
    try stopper.start();
    // The stop's uninstall is the only session message: no client is
    // connected, so the stop detaches no session first.
    const deadline: give_up.Deadline = .default();
    while (queuedSessionMessages(host) == 0) {
        try deadline.check("the server's stop to queue the record's uninstall");
        platform.sleepThread(std.time.ns_per_ms);
    }
    if (!host.postSessionMessage(after, AfterStop.run, AfterStop.drop)) return error.BrowserGone;
    site.released.store(true, .release);
    blocker.go.store(true, .release);
}

test "a navigation that ends while the server stops runs its end after the server let go of the Browser's record, and reads none of it freed (GH #634)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();

    const site = try GatedSite.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    var stopper: Stopper = .{ .server = server };
    var blocker: Blocker = .{};
    var after: AfterStop = .{ .host = host, .stopper = &stopper };
    defer {
        // Whatever failed, nothing holds the Browser's thread any more, and
        // the server stops exactly once.
        blocker.abandon.store(true, .release);
        after.abandon.store(true, .release);
        if (stopper.thread != null) stopper.join() else if (!stopper.done.load(.acquire)) server.stop();
    }

    // The tab's navigation is in flight: the record holds it.
    var url_buffer: [96]u8 = undefined;
    allocator.free(try host.navigate(allocator, tab, try site.url(&url_buffer), .{ .wait = .none }));
    try site.awaitArrived();

    try queueEndBehindTheStop(host, site, &blocker, &stopper, &after);
    // The server's stop returns once the Browser's thread has run the
    // uninstall: the record is let go of by then.
    stopper.join();
    try testing.expect(stopper.done.load(.acquire));
    // Behind everything queued so far: the navigation's end has run.
    try host.call(null, noop);

    // The order did happen: the response waited when the held task returned,
    // and the navigation's end was queued behind the stop's let-go.
    try testing.expect(blocker.news_seen.load(.acquire));
    try testing.expect(after.ran.load(.acquire));
    try testing.expect(after.saw_stop.load(.acquire));
    try testing.expectEqual(@as(usize, 1), after.behind.load(.acquire));
}

test "a navigation's end queued when the Browser's pages end after the server let go of the record is dropped without reading it (GH #634)" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();

    const site = try GatedSite.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    var stopper: Stopper = .{ .server = server };
    var blocker: Blocker = .{};
    var after: AfterStop = .{ .host = host, .stopper = &stopper, .until_pages_end = true };
    defer {
        blocker.abandon.store(true, .release);
        after.abandon.store(true, .release);
        if (stopper.thread != null) stopper.join() else if (!stopper.done.load(.acquire)) server.stop();
    }

    var url_buffer: [96]u8 = undefined;
    allocator.free(try host.navigate(allocator, tab, try site.url(&url_buffer), .{ .wait = .none }));
    try site.awaitArrived();

    try queueEndBehindTheStop(host, site, &blocker, &stopper, &after);
    stopper.join();
    try testing.expect(stopper.done.load(.acquire));
    try after.awaitSawStop();
    // The navigation's end is queued behind the message that holds the
    // thread. The Browser's pages end now (a shutdown's BrowserHost.endPages,
    // GH #161): the Browser ends at its next boundary and drops what is
    // queued, the navigation's end with it.
    host.endPages();
    after.pages_ended.store(true, .release);
    host.waitEnded();

    try testing.expect(blocker.news_seen.load(.acquire));
    try testing.expect(after.ran.load(.acquire));
    try testing.expectEqual(@as(usize, 1), after.behind.load(.acquire));
}
