//! What a configure-time read that found nothing must declare, so that the
//! configuration is made again when the path appears (GitHub #79, lane
//! tools2).
//!
//! Zig 0.17 caches build.zig's configuration and makes it again only when an
//! input the configure declared changes (std.Build `dependOnFileContents`,
//! `dependOnDirectoryContents`, `dependOnDirectoryMetadata`). A path that is
//! not there cannot be a file input - the cache fails on it - so its absence
//! is declared as the directory its arrival changes: the nearest existing
//! directory on the way to it (lane cfg1).
//!
//! That directory is found by stat, which follows symbolic links, and the
//! cache reads a directory as its entries' names and kinds
//! (std/Build/Cache.zig `hashDir`), read again only when the directory's own
//! stat changes. So when the first missing component on the way is a
//! symbolic link whose target is missing - a pool mirror's link to the
//! host's prebuilt engine archive, on a host that has no archive yet - the
//! nearest existing directory is the link's own, whose entries (the link,
//! by name and kind) do not change when the target appears, and the
//! configuration stayed cached with the archive missing (a fresh pool host,
//! 2026-12-01: a cache wipe was the only way out). The target's arrival
//! changes a directory on the TARGET's way, so `watches` follows the link
//! and names that one too; and it names the link's own directory by its
//! metadata, which replacing the link changes, so pointing the link
//! elsewhere configures again as well.
//!
//! std-only: build.zig's ConfigureInputs and the engine adapters' build
//! files declare what `watches` returns; `zig build test` runs its tests
//! (tools-configure_absence).

const std = @import("std");

/// A directory the configuration must declare as an input.
pub const Watch = struct {
    /// Relative to the directory the path was resolved against, or absolute
    /// (reached through a link whose target is absolute).
    dir: []const u8,
    kind: Kind,

    pub const Kind = enum {
        /// Its entries' names and kinds (`dependOnDirectoryContents`).
        contents,
        /// Its metadata (`dependOnDirectoryMetadata`): any entry created,
        /// deleted, renamed or replaced - a link pointed elsewhere included.
        metadata,
    };
};

/// The most symbolic links followed from one path (POSIX's SYMLOOP_MAX is
/// at least 8): a loop of links ends here, as the kernel ends one with ELOOP.
pub const max_links = 16;

