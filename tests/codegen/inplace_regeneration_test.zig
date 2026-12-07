//! A regeneration into a tree codegen already wrote (queue 296, GitHub
//! #198): a run over sources that did not change writes no file, a change
//! rewrites only the files it affects, and a definition gone from the
//! sources loses its file - deleted only on a run over every source, never
//! on a run over some of them ([ruling flakes11-12]).
//!
//! Why: codegen rewrote every file on every run. A file truncated and
//! written again is flushed at its close, and under a pool host's write
//! load each of those flushes waits in writeback throttling: an in-place
//! regeneration over the committed tree took 742-1,093 s on server1 under
//! cold builds and fsync writers (5 s quiet), lane flakes11. A file whose
//! bytes are the same is now read, not written.
//!
//! Each test gives every generated file a modification time in the past
//! before the run it checks, so a file the run wrote shows a new one
//! whatever the file system's timestamp granularity.

const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

const fixture_idl_dir = "tests/codegen/fixtures/two_sources/idl";
const fixture_supplementary_dir = "tests/codegen/fixtures/two_sources/supplementary";
const fixture_idl = "tests/codegen/fixtures/two_sources/idl/window.idl";
const fixture_supplementary = "tests/codegen/fixtures/two_sources/supplementary/window_proxy.idl";

/// 2001-01-01T00:00:00Z: earlier than any file a run writes.
const long_ago: std.Io.Timestamp = .{ .nanoseconds = 978_307_200 * std.time.ns_per_s };

/// A tmp directory with a copy of the two-source fixture (so a test may edit
/// it) and an output root.
const Tree = struct {
    tmp: testing.TmpDir,
    root: [:0]u8,
    idl: []u8,
    supplementary: []u8,
    out: []u8,

    fn init() !Tree {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        const root = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
        errdefer testing.allocator.free(root);
        try tmp.dir.createDirPath(testing.io, "idl");
        try tmp.dir.createDirPath(testing.io, "supplementary");
        try tmp.dir.createDirPath(testing.io, "out");
        try std.Io.Dir.cwd().copyFile(fixture_idl, tmp.dir, "idl/window.idl", testing.io, .{});
        try std.Io.Dir.cwd().copyFile(fixture_supplementary, tmp.dir, "supplementary/window_proxy.idl", testing.io, .{});
        const idl = try std.fs.path.join(testing.allocator, &.{ root, "idl" });
        errdefer testing.allocator.free(idl);
        const supplementary = try std.fs.path.join(testing.allocator, &.{ root, "supplementary" });
        errdefer testing.allocator.free(supplementary);
        const out = try std.fs.path.join(testing.allocator, &.{ root, "out" });
        return .{ .tmp = tmp, .root = root, .idl = idl, .supplementary = supplementary, .out = out };
    }

    fn deinit(self: *Tree) void {
        testing.allocator.free(self.out);
        testing.allocator.free(self.supplementary);
        testing.allocator.free(self.idl);
        testing.allocator.free(self.root);
        self.tmp.cleanup();
    }

    fn generate(self: *const Tree, stale: codegen.pipeline.Stale) !void {
        try generateInto(self.out, &.{ self.idl, self.supplementary }, stale);
    }

    /// Replace `old` with `new` in the copied source `sub_path`.
    fn edit(self: *Tree, sub_path: []const u8, old: []const u8, new: []const u8) !void {
        const source = try self.tmp.dir.readFileAlloc(testing.io, sub_path, testing.allocator, .limited(64 * 1024));
        defer testing.allocator.free(source);
        try testing.expect(std.mem.indexOf(u8, source, old) != null);
        const edited = try std.mem.replaceOwned(u8, testing.allocator, source, old, new);
        defer testing.allocator.free(edited);
        try self.tmp.dir.writeFile(testing.io, .{ .sub_path = sub_path, .data = edited });
    }
};

fn generateInto(dest: []const u8, sources: []const []const u8, stale: codegen.pipeline.Stale) !void {
    var cfg = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = dest };
    defer cfg.deinit();
    try codegen.pipeline.processSourcesWith(testing.allocator, sources, &cfg, stale);
}

/// Every file under `root`, by its path relative to `root`, with its
/// modification time. OWNED: `freeFiles`.
const Files = std.StringArrayHashMapUnmanaged(i96);

fn listFiles(root: []const u8) !Files {
    var files: Files = .empty;
    errdefer freeFiles(&files);
    var dir = try std.Io.Dir.cwd().openDir(testing.io, root, .{ .iterate = true });
    defer dir.close(testing.io);
    var walker = try dir.walk(testing.allocator);
    defer walker.deinit();
    while (try walker.next(testing.io)) |entry| {
        if (entry.kind != .file) continue;
        const stat = try entry.dir.statFile(testing.io, entry.basename, .{});
        const path = try testing.allocator.dupe(u8, entry.path);
        errdefer testing.allocator.free(path);
        try files.put(testing.allocator, path, stat.mtime.nanoseconds);
    }
    return files;
}

fn freeFiles(files: *Files) void {
    for (files.keys()) |path| testing.allocator.free(path);
    files.deinit(testing.allocator);
}

/// Give every file under `root` the modification time `long_ago`.
fn backdate(root: []const u8) !void {
    var dir = try std.Io.Dir.cwd().openDir(testing.io, root, .{ .iterate = true });
    defer dir.close(testing.io);
    var walker = try dir.walk(testing.allocator);
    defer walker.deinit();
    while (try walker.next(testing.io)) |entry| {
        if (entry.kind != .file) continue;
        try entry.dir.setTimestamps(testing.io, entry.basename, .{ .modify_timestamp = .{ .new = long_ago } });
    }
}

