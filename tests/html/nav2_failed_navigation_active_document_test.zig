//! A frame navigation that runs out of memory never leaves its navigable
//! showing a document the collector may free.
//!
//! Lane nav2, item 0. tests/html/iframe_policy_container_oom_test.zig's
//! data: URL sweep crashed intermittently on main 6567b4e6578 (1 run in 3 on
//! the chat mirror; Codex row 129's Q24 first): a Bus error hashing an
//! interface name in template_registry.getTemplateForIsolate, under
//! Document.abortDocument's retainValue of the frame's active document, from
//! the next round's HTMLIFrameElement.runBeforeUnload - a wrap of a Document
//! whose slab slot no longer held a Document. Intermittent because the free
//! waited for a collection.
//!
//! This test makes the collection happen: each round fails the i-th
//! allocation of a frame's navigation to a data: URL (every allocation from
//! the i-th on, until the round's turn of the loop ends), records what the
//! navigable shows and its slab generation, collects garbage twice with
//! memory to spare, and reads the navigable again. The document it shows
//! must still be the one recorded - a document the navigable shows is never
//! freed under it. Then the next round navigates the frame again, which
//! aborts that document first (HTML "navigate" step 24.3).
//!
//! The navigable is read through its browsing context, never through
//! iframe.contentWindow, which makes a new child navigable when the frame
//! has no realm (HTMLIFrameElement.get_contentWindow) and would replace the
//! document this test watches.
//!
//! The cause, and the native cases below: a Window's teardown frees its
//! document and calls Navigables.forgetWindow(window, document), which
//! cleared a context's active document only when that context's active
//! window was the Window being torn down. A frame whose commit failed after
//! its realm swap (or whose replacement realm could not be made) had a new
//! active window - or none - and still named the old Window's document.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const html_core = @import("html_core");
const loop_settle = @import("loop_settle.zig");
const oom_round = @import("oom_round.zig");
const AgentThreadFailures = @import("agent_thread_failures.zig").AgentThreadFailures;
const BrowsingContext = html_core.window.BrowsingContext;
const Navigables = html_core.window.Navigables;

// ----------------------------------------------------------------------------
// Navigables.forgetWindow itself: it compares pointers and reads nothing, so
// stand-in addresses serve as the Windows and documents.
// ----------------------------------------------------------------------------

const StandIns = struct {
    old_window: u8 = 0,
    old_document: u8 = 0,
    new_window: u8 = 0,
    other_window: u8 = 0,
    other_document: u8 = 0,

    fn ptr(byte: *u8) *anyopaque {
        return @ptrCast(byte);
    }
};

test "forgetWindow clears a context's active document whatever its active window is" {
    const allocator = testing.allocator;
    var objects: StandIns = .{};
    var navigables = Navigables.init(allocator);
    defer navigables.deinit();
    const top = try BrowsingContext.initTopLevel(allocator, &navigables);
    defer top.deinit();
    // A frame whose commit failed after its realm swap: a new active window,
    // the old Window's document still named.
    const swapped = try BrowsingContext.initChild(allocator, top);
    defer swapped.deinit();
    swapped.active_window = StandIns.ptr(&objects.new_window);
    swapped.active_document = StandIns.ptr(&objects.old_document);
    // A frame whose replacement realm could not be made: no active window.
    const windowless = try BrowsingContext.initChild(allocator, top);
    defer windowless.deinit();
    windowless.active_window = null;
    windowless.active_document = StandIns.ptr(&objects.old_document);
    // A frame naming another Window and document: untouched.
    const other = try BrowsingContext.initChild(allocator, top);
    defer other.deinit();
    other.active_window = StandIns.ptr(&objects.other_window);
    other.active_document = StandIns.ptr(&objects.other_document);
    // The Window's own context: both cleared, as before.
    const own = try BrowsingContext.initChild(allocator, top);
    defer own.deinit();
    own.active_window = StandIns.ptr(&objects.old_window);
    own.active_document = StandIns.ptr(&objects.old_document);

    navigables.forgetWindow(StandIns.ptr(&objects.old_window), StandIns.ptr(&objects.old_document));

    try testing.expect(swapped.active_document == null);
    try testing.expect(swapped.active_window == StandIns.ptr(&objects.new_window));
    try testing.expect(windowless.active_document == null);
    try testing.expect(windowless.active_window == null);
    try testing.expect(other.active_window == StandIns.ptr(&objects.other_window));
    try testing.expect(other.active_document == StandIns.ptr(&objects.other_document));
    try testing.expect(own.active_window == null);
    try testing.expect(own.active_document == null);
}