/// The directories whose change the arrival of `path` makes, appended to
/// `out` in order; `path` is relative to `base` or absolute, and is not there
/// (the caller's read found nothing). Allocates from `arena`.
///
/// 1. The nearest existing directory on the way to `path`, by stat (links
///    followed), and the component right below it - the first that is
///    missing, or no directory.
/// 2. That component is no symbolic link: the directory's contents are the
///    witness, and the walk ends.
/// 3. It is one - its target is missing, or no directory: the directory's
///    metadata is a witness (the link replaced), and the walk goes on along
///    the target's way, the rest of `path` after it, from step 1.
pub fn watches(arena: std.mem.Allocator, io: std.Io, base: std.Io.Dir, path: []const u8, out: *std.ArrayList(Watch)) std.mem.Allocator.Error!void {
    var current = path;
    var links: usize = 0;
    while (true) {
        // 1.
        var dir = current;
        var below = current;
        var found = false;
        while (std.fs.path.dirnamePosix(dir)) |parent| {
            below = dir;
            dir = parent;
            const stat = base.statFile(io, dir, .{}) catch continue;
            if (stat.kind == .directory) {
                found = true;
                break;
            }
        }
        if (!found) {
            // A relative path whose first component is missing.
            below = dir;
            dir = ".";
        }
        // 2.
        const link = base.statFile(io, below, .{ .follow_symlinks = false }) catch null;
        const is_link = if (link) |s| s.kind == .sym_link else false;
        var target_buf: [std.fs.max_path_bytes]u8 = undefined;
        const target_len: ?usize = if (is_link and links < max_links) base.readLink(io, below, &target_buf) catch null else null;
        const len = target_len orelse {
            try out.append(arena, .{ .dir = dir, .kind = .contents });
            return;
        };
        // 3.
        try out.append(arena, .{ .dir = dir, .kind = .metadata });
        const target = target_buf[0..len];
        const rest = current[below.len..];
        current = if (std.fs.path.isAbsolute(target) or std.mem.eql(u8, dir, "."))
            try std.fmt.allocPrint(arena, "{s}{s}", .{ target, rest })
        else
            try std.fmt.allocPrint(arena, "{s}/{s}{s}", .{ dir, target, rest });
        links += 1;
    }
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

/// `watches` for `path` in `tmp`, as "contents <dir>" / "metadata <dir>"
/// lines, with `tmp`'s own absolute path written as "<tmp>".
fn described(arena: std.mem.Allocator, io: std.Io, tmp: std.Io.Dir, tmp_path: []const u8, path: []const u8) ![]const u8 {
    var out: std.ArrayList(Watch) = .empty;
    try watches(arena, io, tmp, path, &out);
    var text: std.ArrayList(u8) = .empty;
    for (out.items) |w| {
        const shown = if (std.mem.startsWith(u8, w.dir, tmp_path)) try std.fmt.allocPrint(arena, "<tmp>{s}", .{w.dir[tmp_path.len..]}) else w.dir;
        try text.print(arena, "{t} {s}\n", .{ w.kind, shown });
    }
    return text.items;
}

fn tmpPath(arena: std.mem.Allocator, io: std.Io, tmp: std.Io.Dir) ![]const u8 {
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const n = try tmp.realPath(io, &buf);
    return arena.dupe(u8, buf[0..n]);
}

test "a missing path with no link on its way: the nearest existing directory's entries, as before" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.createDirPath(io, "engines/x");
    const root = try tmpPath(ar, io, tmp.dir);
    try testing.expectEqualStrings("contents engines/x\n", try described(ar, io, tmp.dir, root, "engines/x/1.0/libs/flags.txt"));
    try testing.expectEqualStrings("contents engines/x\n", try described(ar, io, tmp.dir, root, "engines/x/flags.txt"));
    // Nothing of the path is there: the base itself.
    try testing.expectEqualStrings("contents .\n", try described(ar, io, tmp.dir, root, "nothing/flags.txt"));
    try testing.expectEqualStrings("contents .\n", try described(ar, io, tmp.dir, root, "flags.txt"));
    // An absolute path.
    const abs = try std.fmt.allocPrint(ar, "{s}/engines/x/1.0/flags.txt", .{root});
    try testing.expectEqualStrings("contents <tmp>/engines/x\n", try described(ar, io, tmp.dir, root, abs));
}

test "a link whose target is missing: its directory by metadata, then the target's way (a fresh pool host)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmpPath(ar, io, tmp.dir);
    // mirror/engines/x -> <tmp>/home/checkout/engines/x, where home/ is
    // there and checkout/ is not yet.
    try tmp.dir.createDirPath(io, "mirror/engines");
    try tmp.dir.createDirPath(io, "home");
    const target = try std.fmt.allocPrint(ar, "{s}/home/checkout/engines/x", .{root});
    try tmp.dir.symLink(io, target, "mirror/engines/x", .{ .is_directory = true });
    try testing.expectEqualStrings(
        "metadata mirror/engines\ncontents <tmp>/home\n",
        try described(ar, io, tmp.dir, root, "mirror/engines/x/1.0/libs/flags.txt"),
    );
    // The checkout and its engines/ arrive, not yet the version: the walk
    // stops in the target's own directory.
    try tmp.dir.createDirPath(io, "home/checkout/engines/x");
    try testing.expectEqualStrings("contents mirror/engines/x\n", try described(ar, io, tmp.dir, root, "mirror/engines/x/1.0/libs/flags.txt"));
}

