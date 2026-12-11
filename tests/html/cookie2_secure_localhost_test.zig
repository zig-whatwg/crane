//! A Secure cookie from a potentially trustworthy http origin, end to end
//! (lane cookie2, GH #233, [ruling cookie2-1]): a page at http://127.0.0.1
//! or http://localhost stores one from a response's Set-Cookie and from
//! document.cookie, reads both back, and its requests send both back - as
//! Chrome 157, Firefox 161 and Safari 27 do (the probe of 2026-12-10, lane
//! cookie2 tmp/cookie2/probe). A page at http://[::1] or
//! http://sub.localhost stores one from document.cookie. The control, a page
//! at http://example.test (reached through the Browser's proxy, so the host
//! stays its own), still refuses one by both paths and keeps a plain cookie.
//!
//! tests/html is one executable: nothing here assumes it runs first. Each
//! test's Browser runs on a thread of its own, and is its own jar.

const std = @import("std");
const testing = std.testing;
const Browser = @import("browser").Browser;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

/// The site: `/set` answers with a Secure cookie and a plain one, `/echo`
/// with the request's Cookie header, anything else with "ok". It answers a
/// proxy's absolute-form request (`GET http://example.test/set`) by its
/// path too.
const Site = struct {
    listener: LoopbackListener,
    thread: ?std.Thread = null,

    fn start(self: *Site) !void {
        self.* = .{ .listener = try LoopbackListener.open(.{}) };
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
    }

    /// The accept thread first, then the listener (tests/support/loopback_listener.zig).
    fn stop(self: *Site) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
    }

    fn port(self: *const Site) u16 {
        return self.listener.port();
    }

    fn serve(self: *Site) void {
        while (self.listener.accept()) |stream| {
            defer stream.close(testing.io);
            reply(stream) catch {};
        }
    }

    fn reply(stream: std.Io.net.Stream) !void {
        var input: [8192]u8 = undefined;
        var reader = stream.reader(testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        var target = parts.next() orelse return;
        // A proxy's absolute-form target: its path.
        if (std.ascii.startsWithIgnoreCase(target, "http://")) {
            target = if (std.mem.indexOfScalarPos(u8, target, "http://".len, '/')) |slash| target[slash..] else "/";
        }
        const path = if (std.mem.indexOfScalar(u8, target, '?')) |q| target[0..q] else target;
        var cookie: []const u8 = "";
        var lines = std.mem.splitSequence(u8, head[line_end + 2 ..], "\r\n");
        while (lines.next()) |header| {
            const colon = std.mem.indexOfScalar(u8, header, ':') orelse continue;
            if (std.ascii.eqlIgnoreCase(header[0..colon], "cookie")) cookie = std.mem.trim(u8, header[colon + 1 ..], " \t");
        }
        const set = std.mem.eql(u8, path, "/set");
        const body = if (std.mem.eql(u8, path, "/echo")) cookie else "ok";
        var output: [4096]u8 = undefined;
        var writer = stream.writer(testing.io, &output);
        try writer.interface.print("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: {d}\r\nCache-Control: no-store\r\n{s}Connection: close\r\n\r\n{s}", .{
            body.len,
            if (set) "Set-Cookie: hs=1; Secure; Path=/\r\nSet-Cookie: hp=1; Path=/\r\n" else "",
            body,
        });
        try writer.interface.flush();
    }
};

/// On the page: the Set-Cookie of `/set`, then a Secure cookie by
/// document.cookie, then the Cookie header `/echo` was sent - each cookie
/// list sorted, into `out`.
const round_trip =
    \\globalThis.out = 'pending';
    \\{
    \\  const sorted = (s) => s.split('; ').filter(Boolean).sort().join(',');
    \\  fetch('/set').then((r) => r.text()).then(() => {
    \\    document.cookie = 'ds=1; Secure; Path=/';
    \\    return fetch('/echo');
    \\  }).then((r) => r.text()).then((sent) => {
    \\    out = 'document.cookie ' + sorted(document.cookie) + ' | sent ' + sorted(sent);
    \\  }, (e) => { out = 'error ' + e; });
    \\}
    \\'ok'
