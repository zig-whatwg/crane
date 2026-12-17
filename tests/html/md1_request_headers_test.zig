//! Lane md1 batch 3 (GitHub #465, [rulings md1-9 G5, md1-12]): headers a
//! host adds to one navigation (dom.top_level_traversables.NavigateOptions
//! .request_headers) go on that navigation's request - through its redirects
//! - and on nothing its document then requests. Chrome's
//! LoadURLParams.extra_headers, Gecko's LoadURIOptions.headers and WebKit's
//! loadRequest with an NSURLRequest's headers behave the same way.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const dom = @import("dom");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

/// A loopback site of three paths that keeps each path's latest Accept:
/// /old redirects to /doc, /doc is a page with an image, /pic.png the image.
const Site = struct {
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    lock: std.Io.Mutex = .init,
    /// The latest Accept of /old, /doc and /pic.png, each in its own buffer.
    accepts: [3][256]u8 = undefined,
    accept_lens: [3]usize = .{ 0, 0, 0 },
    hits: [3]u32 = .{ 0, 0, 0 },

    const paths = [_][]const u8{ "/old", "/doc", "/pic.png" };

    fn start(self: *Site) !void {
        self.* = .{ .listener = try LoopbackListener.open(.{}) };
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
    }

    fn stop(self: *Site) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
    }

    fn url(self: *const Site, buffer: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    /// The latest Accept `paths[index]` got, or null when it got no request.
    fn accept(self: *Site, index: usize, buffer: []u8) ?[]const u8 {
        std.Io.Threaded.mutexLockUncancelable(&self.lock);
        defer std.Io.Threaded.mutexUnlock(&self.lock);
        if (self.hits[index] == 0) return null;
        const n = self.accept_lens[index];
        @memcpy(buffer[0..n], self.accepts[index][0..n]);
        return buffer[0..n];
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
        self.answer(stream) catch {};
    }

    fn answer(self: *Site, stream: std.Io.net.Stream) !void {
        var input: [16384]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const buffered = reader.interface.buffered();
        const head = buffered[0 .. std.mem.indexOf(u8, buffered, "\r\n\r\n").? + 4];
        var parts = std.mem.tokenizeScalar(u8, head[0 .. std.mem.indexOf(u8, head, "\r\n") orelse return], ' ');
        _ = parts.next() orelse return;
        const path = parts.next() orelse return;
        const index = for (paths, 0..) |p, i| {
            if (std.mem.eql(u8, p, path)) break i;
        } else null;
        if (index) |i| {
            std.Io.Threaded.mutexLockUncancelable(&self.lock);
            defer std.Io.Threaded.mutexUnlock(&self.lock);
            const value = headerValue(head, "accept") orelse "";
            const n = @min(value.len, self.accepts[i].len);
            @memcpy(self.accepts[i][0..n], value[0..n]);
            self.accept_lens[i] = n;
            self.hits[i] += 1;
        }
        var output: [1024]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        const out = &writer.interface;
        const page = "<!doctype html><title>Doc</title><p>Doc</p><img src=\"/pic.png\" alt=\"pic\">";
        if (index == 0) {
            try out.writeAll("HTTP/1.1 302 Found\r\nLocation: /doc\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
        } else if (index == 1) {
            try out.print("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nConnection: close\r\n\r\n{s}", .{ page.len, page });
        } else {
            try out.writeAll("HTTP/1.1 200 OK\r\nContent-Type: image/png\r\nContent-Length: 4\r\nConnection: close\r\n\r\nnone");
        }
        try out.flush();
    }

    fn headerValue(head: []const u8, name: []const u8) ?[]const u8 {
        var lines = std.mem.splitSequence(u8, head, "\r\n");
        _ = lines.next();
        while (lines.next()) |line| {
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (!std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), name)) continue;
            return std.mem.trim(u8, line[colon + 1 ..], " ");
        }
        return null;
    }
};

test "a host's request headers go on its navigation's request and its redirect, never on the page's own requests" {
    var site: Site = undefined;
    try site.start();
    defer site.stop();
    var url_buffer: [64]u8 = undefined;
    const old = try site.url(&url_buffer, "/old");

    const browser = try browser_mod.Browser.init(testing.allocator, .{});
    defer browser.deinit();
    const ctx = browser.current_context orelse return error.NoPage;
    const record = ctx.traversable orelse return error.NoTraversable;
    const markdown_first = "text/markdown, text/html;q=0.9";
    dom.top_level_traversables.navigate(record, old, .{ .request_headers = &.{.{ .name = "Accept", .value = markdown_first }} });

    // Until the page and its image have loaded.
    const Loaded = struct {
        browser: *browser_mod.Browser,
        site: *Site,
        fn met(context: *anyopaque) bool {
            const self: *@This() = @ptrCast(@alignCast(context));
            const tab = self.browser.hostTraversableId() orelse return true;
            const state = self.browser.traversableState(tab) orelse return true;
            var buffer: [256]u8 = undefined;
            return !state.navigating and state.loaded and self.site.accept(2, &buffer) != null;
        }
    };
    var loaded: Loaded = .{ .browser = browser, .site = &site };
    try testing.expect((try browser.spinEventLoopUntil(.{ .context = &loaded, .met = Loaded.met }, 10_000)) == .met);

    var buffer: [256]u8 = undefined;
    try testing.expectEqualStrings(markdown_first, site.accept(0, &buffer).?);
    // The redirect's next hop: the same request, its headers with it.
    try testing.expectEqualStrings(markdown_first, site.accept(1, &buffer).?);
    // The page's own image request: the browser's Accept, not the host's.
    const image_accept = site.accept(2, &buffer).?;
    try testing.expect(std.mem.indexOf(u8, image_accept, "text/markdown") == null);
    try testing.expect(std.mem.startsWith(u8, image_accept, "image/"));
}
