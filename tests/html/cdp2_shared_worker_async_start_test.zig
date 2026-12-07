//! Lane cdp2 (queue 294, GH #197): a shared worker's script is fetched without
//! blocking its creator, from the worker's own environment.
//!
//! HTML "run a worker" (8.1.3.5) makes the worker's global scope and runs in
//! parallel with the SharedWorker constructor's manager steps: the creator's
//! event loop goes on running its tasks while the script's fetch is in
//! flight. A second SharedWorker of the same constructor URL, name and storage
//! key made meanwhile finds that global scope (its closing flag false) and
//! connects to it - one fetch for both. All three browsers keep the creator
//! running: Blink's SharedWorkerHost fetches the script in the browser process
//! (WorkerScriptFetcher) and its clients join the starting host (SharedWorker
//! ServiceImpl::ConnectToWorker); a script that fails to load tells every
//! client (SharedWorkerHost::OnScriptLoadFailed, for each of its clients), so
//! each SharedWorker fires `error`. Crane fetched the script with a blocking
//! fetch on the creator's thread, before the worker existed
//! (worker_host.zig SharedConnect.runSharedWorker), so a slow script stalled
//! its page and its timers, and a second SharedWorker started a second fetch.
//!
//! The server holds the scripts until the test lets them go, so each test sees
//! the creator while the fetch is in flight. Each test runs a whole Browser on
//! a thread of its own (a Browser's agent belongs to the thread that made it),
//! on std.testing.allocator.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const clock = @import("clock");
const LoopbackListener = @import("loopback_listener").LoopbackListener;
const helpers = @import("edges_node_holders_helpers.zig");

