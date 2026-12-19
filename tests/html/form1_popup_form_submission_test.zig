//! Lane form1 (GH #207): a form's planned navigation goes to the navigable
//! its submission chose, from that navigable's own window, and navigates it
//! with the form document's state even once the form's frame is gone.
//!
//! HTML 4.10.22.3 "submit" step 22 chooses targetNavigable at submission -
//! "the rules for choosing a navigable" step 8 makes a new popup then - and
//! Blink queues the navigation on the TARGET frame (html_form_element.cc
//! HTMLFormElement::ScheduleFormSubmission posts FormSubmission::Navigate to
//! the target frame's scheduler, frame.cc Frame::ScheduleFormSubmission),
//! keeping the initiator's navigation state alive past its frame
//! (FormSubmission::Create's IssueKeepAliveHandle; content/browser/
//! renderer_host/navigation_state_keep_alive.h: "a navigation can outlive
//! its initiating frame") - [ruling gate1-2], [ruling form1-1]. Crane chose
//! when the task ran and queued it as an element task of the form, which a
//! removed frame never runs: referrer-policy/generic/inheritance/
//! popup-inheritance-form-submission.html then found a popup the test page
//! made itself.
//!
//! Each test runs a Browser on a thread of its own, on
//! std.testing.allocator (a leak fails it; freed memory is poisoned).
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const browser_mod = @import("browser");
const helpers = @import("edges_node_holders_helpers.zig");
const onFreshThread = helpers.onFreshThread;

fn open(markup: []const u8) !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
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

/// `source`'s completion as a string. OWNED by std.testing.allocator.
fn evaluate(browser: *browser_mod.Browser, source: []const u8) ![]u8 {
    const page = browser.current_context orelse return error.NoPage;
    return page.evaluateScriptToString(source, testing.allocator);
}

