//! `check-configure-cache`'s missing-then-present case (GitHub #79, lane
//! tools2): a build configured while the files the engine's build side reads
//! at configure time were missing is configured again once they appear - in
//! the same cache, with no wipe - and is cached after that.
//!
//! Why it exists: on a fresh pool host the first build configured before the
//! prebuilt engine archive was installed, through the mirror's link to where
//! the host keeps it, which did not exist yet. The configure tracked the
//! archive's absence as the link's own directory, whose entries do not
//! change when the link's target appears, so the same cache kept the
//! configuration that said the archive was missing; only a cache wipe
//! helped (tools/configure_absence.zig says why, and what is declared now).
//!
//! The engine's build side names the option that points the configure at
//! another archive directory and the files it reads there (the engine build
//! protocol's `Facts.configure_reads`). For each layout, in a scratch
//! directory of the build's local cache, this tool:
//!
//!   1. configures with the option pointing at the missing directory
//!      (`zig build --print-configuration-path --cache-poison=disallowed`),
//!   2. writes the files there, configures again: the configuration must be
//!      a new one, and the engine ready in it (the needle - the line a test
//!      executable that links the engine is given - more often than in 1),
//!   3. configures a third time: the same configuration, cached.
//!
//! The layouts: `directory`, a missing directory; `link`, a symbolic link
//! whose target is missing and lies outside the link's own directory, as on
//! the fresh host.
//!
//!     configure_absence_check --zig=<zig> --cache-dir=<local cache>
//!         --option=<name> --file=<relative path> ... --needle=<text>
//!         [-- <flags every configure is given>]
//!
//! It runs in the build root. std-only; `zig build test` runs its tests
//! (tools-configure_absence_check).

const std = @import("std");
const configurations_agree = @import("configurations_agree.zig");
const stdout_stream = @import("stdout_stream.zig");

pub const Layout = enum { directory, link };

/// What the three configures of one layout say.
pub const Verdict = enum {
    /// Configured again when the files appeared, the engine ready, then cached.
    ok,
    /// The second configure gave the first's configuration: the cache kept
    /// the one made while the files were missing.
    stale,
    /// Configured again, but the engine is no more ready than before.
    not_ready,
    /// The third configure was not the second's configuration: the
    /// configure is not cached.
    not_cached,
};

pub const Configured = struct {
    path: []const u8,
    /// How often the needle is in the configuration.
    ready: usize,
};

pub fn verdictOf(missing: Configured, present: Configured, again: Configured) Verdict {
    if (std.mem.eql(u8, missing.path, present.path)) return .stale;
    if (present.ready <= missing.ready) return .not_ready;
    if (!std.mem.eql(u8, present.path, again.path)) return .not_cached;
    return .ok;
}

/// The directory the option names in `layout`, under `root`, and where the
/// files are written.
pub fn places(arena: std.mem.Allocator, root: []const u8, layout: Layout) !struct { option_dir: []const u8, files_dir: []const u8 } {
    return switch (layout) {
        .directory => .{
            .option_dir = try std.fmt.allocPrint(arena, "{s}/directory/archive", .{root}),
            .files_dir = try std.fmt.allocPrint(arena, "{s}/directory/archive", .{root}),
        },
        // link/mirror/archive -> link/store/archive: the link's own directory
        // (link/mirror) is not on the target's way.
        .link => .{
            .option_dir = try std.fmt.allocPrint(arena, "{s}/link/mirror/archive", .{root}),
            .files_dir = try std.fmt.allocPrint(arena, "{s}/link/store/archive", .{root}),
        },
    };
}

const Options = struct {
    zig: []const u8,
    cache_dir: []const u8,
    option: []const u8,
    files: []const []const u8,
    needle: []const u8,
    flags: []const []const u8,
};

fn usage() noreturn {
    std.debug.print("usage: configure_absence_check --zig=<zig> --cache-dir=<dir> --option=<name> --file=<path> ... --needle=<text> [-- <flags>]\n", .{});
    std.process.exit(2);
}

