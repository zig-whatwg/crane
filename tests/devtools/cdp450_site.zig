//! A loopback HTTP site for lane cdp450's tests (GH #450): the pages of the
//! Chrome probe (wpt-results/lanes/cdp450/evidence/probe/probe.mjs), served
//! as it serves them - a named page's markup, and any other /<name>.html a
//! page titled <name>. A POST's body is read before the answer. One request
//! per connection, each answered on a thread of its own, over
//! tests/support/loopback_listener.zig - crash420_site.zig's shape.

const std = @import("std");
const Allocator = std.mem.Allocator;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

/// The probe's named pages (probe.mjs `pages`).
const pages = [_]struct { name: []const u8, markup: []const u8 }{
    .{ .name = "links", .markup = "<!doctype html><title>links</title><a id=doc href=\"/two.html\">two</a> <a id=frag href=\"#lfrag\">frag</a>" },
    .{ .name = "form", .markup = "<!doctype html><title>form</title><form id=get action=\"/two.html\"><input name=q value=1></form><form id=post method=post action=\"/three.html\"><input name=p value=2></form>" },
    .{ .name = "frame", .markup = "<!doctype html><title>frame</title><iframe id=f src=\"/child.html\"></iframe>" },
    .{ .name = "child", .markup = "<!doctype html><title>child</title><a id=cl href=\"/child-link.html\">l</a><script>addEventListener(\"message\", (e) => { const [k, v] = e.data; if (k === \"href\") location.href = v; else if (k === \"click\") document.getElementById(\"cl\").click(); else if (k === \"back\") history.back(); else if (k === \"push\") history.pushState(null, \"\", v); else if (k === \"replace\") history.replaceState(null, \"\", v); else if (k === \"lreplace\") location.replace(v); })</script>" },
    .{ .name = "refresh", .markup = "<!doctype html><title>refresh</title><meta http-equiv=refresh content=\"0; url=/two.html\">" },
};

pub const Site = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),

    pub fn start(allocator: Allocator) !*Site {
        const self = try allocator.create(Site);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    pub fn stop(self: *Site) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        self.allocator.destroy(self);
    }

    /// `http://127.0.0.1:<port>`, into `buffer`.
    pub fn origin(self: *const Site, buffer: []u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}", .{self.listener.port()});
    }

    fn serve(self: *Site) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const thread = std.Thread.spawn(.{}, answerAndClose, .{ stream, self }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            thread.detach();
        }
    }

    fn answerAndClose(stream: std.Io.net.Stream, self: *Site) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);
        answer(stream) catch {};
    }

    fn headerValue(head: []const u8, name: []const u8) []const u8 {
        var lines = std.mem.splitSequence(u8, head, "\r\n");
        _ = lines.next();
        while (lines.next()) |line| {
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), name)) return std.mem.trim(u8, line[colon + 1 ..], " ");
        }
        return "";
    }

    fn answer(stream: std.Io.net.Stream) !void {
        var input: [16384]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const buffered = reader.interface.buffered();
        const head_len = std.mem.indexOf(u8, buffered, "\r\n\r\n").? + 4;
        const head = buffered[0..head_len];
        // A POST's body, read to its end before the answer.
        const body_len = std.fmt.parseInt(usize, headerValue(head, "content-length"), 10) catch 0;
        while (reader.interface.buffered().len < head_len + body_len) try reader.interface.fillMore();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        const path = if (std.mem.indexOfAny(u8, target, "?#")) |q| target[0..q] else target;
        var body_buffer: [512]u8 = undefined;
        var status: []const u8 = "404 Not Found";
        var body: []const u8 = "not found";
        if (std.mem.endsWith(u8, path, ".html") and path.len > 6) {
            const name = path[1 .. path.len - 5];
            status = "200 OK";
            body = for (pages) |page| {
                if (std.mem.eql(u8, page.name, name)) break page.markup;
            } else try std.fmt.bufPrint(&body_buffer, "<!doctype html><title>{s}</title><p>{s}", .{ name, name });
        }
        var output: [2048]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        const out = &writer.interface;
        try out.print("HTTP/1.1 {s}\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{ status, body.len });
        try out.writeAll(body);
        try out.flush();
    }
};
