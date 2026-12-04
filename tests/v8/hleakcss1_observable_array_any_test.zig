//! An ObservableArray's backing list is the array's own (lane hleakcss1):
//! WebIDL keeps it on the array's proxy handler ([[ProxyHandler]].
//! [[BackingList]], WebIDL 3.10 "create an observable array exotic object"),
//! so its values live exactly as long as the array, and an array that only
//! its own values reach is collected with them.
//!
//! The V8 adapter (observable_array.zig) kept the list as native strong
//! engine handles: each value a root. A value that reaches back to its
//! array - an object holding the array, or (adoptedStyleSheets) a sheet
//! whose realm holds the array's owner - kept the array, and so the list,
//! for its agent's life. These pin the generic ObservableArray<any> path,
//! which no IDL attribute Crane implements uses yet; the
//! ObservableArray<CSSStyleSheet> path is tests/html/
//! hleakcss1_adopted_sheets_realm_test.zig's.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const protocol = @import("engine");
const interfaces = @import("interfaces");
const v8 = @import("v8");
const ffi = v8.ffi;

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const Reports = struct {
    count: usize = 0,

    fn report(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
        std.debug.print("reported: {s}\n", .{info.message});
    }

    fn reporter(self: *Reports) protocol.Reporter {
        return .{ .report = report, .host = self };
    }
};

const no_hooks: protocol.HostHooks = .{};

fn expectEval(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
    var reports: Reports = .{};
    const answer = try protocol.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, reports.reporter());
    defer testing.allocator.free(answer);
    if (reports.count != 0) return error.ScriptThrew;
    try testing.expectEqualStrings(expected, answer);
}

/// Put the array where script sees it, as `globalThis[name]`.
fn expose(realm: runtime.Context, name: []const u8, value: runtime.JSValue) !void {
    const isolate = ffi.v8_Isolate_GetCurrent() orelse return error.NoIsolate;
    const context = realm.getEngineContextAs(ffi.Context) orelse return error.NoContext;
    const global = ffi.v8_Context_Global(context) orelse return error.NoGlobal;
    defer ffi.v8_Object_Dispose(global);
    const key = ffi.v8_String_NewFromUtf8(isolate, name.ptr, @intCast(name.len)) orelse return error.StringFailed;
    defer ffi.v8_String_Dispose(key);
    if (!ffi.v8_Object_Set(global, context, @ptrCast(key), @ptrCast(@alignCast(value.handle.ptr)))) return error.SetFailed;
}

/// A few full collections, each running the finalizers it queued.
fn collect(agent: *protocol.Agent) void {
    for (0..4) |_| protocol.requestGarbageCollection(agent);
}

/// An agent with a window realm and one ObservableArray<any>, `kept`, on its
/// global; `body` runs with them, then the realm and agent end.
fn withArray(comptime body: fn (agent: *protocol.Agent, isolate: *ffi.Isolate, realm: runtime.Context) anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,

        fn thread(self: *@This()) void {
            self.steps() catch |err| {
                self.failure = err;
            };
        }

        fn steps(_: *@This()) !void {
            var scope = runtime.BrowserScope.init(std.heap.c_allocator);
            defer scope.deinit();
            const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
            defer protocol.destroyAgent(agent);
            const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
            const realm = try protocol.createWindowRealm(&.{
                .agent_cluster_cross_origin_isolated = true,
                .agent = agent,
                .allocator = std.heap.c_allocator,
                .from_snapshot = false,
                .timer = null,
                .origin = "https://arrays.test",
                .browser_scope = &scope,
                .create_global_object = WindowHost.createGlobalObject,
            });
            defer protocol.destroyWindowRealm(realm, .global_detached);
            {
                // Made in the realm, as a binding getter makes one while
                // script runs there.
                const context = realm.getEngineContextAs(ffi.Context) orelse return error.NoContext;
                ffi.v8_Context_Enter(context);
                defer ffi.v8_Context_Exit(context);
                // ENGINE-OWNED: never released here.
                const array = try protocol.createObservableArray(realm, .{});
                try expose(realm, "kept", array);
            }
            try body(agent, isolate, realm);
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{ .stack_size = 16 * 1024 * 1024 }, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

test "an ObservableArray<any> keeps its values - primitives and the very objects script stored - through collections" {
    test_process.start();
    interfaces.process_hooks.startHooksForTest();
    try withArray(struct {
        fn body(agent: *protocol.Agent, _: *ffi.Isolate, realm: runtime.Context) !void {
            // Stored through the set trap (an index, then push's), and
            // nothing but the array references them afterwards.
            try expectEval(realm, "(() => { kept[0] = { expando: 'o' }; kept[1] = 'str'; kept[2] = 42; kept.push({ expando: 'p' }); })(); String(kept.length)", "4");
            collect(agent);
            try expectEval(realm, "kept.length === 4 && kept[0].expando === 'o' && kept[1] === 'str' && kept[2] === 42 && kept[3].expando === 'p' ? 'kept' : 'lost'", "kept");
            // Values deleted from the end go; the rest stay.
            try expectEval(realm, "kept.length = 1; String(kept.length)", "1");
            collect(agent);
            try expectEval(realm, "kept.length === 1 && kept[0].expando === 'o' ? 'kept' : 'lost'", "kept");
        }
    }.body);
}

test "an ObservableArray<any> that only its own values reach is collected, its backing list with it" {
    test_process.start();
    interfaces.process_hooks.startHooksForTest();
    try withArray(struct {
        fn body(agent: *protocol.Agent, isolate: *ffi.Isolate, realm: runtime.Context) !void {
            collect(agent);
            const before = v8.observable_array.liveCount(isolate);
            // A value that reaches back to its array, then the array dropped:
            // only its own backing list reaches it now.
            try expectEval(realm, "kept[0] = { back: kept }; delete globalThis.kept; 'dropped'", "dropped");
            collect(agent);
            const after = v8.observable_array.liveCount(isolate);
            std.debug.print("ObservableArray<any> reached only by its own value: live arrays {d} -> {d}\n", .{ before, after });
            try testing.expectEqual(before - 1, after);
        }
    }.body);
}
