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

    fn allocator(self: *FailWhenArmed) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn arm(self: *FailWhenArmed, fail_index: usize) void {
        self.* = .{ .armed = true, .fail_index = fail_index };
    }

    fn disarm(self: *FailWhenArmed) void {
        self.armed = false;
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ra: usize) ?[*]u8 {
        const self: *FailWhenArmed = @ptrCast(@alignCast(ctx));
        if (self.armed) {
            if (self.index == self.fail_index) {
                self.induced = true;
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

test "#323: a Window realm whose making fails at any allocation leaves no block in its Browser's heap" {
    // HTML "create a new realm" with a Window global (engine.createWindowRealm):
    // the host makes the Window (create_global_object), then the adapter
    // binds it to the global and records the realm. When a step after the
    // Window fails, the realm is undone - and with it the Window, whose
    // storage a complete realm's end gives back (protocol_realms endRealm
    // step 5). Every allocation of the realm's making fails in turn here, the
    // Window's and the heap's growth included: the scope's heap must hold
    // nothing at its end.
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
            fail.arm(index);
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
            // The realm made - past a failure it swallowed, or with none -
            // ends as a page's does.
            protocol.destroyWindowRealm(realm, .global_detached);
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
