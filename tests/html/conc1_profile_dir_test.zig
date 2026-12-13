//! A Profile with a profile directory (lane conc1 B5c-1, GH #208;
//! tmp/plans/conc1-design.md section 13, rulings conc1-19, conc1-35).
//!
//! The directory is the Profile's: its lock, its stores and their writer
//! (the storage sequence) and the commit timers (the Profile's thread) are
//! made with the Profile, before any Browser, and end with it - as Chrome's
//! browser process keeps a BrowserContext's stores, never one of its
//! renderers. Every Browser made with the Profile reads and writes them; a
//! Browser's end writes nothing of the Profile's, and the Profile's last
//! release writes everything still pending, then lets the directory go. And
//! the Profile's HTTP cache gives memory back under pressure on the
//! Profile's thread: down to a tenth of its cap at critical pressure, half
//! at the warning level (Chrome's MemBackendImpl::OnReleaseMemory).
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const fetch = @import("fetch");
const platform = @import("platform");
const http = @import("hc1_http_server.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;

const page_url = "http://127.0.0.1/page.html";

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

/// One more command on `host`, so its previous command's task has ended:
/// BrowserHost.call returns as its command returns, before the task's end -
/// its microtask checkpoint, then the localStorage checkpoint that hands its
/// writes to the Profile's shared areas and the other Browsers (GH #413,
/// lane conc1 #413-5b). Every later command, on any Browser, comes after
/// that end.
fn settle(host: *BrowserHost) !void {
    var job: Job = .{};
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
}

fn truthy(host: *BrowserHost, source: []const u8) !bool {
    var job: Job = .{ .source = source };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    try settle(host);
    return job.result;
}

fn expectOn(host: *BrowserHost, source: []const u8) !void {
    if (!try truthy(host, source)) {
        std.debug.print("false: {s}\n", .{source});
        return error.ScriptAnsweredFalse;
    }
}

fn waitOn(host: *BrowserHost, source: []const u8) !void {
    var tries: usize = 0;
    while (tries < 500) : (tries += 1) {
        if (try truthy(host, source)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    std.debug.print("timed out waiting for: {s}\n", .{source});
    return error.TimedOut;
}

fn start(profile: *Profile) !*BrowserHost {
    return BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
}

/// A temporary profile directory, its absolute path.
const Dir = struct {
    tmp: testing.TmpDir,
    path: [:0]u8,

    fn make() !Dir {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        const path = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
        return .{ .tmp = tmp, .path = path };
    }

    fn deinit(self: *Dir) void {
        testing.allocator.free(self.path);
        self.tmp.cleanup();
    }
};

test "a Profile with a profile directory: what two of its Browsers write to localStorage and cookies is there for a later Profile on the directory" {
    var dir = try Dir.make();
    defer dir.deinit();
    {
        const profile = try Profile.create(testing.allocator, .{ .profile_dir = dir.path });
        defer profile.release();
        const a = try start(profile);
        defer a.stop();
        const b = try start(profile);
        defer b.stop();
        try openPage(a);
        try openPage(b);
        try expectOn(a, "localStorage.setItem('from', 'a'); document.cookie = 'kept=1; max-age=3600'; true");
        try expectOn(b, "localStorage.setItem('also', 'b'); localStorage.getItem('from') === 'a'");
    }
    const later = try Profile.create(testing.allocator, .{ .profile_dir = dir.path });
    defer later.release();
    const c = try start(later);
    defer c.stop();
    try openPage(c);
    try expectOn(c, "localStorage.getItem('from') === 'a' && localStorage.getItem('also') === 'b'");
    try expectOn(c, "document.cookie.split('; ').includes('kept=1')");
}

test "a Profile with a profile directory: a Browser's end writes nothing of the Profile's and stops none of it - another Browser's later writes still reach the directory" {
    var dir = try Dir.make();
    defer dir.deinit();
    {
        const profile = try Profile.create(testing.allocator, .{ .profile_dir = dir.path });
        defer profile.release();
        const b = try start(profile);
        defer b.stop();
        try openPage(b);
        {
            const a = try start(profile);
            defer a.stop();
            try openPage(a);
            try expectOn(a, "localStorage.setItem('before', 'a'); true");
        }
        try expectOn(b, "localStorage.getItem('before') === 'a'");
        try expectOn(b, "localStorage.setItem('after', 'b'); true");
    }
    const later = try Profile.create(testing.allocator, .{ .profile_dir = dir.path });
    defer later.release();
    const c = try start(later);
    defer c.stop();
    try openPage(c);
    try expectOn(c, "localStorage.getItem('before') === 'a' && localStorage.getItem('after') === 'b'");
}

test "a profile directory is one Profile's at a time: a second Profile on it is refused while the first lives" {
    var dir = try Dir.make();
    defer dir.deinit();
    const profile = try Profile.create(testing.allocator, .{ .profile_dir = dir.path });
    defer profile.release();
    try testing.expectError(error.ProfileInUse, Profile.create(testing.allocator, .{ .profile_dir = dir.path }));
}

test "a Browser made with a Profile may name the Profile's own directory, not another" {
    var dir = try Dir.make();
    defer dir.deinit();
    var other = try Dir.make();
    defer other.deinit();
    const profile = try Profile.create(testing.allocator, .{ .profile_dir = dir.path });
    defer profile.release();
    const same = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile, .profile_dir = dir.path });
    same.stop();
    try testing.expectError(error.ProfileDirectoryDiffers, BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile, .profile_dir = other.path }));
}