test "a relative link whose target is missing is followed from its own directory" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmpPath(ar, io, tmp.dir);
    try tmp.dir.createDirPath(io, "a");
    try tmp.dir.createDirPath(io, "b");
    try tmp.dir.symLink(io, "../b/store", "a/link", .{ .is_directory = true });
    try testing.expectEqualStrings("metadata a\ncontents a/../b\n", try described(ar, io, tmp.dir, root, "a/link/flags.txt"));
    // A link in the base itself.
    try tmp.dir.symLink(io, "b/later", "top", .{ .is_directory = true });
    try testing.expectEqualStrings("metadata .\ncontents b\n", try described(ar, io, tmp.dir, root, "top/flags.txt"));
}

test "a link whose target is there and a directory is walked through, as before" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmpPath(ar, io, tmp.dir);
    try tmp.dir.createDirPath(io, "store/x");
    try tmp.dir.createDirPath(io, "mirror");
    try tmp.dir.symLink(io, try std.fmt.allocPrint(ar, "{s}/store/x", .{root}), "mirror/x", .{ .is_directory = true });
    try testing.expectEqualStrings("contents mirror/x\n", try described(ar, io, tmp.dir, root, "mirror/x/1.0/flags.txt"));
}

test "a loop of links ends after max_links, with the last directory's contents" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmpPath(ar, io, tmp.dir);
    try tmp.dir.symLink(io, "two", "one", .{});
    try tmp.dir.symLink(io, "one", "two", .{});
    var out: std.ArrayList(Watch) = .empty;
    try watches(ar, io, tmp.dir, "one/flags.txt", &out);
    try testing.expectEqual(@as(usize, max_links + 1), out.items.len);
    for (out.items[0..max_links]) |w| try testing.expectEqual(Watch.Kind.metadata, w.kind);
    try testing.expectEqual(Watch.Kind.contents, out.items[max_links].kind);
    _ = root;
}

test "the arrival of the target changes a directory `watches` named, and no directory the old walk named" {
    // The property the configure cache needs, read the way it reads a
    // directory: its entries' names and kinds.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmpPath(ar, io, tmp.dir);
    try tmp.dir.createDirPath(io, "mirror/engines");
    try tmp.dir.createDirPath(io, "home");
    try tmp.dir.symLink(io, try std.fmt.allocPrint(ar, "{s}/home/x", .{root}), "mirror/engines/x", .{ .is_directory = true });
    const path = "mirror/engines/x/flags.txt";
    var out: std.ArrayList(Watch) = .empty;
    try watches(ar, io, tmp.dir, path, &out);
    var before: std.ArrayList([]const u8) = .empty;
    for (out.items) |w| try before.append(ar, try entries(ar, io, tmp.dir, w.dir));
    // The old walk's only witness: the link's own directory.
    const old_before = try entries(ar, io, tmp.dir, "mirror/engines");

    try tmp.dir.createDirPath(io, "home/x");
    try tmp.dir.writeFile(io, .{ .sub_path = "home/x/flags.txt", .data = "-DX\n" });
    try testing.expectEqualStrings(old_before, try entries(ar, io, tmp.dir, "mirror/engines"));
    var changed = false;
    for (out.items, before.items) |w, b| {
        if (w.kind == .contents and !std.mem.eql(u8, b, try entries(ar, io, tmp.dir, w.dir))) changed = true;
    }
    try testing.expect(changed);
}

/// A directory's entries as the configure cache reads them: name and kind,
/// sorted.
fn entries(arena: std.mem.Allocator, io: std.Io, base: std.Io.Dir, path: []const u8) ![]const u8 {
    var dir = try base.openDir(io, path, .{ .iterate = true });
    defer dir.close(io);
    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |e| try names.append(arena, try std.fmt.allocPrint(arena, "{t} {s}", .{ e.kind, e.name }));
    std.mem.sort([]const u8, names.items, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);
    return std.mem.join(arena, "\n", names.items);
}
