//! The Browser's fetch observer and its workers' fetches (GH #114, queue
//! 186). A DevTools server's BrowserSide writes the Browser's
//! NetworkContext.observer on the Browser thread as it installs and
//! uninstalls (devtools/browser_side.zig). Every fetch asked
//! `fetch.network.observer.of` for it, a worker's on the worker's thread,
//! with nothing ordering the two. That is a data race (Linux test-verify
//! -Dsanitize-thread at lane cdpworker1 9a6d1a5a3, closetab_fetch_test). A
//! worker that copied the observer just before an uninstall could also run
//! a hook against a freed BrowserSide.
//!
//! Here four dedicated workers fetch in a loop while servers start and
//! stop on their Browser 20 times. Under -Dsanitize-thread a write
//! unordered with a worker's read is a reported race, whatever the timing.
//! The plain build pins that nothing crashes or leaks and the workers fetch
//! on.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const give_up = @import("give_up");
const site_mod = @import("f3_worker_site.zig");

const BrowserHost = browser_mod.BrowserHost;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// Four workers, each fetching /data.json one request after another; each
/// says `fetching` after its first answer, and its count when asked. A blob
/// worker's base URL is its blob URL, so the fetch names the page's origin.
const start_workers =
    \\window.log = [];
    \\const source = "let n = 0; const go = () => fetch('" + location.origin + "/data.json').then((r) => r.text()).then(() => { n += 1; if (n === 1) postMessage('fetching'); setTimeout(go, 1); }, () => setTimeout(go, 1)); onmessage = () => postMessage('count ' + n); go();";
    \\const url = URL.createObjectURL(new Blob([source], { type: 'text/javascript' }));
    \\window.ws = [0, 1, 2, 3].map(() => { const w = new Worker(url); w.onmessage = (e) => log.push(e.data); return w; });
    \\0
;

fn evaluate(host: *BrowserHost, allocator: std.mem.Allocator, tab: browser_mod.Browser.TabId, source: []const u8) ![]u8 {
    const result = try host.evaluate(allocator, tab, source, .{ .await_promise = true }, give_up.hostCall(give_up.default_ms));
    defer result.deinit(allocator);
    return allocator.dupe(u8, result.json);
}

test "#114: DevTools servers start and stop while a page's workers fetch - no race on the Browser's fetch observer, no crash, no leak, and the workers fetch on" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try site_mod.Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    var url_buffer: [96]u8 = undefined;
    allocator.free(try host.navigate(allocator, tab, try site.url(&url_buffer, "/page.html"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));

    allocator.free(try evaluate(host, allocator, tab, start_workers));
    // Every worker has had an answer: all four are fetching.
    const fetching = try evaluate(host, allocator, tab, "new Promise((r) => { const t = setInterval(() => { if (log.filter((m) => m === 'fetching').length === 4) { clearInterval(t); r(true); } }, 5); })");
    defer allocator.free(fetching);
    try testing.expectEqualStrings("{\"type\":\"boolean\",\"value\":true}", fetching);

    // Each start installs a BrowserSide on the Browser - its observer
    // written on the Browser thread - and each stop uninstalls it.
    var cycle: usize = 0;
    while (cycle < 20) : (cycle += 1) {
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        server.stop();
    }

    // The workers fetched on throughout: each answers with a count past its
    // first fetch.
    const counted = try evaluate(host, allocator, tab, "new Promise((r) => { log.length = 0; ws.forEach((w) => w.postMessage('count')); const t = setInterval(() => { if (log.length === 4) { clearInterval(t); r(log.every((m) => m.startsWith('count ') && Number(m.slice(6)) > 1)); } }, 5); })");
    defer allocator.free(counted);
    try testing.expectEqualStrings("{\"type\":\"boolean\",\"value\":true}", counted);
    allocator.free(try evaluate(host, allocator, tab, "ws.forEach((w) => w.terminate()); 0"));
}

test "#114: a page's fetch in flight when the server stops finishes after it - each hook asks for the observer again, and none is called on the freed BrowserSide" {
    const closetab_site = @import("closetab_site.zig");
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try closetab_site.Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try host.createTab(.{});
    var url_buffer: [96]u8 = undefined;
    allocator.free(try host.navigate(allocator, tab, try site.url(&url_buffer, "/page.html"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));

    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    // Held by the site until `release`, then redirected: the rest of the
    // fetch - its redirect, its next request, its response, its end - runs
    // after the server is gone.
    allocator.free(try evaluate(host, allocator, tab, "window.done = fetch('/keepalive-start').then((r) => 'status ' + r.status, (e) => 'ERR ' + e.name); 0"));
    const deadline = give_up.Deadline.default();
    while (site.countOf("/keepalive-start") == 0) {
        if (deadline.expired()) return error.RequestNeverCame;
        std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
    }
    server.stop();
    site.release();
    const done = try evaluate(host, allocator, tab, "done");
    defer allocator.free(done);
    try testing.expectEqualStrings("{\"type\":\"string\",\"value\":\"status 200\"}", done);
}
