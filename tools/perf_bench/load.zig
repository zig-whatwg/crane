//! perf_bench load: concurrent page loads over the Chrome DevTools Protocol
//! (GH #208; lane conc1, tmp/plans/conc1-design.md section 1).
//!
//!   perf_bench load --engine=crane|chrome --bin=<path> --out=<dir>
//!                   [--ctx] [--concurrency=5] [--pages=40] [--timeout-ms=20000]
//!                   [--urls=<file>] [--net] [--port=9410] [--no-warmup]
//!
//! The external stress harness that found #208 (an automation client's: one
//! CDP daemon, a list of 12 sites, time to Page.loadEventFired), as a tool:
//! the browser started with its CDP port, one WebSocket to its browser
//! target, `concurrency` pages loading at once until `pages` have loaded -
//! each in the default browser context, or with --ctx in a context of its
//! own (Target.createBrowserContext, disposed 500 ms after its page closes,
//! as the harness did). A page is made, attached (flat session), told
//! Page.enable and navigated; then its readyState is read every 500 ms
//! until it is "complete" on a URL that is not about:blank (a tab whose
//! navigation has not committed yet answers "complete" from its initial
//! about:blank: the harness counted those as loads) or its timeout passes.
//! A page loaded when Page.loadEventFired came or that readyState was read.
//! --net enables the Network domain on each page and lists, for a page that
//! never loaded, the requests still open at its timeout.
//!
//! Out: <out>/results.jsonl (one row per page), <out>/summary.json, and one
//! summary line; the browser's output in <out>/browser.log; the process
//! tree's CPU and footprint each second in <out>/proc.jsonl (proc.zig).
//! The figures are the harness's: the median is the sorted values' element
//! at index n/2, the p95 the one at n*0.95.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const cdp = @import("cdp.zig");
const proc = @import("proc.zig");

pub const Engine = enum { crane, chrome };

/// The harness's list: sites that load in under 10 s on a fresh daemon.
pub const default_urls = [_][]const u8{
    "https://bandcamp.com/",
    "https://old.reddit.com/r/gardening/",
    "https://www.goodreads.com/",
    "https://pixabay.com/",
    "https://caniuse.com/",
    "https://codepen.io/",
    "https://www.netlify.com/",
    "https://ghost.org/",
    "https://sentry.io/",
    "https://redis.io/",
    "https://store.steampowered.com/",
    "https://www.pexels.com/",
};

pub const Options = struct {
    engine: Engine = .crane,
    bin: []const u8 = "",
    /// --ctx: each page in a browser context of its own.
    contexts: bool = false,
    concurrency: u32 = 5,
    pages: u32 = 40,
    /// How long a page may take to load.
    timeout_ms: u32 = 20_000,
    /// How often a loading page's readyState is read.
    poll_ms: u32 = 500,
    /// How long a command may go unanswered.
    command_timeout_ms: u32 = 20_000,
    /// A page's context is disposed this long after the page closes.
    dispose_delay_ms: u32 = 500,
    net: bool = false,
    urls: []const []const u8 = &default_urls,
    /// Loaded alone before the timed pages, and not counted; null: none.
    warmup_url: ?[]const u8 = "https://example.com/",
    out: []const u8 = "",
    port: u16 = 9410,
};

/// What a page's steps took, ms; null for a step not taken.
pub const Steps = struct {
    create_context: ?i64 = null,
    create_target: ?i64 = null,
    attach: ?i64 = null,
    page_enable: ?i64 = null,
    navigate: ?i64 = null,
};

pub const OpenRequest = struct {
    url: []const u8,
    /// When it was sent, ms after the page started.
    at_ms: i64,
    type: []const u8,
};

/// One page's result: the harness's row.
pub const Row = struct {
    n: u32,
    url: []const u8,
    ok: bool = false,
    /// From the page's start to its end.
    ms: i64 = 0,
    load_ms: ?i64 = null,
    complete_ms: ?i64 = null,
    steps: Steps = .{},
    title: []const u8 = "",
    /// Readiness reads that were answered with an error or not at all.
    eval_fails: u32 = 0,
    /// The last readyState read and its URL, for a page that never loaded.
    last_state: []const u8 = "",
    /// --net: requests the page sent, and those still open at its end.
    requests: u32 = 0,
    open: []const OpenRequest = &.{},
    /// Readiness reads that ran outside the page's top frame (a
    /// Runtime.evaluate with no contextId runs in the main world).
    not_top: u32 = 0,
    err: ?[]const u8 = null,
};