test "forgetWindow reaches a discarded context a Window still holds: it stays on the live list until that hold is released" {
    const allocator = testing.allocator;
    var objects: StandIns = .{};
    var navigables = Navigables.init(allocator);
    defer navigables.deinit();
    const top = try BrowsingContext.initTopLevel(allocator, &navigables);
    defer top.deinit();
    // A removed iframe's context: a Window still holds it (lane rep1 b2:
    // BrowsingContext.window_holds - this stands in for that Window), so
    // discard leaves it to the hold's release rather than freeing it; it was
    // once retired until the Browser's end (Navigables.retired, now the
    // Browser-end net that stays empty).
    const removed = try BrowsingContext.initChild(allocator, top);
    removed.active_window = StandIns.ptr(&objects.new_window);
    removed.active_document = StandIns.ptr(&objects.old_document);
    removed.holdForWindow();
    try testing.expect(!removed.discard());
    try testing.expectEqual(@as(usize, 0), navigables.retired.items.len);
    var on_live = false;
    for (navigables.live.items) |ctx| {
        if (ctx == removed) on_live = true;
    }
    try testing.expect(on_live);

    navigables.forgetWindow(StandIns.ptr(&objects.old_window), StandIns.ptr(&objects.old_document));
    try testing.expect(removed.active_document == null);
    try testing.expect(removed.active_window == StandIns.ptr(&objects.new_window));
    navigables.forgetWindow(StandIns.ptr(&objects.new_window), null);
    try testing.expect(removed.active_window == null);
    // The Window's end releases the last hold: the context is freed.
    try testing.expect(removed.releaseFromWindow());
}

// ----------------------------------------------------------------------------
// The sweep.
// ----------------------------------------------------------------------------

const page_html =
    \\<!doctype html>
    \\<head><meta http-equiv="Content-Security-Policy" content="img-src 'none'; upgrade-insecure-requests"></head>
    \\<body><iframe id="n"></iframe></body>
;

fn collect(browser: *browser_mod.Browser) !void {
    const Collect = struct {
        fn steps(data: ?*anyopaque) void {
            engine.requestGarbageCollection(@ptrCast(@alignCast(data.?)));
        }
    };
    const realm = browser.getRealm() orelse return error.NoRealm;
    const agent = browser.getAgent() orelse return error.NoAgent;
    try engine.runInRealm(realm, Collect.steps, agent);
    try engine.runInRealm(realm, Collect.steps, agent);
}

/// The page's document, read with memory to spare.
fn pageDocument(browser: *browser_mod.Browser) !*runtime.Instance {
    const held = try browser.evaluateScript("document");
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.convertToPlatformObject(realm, held.borrow()) orelse error.NotAPlatformObject;
}

/// The frame's navigable: the page document's one child navigable.
fn frameNavigable(browser: *browser_mod.Browser) !@FieldType(dom.navigables.ChildNavigable, "browsing_context") {
    const document = try pageDocument(browser);
    var children = dom.navigables.childNavigablesOf(document, testing.allocator);
    defer children.deinit(testing.allocator);
    if (children.items.len != 1) return error.NoFrameNavigable;
    return children.items[0].browsing_context;
}

fn shownDocument(browser: *browser_mod.Browser) !?*runtime.Instance {
    const navigable = try frameNavigable(browser);
    const document = navigable.getActiveDocument() orelse return null;
    return @ptrCast(@alignCast(document));
}

/// Whether the frame shows a document other than `was` (by its slab
/// generation too: a freed and reused block is another document).
fn showsAnother(browser: *browser_mod.Browser, was: ?*runtime.Instance, was_generation: u64) !bool {
    const now = (try shownDocument(browser)) orelse return false;
    const before = was orelse return true;
    return now != before or runtime.SlabAllocator.generationOf(now) != was_generation;
}

