//! A loopback HTTP site for lane cdpworker1's worker-target tests (GH #87):
//! a page, dedicated, nested, shared and service worker scripts, and the
//! resources their fetches ask for. One request per connection (`Connection:
//! close`), each answered on a thread of its own, over
//! tests/support/loopback_listener.zig - the shape of cdpt2_site.zig. Every
//! request's path and User-Agent are kept (`requestsOf`), for the tests that
//! read what a worker's request carried.

const std = @import("std");
const Allocator = std.mem.Allocator;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

/// A dedicated worker: it says it started, then answers its owner -
/// `fetch|<url>` fetches, `post|<url>` POSTs 'hello worker', `loop|<url>` fetches it again and again (saying `looping`), `busy|<ms>` runs that long (saying so as it
/// starts and ends), `ua` reports its navigator.userAgent, `nest` starts a
/// nested worker whose messages it passes on, `nestfetch` one that fetches
/// /data.json?nested (`nested status <body>`), `import|<url>` runs
/// importScripts (`imported yes` once /import.js ran), `sync|<url>` sends a
/// synchronous XHR (`status <n> <body>`), anything else is echoed as
/// `got <message>`.
pub const dedicated_js =
    \\postMessage('started');
    \\onmessage = async (e) => {
    \\  const [op, arg] = String(e.data).split('|');
    \\  if (op === 'fetch') {
    \\    try { const r = await fetch(arg); postMessage('status ' + r.status); } catch (x) { postMessage('ERR ' + x.name); }
    \\  } else if (op === 'import') {
    \\    try { importScripts(arg); postMessage('imported ' + (self.imported ? 'yes' : 'no')); } catch (x) { postMessage('ERR ' + x.name); }
    \\  } else if (op === 'sync') {
    \\    try { const x = new XMLHttpRequest(); x.open('GET', arg, false); x.send(); postMessage('status ' + x.status + ' ' + x.responseText); } catch (x) { postMessage('ERR ' + x.name); }
    \\  } else if (op === 'nestfetch') {
    \\    const nested = new Worker('/nested-fetch.js');
    \\    nested.onmessage = (m) => postMessage('nested ' + m.data);
    \\    self.nested = nested;
    \\  } else if (op === 'loop') {
    \\    postMessage('looping');
    \\    for (;;) { try { await (await fetch(arg)).text(); } catch (x) {} }
    \\  } else if (op === 'post') {
    \\    try { const r = await fetch(arg, { method: 'POST', body: 'hello worker' }); postMessage('status ' + r.status); } catch (x) { postMessage('ERR ' + x.name); }
    \\  } else if (op === 'busy') {
    \\    postMessage('busy start');
    \\    const end = Date.now() + Number(arg);
    \\    while (Date.now() < end) {}
    \\    postMessage('busy done');
    \\  } else if (op === 'ua') {
    \\    postMessage('ua ' + navigator.userAgent);
    \\  } else if (op === 'nest') {
    \\    const nested = new Worker('/nested.js');
    \\    nested.onmessage = (m) => postMessage('nested ' + m.data);
    \\    self.nested = nested;
    \\  } else {
    \\    postMessage('got ' + e.data);
    \\  }
    \\};
;

pub const nested_js =
    \\postMessage('started');
;

/// A nested worker that fetches /data.json?nested as it starts and says what
/// came (`status <body>`, or `ERR <name>`).
pub const nested_fetch_js =
    \\fetch('/data.json?nested').then((r) => r.text()).then((t) => postMessage('status ' + t), (x) => postMessage('ERR ' + x.name));
;

/// A module worker: a static import (/static.js), then each message runs a
/// dynamic import() of /dynamic.js and says both (`static S dynamic D`).
pub const module_js =
    \\import { s } from '/static.js';
    \\postMessage('started');
    \\onmessage = async () => {
    \\  try { const { d } = await import('/dynamic.js'); postMessage('static ' + s + ' dynamic ' + d); } catch (x) { postMessage('ERR ' + x.name); }
    \\};
;

pub const static_js = "export const s = 'S';";
pub const dynamic_js = "export const d = 'D';";

