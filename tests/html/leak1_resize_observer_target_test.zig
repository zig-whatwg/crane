//! A ResizeObserver whose only target was collected (GitHub #174, lane
//! leak1; [ruling leak1-2]).
//!
//! Resize Observer 3.5: an observer remains alive until there are no
//! scripting references to it AND it observes no target. Crane keeps an
//! observing observer's wrapper (keepWhileObserving) and holds its targets
//! weakly, so a collected target is observed by nothing - but the observer
//! only noticed at its next observe() or rendering step
//! (forgetCollectedTargets), and a page that requests no frame runs none: the
//! observer stayed kept for the page's life (+1 live per cycle in gc_bench).
//!
//! Now a node's teardown tells its resize observers, as it tells its
//! intersection observers (dom.intersection_targets, Node.deinit), and an
//! observer whose last target it was lets its keep go - WebKit's
//! Element::~Element() -> disconnectFromResizeObservers() ->
//! ResizeObserver::targetDestroyed (Source/WebCore/page/ResizeObserver.cpp).
//!
//! Counts are live slab slots of the interface after collections (an
//! observer whose teardown never ran still counts). Each test runs on a
//! thread of its own and on std.testing.allocator.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const helpers = @import("edges_node_holders_helpers.zig");
const loop_settle = @import("loop_settle.zig");

fn openPage() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "about:blank" });
    try loop_settle.settle(browser);
    return browser;
}

/// Live slab slots of `browser` whose interface is `name`.
fn liveOf(browser: *browser_mod.Browser, name: []const u8) usize {
    var count: usize = 0;
    var live_slots = browser.scope.slab.iterateLive();
    while (live_slots.next()) |instance| {
        if (std.mem.eql(u8, instance.vtable.name, name)) count += 1;
    }
    return count;
}

fn run(browser: *browser_mod.Browser, source: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    try page.runScript(source);
}

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

/// `source`, evaluated in the page, ToString'd, equals `expected`.
fn expectPage(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const realm = browser.getRealm() orelse return error.NoRealm;
    const text = try engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
    defer testing.allocator.free(text);
    try testing.expectEqualStrings(expected, text);
}

/// Collect, and let what a collection queues (teardowns in slices) run, a
/// few times over. Nothing here requests a rendering opportunity.
fn collect(browser: *browser_mod.Browser) !void {
    for (0..4) |_| {
        try run(browser, "TestUtils.gc(); TestUtils.gc();");
        try loop_settle.settle(browser);
    }
}

/// `observe` runs in a block of its own (nothing of it is kept but what it
/// keeps in globals); the observe()'s rendering step delivers its first
/// observation, then the page goes quiet and is collected.
fn observeThenCollect(browser: *browser_mod.Browser, comptime observe: []const u8) !void {
    try run(browser, "globalThis.calls = 0; {" ++ observe ++ "}");
    try loop_settle.settle(browser);
    // The first observation was delivered: the rendering step ran, while
    // the target was still alive - so it is not what lets the observer go.
    try expectPage(browser, "String(calls > 0)", "true");
    try collect(browser);
}

test "leak1 RED (#174): a ResizeObserver whose only target was collected is collected, with no rendering step after - live ResizeObserver 0 after gc" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            try observeThenCollect(browser, "new ResizeObserver(() => { calls++; }).observe(document.createElement('div'));");
            try testing.expectEqual(@as(usize, 0), liveOf(browser, "HTMLDivElement"));
            try testing.expectEqual(@as(usize, 0), liveOf(browser, "ResizeObserver"));
        }
    }.f);
}

test "leak1 GUARD (#174): a ResizeObserver whose target lives stays alive with no script reference" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            try observeThenCollect(browser, "globalThis.kept = document.createElement('div'); new ResizeObserver(() => { calls++; }).observe(kept);");
            try testing.expectEqual(@as(usize, 1), liveOf(browser, "ResizeObserver"));
            // Its target goes: then so does it.
            try run(browser, "kept = null;");
            try collect(browser);
            try testing.expectEqual(@as(usize, 0), liveOf(browser, "ResizeObserver"));
        }
    }.f);
}

test "leak1 GUARD (#174): a ResizeObserver of two targets, one collected, still observes the other" {
    try helpers.onFreshThread(struct {
        fn f() !void {
            const browser = try openPage();
            defer browser.deinit();
            try observeThenCollect(browser,
                \\globalThis.kept = document.createElement('div');
                \\const ro = new ResizeObserver(() => { calls++; });
                \\ro.observe(document.createElement('span'));
                \\ro.observe(kept);
            );
            try testing.expectEqual(@as(usize, 0), liveOf(browser, "HTMLSpanElement"));
            try testing.expectEqual(@as(usize, 1), liveOf(browser, "ResizeObserver"));
        }
    }.f);
}