;

fn evaluate(browser: *Browser, source: []const u8) ![]u8 {
    const page = browser.current_context orelse return error.NoPage;
    return page.evaluateScriptToString(source, testing.allocator);
}

/// `browser`'s page made at `url`, with no fetch of its own.
fn openPage(browser: *Browser, url: []const u8) !void {
    try browser.navigateWithOptions(url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body>", .{ .base_url = url });
}

/// `source`'s answer once it is not "pending", the Browser's loop running
/// meanwhile. OWNED by testing.allocator.
fn waitForString(browser: *Browser, source: []const u8) ![]u8 {
    for (0..1000) |_| {
        const answer = try evaluate(browser, source);
        if (!std.mem.eql(u8, answer, "pending")) return answer;
        testing.allocator.free(answer);
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOut;
}

/// The round trip on a page at `url`: what it read and what it sent.
/// OWNED by testing.allocator.
fn roundTrip(browser: *Browser, url: []const u8) ![]u8 {
    try openPage(browser, url);
    const ready = try evaluate(browser, round_trip);
    defer testing.allocator.free(ready);
    try testing.expectEqualStrings("ok", ready);
    return waitForString(browser, "out");
}

fn loopbackRoundTrips() !void {
    var site: Site = undefined;
    try site.start();
    defer site.stop();
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "", .proxy = .direct });
    defer browser.deinit();
    for ([_][]const u8{ "127.0.0.1", "localhost" }) |host| {
        var url_buffer: [64]u8 = undefined;
        const url = try std.fmt.bufPrint(&url_buffer, "http://{s}:{d}/page.html", .{ host, site.port() });
        const got = try roundTrip(browser, url);
        defer testing.allocator.free(got);
        if (!std.mem.eql(u8, "document.cookie ds=1,hp=1,hs=1 | sent ds=1,hp=1,hs=1", got)) {
            std.debug.print("{s}: {s}\n", .{ url, got });
            return error.TestExpectedEqual;
        }
    }
}

fn scriptOnlyHosts() !void {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "", .proxy = .direct });
    defer browser.deinit();
    for ([_][]const u8{ "http://[::1]/page.html", "http://[::1]:8000/page.html", "http://sub.localhost/page.html", "http://127.1.2.3/page.html" }) |url| {
        try openPage(browser, url);
        const got = try evaluate(browser, "document.cookie = 'ds=1; Secure; Path=/'; document.cookie");
        defer testing.allocator.free(got);
        if (!std.mem.eql(u8, "ds=1", got)) {
            std.debug.print("{s}: document.cookie \"{s}\"\n", .{ url, got });
            return error.TestExpectedEqual;
        }
    }
}

fn untrustworthyControl() !void {
    var site: Site = undefined;
    try site.start();
    defer site.stop();
    var proxy_buffer: [64]u8 = undefined;
    const proxy = try std.fmt.bufPrint(&proxy_buffer, "http://127.0.0.1:{d}", .{site.port()});
    const browser = try Browser.init(testing.allocator, .{
        .snapshot_path = "",
        .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
    });
    defer browser.deinit();
    const got = try roundTrip(browser, "http://example.test/page.html");
    defer testing.allocator.free(got);
    try testing.expectEqualStrings("document.cookie hp=1 | sent hp=1", got);
}

fn onThread(comptime body: anytype, args: anytype) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn run(self: *@This(), a: @TypeOf(args)) void {
            @call(.auto, body, a) catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.run, .{ &run, args });
    thread.join();
    if (run.failure) |err| return err;
}

test "a Secure cookie from http://127.0.0.1 and http://localhost: Set-Cookie and document.cookie store it, and it reads and sends back" {
    try onThread(loopbackRoundTrips, .{});
}

test "a Secure cookie by document.cookie at http://[::1], http://sub.localhost and 127.0.0.0/8 is stored" {
    try onThread(scriptOnlyHosts, .{});
}

test "the control: http://example.test refuses a Secure cookie by Set-Cookie and document.cookie, and keeps a plain one" {
    try onThread(untrustworthyControl, .{});
}
