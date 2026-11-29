//! file.BlobData.pieceAt (lane blobsrc2, finding 3b): what a chunked read of
//! a BlobData reads next - in-memory bytes, a range of a file part, a 0-byte
//! file part to probe, or the end - at most a chunk at a time, in the
//! order of the data's parts, past the parts already read to their end.
//! FileAPI "get stream" step 3.1 reads "a chunk from blob" and leaves the
//! chunk's size to the implementation.

const std = @import("std");
const testing = std.testing;
const file = @import("file");

const BlobData = file.BlobData;

const NoFile = struct {
    const ops: file.FileSourceOps = .{ .read = &read, .release = &release };
    fn read(_: *anyopaque, _: u64, _: u32, allocator: std.mem.Allocator) file.FileReadError![]u8 {
        return allocator.alloc(u8, 0);
    }
    fn release(_: *anyopaque) void {}
};

/// Read `data` through `pieceAt` as a chunked read does, recording each
/// piece as "b:<bytes>", "f:<offset>+<length>" or "p" (a probe), the file's
/// bytes standing in for what a read would give.
fn walk(data: *const BlobData, max_len: u32, out: *std.ArrayList(u8)) !void {
    var cursor: BlobData.Cursor = .{};
    var steps: usize = 0;
    while (steps < 64) : (steps += 1) {
        const piece = data.pieceAt(cursor, max_len, .snapshot);
        cursor = piece.at;
        switch (piece.what) {
            .end => return,
            .bytes => |bytes| {
                try out.print(testing.allocator, "b:{s};", .{bytes});
                cursor.offset += bytes.len;
            },
            .file => |range| {
                if (range.length == 0) {
                    try out.appendSlice(testing.allocator, "p;");
                    cursor = .{ .part = cursor.part + 1 };
                } else {
                    try out.print(testing.allocator, "f:{d}+{d};", .{ range.offset, range.length });
                    cursor.offset += range.length;
                }
            },
        }
    }
    return error.TooManyPieces;
}

test "an in-memory BlobData is read a chunk at a time, then ends; an empty one ends at once" {
    const data = try BlobData.init(testing.allocator, "abcdefgh", "");
    defer data.deinit();
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    try walk(data, 3, &out);
    try testing.expectEqualStrings("b:abc;b:def;b:gh;", out.items);

    const empty = try BlobData.init(testing.allocator, "", "");
    defer empty.deinit();
    try testing.expect(empty.pieceAt(.{}, 3, .snapshot).what == .end);
}

test "a composite BlobData's parts come in order: bytes, file ranges a chunk at a time, a 0-byte file part as a probe" {
    var ctx: u8 = 0;
    const backing = try file.FileBacking.init(testing.allocator, &ctx, &NoFile.ops, 10, 0);
    defer backing.release();
    const empty_backing = try file.FileBacking.init(testing.allocator, &ctx, &NoFile.ops, 0, 0);
    defer empty_backing.release();

    const head = try testing.allocator.dupe(u8, "head");
    const tail = try testing.allocator.dupe(u8, "tail");
    const parts = try testing.allocator.alloc(file.Part, 5);
    parts[0] = .{ .bytes = head };
    parts[1] = .{ .file = .{ .backing = backing.retain(), .offset = 2, .length = 7 } };
    parts[2] = .{ .file = .{ .backing = empty_backing.retain(), .offset = 0, .length = 0 } };
    parts[3] = .{ .bytes = "" };
    parts[4] = .{ .bytes = tail };
    const data = try BlobData.initParts(testing.allocator, parts, 4 + 7 + 0 + 4, "");
    defer data.deinit();

    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    try walk(data, 3, &out);
    try testing.expectEqualStrings("b:hea;b:d;f:2+3;f:5+3;f:8+1;p;b:tai;b:l;", out.items);
}

test "a piece's cursor skips the parts already read to their end" {
    var ctx: u8 = 0;
    const backing = try file.FileBacking.init(testing.allocator, &ctx, &NoFile.ops, 4, 0);
    defer backing.release();
    const parts = try testing.allocator.alloc(file.Part, 2);
    parts[0] = .{ .file = .{ .backing = backing.retain(), .offset = 0, .length = 4 } };
    parts[1] = .{ .bytes = try testing.allocator.dupe(u8, "xy") };
    const data = try BlobData.initParts(testing.allocator, parts, 6, "");
    defer data.deinit();
    // Past the file part's end: the bytes part, at its start.
    const piece = data.pieceAt(.{ .part = 0, .offset = 4 }, 16, .snapshot);
    try testing.expectEqual(@as(usize, 1), piece.at.part);
    try testing.expectEqual(@as(u64, 0), piece.at.offset);
    try testing.expectEqualStrings("xy", piece.what.bytes);
}