/// What a run did to a tree whose files were all `long_ago`: the files it
/// wrote and the files it deleted, sorted, one per line.
const Changes = struct {
    written: []const u8,
    deleted: []const u8,

    fn deinit(self: Changes) void {
        testing.allocator.free(self.written);
        testing.allocator.free(self.deleted);
    }
};

fn changesSince(before: *const Files, root: []const u8) !Changes {
    var after = try listFiles(root);
    defer freeFiles(&after);
    var written: std.ArrayList([]const u8) = .empty;
    defer written.deinit(testing.allocator);
    var deleted: std.ArrayList([]const u8) = .empty;
    defer deleted.deinit(testing.allocator);
    for (after.keys(), after.values()) |path, mtime| {
        if (mtime != long_ago.nanoseconds) try written.append(testing.allocator, path);
    }
    for (before.keys()) |path| {
        if (!after.contains(path)) try deleted.append(testing.allocator, path);
    }
    return .{ .written = try joinSorted(written.items), .deleted = try joinSorted(deleted.items) };
}

fn joinSorted(paths: [][]const u8) ![]u8 {
    std.mem.sort([]const u8, paths, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(testing.allocator);
    for (paths) |path| {
        try out.appendSlice(testing.allocator, path);
        try out.append(testing.allocator, '\n');
    }
    return out.toOwnedSlice(testing.allocator);
}

test "a second run over sources that did not change writes no file" {
    var tree = try Tree.init();
    defer tree.deinit();
    try tree.generate(.keep);
    try backdate(tree.out);
    var before = try listFiles(tree.out);
    defer freeFiles(&before);
    try testing.expect(before.count() >= 7);

    try tree.generate(.keep);
    const changes = try changesSince(&before, tree.out);
    defer changes.deinit();
    try testing.expectEqualStrings("", changes.written);
    try testing.expectEqualStrings("", changes.deleted);
}

test "a one-line change to a source rewrites only the files it affects" {
    var tree = try Tree.init();
    defer tree.deinit();
    try tree.generate(.keep);
    try backdate(tree.out);
    var before = try listFiles(tree.out);
    defer freeFiles(&before);

    // A member added to Options: its own file, and only it - ExtraOptions,
    // which inherits from it, names its parent rather than copying its
    // members (measured: the one file).
    try tree.edit("idl/window.idl", "  boolean flag = false;\n", "  boolean flag = false;\n  long count = 0;\n");
    try tree.generate(.keep);
    const changes = try changesSince(&before, tree.out);
    defer changes.deinit();
    try testing.expectEqualStrings("dictionaries/Options.zig\n", changes.written);
    try testing.expectEqualStrings("", changes.deleted);
}

test "a definition gone from the sources loses its file on a run that removes stale files" {
    var tree = try Tree.init();
    defer tree.deinit();
    try tree.generate(.remove);
    try backdate(tree.out);
    var before = try listFiles(tree.out);
    defer freeFiles(&before);
    try testing.expect(before.contains("dictionaries/ExtraOptions.zig"));

    try tree.edit("supplementary/window_proxy.idl", "dictionary ExtraOptions : Options {\n  boolean more = false;\n};\n", "");
    try tree.generate(.remove);
    const changes = try changesSince(&before, tree.out);
    defer changes.deinit();
    // Its root no longer lists it; nothing else changes.
    try testing.expectEqualStrings("dictionaries/root.zig\n", changes.written);
    try testing.expectEqualStrings("dictionaries/ExtraOptions.zig\n", changes.deleted);
}

test "a second run over the default sources writes no file and deletes none" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const out = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(out);
    // processSources: a run over the default sources removes stale files.
    {
        var cfg = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = out };
        defer cfg.deinit();
        try codegen.processSources(testing.allocator, &codegen.cli.default_sources, &cfg);
    }
    try backdate(out);
    var before = try listFiles(out);
    defer freeFiles(&before);
    try testing.expect(before.count() > 3000);

    {
        var cfg = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = out };
        defer cfg.deinit();
        try codegen.processSources(testing.allocator, &codegen.cli.default_sources, &cfg);
    }
    const changes = try changesSince(&before, out);
    defer changes.deinit();
    try testing.expectEqualStrings("", changes.written);
    try testing.expectEqualStrings("", changes.deleted);
}

test "a run over some of the sources into a copy of the committed tree deletes no file" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(root);
    // The committed generated directories, copied.
    for (codegen.drift.generated_dirs) |dir_name| {
        var from = try std.Io.Dir.cwd().openDir(testing.io, "src/webidl", .{});
        defer from.close(testing.io);
        var src = try from.openDir(testing.io, dir_name, .{ .iterate = true });
        defer src.close(testing.io);
        var dest = try tmp.dir.createDirPathOpen(testing.io, dir_name, .{});
        defer dest.close(testing.io);
        var it = src.iterate();
        while (try it.next(testing.io)) |entry| {
            if (entry.kind != .file) continue;
            try src.copyFile(entry.name, dest, entry.name, testing.io, .{});
        }
    }
    var before = try listFiles(root);
    defer freeFiles(&before);
    try testing.expect(before.count() > 3000);

    // processSources over sources that are not the default ones - the
    // fixture's two, a complete model - into the committed tree's copy: it
    // generates a handful of files there, and what it did not generate
    // stays. (The default sources' halves alone do not make a model: a run
    // over specs/idl or specs/supplementary alone ends in an error.)
    {
        var cfg = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = root };
        defer cfg.deinit();
        try codegen.processSources(testing.allocator, &.{ fixture_idl_dir, fixture_supplementary_dir }, &cfg);
    }
    var after = try listFiles(root);
    defer freeFiles(&after);
    var missing: usize = 0;
    for (before.keys()) |path| {
        if (!after.contains(path)) {
            std.debug.print("deleted by a partial run: {s}\n", .{path});
            missing += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), missing);
}
