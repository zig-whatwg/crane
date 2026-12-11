//! GH #220, a script that never yields: the browser's own navigations of a
//! tab - the address bar (BrowserHost.navigate), its reload button
//! (BrowserHost.reload) and its back button (BrowserHost.
//! traverseHistoryAndWait), as WebDriver and the C API drive them - stop the
//! tab's script once it has held the Browser's thread for
//! BrowserHost.navigate_hang_ms, and the navigation goes on, as CDP's
//! Page.navigate does since GH #130 (hung_tab_test.zig, hung tab 2). Firefox
//! cancels the content script of a tab the user navigates away from
//! (dom.ipc.cancel_content_js_when_navigating), and Chrome's cross-site
//! navigation leaves the busy renderer behind
//! (tmp/probes/hungtab/result-chrome-2.txt); every tab of a Crane Browser
//! shares its thread, so the script is stopped - its tab's, never another's
//! ([ruling busynav1-1]). Before the fix the command waited behind the
//! script for good. The pages are busynav1_site.zig's.

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");
const browser_mod = @import("browser");
const fixture = @import("f3_worker_fixture.zig");
const site_mod = @import("busynav1_site.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Site = site_mod.Site;
const LeakChecked = fixture.LeakChecked;

/// How long the browser's navigation away from a script that never yields
/// may take, the new page's load included: the hang watch's second, and
/// room for a loaded host.
const bound_ms: i64 = 6_000;
/// How long the test waits for the command at all before it calls it a
/// hang: past it the host is stopped (which stops the script) to free the
/// caller.
const guard_ms: i64 = 15_000;

fn sleepMs(ms: u64) void {
    std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(ms)), .awake) catch {};
}

fn nowMs() i64 {
    return platform.monotonicMillis();
}

/// What a command thread does to the tab, and what came of it.
const Command = struct {
    host: *BrowserHost,
    allocator: std.mem.Allocator,
    tab: Browser.TabId,
    kind: enum { navigate, reload, back },
    url: []const u8,
    done: std.atomic.Value(bool) = .init(false),
    result: anyerror!void = {},
    /// The tab's URL after the command, OWNED.
    landed: ?[]u8 = null,

    fn run(self: *Command) void {
        defer self.done.store(true, .release);
        const options: BrowserHost.NavigateOptions = .{ .wait = .complete, .timeout_ms = @intCast(guard_ms) };
        self.result = switch (self.kind) {
            .navigate => if (self.host.navigate(self.allocator, self.tab, self.url, options)) |u| self.keep(u) else |err| err,
            .reload => if (self.host.reload(self.allocator, self.tab, options)) |u| self.keep(u) else |err| err,
            .back => if (self.host.traverseHistoryAndWait(self.tab, -1, options)) |moved| (if (moved) {} else error.NoEntry) else |err| err,
        };
    }

    fn keep(self: *Command, url: []u8) void {
        self.landed = url;
    }
};

/// A tab on `hang_path` (after /other.html when `kind` is back), its script
/// looping; then `kind` from another thread, as WebDriver's thread does:
/// it returns within the bound, and the tab shows `expect_path`.
fn browserCommandEnds(kind: @FieldType(Command, "kind"), hang_path: []const u8, expect_path: []const u8) !void {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    var stopped = false;
    defer if (!stopped) host.stop();
    const tab = try host.createTab(.{});

    var url_buffer: [128]u8 = undefined;
    if (kind == .back) allocator.free(try host.navigate(allocator, tab, try site.url(&url_buffer, "/other.html"), .{ .wait = .complete, .timeout_ms = 30_000 }));
    allocator.free(try host.navigate(allocator, tab, try site.url(&url_buffer, hang_path), .{ .wait = .complete, .timeout_ms = 30_000 }));
    // The script loops from 50 ms after the load.
    sleepMs(300);

    var other_buffer: [128]u8 = undefined;
    var command: Command = .{ .host = host, .allocator = allocator, .tab = tab, .kind = kind, .url = try site.url(&other_buffer, "/other.html") };
    defer if (command.landed) |u| allocator.free(u);
    const start = nowMs();
    const thread = try std.Thread.spawn(.{}, Command.run, .{&command});
    while (!command.done.load(.acquire) and nowMs() - start < guard_ms) sleepMs(10);
    if (!command.done.load(.acquire)) {
        std.debug.print("{s}: no answer after {d} ms; stopping the host\n", .{ @tagName(kind), nowMs() - start });
        // Stopping the host stops the script, and the command ends.
        host.stop();
        stopped = true;
        thread.join();
        return error.CommandHung;
    }
    thread.join();
    const took = nowMs() - start;
    if (took > bound_ms) std.debug.print("{s}: answered after {d} ms\n", .{ @tagName(kind), took });
    try command.result;
    try testing.expect(took <= bound_ms);
    const shown = try host.tabUrl(allocator, tab);
    defer allocator.free(shown);
    if (!std.mem.endsWith(u8, shown, expect_path)) std.debug.print("{s}: the tab shows {s}\n", .{ @tagName(kind), shown });
    try testing.expect(std.mem.endsWith(u8, shown, expect_path));
}

test "hung page 1: the address bar navigates away from a tab whose script never yields - the script is stopped and the new page loads" {
    try browserCommandEnds(.navigate, "/hang.html", "/other.html");
}

test "hung page 2: the reload button reloads a tab whose script never yields - the script is stopped and the page loads again (and loops no more)" {
    try browserCommandEnds(.reload, "/hang-once.html", "/hang-once.html");
}

test "hung page 3: the back button leaves a tab whose script never yields - the script is stopped and the previous page shows" {
    try browserCommandEnds(.back, "/hang.html", "/other.html");
}

test "hung page 4: the address bar of one tab never stops another tab's script that holds the thread only briefly" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const busy = try host.createTab(.{});
    const tab = try host.createTab(.{});
    var url_buffer: [128]u8 = undefined;
    allocator.free(try host.navigate(allocator, busy, try site.url(&url_buffer, "/other.html"), .{ .wait = .complete, .timeout_ms = 30_000 }));
    allocator.free(try host.navigate(allocator, tab, try site.url(&url_buffer, "/other.html"), .{ .wait = .complete, .timeout_ms = 30_000 }));
    // The busy tab's task runs 1.5 s, then says it finished: past the
    // watch's second, but it is not the navigated tab's script.
    const started = try host.evaluate(allocator, busy, "setTimeout(() => { const end = performance.now() + 1500; while (performance.now() < end) {} window.finished = true; }, 0), 'armed'", .{}, 10_000);
    started.deinit(allocator);
    sleepMs(100);
    allocator.free(try host.navigate(allocator, tab, try site.url(&url_buffer, "/other.html?again"), .{ .wait = .complete, .timeout_ms = 30_000 }));
    const finished = try host.evaluate(allocator, busy, "String(window.finished)", .{}, 10_000);
    defer finished.deinit(allocator);
    try testing.expectEqualStrings("{\"type\":\"string\",\"value\":\"true\"}", finished.json);
}
