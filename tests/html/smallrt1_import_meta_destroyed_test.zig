//! import.meta of a module whose document was destroyed (lane smallrt1,
//! queue 35): HTML HostGetImportMetaProperties reads the module script's
//! base URL - the script the Module Record's [[HostDefined]] is - and
//! nothing of its document, so a module the page still reaches answers its
//! URL, and resolves against it, after its frame is gone.
//!
//! The three-browser probe (tests/wpt/crane/smallrt1-import-meta-after-
//! destroy.html; a frame's external and inline modules, the frame removed,
//! import.meta first touched after): Firefox 161 and Safari 27 answer the
//! module's URL (an inline module's: its document's base URL) and resolve
//! against it; Chrome 157 makes an empty import.meta (Blink's
//! HostGetImportMetaProperties returns early once the context has no
//! Modulator, bindings/core/v8/v8_initializer.cc). Crane follows the spec
//! and the majority - PENDING USER RULING smallrt1-1.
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

fn collect(browser: *browser_mod.Browser) !void {
    const Collect = struct {
        fn steps(data: ?*anyopaque) void {
            engine.requestGarbageCollection(@ptrCast(@alignCast(data.?)));
        }
    };
    for (0..3) |_| {
        try engine.runInRealm(browser.getRealm().?, Collect.steps, browser.getAgent().?);
        _ = try browser.runEventLoopBlocking(5);
    }
}

fn makeBrowser() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "https://example.test/dir/page.html" });
    return browser;
}

/// A frame whose document has a `<base>` and runs two module scripts, an
/// inline one and a fetched one (a data: URL); each hands the page functions
/// that touch import.meta only when called. The frame is then removed
/// (`destroy` "remove") or navigated away (`destroy` "navigate").
fn frameModules(browser: *browser_mod.Browser, comptime destroy: []const u8) !void {
    try run(browser,
        \\(() => {
        \\  globalThis.loaded = 0;
        \\  const frame = document.createElement('iframe');
        \\  document.body.append(frame);
        \\  const doc = frame.contentDocument;
        \\  const base = doc.createElement('base');
        \\  base.href = 'https://example.test/based/';
        \\  doc.head.append(base);
        \\  const inline = doc.createElement('script');
        \\  inline.type = 'module';
        \\  inline.textContent = 'parent.inlineUrl = () => import.meta.url; parent.inlineResolve = () => import.meta.resolve("./x.js"); parent.loaded++;';
        \\  doc.body.append(inline);
        \\  const fetched = doc.createElement('script');
        \\  fetched.type = 'module';
        \\  fetched.src = 'data:text/javascript,parent.fetchedUrl=()=>import.meta.url;parent.loaded++;';
        \\  doc.body.append(fetched);
        \\  globalThis.pendingFrame = frame;
        \\})();
        \\0;
    );
    try waitFor(browser, "globalThis.loaded === 2");
    if (comptime std.mem.eql(u8, destroy, "remove")) {
        try run(browser, "pendingFrame.remove(); pendingFrame = null; 0");
    } else {
        try run(browser, "pendingFrame.src = 'about:blank?next'; 0");
        try waitFor(browser, "pendingFrame.contentDocument && pendingFrame.contentDocument.URL === 'about:blank?next'");
    }
    _ = try browser.runEventLoopBlocking(20);
    try collect(browser);
}

const read_all =
    \\(() => {
    \\  const read = f => { try { const v = f(); return typeof v + ':' + v; } catch (e) { return 'threw:' + e.name; } };
    \\  return [read(inlineUrl), read(inlineResolve), read(fetchedUrl)].join(' ');
    \\})()
;

const want = "string:https://example.test/based/ string:https://example.test/based/x.js " ++
    "string:data:text/javascript,parent.fetchedUrl=()=>import.meta.url;parent.loaded++;";

fn expectMeta(browser: *browser_mod.Browser) !void {
    const page = browser.current_context orelse return error.NoPage;
    const got = try page.evaluateScriptToString(read_all, std.testing.allocator);
    defer std.testing.allocator.free(got);
    try std.testing.expectEqualStrings(want, got);
}

fn removedFrame() !void {
    const browser = try makeBrowser();
    defer browser.deinit();
    try frameModules(browser, "remove");
    try expectMeta(browser);
}

fn navigatedFrame() !void {
    const browser = try makeBrowser();
    defer browser.deinit();
    try frameModules(browser, "navigate");
    try expectMeta(browser);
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

test "a removed frame's modules answer import.meta.url and resolve() from their own base URL" {
    try onThread(removedFrame);
}

test "a navigated-away document's modules answer import.meta.url and resolve() from their own base URL" {
    try onThread(navigatedFrame);
}
