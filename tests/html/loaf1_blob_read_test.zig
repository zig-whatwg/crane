//! FileAPI text(), bytes() and arrayBuffer() read all bytes and resolve a
//! new promise once they are read (lane loaf1; the integrator's grant 1:11
//! PM ET 2026-11-28): the promise is still pending when the call returns -
//! and through the microtask checkpoint after it - and settles in a later
//! task, with WebIDL "resolve a promise" (Blink: Blob::text / arrayBuffer /
//! bytes, whose BlobFileReaderClient resolves the ScriptPromiseResolver from
//! a task). A read error rejects it the same way.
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

/// Fails showing what `source` evaluated to when it is not `expected`.
fn expectString(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const context = browser.current_context orelse return error.NoPage;
    const got = try context.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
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

test "a detached frame's Blob methods still read: their promises settle, as in Chrome, Firefox and Safari" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);

    // FileAPI/Blob-methods-from-detached-frame.html: the methods of a frame
    // that has been removed, called on the page's blobs and on a blob the
    // frame's slice() made. Every browser settles each read (wpt.fyi at
    // 67903cd58b: Chrome 158, Firefox 161 and Safari 27.2 pass 5/5), though
    // the current realm's document is no longer fully active.
    _ = try browser.evaluateScript(
        \\const frame = document.createElement("iframe");
        \\document.body.append(frame);
        \\const proto = frame.contentWindow.Blob.prototype;
        \\frame.remove();
        \\results.detached = [];
        \\proto.text.call(new Blob(["foo"])).then(v => results.detached[0] = v);
        \\proto.arrayBuffer.call(new Blob(["bar"])).then(v => results.detached[1] = String(v.byteLength));
        \\proto.slice.call(new Blob(["foobar"]), 1, 3).text().then(v => results.detached[2] = v);
    );
    var turns: usize = 0;
    while (!try truthy(browser, "results.detached.filter(Boolean).length === 3") and turns < 50) : (turns += 1) try loop_settle.settle(browser);
    try expectString(browser, "results.detached.join('|')", "foo|3|oo");
}
