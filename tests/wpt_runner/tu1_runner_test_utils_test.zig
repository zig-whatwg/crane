//! The WPT runner launches its Browser with the TestUtils switch on (GitHub
//! #601, lane tu1): WPT tests call TestUtils.gc() (common/gc.js
//! garbageCollect, test262-provider.js, Crane's own tests), and the
//! production run is the release build exactly - so the switch is the
//! Browser's run-time launch option, the BrowserConfig field crane's
//! --enable-test-utils sets, never a build of its own. As Gecko's WPT runs
//! set the pref dom.testing.testutils.enabled (testing/profiles/web-platform/
//! user.js) and Chromium's pass --js-flags=--expose-gc to the shipped Chrome
//! (blinkpy/wpt_tests/product.py DesktopProduct.additional_binary_args).
//!
//! The runner's Browser is BrowserConfig's defaults otherwise, as crane's
//! (wpt_browser.zig WptBrowser.init).

const std = @import("std");
const testing = std.testing;

const WptBrowser = @import("wpt_browser.zig").WptBrowser;

const wpt_root = "tests/wpt";

test "the WPT runner's Browser is launched with the TestUtils switch, and its page has TestUtils" {
    const allocator = testing.allocator;
    const wb = try WptBrowser.init(allocator, wpt_root, false);
    defer wb.deinit();
    try testing.expect(wb.browser.config.enable_test_utils);
    try testing.expect(wb.browser.scope.test_utils);
    try wb.browser.navigate("about:blank", .window);
    const page = wb.browser.current_context orelse return error.NoPage;
    const kind = try page.evaluateScriptToString("typeof TestUtils.gc", allocator);
    defer allocator.free(kind);
    try testing.expectEqualStrings("function", kind);
}

test "the bug-finding runner's Browser (poisoned frees) is launched with the same switch" {
    const allocator = testing.allocator;
    const wb = try WptBrowser.init(allocator, wpt_root, true);
    defer wb.deinit();
    try testing.expect(wb.browser.config.enable_test_utils);
}
