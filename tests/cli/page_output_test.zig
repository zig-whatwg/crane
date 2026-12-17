//! What crane prints of the page as it runs (tools/crane.zig `Logger`, the
//! daemon's log): console.* of the page, its frames, its popups and its
//! workers, and the exceptions and rejections nothing handled - printed as
//! they happen and marked with where they came from when that is not the one
//! tab's own document - and the navigations of each tab: as each starts and
//! commits, with the status of what was loaded (a redirect's target, a 404)
//! or "(same-document)".
//!
//! These were the retired console's tests (tests/repl/page_output_test.zig
//! and live_page_test.zig's navigation lines) until lane norepl1 (GitHub
//! #549). The page is driven as an embedder drives it: BrowserHost.navigate,
//! the address bar, and BrowserHost.evaluate, CDP Runtime.evaluate's path.
const std = @import("std");
const testing = std.testing;
const crane = @import("crane");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;
const give_up = @import("give_up");
const md1_site = @import("md1_site.zig");

const routes = [_]md1_site.Route{
    .{ .path = "/a.html", .body = "<!doctype html><title>A</title><p>a" },
    .{ .path = "/b.html", .body = "<!doctype html><title>B</title><p>b" },
    .{ .path = "/popup.html", .body = "<!doctype html><title>Popup</title>" },
    .{ .path = "/redirect", .status = 302, .body = "moved", .headers = &.{.{ "Location", "/b.html" }} },
};

/// A Browser on its own thread, crane's Logger on it printing into a
/// buffer, and the local site. Not moved once made.
const Fixture = struct {
    site: *md1_site.Site,
    host: *BrowserHost,
    output: std.Io.Writer.Allocating,
    logger: crane.Logger,
    /// The Browser's first tab.
    tab: Browser.TabId,

    fn init(self: *Fixture) !void {
        self.site = try md1_site.Site.start(testing.allocator, &routes);
        errdefer self.site.stop();
        self.host = try BrowserHost.start(testing.allocator, .{});
        errdefer self.host.stop();
        self.output = .init(testing.allocator);
        errdefer self.output.deinit();
        self.logger = crane.Logger.init(testing.allocator, &self.output.writer);
        try self.logger.attach(self.host);
        const tabs = try self.host.listTabs(testing.allocator);
        defer Browser.freeTabs(testing.allocator, tabs);
        self.tab = tabs[0].id;
    }

    fn deinit(self: *Fixture) void {
        self.logger.detach(self.host);
        self.host.stop();
        self.output.deinit();
        self.site.stop();
    }

    /// The site's URL for `path`. OWNED (testing.allocator).
    fn url(self: *Fixture, path: []const u8) ![]u8 {
        return self.site.url(testing.allocator, path);
    }

    /// The address bar's navigation of tab `tab` to the site's `path`,
    /// waited for until the new document has loaded.
    fn open(self: *Fixture, path: []const u8) !void {
        const target = try self.url(path);
        defer testing.allocator.free(target);
        const now = try self.host.navigate(testing.allocator, self.tab, target, .{ .wait = .complete, .timeout_ms = give_up.default_ms });
        testing.allocator.free(now);
    }

    /// `source` evaluated in tab `tab`, its promise awaited.
    fn evaluateIn(self: *Fixture, tab: Browser.TabId, source: []const u8) !void {
        const result = try self.host.evaluate(testing.allocator, tab, source, .{ .await_promise = true }, give_up.default_ms);
        defer result.deinit(testing.allocator);
        if (result.kind != .success) {
            std.debug.print("{s} threw: {s}\n", .{ source, result.json });
            return error.TestEvaluationThrew;
        }
    }

    fn evaluate(self: *Fixture, source: []const u8) !void {
        return self.evaluateIn(self.tab, source);
    }

    fn evaluatef(self: *Fixture, comptime format: []const u8, args: anytype) !void {
        const source = try std.fmt.allocPrint(testing.allocator, format, args);
        defer testing.allocator.free(source);
        return self.evaluate(source);
    }

    /// What the Logger has printed so far. OWNED.
    fn printed(self: *Fixture) ![]u8 {
        std.Io.Threaded.mutexLockUncancelable(&self.logger.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.logger.mutex);
        return testing.allocator.dupe(u8, self.output.written());
    }

    /// Wait until the Logger has printed `text`, which the Browser's thread
    /// writes as the page runs; what it has printed then. OWNED.
    fn waitPrinted(self: *Fixture, text: []const u8) ![]u8 {
        const deadline = give_up.Deadline.default();
        while (true) {
            const now = try self.printed();
            if (std.mem.indexOf(u8, now, text) != null) return now;
            if (deadline.expired()) {
                std.debug.print("never printed {s}; printed:\n{s}\n", .{ text, now });
                testing.allocator.free(now);
                return error.TestNotPrinted;
            }
            testing.allocator.free(now);
            try testing.io.sleep(.fromMilliseconds(5), .awake);
        }
    }

    fn waitPrintedf(self: *Fixture, comptime format: []const u8, args: anytype) ![]u8 {
        const text = try std.fmt.allocPrint(testing.allocator, format, args);
        defer testing.allocator.free(text);
        return self.waitPrinted(text);
    }
};

