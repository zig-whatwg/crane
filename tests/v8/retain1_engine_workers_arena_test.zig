//! The engine's worker threads and glibc's malloc arenas after the process start
//! (lane retain1, queue 104, [ruling retain1-2]).
//!
//! A host's main makes the platform's part of the process start first
//! (platform.initializeBeforeThreadCreation: glibc's arenas capped at two, shared
//! by every thread), then the
//! engine's (engine.initializeBeforeThreadCreation), whose platform starts the
//! engine's workers - and the test runner's process start does the same, in that
//! order (tests/test_runner/runner.zig `startEngineOnce`). V8's workers allocate
//! as they start: with the cap set later, in initializePlatform, 4 or 5 of them
//! had made their first malloc before it (server1, an interposer's first-call
//! order: the workers' at sequence 2-6, mallopt at 6 or 7), glibc gave each an
//! arena, and every later thread spread over those arenas - 2 to 5 thread arenas
//! holding 4-7 MB on the perf suite's attributes page. So the test asks the
//! process, after its start and after the engine's workers have worked: glibc has
//! made no more arenas than the cap - the main one and one more - not one per
//! worker.
//!
//! Linux with glibc only; not under ThreadSanitizer, whose own allocator serves
//! malloc there, so no thread ever reaches glibc's arenas.

const std = @import("std");
const builtin = @import("builtin");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const protocol = @import("engine");
const interfaces = @import("interfaces");
const ffi = @import("v8").ffi;

const glibc = builtin.os.tag == .linux and builtin.abi.isGnu();

/// The most arenas the platform's start lets glibc make (kit/posix
/// `malloc_arenas`): the main one and one more.
const platform_cap = 2;

extern "c" fn malloc_info(options: c_int, stream: *anyopaque) c_int;
extern "c" fn open_memstream(buffer: *?[*]u8, size: *usize) ?*anyopaque;
extern "c" fn fclose(stream: *anyopaque) c_int;

/// The arenas glibc has made in this process, the main one included: the
/// `<heap nr="...">` elements of malloc_info's report (one per arena).
fn arenaCount() !usize {
    var buffer: ?[*]u8 = null;
    var size: usize = 0;
    const stream = open_memstream(&buffer, &size) orelse return error.OpenMemstreamFailed;
    const reported = malloc_info(0, stream);
    if (fclose(stream) != 0) return error.FcloseFailed;
    defer std.c.free(buffer);
    if (reported != 0) return error.MallocInfoFailed;
    const report = (buffer orelse return error.NoReport)[0..size];
    return std.mem.count(u8, report, "<heap nr=");
}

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

test "after the process start, the engine's worker threads have made no glibc arenas beyond the cap" {
    if (comptime !glibc or builtin.sanitize_thread) return error.SkipZigTest;
    test_process.start();
    const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &test_process.no_hooks, .host = null, .allocator = std.heap.c_allocator });
    defer protocol.destroyAgent(agent);
    const realm = try protocol.createWindowRealm(&.{
        .agent_cluster_cross_origin_isolated = true,
        .agent = agent,
        .allocator = std.heap.c_allocator,
        .from_snapshot = false,
        .timer = null,
        .origin = "https://retain1.test",
        .global_this = .new_window_proxy,
        .create_global_object = WindowHost.createGlobalObject,
    });
    defer protocol.destroyWindowRealm(realm, .global_detached);
    // Work for the engine's workers: functions hot enough to be compiled
    // concurrently, and garbage for concurrent marking and sweeping.
    var reports: Reports = .{};
    const got = try protocol.evaluateClassicScript(realm, .{ .utf8 =
        \\function f(a, i) { return (a * 31 + i) | 0; }
        \\let s = 0;
        \\for (let r = 0; r < 200; r++) { const k = []; for (let i = 0; i < 2000; i++) { s = f(s, i); k.push({ i, s }); } }
        \\s
    }, "", null, reports.reporter());
    got.release();
    try testing.expectEqual(@as(usize, 0), reports.count);
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    const entered = ffi.v8_Isolate_GetCurrent() != isolate;
    if (entered) ffi.v8_Isolate_Enter(isolate);
    ffi.v8_Isolate_RequestGarbageCollection(isolate);
    ffi.v8_Isolate_RequestGarbageCollection(isolate);
    if (entered) ffi.v8_Isolate_Exit(isolate);

    const arenas = try arenaCount();
    std.debug.print("glibc arenas after the process start and the engine's work: {d} (the main one and {d} more; the cap: {d})\n", .{ arenas, arenas - 1, platform_cap });
    try testing.expect(arenas <= platform_cap);
}
