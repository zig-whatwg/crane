//! A JavaScript module's record outlives its host's script while its module
//! may still be reached (lane smallrt1, queue 35).
//!
//! HTML's module script is its Module Record's [[HostDefined]], and
//! HostGetImportMetaProperties reads the script's base URL whenever
//! import.meta is first touched. Crane's host lets its module scripts go with
//! its document's module map, and that released the adapter's record too, so
//! a function the page still held of a navigated-away frame's module read
//! import.meta.url undefined (tests/html/smallrt1_import_meta_destroyed_test.zig).
//! The adapter now keeps a released JavaScript module's record as an
//! "orphan" (protocol_modules.zig `orphan`): weak, with the URL it was parsed
//! with, freed once its module is collected or with its agent. Both ends are
//! pinned here, leak-checked: the agent allocates its records with the
//! test's allocator.

const std = @import("std");
const testing = std.testing;
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const protocol = @import("engine");
const v8 = @import("v8");
const ffi = v8.ffi;
const interfaces = @import("interfaces");

var test_agent: test_process.TestAgent = .{};

/// The host: its scripts are gone - it answers "" for any of them, as
/// html.module_script.importMetaUrl does for a script its document let go.
const Host = struct {
    fn importMetaUrl(_: ?*anyopaque, _: *anyopaque) []const u8 {
        return "";
    }
};
const hooks: protocol.HostHooks = .{ .importMetaUrl = Host.importMetaUrl };

/// What the record's [[HostDefined]] names: the test's stand-in script.
var stand_in: u8 = 0;

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const Ignored = struct {
    fn report(_: ?*anyopaque, _: *const protocol.ErrorInfo) void {}
    const reporter: protocol.Reporter = .{ .report = report, .host = null };
};

fn openRealm() !struct { isolate: *ffi.Isolate, realm: runtime.Context } {
    const isolate = try test_agent.open(.{ .hooks = &hooks, .allocator = testing.allocator });
    const realm = try test_agent.windowRealm(&.{
        .agent_cluster_cross_origin_isolated = true,
        .agent = test_agent.agent(),
        .allocator = std.heap.c_allocator,
        .from_snapshot = false,
        .timer = null,
        .origin = "https://example.test",
        .create_global_object = WindowHost.createGlobalObject,
    });
    return .{ .isolate = isolate, .realm = realm };
}

fn none(_: ?*anyopaque, _: *protocol.ModuleRecord, _: protocol.ModuleRequest) ?*protocol.ModuleRecord {
    return null;
}

/// A module, parsed, linked and evaluated in `realm`, that hands the page a
/// function touching import.meta only when called.
fn runModule(realm: runtime.Context) !*protocol.ModuleRecord {
    const record = switch (try protocol.parseModule(realm, "globalThis.metaUrl = () => import.meta.url;", .{}, "https://example.test/dir/m.js", &stand_in)) {
        .record => |r| r,
        .parse_error => |e| {
            e.release();
            return error.DidNotParse;
        },
    };
    errdefer protocol.releaseModuleRecord(record);
    if (try protocol.linkModule(realm, record, none, null)) |link_error| {
        link_error.release();
        return error.DidNotLink;
    }
    const scope = try protocol.prepareToRunScript(realm);
    const evaluation = try protocol.evaluateModule(realm, record);
    protocol.cleanUpAfterRunningScript(scope);
    switch (evaluation) {
        .completed => {},
        .rejected => |reason| {
            reason.release();
            return error.DidNotEvaluate;
        },
        .pending => |promise| promise.release(),
    }
    return record;
}

fn evalString(realm: runtime.Context, source: []const u8) ![]u8 {
    return protocol.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, Ignored.reporter);
}

fn collect() void {
    for (0..4) |_| protocol.requestGarbageCollection(test_agent.agent());
}

test "a released module's record answers import.meta.url while its module lives, and goes with its module" {
    defer test_agent.close();
    const opened = try openRealm();
    const base = v8.protocol_modules.recordCount(opened.isolate);

    const record = try runModule(opened.realm);
    // The host lets its script go (its document's module map): the record
    // is kept, as an orphan, while the page holds the module's function.
    protocol.releaseModuleRecord(record);
    try testing.expectEqual(base + 1, v8.protocol_modules.recordCount(opened.isolate));
    collect();
    try testing.expectEqual(base + 1, v8.protocol_modules.recordCount(opened.isolate));

    // import.meta, first touched now: the URL the module was parsed with.
    const url = try evalString(opened.realm, "metaUrl()");
    defer testing.allocator.free(url);
    try testing.expectEqualStrings("https://example.test/dir/m.js", url);

    // The page lets the function go: the module is collected, and its
    // record with it, at the collection's return.
    const dropped = try evalString(opened.realm, "globalThis.metaUrl = null; 'dropped'");
    testing.allocator.free(dropped);
    collect();
    try testing.expectEqual(base, v8.protocol_modules.recordCount(opened.isolate));
}

test "an orphan record its module still holds goes with its agent" {
    defer test_agent.close();
    const opened = try openRealm();
    const base = v8.protocol_modules.recordCount(opened.isolate);
    const record = try runModule(opened.realm);
    protocol.releaseModuleRecord(record);
    collect();
    // Still reached (the page holds metaUrl) at the agent's end: freed by it
    // - the test's allocator reports anything left as a leak.
    try testing.expectEqual(base + 1, v8.protocol_modules.recordCount(opened.isolate));
}
