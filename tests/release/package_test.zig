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
    try dir.writeFile(io, .{ .sub_path = "zig-out/lib/crane-link.txt", .data = "-lm\n" });
    try dir.writeFile(io, .{ .sub_path = try std.fmt.bufPrint(&buffer, "zig-out/bin/{s}.debug", .{name}), .data = "debug" });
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

/// The asset `asset` of a fake build in `dir`, written and listed.
fn assetMembers(a: std.mem.Allocator, io: Io, dir: Io.Dir, asset: package.Asset, channel: Channel, debug: package.Debug) ![]const []const u8 {
    const base = try dir.realPathFileAlloc(io, ".", a);
    const list = try package.assetEntries(a, asset, channel, .{
        .zig_out = try std.fs.path.join(a, &.{ base, "zig-out" }),
        .repo = base,
        .info_path = try std.fs.path.join(a, &.{ base, "x.info" }),
        .debug = debug,
    });
    const out = try std.fs.path.join(a, &.{ base, try std.fmt.allocPrint(a, "{t}.tar.gz", .{asset}) });
    _ = try package.write(testing.allocator, io, out, try package.topDirectory(a, asset, "nightly-2026-12-08", "macos-arm64"), list);
    return members(a, io, out);
}

test "the CLI asset holds the program, its snapshot, the notices and BUILD_INFO - no library, no debug information (queue 268)" {
    const io = testing.io;
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    for ([_]Channel{ .nightly, .release }) |channel| for ([_]package.Debug{ .dsym, .debuglink }) |debug| {
        var tmp = testing.tmpDir(.{});
        defer tmp.cleanup();
        try fakeBuild(io, tmp.dir, channel);
        const names = try assetMembers(a, io, tmp.dir, .cli, channel, debug);
        const binary = try std.fmt.allocPrint(a, "bin/{s}", .{channel.binaryName()});
        try testing.expect(contains(names, binary));
        for ([_][]const u8{ "bin/whatwg_snapshot.bin", "LICENSE", "THIRD_PARTY_NOTICES.md", "BUILD_INFO.txt" }) |n| try testing.expect(contains(names, n));
        for (names) |n| {
            try testing.expect(!std.mem.startsWith(u8, n, "lib/"));
            try testing.expect(!std.mem.startsWith(u8, n, "include/"));
            try testing.expect(std.mem.indexOf(u8, n, ".dSYM") == null);
            try testing.expect(!std.mem.endsWith(u8, n, ".debug"));
        }
        switch (channel) {
            .nightly => try testing.expect(!contains(names, "bin/crane")),
            .release => try testing.expect(!contains(names, "bin/crane-nightly")),
        }
    };
}

test "the symbols asset holds only the debug information, beside where the program unpacks (queue 268)" {
    const io = testing.io;
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try fakeBuild(io, tmp.dir, .nightly);
    const mac = try assetMembers(a, io, tmp.dir, .symbols, .nightly, .dsym);
    try testing.expect(contains(mac, "bin/crane-nightly.dSYM/Contents/Resources/DWARF/crane-nightly"));
    for (mac) |n| try testing.expect(std.mem.startsWith(u8, n, "bin/crane-nightly.dSYM"));
    const linux = try assetMembers(a, io, tmp.dir, .symbols, .nightly, .debuglink);
    try testing.expectEqual(@as(usize, 1), linux.len);
    try testing.expectEqualStrings("bin/crane-nightly.debug", linux[0]);
    // Its top-level directory is the program's, so it unpacks over it.
    try testing.expectEqualStrings(
        try package.topDirectory(a, .cli, "nightly-2026-12-08", "linux-x86_64"),
        try package.topDirectory(a, .symbols, "nightly-2026-12-08", "linux-x86_64"),
    );
    try testing.expectEqualStrings("crane-nightly-2026-12-08-linux-x86_64-symbols", try package.assetName(a, .symbols, "nightly-2026-12-08", "linux-x86_64"));
}

test "the library asset: the self-contained archive, its link line, the snapshot, the header and the notices (queue 268, #116)" {
    const io = testing.io;
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try fakeBuild(io, tmp.dir, .nightly);
    const names = try assetMembers(a, io, tmp.dir, .lib, .nightly, .dsym);
    for ([_][]const u8{ "lib/libcrane.a", "lib/crane-link.txt", "lib/whatwg_snapshot.bin", "include/crane.h", "LICENSE", "THIRD_PARTY_NOTICES.md", "BUILD_INFO.txt" }) |n| try testing.expect(contains(names, n));
    for (names) |n| try testing.expect(!std.mem.startsWith(u8, n, "bin/"));
    try testing.expectEqualStrings("libcrane-nightly-2026-12-08-linux-x86_64", try package.assetName(a, .lib, "nightly-2026-12-08", "linux-x86_64"));
    try testing.expectEqualStrings("libcrane-nightly-2026-12-08-linux-x86_64", try package.topDirectory(a, .lib, "nightly-2026-12-08", "linux-x86_64"));
}

