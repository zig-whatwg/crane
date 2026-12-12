//! A removed frame's pending import() is discarded, not settled (lane conf5,
//! GitHub #250, ruling conf5-2).
//!
//! Removing a frame destroys its document, and HTML "destroy a document"
//! aborts it (step 2: "Cancel any instances of the fetch algorithm in the
//! context of document, discarding any tasks queued for them") and removes
//! its tasks (step 5): the import's fetch never completes, so
//! FinishLoadingImportedModule never runs and the promise never settles - as
//! in Chrome 157, whose DynamicImportTreeClient::NotifyModuleTreeLoadFinished
//! returns once the context is gone and whose ScriptPromiseResolver is
//! detached at ContextDestroyed. Firefox 161 rejects it with undefined and
//! Safari with a TypeError: no majority on the rejection, so the spec.
//!
//! What the discard must not do is hold anything: the import's request kept
//! its realm's context and its promise's resolver, and a discard lets both
//! go without settling (engine.discardDynamicImport). Each cycle here makes
//! a frame, starts an import() in it with a reaction from the page's realm,
//! and removes the frame in the same turn; after a full collection neither
//! V8's global handle bytes nor its native contexts may have grown.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const Browser = @import("browser").Browser;

const page_url = "https://conf5.test/page.html";

/// One cycle: a frame whose realm starts an import() of a module no other
/// cycle names (so none is in the module map: its delivery is a task, still
/// queued when the frame goes), a reaction from the page's realm on its
/// promise, and the frame's removal in the same turn.
const cycle =
    \\(() => {
    \\  const frame = document.createElement('iframe');
    \\  document.body.append(frame);
    \\  const n = ++globalThis.conf5Started;
    \\  const pending = frame.contentWindow.eval('import("data:text/javascript,export default ' + n + ';")');
    \\  pending.then(() => { ++globalThis.conf5Settled; }, () => { ++globalThis.conf5Settled; });
    \\  frame.remove();
    \\  return 'ok';
    \\})()
;

const Page = struct {
    browser: *Browser,

    fn open(allocator: std.mem.Allocator) !Page {
        const browser = try Browser.init(allocator, .{ .snapshot_path = "" });
        errdefer browser.deinit();
        try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
        const page = browser.current_context orelse return error.NoPage;
        try page.loadHTML("<!doctype html><body>", .{ .base_url = page_url });
        _ = try browser.runEventLoopBlocking(10);
        return .{ .browser = browser };
    }

    fn close(self: Page) void {
        self.browser.deinit();
    }

    fn realm(self: Page) !runtime.Context {
        return self.browser.getRealm() orelse error.NoRealm;
    }

    fn expect(self: Page, source: []const u8, want: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        const got = try page.evaluateScriptToString(source, self.browser.allocator);
        defer self.browser.allocator.free(got);
        if (!std.mem.eql(u8, want, got)) std.debug.print("{s}\n  answered {s}\n", .{ source, got });
        try testing.expectEqualStrings(want, got);
    }

    /// Runs the page's event loop until it is idle: every queued delivery,
    /// dropped task and deferred teardown slice has run.
    fn settle(self: Page) !void {
        for (0..10) |_| _ = try self.browser.runEventLoopBlocking(10);
    }

    /// Full collections, with the event loop between them: a collected
    /// frame's teardown runs in slices from the event loop (src/AGENTS.md,
    /// "DOM lifetime"), and what it lets go is collected by the next one.
    fn collect(self: Page) !void {
        const Collect = struct {
            fn steps(data: ?*anyopaque) void {
                engine.requestGarbageCollection(@ptrCast(@alignCast(data.?)));
                engine.requestGarbageCollection(@ptrCast(@alignCast(data.?)));
            }
        };
        for (0..3) |_| {
            try engine.runInRealm(try self.realm(), Collect.steps, self.browser.getAgent().?);
            try self.settle();
        }
    }

    /// V8's own count of the bytes its global handles use, read with the
    /// page's realm entered.
    fn globalHandleBytes(self: Page) !i64 {
        const Probe = struct {
            value: ?i64 = null,
            allocator: std.mem.Allocator,
            fn read(data: ?*anyopaque) void {
                const probe: *@This() = @ptrCast(@alignCast(data.?));
                const counters = engine.diagnosticCounters(probe.allocator) catch return;
                defer probe.allocator.free(counters);
                for (counters) |counter| {
                    if (std.mem.eql(u8, counter.name, "global_handle_bytes")) probe.value = counter.value;
                }
            }
        };
        var probe: Probe = .{ .allocator = self.browser.allocator };
        try engine.runInRealm(try self.realm(), Probe.read, &probe);
        return probe.value orelse error.NoCounter;
    }

    fn realmCount(self: Page) usize {
        return engine.heapStatistics(self.browser.getAgent().?).realm_count;
    }

    /// `count` cycles in one turn each, then the event loop to idle.
    fn cycles(self: Page, count: usize) !void {
        for (0..count) |_| try self.expect(cycle, "ok");
        try self.settle();
    }
};

