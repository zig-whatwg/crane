//! Format generated files the way `zig fmt` does, so that what codegen writes
//! is byte for byte what is committed (the committed tree is zig fmt-clean;
//! the writers' raw output is not - see
//! docs/lessons/codegen-raw-codegen-output-is-not-zig-fmt-clean-so.md).
//!
//! Each file is formatted in memory and written once (`GeneratedFile`), as
//! tools/devtools_protocol_gen.zig writes the protocol's files. Codegen used
//! to write every file raw and then read the whole tree back and rewrite it
//! formatted, in place: on a host under write load each of those ~2,950
//! truncate-and-rewrites waited in the block layer's writeback throttling
//! (queue 257, lane flakes11: 40-99 s for the pass on server1 under cold
//! builds and fsync writers, 2.9 s quiet).
//!
//! And a file whose bytes are already the ones a run makes is not written
//! at all (`writeIfChanged`, queue 296): a regeneration over the committed
//! tree rewrote all ~3,070 files in place, 742-1,093 s under that load, for
//! the handful an IDL change touches.

const std = @import("std");
const host = @import("host");

/// One generated file: its writer collects the raw output in memory, and
/// `finish` formats it and writes the file - once.
pub const GeneratedFile = struct {
    out: std.Io.Writer.Allocating,

    pub fn init(allocator: std.mem.Allocator) GeneratedFile {
        return .{ .out = .init(allocator) };
    }

    pub fn deinit(self: *GeneratedFile) void {
        self.out.deinit();
    }

    /// Where the writer puts the file's raw text.
    pub fn writer(self: *GeneratedFile) *std.Io.Writer {
        return &self.out.writer;
    }

    /// Format what was written and write it to `path` (relative to the
    /// working directory) unless the file there already has those bytes
    /// (`writeIfChanged`). A file that does not parse is an error: the
    /// writer produced invalid Zig.
    pub fn finish(self: *GeneratedFile, path: []const u8) !void {
        const allocator = self.out.allocator;
        const source = try self.out.toOwnedSliceSentinel(0);
        defer allocator.free(source);
        const formatted = formatSource(allocator, source) catch |err| {
            std.debug.print("  error: generated {s} is not valid Zig\n", .{path});
            return err;
        };
        defer allocator.free(formatted);
        try writeIfChanged(allocator, path, formatted);
    }
};

/// Write `bytes` to `path` (relative to the working directory) unless the
/// file there already holds exactly them. An unchanged file is read, never
/// truncated and rewritten, so its modification time and its pages stay.
pub fn writeIfChanged(allocator: std.mem.Allocator, path: []const u8, bytes: []const u8) !void {
    const io = host.io();
    const cwd = host.cwd();
    if (cwd.statFile(io, path, .{})) |stat| {
        if (stat.size == bytes.len) {
            const existing = try cwd.readFileAlloc(io, path, allocator, .limited(bytes.len + 1));
            defer allocator.free(existing);
            if (std.mem.eql(u8, existing, bytes)) return;
        }
    } else |err| switch (err) {
        error.FileNotFound => {},
        else => return err,
    }
    try cwd.writeFile(io, .{ .sub_path = path, .data = bytes });
}

/// What `zig fmt` makes of `source`.
pub fn formatSource(allocator: std.mem.Allocator, source: [:0]const u8) ![]u8 {
    var tree = try std.zig.Ast.parse(allocator, source, .{ .mode = .zig });
    defer tree.deinit(allocator);
    if (tree.errors.len != 0) return error.InvalidGeneratedZig;
    return tree.renderAlloc(allocator);
}

test "a generated file is written once, formatted" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", std.testing.allocator);
    defer std.testing.allocator.free(root);
    const path = try std.fs.path.join(std.testing.allocator, &.{ root, "a.zig" });
    defer std.testing.allocator.free(path);

    var file: GeneratedFile = .init(std.testing.allocator);
    defer file.deinit();
    try file.writer().writeAll("pub const   x  =  1 ;\npub fn f( ) void {}\n");
    try file.finish(path);

    const written = try tmp.dir.readFileAlloc(std.testing.io, "a.zig", std.testing.allocator, .limited(4096));
    defer std.testing.allocator.free(written);
    try std.testing.expectEqualStrings("pub const x = 1;\npub fn f() void {}\n", written);
}

test "a generated file that is not Zig is an error, and nothing is written" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", std.testing.allocator);
    defer std.testing.allocator.free(root);
    const path = try std.fs.path.join(std.testing.allocator, &.{ root, "b.zig" });
    defer std.testing.allocator.free(path);

    var file: GeneratedFile = .init(std.testing.allocator);
    defer file.deinit();
    try file.writer().writeAll("pub const = ;\n");
    try std.testing.expectError(error.InvalidGeneratedZig, file.finish(path));
    try std.testing.expectError(error.FileNotFound, tmp.dir.access(std.testing.io, "b.zig", .{}));
}

test "a file that already holds the bytes is not written again" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(std.testing.io, ".", std.testing.allocator);
    defer std.testing.allocator.free(root);
    const path = try std.fs.path.join(std.testing.allocator, &.{ root, "c.zig" });
    defer std.testing.allocator.free(path);

    try writeIfChanged(std.testing.allocator, path, "pub const c = 1;\n");
    const long_ago: std.Io.Timestamp = .{ .nanoseconds = 978_307_200 * std.time.ns_per_s };
    try tmp.dir.setTimestamps(std.testing.io, "c.zig", .{ .modify_timestamp = .{ .new = long_ago } });

    // The same bytes: not written - the time stays.
    try writeIfChanged(std.testing.allocator, path, "pub const c = 1;\n");
    try std.testing.expectEqual(long_ago.nanoseconds, (try tmp.dir.statFile(std.testing.io, "c.zig", .{})).mtime.nanoseconds);
    // Other bytes, of the same length and of another: written.
    try writeIfChanged(std.testing.allocator, path, "pub const c = 2;\n");
    try std.testing.expect((try tmp.dir.statFile(std.testing.io, "c.zig", .{})).mtime.nanoseconds != long_ago.nanoseconds);
    try writeIfChanged(std.testing.allocator, path, "pub const c = 22;\n");
    const written = try tmp.dir.readFileAlloc(std.testing.io, "c.zig", std.testing.allocator, .limited(64));
    defer std.testing.allocator.free(written);
    try std.testing.expectEqualStrings("pub const c = 22;\n", written);
}
