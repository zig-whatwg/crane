//! The MCP server's clock in its tests (lane count1, [ruling count1-6] (1)):
//! a clock the test moves itself, handed to the server through the options
//! it already takes (server.Options.clock, http.Options.clock). The server's
//! deadlines - the roots wait, the HTTP auth, keep-alive, request and
//! session-idle deadlines, the input locator's timeout - are measured on it,
//! so a test asserts the server's arithmetic on its clock, not how late a
//! loaded host wakes its threads ("tests shouldn't be checking time",
//! tests/AGENTS.md). The shape of tests/wpt_runner/stall_watchdog.zig's
//! TestClock.
//!
//! It starts at one second, not zero: the server reads 0 as "no deadline"
//! (a connection's) and "no window yet" (a rate window). It moves only when
//! the test moves it - so, standing still, it never lets a deadline pass,
//! and a rate window never rolls over.

const std = @import("std");
const TickClock = @import("devtools").mcp.tick_clock.TickClock;

pub const TestClock = struct {
    ns: std.atomic.Value(u64) = .init(std.time.ns_per_s),
    /// Added to the clock just after its next read (0: none armed).
    jump_ns: std.atomic.Value(u64) = .init(0),

    fn read(context: ?*anyopaque) u64 {
        const self: *TestClock = @ptrCast(@alignCast(context.?));
        const now = self.ns.load(.seq_cst);
        const jump = self.jump_ns.swap(0, .seq_cst);
        if (jump != 0) _ = self.ns.fetchAdd(jump, .seq_cst);
        return now;
    }

    /// The clock to hand the server. `self` must outlive the server.
    pub fn tickClock(self: *TestClock) TickClock {
        return .{ .context = self, .now_ns = read };
    }

    /// Move the clock `ms` on.
    pub fn advance(self: *TestClock, ms: u64) void {
        _ = self.ns.fetchAdd(ms * std.time.ns_per_ms, .seq_cst);
    }

    /// Move the clock `ms` on just after its next read: whatever reads it
    /// first (a deadline's start) sees the time before, every later read
    /// the time after. For a call the test waits in, which no other thread
    /// can move the clock during.
    pub fn jumpAfterNextRead(self: *TestClock, ms: u64) void {
        self.jump_ns.store(ms * std.time.ns_per_ms, .seq_cst);
    }

    /// No jump armed any more (one that no read took is dropped).
    pub fn disarm(self: *TestClock) void {
        self.jump_ns.store(0, .seq_cst);
    }
};
