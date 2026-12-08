//! A release asset: `crane-<tag>-<target>.tar.gz`, one top-level directory
//! of that name holding what the build installed - written here with std's
//! tar writer and gzip compressor, so the archive is the same from every
//! host (no BSD/GNU tar differences, no macOS extended attributes or
//! AppleDouble files). Its SHA256SUMS line is tools/window_common.zig's.
//! std only (and tools/crane_channel.zig, std only).

const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;
const Channel = @import("crane_channel").Channel;

/// Where a release build's files are: its zig-out, its checkout (LICENSE,
/// THIRD_PARTY_NOTICES.md) and its BUILD_INFO record.
pub const Layout = struct {
    zig_out: []const u8,
    repo: []const u8,
    info_path: []const u8,
    /// The separate debug information the build leaves beside the stripped
    /// binary: a macOS dSYM bundle, or a Linux .debug file the binary's
    /// .gnu_debuglink names (tools/release/strip.zig).
    debug: Debug,
};

pub const Debug = enum { dsym, debuglink };

// ============================================================================
// No build host's home in a published file ([ruling infra2-7], 2026-12-08)
// ============================================================================
//
// A program or debug file built from a home directory names it: DWARF's
// comp_dir and line-table directories, C's __FILE__ strings. Sentry then
// shows "/Users/<name>/..." in every symbolicated frame, and the public
// symbols asset carries it. The release flow builds under a neutral root
// (/opt/crane: targets.Root), so the 12-08 nightly held none; this scan is
// the guard that keeps it so (tools/release/main.zig buildTarget).

/// The prefixes of a home directory on the release hosts' systems.
const home_prefixes = [_][]const u8{ "/home/", "/Users/" };

/// How much of a file `fileHomePath` reads at a time. Each read after the
/// first starts with the previous one's last `scan_overlap` bytes, so a path
/// across the boundary is seen whole.
pub const scan_chunk: usize = 1 << 20;
const scan_overlap: usize = 4096;

/// A byte a home directory's name starts with.
fn nameByte(b: u8) bool {
    return std.ascii.isAlphanumeric(b) or b == '_' or b == '-' or b == '.';
}

/// A byte of a path as a file holds one: printable ASCII, not a space or a
/// quote (a NUL, a newline or a quote ends it).
fn pathByte(b: u8) bool {
    return b > ' ' and b < 0x7f and b != '"' and b != '\'';
}

/// The first build-host home path in `bytes` - "/home/<name>..." or
/// "/Users/<name>...", up to the first byte that cannot be part of a path -
/// or null. A bare "/home/" with no name after it is not one.
pub fn homePath(bytes: []const u8) ?[]const u8 {
    var first: ?usize = null;
    for (home_prefixes) |prefix| {
        var from: usize = 0;
        while (std.mem.indexOfPos(u8, bytes, from, prefix)) |at| {
            const name_at = at + prefix.len;
            if (name_at < bytes.len and nameByte(bytes[name_at])) {
                if (first == null or at < first.?) first = at;
                break;
            }
            from = at + 1;
        }
    }
    const start = first orelse return null;
    var end = start;
    while (end < bytes.len and pathByte(bytes[end])) end += 1;
    return bytes[start..end];
}

/// The first build-host home path in the file at `path` (`homePath`), read
/// `scan_chunk` bytes at a time - a debug file is hundreds of MB - as an
/// allocated copy, or null.
pub fn fileHomePath(gpa: Allocator, io: Io, path: []const u8) !?[]u8 {
    var file = try Io.Dir.cwd().openFile(io, path, .{});
    defer file.close(io);
    const buffer = try gpa.alloc(u8, scan_overlap + scan_chunk);
    defer gpa.free(buffer);
    var kept: usize = 0;
    var offset: u64 = 0;
    while (true) {
        const n = try file.readPositionalAll(io, buffer[kept..][0..scan_chunk], offset);
        offset += n;
        const window = buffer[0 .. kept + n];
        const last = n < scan_chunk;
        if (homePath(window)) |found| {
            // A path that runs to the window's end may go on in the next
            // read: it is taken whole from there (the overlap holds it).
            const end = (@intFromPtr(found.ptr) - @intFromPtr(window.ptr)) + found.len;
            if (last or end < window.len) return try gpa.dupe(u8, found);
        }
        if (last) return null;
        kept = @min(scan_overlap, window.len);
        std.mem.copyForwards(u8, buffer[0..kept], window[window.len - kept ..]);
    }
}

/// The three assets a target's nightly ships (queue 268, [ruling infra1-6]).
pub const Asset = enum {
    /// The CLI release's program: `crane-<tag>-<target>.tar.gz`.
    cli,
    /// Its debug information, as a separate asset of the CLI release:
    /// `crane-<tag>-<target>-symbols.tar.gz`, the same top-level directory
    /// so it unpacks beside the program.
    symbols,
    /// The C ABI library, its own release: `libcrane-<tag>-<target>.tar.gz`.
    lib,
};

