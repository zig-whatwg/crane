//! A platform object's serialized record carries its layout version
//! (runtime.serialization_record.RecordVersion; lane blobsrc2, ruling
//! blobsrc2-4): an IndexedDB record outlives the build that wrote it, and lane
//! blobsrc1 (2026-11-26) changed Blob's and File's fields under the same
//! record format 1, so records stored before it no longer read back. This
//! build writes record format 3 and reads format 1 records in either of
//! their two Blob/File layouts.
//!
//! The fixtures are StructuredSerializeForStorage's bytes, printed by the
//! trees that wrote them (lane blobsrc2's scratch generator, run on the pool
//! 2026-11-29): `before_blobsrc1` at 417701aad (c2ebe05c1's first parent),
//! `blobsrc1` at 8dad3f606. V8's own header (ff 10) leads; each platform
//! object is V8's host-object tag (5c), then the record format, the
//! interface's name and the steps' fields.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const dom = @import("dom");
const Page = @import("urlpattern_realm.zig").Page;

const Fixtures = struct {
    blob_typed: []const u8,
    blob_untyped: []const u8,
    blob_empty: []const u8,
    file_untyped: []const u8,
    file_typed: []const u8,
    record: []const u8,
};

/// new Blob(['abc'], {type: 'text/plain'}), new Blob(['hello']), new Blob(),
/// new File(['xy'], 'n.txt', {lastModified: 42}),
/// new File(['data!'], 'd.bin', {type: 'a/b', lastModified: -5}),
/// ({b: new Blob(['abc'], {type: 'text/plain'}), f: new File([''], 'e', {lastModified: 7}), n: 1}).
const before_blobsrc1: Fixtures = .{
    .blob_typed = "ff105c0104426c6f621d0a00000000000000746578742f706c61696e030000000000000061626300",
    .blob_untyped = "ff105c0104426c6f62150000000000000000050000000000000068656c6c6f00",
    .blob_empty = "ff105c0104426c6f62100000000000000000000000000000000000",
    .file_untyped = "ff105c010446696c652700000000000000000200000000000000787905000000000000006e2e7478742a0000000000000000",
    .file_typed = "ff105c010446696c652d0300000000000000612f62050000000000000064617461210500000000000000642e62696efbffffffffffffff00",
    .record = "ff106f2201625c0104426c6f621d0a00000000000000746578742f706c61696e0300000000000000616263002201665c010446696c65210000000000000000000000000000000001000000000000006507000000000000000022016e49027b03",
};

const blobsrc1: Fixtures = .{
    .blob_typed = "ff105c0104426c6f6221000000000a00000000000000746578742f706c61696e030000000000000061626300",
    .blob_untyped = "ff105c0104426c6f6219000000000000000000000000050000000000000068656c6c6f00",
    .blob_empty = "ff105c0104426c6f6214000000000000000000000000000000000000000000",
    .file_untyped = "ff105c010446696c65330000000000000000000000000200000000000000787905000000000000006e2e7478742a00000000000000000000000000000000",
    .file_typed = "ff105c010446696c6539000000000300000000000000612f62050000000000000064617461210500000000000000642e62696efbffffffffffffff000000000000000000",
    .record = "ff106f2201625c0104426c6f6221000000000a00000000000000746578742f706c61696e0300000000000000616263002201665c010446696c652d0000000000000000000000000000000000000000010000000000000065070000000000000000000000000000000022016e49027b03",
};

fn decode(comptime hex: []const u8) [hex.len / 2]u8 {
    var out: [hex.len / 2]u8 = undefined;
    _ = std.fmt.hexToBytes(&out, hex) catch unreachable;
    return out;
}

/// The platform object `hex` deserializes to in `page`, OWNED.
fn deserialize(page: Page, comptime hex: []const u8) !engine.Owned {
    const bytes = comptime decode(hex);
    return engine.structuredDeserialize(page.realm, &bytes);
}

fn instanceOf(page: Page, value: runtime.JSValue) !*runtime.Instance {
    return engine.convertToPlatformObject(page.realm, value) orelse error.NotAPlatformObject;
}

fn expectBlob(instance: *runtime.Instance, interface: []const u8, mime_type: []const u8, bytes: []const u8) !void {
    try testing.expectEqualStrings(interface, instance.vtable.name);
    var got_type = try interfaces.Blob.get_type(instance);
    defer got_type.deinit(instance.ctx.allocator);
    try testing.expectEqualStrings(mime_type, got_type.asSlice());
    try testing.expectEqual(@as(u64, bytes.len), try interfaces.Blob.get_size(instance));
    const data = dom.blob_bytes.dataOf(instance) orelse return error.NoBlobData;
    try testing.expectEqualStrings(bytes, data.memoryBytes() orelse return error.NotInMemory);
}

