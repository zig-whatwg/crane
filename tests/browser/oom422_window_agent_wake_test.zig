//! An idle Browser runs what another thread posts for its window agent's
//! engine (GH #469, lane oom422, [ruling oom422-8]).
//!
//! The engine protocol's contract (engine_protocol.zig nextEngineTaskDelay):
//! "A task posted from another thread wakes AgentOptions.engine_task_sink so
//! the host recomputes its wait bound." A Browser made its window agent with
//! no sink, so such a task waited for the Browser's next wake of its own -
//! here V8's memory reducer, 30 s out. Lane oom422's trace (TSan, 1,013
//! posts, every one with no sink): the cage budget's nudge - V8's moderate
//! memory-pressure notice, which off the isolate's thread posts the
//! collection as a task (heap.cc:4087-4106) - reached an idle Browser and
//! ran only 2.2 s later, after its admission had refused a Browser it could
//! have made room for. Worker agents were never affected: their hosts pass
//! their loops' sinks (worker_host.zig).
//!
//! Each test waits for the EVENT - the posted task ran on the Browser's
//! thread, a worker's Atomics.notify resolved the window's waitAsync - with
//! only a give-up, and posts it only while the Browser's own next engine
//! deadline is further out than the give-up, so a pass is never the
//! Browser waking for a reason of its own.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;
const platform = @import("platform");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

/// The engine adapter's test hooks (v8_wrapper.cpp): the foreground task
/// runner V8 asked for at the isolate's start, a task posted to it from any
/// thread, and the isolate's next queued engine deadline.
extern fn v8_test_ForegroundTaskRunner(isolate: *anyopaque) ?*anyopaque;
extern fn v8_test_TaskRunner_Release(runner: *anyopaque) void;
extern fn v8_test_TaskRunner_Post(runner: *anyopaque, run: *const fn (?*anyopaque) callconv(.c) void, drop: *const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque, delay_seconds: f64) void;
extern fn v8_Isolate_NextForegroundTaskDelay(isolate: *anyopaque, nanoseconds: *u64) bool;

const ms = std.time.ns_per_ms;
/// How long the event may take to come, at most: the give-up.
const give_up_ms: u64 = 10_000;
/// The Browser's own next engine deadline must be at least this far out
/// when the task is posted: past the give-up, with room.
const quiet_ms: u64 = give_up_ms + 5_000;
/// How long the Browser may take to become quiet, at most.
const settle_ms: u64 = 120_000;

fn nowMs() u64 {
    return @intCast(@divTrunc(platform.monotonicNow().ns, ms));
}

fn sleepMs(n: u64) void {
    std.Io.sleep(testing.io, .fromMilliseconds(@intCast(n)), .awake) catch {};
}

fn firstTab(host: *BrowserHost, allocator: std.mem.Allocator) !Browser.TabId {
    const tabs = try host.listTabs(allocator);
    defer Browser.freeTabs(allocator, tabs);
    return tabs[0].id;
}

/// What the Browser's thread reads of its window agent.
const AgentView = struct {
    runner: ?*anyopaque = null,
    thread: std.Thread.Id = 0,
    /// The agent's next queued engine deadline, ns; null: none queued.
    next_ns: ?u64 = null,
    take_runner: bool = false,

    fn read(ctx: ?*anyopaque, b: *Browser) void {
        const self: *AgentView = @ptrCast(@alignCast(ctx.?));
        const agent = b.getAgent() orelse return;
        self.thread = std.Thread.getCurrentId();
        var ns: u64 = 0;
        self.next_ns = if (v8_Isolate_NextForegroundTaskDelay(@ptrCast(agent), &ns)) ns else null;
        if (self.take_runner) self.runner = v8_test_ForegroundTaskRunner(@ptrCast(agent));
    }
};

/// Read the Browser's window agent (its call wakes the Browser, which runs
/// any engine task already due before it sleeps again).
fn view(host: *BrowserHost, take_runner: bool) !AgentView {
    var v: AgentView = .{ .take_runner = take_runner };
    try host.call(&v, AgentView.read);
    return v;
}

/// How long the Browser's turn after a read may take to end, at most: the
/// read's call returns before the turn that ran it does, and a task posted
/// meanwhile would be found by that turn rather than by a wake.
const turn_end_ms: u64 = 1_000;

