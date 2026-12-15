//! Two Browsers on two threads at once, one origin, share none of the
//! registries a Browser's tabs share (instances-design 6.1; roadmap
//! "instances": "Cross-tab registries (BroadcastChannel, SharedWorker, Web
//! Locks, service worker registrations and clients, permissions) belong to
//! the instance"). inst2_tabs_sharing_test.zig shows each one shared by the
//! tabs of one Browser; here the same steps in another Browser reach none of
//! it - each registry is a supplement of its Browser's scope
//! (runtime.BrowserScope), never a process global.
//!
//! Each Browser serves http://localhost from a loopback server of its own
//! (inst2_tabs_fixture.zig) and allocates from a leak-checking allocator of
//! its own (AGENTS.md: a race test between Browsers gives each its own).
const std = @import("std");
const testing = std.testing;
const permissions = @import("permissions");
const give_up = @import("give_up");
const fixture_mod = @import("inst2_tabs_fixture.zig");

const Fixture = fixture_mod.Fixture;

/// The two threads' meeting points. A thread waits for the other's arrival
/// - or its failure - on a futex: an event, never a count of spins, which a
/// starved host turns into a time bound (GH #466; tests/AGENTS.md "Tests
/// check instruction counts and events"). Real time is only the give-up.
const Shared = struct {
    /// The futex word: arrivals so far in the low bits (meeting point `p` is
    /// reached at 2 * p), and `failed_bit` once a side has failed. Every
    /// change of it wakes the waiter, so no arrival or failure is missed
    /// between a look and the wait.
    state: std.atomic.Value(u32) = .init(0),

    const failed_bit: u32 = 1 << 31;
    /// How often a waiter looks at its give-up limit; the futex wakes it at
    /// once on any change, so this bounds nothing.
    const look: std.Io.Timeout = .{ .duration = .{ .raw = .fromMilliseconds(1000), .clock = .awake } };

    /// Wait until both threads have arrived at meeting point `point` (1, 2..).
    fn meet(self: *Shared, point: u32, side: []const u8) !void {
        const deadline = give_up.Deadline.default();
        var seen = self.state.fetchAdd(1, .acq_rel) + 1;
        testing.io.futexWake(u32, &self.state.raw, std.math.maxInt(u32));
        while ((seen & ~failed_bit) < 2 * point) {
            if ((seen & failed_bit) != 0) return error.TheOtherBrowserFailed;
            deadline.check("the other Browser at a meeting point") catch |err| {
                std.debug.print("Browser {s} waited at meeting point {d}\n", .{ side, point });
                return err;
            };
            testing.io.futexWaitTimeout(u32, &self.state.raw, seen, look) catch {};
            seen = self.state.load(.acquire);
        }
    }

    /// A side failed: the other stops waiting for it.
    fn fail(self: *Shared) void {
        _ = self.state.fetchOr(failed_bit, .acq_rel);
        testing.io.futexWake(u32, &self.state.raw, std.math.maxInt(u32));
    }
};

