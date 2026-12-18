//! Construction-only type restoration for HTML's "create an entry".
//! Shared storage is obtained through a real blob URL, never impl internals.
const std = @import("std");
const Browser = @import("browser").Browser;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const blob_bytes = @import("dom").blob_bytes;
const AgentThreadFailures = @import("agent_thread_failures.zig").AgentThreadFailures;

const Case = enum { fresh, shared, oom, clone };
const old_type = "text/plain;charset=gbk";
const exact_type = "text/plain;charset=GBK";

fn exercise(comptime case: Case) !void {
    if (!@hasDecl(blob_bytes, "setExactType")) return error.TestUnexpectedResult;
    if (case == .clone) {
        interfaces.process_hooks.startHooksForTest();
        runtime.initializeRuntime(std.testing.allocator);
        defer runtime.deinitializeRuntime();
        var context = try runtime.ContextData.init(std.testing.allocator, .{});
        defer context.deinit();
        const blob = try blob_bytes.createWithType(&context, "body", exact_type);
        // No engine realm: releaseIfUnwrapped deliberately leaves native
        // objects to their caller (Instance's contract).
        defer runtime.Instance.deinit(blob);
        var serialized = runtime.SerializationRecord.init(std.testing.allocator, false);
        defer serialized.deinit();
        try interfaces.Blob.serializationSteps(blob, &serialized);
        var reader: runtime.DeserializationRecord = .{ .bytes = serialized.bytes.items };
        const copy = try interfaces.Blob.serializable_steps.?.deserialize(&reader, &context);
        defer runtime.Instance.deinit(copy);
        var content_type = try interfaces.Blob.get_type(copy);
        defer content_type.deinit(std.testing.allocator);
        try std.testing.expectEqualStrings(exact_type, content_type.asSlice());
        try std.testing.expectEqualStrings("body", blob_bytes.dataOf(copy).?.memoryBytes().?);
        try std.testing.expectEqual(serialized.bytes.items.len, reader.position);
        return;
    }
    var memory: AgentThreadFailures = .init(std.testing.allocator, .{});
    const failing = &memory.failing;
    // The failures are injected through the allocator given to Browser.init:
    // the Browser's general memory is that allocator's (.host), not its heap's.
    const browser = try Browser.init(memory.allocator(), .{ .snapshot_path = "", .general_memory = .host });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const realm = browser.getRealm() orelse return error.NoRealm;

    if (case == .shared) {
        const held = try browser.evaluateScript(
            "globalThis.file = new File(['body'], 'name', {type: 'text/plain;charset=gbk'});" ++
                "globalThis.url = URL.createObjectURL(file); file",
        );
        defer held.release();
        const file = engine.convertToPlatformObject(realm, held.borrow()) orelse return error.NotAFile;
        try std.testing.expectError(error.InvalidState, blob_bytes.setExactType(file, exact_type));
        var content_type = try interfaces.Blob.get_type(file);
        defer content_type.deinit(realm.allocator);
        try std.testing.expectEqualStrings(old_type, content_type.asSlice());
        try std.testing.expectEqualStrings("body", blob_bytes.dataOf(file).?.memoryBytes().?);
        return;
    }

    // `new File(['body'], ...)`'s parts, converted as the binding converts
    // them (GitHub #505): one string part.
    const parts = [_]@import("dom").blob_parts.Part{.{ .usvstring = "body" }};
    // File is fresh and unwrapped: the production hook runs at this point,
    // before FormData traces or exposes it.
    const file = try interfaces.File.call_constructor(realm, &parts, "name", .passed(.{
        .base = .{ .type = runtime.DOMString.initInterned(old_type) },
        .lastModified = 123,
    }));
    const generation = runtime.SlabAllocator.generationOf(file);
    defer file.releaseIfUnwrapped(generation);
    const bytes = blob_bytes.dataOf(file).?.memoryBytes().?;
    if (case == .oom) {
        failing.fail_index = failing.alloc_index;
        const result = blob_bytes.setExactType(file, exact_type);
        failing.fail_index = std.math.maxInt(usize);
        try std.testing.expectError(error.OutOfMemory, result);
        try std.testing.expect(failing.has_induced_failure);
    } else {
        try blob_bytes.setExactType(file, exact_type);
    }
    var content_type = try interfaces.Blob.get_type(file);
    defer content_type.deinit(realm.allocator);
    try std.testing.expectEqualStrings(if (case == .oom) old_type else exact_type, content_type.asSlice());
    try std.testing.expectEqualStrings("body", blob_bytes.dataOf(file).?.memoryBytes().?);
    try std.testing.expectEqual(bytes.ptr, blob_bytes.dataOf(file).?.memoryBytes().?.ptr);
    try std.testing.expectEqual(@as(i64, 123), try interfaces.File.get_lastModified(file));
}

fn onThread(comptime case: Case) !void {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            exercise(case) catch |err| {
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}

test "a fresh File preserves an exact type without changing its bytes or date" {
    try onThread(.fresh);
}
test "exact type restoration refuses storage held by a blob URL" {
    try onThread(.shared);
}
test "allocation failure preserves a fresh File's original type and bytes" {
    try onThread(.oom);
}
test "Blob serialization steps round-trip an exact MIME type and bytes" {
    try onThread(.clone);
}
