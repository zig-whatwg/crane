//! A Window whose construction fails gives back every block it took from its
//! Browser's heap (GH #313).
//!
//! Window's own construction steps take its internal state from its
//! Browser's heap, then make its own top-level browsing context. When that
//! failed (out of memory), the generated construction chain unwound
//! EventTarget's part and freed the Window's slot - never the internal
//! state, which only the Window's own state names once construction
//! finishes: it stayed in the heap until the Browser's end (944 B, found by
//! the sweep of Browser.init in tests/html/conc1_browser_init_failure_test).
//! That sweep cannot see it: a typed State block alive at a Browser's end is
//! reported at warn, which fails no test. So here Window.init fails at each
//! allocation of its Browser's allocator in turn - the scope's own, which a
//! target must be made with (EventTarget's noteScope), and which the heap
//! asks before it opens a span (BrowserScope's growth probe) - in a
//! BrowserScope of the test's own that counts the blocks its heap still
//! holds at its end (`heap_leak_count_out`).

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const protocol = @import("engine");
const interfaces = @import("interfaces");

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(r.allocator, r) catch null;
    }
};

/// The scope's allocator: c_allocator's, failing - while armed - its
/// `fail_index`-th allocation and every one after (std.testing.
/// FailingAllocator's rule). Only the test's thread uses it while armed.
const FailWhenArmed = struct {
    armed: bool = false,
    fail_index: usize = 0,
    index: usize = 0,
    induced: bool = false,
    /// Fail the `fail_index`-th allocation alone, the ones after it
    /// succeeding: a step that swallows its failure is then followed by
    /// steps that succeed, so a realm made past it shows.
    only: bool = false,
    /// The first induced failure's stack, for a test to print where a
    /// failure was swallowed.
    trace_buf: [32]usize = undefined,
    trace_len: usize = 0,

    fn allocator(self: *FailWhenArmed) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn arm(self: *FailWhenArmed, fail_index: usize) void {
        self.* = .{ .armed = true, .fail_index = fail_index };
    }

    fn armOnly(self: *FailWhenArmed, fail_index: usize) void {
        self.* = .{ .armed = true, .fail_index = fail_index, .only = true };
    }

    fn disarm(self: *FailWhenArmed) void {
        self.armed = false;
    }

    /// A realm was made although allocation `fail_index` failed: where.
    fn swallowed(self: *FailWhenArmed, what: []const u8) error{MadePastAFailure} {
        std.debug.print("{s} was made although allocation {d} of its making failed, here:\n", .{ what, self.fail_index });
        std.debug.dumpStackTrace(&.{ .return_addresses = self.trace_buf[0..self.trace_len], .skipped = .none });
        return error.MadePastAFailure;
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ra: usize) ?[*]u8 {
        const self: *FailWhenArmed = @ptrCast(@alignCast(ctx));
        if (self.armed) {
            if (self.index == self.fail_index) {
                if (!self.induced) self.trace_len = std.debug.captureCurrentStackTrace(.{ .first_address = ra }, &self.trace_buf).return_addresses.len;
                self.induced = true;
                if (self.only) self.index += 1;
                return null;
            }
            self.index += 1;
        }
        return std.heap.c_allocator.rawAlloc(len, alignment, ra);
    }

    fn resize(_: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ra: usize) bool {
        return std.heap.c_allocator.rawResize(memory, alignment, new_len, ra);
    }

    fn remap(_: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ra: usize) ?[*]u8 {
        return std.heap.c_allocator.rawRemap(memory, alignment, new_len, ra);
    }

    fn free(_: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ra: usize) void {
        std.heap.c_allocator.rawFree(memory, alignment, ra);
    }
};

/// Fail-at-each-step is bounded: Window.init allocates far fewer times than
/// this from its Browser's allocator, so the loop ends on a Window made.
const max_steps = 1_000;

test "#313: a Window whose construction fails at any allocation leaves no block in its Browser's heap" {
    test_process.start();
    var leaked_heap_blocks: usize = 0;
    var failures: usize = 0;
    var made = false;
    var fail: FailWhenArmed = .{};
    {
        const scope = try std.heap.c_allocator.create(runtime.BrowserScope);
        defer std.heap.c_allocator.destroy(scope);
        scope.* = runtime.BrowserScope.init(fail.allocator());
        scope.heap_leak_count_out = &leaked_heap_blocks;
        defer scope.deinit();
        const no_hooks: protocol.HostHooks = .{};
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
        defer protocol.destroyAgent(agent);
        const realm = try protocol.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = scope.allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .browser_scope = scope,
            .create_global_object = WindowHost.createGlobalObject,
        });
        defer protocol.destroyWindowRealm(realm, .global_detached);

        var index: usize = 0;
        while (index < max_steps) : (index += 1) {
            fail.arm(index);
            const result = interfaces.Window.init(scope.allocator, realm);
            fail.disarm();
            const window = result catch {
                failures += 1;
                continue;
            };
            // The Window made - past a failure it swallowed, or with none -
            // goes as a constructor's result nothing wrapped goes, with the
            // browsing context it owns.
            runtime.gc.releaseOwned(window);
            // No allocation failed: every step was tried.
            if (!fail.induced) {
                made = true;
                break;
            }
        }
    }
    try testing.expect(made);
    try testing.expect(failures > 0);
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

