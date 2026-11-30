//! Whether an instance is a realm's Window is the realm's answer, not its
//! type name's (lane smallrt1, queue 36).
//!
//! The wrapper cache keeps a realm's Window alive past its wrapper - its
//! realm's end frees it - and hangs a Window's traced edges on its realm's
//! retained store, never on a wrapper. Both asked the vtable's NAME
//! ("Window"): any object whose interface reads "Window" and is no realm's
//! global was kept forever when script dropped it (a leak), and the edges
//! traced from it were dropped (protocol_realms.tracedEdgeHolderOfWindow
//! answered `.gone`). The realm records its Window as it binds its global;
//! that record is the answer. rc10 did the same for the world realms'
//! keeps (protocol_worlds.isOwnWindow).
//!
//! The object here is an ordinary Event whose vtable is a copy renamed
//! "Window", with a destructor that counts its runs.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const protocol = @import("engine");
const v8 = @import("v8");
const ffi = v8.ffi;
const interfaces = @import("interfaces");

var test_agent: test_process.TestAgent = .{};

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const Ignored = struct {
    fn report(_: ?*anyopaque, _: *const protocol.ErrorInfo) void {}
    const reporter: protocol.Reporter = .{ .report = report, .host = null };
};

/// The renamed object's destructor, counted.
const Counting = struct {
    /// The renamed vtable: it outlives the test's frame, as a type's does.
    var vtable: runtime.VTable = undefined;
    var runs: usize = 0;
    var original: *const fn (*runtime.Instance) void = undefined;
    fn deinit(instance: *runtime.Instance) void {
        runs += 1;
        original(instance);
    }
};

fn openRealm() !runtime.Context {
    _ = try test_agent.open(.{});
    return test_agent.windowRealm(&.{
        .agent_cluster_cross_origin_isolated = true,
        .agent = test_agent.agent(),
        .allocator = std.heap.c_allocator,
        .from_snapshot = false,
        .timer = null,
        .origin = "https://example.test",
        .create_global_object = WindowHost.createGlobalObject,
    });
}

fn run(realm: runtime.Context, source: []const u8) !void {
    try protocol.runClassicScript(realm, .{ .utf8 = source }, "", null, Ignored.reporter);
}

/// The platform object the page's global `name` holds.
fn objectOf(realm: runtime.Context, name: []const u8) !*runtime.Instance {
    const value = try protocol.evaluateClassicScript(realm, .{ .utf8 = name }, "", null, Ignored.reporter);
    defer value.release();
    return protocol.convertToPlatformObject(realm, value.borrow()) orelse error.NotAPlatformObject;
}

fn collect() void {
    for (0..4) |_| protocol.requestGarbageCollection(test_agent.agent());
}

test "an object named \"Window\" that is no realm's global is freed when script drops it" {
    defer test_agent.close();
    const realm = try openRealm();
    try run(realm, "globalThis.fake = new Event('fake');");
    const fake = try objectOf(realm, "fake");
    Counting.vtable = fake.vtable.*;
    Counting.vtable.name = "Window";
    Counting.original = fake.vtable.deinit.?;
    Counting.runs = 0;
    Counting.vtable.deinit = &Counting.deinit;
    fake.vtable = &Counting.vtable;

    try run(realm, "globalThis.fake = null;");
    collect();
    // Its wrapper died, and it was nobody's to keep: its destructor ran,
    // once. Before, the cache took it for a realm's Window and kept it.
    try testing.expectEqual(@as(usize, 1), Counting.runs);
}

test "an object named \"Window\" that is no realm's global keeps the values traced from it" {
    defer test_agent.close();
    const realm = try openRealm();
    try run(realm, "globalThis.fake = new Event('fake'); globalThis.child = { tag: 'child' };");
    const fake = try objectOf(realm, "fake");
    const own_vtable = fake.vtable;
    var renamed = fake.vtable.*;
    renamed.name = "Window";
    fake.vtable = &renamed;
    // The object is the page's still (the global holds it): its own vtable
    // back before the test's agent ends.
    defer fake.vtable = own_vtable;

    const child = try protocol.evaluateClassicScript(realm, .{ .utf8 = "child" }, "", null, Ignored.reporter);
    defer child.release();
    const slot: protocol.TracedSlot = .{ .name = "smallrt1-child" };
    protocol.traceValue(fake, child.borrow(), slot);
    const kept = protocol.tracedValue(fake, slot) orelse return error.EdgeDropped;
    defer kept.release();
    try testing.expect(protocol.sameValue(realm, child.borrow(), kept.borrow()));
}

test "a realm's own Window is still its realm's: its wrapper's death keeps it, its edges hang on the realm" {
    defer test_agent.close();
    const realm = try openRealm();
    const record = realm.getRealm() orelse return error.NoRealm;
    const window: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return error.NoWindow));
    try run(realm, "globalThis.child = { tag: 'window child' };");
    const child = try protocol.evaluateClassicScript(realm, .{ .utf8 = "child" }, "", null, Ignored.reporter);
    defer child.release();
    const slot: protocol.TracedSlot = .{ .name = "smallrt1-window-child" };
    protocol.traceValue(window, child.borrow(), slot);
    try run(realm, "globalThis.child = null;");
    collect();
    const kept = protocol.tracedValue(window, slot) orelse return error.EdgeDropped;
    defer kept.release();
    const tag = try protocol.getProperty(realm, kept.borrow(), "tag");
    defer tag.release();
    const text = try protocol.convertToDOMString(realm, tag.borrow(), testing.allocator);
    defer testing.allocator.free(text);
    try testing.expectEqualStrings("window child", text);
}