pub fn parseArgs(arena: std.mem.Allocator, args: []const []const u8) !?Options {
    var zig: ?[]const u8 = null;
    var cache_dir: ?[]const u8 = null;
    var option: ?[]const u8 = null;
    var needle: ?[]const u8 = null;
    var files: std.ArrayList([]const u8) = .empty;
    var flags: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (std.mem.eql(u8, a, "--")) {
            try flags.appendSlice(arena, args[i + 1 ..]);
            break;
        }
        if (std.mem.startsWith(u8, a, "--zig=")) zig = a["--zig=".len..] else if (std.mem.startsWith(u8, a, "--cache-dir=")) cache_dir = a["--cache-dir=".len..] else if (std.mem.startsWith(u8, a, "--option=")) option = a["--option=".len..] else if (std.mem.startsWith(u8, a, "--file=")) try files.append(arena, a["--file=".len..]) else if (std.mem.startsWith(u8, a, "--needle=")) needle = a["--needle=".len..] else return null;
    }
    if (zig == null or cache_dir == null or option == null or needle == null or files.items.len == 0) return null;
    if (zig.?.len == 0 or cache_dir.?.len == 0 or option.?.len == 0 or needle.?.len == 0) return null;
    return .{ .zig = zig.?, .cache_dir = cache_dir.?, .option = option.?, .files = files.items, .needle = needle.?, .flags = flags.items };
}

fn configure(arena: std.mem.Allocator, io: std.Io, o: Options, option_dir: []const u8) !Configured {
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.appendSlice(arena, &.{ o.zig, "build", "--print-configuration-path", "--cache-poison=disallowed", try std.fmt.allocPrint(arena, "-D{s}={s}", .{ o.option, option_dir }) });
    try argv.appendSlice(arena, o.flags);
    try argv.appendSlice(arena, &.{ "--cache-dir", o.cache_dir });
    const r = try std.process.run(arena, io, .{ .argv = argv.items });
    if (!r.term.success()) {
        std.debug.print("configure_absence_check: {s} failed ({any}):\n{s}\n", .{ try std.mem.join(arena, " ", argv.items), r.term, r.stderr });
        return error.ConfigureFailed;
    }
    const path = configurations_agree.pathIn(r.stdout);
    const configuration = try std.Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(256 << 20));
    return .{ .path = try arena.dupe(u8, path), .ready = configurations_agree.countOf(configuration, o.needle) };
}

