//! A Browser's heap and its window event loop (lane hard1, allocator-
//! hardening batch A; tmp/plans/allocator-hardening-design.md 3.5, 5.1,
//! items 5-7 of section 7's batch A): the loop runs the heap's task-scoped
//! quarantine while it runs a task and purges it as the task ends, gives the
//! heap's empty spans back once it has been idle a while, and a Browser that
//! asked for poisoned frees (the bug-finding runner's) runs the heap's
//! bug-finding configuration. The span engine's own tests:
//! tests/runtime/hard1_state_heap_test.zig.

const std = @import("std");
const testing = std.testing;
const builtin = @import("builtin");
const give_up = @import("give_up");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;

fn engineOf(browser: *Browser) !@TypeOf(browser.scope.existingHeapEngine().?) {
    return browser.scope.existingHeapEngine() orelse error.NoHeap;
}

test "a Browser's window loop holds what a task frees until the task ends" {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const engine = try engineOf(browser);
    const loop = browser.event_loop orelse return error.NoEventLoop;
    try testing.expectEqual(engine, loop.heap.?);

    const Scope = @TypeOf(browser.scope.*);
    const Probe = struct {
        scope: *Scope,
        engine: @TypeOf(engine),
        active: bool = false,
        held: bool = false,
        block: ?[*]u8 = null,

        fn run(context: ?*anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            self.active = self.engine.quarantine.active.load(.monotonic);
            const block = self.scope.arena.createRaw(112, 8) catch return;
            self.scope.arena.destroyRaw(block, 112, 8);
            self.held = self.engine.isQuarantined(block);
            self.block = block;
        }
    };
    var probe: Probe = .{ .scope = browser.scope, .engine = engine };
    loop.eventLoop().queueTask(.{ .callback = Probe.run, .context = &probe, .source = .internal });
    _ = try browser.runEventLoopBlocking(50);
    try testing.expect(probe.active);
    try testing.expect(probe.held);
    // The task ended: nothing is held, and nothing is held between turns.
    try testing.expect(!engine.isQuarantined(probe.block.?));
    try testing.expectEqual(@as(usize, 0), engine.stats().quarantine_bytes);
    try testing.expect(!engine.quarantine.active.load(.monotonic));
}

test "an idle Browser gives its heap's empty spans back" {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const engine = try engineOf(browser);
    const loop = browser.event_loop orelse return error.NoEventLoop;
    _ = try browser.runEventLoopBlocking(20);
    const start = engine.stats().objects.committed_span_bytes;

    // A churn of 50,000 State-sized blocks, made and freed outside a task.
    const count = 50_000;
    const blocks = try testing.allocator.alloc([*]u8, count);
    defer testing.allocator.free(blocks);
    for (blocks) |*block| block.* = try browser.scope.arena.createRaw(112, 8);
    try testing.expect(engine.stats().objects.committed_span_bytes >= start + count * 112);
    for (blocks) |block| browser.scope.arena.destroyRaw(block, 112, 8);

    // The loop idles: past its idle delay (200 ms) and the spans' age
    // (200 ms), its idle turns decommit them - back to within a span (at
    // most 64 KiB, on any host) of the start. The loop turns until they are,
    // with only a give-up: how soon is the host's (lane count1).
    const idled: give_up.Deadline = .default();
    while (true) {
        _ = loop.runOnceBlocking(100);
        const now = engine.stats().objects;
        if (now.spans_decommitted > 0 and now.committed_span_bytes <= start + 64 * 1024) break;
        idled.check("the idle loop's decommit of the churned spans") catch |err| {
            std.debug.print("decommitted {d} spans; committed {d} bytes, the start {d}\n", .{ now.spans_decommitted, now.committed_span_bytes, start });
            return err;
        };
    }
}

test "an idle loop gives back a State span and a general bytes run 200 ms after they emptied, and new work clears the due time it had set" {
    // Lane hardfix3 D1 (queue 80): every kind ages decommit_age_ms (200 ms);
    // State spans waited 1 s and general ones 200 ms, and a State span's due
    // time could hold back a general run emptied after it (M7-3). One age
    // leaves no later due time to wait behind; that new work clears the due
    // time is still pinned.
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const heap = browser.scope.heap orelse return error.NoHeap;
    if (!heap.general_pools) return error.SkipZigTest;
    const engine = try engineOf(browser);
    const loop = browser.event_loop orelse return error.NoEventLoop;
    _ = try browser.runEventLoopBlocking(20);

    // A task (`did_work`) empties a State span and frees a 512 KiB general
    // bytes run.
    const Work = struct {
        browser: *Browser,
        engine: @TypeOf(engine),
        fn run(context: ?*anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            var state_blks: [200][*]u8 = undefined;
            for (&state_blks) |*b| b.* = self.browser.scope.arena.createRaw(112, 8) catch return;
            for (state_blks) |b| self.browser.scope.arena.destroyRaw(b, 112, 8);
            const big = self.engine.allocGeneral(.bytes, 512 * 1024, 1, @returnAddress()) catch return;
            self.engine.freeGeneral(big, 512 * 1024, 1);
        }
    };
    var work: Work = .{ .browser = browser, .engine = engine };
    const before_objects = engine.stats().objects.spans_decommitted;
    const before_bytes = engine.stats().bytes.spans_decommitted;
    loop.eventLoop().queueTask(.{ .callback = Work.run, .context = &work, .source = .internal });
    _ = loop.runOnceBlocking(50);
    try testing.expectEqual(@as(?u32, null), loop.heap_decommit_due_ms);
    try testing.expect(engine.stats().bytes.spans_empty >= 1);

    // Idle: past the loop's idle delay (200 ms) and the spans' age (200 ms),
    // its idle turns decommit both. The loop turns until they have, with
    // only a give-up (lane count1).
    const idled: give_up.Deadline = .default();
    while (true) {
        _ = loop.runOnceBlocking(40);
        const now = engine.stats();
        if (now.bytes.spans_empty == 0 and now.bytes.spans_decommitted > before_bytes and now.objects.spans_decommitted > before_objects) break;
        idled.check("the idle loop's decommit of the State span and the bytes run") catch |err| {
            std.debug.print("bytes: {d} empty, {d} decommitted (before {d}); objects: {d} decommitted (before {d})\n", .{ now.bytes.spans_empty, now.bytes.spans_decommitted, before_bytes, now.objects.spans_decommitted, before_objects });
            return err;
        };
    }
}

test "a Browser's heap runs the build's configuration, and the bug-finding one where the Browser asked for poisoned frees" {
    const plain = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer plain.deinit();
    const engine = try engineOf(plain);
    // A Debug build's Browser poisons (the unit tests, the bug-finding
    // runner's Crane modules); a release build's zeroes.
    try testing.expectEqual(builtin.mode == .debug, engine.config.fill == .poison);
    try testing.expect(!engine.config.retire_freed_spans);

    const asked = try Browser.init(testing.allocator, .{ .snapshot_path = "", .poison_freed_state = true });
    defer asked.deinit();
    const bug_finding = try engineOf(asked);
    try testing.expect(bug_finding.config.fill == .poison);
    try testing.expect(bug_finding.config.retire_freed_spans);
    try testing.expect(bug_finding.config.record_sites);
    try testing.expectEqual(@as(usize, 8 * 1024 * 1024), bug_finding.config.quarantine_cap);
}