/// Where the driver's commands go.
pub const Transport = struct {
    context: *anyopaque,
    send: *const fn (context: *anyopaque, text: []const u8) anyerror!void,
};

/// The load's state, driven by the messages the browser sends (`handle`)
/// and the clock (`tick`); every time is ms on the caller's clock.
pub const Driver = struct {
    /// What outlives a message: ids, URLs, rows. An arena: the tool's run.
    arena: Allocator,
    options: *const Options,
    transport: Transport,
    rows: std.ArrayList(Row) = .empty,
    /// Target.disposeBrowserContext answers, ms (--ctx).
    dispose_ms: std.ArrayList(i64) = .empty,

    pub fn init(arena: Allocator, options: *const Options, transport: Transport) Driver {
        return .{ .arena = arena, .options = options, .transport = transport };
    }

    /// The first pages: the warm-up page alone, or the first `concurrency`.
    pub fn start(self: *Driver, now: i64) !void {
        _ = self;
        _ = now;
    }

    /// One message from the browser.
    pub fn handle(self: *Driver, text: []const u8, now: i64) !void {
        _ = self;
        _ = text;
        _ = now;
    }

    /// What the clock moves: readiness reads, timeouts, disposals, new pages.
    pub fn tick(self: *Driver, now: i64) !void {
        _ = self;
        _ = now;
    }

    /// Every page has loaded or failed, and every disposal has been sent.
    pub fn done(self: *const Driver) bool {
        _ = self;
        return false;
    }

    /// The latest time the caller may wait until before its next `tick`.
    pub fn nextWake(self: *const Driver, now: i64) i64 {
        _ = self;
        return now + 50;
    }
};

/// The load's figures over its rows (the harness's definitions).
pub const Summary = struct {
    pages: u32 = 0,
    ok: u32 = 0,
    failed: u32 = 0,
    load_median_ms: ?i64 = null,
    load_p95_ms: ?i64 = null,
    load_max_ms: ?i64 = null,
    sites: []const Site = &.{},

    pub const Site = struct {
        host: []const u8,
        ok: u32 = 0,
        failed: u32 = 0,
        median_ms: ?i64 = null,
    };
};

pub fn summarize(arena: Allocator, rows: []const Row) !Summary {
    _ = arena;
    _ = rows;
    return .{};
}

/// The browser's command line: its CDP port, no first-run UI, and (Chrome)
/// a profile of its own under `profile_dir`.
pub fn launchArgv(arena: Allocator, engine: Engine, bin: []const u8, port: u16, profile_dir: []const u8) ![]const []const u8 {
    _ = arena;
    _ = engine;
    _ = bin;
    _ = port;
    _ = profile_dir;
    return &.{};
}

/// The URLs of `path`, one per line; blank lines and `#` comments skipped.
pub fn readUrls(arena: Allocator, io: Io, path: []const u8) ![]const []const u8 {
    _ = arena;
    _ = io;
    _ = path;
    return &.{};
}

/// The load: start the browser, drive it, write the results. Its exit code.
pub fn run(gpa: Allocator, arena: Allocator, io: Io, options: *const Options) !u8 {
    _ = gpa;
    _ = arena;
    _ = io;
    _ = options;
    return 2;
}

// ============================================================================
// Tests: the driver against a scripted browser.
// ============================================================================

const testing = std.testing;