pub fn main(init: std.process.Init) !void {
    var arena_state = std.heap.ArenaAllocator.init(init.gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = init.io;

    var args = try init.minimal.args.iterateAllocator(arena);
    defer args.deinit();
    _ = args.next();
    var list: std.ArrayList([]const u8) = .empty;
    while (args.next()) |a| try list.append(arena, try arena.dupe(u8, a));
    const o = (try parseArgs(arena, list.items)) orelse usage();

    var stdout_buf: [4096]u8 = undefined;
    var stdout_writer = stdout_stream.writer(io, &stdout_buf);
    const out = &stdout_writer.interface;
    defer out.flush() catch {};

    const root = try std.fmt.allocPrint(arena, "{s}/configure-absence-check", .{o.cache_dir});
    const cwd = std.Io.Dir.cwd();
    var failed = false;
    for ([_]Layout{ .directory, .link }) |layout| {
        const p = try places(arena, root, layout);
        const layout_root = try std.fmt.allocPrint(arena, "{s}/{t}", .{ root, layout });
        cwd.deleteTree(io, layout_root) catch {};
        try cwd.createDirPath(io, layout_root);
        if (layout == .link) {
            try cwd.createDirPath(io, std.fs.path.dirnamePosix(p.option_dir).?);
            try cwd.createDirPath(io, std.fs.path.dirnamePosix(p.files_dir).?);
            try cwd.symLink(io, p.files_dir, p.option_dir, .{ .is_directory = true });
        }
        const missing = try configure(arena, io, o, p.option_dir);
        for (o.files) |f| {
            const file = try std.fmt.allocPrint(arena, "{s}/{s}", .{ p.files_dir, f });
            try cwd.createDirPath(io, std.fs.path.dirnamePosix(file).?);
            try cwd.writeFile(io, .{ .sub_path = file, .data = "" });
        }
        const present = try configure(arena, io, o, p.option_dir);
        const again = try configure(arena, io, o, p.option_dir);
        const verdict = verdictOf(missing, present, again);
        try out.print("configure absence: {t}: {s}\n  files missing: {s} (needle x{d})\n  files there:   {s} (needle x{d})\n  again:         {s}\n", .{ layout, switch (verdict) {
            .ok => "configured again when the files appeared, the engine ready; cached after",
            .stale => "STALE: the configuration made while the files were missing was kept after they appeared",
            .not_ready => "NOT READY: configured again, but the engine is no more ready than with the files missing",
            .not_cached => "NOT CACHED: the third configure made a new configuration",
        }, missing.path, missing.ready, present.path, present.ready, again.path });
        if (verdict != .ok) failed = true;
        cwd.deleteTree(io, layout_root) catch {};
    }
    if (failed) {
        try out.print(
            \\
            \\A configure-time read that finds nothing must declare what its arrival
            \\changes (tools/configure_absence.zig): otherwise the cache keeps the
            \\configuration that said the files were missing until it is wiped.
            \\
        , .{});
        try out.flush();
        std.process.exit(1);
    }
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "the verdict: a new configuration with the engine ready, then the same one" {
    const missing: Configured = .{ .path = "c/1", .ready = 1 };
    try testing.expectEqual(Verdict.ok, verdictOf(missing, .{ .path = "c/2", .ready = 25 }, .{ .path = "c/2", .ready = 25 }));
    try testing.expectEqual(Verdict.stale, verdictOf(missing, .{ .path = "c/1", .ready = 1 }, .{ .path = "c/1", .ready = 1 }));
    try testing.expectEqual(Verdict.not_ready, verdictOf(missing, .{ .path = "c/2", .ready = 1 }, .{ .path = "c/2", .ready = 1 }));
    try testing.expectEqual(Verdict.not_cached, verdictOf(missing, .{ .path = "c/2", .ready = 25 }, .{ .path = "tmp/9", .ready = 25 }));
}

test "the layouts: the link's own directory is not on its target's way" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const d = try places(arena.allocator(), "/c/x", .directory);
    try testing.expectEqualStrings(d.option_dir, d.files_dir);
    const l = try places(arena.allocator(), "/c/x", .link);
    try testing.expectEqualStrings("/c/x/link/mirror/archive", l.option_dir);
    try testing.expectEqualStrings("/c/x/link/store/archive", l.files_dir);
    try testing.expect(!std.mem.startsWith(u8, l.files_dir, std.fs.path.dirnamePosix(l.option_dir).?));
}

test "arguments: every one is required but the flags after --" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const ar = arena.allocator();
    const o = (try parseArgs(ar, &.{ "--zig=/z", "--cache-dir=/c", "--option=e-dir", "--file=a/f.txt", "--file=g.txt", "--needle=N", "--", "-Dengine=e", "-Dx" })).?;
    try testing.expectEqualStrings("e-dir", o.option);
    try testing.expectEqual(@as(usize, 2), o.files.len);
    try testing.expectEqual(@as(usize, 2), o.flags.len);
    try testing.expect(try parseArgs(ar, &.{ "--zig=/z", "--cache-dir=/c", "--option=e-dir", "--needle=N" }) == null);
    try testing.expect(try parseArgs(ar, &.{ "--zig=/z", "--cache-dir=/c", "--file=f", "--needle=N" }) == null);
    try testing.expect(try parseArgs(ar, &.{ "--zig=/z", "--cache-dir=/c", "--option=o", "--file=f", "--needle=N", "--what" }) == null);
}

test "the needle given as this tool's argument is not counted (configurations_agree's rule)" {
    // A Run step's arguments are in the configuration: the check's own
    // `--needle=` argument must not count as the engine being ready.
    try testing.expectEqual(@as(usize, 1), configurations_agree.countOf("x --needle=N y N z", "N"));
}
