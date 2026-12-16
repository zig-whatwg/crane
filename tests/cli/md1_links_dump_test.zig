//! Lane md1 batch 2 (GitHub #465): `--html-dump=links`, `--html-with-frames`
//! and several formats from ONE page load - a loopback server counts the
//! page's fetches, and the page counts its own script runs.

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");
const cli = crane.browser_cli;
const platform = @import("platform");
const c = std.c;

test "--html-dump=links and --html-with-frames on the one command line, both front ends" {
    var bad: []const u8 = "";
    for ([_]cli.Mode{ .crane, .repl }) |mode| {
        const o = try cli.parse(mode, &.{ "--html-dump=markdown,links", "--html-with-frames", "https://e.test/" }, &bad);
        try testing.expectEqualSlices(cli.DumpFormat, &.{ .markdown, .links }, o.dumpFormats());
        try testing.expect(o.html_with_frames);
        try testing.expect(!(try cli.parse(mode, &.{"--html-dump=links"}, &bad)).html_with_frames);
    }
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    _ = cli.parse(.crane, &.{"--html-dump=pdf"}, &bad) catch |err| try cli.writeOptionsError(&out.writer, "crane", err, bad, "");
    try testing.expectEqualStrings("crane: pdf: not a dump format (expected html, markdown or links, comma-separated)\n", out.written());
}

/// A loopback HTTP server that answers every GET with one HTML page and
/// counts the requests for each path. Plain sockets: a test's own server.
const PageServer = struct {
    listener: c.fd_t,
    port: u16,
    body: []const u8,
    stop: std.atomic.Value(bool) = .init(false),
    page_requests: std.atomic.Value(u32) = .init(0),
    other_requests: std.atomic.Value(u32) = .init(0),
    thread: ?platform.Thread = null,

    fn start(self: *PageServer, body: []const u8) !void {
        const fd = c.socket(c.AF.INET, c.SOCK.STREAM, 0);
        if (fd < 0) return error.SocketFailed;
        errdefer _ = c.close(fd);
        var address: c.sockaddr.in = .{ .port = 0, .addr = std.mem.nativeToBig(u32, 0x7f000001) };
        if (c.bind(fd, @ptrCast(&address), @sizeOf(c.sockaddr.in)) != 0) return error.BindFailed;
        if (c.listen(fd, 16) != 0) return error.ListenFailed;
        var bound: c.sockaddr.in = undefined;
        var length: c.socklen_t = @sizeOf(c.sockaddr.in);
        if (c.getsockname(fd, @ptrCast(&bound), &length) != 0) return error.SockNameFailed;
        self.* = .{ .listener = fd, .port = std.mem.bigToNative(u16, bound.port), .body = body };
        self.thread = try platform.spawnThread(.{ .name = .from("md1-page-server") }, run, self);
    }

    fn deinit(self: *PageServer) void {
        self.stop.store(true, .release);
        if (self.thread) |t| platform.joinThread(t);
        _ = c.close(self.listener);
    }

    fn run(context: ?*anyopaque) callconv(.c) void {
        const self: *PageServer = @ptrCast(@alignCast(context.?));
        while (!self.stop.load(.acquire)) {
            var fds = [_]c.pollfd{.{ .fd = self.listener, .events = c.POLL.IN, .revents = 0 }};
            if (c.poll(&fds, 1, 50) <= 0) continue;
            const conn = c.accept(self.listener, null, null);
            if (conn < 0) continue;
            self.serve(conn);
            _ = c.close(conn);
        }
    }

    fn serve(self: *PageServer, conn: c.fd_t) void {
        var buffer: [8192]u8 = undefined;
        var used: usize = 0;
        while (std.mem.indexOf(u8, buffer[0..used], "\r\n\r\n") == null) {
            var fds = [_]c.pollfd{.{ .fd = conn, .events = c.POLL.IN, .revents = 0 }};
            if (c.poll(&fds, 1, 5000) <= 0) return;
            const n = c.read(conn, buffer[used..].ptr, buffer.len - used);
            if (n <= 0) return;
            used += @intCast(n);
            if (used == buffer.len) return;
        }
        const is_page = std.mem.startsWith(u8, buffer[0..used], "GET /page ");
        if (is_page) _ = self.page_requests.fetchAdd(1, .release) else _ = self.other_requests.fetchAdd(1, .release);
        var head: [256]u8 = undefined;
        const status_line = if (is_page) "200 OK" else "404 Not Found";
        const payload = if (is_page) self.body else "";
        const text = std.fmt.bufPrint(&head, "HTTP/1.1 {s}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: {d}\r\nConnection: close\r\n\r\n", .{ status_line, payload.len }) catch return;
        writeAll(conn, text);
        writeAll(conn, payload);
    }

    fn writeAll(fd: c.fd_t, bytes: []const u8) void {
        var rest = bytes;
        while (rest.len > 0) {
            const n = c.write(fd, rest.ptr, rest.len);
            if (n <= 0) return;
            rest = rest[@intCast(n)..];
        }
    }
};

