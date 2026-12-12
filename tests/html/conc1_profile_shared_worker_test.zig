//! Shared workers a Profile's Browsers share (lane conc1 B6a-1, GH #208;
//! tmp/plans/conc1-design.md section 15, rulings conc1-43, conc1-44).
//!
//! HTML 10.2.6.4 (SharedWorker constructor step 11.2): a shared worker is the
//! user agent's, matched by its constructor storage key, constructor URL and
//! name - one for every page of the origin, whichever of the browser
//! context's renderers the page runs on. Chrome's SharedWorkerServiceImpl is
//! its StoragePartition's, in the browser process, which picks the worker's
//! process and keeps it while any client holds it (content/browser/
//! worker_host/shared_worker_service_impl.cc). Here the Profile hosts it:
//! two Browsers of one Profile connect to ONE worker, and the worker outlives
//! the Browser that made it.
//!
//! Each Browser and the Profile has its own leak-checking allocator. Pages
//! are on http://localhost (a secure context), served by the hc1 test server
//! as their proxy.
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const http = @import("hc1_http_server.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 });

const page_url = "http://localhost/page.html";

/// The worker counts the connections it got, and answers each port's
/// message with that count.
const routes = [_]http.Route{
    .{ .path = "/counter.js", .content_type = "text/javascript", .cache_control = "no-store", .body =
    \\let connections = 0;
    \\onconnect = e => {
    \\  connections += 1;
    \\  const port = e.ports[0];
    \\  port.onmessage = () => port.postMessage(connections);
    \\  port.postMessage(connections);
    \\};
    },
};

const Job = struct {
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
            try b.navigateWithOptions(page_url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML("<!doctype html><body></body>", .{ .base_url = page_url });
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

fn openPage(host: *BrowserHost) !void {
    var job: Job = .{ .open = true };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    var tries: usize = 0;
    while (tries < 250) : (tries += 1) {
        const href = try textOn(host, "location.href");
        defer testing.allocator.free(href);
        if (std.mem.eql(u8, href, page_url)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    return error.PageNotShown;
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

fn waitOn(host: *BrowserHost, source: []const u8) !void {
    var tries: usize = 0;
    while (tries < 500) : (tries += 1) {
        if (try truthy(host, source)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    std.debug.print("timed out waiting for: {s}\n", .{source});
    return error.TimedOut;
}

fn start(allocator: std.mem.Allocator, profile: ?*Profile, server: *http.Server) !*BrowserHost {
    var proxy_buf: [64]u8 = undefined;
    const proxy = try server.proxyUrl(&proxy_buf);
    return BrowserHost.start(allocator, .{
        .snapshot_path = "",
        .profile = profile,
        .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
    });
}

/// Connect the page to the counting shared worker named `conc1` and wait for
/// its first answer: the connections it has had, counting this one.
const connect =
    \\globalThis.heard = [];
    \\globalThis.worker = new SharedWorker('/counter.js', 'conc1');
    \\worker.port.onmessage = e => heard.push(e.data);
    \\worker.port.start();
    \\true
;

test "a shared Profile: two Browsers' pages of one origin connect to ONE shared worker of one URL and name" {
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
    const a = try start(gpa_a.allocator(), profile, server);
    defer a.stop();
    const b = try start(gpa_b.allocator(), profile, server);
    defer b.stop();
    try openPage(a);
    try openPage(b);
    try expectOn(a, connect);
    try waitOn(a, "heard.length === 1");
    try expectOn(a, "heard[0] === 1");
    try expectOn(b, connect);
    try waitOn(b, "heard.length === 1");
    // The second connection of the same worker.
    try expectOn(b, "heard[0] === 2");
    try expectOn(a, "worker.port.postMessage('count'); true");
    try waitOn(a, "heard.length === 2");
    try expectOn(a, "heard[1] === 2");
    // The script was fetched once: one worker.
    try testing.expectEqual(@as(u32, 1), server.count("/counter.js"));
}

test "a shared Profile: a shared worker outlives the Browser whose page made it, while another Browser's page holds it" {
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
    const b = try start(gpa_b.allocator(), profile, server);
    defer b.stop();
    try openPage(b);
    {
        const a = try start(gpa_a.allocator(), profile, server);
        defer a.stop();
        try openPage(a);
        try expectOn(a, connect);
        try waitOn(a, "heard.length === 1");
        try expectOn(b, connect);
        try waitOn(b, "heard.length === 1");
        try expectOn(b, "heard[0] === 2");
    }
    // A ended: the worker A's page made answers B, its count intact.
    try expectOn(b, "worker.port.postMessage('count'); true");
    try waitOn(b, "heard.length === 2");
    try expectOn(b, "heard[1] === 2");
}

/// A service worker that answers /sw-probe itself, claiming its clients at
/// once, and a shared worker that fetches /sw-probe and says who answered.
const sw_routes = [_]http.Route{
    .{ .path = "/sw.js", .content_type = "text/javascript", .cache_control = "no-store", .body =
    \\self.addEventListener('install', () => self.skipWaiting());
    \\self.addEventListener('activate', e => e.waitUntil(clients.claim()));
    \\self.addEventListener('fetch', e => {
    \\  if (new URL(e.request.url).pathname === '/sw-probe') e.respondWith(new Response('from-sw'));
    \\});
    },
    .{ .path = "/sw-probe", .cache_control = "no-store", .body = "from-network" },
    .{ .path = "/probe-worker.js", .content_type = "text/javascript", .cache_control = "no-store", .body =
    \\onconnect = async e => {
    \\  const port = e.ports[0];
    \\  let text;
    \\  try { text = await (await fetch('/sw-probe')).text(); } catch (err) { text = 'failed: ' + err; }
    \\  port.postMessage(text);
    \\};
    },
};

/// The page registers the service worker, waits until it is active, then
/// starts the probing shared worker: who answered its fetch.
fn probeSharedWorkerFetch(host: *BrowserHost) ![]u8 {
    try openPage(host);
    try expectOn(host,
        \\globalThis.heard = [];
        \\globalThis.active = false;
        \\navigator.serviceWorker.register('/sw.js').then(() => navigator.serviceWorker.ready).then(() => { active = true; }, e => { heard.push('register failed: ' + e); });
        \\true
    );
    try waitOn(host, "active === true || heard.length > 0");
    try expectOn(host,
        \\globalThis.probe = new SharedWorker('/probe-worker.js', 'conc1-probe');
        \\probe.port.onmessage = e => heard.push(e.data);
        \\probe.port.start();
        \\true
    );
    try waitOn(host, "heard.length === 1");
    return textOn(host, "heard[0]");
}

test "a shared Profile: a shared worker the Profile hosts is a service worker client of the Profile's manager, as a Browser's own is of its own" {
    // A Browser with no Profile hosts its shared workers itself, and the
    // page's registration controls them (Service Workers 2.5.2, a worker
    // client's reserved client). A shared worker a Profile hosts is a client
    // of the Profile's service worker manager, where the page registered
    // (lane conc1 B6a-2, [ruling conc1-51]): its fetch is the worker's too.
    // Until B6a-2 it reserved no client ([ruling conc1-46], the interim this
    // test pinned with "from-network").
    const server = try http.Server.start(testing.allocator, &sw_routes);
    defer server.stop();
    {
        var gpa: LeakChecked = .init;
        defer testing.expect(gpa.deinit() == .ok) catch @panic("leak (alone)");
        const alone = try start(gpa.allocator(), null, server);
        defer alone.stop();
        const answer = try probeSharedWorkerFetch(alone);
        defer testing.allocator.free(answer);
        try testing.expectEqualStrings("from-sw", answer);
    }
    {
        var gpa_profile: LeakChecked = .init;
        defer testing.expect(gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
        var gpa: LeakChecked = .init;
        defer testing.expect(gpa.deinit() == .ok) catch @panic("leak (member)");
        const profile = try Profile.create(gpa_profile.allocator(), .{});
        defer profile.release();
        const member = try start(gpa.allocator(), profile, server);
        defer member.stop();
        const answer = try probeSharedWorkerFetch(member);
        defer testing.allocator.free(answer);
        try testing.expectEqualStrings("from-sw", answer);
    }
}
