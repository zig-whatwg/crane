//! No global has a member only a test harness wanted (GitHub #146). Crane
//! used to define `GLOBAL` - testharness.js's context probe - on every
//! Window and worker global, and `done()` on every worker global. No browser
//! has either: `wpt serve` defines `self.GLOBAL` itself in each wrapper it
//! generates for an .any.js test (tests/wpt/tools/serve/serve.py,
//! AnyHtmlHandler and the worker handlers), and testharness.js defines its
//! own `done`. Without the harness, a worker's `done()` is an unresolvable
//! reference: ECMAScript GetValue on an unresolvable Reference throws a
//! ReferenceError (ECMA-262 6.2.5.5 step 3), as in Chrome, Firefox and
//! Safari, none of which defines `done` or `GLOBAL` on a global object.
//! Nor `__internal`, the object the page's Window singletons were stored on:
//! a Window keeps its own members (Blink's LocalDOMWindow::Trace), and no
//! browser exposes a holder of them to script.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");

/// What script sees of the shims on the page's global: `typeof GLOBAL` and
/// whether the name is a property of the global at all.
const probe = "typeof GLOBAL + ',' + ('GLOBAL' in globalThis)";
/// The same for `__internal`.
const internal_probe = "typeof globalThis.__internal + ',' + ('__internal' in globalThis)";

fn expectPageProbe(browser: *browser_mod.Browser, want: []const u8) !void {
    try expectPage(browser, probe, want);
}

fn expectPage(browser: *browser_mod.Browser, source: []const u8, want: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    const seen = try page.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(seen);
    try testing.expectEqualStrings(want, seen);
}

test "a fresh Window global has no GLOBAL: the page's initial about:blank Window and the Window its first navigation makes" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();

    // HTML "create a new top-level traversable": the initial about:blank
    // document's Window, in the realm the page was made with.
    try browser.navigateWithOptions("about:blank", .window, .{ .skip_load = true });
    try expectPageProbe(browser, "undefined,false");

    // A navigation to a document of another origin gets a new Window in a
    // new realm (HTML "create and initialize a Document object" step 7).
    try browser.navigate("data:text/html,<title>t</title>", .window);
    try expectPageProbe(browser, "undefined,false");
}

test "a fresh Window global has no __internal: the page's initial about:blank Window and the Window its first navigation makes" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigateWithOptions("about:blank", .window, .{ .skip_load = true });
    try expectPage(browser, internal_probe, "undefined,false");
    try browser.navigate("data:text/html,<title>t</title>", .window);
    try expectPage(browser, internal_probe, "undefined,false");
    // The Window still hands out its members.
    try expectPage(browser, "[typeof location, typeof navigator, typeof performance, typeof document, typeof history].join()", "object,object,object,object,object");
}

/// A page at an http URL that runs `worker_source` (a JavaScript string
/// literal's text) in a dedicated worker and records the worker's first
/// message - or its error - in the page's `state`.
fn runWorker(worker_source: []const u8, want: []const u8) !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const base_url = "http://127.0.0.1:65533/start";
    try browser.navigateWithOptions(base_url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = base_url });

    const start = try std.mem.concat(testing.allocator, u8, &.{
        "globalThis.state = 'pending';\n",
        "globalThis.worker = new Worker(URL.createObjectURL(new Blob([",
        worker_source,
        "], { type: 'text/javascript' })));\n",
        "worker.onmessage = (e) => { state = e.data; };\n",
        "worker.onerror = (e) => { state = 'worker error: ' + e.message; };\n",
    });
    defer testing.allocator.free(start);
    try page.runScript(start);

    // The worker's answer arrives as a task: turn the loop until the page
    // has it.
    for (0..1000) |_| {
        _ = try browser.runEventLoopBlocking(10);
        const state = try page.evaluateScriptToString("String(globalThis.state)", testing.allocator);
        defer testing.allocator.free(state);
        if (std.mem.eql(u8, state, "pending")) continue;
        try testing.expectEqualStrings(want, state);
        return;
    }
    return error.WorkerNeverAnswered;
}

test "a fresh dedicated worker global has no GLOBAL" {
    try runWorker(
        \\"postMessage(typeof self.GLOBAL + ',' + ('GLOBAL' in self));"
    , "undefined,false");
}

test "done() in a worker with no testharness.js throws a ReferenceError: no worker global defines done" {
    try runWorker(
        \\"let outcome;" +
        \\"try { done(); outcome = 'no error'; } catch (e) { outcome = e.name; }" +
        \\"postMessage(typeof self.done + ',' + ('done' in self) + ',' + outcome);"
    , "undefined,false,ReferenceError");
}
