//! Lane md1 batch 3 (GitHub #465, [ruling md1-11]): a navigation whose
//! response HTML hands to external software (a text/csv answer: "load a
//! document" makes no Document of it - text/csv is one of the data types
//! Crane still hands off, GitHub #527 [ruling text1-1]; text/markdown is a
//! text document since then) gives the host its whole body on the
//! ready_to_commit milestone - the host is that software - and the page
//! sees nothing new: no document, no event.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const host_events = browser_mod.host_events;
const Site = @import("md1_site.zig").Site;

const page =
    \\<!doctype html><title>Before</title><p>Before</p>
    \\<script>
    \\window.seen = [];
    \\for (const type of ['pagehide', 'pageswap', 'unload', 'visibilitychange', 'pageshow', 'load', 'DOMContentLoaded'])
    \\  addEventListener(type, () => window.seen.push(type));
    \\</script>
;
const table = "name,count\nnotes,2\n";

/// What the host hears of one tab: each ready_to_commit, its body copied.
const Recorder = struct {
    tab: u64,
    readies: u32 = 0,
    commits: u32 = 0,
    /// The latest ready_to_commit's outcome: a document, or a download.
    document: bool = false,
    download: bool = false,
    mime_type: std.ArrayList(u8) = .empty,
    body: std.ArrayList(u8) = .empty,

    fn deinit(self: *Recorder) void {
        self.mime_type.deinit(testing.allocator);
        self.body.deinit(testing.allocator);
    }

    fn listener(self: *Recorder) host_events.Listener {
        return .{ .context = self, .on_event = onEvent };
    }

    fn onEvent(context: *anyopaque, event: *const host_events.Event) void {
        const self: *Recorder = @ptrCast(@alignCast(context));
        const milestone = switch (event.*) {
            .navigation => |m| m,
            else => return,
        };
        if (milestone.navigable_id != self.tab) return;
        switch (milestone.event) {
            .ready_to_commit => |answer| {
                self.readies += 1;
                self.document = answer.outcome == .document;
                self.download = answer.outcome == .download;
                self.mime_type.clearRetainingCapacity();
                self.mime_type.appendSlice(testing.allocator, answer.mime_type) catch {};
                self.body.clearRetainingCapacity();
                self.body.appendSlice(testing.allocator, answer.body) catch {};
            },
            .committed => self.commits += 1,
            else => {},
        }
    }
};

/// Spin `browser`'s loop until `met`, at most 10 s.
fn spinUntil(browser: *Browser, context: anytype, comptime met: fn (@TypeOf(context)) bool) !void {
    const Goal = struct {
        fn check(c: *anyopaque) bool {
            return met(@ptrCast(@alignCast(c)));
        }
    };
    const outcome = try browser.spinEventLoopUntil(.{ .context = context, .met = Goal.check }, 10_000);
    try testing.expect(outcome == .met);
}

fn evaluate(browser: *Browser, source: []const u8) ![]u8 {
    const ctx = browser.current_context orelse return error.NoPage;
    return ctx.evaluateScriptToString(source, testing.allocator);
}

test "a text/csv navigation hands its whole body to the host's listener, and the page keeps its document and hears no event" {
    const site = try Site.start(testing.allocator, &.{
        .{ .path = "/page", .body = page },
        .{ .path = "/table.csv", .content_type = "text/csv; charset=utf-8", .body = table },
    });
    defer site.stop();
    const page_url = try site.url(testing.allocator, "/page");
    defer testing.allocator.free(page_url);
    const table_url = try site.url(testing.allocator, "/table.csv");
    defer testing.allocator.free(table_url);

    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    const tab = browser.hostTraversableId() orelse return error.NoTab;
    var recorder: Recorder = .{ .tab = tab };
    defer recorder.deinit();
    try browser.addListener(recorder.listener());
    defer browser.removeListener(recorder.listener());

    // The page loads: a document, whose ready_to_commit carries no body.
    try browser.navigateTraversable(tab, page_url);
    const Loaded = struct {
        browser: *Browser,
        tab: u64,
        fn met(self: *@This()) bool {
            const state = self.browser.traversableState(self.tab) orelse return true;
            return !state.navigating and state.loaded and !state.initial_about_blank;
        }
    };
    var loaded: Loaded = .{ .browser = browser, .tab = tab };
    try spinUntil(browser, &loaded, Loaded.met);
    try testing.expect(recorder.document);
    try testing.expectEqualStrings("", recorder.body.items);
    const before = browser.traversableState(tab).?;
    const commits_before = recorder.commits;
    {
        const seen = try evaluate(browser, "window.seen.join(',')");
        defer testing.allocator.free(seen);
        try testing.expectEqualStrings("DOMContentLoaded,load,pageshow", seen);
    }

    // The table: handed off - its body to the host, nothing to the page.
    try browser.navigateTraversable(tab, table_url);
    const HandedOff = struct {
        browser: *Browser,
        tab: u64,
        recorder: *Recorder,
        readies: u32,
        fn met(self: *@This()) bool {
            const state = self.browser.traversableState(self.tab) orelse return true;
            return self.recorder.readies > self.readies and !state.navigating;
        }
    };
    var handed: HandedOff = .{ .browser = browser, .tab = tab, .recorder = &recorder, .readies = recorder.readies };
    try spinUntil(browser, &handed, HandedOff.met);
    try testing.expect(recorder.download);
    try testing.expectEqualStrings(table, recorder.body.items);
    try testing.expect(std.mem.startsWith(u8, recorder.mime_type.items, "text/csv"));
    try testing.expectEqual(@as(u32, 1), site.count("/table.csv"));

    // The page: the same document, no commit, no new event.
    _ = try browser.runEventLoopBlocking(50);
    const after = browser.traversableState(tab).?;
    try testing.expectEqual(before.document_generation, after.document_generation);
    try testing.expectEqual(commits_before, recorder.commits);
    const url = try browser.traversableUrl(testing.allocator, tab);
    defer testing.allocator.free(url);
    try testing.expectEqualStrings(page_url, url);
    const seen = try evaluate(browser, "window.seen.join(',') + ' ' + document.title");
    defer testing.allocator.free(seen);
    try testing.expectEqualStrings("DOMContentLoaded,load,pageshow Before", seen);
}
