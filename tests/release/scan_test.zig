//! tools/release/scan.zig: no file a release ships names its build machine
//! (the user, 2026-12-02: "strip them"). A fake builder, /home/builder,
//! stands in for the release hosts' accounts.

const std = @import("std");
const testing = std.testing;
const Io = std.Io;
const scan = @import("release_scan");
const package = @import("release_package");

const home = "/home/builder";

fn patterns(arena: std.mem.Allocator) ![]const []const u8 {
    return scan.forbidden(arena, home, null);
}

test "the forbidden strings are the builder's home, its user name and the build machine's directory names" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const list = try patterns(arena_state.allocator());
    try testing.expectEqualStrings("/home/builder", list[0]);
    try testing.expectEqualStrings("builder", list[1]);
    for (scan.layout_names, list[2..]) |want, got| try testing.expectEqualStrings(want, got);
    for ([_][]const u8{ "/crane-work/", "/crane-caches/", "/crane-release-assets/", "/crane-nightly/", "/crane-toolchains/", "/.cache/zig" }) |name| {
        for (list) |p| {
            if (std.mem.eql(u8, p, name)) break;
        } else return error.TestExpectedListed;
    }

    // A trailing slash on the home is not part of it; an explicit user name
    // wins over the home's last component; a short one is not searched alone.
    const macos = try scan.forbidden(arena_state.allocator(), "/Users/builder/", "someone");
    try testing.expectEqualStrings("/Users/builder", macos[0]);
    try testing.expectEqualStrings("someone", macos[1]);
    const short = try scan.forbidden(arena_state.allocator(), "/home/ci", null);
    try testing.expectEqualStrings("/home/ci", short[0]);
    try testing.expectEqualStrings(scan.layout_names[0], short[1]);
}

test "a builder path in a binary is found, counted and shown in the string that holds it" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // What relnotes1 found in nightly-2026-12-01: a DWARF comp_dir from a pool
    // mirror, a toolchain header and V8's persistent-node.h as __FILE__.
    const bytes = "\x7fELF\x00\x01/home/builder/crane-work/rel2-l\x00\x02\x03" ++
        "/home/builder/crane-toolchains/zig/lib/zig/libunwind/src/libunwind.cpp\x00" ++
        "\xff\xfe/home/builder/crane-release-assets/v8/include/cppgc/internal/persistent-node.h\x00tail";
    var findings: std.ArrayList(scan.Finding) = .empty;
    try scan.scanBytes(arena, "bin/crane", bytes, try patterns(arena), &findings);

    const want = [_]struct { pattern: []const u8, count: usize, context: []const u8 }{
        .{ .pattern = "/home/builder", .count = 3, .context = "/home/builder/crane-work/rel2-l" },
        .{ .pattern = "builder", .count = 3, .context = "/home/builder/crane-work/rel2-l" },
        .{ .pattern = "/crane-work/", .count = 1, .context = "/home/builder/crane-work/rel2-l" },
        .{ .pattern = "/crane-release-assets/", .count = 1, .context = "/home/builder/crane-release-assets/v8/include/cppgc/internal/persistent-node.h" },
        .{ .pattern = "/crane-toolchains/", .count = 1, .context = "/home/builder/crane-toolchains/zig/lib/zig/libunwind/src/libunwind.cpp" },
    };
    try testing.expectEqual(want.len, findings.items.len);
    for (want) |w| {
        for (findings.items) |f| {
            if (!std.mem.eql(u8, f.pattern, w.pattern)) continue;
            try testing.expectEqualStrings("bin/crane", f.member);
            try testing.expectEqual(w.count, f.count);
            try testing.expectEqualStrings(w.context, f.context);
            break;
        } else return error.TestExpectedFinding;
    }

    // The same binary built from a neutral root holds none of them.
    findings.clearRetainingCapacity();
    try scan.scanBytes(arena, "bin/crane", "\x00/opt/crane/src/tools\x00/opt/crane/zig-lib/std/debug.zig\x00Observer1\x00", try patterns(arena), &findings);
    try testing.expectEqual(@as(usize, 0), findings.items.len);
}