/// Wait until the Browser's own next engine deadline is past `quiet_ms`
/// (or none is queued) and the turn that read it has ended: each read wakes
/// it, and a deadline due by then runs.
fn waitQuiet(host: *BrowserHost) !void {
    const start = nowMs();
    while (nowMs() - start < settle_ms) {
        const v = try view(host, false);
        const next = v.next_ns orelse {
            sleepMs(turn_end_ms);
            return;
        };
        if (next >= quiet_ms * ms) {
            sleepMs(turn_end_ms);
            return;
        }
        sleepMs(next / ms + 50);
    }
    return error.BrowserNeverQuiet;
}

/// The probe a test thread posts: where and whether it ran.
const Probe = struct {
    ran: std.atomic.Value(bool) = .init(false),
    thread: std.atomic.Value(u64) = .init(0),

    fn run(ctx: ?*anyopaque) callconv(.c) void {
        const self: *Probe = @ptrCast(@alignCast(ctx.?));
        self.thread.store(@intCast(std.Thread.getCurrentId()), .release);
        self.ran.store(true, .release);
    }

    fn drop(_: ?*anyopaque) callconv(.c) void {}
};

/// Wait for `flag` with only a give-up.
fn waitFor(flag: *const std.atomic.Value(bool)) bool {
    const start = nowMs();
    while (!flag.load(.acquire)) {
        if (nowMs() - start >= give_up_ms) return false;
        sleepMs(10);
    }
    return true;
}

test "an idle Browser runs a task another thread posts for its window agent's engine" {
    const allocator = testing.allocator;
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try firstTab(host, allocator);
    const committed = try host.navigate(allocator, tab, "data:text/html,<title>idle</title><p>idle", .{ .wait = .complete, .timeout_ms = 10_000 });
    allocator.free(committed);

    const taken = try view(host, true);
    const runner = taken.runner orelse return error.NoRunner;
    defer v8_test_TaskRunner_Release(runner);
    try waitQuiet(host);

    // From this thread - not the Browser's - with nothing else to wake it.
    var probe: Probe = .{};
    v8_test_TaskRunner_Post(runner, Probe.run, Probe.drop, &probe, 0);
    if (!waitFor(&probe.ran)) {
        std.debug.print("the task posted for the idle Browser's engine had not run after {d} ms\n", .{give_up_ms});
        return error.PostedTaskNeverRan;
    }
    // It ran on the Browser's own thread, the agent's.
    try testing.expectEqual(@as(u64, @intCast(taken.thread)), probe.thread.load(.acquire));
}

// ---- the reach: a window's Atomics.waitAsync, resolved by a worker ----

/// A cross-origin isolated page (SharedArrayBuffer needs it) and its worker,
/// served on the loopback. The worker asks the server when to notify and the
/// page tells the server when its waitAsync resolves, so after the page is
/// quiet the test reaches neither through the page: nothing but the
/// notify's posted task can wake it.
const Route = struct { path: []const u8, content_type: []const u8, headers: []const u8 = "", body: []const u8 };

const coi_headers = "Cross-Origin-Opener-Policy: same-origin\r\nCross-Origin-Embedder-Policy: require-corp\r\n";

const page_html =
    \\<!doctype html><title>waiting</title><script>
    \\const sab = new SharedArrayBuffer(4);
    \\const cell = new Int32Array(sab);
    \\globalThis.worker = new Worker('/worker.js');
    \\worker.onmessage = () => { document.title = 'armed'; };
    \\worker.postMessage(sab);
    \\Atomics.waitAsync(cell, 0, 0).value.then((value) => fetch('/woke?' + value));
    \\</script>
;

const worker_js =
    \\let cell = null;
    \\function poll() {
    \\  fetch('/go').then((r) => r.text()).then((t) => {
    \\    if (t === 'go') { Atomics.store(cell, 0, 1); Atomics.notify(cell, 0); } else setTimeout(poll, 100);
    \\  }, () => setTimeout(poll, 100));
    \\}
    \\onmessage = (e) => { cell = new Int32Array(e.data); postMessage('armed'); poll(); };
;

const routes = [_]Route{
    .{ .path = "/page.html", .content_type = "text/html", .headers = coi_headers, .body = page_html },
    .{ .path = "/worker.js", .content_type = "text/javascript", .headers = coi_headers, .body = worker_js },
};