/// Records what the driver sends; answers nothing by itself.
const FakeBrowser = struct {
    arena: Allocator,
    sent: std.ArrayList([]const u8) = .empty,
    /// The ids of the commands answered so far.
    replied: std.AutoHashMapUnmanaged(u32, void) = .empty,

    fn transport(self: *FakeBrowser) Transport {
        return .{ .context = self, .send = send };
    }

    fn send(context: *anyopaque, text: []const u8) anyerror!void {
        const self: *FakeBrowser = @ptrCast(@alignCast(context));
        try self.sent.append(self.arena, try self.arena.dupe(u8, text));
    }

    const Sent = struct { id: u32, method: []const u8, params: std.json.Value, session: ?[]const u8 };

    fn at(self: *FakeBrowser, i: usize) !Sent {
        const v = try std.json.parseFromSliceLeaky(std.json.Value, self.arena, self.sent.items[i], .{});
        return .{
            .id = @intCast(v.object.get("id").?.integer),
            .method = v.object.get("method").?.string,
            .params = v.object.get("params") orelse .null,
            .session = if (v.object.get("sessionId")) |s| s.string else null,
        };
    }

    fn last(self: *FakeBrowser) !Sent {
        return self.at(self.sent.items.len - 1);
    }

    /// The sent commands' methods, in order, from index `from`.
    fn methods(self: *FakeBrowser, from: usize) ![]const []const u8 {
        var out: std.ArrayList([]const u8) = .empty;
        for (from..self.sent.items.len) |i| try out.append(self.arena, (try self.at(i)).method);
        return out.items;
    }

    /// The command with `method` sent last, or null.
    fn lastOf(self: *FakeBrowser, method: []const u8) !?Sent {
        var i = self.sent.items.len;
        while (i > 0) {
            i -= 1;
            const s = try self.at(i);
            if (std.mem.eql(u8, s.method, method)) return s;
        }
        return null;
    }

    fn reply(self: *FakeBrowser, d: *Driver, id: u32, result: []const u8, now: i64) !void {
        try self.replied.put(self.arena, id, {});
        try d.handle(try std.fmt.allocPrint(self.arena, "{{\"id\":{d},\"result\":{s}}}", .{ id, result }), now);
    }

    /// Answer the last command (it must be `method`) with `result`.
    fn answer(self: *FakeBrowser, d: *Driver, method: []const u8, result: []const u8, now: i64) !void {
        const s = try self.last();
        try testing.expectEqualStrings(method, s.method);
        try self.reply(d, s.id, result, now);
    }

    fn event(self: *FakeBrowser, d: *Driver, session: []const u8, method: []const u8, params: []const u8, now: i64) !void {
        try d.handle(try std.fmt.allocPrint(self.arena, "{{\"method\":\"{s}\",\"sessionId\":\"{s}\",\"params\":{s}}}", .{ method, session, params }), now);
    }

    /// Take a page from about:blank to its navigation's answer: targets T<k>,
    /// sessions S<k>.
    fn open(self: *FakeBrowser, d: *Driver, k: u32, now: i64) !void {
        try self.answer(d, "Target.createTarget", try std.fmt.allocPrint(self.arena, "{{\"targetId\":\"T{d}\"}}", .{k}), now);
        try self.answer(d, "Target.attachToTarget", try std.fmt.allocPrint(self.arena, "{{\"sessionId\":\"S{d}\"}}", .{k}), now);
        try self.answer(d, "Page.enable", "{}", now);
        try self.answer(d, "Page.navigate", "{\"frameId\":\"F\"}", now);
    }

    fn readiness(state: []const u8, title: []const u8, href: []const u8, top: bool) ![]const u8 {
        var buf: [512]u8 = undefined;
        const text = try std.fmt.bufPrint(&buf, "{{\"result\":{{\"type\":\"object\",\"value\":[\"{s}\",\"{s}\",\"{s}\",{}]}}}}", .{ state, title, href, top });
        return testing.allocator.dupe(u8, text);
    }
};

fn testOptions() Options {
    return .{ .warmup_url = null, .concurrency = 1, .pages = 1, .urls = &.{"https://a.test/"} };
}

