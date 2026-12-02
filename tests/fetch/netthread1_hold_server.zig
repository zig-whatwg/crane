//! A loopback HTTP/1.1 server for the network thread's tests (lane
//! netthread1): a thread per connection, keep-alive, so that requests can be
//! held at once on several connections - tests/fetch/test_server.zig answers
//! its connections one after another. Its counts are the tests' signals: the
//! server's own account of what reached it, never a clock.

const std = @import("std");
const clock = @import("clock");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

/// `GET /hold...` arrives (counted in `holds`) and is answered only once the
/// test calls `release`; `GET /mark...` is counted in `marks` as it arrives
/// and answered at once; anything else is answered at once.
pub const HoldServer = struct {
    listener: LoopbackListener,
    accept_thread: ?std.Thread = null,
    holds: std.atomic.Value(u32) = .init(0),
    marks: std.atomic.Value(u32) = .init(0),
    released: std.atomic.Value(bool) = .init(false),
    /// Connection threads still running.
    live: std.atomic.Value(u32) = .init(0),

    pub fn start(self: *HoldServer) !void {
        self.* = .{ .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.accept_thread = try std.Thread.spawn(.{}, acceptLoop, .{self});
    }

    /// Answer every held request, now and from now on.
    pub fn release(self: *HoldServer) void {
        self.released.store(true, .release);
    }

    /// After the client closed its connections (its network context's end).
    pub fn stop(self: *HoldServer) void {
        self.release();
        self.listener.stop();
        if (self.accept_thread) |t| t.join();
        self.listener.close();
        // A connection the client still holds ends when it closes; bounded,
        // as a client's own wait would be.
        var waited: usize = 0;
        while (self.live.load(.acquire) != 0 and waited < 10_000) : (waited += 1) clock.sleep(std.time.ns_per_ms);
    }

    pub fn url(self: *HoldServer, buf: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buf, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    fn acceptLoop(self: *HoldServer) void {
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

    fn serve(self: *HoldServer, stream: std.Io.net.Stream) void {
        const io = std.testing.io;
        defer _ = self.live.fetchSub(1, .acq_rel);
        defer stream.close(io);
        var in_buf: [4096]u8 = undefined;
        var reader = stream.reader(io, &in_buf);
        var out_buf: [0]u8 = .{};
        var writer = stream.writer(io, &out_buf);
        while (true) {
            // One request head.
            const end = while (true) {
                const buffered = reader.interface.buffered();
                if (std.mem.indexOf(u8, buffered, "\r\n\r\n")) |at| break at + 4;
                reader.interface.fillMore() catch return;
            };
            const head = reader.interface.buffered()[0..end];
            const is_hold = std.mem.startsWith(u8, head, "GET /hold");
            const is_mark = std.mem.startsWith(u8, head, "GET /mark");
            reader.interface.toss(end);
            if (is_hold) {
                _ = self.holds.fetchAdd(1, .acq_rel);
                while (!self.released.load(.acquire)) clock.sleep(std.time.ns_per_ms / 2);
            } else if (is_mark) {
                _ = self.marks.fetchAdd(1, .acq_rel);
            }
            writer.interface.writeAll("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\n\r\nok") catch return;
            writer.interface.flush() catch return;
        }
    }
};
