//! GH #325: a javascript: URL the host page queued, whose task never ran,
//! ends with the page - its navigation record leaves its Browser's
//! navigations, and its Browser's end finds no block of it.
//!
//! HTML "navigate" step 20 queues "navigate to a javascript: URL" as a
//! global task on the navigable's active window. The host page's
//! traversable keeps such a navigation's record past a later navigation
//! that replaces it as ongoing (HTMLIFrameElement's setOngoingNavigation:
//! the task still runs it, url/javascript-urls.window.html). When the task
//! never runs - the page closes first, and "destroy a document" drops the
//! Window's tasks - the record was ended by nobody: its navigable's abandon
//! skipped it as a queued javascript: URL, and the Browser's end found its
//! blocks (the navigation record, its URL, referrer and request origin
//! copies, its source policy container clone, and the source document's
//! origin record it held) - the 8 blocks of the bug-finding run's
//! "8 State block(s) and 0 Instance slot(s) alive at the Browser's end".
//! A kept javascript: URL whose task is dropped while its page stays open -
//! a String result replaced the Window the task was named by - ends with
//! that task, and the host page's first javascript: URL still runs.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const dom = @import("dom");

/// Run `body` on a thread of its own: each test starts its own Browser, and a
/// test directory is one process (AGENTS.md "A test directory is one
/// executable").
fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| {
        std.debug.print("failed with {s}\n", .{@errorName(err)});
        return err;
    }
}