/// A shared worker: each connection hears `connected`, then its messages are
/// fetched as URLs - but `busy|<ms>`, which runs that long (saying so as it
/// starts and ends), `import|<url>`, which runs importScripts (`imported yes`
/// once /import.js ran), and `sync|<url>`, which sends a synchronous XHR
/// (`status <n> <body>`).
pub const shared_js =
    \\onconnect = (e) => {
    \\  const port = e.ports[0];
    \\  port.postMessage('connected');
    \\  port.onmessage = async (m) => {
    \\    const [op, arg] = String(m.data).split('|');
    \\    if (op === 'import') {
    \\      try { importScripts(arg); port.postMessage('imported ' + (self.imported ? 'yes' : 'no')); } catch (x) { port.postMessage('ERR ' + x.name); }
    \\      return;
    \\    }
    \\    if (op === 'sync') {
    \\      try { const x = new XMLHttpRequest(); x.open('GET', arg, false); x.send(); port.postMessage('status ' + x.status + ' ' + x.responseText); } catch (x) { port.postMessage('ERR ' + x.name); }
    \\      return;
    \\    }
    \\    if (op === 'busy') {
    \\      port.postMessage('busy start');
    \\      const end = Date.now() + Number(arg);
    \\      while (Date.now() < end) {}
    \\      port.postMessage('busy done');
    \\      return;
    \\    }
    \\    try { const r = await fetch(m.data); port.postMessage('status ' + r.status); } catch (x) { port.postMessage('ERR ' + x.name); }
    \\  };
    \\};
;

/// A service worker: installed and active at once; each message is answered
/// on its port. `fetch|<url>` fetches the URL (`status <n> <body>`, or
/// `ERR <name>`); `burst|<n>` fetches /data.json?b<i> n times at once
/// (`burst done` once all settled); anything else is counted (a restarted
/// worker starts counting again: `count <n>`). The event waits for its
/// answer (waitUntil), so a request held for DevTools keeps it alive.
pub const service_js =
    \\let count = 0;
    \\self.addEventListener('install', () => self.skipWaiting());
    \\self.addEventListener('activate', (e) => e.waitUntil(clients.claim()));
    \\self.addEventListener('message', (e) => {
    \\  const port = e.ports[0];
    \\  const [op, arg] = String(e.data).split('|');
    \\  if (op === 'fetch') {
    \\    e.waitUntil(fetch(arg).then(async (r) => port.postMessage('status ' + r.status + ' ' + await r.text()), (x) => port.postMessage('ERR ' + x.name)));
    \\  } else if (op === 'burst') {
    \\    const all = [];
    \\    for (let i = 0; i < Number(arg); i++) all.push(fetch('/data.json?b' + i).then((r) => r.text()));
    \\    e.waitUntil(Promise.allSettled(all).then(() => port.postMessage('burst done')));
    \\  } else {
    \\    count += 1;
    \\    port.postMessage('count ' + count);
    \\  }
    \\});
;

/// A service worker whose script imports /import.js first (importScripts:
/// a blocking fetch on the worker's thread), then is `service_js`.
pub const service_import_js = "importScripts('/import.js');\n" ++ service_js;

/// What /import.js runs in the importing worker.
pub const import_js = "self.imported = true;";

pub const page_html = "<!doctype html><title>f3</title><p>page";
/// A page that starts a shared worker whose script is never answered
/// (`/hang`) as it loads (lane cdp3 3a: its network idleness).
pub const idle_html = "<!doctype html><title>idle</title><script>new SharedWorker('/hang?idle')</script>";
pub const json_body = "{\"ok\":true}";

pub const Request = struct {
    /// The request target (path and query). OWNED.
    target: []u8,
    /// Its User-Agent, if it had one. OWNED.
    user_agent: ?[]u8,
    /// Its X-Worker header (the tests' extra header), if it had one. OWNED.
    x_worker: ?[]u8 = null,
};

