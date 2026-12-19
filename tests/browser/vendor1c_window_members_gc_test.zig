//! A Window keeps the objects it hands out as the same object for its whole
//! life - its Location, History, Document, Navigator and Performance - across
//! any collection, whatever script holds (GitHub #146). Each is made once
//! per Window (HTML 7.2.1 "every Window object has a Location object";
//! History, Navigator and Performance the same way) and the Window names it
//! by a native pointer, so a collection that frees it while the Window lives
//! leaves the next `window.location` reading a freed object.
//!
//! Blink keeps each from the window: DOMWindow::Trace visits location_ and
//! LocalDOMWindow::Trace visits document_, history_, navigator_ and its
//! Performance supplement (third_party/blink/renderer/core/frame/
//! dom_window.cc, local_dom_window.cc). The wrapper follows its object there
//! (ScriptWrappable::Trace visits wrapper_), so a wrapper script dropped is
//! the same wrapper - its identity and expandos intact - after a collection.
//!
//! Each case reads every member once, drops every script reference - a
//! WeakRef only, read in a later job (WeakRef creation keeps its target for
//! the job: ECMA-262 AddToKeptObjects, cleared at HTML's microtask
//! checkpoint) - collects, and checks that a control nothing holds was
//! collected (else the run proved nothing: lesson testing-a-hold-a-test-
//! asserts-is-checked-against-each-engines-field-and-a-collected-control)
//! before it reads whether each member survived. Only then does it read the
//! Window's getters again and compare identity.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");

const Page = struct {
    browser: *browser_mod.Browser,

    fn open(html: []const u8) !Page {
        const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
        errdefer browser.deinit();
        const base_url = "http://127.0.0.1:65533/start";
        try browser.navigateWithOptions(base_url, .window, .{ .skip_load = true });
        const page = browser.current_context orelse return error.NoPage;
        try page.loadHTML(html, .{ .base_url = base_url });
        return .{ .browser = browser };
    }

    fn close(self: Page) void {
        self.browser.deinit();
    }

    fn evaluate(self: Page, source: []const u8) ![]u8 {
        const page = self.browser.current_context orelse return error.NoPage;
        return page.evaluateScriptToString(source, testing.allocator);
    }

    fn expect(self: Page, source: []const u8, want: []const u8) !void {
        const seen = try self.evaluate(source);
        defer testing.allocator.free(seen);
        try testing.expectEqualStrings(want, seen);
    }

    /// Leave the job that ran last: its kept WeakRef targets are let go at
    /// the checkpoint, and the loop runs what the collection queued.
    fn leaveJob(self: Page) !void {
        _ = try self.browser.runEventLoopBlocking(20);
    }
};

const members = "['location', 'history', 'document', 'navigator', 'performance']";

/// Hold each member of the Window `window_expression` names only weakly,
/// collect, and expect every member to have survived - the same object, its
/// Location still reading `href` - and the control, a platform object
/// nothing holds, to have been collected.
fn expectMembersSurviveCollection(page: Page, comptime window_expression: []const u8, href: []const u8) !void {
    try page.expect("(() => {\n" ++
        "  const w = " ++ window_expression ++ ";\n" ++
        "  globalThis.refs = {};\n" ++
        "  for (const name of " ++ members ++ ") refs[name] = new WeakRef(w[name]);\n" ++
        "  globalThis.control = new WeakRef(new w.DOMParser());\n" ++
        "  return 'held weakly';\n" ++
        "})()", "held weakly");
    try page.leaveJob();
    try page.expect("TestUtils.gc(); TestUtils.gc(); 'collected'", "collected");
    try page.leaveJob();
    try page.expect("TestUtils.gc(); 'collected'", "collected");
    try page.leaveJob();

    // What the collection took, read through the WeakRefs alone: a member
    // collected here was freed under its Window, and reading the Window's
    // getter again would read the freed object.
    try page.expect("(() => {\n" ++
        "  const out = ['control: ' + (control.deref() === undefined ? 'collected' : 'kept')];\n" ++
        "  for (const name of " ++ members ++ ") out.push(name + ': ' + (refs[name].deref() === undefined ? 'collected' : 'kept'));\n" ++
        "  return out.join(', ');\n" ++
        "})()", "control: collected, location: kept, history: kept, document: kept, navigator: kept, performance: kept");

    // The Window hands out the object script saw before the collection.
    try page.expect("(() => {\n" ++
        "  const w = " ++ window_expression ++ ";\n" ++
        "  return " ++ members ++ ".filter((name) => refs[name].deref() !== w[name]).join() || 'same objects';\n" ++
        "})()", "same objects");
    // And it still works: the Location reads its document's URL.
    try page.expect(window_expression ++ ".location.href", href);
}

test "the page's first Window keeps its Location, History, Document, Navigator and Performance across a collection, with no script reference to any" {
    const page = try Page.open("<!doctype html><body></body>");
    defer page.close();
    // A page holder no browser has (GitHub #146): gone, the Window alone
    // keeps its members.
    try page.expect("delete globalThis.__internal; typeof globalThis.__internal", "undefined");
    try expectMembersSurviveCollection(page, "window", "http://127.0.0.1:65533/start");
}

test "an iframe's Window keeps its Location, History, Document, Navigator and Performance across a collection, with no script reference to any" {
    const page = try Page.open("<!doctype html><body><iframe></iframe></body>");
    defer page.close();
    try page.expect("typeof frames[0].__internal", "undefined");
    try expectMembersSurviveCollection(page, "frames[0]", "about:blank");
}