fn expectFile(instance: *runtime.Instance, name: []const u8, last_modified: i64, relative_path: []const u8) !void {
    var got_name = try interfaces.File.get_name(instance);
    defer got_name.deinit(instance.ctx.allocator);
    try testing.expectEqualStrings(name, got_name.asSlice());
    try testing.expectEqual(last_modified, try interfaces.File.get_lastModified(instance));
    const got_relative = try interfaces.File.get_webkitRelativePath(instance);
    defer if (got_relative.len > 0) instance.ctx.allocator.free(got_relative);
    try testing.expectEqualStrings(relative_path, got_relative);
}

fn expectFixtures(page: Page, comptime fixtures: Fixtures) !void {
    {
        const value = try deserialize(page, fixtures.blob_typed);
        defer value.release();
        try expectBlob(try instanceOf(page, value.borrow()), "Blob", "text/plain", "abc");
    }
    {
        const value = try deserialize(page, fixtures.blob_untyped);
        defer value.release();
        try expectBlob(try instanceOf(page, value.borrow()), "Blob", "", "hello");
    }
    {
        const value = try deserialize(page, fixtures.blob_empty);
        defer value.release();
        try expectBlob(try instanceOf(page, value.borrow()), "Blob", "", "");
    }
    {
        const value = try deserialize(page, fixtures.file_untyped);
        defer value.release();
        const file = try instanceOf(page, value.borrow());
        try expectBlob(file, "File", "", "xy");
        try expectFile(file, "n.txt", 42, "");
    }
    {
        const value = try deserialize(page, fixtures.file_typed);
        defer value.release();
        const file = try instanceOf(page, value.borrow());
        try expectBlob(file, "File", "a/b", "data!");
        try expectFile(file, "d.bin", -5, "");
    }
    {
        const value = try deserialize(page, fixtures.record);
        defer value.release();
        const b = try engine.getProperty(page.realm, value.borrow(), "b");
        defer b.release();
        try expectBlob(try instanceOf(page, b.borrow()), "Blob", "text/plain", "abc");
        const f = try engine.getProperty(page.realm, value.borrow(), "f");
        defer f.release();
        const file = try instanceOf(page, f.borrow());
        try expectBlob(file, "File", "", "");
        try expectFile(file, "e", 7, "");
        const n = try engine.getProperty(page.realm, value.borrow(), "n");
        defer n.release();
        try testing.expectEqual(@as(f64, 1), try engine.convertToUnrestrictedDouble(page.realm, n.borrow()));
    }
}

test "records stored before lane blobsrc1 read back: Blob type and bytes, File name and lastModified" {
    const page = try Page.open();
    defer page.close();
    try expectFixtures(page, before_blobsrc1);
}

test "records stored by blobsrc1's layout read back, under the same record format 1" {
    const page = try Page.open();
    defer page.close();
    try expectFixtures(page, blobsrc1);
}

test "a format-1 record in neither layout is a DataCloneError" {
    const page = try Page.open();
    defer page.close();
    // A Blob record whose 8 field bytes are blobsrc1's attachment form
    // (format word 1, index 0): never stored, and no sidecar to read it from.
    const bytes = comptime decode("ff105c0104426c6f6208010000000000000000");
    try testing.expectError(error.DataCloneError, engine.structuredDeserialize(page.realm, &bytes));
}

test "this build writes record format 3, and its records - webkitRelativePath included - read back" {
    const page = try Page.open();
    defer page.close();
    const data = try dom.blob_bytes.BlobData.initWithType(page.realm.allocator, "leaf", "text/plain");
    errdefer data.deinit();
    const file = try dom.blob_bytes.createFileFromData(page.realm, data, "leaf.txt", 9, "dir/leaf.txt");
    const bytes = try engine.structuredSerializeForStorage(page.realm, .{ .instance = file }, testing.allocator);
    defer testing.allocator.free(bytes);
    // V8's host-object tag, the record format (3, a varint), the name.
    try testing.expect(std.mem.indexOf(u8, bytes, "\x5c\x03\x04File") != null);
    try testing.expect(std.mem.indexOf(u8, bytes, "\x5c\x01") == null);
    const value = try engine.structuredDeserialize(page.realm, bytes);
    defer value.release();
    const copy = try instanceOf(page, value.borrow());
    try expectBlob(copy, "File", "text/plain", "leaf");
    try expectFile(copy, "leaf.txt", 9, "dir/leaf.txt");
}
