//! GH #541: an object whose data is a PDF shows its fallback content when its
//! node document is sandboxed, as Chrome, Firefox and Safari all do
//! (html/semantics/embedded-content/the-iframe-element/sandbox_004.htm, 1/1
//! in each; whatwg/html#6946: sandboxed iframes never display plugins,
//! "which, in the modern world, just means PDFs"). Outside a sandbox the PDF
//! is shown inline (the PDF viewer document) and the object is a replaced box
//! of its width and height.
//!
//! The frames set their text in Ahem (every glyph 1 em), so each number is
//! CSS's, not a font's.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const platform = @import("platform");

/// The object's border box in its frame, after the frame and the object's
/// fetch have run, as "width,height".
fn objectBox(sandbox: []const u8) ![]u8 {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    const markup = try std.fmt.allocPrint(testing.allocator, "<!doctype html><body><iframe id=f {s} width=800 height=800 srcdoc=\"<body style='margin:0;font:10px/10px Ahem'><object id=o type='application/pdf' data='data:application/pdf,%25PDF-1.4' width=600 height=600>fallback</object>\"></iframe></body>", .{sandbox});
    defer testing.allocator.free(markup);
    try page.loadHTML(markup, .{ .base_url = "https://geometry.test/page" });
    var turns: usize = 0;
    while (turns < 200) : (turns += 1) _ = try browser.runEventLoopBlocking(10);
    return page.evaluateScriptToString("const o = document.getElementById('f').contentDocument.getElementById('o'); const r = o.getBoundingClientRect(); [r.width, r.height].join()", testing.allocator);
}

test "a PDF object in a sandboxed frame shows its fallback content (GH #541)" {
    if (platform.capabilities.layout == .unsupported) return error.SkipZigTest;
    const sandboxed = try objectBox("sandbox='allow-same-origin'");
    defer testing.allocator.free(sandboxed);
    try testing.expectEqualStrings("80,10", sandboxed);
}

test "the same PDF object outside a sandbox is shown inline, a replaced box of its width and height" {
    if (platform.capabilities.layout == .unsupported) return error.SkipZigTest;
    const shown = try objectBox("");
    defer testing.allocator.free(shown);
    try testing.expectEqualStrings("600,600", shown);
}