fn expectContains(haystack: []const u8, needle: []const u8) !void {
    if (std.mem.indexOf(u8, haystack, needle) == null) {
        std.debug.print("expected to find:\n{s}\nin:\n{s}\n", .{ needle, haystack });
        return error.TestExpectedContains;
    }
}

test "the page's console.log prints when the page runs it: a timer's, after the evaluation that set it returned" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try f.open("/a.html");
    try f.evaluate("setTimeout(() => console.log('from a timer', 1 + 1), 20), undefined");
    testing.allocator.free(try f.waitPrinted("[console.log] from a timer 2\n"));
}

test "an uncaught exception and an unhandled rejection print as DevTools reports them, a script's with its source" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try f.open("/a.html");
    try f.evaluate("setTimeout(() => { throw new TypeError('thrown later'); }, 10), undefined");
    testing.allocator.free(try f.waitPrinted("[exception] Uncaught TypeError: thrown later\n"));
    try f.evaluate("Promise.reject(new Error('nobody caught')), undefined");
    testing.allocator.free(try f.waitPrinted("[rejection] Uncaught (in promise) Error: nobody caught\n"));
    // The source of a script's error: its URL and line.
    try f.evaluate("document.body.appendChild(Object.assign(document.createElement('script'), {textContent: '\\n\\nundefinedFunction()'})), undefined");
    testing.allocator.free(try f.waitPrinted("[exception] Uncaught ReferenceError: undefinedFunction is not defined\n    at "));
}

test "a frame's console.log is marked with its frame" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try f.open("/a.html");
    const b = try f.url("/b.html");
    defer testing.allocator.free(b);
    try f.evaluatef("new Promise((resolve) => {{ const frame = document.body.appendChild(Object.assign(document.createElement('iframe'), {{src: '{s}'}})); frame.onload = () => {{ frame.contentWindow.console.log('in the frame'); resolve(); }}; }})", .{b});
    testing.allocator.free(try f.waitPrintedf("[frame {s}] [console.log] in the frame\n", .{b}));
}

test "a dedicated worker's console.log is marked with its worker, and its message reaches the page" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try f.open("/a.html");
    try f.evaluate("const w = new Worker(URL.createObjectURL(new Blob([\"console.log('worker up'); postMessage('hello')\"]))); w.onmessage = (e) => console.log('page got', e.data); undefined");
    testing.allocator.free(try f.waitPrinted("[console.log] page got hello\n"));
    const all = try f.waitPrinted("] [console.log] worker up\n");
    defer testing.allocator.free(all);
    try expectContains(all, "[worker blob:");
}

test "a popup's output is marked with its tab, and the first tab's with its own once there are two" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try f.open("/a.html");
    const popup = try f.url("/popup.html");
    defer testing.allocator.free(popup);
    try f.evaluatef("window.open('{s}'), undefined", .{popup});
    testing.allocator.free(try f.waitPrintedf("[tab 2] Navigated to {s} (200)\n", .{popup}));
    // The first tab's own log, now that there are two.
    try f.evaluate("console.log('in the first tab')");
    testing.allocator.free(try f.waitPrinted("[tab 1] [console.log] in the first tab\n"));
    const tabs = try f.host.listTabs(testing.allocator);
    defer Browser.freeTabs(testing.allocator, tabs);
    try testing.expectEqual(@as(usize, 2), tabs.len);
    try f.evaluateIn(tabs[1].id, "console.log('in the popup')");
    testing.allocator.free(try f.waitPrinted("[tab 2] [console.log] in the popup\n"));
}

test "the address bar's navigation prints as it starts and as it commits, with the status of what was loaded: a redirect's target, a 404" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    const a = try f.url("/a.html");
    defer testing.allocator.free(a);
    try f.open("/a.html");
    {
        const all = try f.waitPrintedf("Navigated to {s} (200)\n", .{a});
        defer testing.allocator.free(all);
        const navigating = try std.fmt.allocPrint(testing.allocator, "Navigating to {s}\n", .{a});
        defer testing.allocator.free(navigating);
        const navigated = try std.fmt.allocPrint(testing.allocator, "Navigated to {s} (200)\n", .{a});
        defer testing.allocator.free(navigated);
        const started_at = std.mem.indexOf(u8, all, navigating) orelse return error.TestNoNavigatingLine;
        try testing.expect(started_at < std.mem.indexOf(u8, all, navigated).?);
    }

    // A redirect: the URL and status of what was loaded.
    const b = try f.url("/b.html");
    defer testing.allocator.free(b);
    try f.open("/redirect");
    testing.allocator.free(try f.waitPrintedf("Navigated to {s} (200)\n", .{b}));

    // A 404 is a document like any.
    const missing = try f.url("/missing");
    defer testing.allocator.free(missing);
    try f.open("/missing");
    testing.allocator.free(try f.waitPrintedf("Navigated to {s} (404)\n", .{missing}));
}

test "a navigation to a fragment of the page prints as same-document" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try f.open("/a.html");
    const part = try f.url("/a.html#part");
    defer testing.allocator.free(part);
    const now = try f.host.navigate(testing.allocator, f.tab, part, .{ .wait = .none, .timeout_ms = give_up.default_ms });
    testing.allocator.free(now);
    testing.allocator.free(try f.waitPrintedf("Navigated to {s} (same-document)\n", .{part}));
}