/// What each asset holds, for `channel` - the binary under the channel's
/// own name (bin/crane-nightly for a nightly, never bin/crane, so a nightly
/// linked onto PATH never shadows a release - tools/crane_channel.zig).
pub fn assetEntries(a: Allocator, asset: Asset, channel: Channel, layout: Layout) Allocator.Error![]const Entry {
    const name = channel.binaryName();
    const bin = try std.fs.path.join(a, &.{ layout.zig_out, "bin" });
    const lib = try std.fs.path.join(a, &.{ layout.zig_out, "lib" });
    const notices = [_]Entry{
        .{ .from = try std.fs.path.join(a, &.{ layout.repo, "LICENSE" }), .to = "LICENSE" },
        .{ .from = try std.fs.path.join(a, &.{ layout.repo, "THIRD_PARTY_NOTICES.md" }), .to = "THIRD_PARTY_NOTICES.md" },
        .{ .from = layout.info_path, .to = "BUILD_INFO.txt" },
    };
    var list: std.ArrayList(Entry) = .empty;
    switch (asset) {
        .cli => {
            try list.append(a, .{ .from = try std.fs.path.join(a, &.{ bin, name }), .to = try std.fmt.allocPrint(a, "bin/{s}", .{name}) });
            try list.append(a, .{ .from = try std.fs.path.join(a, &.{ bin, "whatwg_snapshot.bin" }), .to = "bin/whatwg_snapshot.bin" });
            try list.appendSlice(a, &notices);
        },
        .symbols => {
            const file = switch (layout.debug) {
                .dsym => try std.fmt.allocPrint(a, "{s}.dSYM", .{name}),
                .debuglink => try std.fmt.allocPrint(a, "{s}.debug", .{name}),
            };
            try list.append(a, .{ .from = try std.fs.path.join(a, &.{ bin, file }), .to = try std.fmt.allocPrint(a, "bin/{s}", .{file}) });
        },
        .lib => {
            // The engine's startup snapshot ships beside the library: an
            // embedder passes its path (include/crane.h, snapshot_path).
            try list.append(a, .{ .from = try std.fs.path.join(a, &.{ lib, "libcrane.a" }), .to = "lib/libcrane.a" });
            try list.append(a, .{ .from = try std.fs.path.join(a, &.{ lib, "crane-link.txt" }), .to = "lib/crane-link.txt" });
            try list.append(a, .{ .from = try std.fs.path.join(a, &.{ bin, "whatwg_snapshot.bin" }), .to = "lib/whatwg_snapshot.bin" });
            try list.append(a, .{ .from = try std.fs.path.join(a, &.{ layout.zig_out, "include", "crane.h" }), .to = "include/crane.h" });
            try list.appendSlice(a, &notices);
        },
    }
    return list.items;
}

/// The asset's file and top-level directory name: `crane-<tag>-<target>`,
/// `crane-<tag>-<target>-symbols` (whose top-level directory is the CLI's)
/// or `libcrane-<tag>-<target>`.
pub fn assetName(a: Allocator, asset: Asset, tag: []const u8, target: []const u8) Allocator.Error![]const u8 {
    return switch (asset) {
        .cli => std.fmt.allocPrint(a, "crane-{s}-{s}", .{ tag, target }),
        .symbols => std.fmt.allocPrint(a, "crane-{s}-{s}-symbols", .{ tag, target }),
        .lib => std.fmt.allocPrint(a, "libcrane-{s}-{s}", .{ tag, target }),
    };
}

/// Where a nightly run keeps its assets on the release host (under
/// ~/crane-release-assets): a published nightly's in builds/<tag>,
/// builds/<lib tag> and symbols/<tag> - what `symbols-upload` and
/// `panic-sites` read for 90 days, what retention prunes; a dry run's under
/// builds/dryrun/ and symbols/dryrun/, which each dry run empties first
/// (`replaced`) and no prune reads. A dry run is dated like the nightly of
/// its day: 3a's dry run on 12-07 moved its staging dir over
/// builds/nightly-2026-12-07 and archived its debug files into
/// symbols/nightly-2026-12-07, replacing that night's local copy.
pub const LocalDirs = struct {
    cli: []const u8,
    lib: []const u8,
    symbols: []const u8,
    /// A dry run's: the previous dry run's directories, emptied first.
    replaced: []const []const u8 = &.{},
};

pub fn localDirs(a: Allocator, assets: []const u8, tag: []const u8, lib_tag: []const u8, dry_run: bool) Allocator.Error!LocalDirs {
    if (!dry_run) return .{
        .cli = try std.fs.path.join(a, &.{ assets, "builds", tag }),
        .lib = try std.fs.path.join(a, &.{ assets, "builds", lib_tag }),
        .symbols = try std.fs.path.join(a, &.{ assets, "symbols", tag }),
    };
    const builds = try std.fs.path.join(a, &.{ assets, "builds", "dryrun" });
    const symbols = try std.fs.path.join(a, &.{ assets, "symbols", "dryrun" });
    return .{
        .cli = try std.fs.path.join(a, &.{ builds, tag }),
        .lib = try std.fs.path.join(a, &.{ builds, lib_tag }),
        .symbols = try std.fs.path.join(a, &.{ symbols, tag }),
        .replaced = try a.dupe([]const u8, &.{ builds, symbols }),
    };
}

