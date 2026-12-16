//! An object element that represents its nested content - its fallback - is
//! an ordinary element in the rendering model, its children laid out; one
//! that represents an image, a plugin or its content navigable is a replaced
//! element (HTML 15.4.1). The layout source asks the object's impl through
//! dom.embedded_rendering (#511; html/semantics/embedded-content/
//! the-iframe-element/sandbox_004.htm: a sandboxed PDF's fallback is
//! displayed, under 300 x 300).
//!
//! The page sets its text in Ahem (every glyph 1 em), so each number is
//! CSS's, not a font's.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const platform = @import("platform");

test "an object that falls back lays out its children as an ordinary inline element, not a replaced box of its width and height" {
    if (platform.capabilities.layout == .unsupported) return error.SkipZigTest;
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    // No data and a type no plugin handles: the object represents its
    // fallback ("(re)determine what the object element represents", step 7).
    try page.loadHTML("<!doctype html><body style='margin:0;font:10px/10px Ahem'><object id=o type='application/x-crane-no-such-plugin' width=600 height=600>fallback</object></body>", .{ .base_url = "https://geometry.test/page" });

    var turns: usize = 0;
    while (turns < 50) : (turns += 1) _ = try browser.runEventLoopBlocking(10);

    const got = try page.evaluateScriptToString("const r = document.getElementById('o').getBoundingClientRect(); [r.width, r.height].join()", testing.allocator);
    defer testing.allocator.free(got);
    // "fallback": 8 glyphs of 10px, one 10px line.
    try testing.expectEqualStrings("80,10", got);
}

test "an object's box follows what it represents: the fallback shown while its data is fetched gives way to the replaced image box once the image arrives" {
    if (platform.capabilities.layout == .unsupported) return error.SkipZigTest;
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body style='margin:0;font:10px/10px Ahem'></body>", .{ .base_url = "https://geometry.test/page" });
    // Inserted by script and read at once: while its data is fetched the
    // object shows its fallback ("(re)determine what the object element
    // represents" step 3.6: the resource not yet available, "jump to the step
    // below labeled fallback").
    const before = try page.evaluateScriptToString("document.body.innerHTML = \"<object id=o data='" ++ gif ++ "' width=600 height=600>fallback</object>\"; const r = document.getElementById('o').getBoundingClientRect(); [r.width, r.height].join()", testing.allocator);
    defer testing.allocator.free(before);
    try testing.expectEqualStrings("80,10", before);

    // The fetch's task: the object represents the image, a replaced box of
    // its width and height - with nothing in the DOM or the style changed
    // between the reads.
    var turns: usize = 0;
    while (turns < 100) : (turns += 1) _ = try browser.runEventLoopBlocking(10);

    const after = try page.evaluateScriptToString("const s = document.getElementById('o').getBoundingClientRect(); [s.width, s.height].join()", testing.allocator);
    defer testing.allocator.free(after);
    try testing.expectEqualStrings("600,600", after);
}

/// A 1x1 GIF.
const gif = "data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7";
