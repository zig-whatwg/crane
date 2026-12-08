//! Lane blank1 (GH #212): a navigable's FIRST navigation, to a URL that
//! matches about:blank, commits synchronously - in the call or task that
//! navigates - as Chrome, Firefox and Safari do, though HTML's navigate
//! commits from a later task ("in parallel"):
//! - Chrome: content/renderer/render_frame_impl.cc RenderFrameImpl::
//!   BeginNavigation, should_do_synchronous_about_blank_navigation ->
//!   SynchronouslyCommitAboutBlankForBug778318 (crbug.com/40184245);
//! - Firefox: docshell/base/nsDocShell.cpp DoURILoad ->
//!   ShouldDoInitialAboutBlankSyncLoad -> CompleteInitialAboutBlankLoad
//!   (bug 543435, Firefox 148);
//! - WebKit: Source/WebCore/loader/PolicyChecker.cpp checkNavigationPolicy
//!   (isInitialEmptyDocumentLoad) and DocumentLoader.cpp maybeLoadEmpty.
//! The document it commits is still the initial about:blank in all three.
//! Navigations that are not a navigable's first - iframe insertion and
//! window.open's about:blank count as the first - stay asynchronous in
//! Chrome and Firefox, and here.
//!
//! Each test runs a Browser on a thread of its own, on
//! std.testing.allocator (a leak fails it).
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const helpers = @import("edges_node_holders_helpers.zig");
const onFreshThread = helpers.onFreshThread;
const settle = @import("loop_settle.zig").settle;

fn open(markup: []const u8) !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(markup, .{ .base_url = "http://example.test/top" });
    return browser;
}

fn run(browser: *browser_mod.Browser, source: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    page.runScript(source) catch |err| {
        std.debug.print("script failed: {s}\n", .{source});
        return err;
    };
}

/// `source`'s completion, as a string, equals `expected`.
fn expectValue(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    const got = try page.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    if (std.mem.eql(u8, got, expected)) return;
    std.debug.print("{s}\n  expected: {s}\n  got:      {s}\n", .{ source, expected, got });
    return error.TestUnexpectedResult;
}

// ---------------------------------------------------------------------------
// The first navigation of a new popup, to about:blank: synchronous.
// ---------------------------------------------------------------------------

fn linkCommitsBeforeClickReturns() !void {
    const browser = try open("<!doctype html><body>");
    defer browser.deinit();
    // The link's popup is made and navigated inside click() (follow the
    // hyperlink -> choose a navigable -> navigate): when click() returns it
    // shows the committed document, completely loaded.
    try run(browser,
        \\const a = document.createElement('a');
        \\a.target = 'p'; a.href = 'about:blank?q#f';
        \\document.body.append(a); a.click();
        \\globalThis.w = window.open('', 'p');
        \\globalThis.seen = [w.document.URL, w.document.readyState].join(' ');
    );
    try expectValue(browser, "seen", "about:blank?q#f complete");
    // Its referrer is the request's, the page's policy applied to it
    // (strict-origin-when-cross-origin toward about:blank's opaque origin) -
    // not Chrome's initiator URL (no majority: golden rule 2, the spec).
    try expectValue(browser, "w.document.referrer", "http://example.test/");
    try settle(browser);
}

test "a link aimed at a new window commits about:blank before click() returns" {
    try onFreshThread(linkCommitsBeforeClickReturns);
}

/// A form aimed at a new popup, `method`, action about:blank: the popup is
/// chosen at submission; its navigation runs from the planned navigation's
/// task and commits in it - before a 0 ms timer queued after submit(), with
/// the initial document's unload and the new document's load in between.
fn formCommitsInItsTask(comptime method: []const u8) !void {
    const browser = try open("<!doctype html><body>");
    defer browser.deinit();
    try run(browser,
        \\const f = document.createElement('form');
        \\f.target = 'p'; f.action = 'about:blank'; f.method = '
    ++ method ++
        \\';
        \\document.body.append(f); f.submit();
        \\globalThis.w = window.open('', 'p');
        \\const initial = w.document;
        \\globalThis.log = [];
        \\for (const type of ['pagehide', 'unload', 'DOMContentLoaded', 'load', 'pageshow'])
        \\  w.addEventListener(type, () => log.push(type));
        \\setTimeout(() => log.push('timer: new document ' + (w.document !== initial)), 0);
    );
    try settle(browser);
    try expectValue(browser, "log.join()", "pagehide,unload,DOMContentLoaded,load,pageshow,timer: new document true");
}

test "a GET form aimed at a new window commits about:blank in its planned navigation's task" {
    try onFreshThread(struct {
        fn f() !void {
            try formCommitsInItsTask("get");
        }
    }.f);
}