const Side = struct {
    /// A writes first; B, after the meeting point, finds none of it.
    is_a: bool,
    shared: *Shared,
    failure: ?anyerror = null,

    fn name(self: *const Side) []const u8 {
        return if (self.is_a) "A" else "B";
    }

    fn run(self: *Side) void {
        var debug: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
        defer if (debug.deinit() != .ok) {
            std.debug.print("Browser {s} leaked\n", .{self.name()});
            if (self.failure == null) self.failure = error.Leaked;
        };
        self.steps(debug.allocator()) catch |err| {
            // Named, with its trace, here on the thread where it began: the
            // test's own trace starts at its return and names nothing of it
            // (lesson testing-a-wait-counted-in-event-loop-turns-is-not-a-
            // time-bound.md; GH #466: B's cause was lost behind A's
            // TheOtherBrowserFailed).
            std.debug.print("Browser {s} failed with {s}\n", .{ self.name(), @errorName(err) });
            if (@errorReturnTrace()) |trace| std.debug.dumpErrorReturnTrace(trace);
            self.failure = err;
            self.shared.fail();
        };
    }

    fn steps(self: *Side, allocator: std.mem.Allocator) !void {
        const shared = self.shared;
        const fixture = try Fixture.start(allocator);
        defer fixture.stop();
        const host = try fixture.hostTab();

        if (self.is_a) {
            // A: a lock held, a shared worker running, a service worker
            // registered, a permission granted - and a channel heard by
            // A's own page (`channel`, made as it loaded).
            try fixture.run(host,
                \\globalThis.held = false;
                \\navigator.locks.request('x', () => { held = true; return new Promise(() => {}); });
                \\globalThis.count = 0;
                \\globalThis.worker = new SharedWorker('/counter.js', 'n');
                \\worker.port.onmessage = e => { count = e.data; };
                \\globalThis.registered = 'pending';
                \\navigator.serviceWorker.register('/sw.js').then(r => { registered = r.scope; }, e => { registered = String(e); });
                \\true
            );
            try fixture.waitFor(host, "held && count === 1 && registered !== 'pending'");
            try fixture.expect(host, "registered", fixture_mod.origin ++ "/");
            const store = try fixture.browser.scope.of(permissions.BrowserStore);
            const set = try store.set(fixture_mod.origin, permissions.PermissionDescriptor.simple(.geolocation), .granted);
            set.release();
            try fixture.run(host,
                \\globalThis.state = 'pending';
                \\navigator.permissions.query({ name: 'geolocation' }).then(s => { state = s.state; });
                \\true
            );
            try fixture.waitFor(host, "state !== 'pending'");
            try fixture.expect(host, "state", "granted");
        }

        // Both Browsers alive; A has written.
        try shared.meet(1, self.name());

        if (!self.is_a) {
            // B, the same origin: none of A's registries is B's.
            try fixture.run(host,
                \\globalThis.available = 'pending';
                \\navigator.locks.request('x', { ifAvailable: true }, lock => { available = lock ? lock.name : 'null'; });
                \\globalThis.count = 0;
                \\globalThis.worker = new SharedWorker('/counter.js', 'n');
                \\worker.port.onmessage = e => { count = e.data; };
                \\globalThis.found = 'pending';
                \\navigator.serviceWorker.getRegistrations().then(rs => { found = String(rs.length); });
                \\globalThis.state = 'pending';
                \\navigator.permissions.query({ name: 'geolocation' }).then(s => { state = s.state; });
                \\true
            );
            try fixture.waitFor(host, "available !== 'pending' && count !== 0 && found !== 'pending' && state !== 'pending'");
            // A's lock is not B's lock manager's.
            try fixture.expect(host, "available", "x");
            // B's own shared worker: its first connection.
            try fixture.expect(host, "count", "1");
            try fixture.expect(host, "found", "0");
            try fixture.expect(host, "state", "prompt");
        }

        try shared.meet(2, self.name());

        // BroadcastChannel: B posts on "c"; A's page hears nothing, while
        // B's own page - another channel object on "c" - does.
        if (!self.is_a) try fixture.run(host, "new BroadcastChannel('c').postMessage('from B'); true");
        try shared.meet(3, self.name());
        if (!self.is_a) try fixture.waitFor(host, "messages.length === 1");
        try shared.meet(4, self.name());
        if (self.is_a) {
            try fixture.turn(100);
            try fixture.expect(host, "messages.length", "0");
        }
        try shared.meet(5, self.name());
    }
};

test "two Browsers on two threads share no lock manager, shared worker, service worker registration, permission or BroadcastChannel" {
    var shared: Shared = .{};
    var a: Side = .{ .is_a = true, .shared = &shared };
    var b: Side = .{ .is_a = false, .shared = &shared };
    const thread_a = try std.Thread.spawn(.{}, Side.run, .{&a});
    const thread_b = try std.Thread.spawn(.{}, Side.run, .{&b});
    thread_a.join();
    thread_b.join();
    // Both sides' outcomes, then the cause: a side that stopped only because
    // the other had failed (TheOtherBrowserFailed) names nothing, so the
    // other side's own error is the one returned (GH #466).
    for ([_]*const Side{ &a, &b }) |side| {
        if (side.failure) |err| std.debug.print("Browser {s}: {s}\n", .{ side.name(), @errorName(err) });
    }
    for ([_]*const Side{ &a, &b }) |side| {
        if (side.failure) |err| if (err != error.TheOtherBrowserFailed) return err;
    }
    if (a.failure) |err| return err;
    if (b.failure) |err| return err;
}
