//! tools/release/package.zig: the release asset is a gzip-compressed tar
//! with one top-level directory, its files' modes kept and its directories
//! in sorted order.

const std = @import("std");
const testing = std.testing;
const Io = std.Io;
const package = @import("release_package");

test "a package round-trips through std's gzip and tar readers, modes and tree intact" {
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const gpa = testing.allocator;

    try tmp.dir.createDirPath(io, "in/bin/crane.dSYM/Contents/Resources/DWARF");
    try tmp.dir.writeFile(io, .{ .sub_path = "in/bin/crane", .data = "\x7fELF fake crane" });
    {
        var f = try tmp.dir.openFile(io, "in/bin/crane", .{});
        defer f.close(io);
        try f.setPermissions(io, .fromMode(0o755));
    }
    try tmp.dir.writeFile(io, .{ .sub_path = "in/bin/crane.dSYM/Contents/Resources/DWARF/crane", .data = "dwarf" });
    try tmp.dir.writeFile(io, .{ .sub_path = "in/bin/crane.dSYM/Contents/Info.plist", .data = "<plist/>" });
    try tmp.dir.writeFile(io, .{ .sub_path = "in/LICENSE", .data = "MIT" });

    const base = try tmp.dir.realPathFileAlloc(io, ".", gpa);
    defer gpa.free(base);
    const p = struct {
        fn join(a: std.mem.Allocator, dir: []const u8, rel: []const u8) ![]u8 {
            return std.fs.path.join(a, &.{ dir, rel });
        }
    };
    const crane = try p.join(gpa, base, "in/bin/crane");
    defer gpa.free(crane);
    const dsym = try p.join(gpa, base, "in/bin/crane.dSYM");
    defer gpa.free(dsym);
    const license = try p.join(gpa, base, "in/LICENSE");
    defer gpa.free(license);
    const absent = try p.join(gpa, base, "in/bin/whatwg_snapshot.bin");
    defer gpa.free(absent);
    const out = try p.join(gpa, base, "crane-nightly-2026-11-28-macos-arm64.tar.gz");
    defer gpa.free(out);

    const files = try package.write(gpa, io, out, "crane-nightly-2026-11-28-macos-arm64", &.{
        .{ .from = crane, .to = "bin/crane" },
        .{ .from = absent, .to = "bin/whatwg_snapshot.bin", .optional = true },
        .{ .from = dsym, .to = "bin/crane.dSYM" },
        .{ .from = license, .to = "LICENSE" },
    });
    try testing.expectEqual(@as(usize, 4), files);

    var file = try Io.Dir.cwd().openFile(io, out, .{});
    defer file.close(io);
    var file_buffer: [4096]u8 = undefined;
    var file_reader = file.reader(io, &file_buffer);
    var window: [std.compress.flate.max_window_len]u8 = undefined;
    var gunzip: std.compress.flate.Decompress = .init(&file_reader.interface, .gzip, &window);
    var name_buffer: [std.fs.max_path_bytes]u8 = undefined;
    var link_buffer: [std.fs.max_path_bytes]u8 = undefined;
    var it: std.tar.Iterator = .init(&gunzip.reader, .{ .file_name_buffer = &name_buffer, .link_name_buffer = &link_buffer });

    const Want = struct { name: []const u8, kind: std.tar.FileKind, mode: u32 };
    const want = [_]Want{
        .{ .name = "crane-nightly-2026-11-28-macos-arm64", .kind = .directory, .mode = 0 },
        .{ .name = "crane-nightly-2026-11-28-macos-arm64/bin/crane", .kind = .file, .mode = 0o755 },
        .{ .name = "crane-nightly-2026-11-28-macos-arm64/bin/crane.dSYM", .kind = .directory, .mode = 0o755 },
        .{ .name = "crane-nightly-2026-11-28-macos-arm64/bin/crane.dSYM/Contents", .kind = .directory, .mode = 0o755 },
        .{ .name = "crane-nightly-2026-11-28-macos-arm64/bin/crane.dSYM/Contents/Info.plist", .kind = .file, .mode = 0o644 },
        .{ .name = "crane-nightly-2026-11-28-macos-arm64/bin/crane.dSYM/Contents/Resources", .kind = .directory, .mode = 0o755 },
        .{ .name = "crane-nightly-2026-11-28-macos-arm64/bin/crane.dSYM/Contents/Resources/DWARF", .kind = .directory, .mode = 0o755 },
        .{ .name = "crane-nightly-2026-11-28-macos-arm64/bin/crane.dSYM/Contents/Resources/DWARF/crane", .kind = .file, .mode = 0o644 },
        .{ .name = "crane-nightly-2026-11-28-macos-arm64/LICENSE", .kind = .file, .mode = 0o644 },
    };
    for (want) |w| {
        const entry = (try it.next()) orelse return error.ArchiveEndedEarly;
        try testing.expectEqualStrings(w.name, entry.name);
        try testing.expectEqual(w.kind, entry.kind);
        if (w.mode != 0) try testing.expectEqual(w.mode, entry.mode & 0o777);
        if (std.mem.endsWith(u8, w.name, "bin/crane")) {
            var content: [64]u8 = undefined;
            var content_writer: Io.Writer = .fixed(&content);
            try it.streamRemaining(entry, &content_writer);
            try testing.expectEqualStrings("\x7fELF fake crane", content_writer.buffered());
        }
    }
    try testing.expectEqual(@as(?std.tar.Iterator.File, null), try it.next());
}

test "a required entry that is missing fails the package" {
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const gpa = testing.allocator;
    const base = try tmp.dir.realPathFileAlloc(io, ".", gpa);
    defer gpa.free(base);
    const missing = try std.fs.path.join(gpa, &.{ base, "missing" });
    defer gpa.free(missing);
    const out = try std.fs.path.join(gpa, &.{ base, "x.tar.gz" });
    defer gpa.free(out);
    try testing.expectError(error.FileNotFound, package.write(gpa, io, out, "x", &.{.{ .from = missing, .to = "bin/crane" }}));
}
