//! A snapshot made from another tree's tables is refused, naming the table
//! (lane snapstamp1, GitHub #105).
//!
//! A blob addresses more than its callbacks by position. Window's exposed
//! constructs are lazy data properties of the global's template whose data
//! is an index into interface_bindings.constructs; the templates attached to
//! the isolate snapshot are taken back by their AddData index; every
//! callback is an index into the external-reference table. The stamp
//! checked only the engine build and the callback COUNT, so a blob made
//! from a tree with one construct more - or with one interface registering
//! a callback more and another one less - was restored, and built the
//! wrong interface objects or called a neighbouring callback: on
//! 2026-12-03 a lane's blob in a pool mirror's zig-out ran main's tests
//! that way. Each test takes this build's own blob (test_snapshot) and
//! stamps it as the other tree's generator would have - the digests are
//! pure functions of the tables - then offers it to the engine.

const std = @import("std");
const test_process = @import("test_process.zig");
const v8 = @import("v8");
const loader = v8.snapshot_loader;
const interface_bindings = v8.interface_bindings;
const external_references = v8.external_references;

/// The snapshot this build generated (build.zig passes its path).
const snapshot_path = @import("test_snapshot").path;

/// This build's blob, stamped. OWNED by std.testing.allocator.
fn readSnapshot() ![]u8 {
    const io = std.testing.io;
    // Missing is a failure: the build made it for this test.
    const file = try std.Io.Dir.cwd().openFile(io, snapshot_path, .{});
    defer file.close(io);
    const size = (try file.stat(io)).size;
    const bytes = try std.testing.allocator.alloc(u8, size);
    errdefer std.testing.allocator.free(bytes);
    if (try file.readPositionalAll(io, bytes, 0) != size) return error.ShortRead;
    return bytes;
}

/// The identity this build's blob carries, as the generator stamped it.
fn identityOf(bytes: []const u8) !loader.Identity {
    const split = loader.splitStamp(bytes) orelse return error.NoStamp;
    try std.testing.expect(!split.old);
    return .{ .reference_count = split.reference_count, .build_id = split.build_id, .tables = split.tables };
}

/// `bytes` restamped as a blob of `identity`.
fn restamp(bytes: []u8, identity: loader.Identity) void {
    loader.writeStampOf(bytes[bytes.len - loader.stamp_len ..][0..loader.stamp_len], identity);
}

/// Why the engine would refuse `bytes`, in words (snapshot_loader.writeRefusal).
fn refusalOf(buffer: []u8, bytes: []const u8) ![]const u8 {
    const split = loader.splitStamp(bytes) orelse return error.NoStamp;
    var w: std.Io.Writer = .fixed(buffer);
    try loader.writeRefusal(&w, split, loader.identityHere(external_references.getExternalReferenceCount(), loader.build_id));
    return w.buffered();
}

/// The engine takes `bytes` as its snapshot, or refuses it.
fn offer(bytes: []const u8) !void {
    try test_process.startSnapshot(bytes);
    test_process.endSnapshot();
}

/// One construct more, first: every construct after it moves by one.
const extra_first = [_]interface_bindings.Construct{.{
    .name = "Snapstamp1Extra",
    .exposure = .initOne(.Window),
    .secure = false,
    .make = interface_bindings.constructs[0].make,
}} ++ interface_bindings.constructs;

test "this build's own blob carries this build's tables, and is taken" {
    const bytes = try readSnapshot();
    defer std.testing.allocator.free(bytes);
    try offer(bytes);
    // The generator and the loader compute the same digests: the
    // generator's stamp is this build's tables (the layout registered by
    // the engine's start, just now).
    const split = loader.splitStamp(bytes) orelse return error.NoStamp;
    try std.testing.expectEqual(loader.tablesHere(), split.tables);
    try std.testing.expectEqual(@as(u64, interface_bindings.constructs.len), split.tables.constructs_count);
    try std.testing.expectEqual(loader.Mismatch.none, loader.mismatch(split, external_references.getExternalReferenceCount(), loader.build_id));
}

test "a blob made from a constructs table with one entry more is refused, naming the constructs table" {
    const bytes = try readSnapshot();
    defer std.testing.allocator.free(bytes);
    var other = try identityOf(bytes);
    // What that tree's generator writes: the same callbacks (an alias adds
    // none), the same engine build, another constructs table.
    other.tables.constructs = comptime loader.constructsDigest(&extra_first);
    other.tables.constructs_count = extra_first.len;
    try std.testing.expect(other.tables.constructs != loader.constructs_digest);
    restamp(bytes, other);

    try std.testing.expectError(error.OperationFailed, offer(bytes));
    const split = loader.splitStamp(bytes) orelse return error.NoStamp;
    try std.testing.expectEqual(loader.Mismatch.other_constructs, loader.mismatch(split, external_references.getExternalReferenceCount(), loader.build_id));
    var buffer: [512]u8 = undefined;
    const why = try refusalOf(&buffer, bytes);
    try std.testing.expect(std.mem.indexOf(u8, why, "constructs table") != null);
    var counts: [64]u8 = undefined;
    try std.testing.expect(std.mem.indexOf(u8, why, try std.fmt.bufPrint(&counts, "{d} entries", .{extra_first.len})) != null);
    try std.testing.expect(std.mem.indexOf(u8, why, try std.fmt.bufPrint(&counts, "this build: {d} entries", .{interface_bindings.constructs.len})) != null);
}

