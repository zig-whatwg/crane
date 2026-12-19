//! A document can write into an about:blank document that shares its opaque
//! origin (GitHub #628, [ruling opq1-1]).
//!
//! HTML "create a new browsing context and document" steps 5.1 and 7 give an
//! initial about:blank document its creator's origin - opaque or not - unless
//! its creation sandboxing flags have the sandboxed origin flag ("determining
//! the origin" step 1: a NEW opaque origin). So a frame sandboxed with
//! `allow-popups-to-escape-sandbox` but not `allow-same-origin` shares its
//! opaque origin with the about:blank popup it opens, and a data: page with
//! its about:blank iframe. "The document open steps" step 4 then lets the
//! creator write: "If document's origin is not same origin to entryDocument's
//! origin, throw a SecurityError" - and HTML "same origin" step 1 says the
//! same opaque origin IS same origin.
//!
//! Crane gave these documents the right origin (they share one OriginRecord)
//! but compared the two documents' serialized origins at step 4, and every
//! opaque origin serializes as "null": the write threw SecurityError.
//!
//! Measured 2026-12-19 (wpt-results/lanes/opq1/probes, chrome.out,
//! firefox.out, safari.out): in Chrome 159, Firefox 161 and Safari 27.3 a
//! frame with sandbox="allow-scripts allow-popups
//! allow-popups-to-escape-sandbox" reads its popup's document, writes into it,
//! and the popup reads its opener's document; the popup's own document is not
//! sandboxed (its form submission navigates it). Without
//! allow-popups-to-escape-sandbox the popup inherits the frame's flags and
//! all three give it a new opaque origin: the frame cannot reach it.
//! Blink, WebKit and Gecko compare opaque origins by identity at step 4
//! (SecurityOrigin::IsSameOriginWith, SecurityOrigin::isSameOriginAs,
//! BasePrincipal::FastEquals).
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const dom = @import("dom");
const html = @import("html");
const browser_mod = @import("browser");

const Browser = browser_mod.Browser;
const BrowsingContext = html.BrowsingContext;

fn open(markup: []const u8, base_url: []const u8) !*Browser {
    const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(markup, .{ .base_url = base_url });
    return browser;
}

/// `source`'s completion in the top page, as a string: OWNED.
fn evaluate(browser: *Browser, source: []const u8) ![]u8 {
    const page = browser.current_context orelse return error.NoPage;
    return page.evaluateScriptToString(source, testing.allocator);
}

/// Turn the loop until the top page's `report` is set; it, OWNED.
fn report(browser: *Browser) ![]u8 {
    var turns: usize = 0;
    while (turns < 500) : (turns += 1) {
        const value = try evaluate(browser, "String(globalThis.report)");
        if (!std.mem.eql(u8, value, "undefined")) return value;
        testing.allocator.free(value);
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOut;
}

/// The top page's tab.
fn hostTab(browser: *Browser) !*BrowsingContext {
    const realm = browser.getRealm() orelse return error.NoPage;
    const record = realm.getRealm() orelse return error.NoPage;
    const window: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return error.NoPage));
    return dom.browser_state.browsingContextOf(window) orelse error.NoPage;
}

/// The one popup's tab: the top-level traversable that is not the host's.
fn popupTab(browser: *Browser) !*BrowsingContext {
    const host = try hostTab(browser);
    var ids: [8]u64 = undefined;
    const count = browser.traversableIds(&ids);
    const navigables = dom.browser_state.existingNavigablesIn(browser.scope) orelse return error.NoPopup;
    for (ids[0..@min(count, ids.len)]) |id| {
        if (id == host.id) continue;
        const bc = navigables.byId(id) orelse continue;
        if (bc.parent == null and !bc.is_closed) return bc;
    }
    return error.NoPopup;
}

fn activeDocument(bc: *BrowsingContext) !*runtime.Instance {
    return @ptrCast(@alignCast(bc.getActiveDocument() orelse return error.NoDocument));
}