/// Answers /shared.js (a shared worker that posts `ran` on each connection's
/// port) and /missing-shared.js (404) once the test releases them - at most
/// 5 s, so that a creator that waits for the script (the bug) goes on - and
/// counts the requests for each.
const Server = struct {
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    /// Requests for /shared.js and /missing-shared.js.
    shared_requests: std.atomic.Value(u32) = .init(0),
    missing_requests: std.atomic.Value(u32) = .init(0),
    /// The test lets the held scripts go.
    released: std.atomic.Value(bool) = .init(false),
    /// A held script has been answered.
    answered: std.atomic.Value(bool) = .init(false),

    fn start() !*Server {
        const self = try testing.allocator.create(Server);
        errdefer testing.allocator.destroy(self);
        self.* = .{ .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    fn stop(self: *Server) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        testing.allocator.destroy(self);
    }

    fn serve(self: *Server) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const thread = std.Thread.spawn(.{}, answerAndClose, .{ self, stream }) catch {
                stream.close(testing.io);
                _ = self.active.fetchSub(1, .acq_rel);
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
        var output_buffer: [0]u8 = .{};
        var writer = stream.writer(testing.io, &output_buffer);
        const missing = std.mem.startsWith(u8, head, "GET /missing-shared.js");
        if (!missing and !std.mem.startsWith(u8, head, "GET /shared.js")) {
            try writer.interface.writeAll("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n");
            try writer.interface.flush();
            return;
        }
        _ = (if (missing) &self.missing_requests else &self.shared_requests).fetchAdd(1, .acq_rel);
        const deadline = clock.monotonicMillis() + 5000;
        while (!self.listener.isStopping() and !self.released.load(.acquire) and clock.monotonicMillis() < deadline) clock.sleep(std.time.ns_per_ms);
        if (self.listener.isStopping()) return;
        if (missing) {
            try writer.interface.writeAll("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n");
        } else {
            const script = "onconnect = (e) => e.ports[0].postMessage('ran');";
            var head_buffer: [192]u8 = undefined;
            try writer.interface.writeAll(try std.fmt.bufPrint(&head_buffer, "HTTP/1.1 200 OK\r\nContent-Type: text/javascript\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n", .{script.len}));
            try writer.interface.writeAll(script);
        }
        try writer.interface.flush();
        self.answered.store(true, .release);
    }
};

const Page = struct {
    server: *Server,
    browser: *browser_mod.Browser,
    base: []u8,

    fn open() !Page {
        const server = try Server.start();
        errdefer server.stop();
        const base = try std.fmt.allocPrint(testing.allocator, "http://127.0.0.1:{d}/", .{server.listener.port()});
        errdefer testing.allocator.free(base);
        const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
        errdefer browser.deinit();
        try browser.navigateWithOptions(base, .window, .{ .skip_load = true });
        const page = browser.current_context orelse return error.NoPage;
        try page.loadHTML("<!doctype html><link rel=\"icon\" href=\"data:,\"><body>", .{ .base_url = base });
        _ = try browser.runEventLoopBlocking(10);
        return .{ .server = server, .browser = browser, .base = base };
    }

    /// The Browser ends first: its workers end with it, and the server's
    /// held answers end with the server.
    fn close(self: *Page) void {
        self.browser.deinit();
        self.server.stop();
        testing.allocator.free(self.base);
    }

    fn run(self: *Page, script: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        try page.runScript(script);
    }

    fn eval(self: *Page, script: []const u8) ![]u8 {
        const page = self.browser.current_context orelse return error.NoPage;
        return page.evaluateScriptToString(script, testing.allocator);
    }

    /// Run the event loop until `counter` reaches `n`, at most 2 s.
    fn awaitRequests(self: *Page, counter: *std.atomic.Value(u32), n: u32) !void {
        for (0..200) |_| {
            if (counter.load(.acquire) >= n) return;
            _ = try self.browser.runEventLoopBlocking(10);
        }
        return error.RequestNeverArrived;
    }

    /// Run the event loop until `state` (a JSON array in the page) is
    /// `expected`, at most 3 s; then expect it.
    fn expectState(self: *Page, expected: []const u8) !void {
        for (0..300) |_| {
            const state = try self.eval("JSON.stringify(state)");
            defer testing.allocator.free(state);
            if (std.mem.eql(u8, state, expected)) return;
            _ = try self.browser.runEventLoopBlocking(10);
        }
        const state = try self.eval("JSON.stringify(state)");
        defer testing.allocator.free(state);
        try testing.expectEqualStrings(expected, state);
    }
};

fn creatorRunsTasksWhileScriptLoads() !void {
    var page = try Page.open();
    defer page.close();
    try page.run(
        \\globalThis.state = [];
        \\globalThis.worker = new SharedWorker('shared.js');
        \\worker.port.onmessage = (e) => state.push('message ' + e.data);
        \\worker.onerror = () => state.push('error');
        \\setTimeout(() => state.push('timer'), 0);
    );
    try page.awaitRequests(&page.server.shared_requests, 1);
    // The creator's timer ran while the script is still held.
    try page.expectState("[\"timer\"]");
    try testing.expect(!page.server.answered.load(.acquire));
    page.server.released.store(true, .release);
    try page.expectState("[\"timer\",\"message ran\"]");
}

test "new SharedWorker()'s script is fetched without blocking its creator: the creator's timers run while it loads" {
    try helpers.onFreshThread(creatorRunsTasksWhileScriptLoads);
}

fn secondConnectsToStartingWorker() !void {
    var page = try Page.open();
    defer page.close();
    try page.run(
        \\globalThis.state = [];
        \\globalThis.first = new SharedWorker('shared.js');
        \\first.port.onmessage = (e) => state.push('first ' + e.data);
    );
    try page.awaitRequests(&page.server.shared_requests, 1);
    try testing.expect(!page.server.answered.load(.acquire));
    // Made while the first's script is in flight: it joins that worker.
    try page.run(
        \\globalThis.second = new SharedWorker('shared.js');
        \\second.port.onmessage = (e) => state.push('second ' + e.data);
    );
    for (0..20) |_| _ = try page.browser.runEventLoopBlocking(10);
    page.server.released.store(true, .release);
    try page.expectState("[\"first ran\",\"second ran\"]");
    try testing.expectEqual(@as(u32, 1), page.server.shared_requests.load(.acquire));
}

test "a SharedWorker made while another's script loads connects to that starting worker: one fetch, a connect for each" {
    try helpers.onFreshThread(secondConnectsToStartingWorker);
}

fn failureFiresErrorAtEach() !void {
    var page = try Page.open();
    defer page.close();
    try page.run(
        \\globalThis.state = [];
        \\globalThis.first = new SharedWorker('missing-shared.js');
        \\first.onerror = () => state.push('first error');
    );
    try page.awaitRequests(&page.server.missing_requests, 1);
    try testing.expect(!page.server.answered.load(.acquire));
    try page.run(
        \\globalThis.second = new SharedWorker('missing-shared.js');
        \\second.onerror = () => state.push('second error');
    );
    for (0..20) |_| _ = try page.browser.runEventLoopBlocking(10);
    page.server.released.store(true, .release);
    try page.expectState("[\"first error\",\"second error\"]");
    try testing.expectEqual(@as(u32, 1), page.server.missing_requests.load(.acquire));
}

test "a shared worker's script that fails to load fires error at every SharedWorker connected to it, after one fetch" {
    try helpers.onFreshThread(failureFiresErrorAtEach);
}
