//! An inline script's base URL in an about:blank or about:srcdoc document
//! (lane frames1, queue 101).
//!
//! HTML "prepare the script element" step 34.1: an inline script's base URL
//! is its node document's document base URL - for an about:blank or
//! about:srcdoc document with no <base>, its fallback base URL, which is its
//! about base URL (step 1): the creator's document base URL when the initial
//! about:blank was made ("create a new browsing context and document" step
//! 5.2), the initiator's when a navigation made it ("navigate" step 22.5).
//! import.meta.url is that base URL (HostGetImportMetaProperties), and every
//! import resolves against it. A creator whose own base URL is about:blank
//! hands on about:blank: a relative specifier then resolves to failure (a
//! TypeError), and import.meta.url is "about:blank" - not "".
//!
//! The three-browser probe (tmp/probes/frames1/pages/mb.html; Chrome 157 and
//! 158, Firefox 161, Safari 27.0.1; 2026-11-30): with a page at an http URL,
//! all three give an about:blank frame's and a srcdoc frame's inline module
//! the creator's base URL - the snapshot taken when the frame's document was
//! made or navigated - as import.meta.url, and resolve static imports and
//! import.meta.resolve() against it; Chrome and Firefox resolve import()
//! against it too (Safari alone against the parent's live base).
const std = @import("std");
const browser_mod = @import("browser");
const engine = @import("engine");

fn run(browser: *browser_mod.Browser, source: []const u8) !void {
    const result = try browser.evaluateScript(source);
    result.release();
}

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const result = try browser.evaluateScript(source);
    defer result.release();
    return engine.toBoolean(browser.getRealm().?, result.borrow());
}

/// Turn the loop until `source` is true: the condition, never wall time.
fn waitFor(browser: *browser_mod.Browser, source: []const u8) !void {
    for (0..3000) |_| {
        if (try truthy(browser, source)) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    std.debug.print("timed out waiting for: {s}\n", .{source});
    return error.TimedOut;
}

fn makeBrowser(base_url: []const u8) !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = base_url });
    return browser;
}

/// The module's report: its import.meta.url, import.meta.resolve() of a
/// relative specifier and - when that specifier cannot resolve, so nothing
/// is fetched - the outcome of import() of it, as "meta|resolve|import".
const module_source =
    \\const read = f => { try { return String(f()); } catch (e) { return 'threw ' + e.name; } };
    \\const meta = import.meta.url;
    \\const resolved = read(() => import.meta.resolve('./x.js'));
    \\const outcome = resolved.startsWith('threw') ? import('./x.js').then(() => 'loaded', e => 'rejected ' + e.name) : Promise.resolve('not imported');
    \\outcome.then(o => { parent.report = meta + '|' + resolved + '|' + o; });
;

/// An initial about:blank frame (no src), its inline module inserted by the
/// page.
fn initialAboutBlankFrame(browser: *browser_mod.Browser) !void {
    const source = try std.mem.concat(std.testing.allocator, u8, &.{
        \\(() => {
        \\  globalThis.report = null;
        \\  const frame = document.createElement('iframe');
        \\  document.body.append(frame);
        \\  const script = frame.contentDocument.createElement('script');
        \\  script.type = 'module';
        \\  script.textContent =
        ,
        "`" ++ module_source ++ "`;",
        \\
        \\  frame.contentDocument.body.append(script);
        \\})();
        \\0;
    });
    defer std.testing.allocator.free(source);
    try run(browser, source);
    try waitFor(browser, "globalThis.report !== null");
}

/// An about:srcdoc frame whose inline module is in its srcdoc.
fn srcdocFrame(browser: *browser_mod.Browser) !void {
    const source = try std.mem.concat(std.testing.allocator, u8, &.{
        \\(() => {
        \\  globalThis.report = null;
        \\  const frame = document.createElement('iframe');
        \\  frame.srcdoc = '<script type=module>' +
        ,
        "`" ++ module_source ++ "`",
        \\ + '<\/script>';
        \\  document.body.append(frame);
        \\})();
        \\0;
    });
    defer std.testing.allocator.free(source);
    try run(browser, source);
    try waitFor(browser, "globalThis.report !== null");
}

fn expectReport(browser: *browser_mod.Browser, want: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    const got = try page.evaluateScriptToString("String(globalThis.report)", std.testing.allocator);
    defer std.testing.allocator.free(got);
    try std.testing.expectEqualStrings(want, got);
}

/// A page whose base URL is about:blank (a top-level about:blank, which
/// no creator gave a base URL): its frames' about base URL is about:blank.
const about_blank_report = "about:blank|threw TypeError|rejected TypeError";
const http_report = "https://example.test/dir/page.html|https://example.test/dir/x.js|not imported";

fn aboutBlankCreatorInitial() !void {
    const browser = try makeBrowser("about:blank");
    defer browser.deinit();
    try initialAboutBlankFrame(browser);
    try expectReport(browser, about_blank_report);
}

fn aboutBlankCreatorSrcdoc() !void {
    const browser = try makeBrowser("about:blank");
    defer browser.deinit();
    try srcdocFrame(browser);
    try expectReport(browser, about_blank_report);
}

fn httpCreatorInitial() !void {
    const browser = try makeBrowser("https://example.test/dir/page.html");
    defer browser.deinit();
    try initialAboutBlankFrame(browser);
    try expectReport(browser, http_report);
}

fn httpCreatorSrcdoc() !void {
    const browser = try makeBrowser("https://example.test/dir/page.html");
    defer browser.deinit();
    try srcdocFrame(browser);
    try expectReport(browser, http_report);
}

fn onThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        fn run(result: *anyerror!void) void {
            result.* = body();
        }
    };
    var result: anyerror!void = {};
    const thread = try std.Thread.spawn(.{}, Run.run, .{&result});
    thread.join();
    try result;
}

test "an initial about:blank frame's inline module takes its creator's about:blank base URL" {
    try onThread(aboutBlankCreatorInitial);
}

test "an about:srcdoc frame's inline module takes its creator's about:blank base URL" {
    try onThread(aboutBlankCreatorSrcdoc);
}

test "an initial about:blank frame's inline module takes its creator's http base URL" {
    try onThread(httpCreatorInitial);
}

test "an about:srcdoc frame's inline module takes its creator's http base URL" {
    try onThread(httpCreatorSrcdoc);
}
