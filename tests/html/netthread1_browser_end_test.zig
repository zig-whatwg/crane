//! A Browser that ends with transfers on its network thread leaves nothing
//! behind (lane netthread1, [ruling netthread1-1] condition (c)).
//!
//! The Browser's network thread drives every transfer of the Browser
//! (fetch.network.NetworkThread). A Browser can end with transfers at any
//! point of their lives there; each test below puts one at a NAMED point -
//! reached for certain, from a state the test reads (a server's count, the
//! page's own state, the agent's scheduler), never a clock - then ends the
//! Browser, and std.testing.allocator's leak check judges what is left.
//! A point not reached fails by its name.
//!
//! - P1 sent, unanswered: the request is at the server, which holds it; the
//!   transfer is in the thread's multi handle, waiting in poll.
//! - P2 body begun, thread between write callbacks: the server wrote the head
//!   and a first chunk of a 1 MiB body, then holds; the page has read that
//!   chunk, so the thread's write callback ran and returned, and the thread
//!   waits for more.
//! - P3 published, not taken: as P2, but the Browser ends before its loop
//!   turns again - the head and chunk sit in the transfer's Exchange, listed
//!   in the agent's port.
//! - P4 queued for a slot: six requests held at the server take the
//!   destination's six connections; a seventh waits on the thread for one.
//! - P5 ended, not delivered: the response is complete and published; the
//!   Browser ends before its loop delivers it.
//!
//! The page comes from a loopback server through the Browser's proxy. The
//! held requests are let go only after the Browser has ended.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

const Browser = browser_mod.Browser;

const host_url = "http://netthread1.test/host.html";