/// How a sweep fails allocations: the n-th and every one after it, or the
/// n-th alone.
const Sweep = enum { from_n, only_n };

fn arm(fail: *FailWhenArmed, sweep: Sweep, index: usize) void {
    switch (sweep) {
        .from_n => fail.arm(index),
        .only_n => fail.armOnly(index),
    }
}

test "#323: a Window realm whose making fails at any allocation fails whole and leaves no block in its Browser's heap" {
    // HTML "create a new realm" with a Window global (engine.createWindowRealm):
    // the host makes the Window (create_global_object), then the adapter
    // binds it to the global and records the realm. When a step after the
    // Window fails, the realm is undone - and with it the Window, whose
    // storage a complete realm's end gives back (protocol_realms endRealm
    // step 5). A step that cannot record the realm or the global's cache
    // entry fails the realm: made without them, it would break object
    // identity later [ruling rfail1-8]. Every allocation of the realm's
    // making fails in turn here - the Window's and the heap's growth
    // included - first with every allocation after it failing too, then
    // alone: the scope's heap must hold nothing at its end, and no realm is
    // made past a failure.
    for ([_]Sweep{ .from_n, .only_n }) |sweep| try windowRealmSweep(sweep);
}

fn windowRealmSweep(sweep: Sweep) !void {
    test_process.start();
    var leaked_heap_blocks: usize = 0;
    var failures: usize = 0;
    var made = false;
    var fail: FailWhenArmed = .{};
    {
        const scope = try std.heap.c_allocator.create(runtime.BrowserScope);
        defer std.heap.c_allocator.destroy(scope);
        scope.* = runtime.BrowserScope.init(fail.allocator());
        scope.heap_leak_count_out = &leaked_heap_blocks;
        defer scope.deinit();
        const no_hooks: protocol.HostHooks = .{};
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
        defer protocol.destroyAgent(agent);

        var index: usize = 0;
        while (index < max_steps) : (index += 1) {
            arm(&fail, sweep, index);
            const result = protocol.createWindowRealm(&.{
                .agent_cluster_cross_origin_isolated = true,
                .agent = agent,
                .allocator = scope.allocator,
                .from_snapshot = false,
                .timer = null,
                .origin = "https://example.test",
                .browser_scope = scope,
                .create_global_object = WindowHost.createGlobalObject,
            });
            fail.disarm();
            const realm = result catch {
                failures += 1;
                continue;
            };
            protocol.destroyWindowRealm(realm, .global_detached);
            if (fail.induced) return fail.swallowed("a Window realm");
            // No allocation failed: every step was tried.
            made = true;
            break;
        }
    }
    try testing.expect(made);
    try testing.expect(failures > 0);
    if (leaked_heap_blocks != 0) std.debug.print("{t}: {d} block(s) left in the scope's heap\n", .{ sweep, leaked_heap_blocks });
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

test "#323: an isolated world's realm whose making fails at any allocation fails whole and leaves no block in its Browser's heap" {
    // engine.createWorldRealm binds its main realm's Window to the world's
    // own global (protocol_worlds makeWorldRealm -> bindWindowToGlobal), as
    // a Window realm binds its own [ruling rfail1-9]: every allocation of
    // the world realm's making fails in turn, a fresh main realm each time,
    // both ways.
    for ([_]Sweep{ .from_n, .only_n }) |sweep| try worldRealmSweep(sweep);
}

fn worldRealmSweep(sweep: Sweep) !void {
    test_process.start();
    var leaked_heap_blocks: usize = 0;
    var failures: usize = 0;
    var made = false;
    var fail: FailWhenArmed = .{};
    {
        const scope = try std.heap.c_allocator.create(runtime.BrowserScope);
        defer std.heap.c_allocator.destroy(scope);
        scope.* = runtime.BrowserScope.init(fail.allocator());
        scope.heap_leak_count_out = &leaked_heap_blocks;
        defer scope.deinit();
        const no_hooks: protocol.HostHooks = .{};
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
        defer protocol.destroyAgent(agent);

        var index: usize = 0;
        while (index < max_steps) : (index += 1) {
            const main = try protocol.createWindowRealm(&.{
                .agent_cluster_cross_origin_isolated = true,
                .agent = agent,
                .allocator = scope.allocator,
                .from_snapshot = false,
                .timer = null,
                .origin = "https://example.test",
                .browser_scope = scope,
                .create_global_object = WindowHost.createGlobalObject,
            });
            // The main realm's end ends its worlds' realms with it.
            defer protocol.destroyWindowRealm(main, .global_detached);
            arm(&fail, sweep, index);
            const result = protocol.createWorldRealm(main, &.{ .world = 2, .name = "__rfail1_sweep__" });
            fail.disarm();
            _ = result catch {
                failures += 1;
                continue;
            };
            if (fail.induced) return fail.swallowed("an isolated world's realm");
            made = true;
            break;
        }
    }
    try testing.expect(made);
    try testing.expect(failures > 0);
    if (leaked_heap_blocks != 0) std.debug.print("{t}: {d} block(s) left in the scope's heap\n", .{ sweep, leaked_heap_blocks });
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

/// A Window realm's host that keeps the Window it made, for a test to reach
/// what the Window has.
const KeepingHost = struct {
    window: ?*runtime.Instance = null,

    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        const self: *KeepingHost = @ptrCast(@alignCast(host.?));
        self.window = interfaces.Window.init(r.allocator, r) catch return null;
        return self.window;
    }
};

test "#317: a Window realm's end that cannot record a deferred storage release still gives every slot back" {
    // A realm's end tears down what its Window has - its Location,
    // Navigator and Performance, which no script reached - and hands each
    // one's storage to its cleanup coordinator, which gives it back at the
    // teardown's end (cleanup_coordinator.deferStorageRelease). The
    // coordinator's list is the agent's realms' allocation: out of memory,
    // the release was dropped, and the slot and State block stayed issued
    // until the Browser ended (5 tests of tests-html, 2026-12-10: 97, 12,
    // 56, 139 and 22 Locations). Here every allocation of the agent's
    // realms during the realm's end fails in turn - the n-th and every one
    // after it, then the n-th alone - and the scope must hold no slot once
    // the realm has ended, and no block at its own end.
    for ([_]Sweep{ .from_n, .only_n }) |sweep| try realmEndSweep(sweep);
}

fn realmEndSweep(sweep: Sweep) !void {
    test_process.start();
    var leaked_heap_blocks: usize = 0;
    var induced: usize = 0;
    var done = false;
    var fail: FailWhenArmed = .{};
    {
        const scope = try std.heap.c_allocator.create(runtime.BrowserScope);
        defer std.heap.c_allocator.destroy(scope);
        scope.* = runtime.BrowserScope.init(std.heap.c_allocator);
        scope.heap_leak_count_out = &leaked_heap_blocks;
        defer scope.deinit();
        const no_hooks: protocol.HostHooks = .{};
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
        defer protocol.destroyAgent(agent);
        // The agent's realms' own allocator: what a realm's end allocates
        // its cleanup coordinator's records with.
        try v8.context_manager.useAllocator(@ptrCast(@alignCast(agent)), fail.allocator());

        var index: usize = 0;
        while (index < max_steps) : (index += 1) {
            const before = scope.slab.stats().currently_allocated;
            var host: KeepingHost = .{};
            const realm = try protocol.createWindowRealm(&.{
                .agent_cluster_cross_origin_isolated = true,
                .agent = agent,
                .allocator = scope.allocator,
                .from_snapshot = false,
                .timer = null,
                .origin = "https://example.test",
                .browser_scope = scope,
                .create_global_object = KeepingHost.createGlobalObject,
                .host = &host,
            });
            const window = host.window.?;
            _ = try interfaces.Window.get_location(window);
            _ = try interfaces.Window.get_navigator(window);
            _ = try interfaces.Window.get_performance(window);

            arm(&fail, sweep, index);
            protocol.destroyWindowRealm(realm, .global_detached);
            fail.disarm();

            const after = scope.slab.stats().currently_allocated;
            if (after != before) {
                std.debug.print("{t}: allocation {d} of the realm's end failed ({}), and {d} slot(s) stayed issued\n", .{ sweep, index, fail.induced, after - before });
                return error.SlotsStayedIssued;
            }
            if (fail.induced) induced += 1 else {
                // No allocation of the end failed: every step was tried.
                done = true;
                break;
            }
        }
    }
    try testing.expect(done);
    try testing.expect(induced > 0);
    if (leaked_heap_blocks != 0) std.debug.print("{t}: {d} block(s) left in the scope's heap\n", .{ sweep, leaked_heap_blocks });
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}
