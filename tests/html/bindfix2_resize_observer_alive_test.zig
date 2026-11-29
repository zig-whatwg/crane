//! A ResizeObserver that script no longer references stays alive while it
//! observes a target, and goes once it observes nothing (lane bindfix2; the
//! audit's L6: ResizeObserver.zig holdWhileObserving had no test).
//!
//! Resize Observer 3.5 "ResizeObserver Lifetime": "A ResizeObserver will
//! remain alive until both of these conditions are met: there are no
//! scripting references to the observer; the observer is not observing any
//! targets." So an observer made and dropped in one expression keeps
//! delivering across collections for as long as it observes - a collection
//! between two observations leaves the second to be delivered - and after
//! disconnect() it is collectable like any other object. Blink keeps it
//! through its observations (ResizeObserver::HasPendingActivity while
//! observations_ is not empty; third_party/blink/renderer/core/
//! resize_observer/resize_observer.cc - read, not copied).

const std = @import("std");
const testing = std.testing;
const helper = @import("edges_node_holders_helpers.zig");

fn expect(page: helper.Page, source: []const u8, want: []const u8) !void {
    const got = try page.evaluate(source);
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, want, got)) std.debug.print("{s}\n  answered {s}\n", .{ source, got });
    try testing.expectEqualStrings(want, got);
}

fn aliveWhileObserving() !void {
    const page = try helper.Page.open();
    defer page.close();
    // Each observation an observer starts reports once (its lastReportedSizes
    // begin at -1 x -1), whatever the geometry: with no renderer every box
    // is 0 x 0, so the deliveries counted are the observations started.
    try page.run(
        \\globalThis.first = document.body.appendChild(document.createElement('div'));
        \\globalThis.second = document.body.appendChild(document.createElement('div'));
        \\globalThis.seen = [];
        \\// No script reference to the observer survives this expression; a
        \\// WeakRef only lets the test ask whether it is still there.
        \\globalThis.weak = (() => {
        \\  const observer = new ResizeObserver(entries => {
        \\    seen.push(entries.map(entry => entry.target === first ? 'first' : 'second').join('+'));
        \\  });
        \\  observer.observe(first);
        \\  return new WeakRef(observer);
        \\})();
    );
    try page.settle();
    try expect(page, "seen.join(',')", "first");

    // Collected while it observes: its observation keeps the observer it was
    // made by, which is still there.
    try page.turn();
    try page.run("collectNow();");
    try page.settle();
    try page.run("collectNow();");
    try expect(page, "String(weak.deref() !== undefined)", "true");

    // A second observation, then a collection before it is delivered: the
    // callback still runs for it.
    try page.run("weak.deref().observe(second);");
    try page.turn();
    try page.run("collectNow();");
    try page.settle();
    try expect(page, "seen.join(',')", "first,second");

    // Observing nothing, with no script reference, it goes.
    try page.run("weak.deref().disconnect();");
    try page.turn();
    try page.run("collectNow();");
    try page.settle();
    try page.run("collectNow();");
    try expect(page, "String(weak.deref() === undefined)", "true");
}

test "a ResizeObserver no script references stays alive while it observes a target, and goes after disconnect" {
    try helper.onFreshThread(aliveWhileObserving);
}
