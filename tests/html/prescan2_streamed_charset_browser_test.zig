//! Lane prescan2: in a real Browser over a real socket, a frame's body with
//! no encoding named by a BOM or the transport is held while the meta charset
//! scan runs - no script in it runs, nothing of it is in the DOM - and is
//! then parsed once, in the encoding the scan chose, its scripts each run
//! once. That is Firefox's and Safari's behaviour; Chrome parses each chunk
//! at once (golden rule 2, browser majority; ruling of main, 12:27 PM ET
//! 2026-11-28; evidence at the top of prescan2_streamed_charset_test.zig and
//! in tmp/plans/prescan2-evidence/). wpt.fyi 67903cd58b,
//! html/syntax/speculative-charset/speculative-script.tentative.html: Safari
//! ran the script before the meta once, under the meta's encoding (Chrome
//! ran it under the first one).
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const engine = @import("engine");
const browser_mod = @import("browser");

const net = std.Io.net;
const LoopbackListener = @import("loopback_listener").LoopbackListener;
const Io = std.Io;

/// A one-route HTTP server: GET /frame answers `first` as one chunk, says
/// so (`sent_first`), and sends `rest` and the end only once the test lets
/// it go (`release`).
const ChunkServer = struct {
    io: Io,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    port: u16,
    first: []const u8,
    rest: []const u8,
    sent_first: std.atomic.Value(bool) = .init(false),
    released: std.atomic.Value(bool) = .init(false),

    fn start(self: *ChunkServer, first: []const u8, rest: []const u8) !void {
        const io = testing.io;
        const listener = try LoopbackListener.open(.{});
        self.* = .{ .io = io, .listener = listener, .port = listener.port(), .first = first, .rest = rest };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, loop, .{self});
    }

    fn release(self: *ChunkServer) void {
        self.released.store(true, .release);
    }

    /// Stop the accept thread, then close the listener, in that order
    /// (tests/support/loopback_listener.zig).
    fn stop(self: *ChunkServer) void {
        self.release();
        self.listener.stop();
        if (self.thread) |thread| thread.join();
        self.listener.close();
    }

    fn loop(self: *ChunkServer) void {
        while (self.listener.accept()) |stream| {
            self.serve(stream) catch {};
            stream.close(self.io);
        }
    }

    fn write(self: *ChunkServer, stream: net.Stream, bytes: []const u8) !void {
        var buffer: [0]u8 = .{};
        var writer = stream.writer(self.io, &buffer);
        writer.interface.writeAll(bytes) catch return error.WriteFailed;
        writer.interface.flush() catch return error.WriteFailed;
    }

    fn chunk(self: *ChunkServer, stream: net.Stream, bytes: []const u8) !void {
        var size: [16]u8 = undefined;
        try self.write(stream, try std.fmt.bufPrint(&size, "{x}\r\n", .{bytes.len}));
        try self.write(stream, bytes);
        try self.write(stream, "\r\n");
    }

    fn serve(self: *ChunkServer, stream: net.Stream) !void {
        var buf: [4096]u8 = undefined;
        var reader = stream.reader(self.io, &buf);
        reader.interface.fillMore() catch return;
        const request = reader.interface.buffered();
        if (!std.mem.startsWith(u8, request, "GET /frame")) {
            return self.write(stream, "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
        }
        // No charset: the meta charset scan runs.
        try self.write(stream, "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nCache-Control: no-store\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n");
        try self.chunk(stream, self.first);
        self.sent_first.store(true, .release);
        var waited: usize = 0;
        while (!self.released.load(.acquire) and waited < 2000) : (waited += 1) {
            self.io.sleep(.fromMilliseconds(5), .awake) catch {};
        }
        try self.chunk(stream, self.rest);
        try self.write(stream, "0\r\n\r\n");
    }
};

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

