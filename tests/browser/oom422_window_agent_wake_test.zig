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
//! Each test asserts the WAKE, counted, and then waits for the EVENT - the
//! posted task ran on the Browser's thread, a worker's Atomics.notify
//! resolved the window's waitAsync - with only a give-up (module give_up).
//! The wake is the loop sink's notify count (TaskSink.Probe.notifies, a test
//! build's): with no sink, the post notifies nothing and the task waits for
//! the Browser's own next wake, which comes within the give-up anyway (V8's
//! memory reducer, 30 s), so the event alone would pass; the count does not
//! (tests/AGENTS.md, "Tests come first": order is counted, not timed).

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;
const give_up = @import("give_up");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

/// The engine adapter's test-build hooks (protocol_agents.zig TestHooks):
/// the runner V8 asked for at the agent's start (taken on the agent's
/// thread), a task posted to it from any thread - as the engine posts one
/// from another thread - and the agent's next queued engine deadline.
extern fn crane_test_engine_task_runner(agent: *anyopaque) ?*anyopaque;
extern fn crane_test_release_engine_task_runner(runner: *anyopaque) void;
extern fn crane_test_post_engine_task(runner: *anyopaque, run: *const fn (?*anyopaque) callconv(.c) void, data: ?*anyopaque) void;

/// The Browser's event loop and its sink (runtime.TaskSink, a module this
/// directory does not import): the loop's wake, whose test-build probe
/// counts every notify.
const EventLoop = @typeInfo(@typeInfo(@FieldType(Browser, "event_loop")).optional.child).pointer.child;
const LoopSink = @typeInfo(@typeInfo(@TypeOf(EventLoop.taskSink)).@"fn".return_type.?).pointer.child;

/// A poll's pace while the test waits for an event: never a bound.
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
    /// The loop's sink: the Browser's for its life.
    sink: ?*LoopSink = null,
    take_runner: bool = false,

    fn read(ctx: ?*anyopaque, b: *Browser) void {
        const self: *AgentView = @ptrCast(@alignCast(ctx.?));
        const agent = b.getAgent() orelse return;
        self.thread = std.Thread.getCurrentId();
        self.sink = b.event_loop.?.taskSink();
        if (self.take_runner) self.runner = crane_test_engine_task_runner(@ptrCast(agent));
    }
};

/// Read the Browser's window agent, on its thread.
fn view(host: *BrowserHost, take_runner: bool) !AgentView {
    var v: AgentView = .{ .take_runner = take_runner };
    try host.call(&v, AgentView.read);
    return v;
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
};

/// Wait for `flag`, or fail naming `what` at the give-up limit.
fn waitFor(flag: *const std.atomic.Value(bool), what: []const u8) !void {
    const deadline: give_up.Deadline = .default();
    while (!flag.load(.acquire)) {
        try deadline.check(what);
        sleepMs(10);
    }
}

test "an idle Browser runs a task another thread posts for its window agent's engine" {
    const allocator = testing.allocator;
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    const tab = try firstTab(host, allocator);
    const committed = try host.navigate(allocator, tab, "data:text/html,<title>idle</title><p>idle", .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) });
    allocator.free(committed);

    const taken = try view(host, true);
    const runner = taken.runner orelse return error.NoRunner;
    defer crane_test_release_engine_task_runner(runner);
    const sink = taken.sink orelse return error.NoSink;

    // From this thread - not the Browser's. The post's notify is this
    // thread's own step, so the count moved by the time the post returns:
    // the wake the engine protocol's contract asks for
    // (engine_protocol.zig nextEngineTaskDelay).
    var probe: Probe = .{};
    const notified_before = sink.probe.notifies.load(.acquire);
    crane_test_post_engine_task(runner, Probe.run, &probe);
    const notified_after = sink.probe.notifies.load(.acquire);
    if (notified_after == notified_before) {
        std.debug.print("the task posted for the Browser's engine from another thread notified its loop's sink 0 times\n", .{});
        return error.PostWokeNoSink;
    }
    try waitFor(&probe.ran, "the task posted for the Browser's engine");
    // It ran on the Browser's own thread, the agent's.
    try testing.expectEqual(@as(u64, @intCast(taken.thread)), probe.thread.load(.acquire));
}

// ---- the reach: a window's Atomics.waitAsync, resolved by a worker ----

/// A cross-origin isolated page (SharedArrayBuffer needs it) and its worker,
/// served on the loopback. The worker asks the server when to notify, and the
/// page hands its waitAsync's resolution to the worker, which tells the
/// server: after the page is armed nothing reaches the window - no call of
/// the test's, no fetch of its own - but the notify's posted task, so the
/// window loop's sink is notified by that alone.
const Route = struct { path: []const u8, content_type: []const u8, headers: []const u8 = "", body: []const u8 };

const coi_headers = "Cross-Origin-Opener-Policy: same-origin\r\nCross-Origin-Embedder-Policy: require-corp\r\n";

const page_html =
    \\<!doctype html><title>waiting</title><script>
    \\const sab = new SharedArrayBuffer(4);
    \\const cell = new Int32Array(sab);
    \\globalThis.worker = new Worker('/worker.js');
    \\worker.onmessage = () => { document.title = 'armed'; };
    \\worker.postMessage(sab);
    \\Atomics.waitAsync(cell, 0, 0).value.then((value) => worker.postMessage(value));
    \\</script>
;

const worker_js =
    \\let cell = null;
    \\function poll() {
    \\  fetch('/go').then((r) => r.text()).then((t) => {
    \\    if (t === 'go') { Atomics.store(cell, 0, 1); Atomics.notify(cell, 0); } else setTimeout(poll, 100);
    \\  }, () => setTimeout(poll, 100));
    \\}
    \\onmessage = (e) => {
    \\  if (typeof e.data === 'string') { fetch('/woke?' + e.data); return; }
    \\  cell = new Int32Array(e.data); postMessage('armed'); poll();
    \\};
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
    const result = try host.evaluate(allocator, tab, source, .{}, give_up.hostCall(give_up.default_ms));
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
    const committed = try host.navigate(allocator, tab, "http://localhost/page.html", .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) });
    allocator.free(committed);
    try testing.expect(try evaluateEquals(host, allocator, tab, "String(self.crossOriginIsolated)", "{\"type\":\"string\",\"value\":\"true\"}"));
    // The worker holds the buffer.
    const armed: give_up.Deadline = .default();
    while (!try evaluateEquals(host, allocator, tab, "document.title", "{\"type\":\"string\",\"value\":\"armed\"}")) {
        try armed.check("the worker's 'armed'");
        sleepMs(20);
    }
    const sink = (try view(host, false)).sink orelse return error.NoSink;
    const notified_before = sink.probe.notifies.load(.acquire);
    // The worker's next ask is answered: it notifies, from its own thread.
    server.go.store(true, .release);
    try waitFor(&server.woke, "the idle window's waitAsync, resolved by its worker's notify");
    // The resolution's task woke the window's loop: nothing else notifies
    // its sink meanwhile (above).
    if (sink.probe.notifies.load(.acquire) == notified_before) {
        std.debug.print("the worker's notify resolved the window's waitAsync with no notify of the window loop's sink: it ran on the Browser's own wake\n", .{});
        return error.NotifyWokeNoSink;
    }
}