pub const Site = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    /// The site is stopping: a held answer (`/hang`) ends.
    stopping: std.atomic.Value(bool) = .init(false),
    /// Protects `requests`.
    mutex: std.Io.Mutex = .init,
    requests: std.ArrayList(Request) = .empty,

    pub fn start(allocator: Allocator) !*Site {
        const self = try allocator.create(Site);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    pub fn stop(self: *Site) void {
        self.stopping.store(true, .release);
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        for (self.requests.items) |r| {
            self.allocator.free(r.target);
            if (r.user_agent) |ua| self.allocator.free(ua);
            if (r.x_worker) |x| self.allocator.free(x);
        }
        self.requests.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// `http://127.0.0.1:<port><path>`, into `buffer`.
    pub fn url(self: *const Site, buffer: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    /// The User-Agent of the last request for `target`, copied into
    /// `buffer`; null when none came (or it had none).
    pub fn userAgentOf(self: *Site, target: []const u8, buffer: []u8) ?[]const u8 {
        return self.headerOf(target, .user_agent, buffer);
    }

    /// The X-Worker header of the last request for `target`, as
    /// `userAgentOf`.
    pub fn xWorkerOf(self: *Site, target: []const u8, buffer: []u8) ?[]const u8 {
        return self.headerOf(target, .x_worker, buffer);
    }

    fn headerOf(self: *Site, target: []const u8, comptime field: enum { user_agent, x_worker }, buffer: []u8) ?[]const u8 {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        var i = self.requests.items.len;
        while (i > 0) {
            i -= 1;
            const r = self.requests.items[i];
            if (!std.mem.eql(u8, r.target, target)) continue;
            const value = @field(r, @tagName(field)) orelse return null;
            const n = @min(value.len, buffer.len);
            @memcpy(buffer[0..n], value[0..n]);
            return buffer[0..n];
        }
        return null;
    }

    /// How many requests for `target` came.
    pub fn countOf(self: *Site, target: []const u8) usize {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        var n: usize = 0;
        for (self.requests.items) |r| {
            if (std.mem.eql(u8, r.target, target)) n += 1;
        }
        return n;
    }

    fn serve(self: *Site) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const thread = std.Thread.spawn(.{}, answerAndClose, .{ stream, self }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            thread.detach();
        }
    }

    fn answerAndClose(stream: std.Io.net.Stream, self: *Site) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);
        self.answer(stream) catch {};
    }

    fn headerValue(head: []const u8, name: []const u8) ?[]const u8 {
        var lines = std.mem.splitSequence(u8, head, "\r\n");
        _ = lines.next();
        while (lines.next()) |line| {
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), name)) return std.mem.trim(u8, line[colon + 1 ..], " ");
        }
        return null;
    }

    fn record(self: *Site, target: []const u8, user_agent: ?[]const u8, x_worker: ?[]const u8) void {
        const owned_target = self.allocator.dupe(u8, target) catch return;
        const owned_ua: ?[]u8 = if (user_agent) |ua| self.allocator.dupe(u8, ua) catch null else null;
        const owned_x: ?[]u8 = if (x_worker) |x| self.allocator.dupe(u8, x) catch null else null;
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        self.requests.append(self.allocator, .{ .target = owned_target, .user_agent = owned_ua, .x_worker = owned_x }) catch {
            self.allocator.free(owned_target);
            if (owned_ua) |ua| self.allocator.free(ua);
            if (owned_x) |x| self.allocator.free(x);
        };
    }

    fn answer(self: *Site, stream: std.Io.net.Stream) !void {
        var input: [16384]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const buffered = reader.interface.buffered();
        const head_end = std.mem.indexOf(u8, buffered, "\r\n\r\n").? + 4;
        const head = buffered[0..head_end];
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        self.record(target, headerValue(head, "user-agent"), headerValue(head, "x-worker"));
        const path = if (std.mem.indexOfScalar(u8, target, '?')) |q| target[0..q] else target;
        // `/hang`: no answer at all until the site stops - a request in flight.
        if (std.mem.eql(u8, path, "/hang")) {
            while (!self.stopping.load(.acquire)) std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
            return;
        }
        const Page = struct { status: u16 = 200, reason: []const u8 = "OK", content_type: []const u8 = "text/javascript", body: []const u8 };
        const page: Page = if (std.mem.eql(u8, path, "/page.html") or std.mem.eql(u8, path, "/other/page.html"))
            .{ .content_type = "text/html", .body = page_html }
        else if (std.mem.eql(u8, path, "/idle.html"))
            .{ .content_type = "text/html", .body = idle_html }
        else if (std.mem.eql(u8, path, "/dw.js"))
            .{ .body = dedicated_js }
        else if (std.mem.eql(u8, path, "/nested.js"))
            .{ .body = nested_js }
        else if (std.mem.eql(u8, path, "/nested-fetch.js"))
            .{ .body = nested_fetch_js }
        else if (std.mem.eql(u8, path, "/module.js"))
            .{ .body = module_js }
        else if (std.mem.eql(u8, path, "/static.js"))
            .{ .body = static_js }
        else if (std.mem.eql(u8, path, "/dynamic.js"))
            .{ .body = dynamic_js }
        else if (std.mem.eql(u8, path, "/shared.js"))
            .{ .body = shared_js }
        else if (std.mem.eql(u8, path, "/sw.js"))
            .{ .body = service_js }
        else if (std.mem.eql(u8, path, "/sw-import.js"))
            .{ .body = service_import_js }
        else if (std.mem.eql(u8, path, "/import.js"))
            .{ .body = import_js }
        else if (std.mem.eql(u8, path, "/data.json") or std.mem.eql(u8, path, "/blocked.json"))
            .{ .content_type = "application/json", .body = json_body }
        else
            .{ .status = 404, .reason = "Not Found", .content_type = "text/plain", .body = "not found" };
        var output: [8192]u8 = undefined;
        var writer = stream.writer(std.testing.io, &output);
        const out = &writer.interface;
        try out.print("HTTP/1.1 {d} {s}\r\nContent-Type: {s}\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{
            page.status, page.reason, page.content_type, page.body.len,
        });
        try out.writeAll(page.body);
        try out.flush();
    }
};
