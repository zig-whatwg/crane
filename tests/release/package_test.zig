//! tools/release/package.zig: the release asset is a gzip-compressed tar
//! with one top-level directory, its files' modes kept and its directories
//! in sorted order.

const std = @import("std");
const testing = std.testing;
const Io = std.Io;
const package = @import("release_package");
const Channel = @import("crane_channel").Channel;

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

/// What `zig build crane-release -Dchannel=<channel>` installs, in a fake
/// zig-out under `base`, and the checkout's two notices.
fn fakeBuild(io: Io, dir: Io.Dir, channel: Channel) !void {
    const name = channel.binaryName();
    var buffer: [256]u8 = undefined;
    try dir.createDirPath(io, try std.fmt.bufPrint(&buffer, "zig-out/bin/{s}.dSYM/Contents/Resources/DWARF", .{name}));
    try dir.writeFile(io, .{ .sub_path = try std.fmt.bufPrint(&buffer, "zig-out/bin/{s}.dSYM/Contents/Resources/DWARF/{s}", .{ name, name }), .data = "dwarf" });
    try dir.writeFile(io, .{ .sub_path = try std.fmt.bufPrint(&buffer, "zig-out/bin/{s}", .{name}), .data = "\x7fELF fake" });
    try dir.writeFile(io, .{ .sub_path = "zig-out/bin/whatwg_snapshot.bin", .data = "snapshot" });
    try dir.createDirPath(io, "zig-out/lib");
    try dir.writeFile(io, .{ .sub_path = "zig-out/lib/libcrane.a", .data = "!<arch>" });
    try dir.createDirPath(io, "zig-out/include");
    try dir.writeFile(io, .{ .sub_path = "zig-out/include/crane.h", .data = "/* */" });
    try dir.writeFile(io, .{ .sub_path = "LICENSE", .data = "MIT" });
    try dir.writeFile(io, .{ .sub_path = "THIRD_PARTY_NOTICES.md", .data = "notices" });
    try dir.writeFile(io, .{ .sub_path = "x.info", .data = "target=x" });
}

/// Every member name of the archive at `path`, without its top-level
/// directory.
fn members(a: std.mem.Allocator, io: Io, path: []const u8) ![]const []const u8 {
    var file = try Io.Dir.cwd().openFile(io, path, .{});
    defer file.close(io);
    var file_buffer: [4096]u8 = undefined;
    var file_reader = file.reader(io, &file_buffer);
    var window: [std.compress.flate.max_window_len]u8 = undefined;
    var gunzip: std.compress.flate.Decompress = .init(&file_reader.interface, .gzip, &window);
    var name_buffer: [std.fs.max_path_bytes]u8 = undefined;
    var link_buffer: [std.fs.max_path_bytes]u8 = undefined;
    var it: std.tar.Iterator = .init(&gunzip.reader, .{ .file_name_buffer = &name_buffer, .link_name_buffer = &link_buffer });
    var names: std.ArrayList([]const u8) = .empty;
    while (try it.next()) |entry| {
        const slash = std.mem.indexOfScalar(u8, entry.name, '/') orelse continue;
        try names.append(a, try a.dupe(u8, entry.name[slash + 1 ..]));
    }
    return names.items;
}

fn contains(names: []const []const u8, name: []const u8) bool {
    for (names) |n| if (std.mem.eql(u8, n, name)) return true;
    return false;
}

test "a nightly asset holds bin/crane-nightly and its dSYM, and no bin/crane: it never shadows a release on PATH" {
    const io = testing.io;
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    for ([_]Channel{ .nightly, .release }) |channel| {
        var tmp = testing.tmpDir(.{});
        defer tmp.cleanup();
        try fakeBuild(io, tmp.dir, channel);
        const base = try tmp.dir.realPathFileAlloc(io, ".", a);
        const entries = try package.craneEntries(a, channel, .{
            .zig_out = try std.fs.path.join(a, &.{ base, "zig-out" }),
            .repo = base,
            .info_path = try std.fs.path.join(a, &.{ base, "x.info" }),
            .debug_info_required = true,
        });
        const out = try std.fs.path.join(a, &.{ base, "asset.tar.gz" });
        _ = try package.write(testing.allocator, io, out, "crane-nightly-2026-12-03-macos-arm64", entries);
        const names = try members(a, io, out);
        const binary = try std.fmt.allocPrint(a, "bin/{s}", .{channel.binaryName()});
        const dsym = try std.fmt.allocPrint(a, "bin/{s}.dSYM/Contents/Resources/DWARF/{s}", .{ channel.binaryName(), channel.binaryName() });
        try testing.expect(contains(names, binary));
        try testing.expect(contains(names, dsym));
        for ([_][]const u8{ "bin/whatwg_snapshot.bin", "lib/libcrane.a", "include/crane.h", "LICENSE", "THIRD_PARTY_NOTICES.md", "BUILD_INFO.txt" }) |n| try testing.expect(contains(names, n));
        switch (channel) {
            .nightly => {
                try testing.expect(!contains(names, "bin/crane"));
                try testing.expect(!contains(names, "bin/crane.dSYM"));
            },
            .release => try testing.expect(!contains(names, "bin/crane-nightly")),
        }
    }
}

test "the debug information is optional only where the build makes none (Linux keeps DWARF in the binary)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const entries = try package.craneEntries(arena.allocator(), .nightly, .{ .zig_out = "/z", .repo = "/r", .info_path = "/i", .debug_info_required = false });
    var saw = false;
    for (entries) |e| if (std.mem.eql(u8, e.to, "bin/crane-nightly.dSYM")) {
        saw = true;
        try testing.expect(e.optional);
        try testing.expectEqualStrings("/z/bin/crane-nightly.dSYM", e.from);
    } else try testing.expect(!e.optional);
    try testing.expect(saw);
}
