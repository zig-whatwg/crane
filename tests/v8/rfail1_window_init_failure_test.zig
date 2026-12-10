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
//! allocation of the allocator it is given, in turn, in a BrowserScope of
//! the test's own, which counts the blocks its heap still holds at its end
//! (`heap_leak_count_out`).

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
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

/// Fail-at-each-step is bounded: Window.init allocates far fewer times than
/// this with the allocator it is given, so the loop ends on a Window made.
const max_steps = 1_000;

test "#313: a Window whose construction fails at any allocation leaves no block in its Browser's heap" {
    test_process.start();
    var leaked_heap_blocks: usize = 0;
    var failures: usize = 0;
    var made = false;
    {
        const scope = try std.heap.c_allocator.create(runtime.BrowserScope);
        defer std.heap.c_allocator.destroy(scope);
        scope.* = runtime.BrowserScope.init(std.heap.c_allocator);
        scope.heap_leak_count_out = &leaked_heap_blocks;
        defer scope.deinit();
        const no_hooks: protocol.HostHooks = .{};
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
        defer protocol.destroyAgent(agent);
        const realm = try protocol.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .browser_scope = scope,
            .create_global_object = WindowHost.createGlobalObject,
        });
        defer protocol.destroyWindowRealm(realm, .global_detached);

        var index: usize = 0;
        while (index < max_steps) : (index += 1) {
            var failing = testing.FailingAllocator.init(testing.allocator, .{ .fail_index = index });
            const window = interfaces.Window.init(failing.allocator(), realm) catch {
                failures += 1;
                continue;
            };
            // Every step was tried: the Window made goes as a constructor's
            // result nothing wrapped goes, with the browsing context it owns
            // (freed through `failing`, which lives until then).
            runtime.gc.releaseOwned(window);
            made = true;
            break;
        }
    }
    try testing.expect(made);
    try testing.expect(failures > 0);
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}
