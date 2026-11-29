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
        const piece = data.pieceAt(cursor, max_len);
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
    try testing.expect(empty.pieceAt(.{}, 3).what == .end);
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
    const piece = data.pieceAt(.{ .part = 0, .offset = 4 }, 16);
    try testing.expectEqual(@as(usize, 1), piece.at.part);
    try testing.expectEqual(@as(u64, 0), piece.at.offset);
    try testing.expectEqualStrings("xy", piece.what.bytes);
}
