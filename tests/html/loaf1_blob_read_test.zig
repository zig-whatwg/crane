//! FileAPI text(), bytes() and arrayBuffer() read all bytes and resolve a
//! new promise once they are read (lane loaf1; the integrator's grant 1:11
//! PM ET 2026-11-28): the promise is still pending when the call returns -
//! and through the microtask checkpoint after it - and settles in a later
//! task, with WebIDL "resolve a promise" (Blink: Blob::ReadBlobInternal's
//! ScriptPromiseResolver, resolved from a task). A read error rejects it the
//! same way.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const page_url = "http://loaf1-blob.test/page.html";

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

fn loadPage(browser: *browser_mod.Browser) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><script>globalThis.results = {};</script>", .{ .base_url = page_url });
    try loop_settle.settle(browser);
}

test "Blob.text(), bytes() and arrayBuffer() settle in a later task, not by the checkpoint after the call" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);

    // A microtask queued after each reaction was registered runs after the
    // reaction would, were the promise already resolved; it reads whether
    // the reaction ran.
    _ = try browser.evaluateScript(
        \\const blob = new Blob(["abc"]);
        \\for (const [name, read] of [["text", () => blob.text()], ["bytes", () => blob.bytes()], ["arrayBuffer", () => blob.arrayBuffer()]]) {
        \\  results[name] = { settled: false };
        \\  read().then(value => { results[name].settled = true; results[name].value = value; });
        \\  queueMicrotask(() => { results[name].afterCheckpoint = results[name].settled; });
        \\}
    );
    try loop_settle.settle(browser);
    try testing.expect(try truthy(browser, "results.text.afterCheckpoint === false && results.bytes.afterCheckpoint === false && results.arrayBuffer.afterCheckpoint === false"));
    try testing.expect(try truthy(browser, "results.text.settled && results.text.value === 'abc'"));
    try testing.expect(try truthy(browser, "results.bytes.settled && results.bytes.value instanceof Uint8Array && results.bytes.value.length === 3"));
    try testing.expect(try truthy(browser, "results.arrayBuffer.settled && results.arrayBuffer.value instanceof ArrayBuffer && results.arrayBuffer.value.byteLength === 3"));
}