/// A loopback HTTP/1.1 server, a thread per connection (keep-alive), reached
/// as the Browser's proxy (absolute-form request targets):
/// - `/hold...`: counted, then held until `release`;
/// - `...first-chunk`: the head of a 1 MiB body and its first 16 KiB,
///   counted, then held until `release`;
/// - `...done`: a whole small response, counted once written;
/// - `/later-...` (`/later-first-chunk`, `/later-done`): counted as it
///   arrives (`arrivals`), held until `answer`, then as above - so a test can
///   stop turning its loop BEFORE the answer comes.
const Server = struct {
    listener: LoopbackListener,
    accept_thread: ?std.Thread = null,
    live: std.atomic.Value(u32) = .init(0),
    holds: std.atomic.Value(u32) = .init(0),
    first_chunks: std.atomic.Value(u32) = .init(0),
    dones: std.atomic.Value(u32) = .init(0),
    released: std.atomic.Value(bool) = .init(false),
    arrivals: std.atomic.Value(u32) = .init(0),
    answered: std.atomic.Value(bool) = .init(false),

    fn start(self: *Server) !void {
        self.* = .{ .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.accept_thread = try std.Thread.spawn(.{}, acceptLoop, .{self});
    }

    fn release(self: *Server) void {
        self.answer();
        self.released.store(true, .release);
    }

    /// Let the `/later-...` requests be answered.
    fn answer(self: *Server) void {
        self.answered.store(true, .release);
    }

    fn stop(self: *Server) void {
        self.release();
        self.listener.stop();
        if (self.accept_thread) |t| t.join();
        self.listener.close();
        while (self.live.load(.acquire) != 0) std.Thread.yield() catch {};
    }

    fn proxyUrl(self: *const Server, buffer: []u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}", .{self.listener.port()});
    }

    fn acceptLoop(self: *Server) void {
        while (self.listener.accept()) |stream| {
            _ = self.live.fetchAdd(1, .acq_rel);
            const t = std.Thread.spawn(.{}, serve, .{ self, stream }) catch {
                _ = self.live.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            t.detach();
        }
    }

    fn holdUntilReleased(self: *Server) void {
        while (!self.released.load(.acquire)) pause();
    }

    fn serve(self: *Server, stream: std.Io.net.Stream) void {
        const io = std.testing.io;
        defer _ = self.live.fetchSub(1, .acq_rel);
        defer stream.close(io);
        var in_buf: [8192]u8 = undefined;
        var reader = stream.reader(io, &in_buf);
        var out_buf: [0]u8 = .{};
        var writer = stream.writer(io, &out_buf);
        while (true) {
            const end = while (true) {
                const buffered = reader.interface.buffered();
                if (std.mem.indexOf(u8, buffered, "\r\n\r\n")) |at| break at + 4;
                reader.interface.fillMore() catch return;
            };
            const head = reader.interface.buffered()[0..end];
            const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
            const line = head[0..line_end];
            const kind: enum { hold, first_chunk, done, page, other } = if (std.mem.indexOf(u8, line, "/hold") != null)
                .hold
            else if (std.mem.indexOf(u8, line, "first-chunk ") != null)
                .first_chunk
            else if (std.mem.indexOf(u8, line, "done ") != null)
                .done
            else if (std.mem.indexOf(u8, line, "/host.html") != null)
                .page
            else
                .other;
            const later = std.mem.indexOf(u8, line, "/later-") != null;
            reader.interface.toss(end);
            if (later) {
                _ = self.arrivals.fetchAdd(1, .acq_rel);
                while (!self.answered.load(.acquire)) pause();
            }
            switch (kind) {
                .hold => {
                    _ = self.holds.fetchAdd(1, .acq_rel);
                    self.holdUntilReleased();
                    writer.interface.writeAll("HTTP/1.1 200 OK\r\nContent-Length: 2\r\nCache-Control: no-store\r\n\r\nok") catch return;
                },
                .first_chunk => {
                    var chunk: [16 * 1024]u8 = undefined;
                    @memset(&chunk, 'x');
                    writer.interface.writeAll("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 1048576\r\nCache-Control: no-store\r\n\r\n") catch return;
                    writer.interface.writeAll(&chunk) catch return;
                    writer.interface.flush() catch return;
                    _ = self.first_chunks.fetchAdd(1, .acq_rel);
                    self.holdUntilReleased();
                    // The rest is never wanted: the connection closes.
                    return;
                },
                .done => {
                    writer.interface.writeAll("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 4\r\nCache-Control: no-store\r\n\r\ndone") catch return;
                    writer.interface.flush() catch return;
                    _ = self.dones.fetchAdd(1, .acq_rel);
                    continue;
                },
                .page => writer.interface.writeAll("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: 15\r\n\r\n<!doctype html>") catch return,
                .other => writer.interface.writeAll("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n") catch return,
            }
            writer.interface.flush() catch return;
        }
    }
};

/// A millisecond, between looks at a state.
fn pause() void {
    std.Io.sleep(std.testing.io, .fromMilliseconds(1), .awake) catch {};
}

/// A Browser on `server`'s proxy, its page loaded from `script`.
fn openBrowser(server: *Server, script: []const u8) !*Browser {
    var proxy_buf: [64]u8 = undefined;
    const proxy = try server.proxyUrl(&proxy_buf);
    const browser = try Browser.init(testing.allocator, .{
        .snapshot_path = "",
        .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
    });
    errdefer browser.deinit();
    try browser.navigateWithOptions(host_url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    var html: std.ArrayListUnmanaged(u8) = .empty;
    defer html.deinit(testing.allocator);
    try html.print(testing.allocator, "<!doctype html><body><script>{s}</script>", .{script});
    try page.loadHTML(html.items, .{ .base_url = host_url });
    return browser;
}

/// Turn the Browser's loop until `reached` holds - at most 1,000 turns of
/// 10 ms, a net no host comes near - and fail by `point`'s name if it never
/// does.
fn turnUntil(browser: *Browser, comptime point: []const u8, context: anytype, comptime reached: fn (@TypeOf(context)) bool) !void {
    var turns: usize = 0;
    while (!reached(context)) : (turns += 1) {
        if (turns == 1000) {
            std.debug.print("netthread1: point {s} was not reached\n", .{point});
            return error.PointNotReached;
        }
        _ = try browser.runEventLoopBlocking(10);
    }
}

/// Wait, turning nothing, until `reached` holds (at most 10 s); fail by
/// name otherwise.
fn waitUntil(comptime point: []const u8, context: anytype, comptime reached: fn (@TypeOf(context)) bool) !void {
    var waited: usize = 0;
    while (!reached(context)) : (waited += 1) {
        if (waited == 10_000) {
            std.debug.print("netthread1: point {s} was not reached\n", .{point});
            return error.PointNotReached;
        }
        pause();
    }
}

fn pageNumber(browser: *Browser, expression: []const u8) u64 {
    const page = browser.current_context orelse return 0;
    const text = page.evaluateScriptToString(expression, testing.allocator) catch return 0;
    defer testing.allocator.free(text);
    return std.fmt.parseInt(u64, text, 10) catch 0;
}

test "P1 sent, unanswered: a Browser that ends with a request held at the server leaves nothing" {
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    const browser = try openBrowser(&server, "fetch('/hold').catch(() => {});");
    {
        errdefer browser.deinit();
        try turnUntil(browser, "P1 (the request at the server)", &server, struct {
            fn f(s: *Server) bool {
                return s.holds.load(.acquire) == 1;
            }
        }.f);
    }
    browser.deinit();
}

test "P2 body begun, the network thread between write callbacks: a Browser that ends then leaves nothing" {
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    const browser = try openBrowser(&server,
        \\window.chunk = 0;
        \\fetch('/first-chunk').then(r => r.body.getReader().read()).then(c => { window.chunk = c.value.length; }).catch(() => {});
    );
    {
        errdefer browser.deinit();
        try turnUntil(browser, "P2 (the first chunk read by the page)", browser, struct {
            fn f(b: *Browser) bool {
                return pageNumber(b, "String(window.chunk)") > 0;
            }
        }.f);
        try testing.expectEqual(@as(u32, 1), server.first_chunks.load(.acquire));
    }
    browser.deinit();
}

test "P3 published, not taken: a Browser that ends before its loop takes the head and first chunk leaves nothing" {
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    const browser = try openBrowser(&server, "fetch('/later-first-chunk').catch(() => {});");
    {
        errdefer browser.deinit();
        try turnUntil(browser, "P3 (the request at the server)", &server, struct {
            fn f(s: *Server) bool {
                return s.arrivals.load(.acquire) == 1;
            }
        }.f);
        // From here the loop does not turn: what the thread receives stays
        // published, untaken.
        server.answer();
        try waitUntil("P3 (the head and first chunk written)", &server, struct {
            fn f(s: *Server) bool {
                return s.first_chunks.load(.acquire) == 1;
            }
        }.f);
        try waitUntil("P3 (the head and first chunk published in the port)", browser, struct {
            fn f(b: *Browser) bool {
                const port = b.agent_host.fetches.scheduler.port orelse return false;
                return port.hasNews();
            }
        }.f);
    }
    browser.deinit();
}

test "P4 queued for a slot: a Browser that ends with a request waiting on the thread for a connection leaves nothing" {
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    const browser = try openBrowser(&server,
        \\for (let i = 0; i < 6; i++) fetch('/hold?' + i).catch(() => {});
        \\fetch('/done').catch(() => {});
    );
    {
        errdefer browser.deinit();
        try turnUntil(browser, "P4 (six held, one waiting for a slot)", browser, struct {
            fn f(b: *Browser) bool {
                return b.agent_host.fetches.scheduler.waitingForSlot() == 1;
            }
        }.f);
        try waitUntil("P4 (the six at the server)", &server, struct {
            fn f(s: *Server) bool {
                return s.holds.load(.acquire) == 6;
            }
        }.f);
        try testing.expectEqual(@as(u32, 0), server.dones.load(.acquire));
    }
    browser.deinit();
}

test "P5 ended, not delivered: a Browser that ends with a whole response published and undelivered leaves nothing" {
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    const browser = try openBrowser(&server, "fetch('/later-done').catch(() => {});");
    {
        errdefer browser.deinit();
        try turnUntil(browser, "P5 (the request at the server)", &server, struct {
            fn f(s: *Server) bool {
                return s.arrivals.load(.acquire) == 1;
            }
        }.f);
        // From here the loop does not turn: the end the thread publishes is
        // never delivered.
        server.answer();
        try waitUntil("P5 (the response written)", &server, struct {
            fn f(s: *Server) bool {
                return s.dones.load(.acquire) == 1;
            }
        }.f);
        try waitUntil("P5 (the end published in the port)", browser, struct {
            fn f(b: *Browser) bool {
                const port = b.agent_host.fetches.scheduler.port orelse return false;
                return port.hasNews();
            }
        }.f);
        // Still the agent's: undelivered. (Not "the only one": the document's
        // default /favicon.ico may be in flight beside it.)
        try testing.expect(browser.agent_host.fetches.scheduler.inFlight() >= 1);
    }
    browser.deinit();
}
