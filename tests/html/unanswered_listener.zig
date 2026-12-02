//! A loopback port that takes connections and never answers: a listener whose
//! connections wait in the kernel's backlog, never accepted. A request to it
//! stays in flight until something in the test ends it, however long the host
//! takes.
//!
//! A refused port is not that. Crane once retried a refused connect twice,
//! 100 ms and then 200 ms later, so a request to one stayed in flight for
//! about 300 ms, and tests used ports such as 127.0.0.1:65533 as "a server
//! that never answers" within that window. The retry was an invented path:
//! no browser retries a refused connect, and lane netthread1 removed it
//! (queue 110). A refused request now fails at once, as it does in Chrome and
//! Firefox. A port in the ephemeral range can also be taken by any other
//! process (docs/lessons/testing-a-refused-port-is-one-you-just-closed-below-the-ephemeral-range.md).
//! This listener, first written in xhr_document_abort_task_test.zig, is the
//! port such a test needs.

const std = @import("std");

pub const Unanswered = struct {
    server: std.Io.net.Server,
    origin_buf: [32]u8 = undefined,

    pub fn open(self: *Unanswered) !void {
        const address: std.Io.net.IpAddress = .{ .ip4 = std.Io.net.Ip4Address.loopback(0) };
        self.* = .{ .server = try address.listen(std.testing.io, .{}) };
    }

    /// Ends every connection still waiting. Call it after the Browser is
    /// gone, whose fetches end with it.
    pub fn close(self: *Unanswered) void {
        self.server.deinit(std.testing.io);
    }

    /// "http://127.0.0.1:<port>", the listener's origin.
    pub fn origin(self: *Unanswered) ![]const u8 {
        return std.fmt.bufPrint(&self.origin_buf, "http://127.0.0.1:{d}", .{self.server.socket.address.getPort()});
    }

    /// Loads the page from the port, and names its origin `server` for the
    /// page's scripts.
    pub fn loadPage(self: *Unanswered, page: anytype) !void {
        const allocator = std.testing.allocator;
        const base_url = try std.fmt.allocPrint(allocator, "{s}/start", .{try self.origin()});
        defer allocator.free(base_url);
        try page.loadHTML("<!doctype html><link rel=\"icon\" href=\"data:,\"><body></body>", .{ .base_url = base_url });
        const script = try std.fmt.allocPrint(allocator, "globalThis.server = '{s}';", .{try self.origin()});
        defer allocator.free(script);
        try page.runScript(script);
    }
};