/// The frame's script: open an about:blank popup, read it, write a script
/// into it that reads its opener back, and post what it saw to the top page.
const frame_script =
    \\const r = {};
    \\const w = window.open();
    \\try { r.url = w.document.URL; } catch (e) { r.url = e.name; }
    \\try { r.origin = w.origin; } catch (e) { r.origin = e.name; }
    \\try {
    \\  w.document.write(`<script>opener.seen = [self.origin, (() => { try { return opener.document.URL; } catch (e) { return e.name; } })()].join(' ');</scr` + `ipt>`);
    \\  w.document.close();
    \\  r.write = 'ok';
    \\} catch (e) { r.write = e.name; }
    \\r.seen = String(self.seen);
    \\parent.postMessage(JSON.stringify(r), '*');
;

fn sandboxedFramePage(comptime sandbox: []const u8) []const u8 {
    return "<!doctype html><body><script>addEventListener('message', e => { globalThis.report = e.data; });</script>" ++
        "<iframe sandbox='" ++ sandbox ++ "' srcdoc=\"<script>" ++ frame_script ++ "</script>\"></iframe>";
}

test "a sandboxed frame whose popups escape its sandbox writes into its about:blank popup, which has the frame's own opaque origin and no sandbox" {
    const browser = try open(sandboxedFramePage("allow-scripts allow-popups allow-popups-to-escape-sandbox"), "http://opq1.test/top");
    defer browser.deinit();
    const seen = try report(browser);
    defer testing.allocator.free(seen);
    // The frame reads and writes the popup's document, and the popup's
    // script reads the frame's: one opaque origin, both ways.
    try testing.expectEqualStrings(
        \\{"url":"about:blank","origin":"null","write":"ok","seen":"null about:srcdoc"}
    , seen);

    // The popup's document has the frame's very origin (one record) and an
    // empty active sandboxing flag set: allow-popups-to-escape-sandbox
    // leaves the sandbox propagates flag unset, so its popup sandboxing flag
    // set is empty ("the rules for choosing a navigable" step 8.9).
    const host = try hostTab(browser);
    if (host.children.items.len != 1) return error.NoFrame;
    const frame_document = try activeDocument(host.children.items[0]);
    const popup_document = try activeDocument(try popupTab(browser));
    const frame_origin = dom.document_origin.record(frame_document) orelse return error.NoOrigin;
    try testing.expect(frame_origin.isOpaque());
    try testing.expect(dom.document_origin.record(popup_document) == frame_origin);
    try testing.expect(dom.document_scripts.activeSandboxingFlags(popup_document).isEmpty());
}

test "a sandboxed frame whose popups inherit its sandbox cannot reach its about:blank popup, which has a new opaque origin and the frame's flags" {
    const browser = try open(sandboxedFramePage("allow-scripts allow-popups"), "http://opq1.test/top");
    defer browser.deinit();
    const seen = try report(browser);
    defer testing.allocator.free(seen);
    try testing.expectEqualStrings(
        \\{"url":"SecurityError","origin":"SecurityError","write":"SecurityError","seen":"undefined"}
    , seen);

    // "Determining the origin" step 1: the sandboxed origin flag gives the
    // popup's document a new opaque origin, and its flags are the frame's.
    const host = try hostTab(browser);
    if (host.children.items.len != 1) return error.NoFrame;
    const frame_document = try activeDocument(host.children.items[0]);
    const popup_document = try activeDocument(try popupTab(browser));
    const frame_origin = dom.document_origin.record(frame_document) orelse return error.NoOrigin;
    const popup_origin = dom.document_origin.record(popup_document) orelse return error.NoOrigin;
    try testing.expect(popup_origin.isOpaque());
    try testing.expect(popup_origin != frame_origin);
    const flags = dom.document_scripts.activeSandboxingFlags(popup_document);
    try testing.expect(flags.origin and flags.forms and flags.propagates_to_auxiliary and !flags.scripts and !flags.auxiliary_navigation);
}

test "a data: page writes into its about:blank iframe, which has the page's opaque origin" {
    const browser = try open("<!doctype html><body>", "data:text/html,x");
    defer browser.deinit();
    const result = try evaluate(browser,
        \\(() => {
        \\  const f = document.createElement('iframe');
        \\  document.body.append(f);
        \\  try {
        \\    f.contentDocument.write('<p id=x>written</p>');
        \\    f.contentDocument.close();
        \\    return [self.origin, f.contentWindow.origin, f.contentDocument.getElementById('x').textContent].join(' ');
        \\  } catch (e) { return e.name; }
        \\})()
    );
    defer testing.allocator.free(result);
    try testing.expectEqualStrings("null null written", result);
}