fn withPage(comptime body: fn (Page) anyerror!void) !void {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            runBody() catch |err| {
                failure.* = err;
            };
        }
        fn runBody() !void {
            var debug: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
            defer if (debug.deinit() == .leak) @panic("leaked");
            const page = try Page.open(debug.allocator());
            defer page.close();
            try page.expect("globalThis.conf5Started = 0; globalThis.conf5Settled = 0; 'ok'", "ok");
            try body(page);
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}

test "conf5: a removed frame's pending import() never settles" {
    try withPage(struct {
        fn body(page: Page) !void {
            try page.cycles(8);
            try page.collect();
            try page.expect("String(conf5Started)", "8");
            try page.expect("String(conf5Settled)", "0");
        }
    }.body);
}

/// Under one global handle per four cycles; the request kept two per cycle
/// (its realm's context and its promise's resolver), 32 * 2 * 16 B.
const margin = 128;

test "conf5: a removed frame's discarded import() keeps no handle and lets its realm go" {
    try withPage(struct {
        fn body(page: Page) !void {
            // A first round makes what later ones reuse.
            try page.cycles(4);
            try page.collect();
            const realms_before = page.realmCount();
            const bytes_before = try page.globalHandleBytes();
            try page.cycles(32);
            try page.collect();
            const realms_after = page.realmCount();
            const bytes_after = try page.globalHandleBytes();
            if (realms_after != realms_before or bytes_after - bytes_before >= margin)
                std.debug.print("32 removed frames with a pending import(): native contexts {d} -> {d}, global handle bytes {d} -> {d}\n", .{ realms_before, realms_after, bytes_before, bytes_after });
            try testing.expectEqual(realms_before, realms_after);
            try testing.expect(bytes_after - bytes_before < margin);
        }
    }.body);
}

// The protocol operation alone, on the pattern of
// sc2_import_request_control_test: a Window realm whose host captures each
// import()'s request and discards it at once. None of the promises settles,
// and the requests' context and resolver handles are gone.

const Capture = struct {
    window: ?*runtime.Instance = null,
    request: ?*engine.ImportRequest = null,

    fn load(host: ?*anyopaque, _: runtime.Context, _: engine.ImportReferrer, _: []const u8, _: ?[]const u8, request: *engine.ImportRequest) void {
        const self: *Capture = @ptrCast(@alignCast(host.?));
        self.request = request;
    }

    fn makeWindow(realm: runtime.Context, _: runtime.JSValue, data: ?*anyopaque) ?*runtime.Instance {
        const self: *Capture = @ptrCast(@alignCast(data.?));
        const window = interfaces.Window.init(testing.allocator, realm) catch return null;
        self.window = window;
        return window;
    }
};

