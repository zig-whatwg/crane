//! The network a Profile's Browsers share (lane conc1 B5b, GH #208;
//! tmp/plans/conc1-design.md section 12, rulings conc1-31 and conc1-33).
//!
//! Two or three Browsers on one Profile - each its own thread, isolate and
//! heap (BrowserHost), as renderers of one browser context - share one
//! network context, as Chrome's renderers share their BrowserContext's
//! network::NetworkContext: one HTTP cache, one configuration, one trust
//! store, one certificate-error override; a Clear-Site-Data response one of
//! them fetched clears what the Profile keeps (the HTTP cache) and every
//! one of its Browsers' service worker registrations for the origin. Each
//! Browser's DevTools observer still hears only its own Browser's fetches.
//!
//! Every Browser and the Profile has its own leak-checking allocator.
//! Pages are on http://localhost (a priori authenticated and a secure
//! context: Clear-Site-Data and service workers apply), reached through the
//! test server as their manual proxy (hc1_http_server.zig).
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const fetch = @import("fetch");
const html = @import("html");
const http = @import("hc1_http_server.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 });

const page_url = "http://localhost/page.html";
/// Another origin, also a secure context.
const other_url = "http://localhost:8001/page.html";

const routes = [_]http.Route{
    .{ .path = "/shared.txt", .body = "shared" },
    .{ .path = "/clear-cache.txt", .body = "cleared", .cache_control = "no-store", .headers = "Clear-Site-Data: \"cache\"\r\n" },
    .{ .path = "/clear-storage.txt", .body = "cleared", .cache_control = "no-store", .headers = "Clear-Site-Data: \"storage\"\r\n" },
    .{ .path = "/sw.js", .content_type = "text/javascript", .cache_control = "no-store", .body = "self.onmessage = () => {};" },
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
    trust_context: ?*anyopaque = null,
    thread: u64 = 0,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *NetworkOf = @ptrCast(@alignCast(ctx.?));
        const network = b.scope.of(fetch.network.NetworkContext) catch |err| {
            self.failure = err;
            return;
        };
        self.network = network;
        self.trust_context = if (network.trust.source) |source| source.context else null;
        self.thread = @intCast(std.Thread.getCurrentId());
    }
};

fn networkOf(host: *BrowserHost) !NetworkOf {
    var of: NetworkOf = .{};
    try host.call(&of, NetworkOf.run);
    if (of.failure) |err| return err;
    return of;
}

test "two Browsers on one Profile hold one network context, whose trust store reads the Profile's store platform" {
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(testing.allocator, profile, server, .{});
    defer a.stop();
    const b = try start(testing.allocator, profile, server, .{});
    defer b.stop();
    const of_a = try networkOf(a);
    const of_b = try networkOf(b);
    try testing.expect(of_a.network != null);
    try testing.expectEqual(of_a.network, of_b.network);
    // The trust store reads the Profile's store platform, never one
    // Browser's: no Browser's end leaves it pointing at a platform state
    // that ended.
    const store = (profile.scope.existing(html.platform_state.PlatformState) orelse return error.NoStorePlatform).browser orelse return error.NoStorePlatform;
    try testing.expectEqual(@as(?*anyopaque, @ptrCast(store)), of_a.trust_context);
}

test "a shared Profile: a response one Browser's page fetched is answered from the Profile's HTTP cache to the other's" {
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    var gpa_profile: LeakChecked = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: LeakChecked = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: LeakChecked = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");
    const profile = try Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const b = try start(gpa_b.allocator(), profile, server, .{});
    defer b.stop();
    try openPage(b);
    {
        const a = try start(gpa_a.allocator(), profile, server, .{});
        defer a.stop();
        try openPage(a);
        try expectFetched(a, "/shared.txt", "shared");
        try testing.expectEqual(@as(u32, 1), server.count("/shared.txt"));
    }
    // A ended; what it stored is the Profile's.
    try expectFetched(b, "/shared.txt", "shared");
    try testing.expectEqual(@as(u32, 1), server.count("/shared.txt"));
}

