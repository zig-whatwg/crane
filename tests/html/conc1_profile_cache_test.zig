//! A Browser's cache of its Profile's heap (GH #413, lane conc1, [ruling
//! conc1-58]; tmp/plans/conc1-design.md section 16).
//!
//! A Browser that shares a Profile works on the Profile's state - its cookie
//! jar, its localStorage areas, its message channels - on its own thread.
//! That state is the Profile heap's; until #413 every allocation and free of
//! it took the Profile engine's shared path, under a partition lock, where a
//! Browser's own state used its window agent's lock-free cache (perf rows
//! cookie-set-get 1.13, local-set-get 1.06, message-channel 1.05). Chrome's
//! allocator gives each thread a cache in front of a shared partition
//! (PartitionAlloc ThreadCache, partition_alloc/thread_cache.h); a Browser
//! here attaches a cache of its Profile's engine at its start, on its thread,
//! and detaches it at its end, before it lets the Profile go. A block one
//! Browser's cache made, another Browser frees - or the same, after its cache
//! detached - through the engine's shared path (heap.general agentFree: the
//! cache's owner is not the calling thread), so nothing a Browser stored in
//! the Profile depends on that Browser living.
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const runtime = @import("runtime");
const platform = @import("platform");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;

const page_url = "http://127.0.0.1/page.html";

/// Script run on a Browser's own thread (`BrowserHost.call`): its page made
/// first when `html` is given, then `source`'s completion value; with
/// `profile`, whether the Profile's engine lists a cache this thread owns.
const Job = struct {
    source: []const u8 = "true",
    html: ?[]const u8 = null,
    result: bool = false,
    profile: ?*Profile = null,
    owns_cache: bool = false,
    thread: usize = 0,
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
        self.thread = platform.currentThreadToken();
        if (self.profile) |profile| self.owns_cache = ownedBy(profile, self.thread);
    }
};

/// Whether `profile`'s heap engine lists a cache whose owner is `thread`.
fn ownedBy(profile: *Profile, thread: usize) bool {
    const heap_engine = profile.scope.existingHeapEngine() orelse return false;
    if (!heap_engine.heap.general_pools) return false;
    var cache = heap_engine.caches;
    while (cache) |c| : (cache = c.next) {
        if (c.owner.load(.monotonic) == thread) return true;
    }
    return false;
}

fn start(profile: ?*Profile) !*BrowserHost {
    return BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
}

fn runOn(host: *BrowserHost, job: *Job) !void {
    try host.call(job, Job.run);
    if (job.failure) |err| return err;
}

fn openPage(host: *BrowserHost) !void {
    var job: Job = .{ .html = "<!doctype html><body></body>" };
    try runOn(host, &job);
    var tries: usize = 0;
    while (tries < 250) : (tries += 1) {
        var probe: Job = .{ .source = "location.href === '" ++ page_url ++ "'" };
        try runOn(host, &probe);
        if (probe.result) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    return error.PageNotShown;
}

fn expectOn(host: *BrowserHost, source: []const u8) !void {
    var job: Job = .{ .source = source };
    try runOn(host, &job);
    if (!job.result) {
        std.debug.print("false: {s}\n", .{source});
        return error.ScriptAnsweredFalse;
    }
}

fn generalPools(profile: *Profile) bool {
    const heap_engine = profile.scope.existingHeapEngine() orelse return false;
    return heap_engine.heap.general_pools;
}

test "a Browser of a Profile works on the Profile's state through a cache of the Profile's heap that its own thread owns" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    if (!generalPools(profile)) return error.SkipZigTest;
    const host = try start(profile);
    defer host.stop();
    try openPage(host);
    var job: Job = .{
        .source =
        \\for (let i = 0; i < 100; i++) document.cookie = 'c=' + i;
        \\localStorage.setItem('k', 'v');
        \\document.cookie.includes('c=99') && localStorage.getItem('k') === 'v'
        ,
        .profile = profile,
    };
    try runOn(host, &job);
    try testing.expect(job.result);
    try testing.expect(job.owns_cache);
}