/// The top-level directory inside an asset: the symbols asset unpacks into
/// the CLI's directory, beside the program.
pub fn topDirectory(a: Allocator, asset: Asset, tag: []const u8, target: []const u8) Allocator.Error![]const u8 {
    return assetName(a, if (asset == .symbols) .cli else asset, tag, target);
}

/// One file or directory of the package: `from`, a path on disk (a
/// directory is added with everything under it), stored as `to` under the
/// package's top-level directory. `optional`: skipped when absent.
pub const Entry = struct {
    from: []const u8,
    to: []const u8,
    optional: bool = false,
};

/// Every member's mtime: zero, so the same files make the same archive.
const mtime: u64 = 0;

/// Write `entries` as `<root>/<entry.to>` into a gzip-compressed tar at
/// `out_path`, file modes kept (an executable stays one). Answers the
/// number of files written.
pub fn write(gpa: Allocator, io: Io, out_path: []const u8, root: []const u8, entries: []const Entry) !usize {
    var file = try Io.Dir.cwd().createFile(io, out_path, .{ .truncate = true });
    defer file.close(io);
    var file_buffer: [64 * 1024]u8 = undefined;
    var file_writer = file.writerStreaming(io, &file_buffer);

    const window = try gpa.alloc(u8, std.compress.flate.max_window_len);
    defer gpa.free(window);
    const compress = try gpa.create(std.compress.flate.Compress);
    defer gpa.destroy(compress);
    compress.* = try .init(&file_writer.interface, window, .gzip, .default);

    var tar: std.tar.Writer = .{ .underlying_writer = &compress.writer };
    try tar.setRoot(root);
    var files: usize = 0;
    for (entries) |entry| {
        const stat = Io.Dir.cwd().statFile(io, entry.from, .{}) catch |err| switch (err) {
            error.FileNotFound => if (entry.optional) continue else return err,
            else => return err,
        };
        if (stat.kind == .directory) {
            files += try addTree(gpa, io, &tar, entry.from, entry.to);
        } else {
            try addFile(io, &tar, entry.from, entry.to, stat);
            files += 1;
        }
    }
    try tar.finishPedantically();
    try compress.finish();
    try file_writer.interface.flush();
    return files;
}

fn modeOf(stat: Io.File.Stat) u32 {
    // Executable for anyone if the owner may execute it (the build's
    // artifacts), else read-write for the owner, readable for all.
    const executable = (@as(u32, @intCast(stat.permissions.toMode())) & 0o100) != 0;
    return if (executable) 0o755 else 0o644;
}

fn addFile(io: Io, tar: *std.tar.Writer, from: []const u8, to: []const u8, stat: Io.File.Stat) !void {
    var file = try Io.Dir.cwd().openFile(io, from, .{});
    defer file.close(io);
    var buffer: [64 * 1024]u8 = undefined;
    var reader = file.reader(io, &buffer);
    try tar.writeFileStream(to, stat.size, &reader.interface, .{ .mode = modeOf(stat), .mtime = mtime });
}

/// `from`'s tree, sorted by path (the archive does not depend on the order
/// the file system lists a directory in).
fn addTree(gpa: Allocator, io: Io, tar: *std.tar.Writer, from: []const u8, to: []const u8) !usize {
    var dir = try Io.Dir.cwd().openDir(io, from, .{ .iterate = true });
    defer dir.close(io);
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();
    var paths: std.ArrayList([]const u8) = .empty;
    var walker = try dir.walk(arena.allocator());
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file and entry.kind != .directory) continue;
        try paths.append(arena.allocator(), try std.fmt.allocPrint(arena.allocator(), "{s}{s}", .{ entry.path, if (entry.kind == .directory) "/" else "" }));
    }
    std.mem.sort([]const u8, paths.items, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.order(u8, a, b) == .lt;
        }
    }.lessThan);
    try tar.writeDir(to, .{ .mode = 0o755, .mtime = mtime });
    var files: usize = 0;
    for (paths.items) |path| {
        if (std.mem.endsWith(u8, path, "/")) {
            try tar.writeDir(try std.fmt.allocPrint(arena.allocator(), "{s}/{s}", .{ to, path[0 .. path.len - 1] }), .{ .mode = 0o755, .mtime = mtime });
            continue;
        }
        const source = try std.fs.path.join(arena.allocator(), &.{ from, path });
        const stat = try Io.Dir.cwd().statFile(io, source, .{});
        try addFile(io, tar, source, try std.fmt.allocPrint(arena.allocator(), "{s}/{s}", .{ to, path }), stat);
        files += 1;
    }
    return files;
}
