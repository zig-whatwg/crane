//! A microtask a native step queues outside any script joins the queue of
//! its element's window agent (lane bfh1, [ruling bfh1-6]): HTML "queue a
//! microtask" on the surrounding agent's event loop - one queue per window
//! agent ([window_agent_microtask_queues]) - so it runs at that realm's next
//! checkpoint, the clean up after its next script included, in order with
//! its promise jobs. Blink's ImageLoader enqueues on its element's
//! document's agent (EventLoop::EnqueueMicrotask). It joined "the queue of
//! the realm current when it is queued", which outside script was the first
//! page's only while that stayed entered for its life; with every realm
//! entered per call it was the agent's own queue, which a script's clean up
//! does not run.
//!
//! The steps come from the host, as CDP's DOM domain and the C API make
//! them: no script runs as they queue their microtasks.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const dom = @import("dom");

fn fresh(comptime exercise: fn () anyerror!void) !void {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            exercise() catch |err| {
                if (@errorReturnTrace()) |trace| std.debug.dumpErrorReturnTrace(trace);
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}

/// A microtask checkpoint the way a page gets one: a script runs, and its
/// end performs the checkpoint (HTML "clean up after running script").
fn microtaskCheckpoint(browser: *browser_mod.Browser) !void {
    const done = try browser.evaluateScript("true");
    done.release();
}

fn documentOf(browser: *browser_mod.Browser) !*@import("runtime").Instance {
    const realm = browser.getRealm() orelse return error.NoRealm;
    const result = try browser.evaluateScript("document");
    defer result.release();
    return engine.convertToPlatformObject(realm, result.borrow()) orelse error.NoDocument;
}

fn hostSetImageSource() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><img id=bfh1></body>", .{ .base_url = "http://127.0.0.1:65533/" });
    const document = try documentOf(browser);
    defer _ = dom.document_fetches.abort(document);
    const image = (try dom.selector_matching.querySelector(document, "#bfh1")) orelse return error.NoElement;
    const before = browser.agent_host.fetches.inFlight();

    // The host sets src, as CDP's DOM.setAttributeValue does: "update the
    // image data" queues its microtask (step 8) with no script running.
    try dom.element_attributes.set(image, "src", "http://127.0.0.1:65533/bfh1-pending.png", .{});
    // The next script's clean up runs the page's window agent's queue: the
    // update runs there, and its request starts.
    try microtaskCheckpoint(browser);
    try testing.expectEqual(before + 1, browser.agent_host.fetches.inFlight());
}

test "an img whose src the host sets starts its request at the page's next checkpoint" {
    try fresh(hostSetImageSource);
}

fn hostInsertCustomElement() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "http://127.0.0.1:65533/" });
    try page.runScript(
        \\globalThis.log = [];
        \\customElements.define('bfh1-element', class extends HTMLElement {
        \\  connectedCallback() { log.push('connected'); }
        \\});
        \\globalThis.parked = document.createElement('bfh1-element');
    );
    const realm = browser.getRealm() orelse return error.NoRealm;
    const parked = parked: {
        const result = try browser.evaluateScript("parked");
        defer result.release();
        break :parked engine.convertToPlatformObject(realm, result.borrow()) orelse return error.NoElement;
    };
    const document = try documentOf(browser);
    const body = (try dom.selector_matching.querySelector(document, "body")) orelse return error.NoBody;

    // The host inserts it, as CDP's DOM.moveTo does: no [CEReactions] scope
    // is open, so its connectedCallback reaction goes on the backup element
    // queue, whose processing is a microtask (HTML "enqueue an element on the
    // appropriate element queue" step 2).
    _ = try @import("interfaces").Node.call_appendChild(body, parked);
    try microtaskCheckpoint(browser);
    const got = try page.evaluateScriptToString("log.join()", testing.allocator);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings("connected", got);
}

test "a custom element the host inserts gets its connectedCallback at the page's next checkpoint" {
    try fresh(hostInsertCustomElement);
}
