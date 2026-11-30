//! FileReader's read of an in-memory Blob takes ONE event-loop turn (lane
//! costfix1, ruling costfix1-2; queue 78).
//!
//! An in-memory Blob's bytes are all there when the read operation begins, so
//! its read is one chunk that is already in hand: the read operation's tasks -
//! loadstart (FileAPI "read operation" step 10.2), progress (10.4.3) and the
//! end (10.5) - are all queued when readAs*() returns, and the loop's next
//! turn runs them, in that order, as it did before lane blobsrc1. blobsrc1
//! (c2ebe05c1) queued one task that read the bytes and fired loadstart, which
//! then queued progress and the end - for the next turn: the loop's drain runs
//! the tasks queued before the turn began (event_loop.zig drainTasks), so every
//! in-memory read paid a second turn (blob.filereader-memory time 1.051,
//! instructions 1.026 against 417701aad: wpt-results/lanes/costfix1/measure-1/).
//! A Blob with file parts keeps blobsrc2's read, a chunk per task
//! (tests/devtools/blobsrc2_chunked_read_test.zig).
//!
//! Spec: https://w3c.github.io/FileAPI/#readOperation
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const page_url = "http://costfix1-reader.test/page.html";

fn loadPage(browser: *browser_mod.Browser) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML(
        \\<!doctype html><script>
        \\globalThis.log = [];
        \\globalThis.watch = (r, extra) => {
        \\  for (const type of ["loadstart", "progress", "abort", "error", "load", "loadend"])
        \\    r.addEventListener(type, () => { log.push(type); if (extra && extra[type]) extra[type](); });
        \\};
        \\</script>
    , .{ .base_url = page_url });
    try loop_settle.settle(browser);
}

fn expectString(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const context = browser.current_context orelse return error.NoPage;
    const got = try context.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

/// Run `source` in the page; its completion value is let go.
fn run(browser: *browser_mod.Browser, source: []const u8) !void {
    const held = try browser.evaluateScript(source);
    held.release();
}

/// One turn of the page's event loop: the tasks queued before it began.
fn oneTurn(browser: *browser_mod.Browser) !void {
    const loop = browser.event_loop orelse return error.NoEventLoop;
    _ = loop.runOnceBlocking(0);
}

test "an in-memory read fires loadstart, progress, load and loadend in the loop's next turn, in the read operation's order" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    try run(browser,
        \\globalThis.r = new FileReader();
        \\watch(r);
        \\r.readAsText(new Blob(["abc"]));
    );
    // Asynchronous: nothing fires inside readAsText.
    try expectString(browser, "log.join(',')", "");
    try oneTurn(browser);
    try expectString(browser, "log.join(',') + ':' + r.result", "loadstart,progress,load,loadend:abc");
    try loop_settle.settle(browser);
    try expectString(browser, "log.join(',')", "loadstart,progress,load,loadend");
}

test "an empty in-memory Blob's read has no progress event: loadstart, load and loadend in one turn" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    try run(browser,
        \\globalThis.r = new FileReader();
        \\watch(r);
        \\r.readAsArrayBuffer(new Blob([]));
    );
    try oneTurn(browser);
    try expectString(browser, "log.join(',') + ':' + r.result.byteLength", "loadstart,load,loadend:0");
}

test "reads of in-memory Blobs started together all finish in the next turn, each in order" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    try run(browser,
        \\globalThis.results = [];
        \\for (let i = 0; i < 3; i++) {
        \\  const r = new FileReader();
        \\  r.onload = () => results.push(i + "=" + new Uint8Array(r.result).join("."));
        \\  r.readAsArrayBuffer(new Blob([new Uint8Array([i, i + 1])]));
        \\}
    );
    try oneTurn(browser);
    try expectString(browser, "results.join(' ')", "0=0.1 1=1.2 2=2.3");
}

test "abort() from loadstart ends an in-memory read in that turn: abort and loadend, never progress or load" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    try run(browser,
        \\globalThis.r = new FileReader();
        \\watch(r, { loadstart: () => r.abort() });
        \\r.readAsText(new Blob(["abc"]));
    );
    try oneTurn(browser);
    try expectString(browser, "log.join(',') + ':' + r.result + ':' + r.readyState", "loadstart,abort,loadend:null:2");
    try loop_settle.settle(browser);
    try expectString(browser, "log.join(',')", "loadstart,abort,loadend");
}
