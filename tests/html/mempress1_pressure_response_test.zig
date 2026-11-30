//! Lane mempress1: what a Browser gives back on a critical memory-pressure
//! event, and the host's door to it (Browser.notifyMemoryPressure).
//!
//! The response (src/browser/platform_events.zig) collects first - V8's
//! critical notice, with the teardowns its collection queued - and only then
//! gives the heap's empty spans and the allocator's free memory back, so
//! that what the collection freed is returned by the same event. In Chrome
//! the memory a memory-reducing collection frees is released inside it (V8
//! 15.7.112.43 src/heap/heap.cc: ReleasePooledChunksImmediately after a
//! ShouldReduceMemory mark-compact; src/heap/cppgc-js/cpp-heap.cc: the
//! sweep's FreeMemoryHandling::kReleaseMemory), and Firefox purges
//! jemalloc's dirty pages in a runnable that runs after the memory-pressure
//! observers' collections (xpcom/base/AvailableMemoryTracker.cpp
//! nsJemallocFreeDirtyPagesRunnable; nsMemoryReporterManager.cpp
//! MinimizeMemoryUsageRunnable). Until this lane the heap was relieved
//! before the collection: every span the collection emptied stayed
//! committed until an idle turn found it `decommit_age_ms` old.
//!
//! Each test runs a whole Browser on a thread of its own, with a gate over a
//! record of its own (as tests/html/mp1_memory_pressure_test.zig does): the
//! process's record holds the next release off for seconds after any
//! Browser's.

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");
const html = @import("html");
const runtime = @import("runtime");
const browser_mod = @import("browser");
const memory_release = browser_mod.memory_release;
const helpers = @import("edges_node_holders_helpers.zig");

/// A gate whose releases start nothing: each start is counted by its level,
/// and ends at once with the record open again.
const Recorder = struct {
    hold: memory_release.HoldOff = .{},
    idle: u32 = 0,
    pressure: u32 = 0,

    fn gate(self: *Recorder) memory_release.Gate {
        return .{ .hold = &self.hold, .source = .{ .context = self, .now = now, .start = start } };
    }

    fn now(_: ?*anyopaque) i64 {
        return 100_000 * std.time.ns_per_s;
    }

    fn start(context: ?*anyopaque, hold: *memory_release.HoldOff) bool {
        const self: *Recorder = @ptrCast(@alignCast(context.?));
        const level: platform.MemoryRelease = @fromBackingInt(@intCast(hold.level.load(.acquire)));
        switch (level) {
            .pressure => self.pressure += 1,
            else => self.idle += 1,
        }
        memory_release.ended(hold, 0, 0, 0);
        return true;
    }
};

fn openWith(recorder: *Recorder) !helpers.Page {
    const page = try helpers.Page.open();
    errdefer page.close();
    const loop = page.browser.event_loop orelse return error.NoEventLoop;
    loop.memory_gate = recorder.gate();
    return page;
}

/// Post a memory-pressure event of `level`, as the platform's observer
/// would: through the Browser's EventSink, on this thread.
fn postPressure(page: helpers.Page, level: platform.MemoryPressureLevel) !void {
    const realm = page.browser.getRealm() orelse return error.NoRealm;
    const browser_platform = html.platform_state.of(realm) orelse return error.NoBrowserPlatform;
    const event: platform.PlatformEvent = .{ .kind = .memory_pressure, .memory_pressure = level };
    platform.adapter.postEvent(browser_platform, &event);
}

fn expectEval(page: helpers.Page, source: []const u8, expected: []const u8) !void {
    const text = try page.evaluate(source);
    defer testing.allocator.free(text);
    try testing.expectEqualStrings(expected, text);
}

/// Empty spans the heap keeps committed, over its partitions.
fn emptySpans(page: helpers.Page) !usize {
    const heap = page.browser.scope.existingHeapEngine() orelse return error.NoHeap;
    const s = heap.stats();
    return s.node.spans_empty + s.satellite.spans_empty + s.objects.spans_empty + s.bytes.spans_empty;
}

