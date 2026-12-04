//! Observers no script names, kept only by what they observe, across a page's
//! young-generation churn and a full collection (lane worlds2, queue 180,
//! GitHub #112): each must still deliver once something it observes changes.
//!
//! What the specifications keep alive:
//! - MutationObserver: the observed node's registered observer list holds it
//!   (DOM 4.3); Blink traces it from the node (NodeMutationObserverData's
//!   registry_ -> MutationObserverRegistration::Trace -> observer_).
//! - ResizeObserver: the document's list of active observers while it
//!   observes a target (Resize Observer 3.5 / 2.4).
//! - IntersectionObserver: the observation registration on its target while
//!   it observes (Intersection Observer 3.1, the target's
//!   [[RegisteredIntersectionObservers]]).
//! - PerformanceObserver: the relevant global's list of registered
//!   performance observers (Performance Timeline 5.1 / 3.1, "registered
//!   performance observer list").
//!
//! The page's script makes each observer inside a function and keeps no
//! reference to it, allocates about two million short-lived objects (young
//! collections - the young generation is 8 MB by default), asks for two full
//! collections (TestUtils.gc()), then changes what the observer observes, and
//! the event loop runs. The observer's callback must have run.
//!
//! Each test runs on a thread of its own with a Browser of its own.

const std = @import("std");
const testing = std.testing;
const h = @import("refcount_holders_helpers.zig");
const engine = h.engine;
const onFreshThread = h.onFreshThread;

/// About two million short-lived objects, each escaping into an array that is
/// let go every thousand, so no optimizer folds them away: many scavenges.
const churn =
    \\(function () {
    \\  let keep = [];
    \\  for (let i = 0; i < 2000000; i++) {
    \\    keep.push({ i });
    \\    if (keep.length > 1000) keep = [];
    \\  }
    \\})();
;

/// Whether `source` evaluates to true in the page's realm.
fn holds(page: h.Page, source: []const u8) !bool {
    const held = try page.browser.evaluateScript(source);
    defer held.release();
    const realm = page.browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

/// `setup` makes an observer no script names; then the churn, two full
/// collections, `change`, and the event loop; `delivered` must hold.
fn expectDelivered(comptime name: []const u8, comptime setup: []const u8, comptime change: []const u8, comptime delivered: []const u8) !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run("globalThis.calls = 0;\n" ++ setup);
    try page.run(churn);
    try page.run("TestUtils.gc(); TestUtils.gc();");
    try page.run(change);
    for (0..5) |_| _ = try page.browser.runEventLoopBlocking(20);
    const ok = try holds(page, delivered);
    if (!ok) std.debug.print("worlds2 #112: an unreferenced {s} did not deliver after young churn and a full collection\n", .{name});
    try testing.expect(ok);
}

fn mutationObserver() !void {
    try expectDelivered(
        "MutationObserver",
        "(function () { new MutationObserver(() => { calls++; }).observe(document.body, { attributes: true }); })();",
        "document.body.setAttribute('a', '1');",
        "calls === 1",
    );
}

fn resizeObserver() !void {
    // Its first observation is delivered at the next rendering update, the
    // size starting at -1 x -1 (Resize Observer 3.4).
    try expectDelivered(
        "ResizeObserver",
        "(function () { new ResizeObserver(() => { calls++; }).observe(document.body); })();",
        "document.body.appendChild(document.createElement('div'));",
        "calls >= 1",
    );
}

fn intersectionObserver() !void {
    // Its first notification comes with the next rendering update
    // (Intersection Observer 3.2.8, the initial previousThresholdIndex -1).
    try expectDelivered(
        "IntersectionObserver",
        "(function () { new IntersectionObserver(() => { calls++; }).observe(document.body); })();",
        "document.body.appendChild(document.createElement('div'));",
        "calls >= 1",
    );
}

fn performanceObserver() !void {
    try expectDelivered(
        "PerformanceObserver",
        "(function () { new PerformanceObserver(() => { calls++; }).observe({ type: 'mark' }); })();",
        "performance.mark('worlds2');",
        "calls === 1",
    );
}

/// A record waits for an observer no script names, on a node no script names,
/// while young churn and a full collection run in the same task: the agent's
/// pending mutation observers keep it (dom.mutation_observer_algorithms), and
/// the record keeps its target, so its callback runs at the task's microtask
/// checkpoint.
fn pendingRecordsDelivered() !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run("globalThis.calls = 0;\n(function () { const e = document.createElement('e'); new MutationObserver((records) => { calls += records.length; }).observe(e, { attributes: true }); e.setAttribute('a', '1'); })();\n" ++ churn ++ "\nTestUtils.gc(); TestUtils.gc();");
    for (0..5) |_| _ = try page.browser.runEventLoopBlocking(20);
    const ok = try holds(page, "calls === 1");
    if (!ok) std.debug.print("worlds2 #112: an unreferenced MutationObserver's waiting record was not delivered\n", .{});
    try testing.expect(ok);
}

test "an unreferenced MutationObserver's record, waiting through young churn and a full collection in the same task, is delivered at the checkpoint" {
    try onFreshThread(pendingRecordsDelivered);
}

test "an unreferenced MutationObserver observing document.body delivers after young churn and a full collection" {
    try onFreshThread(mutationObserver);
}

test "an unreferenced ResizeObserver observing document.body delivers after young churn and a full collection" {
    try onFreshThread(resizeObserver);
}

test "an unreferenced IntersectionObserver observing document.body delivers after young churn and a full collection" {
    try onFreshThread(intersectionObserver);
}

test "an unreferenced PerformanceObserver observing marks delivers after young churn and a full collection" {
    try onFreshThread(performanceObserver);
}
