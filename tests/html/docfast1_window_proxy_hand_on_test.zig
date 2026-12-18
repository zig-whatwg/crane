//! A realm whose WindowProxy went on to a later realm writes nothing into the
//! later realm's global (lane docfast1, GitHub #556).
//!
//! Window's `document` is a cached accessor: V8 reads it from a private
//! property of the realm's own global OBJECT. Crane can reach that object only
//! through the realm's global PROXY (V8 >= 14 gives an embedder no handle to a
//! JSGlobalObject), and V8 stores a property set through a JSGlobalProxy on the
//! global object the proxy is attached to NOW (LookupIterator::GetStoreTarget,
//! src/objects/lookup-inl.h at V8 15.7.112.43). After a navigation hands the
//! frame's WindowProxy to the new realm, the old realm's Global() still answers
//! that proxy, so a write the old realm made through it - its end clearing its
//! cached document - landed on the NEW realm's global, and the frame's
//! `document` read undefined from then on, from its parent and from its own
//! script. tests/html/iframe_policy_container_oom_test found it at failing
//! allocation 247: out of memory, the old realm's detach could not make its
//! record and ended the realm at once.
//!
//! Here the old realm ends the way the host ends a realm that was detached
//! and is still live (a retired realm at its integration's end, a detach that
//! could not complete): engine.destroyWindowRealm on the detached realm. The
//! page keeps a function of the old realm, so the old context lives - a realm
//! the collector took ends without touching its global.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const engine = @import("engine");

fn onFreshThread(comptime exercise: fn () anyerror!void) !void {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            exercise() catch |err| {
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}

fn evaluate(browser: *browser_mod.Browser, source: []const u8) ![]u8 {
    const page = browser.current_context orelse return error.NoPage;
    return page.evaluateScriptToString(source, testing.allocator);
}

fn expect(browser: *browser_mod.Browser, source: []const u8, want: []const u8) !void {
    const seen = try evaluate(browser, source);
    defer testing.allocator.free(seen);
    try testing.expectEqualStrings(want, seen);
}

/// The platform object `source` evaluates to; script's reference is let go.
fn platformObject(browser: *browser_mod.Browser, source: []const u8) !*runtime.Instance {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.convertToPlatformObject(realm, held.borrow()) orelse error.NotAPlatformObject;
}

/// Turn the loop until `condition` (a script expression) is true.
fn waitFor(browser: *browser_mod.Browser, condition: []const u8) !void {
    for (0..500) |_| {
        const seen = try evaluate(browser, condition);
        defer testing.allocator.free(seen);
        if (std.mem.eql(u8, seen, "true")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.ConditionNeverMet;
}

/// What the frame's `document` is, read from the parent through the
/// WindowProxy and by the frame's own script (a contextual read in its realm).
const frame_document_reads =
    \\(() => {
    \\  const w = document.querySelector('iframe').contentWindow;
    \\  const seen = [];
    \\  const fromParent = w.document;
    \\  seen.push('parent: ' + (fromParent && fromParent.getElementById('two') ? 'the new document' : String(fromParent)));
    \\  const own = w.eval('document');
    \\  seen.push('own: ' + (own && own.getElementById('two') ? 'the new document' : String(own)));
    \\  seen.push('same: ' + (own === fromParent));
    \\  return seen.join(', ');
    \\})()
;

fn handedOnRealmEndsWithoutWritingTheNewGlobal() !void {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    const base_url = "http://127.0.0.1:65533/start";
    try browser.navigateWithOptions(base_url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><iframe srcdoc=\"<p id=one>one</p>\"></iframe></body>", .{ .base_url = base_url });
    try waitFor(browser, "!!(frames[0].document && frames[0].document.getElementById('one'))");

    // The frame's first realm, and a function of it that reads `document`
    // contextually; the page keeps the function, and with it the realm's
    // context.
    const iframe = try platformObject(browser, "document.querySelector('iframe')");
    const old_window = (try interfaces.HTMLIFrameElement.get_contentWindow(iframe)) orelse return error.NoWindow;
    const old_realm = old_window.ctx;
    try expect(browser, "globalThis.oldRealmDocument = frames[0].Function('return document'); 'kept'", "kept");

    // The frame navigates: a new Window behind the same WindowProxy, and the
    // old realm detached (HTMLIFrameElement settleRealmReplacement).
    try expect(browser, "document.querySelector('iframe').srcdoc = '<p id=two>two</p>'; 'navigating'", "navigating");
    try waitFor(browser, "!!(frames[0].document && frames[0].document.getElementById('two'))");
    const new_window = (try interfaces.HTMLIFrameElement.get_contentWindow(iframe)) orelse return error.NoWindow;
    try testing.expect(new_window != old_window);
    try testing.expect(new_window.ctx != old_realm);
    try expect(browser, frame_document_reads, "parent: the new document, own: the new document, same: true");
    // The old realm still reads its own document contextually: its global
    // object kept its cached document when the proxy went on.
    try expect(browser, "String(oldRealmDocument().getElementById('one') !== null && oldRealmDocument() !== frames[0].document)", "true");

    // The old realm ends while its context lives.
    engine.destroyWindowRealm(old_realm, .global_detached);

    // The frame's document is still its document, read either way.
    try expect(browser, frame_document_reads, "parent: the new document, own: the new document, same: true");
    try expect(browser, "delete globalThis.oldRealmDocument ? 'ok' : 'kept'", "ok");
}

test "a frame's realm whose WindowProxy went on ends without writing into the new realm's global: the frame still reads its document" {
    try onFreshThread(handedOnRealmEndsWithoutWritingTheNewGlobal);
}
