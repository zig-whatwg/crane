//! A Window keeps its Location and History by edges from its OWN global
//! object, never from its WindowProxy (GitHub #146, ruling vendor1c-3 (a)).
//!
//! A navigation hands an iframe's WindowProxy on to the new Window
//! (engine.createWindowRealm .window_proxy_of). A private property set
//! THROUGH that proxy afterwards lands on whichever global it reaches now
//! (V8 LookupIterator::GetStoreTarget): an old Window that drew an edge
//! through the proxy would put it on the NEW global, in the same slot, and
//! replace the new Window's edge - freeing the new Window's History under
//! its pointer (lesson architecture-a-traced-edge-lives-only-as-long-as-its-
//! owner-s-wrapper). So this case makes the OLD Window's History after the
//! proxy went on, and checks both Windows' members across a collection.
//!
//! Blink keeps each from its own window: DOMWindow::Trace visits location_,
//! LocalDOMWindow::Trace visits history_ (third_party/blink/renderer/core/
//! frame/dom_window.cc, local_dom_window.cc; chromium 375270d1a2f7, BSD-3,
//! read for the design), and a navigated-away LocalDOMWindow is its own
//! object, alive while script reaches it.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const engine = @import("engine");
const window_globals = @import("dom").window_globals;

fn onFreshThread(comptime exercise: fn () anyerror!void) !void {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            exercise() catch |err| {
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}

fn evaluate(browser: *browser_mod.Browser, source: []const u8) ![]u8 {
    const page = browser.current_context orelse return error.NoPage;
    return page.evaluateScriptToString(source, testing.allocator);
}

fn expect(browser: *browser_mod.Browser, source: []const u8, want: []const u8) !void {
    const seen = try evaluate(browser, source);
    defer testing.allocator.free(seen);
    try testing.expectEqualStrings(want, seen);
}

/// The platform object `source` evaluates to; script's reference is let go.
fn platformObject(browser: *browser_mod.Browser, source: []const u8) !*runtime.Instance {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.convertToPlatformObject(realm, held.borrow()) orelse error.NotAPlatformObject;
}

/// Turn the loop until `condition` (a script expression) is true.
fn waitFor(browser: *browser_mod.Browser, condition: []const u8) !void {
    for (0..500) |_| {
        const seen = try evaluate(browser, condition);
        defer testing.allocator.free(seen);
        if (std.mem.eql(u8, seen, "true")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.ConditionNeverMet;
}

/// Leave the job that ran last: its kept WeakRef targets are let go at the
/// checkpoint, and the loop runs what a collection queued.
fn leaveJob(browser: *browser_mod.Browser) !void {
    _ = try browser.runEventLoopBlocking(20);
}

fn navigatedWindowKeepsItsOwn() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
    defer browser.deinit();
    const base_url = "http://127.0.0.1:65533/start";
    try browser.navigateWithOptions(base_url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><iframe srcdoc=\"<p id=one>one</p>\"></iframe></body>", .{ .base_url = base_url });
    try waitFor(browser, "!!(frames[0].document && frames[0].document.getElementById('one'))");

    // The frame's Window as it is now - the old one, once it navigates - and
    // its Location.
    const old_location = try platformObject(browser, "frames[0].location");
    const old_window = window_globals.locationWindow(old_location) orelse return error.NoWindow;
    const old_location_generation = runtime.SlabAllocator.generationOf(old_location);
    // Script keeps the old Window's realm (a function of it), and only a
    // WeakRef to its Location.
    try expect(browser,
        \\globalThis.oldRealm = frames[0].Function('return 1');
        \\globalThis.oldLocation = new WeakRef(frames[0].location);
        \\'held'
    , "held");

    // The frame navigates to a document of its own: a new Window, which the
    // WindowProxy reaches from now on.
    try expect(browser, "document.querySelector('iframe').srcdoc = '<p id=two>two</p>'; 'navigating'", "navigating");
    try waitFor(browser, "!!(frames[0].document && frames[0].document.getElementById('two'))");
    const new_location = try platformObject(browser, "frames[0].location");
    const new_window = window_globals.locationWindow(new_location) orelse return error.NoWindow;
    try testing.expect(new_window != old_window);
    try testing.expect(new_location != old_location);

    // The new Window's History, held weakly by script; then the OLD
    // Window's History, made only now, after its WindowProxy went on: the
    // edge it draws must hang on the old global, not replace the new
    // Window's.
    try expect(browser,
        \\globalThis.newRefs = { location: new WeakRef(frames[0].location), history: new WeakRef(frames[0].history) };
        \\globalThis.control = new WeakRef(new frames[0].DOMParser());
        \\'held'
    , "held");
    const old_history = try interfaces.Window.get_history(old_window);
    const old_history_generation = runtime.SlabAllocator.generationOf(old_history);

    try leaveJob(browser);
    try expect(browser, "TestUtils.gc(); TestUtils.gc(); 'collected'", "collected");
    try leaveJob(browser);
    try expect(browser, "TestUtils.gc(); 'collected'", "collected");
    try leaveJob(browser);

    // A collection ran (the control went), and nothing of either Window's
    // went with it: read through the WeakRefs and the slab generations
    // alone, before any getter could read a freed object.
    try expect(browser,
        \\[
        \\  'control: ' + (control.deref() === undefined ? 'collected' : 'kept'),
        \\  'old location: ' + (oldLocation.deref() === undefined ? 'collected' : 'kept'),
        \\  'new location: ' + (newRefs.location.deref() === undefined ? 'collected' : 'kept'),
        \\  'new history: ' + (newRefs.history.deref() === undefined ? 'collected' : 'kept'),
        \\].join(', ')
    , "control: collected, old location: kept, new location: kept, new history: kept");
    try testing.expectEqual(old_location_generation, runtime.SlabAllocator.generationOf(old_location));
    try testing.expectEqual(old_history_generation, runtime.SlabAllocator.generationOf(old_history));

    // The same objects: the old Window's Location is the one script held,
    // and each Window hands out its own.
    try testing.expectEqual(old_location, try platformObject(browser, "oldLocation.deref()"));
    try testing.expectEqual(old_location, try interfaces.Window.get_location(old_window));
    try testing.expectEqual(old_history, try interfaces.Window.get_history(old_window));
    try expect(browser,
        \\String(newRefs.location.deref() === frames[0].location && newRefs.history.deref() === frames[0].history &&
        \\  oldLocation.deref() !== frames[0].location)
    , "true");
    try expect(browser, "frames[0].location.href", "about:srcdoc");
}

test "an iframe's old Window keeps its own Location and History on its own global after its WindowProxy went on to the new Window, and the new Window keeps its own" {
    try onFreshThread(navigatedWindowKeepsItsOwn);
}
