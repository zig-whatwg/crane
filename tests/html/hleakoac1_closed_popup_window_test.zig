//! A closed popup's Window dies with the popup (lane hleakoac1).
//!
//! After HTML "close a top-level traversable" - script's window.close(), or
//! the host's Close Window (Browser.closeTraversable, WebDriver's) - a
//! popup's realm is detached: it lives while script holds its WindowProxy,
//! and once nothing does the collector takes it, its Window ends, and the
//! popup's record (dom.auxiliary_navigables.Popups) goes with its last
//! Window. Nothing Crane holds may be a root into it.
//!
//! The global's rejection bookkeeping was one (html/rejected_promises.zig):
//! an unhandled rejection reported in the popup put its promise and reason
//! in the global's "outstanding rejected promises weak set", held STRONGLY
//! and released only when the global went away - and the global went away
//! only when the collector took the realm, which the strong hold kept from
//! it. Each such popup kept its Window, realm and record for its Browser's
//! life: WPT's bug-finding run read it as one object global per closed popup
//! (html/cross-origin-opener-policy/reporting/access-reporting/
//! property-opener-set.https.html: a SecurityError from `w.opener = ""` in
//! the popup's executor, never handled).
//!
//! Each test counts, before and after its popups, the Browser's popup
//! records and its agent's native contexts (engine.heapStatistics: V8's
//! number_of_native_contexts) - both this Browser's own, unlike the process-
//! wide live-handle counts. A control closes popups that rejected nothing,
//! so a test that fails shows the rejection's hold, not the collection.
//!
//! Each test runs on a thread of its own: it starts a Browser, and tests/html
//! is one process.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const dom = @import("dom");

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

/// Collect, and let the tasks a collection queues run - a detached realm's
/// end (protocol_realms endCollectedRealm), then the popup record's end with
/// its last Window - a few times over.
fn collect(browser: *browser_mod.Browser) !void {
    for (0..6) |_| {
        const page = browser.current_context orelse return error.NoPage;
        try page.runScript("TestUtils.gc(); TestUtils.gc();");
        _ = try browser.runEventLoopBlocking(20);
    }
}

const Reading = struct {
    popups: usize,
    contexts: usize,

    fn take(browser: *browser_mod.Browser) !Reading {
        const agent = browser.getAgent() orelse return error.NoAgent;
        return .{
            .popups = dom.auxiliary_navigables.count(browser.scope),
            .contexts = engine.heapStatistics(agent).realm_count,
        };
    }
};

fn openHost() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><title>host</title><body>", .{ .base_url = "http://example.test/host" });
    try until(browser, "document.readyState === 'complete'");
    return browser;
}

const n = 6;

const Close = enum { by_script, by_host };

/// `n` popups, each with an unhandled rejection reported in its realm when
/// `reject` (its unhandledrejection event fired, counted by the host), then
/// closed - by its own window.close() or by the host's Close Window - and
/// every reference to it dropped: the records and the native contexts go
/// back to what they were before.
fn closedPopups(comptime reject: bool, comptime how: Close) !void {
    const browser = try openHost();
    defer browser.deinit();
    const page = browser.current_context orelse return error.NoPage;
    // A first round, so that what one popup makes once (tables, caches) is
    // made before the reading.
    try round(browser, page, reject, how, 1);
    try collect(browser);
    const before = try Reading.take(browser);
    try round(browser, page, reject, how, n);
    try collect(browser);
    const after = try Reading.take(browser);
    std.debug.print("{d} popups ({s}, closed {s}): popup records {d} -> {d}, native contexts {d} -> {d}\n", .{
        n,              if (reject) "an unhandled rejection each" else "no rejection", @tagName(how),
        before.popups,  after.popups,                                                  before.contexts,
        after.contexts,
    });
    try testing.expectEqual(before.popups, after.popups);
    try testing.expectEqual(before.contexts, after.contexts);
}

fn round(browser: *browser_mod.Browser, page: *browser_mod.Context, comptime reject: bool, comptime how: Close, count: usize) !void {
    var script_buf: [512]u8 = undefined;
    const open = try std.fmt.bufPrint(&script_buf,
        \\globalThis.seen = 0;
        \\globalThis.popups = [];
        \\for (let i = 0; i < {d}; i++) {{
        \\  const w = window.open('about:blank', '_blank');
        \\  w.addEventListener('unhandledrejection', () => {{ globalThis.seen++; }});
        \\  popups.push(w);
        \\}}
    , .{count});
    try page.runScript(open);
    if (reject) {
        // In each popup's realm (its own eval): a rejection nothing handles.
        try page.runScript("for (const w of popups) w.eval(\"Promise.reject(new DOMException('never handled', 'AbortError'))\");");
        var cond_buf: [64]u8 = undefined;
        try until(browser, try std.fmt.bufPrint(&cond_buf, "globalThis.seen === {d}", .{count}));
    }
    switch (how) {
        .by_script => {
            try page.runScript("for (const w of popups) w.close();");
            try until(browser, "popups.every(w => w.closed)");
            // close() queues the definitely close; let it run.
            _ = try browser.runEventLoopBlocking(50);
        },
        .by_host => {
            // WebDriver's Close Window, as the WPT runner closes the windows
            // a file left open: HTML "close a top-level traversable".
            var ids: [n + 2]u64 = undefined;
            const open_count = browser.traversableIds(&ids);
            const host = browser.hostTraversableId();
            for (ids[0..@min(open_count, ids.len)]) |id| {
                if (host != null and id == host.?) continue;
                try browser.closeTraversable(id);
            }
            try until(browser, "popups.every(w => w.closed)");
        },
    }
    try page.runScript("globalThis.popups = null;");
}

test "closed popups that rejected nothing leave no record and no native context (the control)" {
    try onFreshThread(struct {
        fn body() !void {
            try closedPopups(false, .by_script);
        }
    }.body);
}

test "popups with an unhandled rejection closed by their own window.close() leave no record and no native context" {
    try onFreshThread(struct {
        fn body() !void {
            try closedPopups(true, .by_script);
        }
    }.body);
}

test "popups with an unhandled rejection closed by the host's Close Window leave no record and no native context" {
    try onFreshThread(struct {
        fn body() !void {
            try closedPopups(true, .by_host);
        }
    }.body);
}

test "popups that rejected nothing closed by the host's Close Window leave no record and no native context" {
    try onFreshThread(struct {
        fn body() !void {
            try closedPopups(false, .by_host);
        }
    }.body);
}