test "a page in the default context: createTarget, a flat attach, Page.enable, navigate, then its readyState every poll" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    const options = testOptions();
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    const create = try fake.last();
    try testing.expectEqualStrings("Target.createTarget", create.method);
    try testing.expectEqualStrings("about:blank", create.params.object.get("url").?.string);
    try testing.expect(create.params.object.get("browserContextId") == null);
    try fake.answer(&d, "Target.createTarget", "{\"targetId\":\"T1\"}", 3);
    const attach = try fake.last();
    try testing.expectEqualStrings("Target.attachToTarget", attach.method);
    try testing.expectEqualStrings("T1", attach.params.object.get("targetId").?.string);
    try testing.expect(attach.params.object.get("flatten").?.bool);
    try fake.answer(&d, "Target.attachToTarget", "{\"sessionId\":\"S1\"}", 4);
    const enable = try fake.last();
    try testing.expectEqualStrings("Page.enable", enable.method);
    try testing.expectEqualStrings("S1", enable.session.?);
    try fake.answer(&d, "Page.enable", "{}", 5);
    const nav = try fake.last();
    try testing.expectEqualStrings("Page.navigate", nav.method);
    try testing.expectEqualStrings("https://a.test/", nav.params.object.get("url").?.string);
    try fake.answer(&d, "Page.navigate", "{\"frameId\":\"F\"}", 100);
    // No read before the poll interval has passed.
    const before = fake.sent.items.len;
    try d.tick(599);
    try testing.expectEqual(before, fake.sent.items.len);
    try d.tick(600);
    const read = try fake.last();
    try testing.expectEqualStrings("Runtime.evaluate", read.method);
    try testing.expectEqualStrings("S1", read.session.?);
    try testing.expect(read.params.object.get("contextId") == null);
    try testing.expect(read.params.object.get("returnByValue").?.bool);
    try testing.expectEqual(@as(usize, 5), fake.sent.items.len);
    try testing.expectEqual(@as(usize, 0), d.rows.items.len);
}

test "readyState complete on about:blank is the tab before its navigation commits, not a load" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    const options = testOptions();
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try fake.open(&d, 1, 10);
    try d.tick(510);
    const blank = try FakeBrowser.readiness("complete", "", "about:blank", true);
    defer testing.allocator.free(blank);
    try fake.answer(&d, "Runtime.evaluate", blank, 520);
    try testing.expectEqual(@as(usize, 0), d.rows.items.len);
    try d.tick(1020);
    const page = try FakeBrowser.readiness("complete", "A page", "https://a.test/", true);
    defer testing.allocator.free(page);
    try fake.answer(&d, "Runtime.evaluate", page, 1030);
    try testing.expectEqual(@as(usize, 1), d.rows.items.len);
    const row = d.rows.items[0];
    try testing.expect(row.ok);
    try testing.expectEqual(@as(?i64, 1030), row.complete_ms);
    try testing.expectEqual(@as(?i64, null), row.load_ms);
    try testing.expectEqualStrings("A page", row.title);
    // The page's target is closed as it ends.
    const close = (try fake.lastOf("Target.closeTarget")).?;
    try testing.expectEqualStrings("T1", close.params.object.get("targetId").?.string);
    try testing.expect(d.done());
}

test "Page.loadEventFired on the page's own session is its load; another session's is not" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    const options = testOptions();
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try fake.open(&d, 1, 10);
    try fake.event(&d, "S9", "Page.loadEventFired", "{\"timestamp\":1}", 200);
    try fake.event(&d, "S1", "Page.loadEventFired", "{\"timestamp\":1}", 300);
    try fake.event(&d, "S1", "Page.loadEventFired", "{\"timestamp\":2}", 400);
    try d.tick(510);
    const page = try FakeBrowser.readiness("complete", "A", "https://a.test/", true);
    defer testing.allocator.free(page);
    try fake.answer(&d, "Runtime.evaluate", page, 520);
    try testing.expectEqual(@as(?i64, 300), d.rows.items[0].load_ms);
}

