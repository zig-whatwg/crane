//! GitHub #119's done-when, first item: a page served by a local server, with
//! many subresources on its own host, reaches the load event. On 2026-12-04
//! nytimes.com left 79 image requests to one host "[pending]" and stayed at
//! readyState "interactive"; the cause was responses the agent had not
//! taken from the network thread (netthread1, tests/fetch/
//! netthread1_progress_test.zig "queue 64"/"queue 86"; lesson
//! debugging-requests-pending-in-a-network-log-may-be-ends-the-agent-has-not-taken.md),
//! and a page with 300 same-host images then reached load as fast as Chrome
//! and Firefox did (lane load119's reduction, 2026-12-11: 10,085 against
//! 10,233 and 10,201 ms).
//!
//! This test keeps that at the page level: 120 images on the page's own host,
//! each answered after a short delay so they queue on the host's six
//! connections, every one requested, every one's load or error event fired
//! before the window's load event, and the document complete.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

const images = 120;

const png_bytes =
    "\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01" ++
    "\x08\x06\x00\x00\x00\x1f\x15\xc4\x89\x00\x00\x00\nIDATx\x9cc\x00\x01" ++
    "\x00\x00\x05\x00\x01\r\n-\xb4\x00\x00\x00\x00IEND\xaeB`\x82";

/// The page: `images` images on its own host, each counting its load or
/// error event, and the window's load recording how many had settled.
fn pageBody(buffer: []u8) ![]const u8 {
    var writer: std.Io.Writer = .fixed(buffer);
    try writer.writeAll(
        \\<!doctype html><title>same host</title>
        \\<script>
        \\globalThis.settled = 0;
        \\globalThis.atLoad = -1;
        \\window.addEventListener('load', () => { globalThis.atLoad = globalThis.settled; globalThis.loadState = document.readyState; });
        \\</script>
        \\
    );
    for (0..images) |i| try writer.print("<img src=\"/img/{d}.png\" onload=\"settled++\" onerror=\"settled++\">\n", .{i});
    return writer.buffered();
}

const Server = struct {
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    page: []const u8,
    image_requests: std.atomic.Value(u32) = .init(0),

    fn start(self: *Server) !void {
        self.listener = try LoopbackListener.open(.{});
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
    }

    fn stop(self: *Server) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
    }

    fn serve(self: *Server) void {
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

    fn answerAndClose(self: *Server, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);
        self.answer(stream) catch {};
    }

    fn answer(self: *Server, stream: std.Io.net.Stream) !void {
        var input: [8192]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) {
            try reader.interface.fillMore();
        }
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;

        var content_type: []const u8 = "text/plain";
        var body: []const u8 = "not found";
        var status: []const u8 = "404 Not Found";
        if (std.mem.eql(u8, target, "/page.html")) {
            content_type = "text/html";
            body = self.page;
            status = "200 OK";
        } else if (std.mem.startsWith(u8, target, "/img/")) {
            _ = self.image_requests.fetchAdd(1, .acq_rel);
            // A short wait, so the images queue on the host's connections
            // as a real server's latency makes them.
            std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
            content_type = "image/png";
            body = png_bytes;
            status = "200 OK";
        }
        var output: [0]u8 = .{};
        var writer = stream.writer(std.testing.io, &output);
        try writer.interface.print(
            "HTTP/1.1 {s}\r\nContent-Type: {s}\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n",
            .{ status, content_type, body.len },
        );
        try writer.interface.writeAll(body);
        try writer.interface.flush();
    }
};

fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                if (@errorReturnTrace()) |trace| std.debug.dumpErrorReturnTrace(trace);
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

fn evaluate(ctx: *browser_mod.Context, source: []const u8) ![]u8 {
    return ctx.evaluateScriptToString(source, testing.allocator);
}

fn manySameHostImagesReachLoad() !void {
    var page_buffer: [16 * 1024]u8 = undefined;
    var server: Server = .{ .listener = undefined, .page = try pageBody(&page_buffer) };
    try server.start();
    defer server.stop();

    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    var url_buffer: [64]u8 = undefined;
    const url = try std.fmt.bufPrint(&url_buffer, "http://127.0.0.1:{d}/page.html", .{server.listener.port()});
    try browser.navigate(url, .window);
    const ctx = browser.current_context orelse return error.NoPage;

    // Run the loop until the window's load event has fired, for at most
    // about 30 s of turns (the 120 images take well under one).
    var loaded = false;
    for (0..3000) |_| {
        const at_load = try evaluate(ctx, "String(globalThis.atLoad)");
        defer testing.allocator.free(at_load);
        if (!std.mem.eql(u8, at_load, "-1")) {
            loaded = true;
            break;
        }
        _ = try browser.runEventLoopBlocking(10);
    }
    if (!loaded) {
        const state = try evaluate(ctx, "document.readyState + ' settled ' + globalThis.settled");
        defer testing.allocator.free(state);
        std.debug.print("no load event: {s}, {d} of {d} images requested\n", .{ state, server.image_requests.load(.acquire), images });
        return error.NoLoadEvent;
    }

    // Every image was requested, and each one's load or error event fired
    // before the window's load event (HTML: an image delays its document's
    // load event until it is completely available or broken).
    try testing.expectEqual(@as(u32, images), server.image_requests.load(.acquire));
    const at_load = try evaluate(ctx, "String(globalThis.atLoad)");
    defer testing.allocator.free(at_load);
    var expected: [8]u8 = undefined;
    try testing.expectEqualStrings(try std.fmt.bufPrint(&expected, "{d}", .{images}), at_load);
    const state = try evaluate(ctx, "globalThis.loadState + ' ' + document.readyState + ' ' + [...document.images].every((i) => i.complete)");
    defer testing.allocator.free(state);
    try testing.expectEqualStrings("complete complete true", state);
}

test "a page with 120 images on its own host reaches the load event with every image settled first (GitHub #119)" {
    try onFreshThread(manySameHostImagesReachLoad);
}
