//! A MutationObserver no script names, observing a DETACHED Text node that
//! script still holds - Polymer's microtask queue (Polymer's
//! lib/utils/async.js `microTask`, and the copy in YouTube's desktop bundle):
//! a Text node made with createTextNode('') and kept in a closure, an
//! observer made and dropped at once with `{ characterData: true }`, and a
//! `textContent` write per batch of queued callbacks (GitHub #123).
//!
//! DOM 4.3: the observed node's registered observer list holds the observer,
//! however script reaches the node - Blink traces it from the node
//! (NodeMutationObserverData registry_ -> MutationObserverRegistration::Trace
//! -> observer_), so Chrome 157 and Firefox 161 deliver after collections.
//! Crane at 11515eab1 lost the observer to young-generation collections
//! (#112's cause, fixed by worlds2 before this test): every later batch of
//! Polymer callbacks stayed queued, and youtube.com never loaded its guide.
//! The worlds2 tests cover a connected element (document.body); this is the
//! detached-node case #112's "done when" names.
//!
//! The page makes the queue, allocates about two million short-lived objects
//! (young collections), asks for two full collections (TestUtils.gc()),
//! queues a callback, and the event loop runs until idle. The callback must
//! have run. Each test runs on a thread of its own with a Browser of its own.

const std = @import("std");
const testing = std.testing;
const h = @import("refcount_holders_helpers.zig");
const engine = h.engine;
const onFreshThread = h.onFreshThread;
const settle = @import("loop_settle.zig").settle;

/// Polymer's microtask, reduced: a detached Text node only the closure holds,
/// an observer only the node's registration holds.
const polymer_microtask =
    \\globalThis.calls = 0;
    \\globalThis.microTask = (function () {
    \\  const node = document.createTextNode('');
    \\  let content = 0;
    \\  let queued = [];
    \\  new MutationObserver(() => {
    \\    const run = queued;
    \\    queued = [];
    \\    for (const callback of run) callback();
    \\  }).observe(node, { characterData: true });
    \\  return (callback) => {
    \\    if (queued.length === 0) node.textContent = String(content++);
    \\    queued.push(callback);
    \\  };
    \\})();
;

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

fn holds(page: h.Page, source: []const u8) !bool {
    const held = try page.browser.evaluateScript(source);
    defer held.release();
    const realm = page.browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

fn queueRuns(comptime collect: []const u8) !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run(polymer_microtask);
    // One batch before the collections, as a page's start-up runs many.
    try page.run("microTask(() => { calls++; });");
    try settle(page.browser);
    try testing.expect(try holds(page, "calls === 1"));
    try page.run(collect);
    try page.run("microTask(() => { calls++; });");
    try settle(page.browser);
    const ok = try holds(page, "calls === 2");
    if (!ok) std.debug.print("sites1 #123: the observer of a detached Text node script holds was lost to garbage collection\n", .{});
    try testing.expect(ok);
}

fn afterYoungChurn() !void {
    try queueRuns(churn);
}

fn afterYoungChurnAndFullCollections() !void {
    try queueRuns(churn ++ "\nTestUtils.gc(); TestUtils.gc();");
}

test "an unreferenced MutationObserver of a detached Text node script holds (Polymer's microtask) still delivers after young churn" {
    try onFreshThread(afterYoungChurn);
}

test "an unreferenced MutationObserver of a detached Text node script holds (Polymer's microtask) still delivers after young churn and full collections" {
    try onFreshThread(afterYoungChurnAndFullCollections);
}
