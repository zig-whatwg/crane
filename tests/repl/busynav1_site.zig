//! The site busynav1_console_open_test.zig navigates from and to (GH #220):
//! a busy page, a hung one and the plain page `.open` goes to - the ones of
//! tests/devtools/busynav1_site.zig the console needs (a test root cannot
//! import a file outside its directory). One request per connection
//! (`Connection: close`), each answered on a thread of its own, over
//! tests/support/loopback_listener.zig.
//!
//! - `/other.html`: a plain page.
//! - `/heavy.html`: `heavy_chains` setTimeout(0) chains whose every task runs
//!   500 ms - a page whose tasks each return, but whose queue always holds
//!   one task of each. Each task logs its chain to the console as it starts
//!   (`console.log("busynav1-task", chain)`), so the console's output holds
//!   every task's start in the order the Browser ran it (GH #453).
//! - `/hang.html`: a page whose script, 50 ms after its load, never returns;
//!   that task logs its start as /heavy.html's tasks do (chain 0).

const std = @import("std");
const Allocator = std.mem.Allocator;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

pub const other_html = "<!doctype html><title>other</title><p>other";
/// How many chains /heavy.html runs: its queue always holds one task of
/// each, so a step that waits for the page's queued tasks waits for this
/// many of them.
pub const heavy_chains = 12;

/// The console message each task of /heavy.html and /hang.html logs as it
/// starts, before its chain's index.
pub const task_log = "busynav1-task";

/// Each chain is started by a task of its own, so the page's script returns
/// at once; chain 0 is the first task of every round of them.
pub const heavy_html = std.fmt.comptimePrint(
    \\<!doctype html><title>heavy</title><p>heavy<script>
    \\for (let i = 0; i < {d}; i++) setTimeout(function f() {{ console.log('{s}', i); const end = performance.now() + 500; while (performance.now() < end) {{}} setTimeout(f, 0); }}, 0);
    \\</script>
, .{ heavy_chains, task_log });

pub const hang_html = std.fmt.comptimePrint("<!doctype html><title>hang</title><p>hang<script>onload = () => setTimeout(() => {{ console.log('{s}', 0); for (;;) {{}} }}, 50);</script>", .{task_log});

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

    /// `http://127.0.0.1:<port><path>`, OWNED by `allocator`.
    pub fn url(self: *const Site, allocator: Allocator, path: []const u8) ![]u8 {
        return std.fmt.allocPrint(allocator, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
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

    fn answer(stream: std.Io.net.Stream) !void {
        var input: [16384]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        const body: ?[]const u8 = if (std.mem.eql(u8, target, "/other.html"))
            other_html
        else if (std.mem.eql(u8, target, "/heavy.html"))
            heavy_html
        else if (std.mem.eql(u8, target, "/hang.html"))
            hang_html
        else
            null;
        var output: [4096]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        const out = &writer.interface;
        if (body) |b| {
            try out.print("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{b.len});
            try out.writeAll(b);
        } else {
            try out.writeAll("HTTP/1.1 404 Not Found\r\nContent-Type: text/plain\r\nContent-Length: 9\r\nCache-Control: no-store\r\nConnection: close\r\n\r\nnot found");
        }
        try out.flush();
    }
};