test "a context per page: createBrowserContext first, the target made in it, disposed after the page closes" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    var options = testOptions();
    options.contexts = true;
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try fake.answer(&d, "Target.createBrowserContext", "{\"browserContextId\":\"C1\"}", 2);
    const create = try fake.last();
    try testing.expectEqualStrings("Target.createTarget", create.method);
    try testing.expectEqualStrings("C1", create.params.object.get("browserContextId").?.string);
    try fake.open(&d, 1, 3);
    try d.tick(503);
    const page = try FakeBrowser.readiness("complete", "A", "https://a.test/", true);
    defer testing.allocator.free(page);
    try fake.answer(&d, "Runtime.evaluate", page, 510);
    try testing.expectEqual(@as(?i64, 2), d.rows.items[0].steps.create_context);
    // Disposed dispose_delay_ms after the page closed, not before.
    try testing.expect((try fake.lastOf("Target.disposeBrowserContext")) == null);
    try testing.expect(!d.done());
    try d.tick(1009);
    try testing.expect((try fake.lastOf("Target.disposeBrowserContext")) == null);
    try d.tick(1010);
    const dispose = (try fake.lastOf("Target.disposeBrowserContext")).?;
    try testing.expectEqualStrings("C1", dispose.params.object.get("browserContextId").?.string);
    try testing.expect(d.done());
    try fake.reply(&d, dispose.id, "{}", 1013);
    try testing.expectEqualSlices(i64, &.{3}, d.dispose_ms.items);
}

test "a page that never loads ends at its timeout, failed, with its last readyState and the requests still open" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    var options = testOptions();
    options.net = true;
    options.timeout_ms = 2_000;
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try fake.answer(&d, "Target.createTarget", "{\"targetId\":\"T1\"}", 1);
    try fake.answer(&d, "Target.attachToTarget", "{\"sessionId\":\"S1\"}", 2);
    // --net: the Network domain before the page's.
    try fake.answer(&d, "Network.enable", "{}", 3);
    try fake.answer(&d, "Page.enable", "{}", 4);
    try fake.answer(&d, "Page.navigate", "{\"frameId\":\"F\"}", 5);
    try fake.event(&d, "S1", "Network.requestWillBeSent", "{\"requestId\":\"r1\",\"type\":\"Document\",\"request\":{\"url\":\"https://a.test/\"}}", 6);
    try fake.event(&d, "S1", "Network.requestWillBeSent", "{\"requestId\":\"r2\",\"type\":\"Image\",\"request\":{\"url\":\"https://ads.test/pixel\"}}", 300);
    try fake.event(&d, "S1", "Network.loadingFinished", "{\"requestId\":\"r1\"}", 310);
    var now: i64 = 505;
    while (d.rows.items.len == 0 and now < 5_000) : (now += 500) {
        try d.tick(now);
        const s = try fake.last();
        if (std.mem.eql(u8, s.method, "Runtime.evaluate") and !fake.replied.contains(s.id)) {
            const stuck = try FakeBrowser.readiness("interactive", "", "https://a.test/", true);
            defer testing.allocator.free(stuck);
            try fake.reply(&d, s.id, stuck, now + 1);
        }
    }
    try testing.expectEqual(@as(usize, 1), d.rows.items.len);
    const row = d.rows.items[0];
    try testing.expect(!row.ok);
    try testing.expect(row.ms >= 2_000 and row.ms < 2_500);
    try testing.expectEqualStrings("interactive https://a.test/", row.last_state);
    try testing.expectEqual(@as(u32, 2), row.requests);
    try testing.expectEqual(@as(usize, 1), row.open.len);
    try testing.expectEqualStrings("https://ads.test/pixel", row.open[0].url);
    try testing.expectEqualStrings("Image", row.open[0].type);
    try testing.expectEqual(@as(i64, 300), row.open[0].at_ms);
}

test "a readiness read that ran outside the top frame is counted" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    const options = testOptions();
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try fake.open(&d, 1, 10);
    try d.tick(510);
    const frame = try FakeBrowser.readiness("interactive", "", "https://ads.test/frame", false);
    defer testing.allocator.free(frame);
    try fake.answer(&d, "Runtime.evaluate", frame, 515);
    try d.tick(1015);
    const page = try FakeBrowser.readiness("complete", "A", "https://a.test/", true);
    defer testing.allocator.free(page);
    try fake.answer(&d, "Runtime.evaluate", page, 1020);
    try testing.expectEqual(@as(u32, 1), d.rows.items[0].not_top);
}

