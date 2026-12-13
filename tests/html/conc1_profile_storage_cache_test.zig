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
const UserAgentStorage = @import("dom").browser_state.UserAgentStorage;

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

    const shared = try profile.scope.of(UserAgentStorage);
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

test "a write is visible at once to the same Browser's other document of the origin" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const host = try start(profile);
    defer host.stop();
    try openPage(host);
    try expectOn(host,
        \\globalThis.frame = document.createElement('iframe');
        \\document.body.appendChild(frame);
        \\const other = frame.contentWindow.localStorage;
        \\localStorage.setItem('from', 'top');
        \\const seen = other.getItem('from') === 'top';
        \\other.setItem('back', 'frame');
        \\seen && localStorage.getItem('back') === 'frame' && localStorage.length === 2 && other.length === 2
    );
}

test "a Browser's own write after another Browser's write to the key, before that write's notice runs, stands everywhere" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(profile);
    defer a.stop();
    const b = try start(profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    try expectOn(b, "localStorage.getItem('K') === null");
    // B busy for 400 ms, then writes K; A writes K meanwhile, so A's notice
    // waits in B's queue until B's write is done.
    var call: Call = .{ .host = b, .source = "const end = Date.now() + 400; while (Date.now() < end) {} localStorage.setItem('K', 'b'); localStorage.getItem('K') === 'b'" };
    const thread = try std.Thread.spawn(.{}, Call.run, .{&call});
    std.Io.sleep(testing.io, .fromMilliseconds(100), .awake) catch {};
    try expectOn(a, "localStorage.setItem('K', 'a'); true");
    thread.join();
    if (call.failure) |err| return err;
    try testing.expect(call.result);
    // A's notice ran on B before this: B keeps its own, later write.
    try expectOn(b, "localStorage.getItem('K') === 'b' && localStorage.length === 1");
    // B's notice ran on A before this: the shared area holds B's write.
    try expectOn(a, "localStorage.getItem('K') === 'b' && localStorage.length === 1");
    const fresh = try start(profile);
    defer fresh.stop();
    try openPage(fresh);
    try expectOn(fresh, "localStorage.getItem('K') === 'b'");
}

test "another Browser's clear empties a Browser's copy" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(profile);
    defer a.stop();
    const b = try start(profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    try expectOn(a, "localStorage.setItem('x', '1'); localStorage.setItem('y', '2'); true");
    try expectOn(b, "localStorage.length === 2 && localStorage.getItem('x') === '1'");
    try expectOn(a, "localStorage.clear(); true");
    try expectOn(b, "localStorage.length === 0 && localStorage.getItem('x') === null && Object.keys(localStorage).length === 0");
    try expectOn(b, "localStorage.setItem('z', '3'); true");
    try expectOn(a, "localStorage.length === 1 && localStorage.getItem('z') === '3'");
}

test "the quota is the shared area's: a Browser whose copy was loaded before another filled the area is refused over it" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(profile);
    defer a.stop();
    const b = try start(profile);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    // B's copy is loaded first, empty.
    try expectOn(b, "localStorage.length === 0");
    try expectOn(a, "localStorage.setItem('big', 'x'.repeat(5 * 1024 * 1024 - 1024)); true");
    const over =
        \\(() => { try { localStorage.setItem('more', 'y'.repeat(2048)); return 'set'; } catch (e) { return e.name; } })() === 'QuotaExceededError'
    ;
    try expectOn(b, over);
    try expectOn(b, "localStorage.getItem('more') === null && localStorage.length === 1");
    try expectOn(a, "localStorage.getItem('more') === null");
}
