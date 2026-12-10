//! Each Browser's fetch observer on a network context its Profile's Browsers
//! share (lane conc1 B5b, GH #208; ruling conc1-33 (b)).
//!
//! The context is the Profile's (tests/html/conc1_profile_network_test.zig);
//! its fetch observers - a Browser's DevTools Network and Fetch domains -
//! are one per installing thread, each Browser's window thread, so each
//! hears only its own Browser's fetches; and a Browser's end clears its
//! thread's, so a later Browser the OS gives the same thread id starts with
//! none (fetch.network.NetworkContext's unit test reuses an id on purpose).
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const fetch = @import("fetch");
const http = @import("hc1_http_server.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;

const page_url = "http://localhost/page.html";

const routes = [_]http.Route{
    .{ .path = "/from-a.txt", .body = "a", .cache_control = "no-store" },
    .{ .path = "/from-b.txt", .body = "b", .cache_control = "no-store" },
};

const Job = struct {
    url: []const u8 = page_url,
    source: []const u8 = "true",
    open: bool = false,
    result: bool = false,
    want_text: bool = false,
    text: ?[]u8 = null,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Job = @ptrCast(@alignCast(ctx.?));
        self.steps(b) catch |err| {
            self.failure = err;
        };
    }

    fn steps(self: *Job, b: *Browser) !void {
        if (self.open) {
            try b.navigateWithOptions(self.url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML("<!doctype html><body></body>", .{ .base_url = self.url });
        }
        const held = try b.evaluateScript(self.source);
        defer held.release();
        const realm = b.getRealm() orelse return error.NoRealm;
        if (self.want_text) {
            self.text = try engine.convertToDOMString(realm, held.borrow(), testing.allocator);
            return;
        }
        self.result = engine.toBoolean(realm, held.borrow());
    }
};

fn textOn(host: *BrowserHost, source: []const u8) ![]u8 {
    var job: Job = .{ .source = source, .want_text = true };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    return job.text.?;
}

fn openPageAt(host: *BrowserHost, url: []const u8) !void {
    var job: Job = .{ .url = url, .open = true };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    // The Browser's current realm is the new page's only from its loop's
    // next turn.
    var tries: usize = 0;
    while (tries < 250) : (tries += 1) {
        const href = try textOn(host, "location.href");
        defer testing.allocator.free(href);
        if (std.mem.eql(u8, href, url)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    return error.PageNotShown;
}

fn openPage(host: *BrowserHost) !void {
    return openPageAt(host, page_url);
}

fn truthy(host: *BrowserHost, source: []const u8) !bool {
    var job: Job = .{ .source = source };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    return job.result;
}

fn expectOn(host: *BrowserHost, source: []const u8) !void {
    if (!try truthy(host, source)) {
        std.debug.print("false: {s}\n", .{source});
        return error.ScriptAnsweredFalse;
    }
}

/// Until `source` answers true on `host`'s page (its loop runs meanwhile).
fn waitOn(host: *BrowserHost, source: []const u8) !void {
    var tries: usize = 0;
    while (tries < 500) : (tries += 1) {
        if (try truthy(host, source)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    std.debug.print("timed out waiting for: {s}\n", .{source});
    return error.TimedOut;
}

/// `path`'s text, fetched by `host`'s page (a promise awaited by polling).
fn fetchText(host: *BrowserHost, comptime path: []const u8) ![]u8 {
    try expectOn(host, "globalThis.fetched = undefined; fetch('" ++ path ++ "').then(r => r.text()).then(t => { globalThis.fetched = t; }, e => { globalThis.fetched = 'failed: ' + e.name; }); true");
    try waitOn(host, "globalThis.fetched !== undefined");
    return textOn(host, "globalThis.fetched");
}

fn expectFetched(host: *BrowserHost, comptime path: []const u8, want: []const u8) !void {
    const got = try fetchText(host, path);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(want, got);
}

const Options = struct { user_agent: ?[]const u8 = null };

fn start(allocator: std.mem.Allocator, profile: ?*Profile, server: *http.Server, options: Options) !*BrowserHost {
    var proxy_buf: [64]u8 = undefined;
    const proxy = try server.proxyUrl(&proxy_buf);
    return BrowserHost.start(allocator, .{
        .snapshot_path = "",
        .profile = profile,
        .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        .user_agent = options.user_agent,
    });
}

/// What a Browser's thread reads of its network context.
const NetworkOf = struct {
    network: ?*fetch.network.NetworkContext = null,
    thread: u64 = 0,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *NetworkOf = @ptrCast(@alignCast(ctx.?));
        const network = b.scope.of(fetch.network.NetworkContext) catch |err| {
            self.failure = err;
            return;
        };
        self.network = network;
        self.thread = @intCast(std.Thread.getCurrentId());
    }
};

fn networkOf(host: *BrowserHost) !NetworkOf {
    var of: NetworkOf = .{};
    try host.call(&of, NetworkOf.run);
    if (of.failure) |err| return err;
    return of;
}

/// A fetch observer that counts the test's fetches it is told of: its own
/// Browser's (`own`, a path) and the other Browser's (`other`). A page's own
/// other requests (its icon) count as neither.
const Counting = struct {
    own: []const u8,
    other: []const u8,
    own_seen: std.atomic.Value(u32) = .init(0),
    other_seen: std.atomic.Value(u32) = .init(0),

    fn observer(self: *Counting) fetch.network.observer.Observer {
        return .{ .context = self, .will_send_request = willSend };
    }

    fn willSend(context: *anyopaque, request: *const fetch.internal.InternalRequest) u64 {
        const self: *Counting = @ptrCast(@alignCast(context));
        const url = request.currentUrl();
        if (std.mem.endsWith(u8, url, self.own)) _ = self.own_seen.fetchAdd(1, .acq_rel);
        if (std.mem.endsWith(u8, url, self.other)) _ = self.other_seen.fetchAdd(1, .acq_rel);
        return 0;
    }
};

/// Install (or, with null, clear) `counting` as the fetch observer of the
/// Browser's thread, as its DevTools does.
const Observe = struct {
    counting: ?*Counting,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Observe = @ptrCast(@alignCast(ctx.?));
        const network = b.scope.of(fetch.network.NetworkContext) catch |err| {
            self.failure = err;
            return;
        };
        if (self.counting) |counting| network.setObserver(counting.observer()) catch |err| {
            self.failure = err;
        } else network.clearObserver();
    }
};

fn observe(host: *BrowserHost, counting: ?*Counting) !void {
    var job: Observe = .{ .counting = counting };
    try host.call(&job, Observe.run);
    if (job.failure) |err| return err;
}

test "a shared Profile: each Browser's fetch observer hears its own Browser's fetches only, and a Browser that ends leaves none behind for its thread" {
    // [ruling conc1-33] (b). The context is shared; its observers are one
    // per installing thread (each Browser's window thread, its DevTools),
    // and a Browser's end clears its thread's, so a thread id the OS hands
    // to a later Browser starts with no observer (NetworkContext's unit
    // test reuses one on purpose).
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const b = try start(testing.allocator, profile, server, .{});
    defer b.stop();
    try openPage(b);
    var heard_by_b: Counting = .{ .own = "/from-b.txt", .other = "/from-a.txt" };
    try observe(b, &heard_by_b);
    defer observe(b, null) catch {};
    var heard_by_a: Counting = .{ .own = "/from-a.txt", .other = "/from-b.txt" };
    var a_thread: u64 = 0;
    {
        const a = try start(testing.allocator, profile, server, .{});
        defer a.stop();
        try openPage(a);
        try observe(a, &heard_by_a);
        a_thread = (try networkOf(a)).thread;
        try expectFetched(a, "/from-a.txt", "a");
        try testing.expect(heard_by_a.own_seen.load(.acquire) > 0);
        try testing.expectEqual(@as(u32, 0), heard_by_b.other_seen.load(.acquire));
        // A ends with its observer still installed.
    }
    const before = heard_by_a.own_seen.load(.acquire);
    const network = (try networkOf(b)).network.?;
    try testing.expect(!network.observesThread(a_thread));
    try expectFetched(b, "/from-b.txt", "b");
    try testing.expect(heard_by_b.own_seen.load(.acquire) > 0);
    try testing.expectEqual(@as(u32, 0), heard_by_a.other_seen.load(.acquire));
    try testing.expectEqual(before, heard_by_a.own_seen.load(.acquire));
}