test "a command answered with an error fails its page; an unanswered readiness read counts and the page goes on" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    var options = testOptions();
    options.pages = 2;
    options.command_timeout_ms = 1_000;
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    const create = try fake.last();
    try d.handle(try std.fmt.allocPrint(arena, "{{\"id\":{d},\"error\":{{\"code\":-32000,\"message\":\"Failed to open a new tab\"}}}}", .{create.id}), 5);
    try testing.expectEqual(@as(usize, 1), d.rows.items.len);
    try testing.expect(!d.rows.items[0].ok);
    try testing.expect(std.mem.indexOf(u8, d.rows.items[0].err.?, "Failed to open a new tab") != null);
    // The next page starts at once.
    try fake.open(&d, 2, 6);
    try d.tick(506);
    const read = try fake.last();
    try testing.expectEqualStrings("Runtime.evaluate", read.method);
    // Unanswered for command_timeout_ms: a failed read, and the next one follows.
    try d.tick(1506);
    try d.tick(2006);
    const again = try fake.last();
    try testing.expectEqualStrings("Runtime.evaluate", again.method);
    try testing.expect(again.id != read.id);
    const page = try FakeBrowser.readiness("complete", "B", "https://a.test/", true);
    defer testing.allocator.free(page);
    try fake.reply(&d, again.id, page, 2010);
    try testing.expectEqual(@as(usize, 2), d.rows.items.len);
    try testing.expectEqual(@as(u32, 1), d.rows.items[1].eval_fails);
    try testing.expect(d.rows.items[1].ok);
}

test "the warm-up page loads alone and is not counted; then C pages at once, N in all, the URLs in order" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var fake: FakeBrowser = .{ .arena = arena };
    const options: Options = .{ .concurrency = 2, .pages = 5, .urls = &.{ "https://a.test/", "https://b.test/", "https://c.test/" }, .warmup_url = "https://warm.test/" };
    var d = Driver.init(arena, &options, fake.transport());
    try d.start(0);
    try testing.expectEqual(@as(usize, 1), fake.sent.items.len);
    try fake.open(&d, 0, 1);
    try testing.expectEqualStrings("https://warm.test/", (try fake.lastOf("Page.navigate")).?.params.object.get("url").?.string);
    try fake.event(&d, "S0", "Page.loadEventFired", "{}", 50);
    try d.tick(501);
    const warm = try FakeBrowser.readiness("complete", "W", "https://warm.test/", true);
    defer testing.allocator.free(warm);
    try fake.answer(&d, "Runtime.evaluate", warm, 502);
    try testing.expectEqual(@as(usize, 0), d.rows.items.len);
    // The warm-up page's end starts two pages together.
    var created: usize = 0;
    for (try fake.methods(5)) |m| {
        if (std.mem.eql(u8, m, "Target.createTarget")) created += 1;
    }
    try testing.expectEqual(@as(usize, 2), created);
    // Answer every command as it is sent; note which URL each page navigated to.
    var navigated: std.ArrayList([]const u8) = .empty;
    var now: i64 = 600;
    while (!d.done() and now < 100_000) : (now += 10) {
        try d.tick(now);
        var i: usize = 0;
        while (i < fake.sent.items.len) : (i += 1) {
            const s = try fake.at(i);
            if (fake.replied.contains(s.id)) continue;
            if (std.mem.eql(u8, s.method, "Target.createTarget")) {
                try fake.reply(&d, s.id, try std.fmt.allocPrint(arena, "{{\"targetId\":\"T{d}\"}}", .{s.id}), now);
            } else if (std.mem.eql(u8, s.method, "Target.attachToTarget")) {
                try fake.reply(&d, s.id, try std.fmt.allocPrint(arena, "{{\"sessionId\":\"S{d}\"}}", .{s.id}), now);
            } else if (std.mem.eql(u8, s.method, "Page.navigate")) {
                try navigated.append(arena, s.params.object.get("url").?.string);
                try fake.reply(&d, s.id, "{}", now);
            } else if (std.mem.eql(u8, s.method, "Runtime.evaluate")) {
                const loaded = try FakeBrowser.readiness("complete", "P", "https://x.test/", true);
                defer testing.allocator.free(loaded);
                try fake.reply(&d, s.id, loaded, now);
            } else {
                try fake.reply(&d, s.id, "{}", now);
            }
        }
    }
    try testing.expectEqual(@as(usize, 5), d.rows.items.len);
    try testing.expect(navigated.items.len >= 5);
    try testing.expectEqualStrings("https://a.test/", navigated.items[0]);
    try testing.expectEqualStrings("https://b.test/", navigated.items[1]);
    try testing.expectEqualStrings("https://c.test/", navigated.items[2]);
    try testing.expectEqualStrings("https://a.test/", navigated.items[3]);
    for (d.rows.items) |row| try testing.expect(row.ok and row.n >= 1 and row.n <= 5);
}