test "a POST form aimed at a new window commits about:blank in its planned navigation's task" {
    try onFreshThread(struct {
        fn f() !void {
            try formCommitsInItsTask("post");
        }
    }.f);
}

fn committedDocumentIsInitial() !void {
    const browser = try open("<!doctype html><body>");
    defer browser.deinit();
    try run(browser,
        \\const a = document.createElement('a');
        \\a.target = 'p'; a.href = 'about:blank';
        \\document.body.append(a); a.click();
        \\globalThis.w = window.open('', 'p');
    );
    // Whatever the loop still had to run has run: an asynchronous commit
    // would be done by now too.
    try settle(browser);
    // Still the initial about:blank: the navigation API has entries and
    // events disabled for it, and a navigation from it - a fragment one, with
    // no fetch - is a replace that fires no navigate event.
    try expectValue(browser, "w.document.URL + ' ' + String(w.navigation.currentEntry)", "about:blank null");
    try run(browser,
        \\globalThis.navigates = 0;
        \\w.navigation.addEventListener('navigate', () => navigates++);
        \\w.location.href = 'about:blank#second';
        \\globalThis.after = [w.location.href, w.history.length, navigates].join(' ');
    );
    try expectValue(browser, "after", "about:blank#second 1 0");
    try settle(browser);
}

test "the document a first navigation to about:blank commits is still the initial about:blank" {
    try onFreshThread(committedDocumentIsInitial);
}

// ---------------------------------------------------------------------------
// Not a first navigation, or not about:blank: asynchronous, as before.
// ---------------------------------------------------------------------------

/// `setup` makes `globalThis.w` (a window) whose next navigation is not its
/// first, then navigates it to about:blank: when the call returns, the
/// window still shows the document it had; the navigation commits later.
fn staysAsynchronous(comptime setup: []const u8) !void {
    const browser = try open("<!doctype html><body>");
    defer browser.deinit();
    try run(browser, setup ++
        \\
        \\const before = w.document;
        \\w.location.href = 'about:blank';
        \\globalThis.same = w.document === before;
        \\globalThis.before = before;
    );
    try expectValue(browser, "same", "true");
    try settle(browser);
    try expectValue(browser, "w.document !== before", "true");
}

test "window.open('') then location = about:blank commits later" {
    try onFreshThread(struct {
        fn f() !void {
            try staysAsynchronous("globalThis.w = window.open('', 'q');");
        }
    }.f);
}

test "window.open('about:blank#x') then location = about:blank commits later" {
    try onFreshThread(struct {
        fn f() !void {
            try staysAsynchronous("globalThis.w = window.open('about:blank#x', 'q');");
        }
    }.f);
}

test "an iframe with no src, then location = about:blank, commits later" {
    try onFreshThread(struct {
        fn f() !void {
            try staysAsynchronous(
                \\const frame = document.createElement('iframe');
                \\document.body.append(frame);
                \\globalThis.w = frame.contentWindow;
            );
        }
    }.f);
}

test "a popup whose first navigation is in flight, then location = about:blank, commits later" {
    try onFreshThread(struct {
        fn f() !void {
            try staysAsynchronous(
                \\const url = URL.createObjectURL(new Blob(['<p>x'], { type: 'text/html' }));
                \\globalThis.w = window.open(url, 'q');
            );
        }
    }.f);
}

fn srcAboutBlankStaysAsynchronous() !void {
    const browser = try open("<!doctype html><body>");
    defer browser.deinit();
    try run(browser,
        \\const frame = document.createElement('iframe');
        \\document.body.append(frame);
        \\globalThis.before = frame.contentDocument;
        \\frame.src = 'about:blank';
        \\globalThis.same = frame.contentDocument === before;
        \\globalThis.frame = frame;
    );
    try expectValue(browser, "same", "true");
    try settle(browser);
    try expectValue(browser, "frame.contentDocument !== before", "true");
}

test "an iframe with no src, then src = about:blank, commits later" {
    try onFreshThread(srcAboutBlankStaysAsynchronous);
}

fn otherAboutUrlStaysAsynchronous(comptime href: []const u8) !void {
    const browser = try open("<!doctype html><body>");
    defer browser.deinit();
    try run(browser,
        \\const a = document.createElement('a');
        \\a.target = 'p'; a.href = '
    ++ href ++
        \\';
        \\document.body.append(a); a.click();
        \\globalThis.seen = window.open('', 'p').document.URL;
    );
    try expectValue(browser, "seen", "about:blank");
    try settle(browser);
}

test "a link to about:srcdoc aimed at a new window does not commit before click() returns" {
    try onFreshThread(struct {
        fn f() !void {
            try otherAboutUrlStaysAsynchronous("about:srcdoc");
        }
    }.f);
}

test "a link to about:foo aimed at a new window does not commit before click() returns" {
    try onFreshThread(struct {
        fn f() !void {
            try otherAboutUrlStaysAsynchronous("about:foo");
        }
    }.f);
}

