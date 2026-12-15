//! HTML StructuredSerializeWithTransfer (2.7.8): the transfer list is
//! validated in two places. Step 2 refuses what is no transferable, a
//! SharedArrayBuffer and an object listed twice - before anything else.
//! Steps 5.1 and 5.2 refuse a detached ArrayBuffer or platform object - AFTER
//! step 3's StructuredSerializeInternal, because "transferable is not
//! transferred yet as transferring has side effects and
//! StructuredSerializeInternal needs to be able to throw first". So a getter's
//! exception surfaces before a detached transferable's DataCloneError, and a
//! buffer that script detaches during the serialization is refused.
//!
//! html/infrastructure/safe-passing-of-structured-data/
//! transfer-errors.window.html, which Chrome 157, Firefox 160 and Safari 27.2
//! pass in full on wpt.fyi 2358bd4835: "Serialize should throw before a
//! detached {ArrayBuffer, MessagePort, ImageBitmap, OffscreenCanvas} is found"
//! and "Cannot transfer ArrayBuffer detached while the message was
//! serialized". Before, the V8 adapter refused detached transferables at step
//! 2 (and an ArrayBuffer's duplicate check compared backing-store pointers,
//! which every detached or zero-length buffer shares as null).
//!
//! The file shares tests/v8's process: it starts the engine as any file may
//! (initializeEngine is idempotent), makes its own agent, and leaves no
//! isolate entered that it entered.

const std = @import("std");
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const protocol = @import("engine");
const interfaces = @import("interfaces");

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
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

const Window = struct {
    agent: *protocol.Agent,
    realm: runtime.Context,

    fn open() !Window {
        test_process.start();
        interfaces.process_hooks.startHooksForTest();
        const no_hooks: protocol.HostHooks = .{};
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .allocator = std.heap.c_allocator });
        errdefer protocol.destroyAgent(agent);
        const realm = try protocol.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .create_global_object = WindowHost.createGlobalObject,
        });
        return .{ .agent = agent, .realm = realm };
    }

    fn close(self: Window) void {
        protocol.destroyWindowRealm(self.realm, .global_detached);
        protocol.destroyAgent(self.agent);
    }

    fn expect(self: Window, source: []const u8, expected: []const u8) !void {
        var reports: Reports = .{};
        const got = try protocol.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "", null, std.testing.allocator, reports.reporter());
        defer std.testing.allocator.free(got);
        try std.testing.expectEqual(@as(usize, 0), reports.count);
        try std.testing.expectEqualStrings(expected, got);
    }
};

test "transfer order: a getter's exception comes before a detached ArrayBuffer's DataCloneError" {
    const window = try Window.open();
    defer window.close();
    try window.expect(
        \\(() => {
        \\  const ab = new ArrayBuffer(1);
        \\  structuredClone(ab, { transfer: [ab] });
        \\  const custom = new Error("getter");
        \\  try { structuredClone({ get whatever() { throw custom; } }, { transfer: [ab] }); return "cloned"; }
        \\  catch (e) { return [e === custom, ab.detached].join(); }
        \\})()
    , "true,true");
}

test "transfer order: a getter's exception comes before a detached MessagePort's DataCloneError" {
    const window = try Window.open();
    defer window.close();
    try window.expect(
        \\(() => {
        \\  const port = new MessageChannel().port1;
        \\  structuredClone(null, { transfer: [port] });
        \\  const custom = new Error("getter");
        \\  try { structuredClone({ get whatever() { throw custom; } }, { transfer: [port] }); return "cloned"; }
        \\  catch (e) { return String(e === custom); }
        \\})()
    , "true");
}

test "transfer order: an ArrayBuffer detached during the serialization is a DataCloneError" {
    const window = try Window.open();
    defer window.close();
    try window.expect(
        \\(() => {
        \\  const ab = new ArrayBuffer(4);
        \\  let seen = false;
        \\  const message = { get a() { structuredClone(ab, { transfer: [ab] }); seen = true; } };
        \\  try { structuredClone(message, { transfer: [ab] }); return "cloned"; }
        \\  catch (e) { return [e instanceof DOMException && e.name === "DataCloneError", seen].join(); }
        \\})()
    , "true,true");
}

test "transfer order: a detached ArrayBuffer with no exception before it is still a DataCloneError, and the others stay attached" {
    const window = try Window.open();
    defer window.close();
    try window.expect(
        \\(() => {
        \\  const gone = new ArrayBuffer(1);
        \\  structuredClone(gone, { transfer: [gone] });
        \\  const kept = new ArrayBuffer(8);
        \\  try { structuredClone(null, { transfer: [kept, gone] }); return "cloned"; }
        \\  catch (e) { return [e.name, kept.detached, kept.byteLength].join(); }
        \\})()
    , "DataCloneError,false,8");
}

test "transfer order: the same ArrayBuffer twice is refused before the serialization" {
    const window = try Window.open();
    defer window.close();
    try window.expect(
        \\(() => {
        \\  const ab = new ArrayBuffer(2);
        \\  let read = false;
        \\  try { structuredClone({ get a() { read = true; } }, { transfer: [ab, ab] }); return "cloned"; }
        \\  catch (e) { return [e.name, read, ab.detached].join(); }
        \\})()
    , "DataCloneError,false,false");
}

test "transfer order: two different zero-length ArrayBuffers are not one buffer listed twice" {
    const window = try Window.open();
    defer window.close();
    try window.expect(
        \\(() => {
        \\  const a = new ArrayBuffer(0), b = new ArrayBuffer(0);
        \\  const [x, y] = structuredClone([a, b], { transfer: [a, b] });
        \\  return [x.byteLength, y.byteLength, x !== y, a.detached, b.detached].join();
        \\})()
    , "0,0,true,true,true");
}

test "transfer order: a transferred buffer carries the bytes it holds after the serialization" {
    const window = try Window.open();
    defer window.close();
    try window.expect(
        \\(() => {
        \\  const ab = new ArrayBuffer(1);
        \\  const message = { get a() { new Uint8Array(ab)[0] = 7; return 1; }, b: ab };
        \\  const copy = structuredClone(message, { transfer: [ab] });
        \\  return [copy.a, new Uint8Array(copy.b)[0], ab.detached].join();
        \\})()
    , "1,7,true");
}
