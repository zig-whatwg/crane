//! FileReader's read operation is freed exactly once, whichever task ends it
//! (lane blobsrc2: the red test lane blobsrc1's 0b87726bf lacked). Its
//! 889f93304 made `runStep` free the operation on its way out (`defer
//! maybeFree`) while both of runStep's callers - the event loop's task and the
//! no-loop path of `queue` - still called `maybeFree` after it: the second
//! call read the freed operation, and where the freed block still held its
//! old fields (a quarantine that keeps it intact), freed it again. The
//! bug-finding WPT runner aborted there, in IndexedDB/nested-cloning-large-
//! multiple.any.js (FileReader.zig:351).
//!
//! Each case ends a read operation from inside one of its own tasks - the
//! done task (load/loadend), abort() from the loadstart and progress
//! listeners, a new read started from load and from loadend (FileAPI read
//! operation step 10.5.5: that loadend is not fired), and a reader script let
//! go of - many times over, so the free path runs on every shape.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const page_url = "http://blobsrc2-reader.test/page.html";

fn loadPage(browser: *browser_mod.Browser) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><script>globalThis.log = [];</script>", .{ .base_url = page_url });
    try loop_settle.settle(browser);
}

fn expectString(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const context = browser.current_context orelse return error.NoPage;
    const got = try context.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

test "a read ends in its done task: load then loadend, the operation freed once, 64 times over" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    _ = try browser.evaluateScript(
        \\for (let i = 0; i < 64; i++) {
        \\  const r = new FileReader();
        \\  const events = [];
        \\  for (const type of ["loadstart", "progress", "load", "loadend"]) r.addEventListener(type, () => events.push(type));
        \\  r.addEventListener("loadend", () => log.push(events.join(",") + ":" + r.result));
        \\  r.readAsText(new Blob(["abc" + i]));
        \\}
    );
    try loop_settle.settle(browser);
    try expectString(browser, "String(log.length)", "64");
    try expectString(browser, "log[0] + '|' + log[63]", "loadstart,progress,load,loadend:abc0|loadstart,progress,load,loadend:abc63");
}

test "abort() from loadstart and from progress ends the operation inside its own task" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    _ = try browser.evaluateScript(
        \\for (const at of ["loadstart", "progress"]) {
        \\  for (let i = 0; i < 32; i++) {
        \\    const r = new FileReader();
        \\    const events = [];
        \\    for (const type of ["loadstart", "progress", "load", "abort", "loadend"]) r.addEventListener(type, () => events.push(type));
        \\    r.addEventListener(at, () => r.abort());
        \\    r.addEventListener("loadend", () => log.push(at + ":" + events.join(",") + ":" + r.readyState + ":" + r.result));
        \\    r.readAsArrayBuffer(new Blob(["0123456789"]));
        \\  }
        \\}
    );
    try loop_settle.settle(browser);
    try expectString(browser, "String(log.length)", "64");
    // abort() step 5-6: abort, then loadend; the result is null and the
    // state "done"; nothing of the aborted read fires after.
    try expectString(browser, "log[0] + '|' + log[63]", "loadstart:loadstart,abort,loadend:2:null|progress:loadstart,progress,abort,loadend:2:null");
}

test "a new read started from load or loadend replaces the operation that is ending" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    _ = try browser.evaluateScript(
        \\for (const at of ["load", "loadend"]) {
        \\  for (let i = 0; i < 32; i++) {
        \\    const r = new FileReader();
        \\    let reads = 0;
        \\    const events = [];
        \\    for (const type of ["loadstart", "load", "loadend"]) r.addEventListener(type, () => events.push(type + reads));
        \\    r.addEventListener(at, () => { if (reads++ === 0) r.readAsText(new Blob(["second"])); else log.push(at + ":" + events.join(",") + ":" + r.result); });
        \\    r.readAsText(new Blob(["first"]));
        \\  }
        \\}
    );
    try loop_settle.settle(browser);
    try expectString(browser, "String(log.length)", "64");
    // FileAPI read operation 10.5.5: a read started from load leaves the
    // first read's loadend unfired.
    try expectString(browser, "log[0]", "load:loadstart0,load0,loadstart1,load1:second");
    try expectString(browser, "log[32]", "loadend:loadstart0,load0,loadend0,loadstart1,load1,loadend1:second");
}

test "readers script lets go of finish their reads, and an empty blob's read ends at once" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
    defer browser.deinit();
    try loadPage(browser);
    _ = try browser.evaluateScript(
        \\for (let i = 0; i < 64; i++) {
        \\  const r = new FileReader();
        \\  r.onloadend = () => log.push(r.result === "" ? "empty" : r.result);
        \\  r.readAsText(new Blob(i % 2 ? [] : ["x"]));
        \\}
    );
    _ = try browser.evaluateScript("TestUtils.gc(); TestUtils.gc();");
    try loop_settle.settle(browser);
    try expectString(browser, "String(log.length)", "64");
    try expectString(browser, "log.slice(0, 4).join()", "x,empty,x,empty");
}