// ---------------------------------------------------------------------------
// HTML "shared attribute processing steps for iframe and frame elements"
// step 4 (D4): about:blank?foo on initial insertion updates the initial
// about:blank's URL (URL and history update steps), no navigation.
// ---------------------------------------------------------------------------

fn insertionUpdatesUrl() !void {
    const browser = try open("<!doctype html><body>");
    defer browser.deinit();
    try run(browser,
        \\const q = document.createElement('iframe'); q.src = 'about:blank?foo'; document.body.append(q);
        \\const h = document.createElement('iframe'); h.src = 'about:blank#foo'; document.body.append(h);
        \\globalThis.seen = [q.contentWindow.location.search, h.contentWindow.location.hash, q.contentDocument.URL].join(' ');
    );
    try expectValue(browser, "seen", "?foo #foo about:blank?foo");
    try settle(browser);
}

test "an iframe inserted with src about:blank?foo shows about:blank?foo at once" {
    try onFreshThread(insertionUpdatesUrl);
}

// ---------------------------------------------------------------------------
// D5 ([ruling blank1-1]): a GET form's "mutate action URL" for about:, as for
// the schemes HTML lists - the query, empty here, is set, so the URL keeps
// its "?". All three browsers set the query for every scheme but mailto and
// javascript (Blink form_submission.cc FormSubmission::Create, Gecko
// HTMLFormSubmission.cpp FSURLEncoded::GetEncodedSubmission, WebKit
// FormSubmission.cpp FormSubmission::requestURL); Chrome 157 and Firefox 161
// commit about:blank? (lane blank1's probe).
// ---------------------------------------------------------------------------

fn emptyGetFormSetsItsQuery() !void {
    const browser = try open("<!doctype html><body>");
    defer browser.deinit();
    try run(browser,
        \\const f = document.createElement('form');
        \\f.target = 'p'; f.action = 'about:blank';
        \\document.body.append(f); f.submit();
        \\globalThis.w = window.open('', 'p');
    );
    try settle(browser);
    try expectValue(browser, "w.document.URL", "about:blank?");
}

test "a GET form with no fields aimed at about:blank navigates to about:blank?" {
    try onFreshThread(emptyGetFormSetsItsQuery);
}

/// A GET form with a field (a=b), its action `action_script`'s value, aimed
/// at a same-origin frame that shows a srcdoc document: the URL its
/// navigation goes to, as the frame's navigate event names it
/// (destination.url, which the test then cancels), is the action with the
/// form's query.
fn formNavigatesWithItsQuery(comptime action_script: []const u8) !void {
    const browser = try open(
        \\<!doctype html><body>
        \\<iframe name=t srcdoc="<p>t"></iframe>
    );
    defer browser.deinit();
    try settle(browser);
    try run(browser, "globalThis.action = " ++ action_script ++ ";" ++
        \\
        \\const frame = document.querySelector('iframe');
        \\globalThis.destination = 'none';
        \\frame.contentWindow.navigation.addEventListener('navigate', (e) => {
        \\  destination = e.destination.url; e.preventDefault();
        \\});
        \\const f = document.createElement('form');
        \\f.target = 't'; f.action = action;
        \\const input = document.createElement('input');
        \\input.name = 'a'; input.value = 'b'; f.append(input);
        \\document.body.append(f); f.submit();
    );
    try settle(browser);
    try expectValue(browser, "destination === action + '?a=b' || destination", "true");
}

test "a GET form's data: action gets the form's query" {
    try onFreshThread(struct {
        fn f() !void {
            try formNavigatesWithItsQuery("'data:text/html,x'");
        }
    }.f);
}

test "a GET form's blob: action gets the form's query" {
    try onFreshThread(struct {
        fn f() !void {
            try formNavigatesWithItsQuery("URL.createObjectURL(new Blob(['x'], { type: 'text/html' }))");
        }
    }.f);
}

fn javascriptActionKeepsItsUrl() !void {
    const browser = try open(
        \\<!doctype html><body>
        \\<iframe name=t srcdoc="<p>t"></iframe>
    );
    defer browser.deinit();
    try settle(browser);
    // "javascript: ... Get action URL": the script runs as written - with
    // the query appended it would end in "?a=b", a syntax error.
    try run(browser,
        \\globalThis.ran = false;
        \\const f = document.createElement('form');
        \\f.target = 't'; f.action = 'javascript:parent.ran = true';
        \\const input = document.createElement('input');
        \\input.name = 'a'; input.value = 'b'; f.append(input);
        \\document.body.append(f); f.submit();
    );
    try settle(browser);
    try expectValue(browser, "ran", "true");
}

test "a GET form's javascript: action keeps its URL" {
    try onFreshThread(javascriptActionKeepsItsUrl);
}