test "a shared Profile: a Browser whose network options differ from its Profile's is refused, leaking nothing, and the first Browser still fetches" {
    // [ruling conc1-33] (a): a browser context has one network
    // configuration (Chrome's one network::NetworkContext per
    // BrowserContext); a Browser that asks for another is refused at its
    // start, and the first is not disturbed.
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    var gpa_profile: LeakChecked = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: LeakChecked = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: LeakChecked = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");
    const profile = try Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const a = try start(gpa_a.allocator(), profile, server, .{ .user_agent = "conc1-agent/1" });
    defer a.stop();
    try openPage(a);
    try testing.expectError(error.ProfileNetworkDiffers, start(gpa_b.allocator(), profile, server, .{ .user_agent = "conc1-agent/2" }));
    try expectOn(a, "navigator.userAgent === 'conc1-agent/1'");
    try expectFetched(a, "/shared.txt", "shared");
    // A second Browser with the Profile's own options starts, and reads the
    // user agent the first configured.
    const c = try start(gpa_b.allocator(), profile, server, .{ .user_agent = "conc1-agent/1" });
    defer c.stop();
    try openPage(c);
    try expectOn(c, "navigator.userAgent === 'conc1-agent/1'");
    try expectOn(a, "navigator.userAgent === 'conc1-agent/1'");
}

test "a shared Profile: a Clear-Site-Data \"cache\" response clears the Profile's HTTP cache, after the Browser that configured the network ended" {
    // B starts first, A second; A ends. The clearer is the Profile's, not
    // the last-started Browser's (which would be A's, ended).
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    var gpa_profile: LeakChecked = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: LeakChecked = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: LeakChecked = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");
    const profile = try Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const b = try start(gpa_b.allocator(), profile, server, .{});
    defer b.stop();
    try openPage(b);
    {
        const a = try start(gpa_a.allocator(), profile, server, .{});
        defer a.stop();
        try openPage(a);
        try expectFetched(a, "/shared.txt", "shared");
    }
    try expectFetched(b, "/shared.txt", "shared");
    try testing.expectEqual(@as(u32, 1), server.count("/shared.txt"));
    try expectFetched(b, "/clear-cache.txt", "cleared");
    try expectFetched(b, "/shared.txt", "shared");
    try testing.expectEqual(@as(u32, 2), server.count("/shared.txt"));
}

const register_worker =
    \\globalThis.registered = undefined;
    \\navigator.serviceWorker.register('/sw.js').then(() => { globalThis.registered = true; }, e => { globalThis.registered = 'failed: ' + e.name; });
    \\true
;

const count_registrations =
    \\globalThis.registrations = undefined;
    \\navigator.serviceWorker.getRegistrations().then(list => { globalThis.registrations = list.length; });
    \\true
;

fn registrationsOn(host: *BrowserHost) ![]u8 {
    try expectOn(host, count_registrations);
    try waitOn(host, "globalThis.registrations !== undefined");
    return textOn(host, "String(globalThis.registrations)");
}

fn expectRegistrations(host: *BrowserHost, want: []const u8) !void {
    const got = try registrationsOn(host);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(want, got);
}

test "a shared Profile: a Clear-Site-Data \"storage\" response one Browser fetched unregisters every Browser's service workers of the origin, and no other origin's" {
    // [ruling conc1-33] (c): the user agent's registrations of the origin
    // (Clear Site Data 4.2.5 step 4) are the Profile's - Chrome's
    // ClearSiteDataHandler clears the whole browser context's
    // (BrowsingDataRemover) - whichever of its Browsers holds each.
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    var gpa_profile: LeakChecked = .init;
    defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    var gpa_a: LeakChecked = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak (a)");
    var gpa_b: LeakChecked = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak (b)");
    var gpa_c: LeakChecked = .init;
    defer testing.expect(gpa_c.deinit() == .ok) catch @panic("leak (c)");
    const profile = try Profile.create(gpa_profile.allocator(), .{});
    defer profile.release();
    const a = try start(gpa_a.allocator(), profile, server, .{});
    defer a.stop();
    const b = try start(gpa_b.allocator(), profile, server, .{});
    defer b.stop();
    const c = try start(gpa_c.allocator(), profile, server, .{});
    defer c.stop();
    try openPage(a);
    try openPage(b);
    try openPageAt(c, other_url);
    try expectOn(b, register_worker);
    try waitOn(b, "globalThis.registered !== undefined");
    try expectOn(b, "globalThis.registered === true");
    try expectOn(c, register_worker);
    try waitOn(c, "globalThis.registered !== undefined");
    try expectOn(c, "globalThis.registered === true");
    try expectRegistrations(b, "1");
    try expectRegistrations(c, "1");
    // A's response, for A's origin - which is B's.
    try expectFetched(a, "/clear-storage.txt", "cleared");
    try expectRegistrations(b, "0");
    try expectRegistrations(c, "1");
}