fn sweep(rounds: usize) !void {
    var memory: AgentThreadFailures = .init(std.heap.c_allocator, .{});
    const failing = &memory.failing;
    // The failures are injected through the allocator given to Browser.init:
    // the Browser's general memory is that allocator's (.host), not its heap's.
    const browser = try browser_mod.Browser.init(memory.allocator(), .{ .snapshot_path = "", .general_memory = .host });
    defer browser.deinit();
    // Out-of-memory rounds may leave a tree held (an OOM path elsewhere may leak, which is not this test's).
    @import("dom").refcount_teardown.allowLiveNodesAtAgentEnd(&browser.agent_host.deferred_teardown, "out-of-memory rounds may leave a tree held");
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(page_html, .{ .base_url = "https://example.test/page.html" });
    try loop_settle.settle(browser);

    // The control: with memory to spare, the frame navigates. Every wait here
    // is for the loop to have nothing left to do, never a fixed time (lane
    // flakes4, queue 92: tests/html/oom_round.zig says why).
    const first = (try shownDocument(browser)) orelse return error.NoFrameDocument;
    const first_generation = runtime.SlabAllocator.generationOf(first);
    try page.runScript("document.getElementById('n').src = 'data:text/html,<p>control</p>';");
    try loop_settle.settle(browser);
    if (!try showsAnother(browser, first, first_generation)) return error.NothingNavigated;

    var round: usize = 0;
    var script_buffer: [128]u8 = undefined;
    // Rounds whose navigation's new realm could not be made, or was made and
    // abandoned before its Window had a document: the frame's
    // IFrameIntegration counts both in realm_replacements_failed.
    var replacements_failed: usize = 0;
    while (round < rounds) : (round += 1) {
        // "Allowed to perform a navigation or history update" (200 per 10 s)
        // would stop the rounds otherwise: not this test's.
        const navigable = try frameNavigable(browser);
        navigable.navigation_rate_count = 0;
        const integration = dom.navigables.integrationOf(@ptrCast(navigable)) orelse return error.NoFrameIntegration;
        const failed_before = integration.realm_replacements_failed;
        const script = try std.fmt.bufPrint(&script_buffer, "document.getElementById('n').src = 'data:text/html,<p>{d}</p>';", .{round});
        const was = try shownDocument(browser);
        const was_generation: u64 = if (was) |d| runtime.SlabAllocator.generationOf(d) else 0;
        oom_round.arm(failing, round);
        page.runScript(script) catch {};
        oom_round.run(browser, &failing);
        const induced = oom_round.disarm(failing);
        // A round that failed nothing ends the sweep only if it ran its work:
        // the navigation committed a new document.
        if (!induced and !try showsAnother(browser, was, was_generation)) {
            std.debug.print("round {d} failed nothing and did not navigate either\n", .{round});
            return error.RoundRanNothing;
        }
        if (integration.realm_replacements_failed != failed_before) replacements_failed += 1;

        // What the navigable shows now; then a collection, with memory to
        // spare. The document it shows is still that document.
        const shown = try shownDocument(browser);
        const shown_generation: u64 = if (shown) |d| runtime.SlabAllocator.generationOf(d) else 0;
        try collect(browser);
        try loop_settle.settle(browser);
        const after = try shownDocument(browser);
        if (shown) |document| if (after == document and runtime.SlabAllocator.generationOf(document) != shown_generation) {
            std.debug.print("failing allocation {d}: the frame's navigable shows a document the collection freed\n", .{round});
            return error.ShownDocumentFreed;
        };
        // A frame a failed commit left with no document still navigates: the
        // next navigation the rate limiter allows, with memory to spare,
        // commits a new document - through src alone, never contentWindow,
        // which makes a new child navigable of its own.
        if (after == null) {
            (try frameNavigable(browser)).navigation_rate_count = 0;
            const recovery = try std.fmt.bufPrint(&script_buffer, "document.getElementById('n').src = 'data:text/html,<p>recovered {d}</p>';", .{round});
            try page.runScript(recovery);
            try loop_settle.settle(browser);
            if (try shownDocument(browser) == null) {
                std.debug.print("failing allocation {d}: the frame left with no document never navigated again\n", .{round});
                return error.FrameNeverNavigatesAgain;
            }
        }
        // A round past the navigation's last allocation failed nothing.
        if (!induced) break;
    } else return error.SweepDidNotEnd;
    // The sweep reached the path it is for: a navigation that ran out of
    // memory in its realm replacement. The check counts that path, not an
    // effect of it. It used to require a round that left the frame with NO
    // document - the state that path made until a navigation came to commit
    // with its document or leave the navigable as it was (lane v8up b3g,
    // 0263c50e918, HTMLIFrameElement settleRealmReplacement): that state was
    // the bug, so the check required it
    // (docs/lessons/testing-a-coverage-check-can-require-the-bug-s-own-state.md).
    if (replacements_failed == 0) return error.NoRoundFailedItsRealmReplacement;
}

test "a frame navigation that runs out of memory never leaves its navigable showing a document a collection frees" {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            sweep(4000) catch |err| {
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}