test "a dry run keeps its assets apart from the nightly's: builds/dryrun/ and symbols/dryrun/, which the next dry run replaces (infra2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // The published nightly's: what symbols-upload and panic-sites read for
    // 90 days.
    const night = try package.localDirs(a, "/h/crane-release-assets", "nightly-2026-12-08", "libcrane-nightly-2026-12-08", false);
    try testing.expectEqualStrings("/h/crane-release-assets/builds/nightly-2026-12-08", night.cli);
    try testing.expectEqualStrings("/h/crane-release-assets/builds/libcrane-nightly-2026-12-08", night.lib);
    try testing.expectEqualStrings("/h/crane-release-assets/symbols/nightly-2026-12-08", night.symbols);
    try testing.expectEqual(@as(usize, 0), night.replaced.len);
    // A dry run of the same day: never one of those (3a's dry run on 12-07
    // replaced that night's builds/nightly-2026-12-07).
    const dry = try package.localDirs(a, "/h/crane-release-assets", "nightly-2026-12-08", "libcrane-nightly-2026-12-08", true);
    try testing.expectEqualStrings("/h/crane-release-assets/builds/dryrun/nightly-2026-12-08", dry.cli);
    try testing.expectEqualStrings("/h/crane-release-assets/builds/dryrun/libcrane-nightly-2026-12-08", dry.lib);
    try testing.expectEqualStrings("/h/crane-release-assets/symbols/dryrun/nightly-2026-12-08", dry.symbols);
    try testing.expectEqual(@as(usize, 2), dry.replaced.len);
    try testing.expectEqualStrings("/h/crane-release-assets/builds/dryrun", dry.replaced[0]);
    try testing.expectEqualStrings("/h/crane-release-assets/symbols/dryrun", dry.replaced[1]);
    for ([_][]const u8{ dry.cli, dry.lib, dry.symbols }) |d| {
        for ([_][]const u8{ night.cli, night.lib, night.symbols }) |n| try testing.expect(!std.mem.eql(u8, d, n) and !std.mem.startsWith(u8, d, n));
    }
}

// [ruling infra2-7] (C's first item): the nightly publishes no file that names
// a build host's home directory. The release flow builds under a neutral root
// (/opt/crane: targets.Root), so the 12-08 nightly's programs and debug files
// held none; a build from a home directory (an E2E build, 2026-12-08) put
// "/Users/<name>/..." into every symbolicated frame. The scan is the guard.

test "a build host's home path is found in a program's bytes: /home/<name>/... and /Users/<name>/..." {
    try testing.expectEqualStrings("/home/builder/crane/src/tools/crane.zig", package.homePath("\x7fELF\x00\x01/home/builder/crane/src/tools/crane.zig\x00more").?);
    try testing.expectEqualStrings("/Users/someone/crane-work/x/tools/crane.zig", package.homePath("abc\x00/Users/someone/crane-work/x/tools/crane.zig\x00").?);
    // The neutral root, and a bare prefix with no name after it, are not.
    try testing.expect(package.homePath("/opt/crane/src/tools/crane.zig\x00/opt/crane/zig-lib/std/start.zig\x00") == null);
    try testing.expect(package.homePath("x/home/\x00y/Users/\x00") == null);
}

test "a file is scanned in chunks, and a path across a chunk boundary is still found" {
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const gpa = testing.allocator;
    const clean = try gpa.alloc(u8, package.scan_chunk * 2 + 17);
    defer gpa.free(clean);
    @memset(clean, 'x');
    try tmp.dir.writeFile(io, .{ .sub_path = "clean", .data = clean });
    // The path starts 4 bytes before the first chunk's end.
    const dirty = try gpa.dupe(u8, clean);
    defer gpa.free(dirty);
    const path = "/home/builder/.cache/zig/p/x.c";
    @memcpy(dirty[package.scan_chunk - 4 ..][0..path.len], path);
    dirty[package.scan_chunk - 4 + path.len] = 0;
    try tmp.dir.writeFile(io, .{ .sub_path = "dirty", .data = dirty });

    const base = try tmp.dir.realPathFileAlloc(io, ".", gpa);
    defer gpa.free(base);
    const clean_path = try std.fs.path.join(gpa, &.{ base, "clean" });
    defer gpa.free(clean_path);
    const dirty_path = try std.fs.path.join(gpa, &.{ base, "dirty" });
    defer gpa.free(dirty_path);
    try testing.expect(try package.fileHomePath(gpa, io, clean_path) == null);
    const found = (try package.fileHomePath(gpa, io, dirty_path)) orelse return error.NotFound;
    defer gpa.free(found);
    try testing.expectEqualStrings(path, found);
}