fn ignoreReport(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

fn evaluateTrue(realm: runtime.Context, source: []const u8) !void {
    const value = try engine.evaluateClassicScript(realm, .{ .utf8 = source }, "https://conf5.test/referring.js", null, .{ .report = ignoreReport });
    defer value.release();
    if (!engine.toBoolean(realm, value.value)) {
        std.debug.print("false: {s}\n", .{source});
        return error.TestUnexpectedResult;
    }
}

const Discarding = struct {
    realm: runtime.Context,
    agent: *engine.Agent,
    capture: *Capture,

    /// `count` import() calls, each request discarded as it is made.
    fn imports(self: Discarding, count: usize) !void {
        for (0..count) |_| {
            try evaluateTrue(self.realm, "import('./imported.js').then(() => { ++conf5Settled; }, () => { ++conf5Settled; }); true");
            const request = self.capture.request orelse return error.NoImportRequest;
            self.capture.request = null;
            engine.discardDynamicImport(request);
            try engine.performMicrotaskCheckpoint(self.agent);
        }
    }

    /// V8's global handle bytes after two full collections.
    fn globalHandleBytes(self: Discarding) !i64 {
        const Probe = struct {
            value: ?i64 = null,
            agent: *engine.Agent,
            fn read(data: ?*anyopaque) void {
                const probe: *@This() = @ptrCast(@alignCast(data.?));
                engine.requestGarbageCollection(probe.agent);
                engine.requestGarbageCollection(probe.agent);
                const counters = engine.diagnosticCounters(testing.allocator) catch return;
                defer testing.allocator.free(counters);
                for (counters) |counter| {
                    if (std.mem.eql(u8, counter.name, "global_handle_bytes")) probe.value = counter.value;
                }
            }
        };
        var probe: Probe = .{ .agent = self.agent };
        try engine.runInRealm(self.realm, Probe.read, &probe);
        return probe.value orelse error.NoCounter;
    }
};

fn discardRun() !void {
    runtime.initializeRuntime(testing.allocator);
    defer runtime.deinitializeRuntime();
    interfaces.process_hooks.startHooksForTest();
    try engine.initializeEngine(.{});
    var capture: Capture = .{};
    const hooks: engine.HostHooks = .{ .loadImportedModule = Capture.load };
    const agent = try engine.createAgent(.{
        .can_block = false,
        .from_snapshot = false,
        .allocator = testing.allocator,
        .host = &capture,
        .hooks = &hooks,
    });
    defer engine.destroyAgent(agent);
    const realm = try engine.createWindowRealm(&.{
        .agent_cluster_cross_origin_isolated = true,
        .agent = agent,
        .allocator = testing.allocator,
        .from_snapshot = false,
        .timer = null,
        .origin = "https://conf5.test",
        .create_global_object = Capture.makeWindow,
        .host = &capture,
    });
    defer engine.destroyWindowRealm(realm, .global_detached);
    _ = capture.window orelse return error.NoWindow;
    try evaluateTrue(realm, "globalThis.conf5Settled = 0; true");

    const discarding: Discarding = .{ .realm = realm, .agent = agent, .capture = &capture };
    // A first round makes what later ones reuse.
    try discarding.imports(8);
    const before = try discarding.globalHandleBytes();
    try discarding.imports(64);
    const after = try discarding.globalHandleBytes();
    if (after - before >= margin) std.debug.print("64 discarded import() requests left {d} global handle bytes\n", .{after - before});
    try testing.expect(after - before < margin);
    try evaluateTrue(realm, "conf5Settled === 0");
}

test "conf5: engine.discardDynamicImport ends a request without settling its promise or keeping a handle" {
    const Run = struct {
        fn run(result: *anyerror!void) void {
            result.* = discardRun();
        }
    };
    var result: anyerror!void = {};
    const thread = try std.Thread.spawn(.{ .stack_size = 16 * 1024 * 1024 }, Run.run, .{&result});
    thread.join();
    try result;
}