/// Turn the Browser's event loop until `source` answers true.
fn waitFor(browser: *browser_mod.Browser, source: []const u8) !void {
    var turns: usize = 0;
    while (turns < 500) : (turns += 1) {
        if (try truthy(browser, source)) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOut;
}

/// A page at the server's origin with one frame navigating to /frame,
/// returned once the server has sent the frame's first chunk and the
/// Browser has turned its loop long enough for that chunk to be read.
fn openFramedPage(server: *ChunkServer) !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    var url_buf: [64]u8 = undefined;
    const page_url = try std.fmt.bufPrint(&url_buf, "http://127.0.0.1:{d}/page", .{server.port});
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><iframe src=\"/frame\"></iframe>", .{ .base_url = page_url });
    var turns: usize = 0;
    while (!server.sent_first.load(.acquire)) : (turns += 1) {
        if (turns > 500) return error.TimedOut;
        _ = try browser.runEventLoopBlocking(10);
    }
    try waitFor(browser, "!!(frames[0] && frames[0].document)");
    turns = 0;
    while (turns < 30) : (turns += 1) _ = try browser.runEventLoopBlocking(10);
    return browser;
}

test "prescan2: a script before a late meta waits for the scan, then runs once, in the meta's encoding" {
    var server: ChunkServer = undefined;
    // 0xE6 is U+0436 in windows-1251. The first chunk is under 1024 bytes;
    // the meta comes in the rest, still inside the scan's window.
    try server.start(
        "<!doctype html><title>\xE6</title><script>parent.ran = (parent.ran || []).concat(document.characterSet + ' ' + document.title.codePointAt(0).toString(16))</script>" ++
            "<p id=p title=\"\xE6\">\xE6</p>",
        "<meta charset=\"windows-1251\"><p id=q>\xE6</p>",
    );
    defer server.stop();
    const browser = try openFramedPage(&server);
    defer browser.deinit();

    // The first chunk has arrived and is held: its script has not run and
    // its elements are not in the frame's document.
    try testing.expect(try truthy(browser, "typeof ran === 'undefined' && !frames[0].document.getElementById('p') && frames[0].document.readyState === 'loading'"));

    server.release();
    try waitFor(browser, "frames[0].document.readyState === 'complete'");
    // Once, after the scan, already in windows-1251 (Firefox and Safari:
    // the probes' m2h/m2b cases; no renavigation in any browser).
    try testing.expect(try truthy(browser, "ran.length === 1 && ran[0] === 'windows-1251 436'"));
    try testing.expect(try truthy(browser, "frames[0].document.characterSet === 'windows-1251'"));
    try testing.expect(try truthy(browser, "(() => { const d = frames[0].document, p = d.getElementById('p'); return p.textContent === '\\u0436' && p.title === '\\u0436' && d.getElementById('q').textContent === '\\u0436'; })()"));
}

fn repeated(comptime piece: []const u8, comptime count: usize) [piece.len * count]u8 {
    var out: [piece.len * count]u8 = undefined;
    for (0..count) |i| @memcpy(out[i * piece.len ..][0..piece.len], piece);
    return out;
}

/// A head that is still a head after sixty scripts, 2,820 bytes: past the
/// scan's 1024-character window.
const long_head = "<!doctype html><html><head><title>lp</title>" ++ repeated("<script>parent.n = (parent.n || 0) + 1</script>", 60);

test "prescan2: the scripts of a head that keeps arriving wait until the head ends, then run once each" {
    var server: ChunkServer = undefined;
    try server.start(long_head, "</head><body><p id=b>end</p>");
    defer server.stop();
    const browser = try openFramedPage(&server);
    defer browser.deinit();

    // The probes' lphead case: Firefox and Safari held every script until
    // the head ended; Chrome ran each as it came.
    try testing.expect(try truthy(browser, "typeof n === 'undefined' && frames[0].document.readyState === 'loading'"));

    server.release();
    try waitFor(browser, "frames[0].document.readyState === 'complete'");
    try testing.expect(try truthy(browser, "n === 60 && frames[0].document.getElementById('b').textContent === 'end'"));
}