const Server = struct {
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    /// Set by the test: the worker's next ask is answered "go".
    go: std.atomic.Value(bool) = .init(false),
    woke: std.atomic.Value(bool) = .init(false),

    fn start(self: *Server) !void {
        self.* = .{ .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
    }

    fn stop(self: *Server) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
    }

    fn proxyUrl(self: *const Server, buffer: []u8) ![]const u8 {
        return std.fmt.bufPrint(buffer, "http://127.0.0.1:{d}", .{self.listener.port()});
    }

    fn serve(self: *Server) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const thread = std.Thread.spawn(.{}, answerAndClose, .{ self, stream }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(testing.io);
                continue;
            };
            thread.detach();
        }
    }

    fn answerAndClose(self: *Server, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(testing.io);
        self.answer(stream) catch {};
    }

    fn answer(self: *Server, stream: std.Io.net.Stream) !void {
        var input: [8192]u8 = undefined;
        var reader = stream.reader(testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        const full_path = if (std.mem.indexOf(u8, target, "://")) |scheme_end| blk: {
            const after = target[scheme_end + 3 ..];
            const slash = std.mem.indexOfScalar(u8, after, '/') orelse break :blk "/";
            break :blk after[slash..];
        } else target;
        const path = if (std.mem.indexOfScalar(u8, full_path, '?')) |q| full_path[0..q] else full_path;
        var output: [0]u8 = .{};
        var writer = stream.writer(testing.io, &output);
        if (std.mem.eql(u8, path, "/go")) {
            const body: []const u8 = if (self.go.load(.acquire)) "go" else "wait";
            try writer.interface.print("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n{s}", .{ body.len, body });
            try writer.interface.flush();
            return;
        }
        if (std.mem.eql(u8, path, "/woke")) {
            self.woke.store(true, .release);
            try writer.interface.writeAll("HTTP/1.1 204 No Content\r\nAccess-Control-Allow-Origin: *\r\nCross-Origin-Resource-Policy: cross-origin\r\nConnection: close\r\n\r\n");
            try writer.interface.flush();
            return;
        }
        for (routes) |route| {
            if (!std.mem.eql(u8, route.path, path)) continue;
            try writer.interface.print("HTTP/1.1 200 OK\r\nContent-Type: {s}\r\n{s}Content-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{ route.content_type, route.headers, route.body.len });
            try writer.interface.writeAll(route.body);
            try writer.interface.flush();
            return;
        }
        try writer.interface.writeAll("HTTP/1.1 404 Not Found\r\nContent-Length: 9\r\nConnection: close\r\n\r\nnot found");
        try writer.interface.flush();
    }
};

fn evaluateEquals(host: *BrowserHost, allocator: std.mem.Allocator, tab: Browser.TabId, source: []const u8, expected: []const u8) !bool {
    const result = try host.evaluate(allocator, tab, source, .{}, 10_000);
    defer result.deinit(allocator);
    return std.mem.eql(u8, result.json, expected);
}

test "an idle window's Atomics.waitAsync resolves when a worker notifies it" {
    const allocator = testing.allocator;
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    var proxy_buf: [64]u8 = undefined;
    const proxy = try server.proxyUrl(&proxy_buf);
    const host = try BrowserHost.start(allocator, .{ .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } } });
    defer host.stop();
    const tab = try firstTab(host, allocator);
    const committed = try host.navigate(allocator, tab, "http://localhost/page.html", .{ .wait = .complete, .timeout_ms = 20_000 });
    allocator.free(committed);
    try testing.expect(try evaluateEquals(host, allocator, tab, "String(self.crossOriginIsolated)", "{\"type\":\"string\",\"value\":\"true\"}"));
    // The worker holds the buffer.
    const armed_start = nowMs();
    while (!try evaluateEquals(host, allocator, tab, "document.title", "{\"type\":\"string\",\"value\":\"armed\"}")) {
        if (nowMs() - armed_start >= give_up_ms) return error.WorkerNeverArmed;
        sleepMs(20);
    }
    try waitQuiet(host);
    // The worker's next ask is answered: it notifies, from its own thread.
    server.go.store(true, .release);
    if (!waitFor(&server.woke)) {
        std.debug.print("the idle window's waitAsync had not resolved {d} ms after its worker's notify was due\n", .{give_up_ms});
        return error.WaitAsyncNeverResolved;
    }
}
