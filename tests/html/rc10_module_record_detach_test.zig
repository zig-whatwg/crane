//! A detached realm's module records are no roots (lane rc10, fix 1).
//!
//! A module script's record is the adapter's Global<Module>, and a
//! SourceTextModule keeps its module environment, whose chain ends in its
//! realm's native context: held strongly after the realm's detach, every
//! module script of a removed frame, a closed popup or a navigated-away page
//! kept that realm - and everything its module scope named - for as long as
//! its Browser lived. WPT's bug-finding handle gate found it as five
//! baselined retentions (popups-crash, cross-piping2, the ReadableStream
//! cross-realm crashtests: tools/wpt_handle_leaks_baseline.txt), each a
//! (Global handles) -> SourceTextModule path in a heap snapshot.
//!
//! Blink drops a context's module map when it disposes the context
//! (LocalWindowProxy::DisposeContext -> ScriptState::DisposePerContextData,
//! whose per-context data holds the Modulator), and its module records are
//! traced references; here a detached realm's records go weak, as its
//! intrinsics and its tagged handles do, so a module lives exactly as long as
//! script reaches it.
const std = @import("std");
const browser_mod = @import("browser");
const engine = @import("engine");

fn run(browser: *browser_mod.Browser, source: []const u8) !void {
    const result = try browser.evaluateScript(source);
    result.release();
}

fn expectTrue(browser: *browser_mod.Browser, source: []const u8) !void {
    const result = try browser.evaluateScript(source);
    defer result.release();
    if (!engine.toBoolean(browser.getRealm().?, result.borrow())) {
        std.debug.print("false: {s}\n", .{source});
        return error.TestUnexpectedResult;
    }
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

/// A frame whose document runs an inline module script, then is removed.
/// `keep` names what the page keeps of the frame's module afterwards.
fn moduleFrameCycle(browser: *browser_mod.Browser, keep: []const u8) !void {
    try run(browser,
        \\(() => {
        \\  const frame = document.createElement('iframe');
        \\  document.body.append(frame);
        \\  const doc = frame.contentDocument;
        \\  const script = doc.createElement('script');
        \\  script.type = 'module';
        \\  script.textContent = 'const page = parent; window.moduleRan = true; window.metaUrl = () => import.meta.url; export {};';
        \\  doc.body.append(script);
        \\  globalThis.pendingFrame = frame;
        \\})();
        \\0;
    );
    _ = try browser.runEventLoopBlocking(20);
    try expectTrue(browser, "pendingFrame.contentWindow.moduleRan === true");
    const source = try std.mem.concat(std.testing.allocator, u8, &.{ keep, "; pendingFrame.remove(); pendingFrame = null; 0" });
    defer std.testing.allocator.free(source);
    try run(browser, source);
    _ = try browser.runEventLoopBlocking(20);
    try collect(browser);
}

fn makeBrowser() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(std.testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "about:blank" });
    return browser;
}

fn removedFramesEnd() !void {
    const browser = try makeBrowser();
    defer browser.deinit();
    // Warm the utility contexts before comparing the live native realm count.
    try moduleFrameCycle(browser, "0");
    const before = engine.heapStatistics(browser.getAgent().?).realm_count;
    for (0..6) |_| try moduleFrameCycle(browser, "0");
    const after = engine.heapStatistics(browser.getAgent().?).realm_count;
    try std.testing.expectEqual(before, after);
}

fn reachedModuleLives() !void {
    const browser = try makeBrowser();
    defer browser.deinit();
    // The page keeps a function of the frame's module: the module, its
    // record and its realm live on, and import.meta - made only now, after
    // the detach and the collections - still answers the module's URL.
    try moduleFrameCycle(browser, "globalThis.heldMetaUrl = pendingFrame.contentWindow.metaUrl");
    const page = browser.current_context orelse return error.NoPage;
    const meta = try page.evaluateScriptToString("(() => { try { return typeof heldMetaUrl() + ':' + heldMetaUrl(); } catch (e) { return 'threw:' + e; } })()", std.testing.allocator);
    defer std.testing.allocator.free(meta);
    // A string: the adapter still finds the module's record (a record it
    // could not find makes no url at all). Its value is the module script's
    // base URL (HTML HostGetImportMetaProperties), which the record keeps
    // after the frame's document is destroyed (lane smallrt1): the inline
    // module's base URL is its document's - the frame's initial about:blank,
    // whose about base URL is its creator's base URL, this page's
    // about:blank ("create a new browsing context and document" step 5.2;
    // the fallback base URL step 1). Lane frames1's ruling frames1-2: the
    // spec's value, not the "" the host gave before.
    if (!std.mem.eql(u8, meta, "string:about:blank")) {
        std.debug.print("import.meta.url of the removed frame's module: {s}\n", .{meta});
        return error.TestUnexpectedResult;
    }
    // Let go of it: the realm goes too.
    const held = engine.heapStatistics(browser.getAgent().?).realm_count;
    try run(browser, "heldMetaUrl = null; 0");
    try collect(browser);
    const after = engine.heapStatistics(browser.getAgent().?).realm_count;
    if (after >= held) {
        std.debug.print("native contexts: {d} while the module was held, {d} after it was let go\n", .{ held, after });
        return error.RealmKept;
    }
}

/// The host's page is replaced, as the WPT runner replaces it between files
/// (Browser.navigateWithOptions: the old Context's deinit ENDS its realm - a
/// top-level page is no realm's child, so nothing detaches it), and its
/// module script's scope names its document: the document keeps its module
/// map, which kept the record strongly - a cycle through a root.
fn navigationCycle(browser: *browser_mod.Browser) !void {
    try browser.navigateWithOptions("about:blank", .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><script type=module>const d = document; window.moduleRan = d !== null; export {};</script></body>", .{ .base_url = "about:blank" });
    _ = try browser.runEventLoopBlocking(20);
    try expectTrue(browser, "window.moduleRan === true");
    try collect(browser);
}

fn navigatedPagesEnd() !void {
    const browser = try makeBrowser();
    defer browser.deinit();
    try navigationCycle(browser);
    try navigationCycle(browser);
    const before = engine.heapStatistics(browser.getAgent().?).realm_count;
    for (0..4) |_| try navigationCycle(browser);
    const after = engine.heapStatistics(browser.getAgent().?).realm_count;
    try std.testing.expectEqual(before, after);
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

test "a removed frame's module scripts let its realm go" {
    try onThread(removedFramesEnd);
}

test "a removed frame's module that the page still reaches keeps its record and its import.meta" {
    try onThread(reachedModuleLives);
}

test "a navigated-away page's module scripts let its ended realm go" {
    try onThread(navigatedPagesEnd);
}
