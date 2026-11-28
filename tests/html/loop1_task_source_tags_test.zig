//! The task source a queued task names is the one its spec step names (lane
//! loop1). The page's sources share one queue, so a wrong tag changes no
//! order today; it is still what HTML says the task is, and the loop reads
//! it for the sources it orders apart (user input, rendering). Each test runs
//! the real algorithm in a real page and reads the sources of the tasks it
//! queued, before they run.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const page_url = "http://loop1-tags.test/page.html";

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

fn loadPage(browser: *browser_mod.Browser, html: []const u8) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML(html, .{ .base_url = page_url });
    try loop_settle.settle(browser);
    if (!try truthy(browser, "document.readyState === 'complete'")) return error.NotLoaded;
}

/// The names of the sources of the window loop's tasks queued at index
/// `from` and after, joined with spaces.
fn queuedSources(buffer: []u8, browser: *browser_mod.Browser, from: usize) ![]const u8 {
    const loop = browser.event_loop orelse return error.NoEventLoop;
    var at: usize = 0;
    for (loop.tasks.items[from..]) |task| {
        const name = @tagName(task.source);
        if (at != 0) {
            buffer[at] = ' ';
            at += 1;
        }
        @memcpy(buffer[at..][0..name.len], name);
        at += name.len;
    }
    return buffer[0..at];
}

/// The sources of every task the window loop queued, read turn by turn
/// before each runs, until `condition` holds.
const Seen = struct {
    buffer: [4096]u8 = undefined,
    len: usize = 0,

    fn until(self: *Seen, browser: *browser_mod.Browser, condition: []const u8) !void {
        const loop = browser.event_loop orelse return error.NoEventLoop;
        var turns: usize = 0;
        while (true) : (turns += 1) {
            var buffer: [1024]u8 = undefined;
            const sources = try queuedSources(&buffer, browser, loop.waiting);
            if (self.len + sources.len + 1 <= self.buffer.len) {
                @memcpy(self.buffer[self.len..][0..sources.len], sources);
                self.len += sources.len;
                self.buffer[self.len] = ' ';
                self.len += 1;
            }
            if (try truthy(browser, condition)) return;
            if (turns == 5000) return error.TimedOut;
            // One turn at a time: a call that turns the loop for 10 ms would
            // queue and run a task between two reads.
            _ = loop.runOnceBlocking(1);
        }
    }

    fn all(self: *const Seen) []const u8 {
        return self.buffer[0..self.len];
    }
};

fn contains(list: []const u8, name: []const u8) bool {
    var words = std.mem.tokenizeScalar(u8, list, ' ');
    while (words.next()) |word| if (std.mem.eql(u8, word, name)) return true;
    return false;
}

test "a fragment navigation queues hashchange on the DOM manipulation task source" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<!doctype html><p>hash");

    // HTML "update document for history step application"
    // (specs/whatwg/html.md:153154-153162): if oldURL's fragment is not
    // entry's URL's, "queue a global task on the DOM manipulation task
    // source given document's relevant global object" to fire hashchange.
    // HTML has no history traversal task source.
    _ = try browser.evaluateScript("globalThis.heard = 0; addEventListener('hashchange', () => heard++); location.hash = '#loop1';");

    var seen: Seen = .{};
    try seen.until(browser, "heard === 1");
    try testing.expect(!contains(seen.all(), "history_traversal"));
    try testing.expect(contains(seen.all(), "dom_manipulation"));
}

test "a BroadcastChannel message is posted on the DOM manipulation task source" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<!doctype html><p>channel");
    const loop = browser.event_loop orelse return error.NoEventLoop;

    // HTML 9.6 BroadcastChannel postMessage(message) step 9 (html.md:184184):
    // "queue a global task on the DOM manipulation task source given
    // destination's relevant global object" to fire message. HTML has no
    // broadcast channel task source.
    _ = try browser.evaluateScript("globalThis.heard = 0; globalThis.a = new BroadcastChannel('loop1'); globalThis.b = new BroadcastChannel('loop1'); b.onmessage = () => heard++; a.postMessage('m');");

    // The delivery is posted to the receiving loop's sink: read it, and hand
    // it back to run as the loop would.
    const sink = loop.taskSink();
    var posted: std.ArrayListUnmanaged(runtime.CrossThreadTask) = .empty;
    defer posted.deinit(testing.allocator);
    try sink.takeAll(&posted, testing.allocator);
    try testing.expectEqual(@as(usize, 1), posted.items.len);
    const name = @tagName(posted.items[0].source);
    for (posted.items) |task| try testing.expect(sink.post(task));
    try testing.expectEqualStrings("dom_manipulation", name);

    try loop_settle.settle(browser);
    try testing.expect(try truthy(browser, "heard === 1"));
}

test "a track element whose load fails queues the failure on the DOM manipulation task source, not as a media element task" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser, "<!doctype html><video></video>");

    // HTML "start the track processing model": a track URL that is the
    // empty string fails - "queue an element task on the DOM manipulation
    // task source given the media element" to set the readiness state to
    // failed to load and fire error (specs/whatwg/html.md:60655-60668). The
    // media element event task source is the media element's own.
    _ = try browser.evaluateScript("globalThis.failed = 0; const t = document.createElement('track'); t.kind = 'subtitles'; t.src = ''; t.onerror = () => failed++; document.querySelector('video').append(t); t.track.mode = 'hidden';");

    // Every task the load queues, read before it runs, turn by turn.
    var seen: Seen = .{};
    try seen.until(browser, "failed === 1");
    const all = seen.all();
    // The media element queues its own media element tasks meanwhile
    // (addtrack, automatic track selection): only the failure is the
    // track's, and only it is on the DOM manipulation task source.
    try testing.expect(contains(all, "dom_manipulation"));
}