test "a construct exposed in another set of globals changes the digest" {
    const moved = comptime blk: {
        var table = interface_bindings.constructs;
        table[0].exposure.toggle(.Window);
        break :blk table;
    };
    try std.testing.expect(comptime loader.constructsDigest(&moved) != loader.constructs_digest);
    const secure = comptime blk: {
        var table = interface_bindings.constructs;
        table[0].secure = !table[0].secure;
        break :blk table;
    };
    try std.testing.expect(comptime loader.constructsDigest(&secure) != loader.constructs_digest);
}

test "a blob whose snapshot templates are in another order is refused, naming them" {
    const bytes = try readSnapshot();
    defer std.testing.allocator.free(bytes);
    var other = try identityOf(bytes);
    // Its AddData index 0 is Window's template, where this build takes back
    // EventTarget's.
    other.tables.templates = comptime loader.templatesDigest(&[_][:0]const u8{ "Window", "EventTarget" });
    try std.testing.expect(other.tables.templates != loader.templates_digest);
    restamp(bytes, other);

    try std.testing.expectError(error.OperationFailed, offer(bytes));
    const split = loader.splitStamp(bytes) orelse return error.NoStamp;
    try std.testing.expectEqual(loader.Mismatch.other_templates, loader.mismatch(split, external_references.getExternalReferenceCount(), loader.build_id));
    var buffer: [512]u8 = undefined;
    try std.testing.expect(std.mem.indexOf(u8, try refusalOf(&buffer, bytes), "snapshot templates") != null);
}

/// The layout of a table two registrants fill with `first` and `second`
/// callbacks.
fn layoutOf(first: usize, second: usize) u64 {
    var registration: external_references.Registration = .{};
    registration.begin("A", .interface_constructor);
    registration.count += first;
    registration.begin("B", .interface_constructor);
    registration.count += second;
    return registration.layoutDigest();
}

test "the same number of callbacks in another layout has another layout digest" {
    // A registers one callback more and B one less: the same length, and
    // every callback of B's at another index.
    try std.testing.expectEqual(layoutOf(2, 1), layoutOf(2, 1));
    try std.testing.expect(layoutOf(2, 1) != layoutOf(1, 2));
}

test "a blob made against as many callbacks in another layout is refused, naming the layout" {
    const bytes = try readSnapshot();
    defer std.testing.allocator.free(bytes);
    var other = try identityOf(bytes);
    // The same count and engine build: only the layout differs, as when
    // one interface gains a callback that another loses.
    other.tables.references = layoutOf(1, 2);
    restamp(bytes, other);

    try std.testing.expectError(error.OperationFailed, offer(bytes));
    const split = loader.splitStamp(bytes) orelse return error.NoStamp;
    try std.testing.expectEqual(split.reference_count, external_references.getExternalReferenceCount());
    try std.testing.expectEqual(loader.Mismatch.other_reference_layout, loader.mismatch(split, external_references.getExternalReferenceCount(), loader.build_id));
    var buffer: [512]u8 = undefined;
    try std.testing.expect(std.mem.indexOf(u8, try refusalOf(&buffer, bytes), "another layout") != null);
}

test "a CRANESN2 stamp, which names the engine build but no table, is refused" {
    const id = "0123456789abcdef0123456789abcdef";
    var buffer: [4 + loader.build_id_len + 16]u8 = undefined;
    @memcpy(buffer[0..4], "blob");
    @memcpy(buffer[4..][0..loader.build_id_len], id);
    @memcpy(buffer[4 + loader.build_id_len ..][0..8], loader.v2_stamp_magic);
    std.mem.writeInt(u64, buffer[4 + loader.build_id_len + 8 ..][0..8], 11506, .little);
    const split = loader.splitStamp(&buffer) orelse return error.TestUnexpectedResult;
    try std.testing.expect(split.old);
    try std.testing.expectEqualStrings("blob", split.blob);
    try std.testing.expectEqualStrings(id, split.build_id);
    try std.testing.expectEqual(loader.Mismatch.old_stamp, loader.mismatch(split, 11506, id));
}