test "the summary: the harness's median and p95 over loaded pages, failures apart, per site" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const rows = [_]Row{
        .{ .n = 1, .url = "https://a.test/", .ok = true, .load_ms = 100, .complete_ms = 150 },
        .{ .n = 2, .url = "https://b.test/x", .ok = true, .complete_ms = 400 },
        .{ .n = 3, .url = "https://a.test/", .ok = true, .load_ms = 300 },
        .{ .n = 4, .url = "https://b.test/x", .ok = false, .ms = 20_000 },
        .{ .n = 5, .url = "https://a.test/", .ok = true, .load_ms = 200 },
    };
    const s = try summarize(arena, &rows);
    try testing.expectEqual(@as(u32, 5), s.pages);
    try testing.expectEqual(@as(u32, 4), s.ok);
    try testing.expectEqual(@as(u32, 1), s.failed);
    // Loaded figures: the load event's time, else the readyState's: 100, 200, 300, 400.
    try testing.expectEqual(@as(?i64, 300), s.load_median_ms); // index 4/2 = 2 of the sorted four
    try testing.expectEqual(@as(?i64, 400), s.load_p95_ms); // index floor(4 * 0.95) = 3
    try testing.expectEqual(@as(?i64, 400), s.load_max_ms);
    try testing.expectEqual(@as(usize, 2), s.sites.len);
    try testing.expectEqualStrings("a.test", s.sites[0].host);
    try testing.expectEqual(@as(u32, 3), s.sites[0].ok);
    try testing.expectEqual(@as(?i64, 200), s.sites[0].median_ms);
    try testing.expectEqualStrings("b.test", s.sites[1].host);
    try testing.expectEqual(@as(u32, 1), s.sites[1].ok);
    try testing.expectEqual(@as(u32, 1), s.sites[1].failed);
}

test "the command lines: Crane's CDP port with MCP off; Chrome headless with a profile of its own" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const crane = try launchArgv(arena, .crane, "/x/crane", 9410, "/out/profile");
    try testing.expectEqual(@as(usize, 4), crane.len);
    try testing.expectEqualStrings("/x/crane", crane[0]);
    try testing.expectEqualStrings("--accept-insecure-certs", crane[1]);
    try testing.expectEqualStrings("--remote-debugging-port=9410", crane[2]);
    try testing.expectEqualStrings("--mcp-port=off", crane[3]);
    const chrome = try launchArgv(arena, .chrome, "/x/chrome", 9411, "/out/profile");
    try testing.expectEqualStrings("/x/chrome", chrome[0]);
    try testing.expectEqualStrings("--headless=new", chrome[1]);
    try testing.expectEqualStrings("--remote-debugging-port=9411", chrome[2]);
    try testing.expectEqualStrings("--user-data-dir=/out/profile", chrome[3]);
    try testing.expectEqualStrings("about:blank", chrome[chrome.len - 1]);
}

test "a URL list: one per line, blank lines and comments skipped" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "urls.txt", .data = "# the list\nhttps://a.test/\n\n  https://b.test/x  \r\n# done\n" });
    const path = try tmp.dir.realPathFileAlloc(testing.io, "urls.txt", arena);
    const urls = try readUrls(arena, testing.io, path);
    try testing.expectEqual(@as(usize, 2), urls.len);
    try testing.expectEqualStrings("https://a.test/", urls[0]);
    try testing.expectEqualStrings("https://b.test/x", urls[1]);
}