const counted_page =
    \\<!doctype html><html lang="en"><head><title>Counted</title><link rel="canonical" href="/page"></head>
    \\<body><nav><a href="/home">Home</a></nav><main><h1>Counted</h1><p id="runs"></p><p>Read <a href="/next">next</a>.</p></main>
    \\<script>window.name = String(Number(window.name || 0) + 1); document.getElementById('runs').textContent = 'runs ' + window.name;</script></body></html>
;

test "runDump: --html-dump=markdown,links fetches the page once and runs its scripts once, and prints both" {
    var server: PageServer = undefined;
    try server.start(counted_page);
    defer server.deinit();
    const url = try std.fmt.allocPrint(testing.allocator, "http://127.0.0.1:{d}/page", .{server.port});
    defer testing.allocator.free(url);

    var bad: []const u8 = "";
    const options = try cli.parse(.repl, &.{ "--html-dump=markdown,links", "--html-markdown-mode=fit", url }, &bad);
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var err: std.Io.Writer.Allocating = .init(testing.allocator);
    defer err.deinit();
    try testing.expectEqual(@as(u8, 0), try cli.runDump(testing.allocator, "repl", options, &out.writer, &err.writer));
    try testing.expectEqual(@as(u32, 1), server.page_requests.load(.acquire));

    const text = out.written();
    const links_at = std.mem.indexOf(u8, text, "<!-- crane html-dump: links -->\n") orelse return error.NoLinksSection;
    try testing.expect(std.mem.startsWith(u8, text, "<!-- crane html-dump: markdown -->\n"));
    const markdown = text["<!-- crane html-dump: markdown -->\n".len..links_at];
    // Fit mode dropped the nav from the Markdown; the script ran once.
    const want = try std.fmt.allocPrint(testing.allocator, "# Counted\n\nruns 1\n\nRead [next](http://127.0.0.1:{d}/next).\n", .{server.port});
    defer testing.allocator.free(want);
    try testing.expectEqualStrings(want, markdown);
    // ...and the links still list it, in its region.
    const links = text[links_at + "<!-- crane html-dump: links -->\n".len ..];
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, links, "\n"), '\n');
    const page_line = lines.next().?;
    try testing.expect(std.mem.indexOf(u8, page_line, "\"kind\":\"page\"") != null);
    try testing.expect(std.mem.indexOf(u8, page_line, "\"status\":200") != null);
    var saw_home = false;
    while (lines.next()) |line| {
        if (std.mem.indexOf(u8, line, "/home\"") != null) {
            saw_home = true;
            try testing.expect(std.mem.indexOf(u8, line, "\"region\":\"nav\"") != null);
        }
    }
    try testing.expect(saw_home);
    try testing.expectEqualStrings("", err.written());
}