fn decommittedSpans(page: helpers.Page) !usize {
    const heap = page.browser.scope.existingHeapEngine() orelse return error.NoHeap;
    const s = heap.stats();
    return s.node.spans_decommitted + s.satellite.spans_decommitted + s.objects.spans_decommitted + s.bytes.spans_decommitted;
}

/// 20,000 detached elements only an array holds, then the array let go in
/// a job that has ended: garbage nothing has collected yet. Each element's
/// node is freed by the collection that finds its wrapper dead, and its
/// State goes back to the heap - spans the collection empties. (The WeakRef
/// is read only after the collection: a `deref` keeps its target for the
/// job.)
fn makeDomGarbage(page: helpers.Page) !void {
    try page.run(
        \\globalThis.junk = [];
        \\for (let i = 0; i < 20000; i++) junk.push(document.createElement('div'));
        \\globalThis.w = new WeakRef(junk[0]);
    );
    try page.turn();
    try page.run("junk = null;");
    try page.turn();
}

fn criticalDecommitsWhatItsCollectionEmptied() !void {
    var recorder: Recorder = .{};
    defer recorder.gate().settle();
    const page = try openWith(&recorder);
    defer page.close();
    try makeDomGarbage(page);
    const decommitted_before = try decommittedSpans(page);

    try postPressure(page, .critical);
    try page.turn();

    // The response collected the elements ...
    try expectEval(page, "String(w.deref() === undefined)", "true");
    // ... and then gave back every span that left empty: none is kept
    // committed for an idle turn to find a second later.
    try testing.expectEqual(@as(usize, 0), try emptySpans(page));
    try testing.expect(try decommittedSpans(page) > decommitted_before);
    // And asked, once, for the allocator's free memory.
    try testing.expectEqual(@as(u32, 1), recorder.pressure);
}

test "a critical memory-pressure event decommits the spans its own collection emptied, before the event is done" {
    try helpers.onFreshThread(criticalDecommitsWhatItsCollectionEmptied);
}

fn notifyMemoryPressureIsThePlatformsEvent() !void {
    var recorder: Recorder = .{};
    defer recorder.gate().settle();
    const page = try openWith(&recorder);
    defer page.close();
    try makeDomGarbage(page);

    // A host tells the Browser from a thread of its own, as an OS observer
    // posts (an embedder forwarding the system's signal; the remote end's
    // Memory.simulatePressureNotification).
    const Poster = struct {
        fn post(browser: *browser_mod.Browser) void {
            browser.notifyMemoryPressure(.critical);
        }
    };
    const thread = try std.Thread.spawn(.{}, Poster.post, .{page.browser});
    thread.join();
    // Nothing ran on the host's thread: the event became tasks of the loop.
    try testing.expectEqual(@as(u32, 0), recorder.pressure);

    try page.turn();
    try expectEval(page, "String(w.deref() === undefined)", "true");
    try testing.expectEqual(@as(usize, 0), try emptySpans(page));
    try testing.expectEqual(@as(u32, 1), recorder.pressure);
}

test "Browser.notifyMemoryPressure, from any thread, is answered as the platform's own critical event" {
    try helpers.onFreshThread(notifyMemoryPressureIsThePlatformsEvent);
}

fn notifyWarningAndNormalDoNothing() !void {
    var recorder: Recorder = .{};
    defer recorder.gate().settle();
    const page = try openWith(&recorder);
    defer page.close();
    try makeDomGarbage(page);

    page.browser.notifyMemoryPressure(.warning);
    page.browser.notifyMemoryPressure(.normal);
    try page.turn();
    try page.turn();

    // WebKit and Firefox collect no script memory at a warning, and nobody
    // at normal (platform_events.zig): nothing collected, nothing released.
    try expectEval(page, "String(w.deref() === undefined)", "false");
    try testing.expectEqual(@as(u32, 0), recorder.pressure);
}

test "Browser.notifyMemoryPressure at warning or normal collects and releases nothing" {
    try helpers.onFreshThread(notifyWarningAndNormalDoNothing);
}
