//! Allocation failure at any raw-handler store must leave its target destructible.
const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");

fn store(allocator: std.mem.Allocator, ctx: runtime.Context) !void {
    // The target is made with the allocator under test, and an EventTarget is
    // made with the allocator its scope frees with (EventTarget's init asserts
    // it; lane perf2 batch 6): a standalone scope of that allocator for this
    // attempt, ended after the target.
    const scope = try allocator.create(runtime.BrowserScope);
    scope.* = runtime.BrowserScope.init(allocator);
    const previous = runtime.BrowserScope.standalone();
    runtime.BrowserScope.setStandalone(scope);
    defer {
        runtime.BrowserScope.setStandalone(previous);
        scope.deinit();
        allocator.destroy(scope);
    }
    const target = try interfaces.EventTarget.init(allocator, ctx);
    defer runtime.Instance.deinit(target);
    try dom.event_handlers.setRaw(target, "click", .{ .body = "return 1", .url = "https://handler.test/first" });
    try dom.event_handlers.setRaw(target, "click", .{ .body = "return 2", .url = "https://handler.test/second" });
    try dom.event_handlers.set(dom.event_handlers.HandlerValue, target, "click", null);
    try dom.event_handlers.setRaw(target, "resize", .{ .body = "return 3", .url = "https://handler.test/third" });
    dom.event_handlers.eraseAll(target);
    try dom.event_handlers.setRaw(target, "click", .{ .body = "return 4", .url = "https://handler.test/teardown" });
}

fn check() !void {
    interfaces.process_hooks.startHooksForTest();
    runtime.initializeRuntime(std.testing.allocator);
    defer runtime.deinitializeRuntime();
    var ctx = try runtime.createNullContext(std.testing.allocator);
    defer ctx.deinit();
    try std.testing.checkAllAllocationFailures(std.testing.allocator, store, .{&ctx});

    // Leave this target to its scope's registry teardown, which releases
    // native source with no engine (the testing allocator checks it). The
    // scope's end frees the target's storage with its heap - on purpose, so
    // the end takes the count instead of failing the test
    // (`heap_leak_count_out`): the target's State block.
    var scope = runtime.BrowserScope.init(std.testing.allocator);
    var left: usize = 0;
    scope.heap_leak_count_out = &left;
    const previous = runtime.BrowserScope.standalone();
    runtime.BrowserScope.setStandalone(&scope);
    {
        defer {
            runtime.BrowserScope.setStandalone(previous);
            scope.deinit();
        }
        const orphan = try interfaces.EventTarget.init(std.testing.allocator, &ctx);
        try dom.event_handlers.setRaw(orphan, "click", .{ .body = "return 5", .url = "https://handler.test/no-engine" });
    }
    try std.testing.expectEqual(@as(usize, 1), left);
}

test "raw handler store releases body and location on every allocation failure" {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            check() catch |err| {
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}