test "a build machine's directory name is a path component: the crash reporter's client string is not one" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var findings: std.ArrayList(scan.Finding) = .empty;
    // cli3's Sentry client, build_info.name ++ "/" ++ build_info.version, in
    // every nightly binary (queue 242: the nightly of 2026-12-05 failed every
    // asset on it).
    try scan.scanBytes(arena, "bin/crane-nightly", "\x00sentry.client\x00crane-nightly/2026-12-05\x00crane-work/ is a word\x00", try patterns(arena), &findings);
    try testing.expectEqual(@as(usize, 0), findings.items.len);

    // The release host's checkout and the pool's directories are still
    // found where no home names them: a path outside the builder's home.
    try scan.scanBytes(arena, "bin/crane-nightly", "\x00/Volumes/build/crane-nightly/src/tools/crane.zig\x00/srv/crane-work/w2-l/src/main.zig\x00/var/tmp/.cache/zig/o/1\x00", try patterns(arena), &findings);
    try testing.expectEqual(@as(usize, 3), findings.items.len);
    const want = [_][2][]const u8{
        .{ "/crane-work/", "/srv/crane-work/w2-l/src/main.zig" },
        .{ "/crane-nightly/", "/Volumes/build/crane-nightly/src/tools/crane.zig" },
        .{ "/.cache/zig", "/var/tmp/.cache/zig/o/1" },
    };
    for (want) |w| {
        for (findings.items) |f| {
            if (!std.mem.eql(u8, f.pattern, w[0])) continue;
            try testing.expectEqual(@as(usize, 1), f.count);
            try testing.expectEqualStrings(w[1], f.context);
            break;
        } else return error.TestExpectedFinding;
    }
}

test "a report line names the member, the count, the string and where it was seen" {
    var out: Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try scan.report(&.{.{ .member = "lib/libcrane.a", .pattern = "/crane-work/", .count = 2, .context = "/home/builder/crane-work/m" }}, &out.writer);
    try testing.expectEqualStrings("lib/libcrane.a: 2 x \"/crane-work/\", e.g. \"/home/builder/crane-work/m\"\n", out.written());
}

test "every file of a release asset is read, and only the files that hold a builder path are reported" {
    const io = testing.io;
    const gpa = testing.allocator;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    try tmp.dir.createDirPath(io, "in/bin/crane.dSYM/Contents/Resources/Relocations/aarch64");
    try tmp.dir.writeFile(io, .{ .sub_path = "in/bin/crane", .data = "\xcf\xfa\xed\xfe /opt/crane/src/tools \x00" });
    try tmp.dir.writeFile(io, .{ .sub_path = "in/bin/crane.dSYM/Contents/Resources/Relocations/aarch64/crane.yml", .data = "binary-path:     '/home/builder/crane-release-assets/caches/macos-arm64/o/0a42/crane'\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "in/LICENSE", .data = "MIT" });
    const base = try tmp.dir.realPathFileAlloc(io, ".", arena);
    const out = try std.fs.path.join(arena, &.{ base, "crane-nightly-2026-12-02-macos-arm64.tar.gz" });
    _ = try package.write(gpa, io, out, "crane-nightly-2026-12-02-macos-arm64", &.{
        .{ .from = try std.fs.path.join(arena, &.{ base, "in/bin/crane" }), .to = "bin/crane" },
        .{ .from = try std.fs.path.join(arena, &.{ base, "in/bin/crane.dSYM" }), .to = "bin/crane.dSYM" },
        .{ .from = try std.fs.path.join(arena, &.{ base, "in/LICENSE" }), .to = "LICENSE" },
    });

    var files: usize = 0;
    const findings = try scan.scanTarball(arena, gpa, io, out, try patterns(arena), &files);
    try testing.expectEqual(@as(usize, 3), files);
    try testing.expectEqual(@as(usize, 3), findings.len);
    for (findings) |f| {
        try testing.expectEqualStrings("crane-nightly-2026-12-02-macos-arm64/bin/crane.dSYM/Contents/Resources/Relocations/aarch64/crane.yml", f.member);
        try testing.expectEqualStrings("binary-path:     '/home/builder/crane-release-assets/caches/macos-arm64/o/0a42/crane'", f.context);
    }
}
