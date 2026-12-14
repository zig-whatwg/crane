//! A worker the Profile hosts runs on the Profile's heap, whose State and
//! Instance buckets are written when it first hosts a worker realm (GH #413,
//! lane conc1 #413-4, [rulings conc1-78, conc1-79]): the worker's start
//! (worker_host attachWorkerCache) calls the heap's cold point
//! (`Engine.hostRealms`) before its agent and realm exist. Until then those
//! buckets' pages are uncommitted - a Profile that never hosts a worker
//! never writes them. A start whose cold point runs out of memory fails
//! cleanly: its owner hears an error event, nothing leaks, and the next
//! worker starts.
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const runtime = @import("runtime");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;

const page_url = "http://127.0.0.1/page.html";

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

/// `source` on `host` until it answers true, for up to 10 s.
fn waitOn(host: *BrowserHost, source: []const u8) !void {
    var tries: usize = 0;
    while (tries < 500) : (tries += 1) {
        if (try truthy(host, source)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    std.debug.print("never true: {s}\n", .{source});
    return error.ScriptNeverTrue;
}

fn openPage(host: *BrowserHost) !void {
    var job: Job = .{ .html = "<!doctype html><body></body>" };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    try waitOn(host, "location.href === '" ++ page_url ++ "'");
}

/// A shared worker named `name` that answers each message with its text
/// reversed, from a blob URL of the page's origin; the page keeps what it
/// hears in `heard[name]` and an error event in `failed[name]`.
fn connect(comptime name: []const u8) []const u8 {
    return
    \\globalThis.heard ??= {}; globalThis.failed ??= {}; globalThis.workers ??= {};
    \\{
    \\  const source = "onconnect = e => { const port = e.ports[0]; port.onmessage = m => port.postMessage([...m.data].reverse().join('')); };";
    \\  const url = URL.createObjectURL(new Blob([source], { type: 'text/javascript' }));
    ++ "\n  const worker = new SharedWorker(url, '" ++ name ++ "');\n  workers['" ++ name ++ "'] = worker;\n  heard['" ++ name ++ "'] = [];\n  worker.onerror = () => { failed['" ++ name ++ "'] = true; };\n  worker.port.onmessage = e => heard['" ++ name ++ "'].push(e.data);\n  worker.port.start();\n  worker.port.postMessage('worker');\n}\ntrue";
}

fn profileEngine(profile: *Profile) ?*runtime.heap.Engine {
    return profile.scope.existingHeapEngine();
}

test "a shared worker the Profile hosts, started after its heap's cold point, runs end to end: and so does the next" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const host = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
    defer host.stop();
    try openPage(host);
    const heap_engine = profileEngine(profile) orelse return error.SkipZigTest;
    if (!heap_engine.heap.general_pools) return error.SkipZigTest;
    // No worker yet: the Profile's heap holds no realm's buckets.
    try testing.expect(!heap_engine.realmsHosted());

    try expectOn(host, connect("first"));
    try waitOn(host, "heard.first.length === 1 && heard.first[0] === 'rekrow'");
    try testing.expect(heap_engine.realmsHosted());
    try expectOn(host, connect("second"));
    try waitOn(host, "heard.second.length === 1 && heard.second[0] === 'rekrow' && !failed.first && !failed.second");
    try expectOn(host, "workers.first.port.postMessage('again'); true");
    try waitOn(host, "heard.first.length === 2 && heard.first[1] === 'niaga'");
}

/// The Profile heap's cold point fails its next call, once (Engine.realm_hook).
const FailOnce = struct {
    failed: std.atomic.Value(bool) = .init(false),

    fn call(context: *anyopaque) bool {
        const self: *FailOnce = @ptrCast(@alignCast(context));
        return self.failed.swap(true, .acq_rel);
    }
};

test "a Profile worker whose start runs out of memory at the heap's cold point fails cleanly: an error event at its owner, nothing leaked, and the next worker runs" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const host = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
    defer host.stop();
    try openPage(host);
    const heap_engine = profileEngine(profile) orelse return error.SkipZigTest;
    if (!heap_engine.heap.general_pools) return error.SkipZigTest;

    var fail: FailOnce = .{};
    heap_engine.realm_hook = .{ .context = &fail, .call = FailOnce.call };
    try expectOn(host, connect("refused"));
    try waitOn(host, "failed.refused === true && heard.refused.length === 0");
    try testing.expect(fail.failed.load(.acquire));
    try testing.expect(!heap_engine.realmsHosted());
    heap_engine.realm_hook = null;

    try expectOn(host, connect("after"));
    try waitOn(host, "heard.after.length === 1 && heard.after[0] === 'rekrow'");
    try testing.expect(heap_engine.realmsHosted());
}