test "read as it now is (ReadMode.as_is), a part that is its whole file is open-ended; a slice stays bounded" {
    var ctx: u8 = 0;
    const backing = try file.FileBacking.init(testing.allocator, &ctx, &NoFile.ops, 4, 0);
    defer backing.release();
    const parts = try testing.allocator.alloc(file.Part, 2);
    parts[0] = .{ .file = .{ .backing = backing.retain(), .offset = 0, .length = 4 } };
    parts[1] = .{ .file = .{ .backing = backing.retain(), .offset = 1, .length = 2 } };
    const data = try BlobData.initParts(testing.allocator, parts, 6, "");
    defer data.deinit();

    // The whole file: read to its current end, past the 4 bytes it had -
    // a read that comes back short ends the part.
    const whole = data.pieceAt(.{ .part = 0, .offset = 4 }, 16, .as_is);
    try testing.expectEqual(@as(usize, 0), whole.at.part);
    try testing.expect(whole.what.file.open_ended);
    try testing.expectEqual(@as(u64, 4), whole.what.file.offset);
    try testing.expectEqual(@as(u32, 16), whole.what.file.length);
    // A slice of it: within the slice.
    const slice = data.pieceAt(.{ .part = 1, .offset = 0 }, 16, .as_is);
    try testing.expect(!slice.what.file.open_ended);
    try testing.expectEqual(@as(u64, 1), slice.what.file.offset);
    try testing.expectEqual(@as(u32, 2), slice.what.file.length);
    // Read with the snapshot, the whole file ends at its 4 bytes.
    try testing.expectEqual(@as(usize, 1), data.pieceAt(.{ .part = 0, .offset = 4 }, 16, .snapshot).at.part);
}

/// A source over `content` that counts its reads by kind: `read` (an
/// allocation of its own, which the caller copies) and `read_into` (straight
/// into the caller's buffer).
const Counted = struct {
    content: []const u8,
    reads: u32 = 0,
    reads_into: u32 = 0,

    const with_into: file.FileSourceOps = .{ .read = &read, .read_into = &readInto, .release = &release };
    const without_into: file.FileSourceOps = .{ .read = &read, .release = &release };

    fn read(ctx: *anyopaque, offset: u64, length: u32, allocator: std.mem.Allocator) file.FileReadError![]u8 {
        const self: *Counted = @ptrCast(@alignCast(ctx));
        self.reads += 1;
        const start: usize = @intCast(@min(offset, self.content.len));
        return allocator.dupe(u8, self.content[start..@min(start + length, self.content.len)]);
    }
    fn readInto(ctx: *anyopaque, offset: u64, dest: []u8, _: file.ReadMode) file.FileReadError!usize {
        const self: *Counted = @ptrCast(@alignCast(ctx));
        self.reads_into += 1;
        const start: usize = @intCast(@min(offset, self.content.len));
        const n = @min(dest.len, self.content.len - start);
        @memcpy(dest[0..n], self.content[start..][0..n]);
        return n;
    }
    fn release(_: *anyopaque) void {}
};

test "a file part is read straight into the caller's buffer when its source can (read_into), else read and copied" {
    // A source that reads into: FileBacking.readInto and materialize use it,
    // and never `read` (no allocation and copy of a chunk of its own).
    var with: Counted = .{ .content = "0123456789" };
    const into_backing = try file.FileBacking.init(testing.allocator, &with, &Counted.with_into, 10, 0);
    defer into_backing.release();
    var dest: [4]u8 = undefined;
    try testing.expectEqual(@as(usize, 4), try into_backing.readInto(3, &dest, .snapshot, testing.allocator));
    try testing.expectEqualStrings("3456", &dest);
    const parts = try testing.allocator.alloc(file.Part, 1);
    parts[0] = .{ .file = .{ .backing = into_backing.retain(), .offset = 2, .length = 6 } };
    const data = try BlobData.initParts(testing.allocator, parts, 6, "");
    defer data.deinit();
    const all = try data.materialize(testing.allocator);
    defer testing.allocator.free(all);
    try testing.expectEqualStrings("234567", all);
    try testing.expectEqual(@as(u32, 0), with.reads);
    try testing.expectEqual(@as(u32, 2), with.reads_into);

    // A source with `read` only: readInto reads and copies.
    var without: Counted = .{ .content = "abcdef" };
    const read_backing = try file.FileBacking.init(testing.allocator, &without, &Counted.without_into, 6, 0);
    defer read_backing.release();
    var short: [3]u8 = undefined;
    try testing.expectEqual(@as(usize, 3), try read_backing.readInto(1, &short, .snapshot, testing.allocator));
    try testing.expectEqualStrings("bcd", &short);
    try testing.expectEqual(@as(u32, 1), without.reads);
}