/// Run the page's tasks until `condition` (a script) is true, bounded at 5 s.
fn until(browser: *browser_mod.Browser, condition: []const u8) !void {
    var waited: usize = 0;
    while (waited < 5_000) : (waited += 10) {
        const page = browser.current_context orelse return error.NoPage;
        const result = try page.evaluateScriptToString(condition, testing.allocator);
        defer testing.allocator.free(result);
        if (std.mem.eql(u8, result, "true")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    std.debug.print("never true: {s}\n", .{condition});
    return error.ConditionNeverMet;
}

/// The navigations in flight on `browser`'s list.
fn inFlight(browser: *browser_mod.Browser) usize {
    const list = dom.browser_state.existingNavigablesIn(browser.scope) orelse return 0;
    return list.navigations.count();
}

/// How the page leaves before its queued javascript: URL's task runs.
const Leave = enum {
    /// The embedder opens the next page (the WPT runner's next file):
    /// Browser.navigate closes this one.
    next_page,
    /// The Browser ends with the page still open.
    browser_end,
};

/// The host page queues the javascript: URL(s) of `script` and leaves by
/// `leave` before any task runs. Returns the heap blocks its Browser's end
/// still found; the navigations in flight once the page left go in
/// `in_flight_after`.
fn blocksLeftAfter(script: []const u8, leave: Leave, in_flight_after: *usize) !usize {
    var left: usize = std.math.maxInt(usize);
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    var browser_alive = true;
    defer if (browser_alive) browser.deinit();
    browser.scope.heap_leak_count_out = &left;
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><a id=a>x</a></body>", .{ .base_url = "http://example.test/one" });
    try until(browser, "document.readyState === 'complete'");
    const before = inFlight(browser);
    // Step 20: the javascript: URL waits for its task; no turn of the loop
    // runs it.
    try page.runScript(script);
    try testing.expect(inFlight(browser) > before);
    switch (leave) {
        .next_page => {
            try browser.navigate("about:blank", .window);
            in_flight_after.* = inFlight(browser);
        },
        .browser_end => in_flight_after.* = 0,
    }
    browser_alive = false;
    browser.deinit();
    return left;
}

const one_javascript_url =
    \\location.href = 'javascript:globalThis.ran = 1;undefined';
;

/// The first javascript: URL is replaced as ongoing by the second, and is
/// kept for its task (url/javascript-urls.window.html's two clicks).
const two_javascript_urls =
    \\const a = document.getElementById('a');
    \\a.href = 'javascript:globalThis.first = "ran";undefined'; a.click();
    \\a.href = 'javascript:globalThis.verify()'; a.click();
;

fn queuedJavascriptUrlEndsWithNextPage() !void {
    var in_flight: usize = std.math.maxInt(usize);
    const left = try blocksLeftAfter(one_javascript_url, .next_page, &in_flight);
    try testing.expectEqual(@as(usize, 0), in_flight);
    try testing.expectEqual(@as(usize, 0), left);
}

test "a javascript: URL the host page queued ends when the next page replaces it" {
    try onFreshThread(queuedJavascriptUrlEndsWithNextPage);
}

fn replacedJavascriptUrlEndsWithNextPage() !void {
    var in_flight: usize = std.math.maxInt(usize);
    const left = try blocksLeftAfter(two_javascript_urls, .next_page, &in_flight);
    try testing.expectEqual(@as(usize, 0), in_flight);
    try testing.expectEqual(@as(usize, 0), left);
}

test "a javascript: URL the host page kept past a later one ends when the next page replaces it" {
    try onFreshThread(replacedJavascriptUrlEndsWithNextPage);
}

/// The kept javascript: URL's task is dropped while the page stays open: the
/// first javascript: URL's String result replaces the document, in a new
/// Window, and the second's task was named by the Window that went.
fn droppedJavascriptUrlEndsWithItsTask() !void {
    var left: usize = std.math.maxInt(usize);
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    var browser_alive = true;
    defer if (browser_alive) browser.deinit();
    browser.scope.heap_leak_count_out = &left;
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><a id=a>x</a></body>", .{ .base_url = "http://example.test/one" });
    try until(browser, "document.readyState === 'complete'");
    const before = inFlight(browser);
    try page.runScript(
        \\const a = document.getElementById('a');
        \\a.href = "javascript:'<p id=js>from javascript</p>'"; a.click();
        \\a.href = 'javascript:globalThis.second = "ran";undefined'; a.click();
    );
    try testing.expectEqual(before + 2, inFlight(browser));
    try until(browser, "document.getElementById('js') !== null");
    // The loop drops the second task as it meets it: its document is gone.
    for (0..5) |_| _ = try browser.runEventLoopBlocking(10);
    try testing.expectEqual(before, inFlight(browser));
    browser_alive = false;
    browser.deinit();
    try testing.expectEqual(@as(usize, 0), left);
}

test "a javascript: URL the host page kept ends when its task is dropped with its Window" {
    try onFreshThread(droppedJavascriptUrlEndsWithItsTask);
}

/// url/javascript-urls.window.js: two javascript: URLs followed in one task
/// both run - a later navigation does not cancel the host page's first one
/// (setOngoingNavigation's `queued_javascript`) - and each record ends with
/// its task.
fn keptJavascriptUrlStillRuns() !void {
    var left: usize = std.math.maxInt(usize);
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    var browser_alive = true;
    defer if (browser_alive) browser.deinit();
    browser.scope.heap_leak_count_out = &left;
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><a id=a>x</a></body>", .{ .base_url = "http://example.test/one" });
    try until(browser, "document.readyState === 'complete'");
    const before = inFlight(browser);
    try page.runScript(
        \\const a = document.getElementById('a');
        \\a.href = 'javascript:globalThis.first = "ran";undefined'; a.click();
        \\a.href = 'javascript:globalThis.second = "ran";undefined'; a.click();
    );
    try until(browser, "globalThis.second === 'ran'");
    const first = try page.evaluateScriptToString("String(globalThis.first)", testing.allocator);
    defer testing.allocator.free(first);
    try testing.expectEqualStrings("ran", first);
    try testing.expectEqual(before, inFlight(browser));
    browser_alive = false;
    browser.deinit();
    try testing.expectEqual(@as(usize, 0), left);
}

test "the host page's first javascript: URL still runs after a later one, and both records end" {
    try onFreshThread(keptJavascriptUrlStillRuns);
}

fn queuedJavascriptUrlEndsWithBrowser() !void {
    var in_flight: usize = 0;
    const left = try blocksLeftAfter(two_javascript_urls, .browser_end, &in_flight);
    try testing.expectEqual(@as(usize, 0), left);
}

test "a javascript: URL the host page queued ends with its Browser" {
    try onFreshThread(queuedJavascriptUrlEndsWithBrowser);
}
