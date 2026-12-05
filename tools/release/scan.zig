//! What no file a release ships may hold: the build machine's paths (the
//! user, 2026-12-01: "I don't want the nightly or any build release notes
//! to identify which machine built what, that could be an attack vector";
//! 2026-12-02, of the builder paths in the binaries: "strip them").
//!
//! A compiler records the directories it compiled in: DWARF's
//! DW_AT_comp_dir and line-table directories, a C `__FILE__` inlined from a
//! header, a C++ lambda's type name ("lambda at <path>:<line>"), a Mach-O
//! debug map's object paths. Built under the builder's home, every one of
//! them names the builder's account, toolchain, caches and the pool's
//! mirrors. `forbidden` lists those strings for one builder, and `scanBytes`
//! / `scanTarball` find them in a file or in every member of a release
//! asset, each finding with the string it was found in - a count is quoted
//! with a line it matched (docs/lessons/workflow-a-count-is-a-claim-about-
//! its-pattern-print-a-matching-line-before-quoting-it.md). std only.

const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;

/// Directory names of the build machine's own layout, whatever its home:
/// the pool's mirrors (crane-work/<mirror>) and their caches
/// (crane-caches/<mirror>), the release host's assets and caches
/// (crane-release-assets/), its nightly checkout (crane-nightly/), the
/// pinned toolchain (crane-toolchains/) and Zig's global cache in a home
/// (.cache/zig, .cache/zig-017). Host names are not listed: "server1"
/// matches inside V8's symbols ("...Observer1...").
///
/// Each is a path component - "/" before it - so that a name a build
/// machine's directory shares with a shipped string is not taken for a
/// path: the crash reporter's client string is "crane-nightly/<version>"
/// (tools/crane.zig: `.client = build_info.name ++ "/" ++
/// build_info.version`, sent as tools/crash_report.zig's sentry_client), and
/// the nightly of 2026-12-05 failed every asset on it (queue 242). A
/// compiler records absolute directories (DW_AT_comp_dir, __FILE__, a debug
/// map's objects), and a builder path under the home is found by the home
/// itself.
pub const layout_names = [_][]const u8{
    "/crane-work/",
    "/crane-caches/",
    "/crane-release-assets/",
    "/crane-nightly/",
    "/crane-toolchains/",
    "/.cache/zig",
};

/// A user name shorter than this is not searched for on its own: a two- or
/// three-letter name matches inside ordinary symbols and text. The home
/// directory that holds it still is.
pub const min_user_name_len = 4;

/// The strings no shipped file may contain, for a builder whose home
/// directory is `home` and whose user name is `user` (null: the home's last
/// component): the home, the user name, and `layout_names`. Allocated in
/// `arena`.
pub fn forbidden(arena: Allocator, home: []const u8, user: ?[]const u8) Allocator.Error![]const []const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    const trimmed_home = std.mem.trimEnd(u8, home, "/");
    if (trimmed_home.len > 1) try list.append(arena, try arena.dupe(u8, trimmed_home));
    const name = user orelse std.fs.path.basename(trimmed_home);
    if (name.len >= min_user_name_len) try list.append(arena, try arena.dupe(u8, name));
    for (layout_names) |n| try list.append(arena, n);
    return list.toOwnedSlice(arena);
}

/// One forbidden string in one file: how often it occurs, and the printable
/// string around its first occurrence.
pub const Finding = struct {
    member: []const u8,
    pattern: []const u8,
    count: usize,
    context: []const u8,
};

/// The printable run of bytes around `bytes[at..][0..len]`: extended left and
/// right to the nearest unprintable byte (a NUL ends a C string), at most
/// `max_side` bytes each way.
pub fn contextAround(bytes: []const u8, at: usize, len: usize) []const u8 {
    const max_side = 160;
    var start = at;
    while (start > 0 and at - start < max_side and printable(bytes[start - 1])) start -= 1;
    var end = at + len;
    while (end < bytes.len and end - (at + len) < max_side and printable(bytes[end])) end += 1;
    return bytes[start..end];
}

fn printable(byte: u8) bool {
    return byte >= 0x20 and byte < 0x7f;
}

/// Every pattern of `patterns` found in `bytes`, appended to `findings` as
/// one Finding per pattern (member and context copied into `arena`).
pub fn scanBytes(arena: Allocator, member: []const u8, bytes: []const u8, patterns: []const []const u8, findings: *std.ArrayList(Finding)) Allocator.Error!void {
    for (patterns) |pattern| {
        var count: usize = 0;
        var first: ?usize = null;
        var from: usize = 0;
        while (std.mem.findPos(u8, bytes, from, pattern)) |at| {
            if (first == null) first = at;
            count += 1;
            from = at + pattern.len;
        }
        const at = first orelse continue;
        try findings.append(arena, .{
            .member = try arena.dupe(u8, member),
            .pattern = pattern,
            .count = count,
            .context = try arena.dupe(u8, contextAround(bytes, at, pattern.len)),
        });
    }
}

/// The largest member `scanTarball` reads: an asset's binary and library
/// are about 300 MB each.
pub const max_member_bytes: usize = 2 << 30;

/// Every regular file in the gzip-compressed tar at `path` (a release asset:
/// tools/release/package.zig), scanned for `patterns`. Answers the
/// findings, allocated in `arena`, and the number of files read in `files`.
pub fn scanTarball(arena: Allocator, gpa: Allocator, io: Io, path: []const u8, patterns: []const []const u8, files: *usize) ![]Finding {
    var file = try Io.Dir.cwd().openFile(io, path, .{});
    defer file.close(io);
    var file_buffer: [64 * 1024]u8 = undefined;
    var file_reader = file.reader(io, &file_buffer);
    const window = try gpa.alloc(u8, std.compress.flate.max_window_len);
    defer gpa.free(window);
    var decompress: std.compress.flate.Decompress = .init(&file_reader.interface, .gzip, window);

    var name_buffer: [std.fs.max_path_bytes]u8 = undefined;
    var link_buffer: [std.fs.max_path_bytes]u8 = undefined;
    var it: std.tar.Iterator = .init(&decompress.reader, .{ .file_name_buffer = &name_buffer, .link_name_buffer = &link_buffer });

    var findings: std.ArrayList(Finding) = .empty;
    files.* = 0;
    while (try it.next()) |entry| {
        if (entry.kind != .file) continue;
        if (entry.size > max_member_bytes) return error.MemberTooLarge;
        var contents: Io.Writer.Allocating = try .initCapacity(gpa, @intCast(entry.size));
        defer contents.deinit();
        try it.streamRemaining(entry, &contents.writer);
        try scanBytes(arena, entry.name, contents.written(), patterns, &findings);
        files.* += 1;
    }
    return findings.toOwnedSlice(arena);
}

/// The findings as lines: `<member>: <count> x "<pattern>", e.g. "<context>"`.
pub fn report(findings: []const Finding, w: *Io.Writer) Io.Writer.Error!void {
    for (findings) |f| {
        try w.print("{s}: {d} x \"{s}\", e.g. \"{s}\"\n", .{ f.member, f.count, f.pattern, f.context });
    }
}
