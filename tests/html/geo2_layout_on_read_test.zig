//! The HTML headless renderer lays a document out only when something reads
//! its geometry ([ruling geo2-28]): a page with styles, DOM work and
//! rendering updates builds no box tree, and its first geometry read builds
//! one. geo-design 3 planned a layout at "update the rendering" step 16;
//! phase 2 left it out, so a headless page that reads no geometry (a query
//! page, a scraper) pays nothing for boxes. A layout in the rendering update
//! fails this test: the count is the layout's own (the testing platform's
//! layoutPasses, kit/html_layout Layout.passes), never a memory figure.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const html = @import("html");
const platform = @import("platform");
const Browser = browser_mod.Browser;

fn browserPlatformOf(browser: *Browser) !*platform.BrowserPlatform {
    const realm = browser.getRealm() orelse return error.NoRealm;
    return html.platform_state.of(realm) orelse error.NoBrowserPlatform;
}

fn evaluateString(browser: *Browser, script: []const u8) ![]u8 {
    const ctx = browser.current_context orelse return error.NoContext;
    return ctx.evaluateScriptToString(script, testing.allocator);
}

fn expectAnswer(browser: *Browser, script: []const u8, want: []const u8) !void {
    const got = try evaluateString(browser, script);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(want, got);
}

/// Turn the event loop until `condition_js` answers "true" (up to 5 s).
fn spinUntil(browser: *Browser, condition_js: []const u8) !void {
    for (0..500) |_| {
        _ = try browser.runEventLoopBlocking(10);
        const done = try evaluateString(browser, condition_js);
        defer testing.allocator.free(done);
        if (std.mem.eql(u8, done, "true")) return;
    }
    return error.TimedOutWaitingForCondition;
}

const page =
    \\<!doctype html>
    \\<style>body { margin: 8px } .wide { padding: 20px } p { color: rgb(0, 0, 255) }</style>
    \\<body><div id=start>start</div>
;

test "a page with styles, DOM work and rendering updates is laid out only by its first geometry read" {
    if (comptime !std.mem.eql(u8, platform.name, "testing")) return error.SkipZigTest;
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    try browser.current_context.?.loadHTML(page, .{ .base_url = "https://geo2-read.test/" });
    const bp = try browserPlatformOf(browser);

    // Five rendering updates, each with a style change and new elements -
    // and every style resolved: nothing here reads a box.
    try expectAnswer(browser,
        \\globalThis.ticks = 0;
        \\const tick = () => {
        \\  document.body.classList.toggle('wide');
        \\  const p = document.createElement('p');
        \\  p.textContent = 'frame ' + ticks;
        \\  document.body.append(p);
        \\  if (++globalThis.ticks < 5) requestAnimationFrame(tick);
        \\};
        \\requestAnimationFrame(tick);
        \\'armed'
    , "armed");
    try spinUntil(browser, "String(globalThis.ticks >= 5)");
    try expectAnswer(browser, "[...document.querySelectorAll('*')].map(e => getComputedStyle(e).display).length > 0 ? getComputedStyle(document.querySelector('p')).color : 'none'", "rgb(0, 0, 255)");
    try testing.expectEqual(@as(u64, 0), platform.adapter.layoutPasses(bp));

    // The first geometry read lays the document out, once; a second read
    // with nothing changed reuses it.
    try expectAnswer(browser, "String(document.body.offsetHeight > 0)", "true");
    try testing.expectEqual(@as(u64, 1), platform.adapter.layoutPasses(bp));
    try expectAnswer(browser, "String(document.getElementById('start').offsetWidth > 0)", "true");
    try testing.expectEqual(@as(u64, 1), platform.adapter.layoutPasses(bp));
}
