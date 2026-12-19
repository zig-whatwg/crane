//! The binding layer's half of GitHub #601 (lane tu1): a testing API is
//! installed in a realm only when the realm's Browser enables it.
//!
//! The TestUtils Standard, section 3: its interfaces "must not be enabled in
//! the default shipping configuration of user agents". Codegen marks the
//! constructs of the files that say so (src/webidl/codegen/testing_specs.zig:
//! `Meta.testing_only`), and the namespace binding installs one in a realm
//! only when the realm's Browser scope has the switch on
//! (runtime.ContextData.exposesTestUtils) - decided as each realm is made,
//! never by hiding what a shared template put there (lesson
//! codegen-realm-exposure-must-precede-template-installation). Gecko's
//! [Pref="dom.testing.testutils.enabled"] is checked the same way, as each
//! global's properties are defined; V8's --expose-gc installs gc() as each
//! context is made (bootstrapper.cc Genesis::InstallExtensions).
const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const v8 = @import("v8");
const ffi = v8.ffi;
const namespaces = v8.namespace_mod.generated_namespaces;

const Host = struct {
    fn window(r: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
        return interfaces.Window.init(testing.allocator, r) catch null;
    }
    fn report(_: ?*anyopaque, info: *const engine.ErrorInfo) void {
        std.debug.print("tu1 script error: {s}\n", .{info.message});
    }
    /// A worker host records the realm's Browser before its global object
    /// and its namespaces are made (html.worker_host recordRealm).
    fn onWorkerRealm(data: ?*anyopaque, realm: runtime.Context) void {
        realm.browser_scope = @ptrCast(@alignCast(data.?));
    }
};

fn expect(r: runtime.Context, source: []const u8, expected: []const u8) !void {
    const value = try engine.evaluateClassicScriptToString(r, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = Host.report, .host = null });
    defer testing.allocator.free(value);
    testing.expectEqualStrings(expected, value) catch |err| {
        std.debug.print("expression: {s}\n", .{source});
        return err;
    };
}

/// Every realm kind a Browser makes, its Browser scope's switch `on`: a
/// Window realm, a frame's, and a dedicated, shared and service worker's.
fn everyRealmOf(scope: *runtime.BrowserScope, on: bool) !void {
    const want = if (on) "object" else "undefined";
    const hooks: engine.HostHooks = .{};
    const agent = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &hooks, .allocator = testing.allocator });
    defer engine.destroyAgent(agent);
    const page = try engine.createWindowRealm(&.{ .agent_cluster_cross_origin_isolated = true, .agent = agent, .allocator = testing.allocator, .from_snapshot = false, .timer = null, .origin = "https://tu1.test", .browser_scope = scope, .create_global_object = Host.window });
    defer engine.destroyWindowRealm(page, .global_detached);
    try expect(page, "typeof TestUtils", want);
    try expect(page, "String(Object.getOwnPropertyNames(globalThis).includes('TestUtils'))", if (on) "true" else "false");
    // Beside it, the namespaces that are not testing APIs are there either way.
    try expect(page, "[typeof console, typeof CSS, typeof WebAssembly].join()", "object,object,object");
    const frame = try engine.createWindowRealm(&.{ .agent_cluster_cross_origin_isolated = true, .agent = agent, .allocator = testing.allocator, .from_snapshot = false, .timer = null, .origin = "https://tu1.test", .browser_scope = scope, .create_global_object = Host.window, .parent = page });
    defer engine.destroyWindowRealm(frame, .global_detached);
    try expect(frame, "typeof TestUtils", want);
    inline for (.{ .dedicated, .shared, .service }) |global| {
        const made = try engine.createWorkerRealm(agent, &.{ .agent_cluster_cross_origin_isolated = true, .global = global, .url = "https://tu1.test/worker.js", .allocator = testing.allocator, .timer = null, .event_loop = @import("inline_task_loop.zig").eventLoop(), .on_realm = Host.onWorkerRealm, .data = scope });
        defer engine.destroyWorkerRealm(made.realm, null, null);
        try expect(made.realm, "typeof TestUtils", want);
    }
}

fn check(on: bool) !void {
    test_process.start();
    interfaces.process_hooks.startHooksForTest();
    // A standalone runtime of this test's own (test_process.OwnRuntime): its
    // scope's switch stays off, so a realm that names no Browser never has it.
    const own_runtime = test_process.OwnRuntime.begin(testing.allocator);
    defer own_runtime.end();
    var browser = runtime.BrowserScope.init(testing.allocator);
    defer browser.deinit();
    browser.test_utils = on;
    try everyRealmOf(&browser, on);
}

fn onThread(comptime body: fn (bool) anyerror!void, on: bool) !void {
    var result: anyerror!void = {};
    const thread = try std.Thread.spawn(.{}, struct {
        fn run(out: *anyerror!void, arg: bool) void {
            out.* = body(arg);
        }
    }.run, .{ &result, on });
    thread.join();
    try result;
}

test "tu1 a Browser scope with the switch off: no realm it makes - Window, frame, dedicated, shared or service worker - has TestUtils" {
    try onThread(check, false);
}

test "tu1 a Browser scope with the switch on: every realm it makes has TestUtils" {
    try onThread(check, true);
}

fn scopeless() !void {
    test_process.start();
    interfaces.process_hooks.startHooksForTest();
    const own_runtime = test_process.OwnRuntime.begin(testing.allocator);
    defer own_runtime.end();
    const hooks: engine.HostHooks = .{};
    const agent = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &hooks, .allocator = testing.allocator });
    defer engine.destroyAgent(agent);
    // No Browser scope: the realm's is the standalone one, whose switch is
    // off - the default is the safe answer.
    const page = try engine.createWindowRealm(&.{ .agent_cluster_cross_origin_isolated = true, .agent = agent, .allocator = testing.allocator, .from_snapshot = false, .timer = null, .origin = "https://tu1.test", .create_global_object = Host.window });
    defer engine.destroyWindowRealm(page, .global_detached);
    try expect(page, "typeof TestUtils", "undefined");
}

test "tu1 a realm no Browser made has no TestUtils" {
    var result: anyerror!void = {};
    const thread = try std.Thread.spawn(.{}, struct {
        fn run(out: *anyerror!void) void {
            out.* = scopeless();
        }
    }.run, .{&result});
    thread.join();
    try result;
}

test "tu1 codegen marks TestUtils, and only the TestUtils Standard's constructs, as a testing API" {
    // hasdecl: the generated TestUtils namespace (src/webidl/namespaces/
    // TestUtils.zig), whose Meta declares testing_only pub.
    const marked = comptime if (@hasDecl(namespaces.TestUtils.Meta, "testing_only")) namespaces.TestUtils.Meta.testing_only else false;
    try testing.expect(marked);
    inline for (.{ "console", "CSS", "WebAssembly" }) |name| {
        // hasdecl: generated namespaces, whose Meta declares testing_only
        // pub when it declares it at all.
        try testing.expect(!@hasDecl(@field(namespaces, name).Meta, "testing_only"));
    }
}

test "tu1 a Browser scope's switch is off unless its Browser turned it on" {
    var scope = runtime.BrowserScope.init(testing.allocator);
    defer scope.deinit();
    try testing.expect(!scope.test_utils);
}