/// Turn the loop until `condition` is true; 5 s of turns at most.
fn until(browser: *browser_mod.Browser, condition: []const u8) !void {
    var waited: usize = 0;
    while (waited < 5_000) : (waited += 10) {
        const result = try evaluate(browser, condition);
        defer testing.allocator.free(result);
        if (std.mem.eql(u8, result, "true")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    std.debug.print("never true: {s}\n", .{condition});
    return error.ConditionNeverMet;
}

/// `condition` is true now; otherwise print `detail`'s value and fail.
fn expect(browser: *browser_mod.Browser, condition: []const u8, detail: []const u8) !void {
    const result = try evaluate(browser, condition);
    defer testing.allocator.free(result);
    if (std.mem.eql(u8, result, "true")) return;
    const shown = try evaluate(browser, detail);
    defer testing.allocator.free(shown);
    std.debug.print("expected: {s}\n  {s} = {s}\n", .{ condition, detail, shown });
    return error.TestUnexpectedResult;
}

const settle = @import("loop_settle.zig").settle;

// ---------------------------------------------------------------------------
// (b) The WPT file's shape: the frame submits a form aimed at a new popup and
// is removed in the same task.
// ---------------------------------------------------------------------------

/// A frame with `meta` in its head submits its form (target "p", action
/// about:blank) from its load event and has its container removed in that
/// task, as popup-inheritance-form-submission.html's frame does.
fn removedFrameSubmission(comptime meta: []const u8) !*browser_mod.Browser {
    const browser = try open(
        \\<!doctype html><body>
        \\<script>window.gone = () => document.getElementById('f').remove();</script>
        \\<iframe id=f srcdoc="
    ++ meta ++
        \\<body onload='document.forms[0].submit(); parent.gone()'><form action='about:blank' target='p'></form>"></iframe>
    );
    errdefer browser.deinit();
    try until(browser, "document.getElementById('f') === null");
    try settle(browser);
    try run(browser, "globalThis.w = window.open('', 'p');");
    return browser;
}

fn popupNavigatedWithTheRemovedFramesPolicy() !void {
    const browser = try removedFrameSubmission("<meta name=referrer content=no-referrer>");
    defer browser.deinit();
    // The popup is the one the frame's submission made - its opener went
    // with the frame - and the document the form's navigation made in it:
    // its referrer is the request's, which the frame's no-referrer policy
    // made empty. A popup the test page made would have the page as opener
    // and the page's URL as referrer.
    try expect(browser, "w.opener === null", "String(w.opener === window ? 'the test page' : w.opener)");
    try expect(browser, "w.document.referrer === ''", "w.document.referrer");
    // The form has no fields: "mutate action URL" leaves an empty query,
    // and the URL keeps its "?" ([ruling blank1-3]: all three browsers).
    try expect(browser, "w.location.href === 'about:blank?'", "w.location.href");
}

test "a form whose frame is removed in its submission's task navigates the popup it chose, with the frame's referrer policy" {
    try onFreshThread(popupNavigatedWithTheRemovedFramesPolicy);
}

fn popupNavigatedWithTheRemovedFramesDefaultPolicy() !void {
    const browser = try removedFrameSubmission("");
    defer browser.deinit();
    // The control: with the default policy (strict-origin-when-cross-origin)
    // the about:blank request's referrer is the frame's - a srcdoc
    // document's is its container document's URL - cut to its origin, the
    // target's origin being opaque.
    try expect(browser, "w.opener === null", "String(w.opener === window ? 'the test page' : w.opener)");
    try expect(browser, "w.document.referrer === 'http://example.test/'", "w.document.referrer");
}

test "a form whose frame is removed in its submission's task navigates the popup it chose, with the frame's default referrer" {
    try onFreshThread(popupNavigatedWithTheRemovedFramesDefaultPolicy);
}

// ---------------------------------------------------------------------------
// (d) Lifetime: the form's frame removed, its realm detached, collected and
// ended, all before the planned navigation's task runs.
// ---------------------------------------------------------------------------

/// The popup realm's event loop, swapped in while the frame submits: its
/// tasks are kept, in order, and handed to the real loop later. Everything
/// else goes to the real loop at once.
const HeldTasks = struct {
    real: runtime.EventLoop,
    tasks: std.ArrayList(runtime.EventLoopTask) = .empty,

    fn queueTask(context: *anyopaque, task: runtime.EventLoopTask) void {
        const self: *HeldTasks = @ptrCast(@alignCast(context));
        self.tasks.append(testing.allocator, task) catch @panic("out of memory holding a task");
    }
    fn queueMicrotask(context: *anyopaque, task: runtime.EventLoopMicrotask) void {
        const self: *HeldTasks = @ptrCast(@alignCast(context));
        self.real.queueMicrotask(task);
    }
    fn runMicrotasks(context: *anyopaque) void {
        const self: *HeldTasks = @ptrCast(@alignCast(context));
        self.real.runMicrotasks();
    }
    fn runOnce(context: *anyopaque) bool {
        const self: *HeldTasks = @ptrCast(@alignCast(context));
        return self.real.runOnce();
    }
    fn promiseAllocator(context: *anyopaque) std.mem.Allocator {
        const self: *HeldTasks = @ptrCast(@alignCast(context));
        return self.real.promiseAllocator();
    }
    const vtable: runtime.EventLoop.VTable = .{
        .queueTask = queueTask,
        .queueMicrotask = queueMicrotask,
        .runMicrotasks = runMicrotasks,
        .runOnce = runOnce,
        .promiseAllocator = promiseAllocator,
    };

    /// Hand every kept task to the real loop, in the order it came.
    fn release(self: *HeldTasks) void {
        for (self.tasks.items) |task| self.real.queueTask(task);
        self.tasks.deinit(testing.allocator);
        self.tasks = .empty;
    }
};

fn realmCount(browser: *browser_mod.Browser) !usize {
    const agent = browser.getAgent() orelse return error.NoAgent;
    return engine.heapStatistics(agent).realm_count;
}

fn formOutlivedByItsPlannedNavigation() !void {
    const browser = try open(
        \\<!doctype html><body>
        \\<iframe id=f srcdoc="<meta name=referrer content=no-referrer><form action='about:blank' target='p'></form>"></iframe>
    );
    defer browser.deinit();
    try until(browser, "(() => { const d = document.getElementById('f').contentDocument; return !!d && d.readyState === 'complete' && d.forms.length === 1; })()");
    // An existing popup named p: the navigation's task is queued on its
    // window, which the test holds back while the frame goes.
    try run(browser,
        \\globalThis.p = window.open('about:blank', 'p');
        \\globalThis.weak = new WeakRef(document.getElementById('f').contentDocument);
    );
    try settle(browser);
    try run(browser, "globalThis.first = p.document;");
    const popup_document = blk: {
        const value = try browser.evaluateScript("p.document");
        defer value.release();
        break :blk engine.convertToPlatformObject(browser.getRealm().?, value.borrow()) orelse return error.NoPopupDocument;
    };
    const popup_realm = popup_document.ctx;
    var held: HeldTasks = .{ .real = popup_realm.event_loop orelse return error.NoEventLoop };
    popup_realm.event_loop = .{ .ptr = &held, .vtable = &HeldTasks.vtable };
    var restored = false;
    defer if (!restored) {
        popup_realm.event_loop = held.real;
        held.release();
    };

    const before = try realmCount(browser);
    // The submission and the frame's removal, in one task.
    try run(browser,
        \\(() => {
        \\  const f = document.getElementById('f');
        \\  f.contentDocument.forms[0].submit();
        \\  f.remove();
        \\})();
    );
    popup_realm.event_loop = held.real;
    restored = true;
    std.debug.print("tasks held for the popup's window: {d}\n", .{held.tasks.items.len});

    // The frame's realm detaches at a task of its own; then nothing holds it,
    // the collector takes it and its end frees its document and form.
    var turns: usize = 0;
    while (turns < 20) : (turns += 1) {
        try settle(browser);
        try run(browser, "TestUtils.gc(); TestUtils.gc();");
        try settle(browser);
        const gone = try evaluate(browser, "weak.deref() === undefined");
        defer testing.allocator.free(gone);
        if (std.mem.eql(u8, gone, "true") and try realmCount(browser) < before) break;
    }
    const after = try realmCount(browser);
    std.debug.print("realms: {d} before the removal, {d} after the collection\n", .{ before, after });
    try expect(browser, "weak.deref() === undefined", "String(weak.deref())");
    try testing.expect(after < before);

    // Now the planned navigation's task runs.
    held.release();
    try settle(browser);
    try expect(browser, "p.document !== first", "p.document === first ? 'the first document' : 'another'");
    try expect(browser, "p.document.referrer === ''", "p.document.referrer");
}

test "a planned navigation whose form's realm ended before its task runs navigates its target, reading nothing freed" {
    try onFreshThread(formOutlivedByItsPlannedNavigation);
}

// ---------------------------------------------------------------------------
// (e) A later navigation of the target cancels the plan aimed at it.
// ---------------------------------------------------------------------------

fn laterNavigationOfThePopupCancelsThePlan() !void {
    const browser = try open(
        \\<!doctype html><body>
        \\<iframe id=f srcdoc="<meta name=referrer content=no-referrer><form action='about:blank' target='q'></form>"></iframe>
    );
    defer browser.deinit();
    try until(browser, "(() => { const d = document.getElementById('f').contentDocument; return !!d && d.readyState === 'complete' && d.forms.length === 1; })()");
    // The frame's form plans a navigation of a new popup q; in the same task
    // the page finds q (no navigation) and then navigates it itself. That
    // navigation's start cancels the plan aimed at q (Blink
    // FrameLoader::CancelProvisionalLoaderForNewNavigation ->
    // Frame::CancelFormSubmission): q ends at the page's navigation - its
    // referrer the page's, not the empty one the frame's policy gives.
    try run(browser,
        \\(() => {
        \\  document.getElementById('f').contentDocument.forms[0].submit();
        \\  globalThis.q = window.open('', 'q');
        \\  globalThis.initial = q.document;
        \\  window.open('about:blank', 'q');
        \\})();
    );
    try settle(browser);
    try expect(browser, "q.document !== initial", "q.document === initial ? 'the initial document' : 'another'");
    try expect(browser, "q.document.referrer !== ''", "JSON.stringify(q.document.referrer)");
}

test "a navigation of the popup a submission chose cancels the planned navigation aimed at it" {
    try onFreshThread(laterNavigationOfThePopupCancelsThePlan);
}

// ---------------------------------------------------------------------------
// (c) Unchanged: a frame's own submission, and plans aimed at other frames.
// ---------------------------------------------------------------------------

fn sameFrameSubmissions() !void {
    const browser = try open(
        \\<!doctype html><body>
        \\<iframe id=a name=a srcdoc="<form action='about:blank'></form>"></iframe>
        \\<iframe id=b name=b srcdoc="x"></iframe>
        \\<iframe id=c name=c srcdoc="x"></iframe>
    );
    defer browser.deinit();
    try until(browser, "['a', 'b', 'c'].every(id => { const d = document.getElementById(id).contentDocument; return !!d && d.URL === 'about:srcdoc' && d.readyState === 'complete'; }) && document.getElementById('a').contentDocument.forms.length === 1");
    try run(browser,
        \\globalThis.loads = { a: 0, b: 0, c: 0 };
        \\for (const id of ['a', 'b', 'c']) document.getElementById(id).addEventListener('load', () => loads[id]++);
        \\(() => {
        \\  const form = document.getElementById('a').contentDocument.forms[0];
        \\  // Two plans aimed at the form's own frame: the second replaces the first.
        \\  form.submit();
        \\  form.action = 'about:blank#second';
        \\  form.submit();
        \\  // Plans aimed at two other frames both stay.
        \\  form.action = 'about:blank#b';
        \\  form.target = 'b';
        \\  form.submit();
        \\  form.action = 'about:blank#c';
        \\  form.target = 'c';
        \\  form.submit();
        \\})();
    );
    try settle(browser);
    // A GET form's action gets the form's query - empty here, so a "?"
    // before the fragment ([ruling blank1-3]: all three browsers).
    try expect(browser, "document.getElementById('a').contentDocument.URL === 'about:blank?#second'", "document.getElementById('a').contentDocument.URL");
    try expect(browser, "loads.a === 1", "JSON.stringify(loads)");
    try expect(browser, "document.getElementById('b').contentDocument.URL === 'about:blank?#b'", "document.getElementById('b').contentDocument.URL");
    try expect(browser, "document.getElementById('c').contentDocument.URL === 'about:blank?#c'", "document.getElementById('c').contentDocument.URL");
}

test "a frame's own submissions replace each other and plans aimed at other frames all run" {
    try onFreshThread(sameFrameSubmissions);
}

// ---------------------------------------------------------------------------
// [ruling form1-1] (4): the entry list reaches script only as the navigate
// event's own copy, in the navigation's realm, and only for a target whose
// active document is same origin-domain with the form's.
// ---------------------------------------------------------------------------

fn formDataReachesOnlyASameOriginTarget() !void {
    const frame = "<script>navigation.onnavigate = e => { e.preventDefault(); parent.postMessage([name, !!e.formData, e.formData instanceof FormData, e.formData ? e.formData.get('field') : null].join(' '), '*'); };</script>";
    const browser = try open(
        \\<!doctype html><body>
        \\<form id=form method=post action='http://example.test/sink'><input name=field value=value></form>
        \\<iframe name=same srcdoc="
    ++ frame ++
        \\"></iframe>
        \\<iframe name=other sandbox=allow-scripts srcdoc="
    ++ frame ++
        \\"></iframe>
    );
    defer browser.deinit();
    try until(browser, "Array.from(document.querySelectorAll('iframe')).every(f => { try { return f.contentDocument === null || f.contentDocument.readyState === 'complete'; } catch (e) { return true; } })");
    try settle(browser);
    try run(browser,
        \\globalThis.seen = [];
        \\window.onmessage = e => seen.push(e.data);
        \\(() => {
        \\  const form = document.getElementById('form');
        \\  form.target = 'same';
        \\  form.submit();
        \\  form.target = 'other';
        \\  form.submit();
        \\})();
    );
    try settle(browser);
    // The same-origin frame's navigate event has the entry list as a FormData
    // of its own realm; the opaque-origin frame fires none.
    try expect(browser, "seen.length === 1 && seen[0] === 'same true true value'", "JSON.stringify(seen)");
}

test "a planned POST navigation's entry list reaches only a same origin-domain target, as a FormData of its realm" {
    try onFreshThread(formDataReachesOnlyASameOriginTarget);
}

// ---------------------------------------------------------------------------
// [ruling form1-2]: "stop loading" a navigable cancels the plans aimed at it
// and at its descendants - not a plan aimed at a popup.
// ---------------------------------------------------------------------------

fn stopLoadingCancelsPlansAimedAtItsTree() !void {
    const browser = try open(
        \\<!doctype html><body>
        \\<form id=form></form>
        \\<iframe id=c name=c srcdoc="x"></iframe>
    );
    defer browser.deinit();
    // The srcdoc document, not the initial about:blank: window.stop() would
    // cancel a srcdoc load still in flight.
    try until(browser, "(() => { const d = document.getElementById('c').contentDocument; return !!d && d.URL === 'about:srcdoc' && d.readyState === 'complete'; })()");
    // In one task: a plan aimed at the child frame, one aimed at a new popup,
    // then window.stop(). Blink's FrameLoader::StopAllLoaders and Gecko's
    // nsDocShell::StopInternal cancel the plans aimed at the stopped frame
    // and its children; the popup's plan runs.
    try run(browser,
        \\(() => {
        \\  const form = document.getElementById('form');
        \\  form.target = 'c';
        \\  form.action = 'about:blank#child';
        \\  form.submit();
        \\  form.target = 'q';
        \\  form.action = 'about:blank#popup';
        \\  form.submit();
        \\  window.stop();
        \\})();
    );
    try settle(browser);
    try run(browser, "globalThis.q = window.open('', 'q');");
    try expect(browser, "document.getElementById('c').contentDocument.URL === 'about:srcdoc'", "document.getElementById('c').contentDocument.URL");
    try expect(browser, "q.location.href === 'about:blank?#popup'", "q.location.href");
}

test "stop loading cancels a planned navigation aimed at a child frame, not one aimed at a popup" {
    try onFreshThread(stopLoadingCancelsPlansAimedAtItsTree);
}
