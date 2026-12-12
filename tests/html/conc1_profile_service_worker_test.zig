//! Service workers the Browsers of one Profile share (lane conc1 B6a-2, GH
//! #208; tmp/plans/conc1-design.md section 15.2, [ruling conc1-51]).
//!
//! A service worker registration is its storage key's, in the user agent's
//! registration map (Service Workers 2.1, "scope to registration map"): one
//! for every page of the origin, whichever of the browser context's
//! renderers the page runs on. Chrome keeps it in the browser process:
//! ServiceWorkerContextCore per StoragePartition (content/browser/
//! service_worker/service_worker_context_core.h), with a
//! ServiceWorkerContainerHost per client in whatever renderer the client
//! runs. Here the Profile hosts the service worker manager: a registration
//! one Browser's page makes controls another Browser's page of the origin,
//! and the registration, its jobs and its workers outlive the Browser whose
//! page made them.
//!
//! In the tests where the maker's Browser (A) ends first, what the service
//! worker side reads after that - a job's client, a message's Blob - would
//! be A's freed heap if it were A's: the reds of each edge, red at the
//! hosting commit before the edge's fix (the bite checks).
//!
//! Each Browser and the Profile has its own leak-checking allocator. Pages
//! are on http://localhost (a secure context), served by the hc1 test server
//! as their proxy. tests/html is one executable: nothing here assumes it
//! runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const html = @import("html");
const dom = @import("dom");
const http = @import("hc1_http_server.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 });

const page_url = "http://localhost/page.html";

/// The service worker: it claims its clients, answers /sw-probe itself and
/// /sw-slow after the held /hold; it keeps the Blobs a client sends it, reads
/// them on request, and counts the window clients - each answer to the
/// client that asked. /sw-held.js is the same worker whose install waits for
/// the held /hold.
const sw_body =
    \\const kept = [];
    \\self.addEventListener('activate', e => e.waitUntil(clients.claim()));
    \\self.addEventListener('fetch', e => {
    \\  const path = new URL(e.request.url).pathname;
    \\  if (path === '/sw-probe') e.respondWith(new Response('from-sw'));
    \\  else if (path === '/sw-slow') e.respondWith(fetch('/hold').then(r => r.text()).then(t => new Response('slow:' + t)));
    \\});
    \\self.addEventListener('message', e => {
    \\  const d = e.data;
    \\  const answer = text => e.source.postMessage(text);
    \\  if (d.kind === 'keep') { kept.push(d.blob); answer('kept'); }
    \\  else if (d.kind === 'read') Promise.all(kept.map(b => b.text())).then(t => answer('read:' + t.join('|')), err => answer('failed: ' + err));
    \\  else if (d.kind === 'clients') clients.matchAll({ type: 'window', includeUncontrolled: true }).then(list => answer('clients:' + list.length));
    \\});
    \\
;

const routes = [_]http.Route{
    .{ .path = "/sw.js", .content_type = "text/javascript", .cache_control = "no-store", .body = "self.addEventListener('install', () => self.skipWaiting());\n" ++ sw_body },
    .{ .path = "/sw-held.js", .content_type = "text/javascript", .cache_control = "no-store", .body = "self.addEventListener('install', e => { self.skipWaiting(); e.waitUntil(fetch('/hold').then(r => r.text())); });\n" ++ sw_body },
    .{ .path = "/sw-probe", .cache_control = "no-store", .body = "from-network" },
    .{ .path = "/hold", .cache_control = "no-store", .body = "held", .hold = true },
};

const Job = struct {
    source: []const u8 = "true",
    html: ?[]const u8 = null,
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
        if (self.html) |source| {
            try b.navigateWithOptions(page_url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML(source, .{ .base_url = page_url });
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

fn openPageWith(host: *BrowserHost, source: []const u8) !void {
    var job: Job = .{ .html = source };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    // The Browser's current realm is the new page's only from its loop's
    // next turn.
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

fn expectText(host: *BrowserHost, source: []const u8, comptime expected: []const u8) !void {
    const text = try textOn(host, source);
    defer testing.allocator.free(text);
    try testing.expectEqualStrings(expected, text);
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

/// A page's view of the service worker: what it hears from it, and its
/// answer to a fetch.
const listen =
    \\globalThis.heard = [];
    \\navigator.serviceWorker.onmessage = e => heard.push(e.data);
    \\globalThis.probe = path => { globalThis.answer = undefined; fetch(path).then(r => r.text()).then(t => { answer = t; }, e => { answer = 'failed: ' + e; }); return true; };
    \\true
;

/// A Profile, A (the maker) and B (another Browser of it), each on the
/// origin's page, listening to the service worker.
const Pair = struct {
    gpa_profile: LeakChecked = .init,
    gpa_a: LeakChecked = .init,
    gpa_b: LeakChecked = .init,
    server: *http.Server = undefined,
    profile: *Profile = undefined,
    a: ?*BrowserHost = null,
    b: *BrowserHost = undefined,

    fn init(self: *Pair, a_page: []const u8) !void {
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        self.profile = try Profile.create(self.gpa_profile.allocator(), .{});
        errdefer self.profile.release();
        self.b = try start(self.gpa_b.allocator(), self.profile, self.server);
        errdefer self.b.stop();
        const a = try start(self.gpa_a.allocator(), self.profile, self.server);
        self.a = a;
        errdefer self.endA();
        try openPageWith(a, a_page);
        try openPageWith(self.b, "<!doctype html><body></body>");
        try expectOn(a, listen);
        try expectOn(self.b, listen);
    }

    /// A's page registers `script` (not waiting for it).
    fn register(self: *Pair, comptime script: []const u8) !void {
        try expectOn(self.a.?, "globalThis.registered = undefined; navigator.serviceWorker.register('" ++ script ++ "').then(r => { registered = 'ok'; }, e => { registered = 'failed: ' + e; }); true");
    }

    /// A's Browser ends.
    fn endA(self: *Pair) void {
        if (self.a) |a| a.stop();
        self.a = null;
    }

    fn deinit(self: *Pair) void {
        self.endA();
        self.b.stop();
        self.profile.release();
        self.server.stop();
        testing.expect(self.gpa_b.deinit() == .ok) catch @panic("leak (b)");
        testing.expect(self.gpa_a.deinit() == .ok) catch @panic("leak (a)");
        testing.expect(self.gpa_profile.deinit() == .ok) catch @panic("leak (profile)");
    }
};

test "a shared Profile: a service worker one Browser's page registers controls another Browser's page of the origin" {
    var pair: Pair = .{};
    try pair.init("<!doctype html><body></body>");
    defer pair.deinit();
    try pair.register("/sw.js");
    try waitOn(pair.a.?, "registered !== undefined");
    try expectOn(pair.a.?, "registered === 'ok'");
    // Its activation claims every client of its scope - B's page too.
    try waitOn(pair.b, "navigator.serviceWorker.controller !== null");
    try expectOn(pair.b, "probe('/sw-probe')");
    try waitOn(pair.b, "answer !== undefined");
    try expectText(pair.b, "answer", "from-sw");
}

test "a shared Profile: a registration job outlives the Browser whose page started it, and its worker then controls another Browser's page" {
    var pair: Pair = .{};
    try pair.init("<!doctype html><body></body>");
    defer pair.deinit();
    // Its install waits for the held /hold: the job is under way, its
    // client A's page.
    try pair.register("/sw-held.js");
    var tries: usize = 0;
    while (pair.server.count("/hold") == 0 and tries < 500) : (tries += 1) std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    try testing.expectEqual(@as(u32, 1), pair.server.count("/hold"));
    // A ends with the job running; then the install finishes.
    pair.endA();
    pair.server.release();
    try waitOn(pair.b, "navigator.serviceWorker.controller !== null");
    try expectOn(pair.b, "navigator.serviceWorker.controller.scriptURL.endsWith('/sw-held.js')");
    try expectOn(pair.b, "probe('/sw-probe')");
    try waitOn(pair.b, "answer !== undefined");
    try expectText(pair.b, "answer", "from-sw");
}

/// The host's file at `path` chosen for the page's first <input type=file>
/// (html.file_selection, as DOM.setFileInputFiles chooses it).
const Choose = struct {
    path: []const u8,
    browser: ?*Browser = null,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Choose = @ptrCast(@alignCast(ctx.?));
        self.browser = b;
        const realm = b.getRealm() orelse {
            self.failure = error.NoRealm;
            return;
        };
        engine.runTaskInRealm(realm, steps, self) catch |err| {
            self.failure = err;
        };
    }

    fn steps(data: ?*anyopaque) void {
        const self: *Choose = @ptrCast(@alignCast(data.?));
        self.choose() catch |err| {
            self.failure = err;
        };
    }

    fn choose(self: *Choose) !void {
        const page = self.browser.?.current_context orelse return error.NoPage;
        const document = page.document_instance orelse return error.NoDocument;
        const input = (try dom.selector_matching.querySelector(document, "input")) orelse return error.NoElement;
        try html.file_selection.setFilesFromPaths(input, &.{self.path});
    }
};

test "a shared Profile: a Blob one Browser's page sends the service worker is read there after that Browser ended" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "chosen.txt", .data = "chosen bytes" });
    var path_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const path = path_buffer[0..try tmp.dir.realPathFile(testing.io, "chosen.txt", &path_buffer)];

    var pair: Pair = .{};
    try pair.init("<!doctype html><body><input type=file></body>");
    defer pair.deinit();
    var job: Choose = .{ .path = path };
    try pair.a.?.call(&job, Choose.run);
    if (job.failure) |err| return err;
    try expectOn(pair.a.?, "document.querySelector('input').files.length === 1");
    try pair.register("/sw.js");
    // A composite of the file: carried by reference, its data in the
    // message's attachments - A's memory, unless copied.
    try expectOn(pair.a.?, "navigator.serviceWorker.ready.then(r => r.active.postMessage({ kind: 'keep', blob: new Blob(['<', document.querySelector('input').files[0], '>']) })); true");
    try waitOn(pair.a.?, "heard.includes('kept')");
    pair.endA();
    try expectOn(pair.b, "navigator.serviceWorker.ready.then(r => r.active.postMessage({ kind: 'read' })); true");
    try waitOn(pair.b, "heard.length === 1");
    try expectText(pair.b, "heard[0]", "read:<chosen bytes>");
}

test "a shared Profile: a fetch event in flight when its page's Browser ends finishes without it, and the worker serves another Browser's page" {
    var pair: Pair = .{};
    try pair.init("<!doctype html><body></body>");
    defer pair.deinit();
    try pair.register("/sw.js");
    try waitOn(pair.a.?, "navigator.serviceWorker.controller !== null");
    // A's fetch is the worker's, waiting on the held /hold.
    try expectOn(pair.a.?, "probe('/sw-slow')");
    var tries: usize = 0;
    while (pair.server.count("/hold") == 0 and tries < 500) : (tries += 1) std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    try testing.expectEqual(@as(u32, 1), pair.server.count("/hold"));
    // A ends with its fetch event under way; then the worker answers it.
    pair.endA();
    pair.server.release();
    try waitOn(pair.b, "navigator.serviceWorker.controller !== null");
    try expectOn(pair.b, "probe('/sw-probe')");
    try waitOn(pair.b, "answer !== undefined");
    try expectText(pair.b, "answer", "from-sw");
}

test "a shared Profile: the worker's window clients are every Browser's pages, and a Browser's end takes its own away" {
    var pair: Pair = .{};
    try pair.init("<!doctype html><body></body>");
    defer pair.deinit();
    try pair.register("/sw.js");
    try waitOn(pair.a.?, "navigator.serviceWorker.controller !== null");
    try waitOn(pair.b, "navigator.serviceWorker.controller !== null");
    try expectOn(pair.b, "navigator.serviceWorker.controller.postMessage({ kind: 'clients' }); true");
    try waitOn(pair.b, "heard.length === 1");
    try expectText(pair.b, "heard[0]", "clients:2");
    pair.endA();
    try expectOn(pair.b, "navigator.serviceWorker.controller.postMessage({ kind: 'clients' }); true");
    try waitOn(pair.b, "heard.length === 2");
    try expectText(pair.b, "heard[1]", "clients:1");
}
