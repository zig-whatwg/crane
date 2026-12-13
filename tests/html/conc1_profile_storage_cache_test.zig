//! A Browser's cache of its Profile's shared localStorage areas (GH #413,
//! lane conc1 #413-5, [rulings conc1-66, conc1-68]).
//!
//! Every browser serves a page's localStorage reads from its own process's
//! copy of the area and hears other processes' writes asynchronously, in
//! order: Chrome's renderer CachedStorageArea (third_party/blink/renderer/
//! modules/storage/cached_storage_area.cc: GetItem reads map_ once
//! EnsureLoaded's GetAll filled it; SetItem updates map_, then Puts to the
//! browser process's StorageAreaImpl, whose KeyChanged reaches every other
//! renderer), WebKit's StorageAreaMap, Firefox's LSSnapshot. A Browser here
//! keeps a copy of each shared area its pages use: reads take no lock and
//! copy nothing; a write goes to the shared area first, under its lock (its
//! quota, its old value), then to the copy; another Browser's change reaches
//! the copy through the change notice the storage event already travels by,
//! which re-reads the shared area's current value.
//!
//! The rest of the behaviour is tests/html/conc1_profile_storage_test.zig's:
//! cross-Browser reads, the storage event, the 5 MiB quota across Browsers,
//! racing writers, and "Browsers made with no Profile keep localStorage of
//! their own" (the no-Profile pin).
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const storage = @import("storage");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;

const page_url = "http://127.0.0.1/page.html";

/// Script run on a Browser's own thread (`BrowserHost.call`): its page made
/// first when `html` is given, then `source`'s completion value.
const Job = struct {
    source: []const u8 = "true",
    html: ?[]const u8 = null,
    result: bool = false,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Job = @ptrCast(@alignCast(ctx.?));
        self.steps(b) catch |err| {
            self.failure = err;
        };
    }

    fn steps(self: *Job, b: *Browser) !void {
        if (self.html) |html| {
            try b.navigateWithOptions(page_url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML(html, .{ .base_url = page_url });
        }
        const held = try b.evaluateScript(self.source);
        defer held.release();
        const realm = b.getRealm() orelse return error.NoRealm;
        self.result = engine.toBoolean(realm, held.borrow());
    }
};

fn start(profile: ?*Profile) !*BrowserHost {
    return BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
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

fn openPage(host: *BrowserHost) !void {
    var job: Job = .{ .html = "<!doctype html><body></body>" };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    var tries: usize = 0;
    while (tries < 250) : (tries += 1) {
        if (try truthy(host, "location.href === '" ++ page_url ++ "'")) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    return error.PageNotShown;
}

/// A script run on `host` from a thread of its own, so the test's thread can
/// act meanwhile; `done` says when it returned.
const Call = struct {
    host: *BrowserHost,
    source: []const u8,
    result: bool = false,
    failure: ?anyerror = null,
    done: std.atomic.Value(bool) = .init(false),

    fn run(self: *Call) void {
        if (truthy(self.host, self.source)) |ok| {
            self.result = ok;
        } else |err| {
            self.failure = err;
        }
        self.done.store(true, .release);
    }
};

test "a Profile Browser reads localStorage from its own copy: getItem completes while another thread holds the shared area's lock" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const host = try start(profile);
    defer host.stop();
    try openPage(host);
    try expectOn(host, "localStorage.setItem('k', 'v'); localStorage.getItem('k') === 'v'");

    const shared = try profile.scope.of(storage.UserAgentStorage);
    shared.lock();
    var held = true;
    defer if (held) shared.unlock();
    var call: Call = .{ .host = host, .source = "localStorage.getItem('k') === 'v' && localStorage.length === 1 && 'k' in localStorage" };
    const thread = try std.Thread.spawn(.{}, Call.run, .{&call});
    // Up to 2 s for a read that, served from the Browser's copy, takes
    // microseconds; one that waits for the lock waits until it is let go.
    var waited: usize = 0;
    while (!call.done.load(.acquire) and waited < 100) : (waited += 1) {
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    const finished = call.done.load(.acquire);
    shared.unlock();
    held = false;
    thread.join();
    if (call.failure) |err| return err;
    try testing.expect(finished);
    try testing.expect(call.result);
}
