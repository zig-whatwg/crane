//! The clock the MCP server measures its own deadlines on (lane count1,
//! [ruling count1-6] (1)): the HTTP transport's auth, keep-alive, request,
//! write and session-idle deadlines and its rate windows, both transports'
//! wait for the client's roots, and the input tools' locator timeout.
//!
//! Chromium's network stack takes its time the same way: a class with a
//! deadline is handed a `const base::TickClock*` (base/time/tick_clock.h: an
//! interface that vends TimeTicks, there so that a class's behaviour over
//! non-decreasing time can be tested; base::DefaultTickClock reads
//! TimeTicks::Now()) - net/base/backoff_entry.h
//! `BackoffEntry(const Policy* policy, const base::TickClock* clock)`, and
//! net/http/http_server_properties.h, whose constructor takes
//! `const base::TickClock* tick_clock = nullptr`: a null clock means the
//! default clock. Here the default (`.{}`) is the platform's monotonic clock
//! (`platform.monotonicNow`), what every one of these deadlines read before;
//! a test hands the server a clock it moves itself through the options the
//! server already takes (server.Options.clock, http.Options.clock), so that
//! what it asserts is the server's arithmetic on that clock, not how late a
//! loaded host wakes the test's threads.
//!
//! Only the comparisons against a deadline read this clock. The waits
//! themselves - a futex, a poll, the reaper's interval, a pump of the CDP
//! link - stay in real time: they are how a thread waits, and a moved clock
//! is seen the next time the waiter wakes.

const std = @import("std");
const platform = @import("platform");

/// A monotonic clock: nanoseconds on an arbitrary origin, never decreasing.
/// Copied by value; `context` is BORROWED and must outlive every server that
/// holds the clock.
pub const TickClock = struct {
    context: ?*anyopaque = null,
    now_ns: *const fn (context: ?*anyopaque) u64 = platformNow,

    /// The platform's monotonic clock (base::DefaultTickClock).
    fn platformNow(_: ?*anyopaque) u64 {
        return platform.monotonicNow().ns;
    }

    /// Nanoseconds on this clock.
    pub fn nowNs(self: TickClock) u64 {
        return self.now_ns(self.context);
    }

    /// Whole milliseconds on this clock.
    pub fn nowMs(self: TickClock) i64 {
        return @intCast(self.nowNs() / std.time.ns_per_ms);
    }
};