/// Four responses of 4,000 bytes each.
const body_a: [4000]u8 = @splat('a');
const body_b: [4000]u8 = @splat('b');
const body_c: [4000]u8 = @splat('c');
const body_d: [4000]u8 = @splat('d');
const routes = [_]http.Route{
    .{ .path = "/a.txt", .body = &body_a },
    .{ .path = "/b.txt", .body = &body_b },
    .{ .path = "/c.txt", .body = &body_c },
    .{ .path = "/d.txt", .body = &body_d },
};

/// A memory-pressure event of `level` from a Browser's platform, as the
/// platform posts one (PlatformEvents' sink).
const Pressure = struct {
    level: platform.MemoryPressureLevel,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Pressure = @ptrCast(@alignCast(ctx.?));
        const events = browser_mod.platform_events.of(b.scope) orelse {
            self.failure = error.NoPlatformEvents;
            return;
        };
        const sink = events.eventSink();
        const event: platform.PlatformEvent = .{ .kind = .memory_pressure, .memory_pressure = self.level };
        sink.post(sink.context, &event);
    }
};

const CacheBytes = struct {
    bytes: usize = 0,
    cap: usize = 0,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *CacheBytes = @ptrCast(@alignCast(ctx.?));
        const network = b.scope.of(fetch.network.NetworkContext) catch |err| {
            self.failure = err;
            return;
        };
        const cache = network.http_cache orelse {
            self.failure = error.NoHttpCache;
            return;
        };
        self.bytes = cache.byteCount();
        self.cap = cache.config.max_bytes;
    }
};

fn cacheBytes(host: *BrowserHost) !CacheBytes {
    var of: CacheBytes = .{};
    try host.call(&of, CacheBytes.run);
    if (of.failure) |err| return err;
    return of;
}

fn fillCache(host: *BrowserHost) !void {
    try expectOn(host, "globalThis.done = 0; for (const p of ['/a.txt', '/b.txt', '/c.txt', '/d.txt']) fetch(p).then(r => r.text()).then(() => { done += 1; }); true");
    try waitOn(host, "globalThis.done === 4");
}

/// Until the Profile's thread has given the cache's memory back to `most`.
fn waitCacheAtMost(host: *BrowserHost, most: usize) !void {
    var tries: usize = 0;
    while (tries < 250) : (tries += 1) {
        if ((try cacheBytes(host)).bytes <= most) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    return error.TimedOut;
}

test "a Profile's HTTP cache gives memory back under pressure on the Profile's thread: half its cap at the warning level, a tenth at critical" {
    const server = try http.Server.start(testing.allocator, &routes);
    defer server.stop();
    var proxy_buf: [64]u8 = undefined;
    const proxy = try server.proxyUrl(&proxy_buf);
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try BrowserHost.start(testing.allocator, .{
        .snapshot_path = "",
        .profile = profile,
        .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        .http_cache = .{ .max_bytes = 20_000, .max_entry_bytes = 8_000 },
    });
    defer a.stop();
    try openPageAt(a, "http://localhost/page.html");
    try fillCache(a);
    const full = try cacheBytes(a);
    try testing.expect(full.bytes > full.cap / 2);
    var warning: Pressure = .{ .level = .warning };
    try a.call(&warning, Pressure.run);
    if (warning.failure) |err| return err;
    try waitCacheAtMost(a, full.cap / 2);
    try fillCache(a);
    var critical: Pressure = .{ .level = .critical };
    try a.call(&critical, Pressure.run);
    if (critical.failure) |err| return err;
    try waitCacheAtMost(a, full.cap / 10);
}
