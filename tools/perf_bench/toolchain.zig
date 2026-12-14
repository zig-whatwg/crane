//! `perf_bench toolchain`: the build environment's fingerprint on this host
//! (lane build435, GitHub #435, [rulings build435-1..3]).
//!
//! A timed console was built on the host that times it, because two hosts'
//! builds of one source were two layouts (docs/lessons/testing-a-frozen-
//! console-is-one-builds-layout.md: a tip built natively on chat2's M2 with
//! Xcode's SDK 27.0 against a base built natively on chat.local's M4 Pro with
//! the 27.2 Command Line Tools). The host stood in for what made the layouts
//! differ: the CPU target (fixed since round 1: -Dcpu=apple_m1, -Dcpu=baseline
//! on Linux) and the toolchain. This file names the toolchain: the Zig that
//! compiles (its version and its executable's bytes), the target Zig resolves
//! for the host (`zig env`'s `.target`: the OS version a native build is for,
//! and the glibc on Linux), the V8 archives the console links, and on macOS
//! the SDK and linker. A console's BUILD_INFO carries the fingerprint
//! (`toolchain=`), so a byte copy can be timed on a sibling and a pair from
//! two hosts with one toolchain is one build environment (window.zig
//! `consoleHostProblem`, `pairProblem`).
//!
//!   perf_bench toolchain --v8-dir=<the V8 archive root the build links>
//!                        [--zig=<zig to ask; default: zig on PATH>]
//!
//! prints one line of BUILD_INFO tokens:
//!   toolchain=<16 hex> zig_sha=<12 hex> v8_files=<12 hex> target=<zig's> sdk=<v|-> ld=<v|-> v8_root=<dir name>
//!   tools_cpu=<the CPU this perf_bench was compiled for>
const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const Io = std.Io;

/// What the fingerprint is made of, each as text.
pub const Inputs = struct {
    /// `zig env`'s `.version`.
    zig_version: []const u8,
    /// The SHA-256 (64 hex) of `zig env`'s `.zig_exe`.
    zig_sha256: []const u8,
    /// `zig env`'s `.target`: the target a native build is compiled for -
    /// "aarch64-macos.27.2.1...27.2.1-none", "x86_64-linux.7.0...7.0-gnu.2.43".
    target: []const u8,
    /// `treeDigest` (64 hex) of the V8 archive root the build links.
    engine_files: []const u8,
    /// macOS: `xcrun --show-sdk-version`; "-" elsewhere.
    sdk: []const u8,
    /// macOS: the linker's version (`ld -v`); "-" elsewhere.
    ld: []const u8,
    /// The V8 archive root's directory name (`v8_root=`, for a copy's check
    /// on the destination, which digests the same root there). Not part of
    /// the fingerprint: `engine_files` is the root's bytes.
    engine_root: []const u8 = "-",
    /// The CPU this perf_bench was compiled for (`tools_cpu=`): perf_bench
    /// ships in a frozen console dir, and a copy's destination must run it.
    /// The portable model (apple_m1, x86_64) runs on every sibling; the
    /// build host's own (apple_m5, znver5: a build for the build graph's
    /// host, before GH #435's build.zig line) only on that CPU. Not part of
    /// the fingerprint.
    tools_cpu: []const u8 = "-",
};

/// The CPU model this binary was compiled for: the build host's own when it
/// was built for the build graph's host, else -Dcpu's.
pub fn toolsCpu() []const u8 {
    return builtin.cpu.model.name;
}

/// The fingerprint: the first 16 hex digits of the SHA-256 of the inputs, one
/// `name=value` line each.
pub fn fingerprint(in: Inputs) [16]u8 {
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    const fields = [_][2][]const u8{
        .{ "zig_version", in.zig_version },
        .{ "zig_sha256", in.zig_sha256 },
        .{ "target", in.target },
        .{ "v8_files", in.engine_files },
        .{ "sdk", in.sdk },
        .{ "ld", in.ld },
    };
    for (fields) |f| {
        h.update(f[0]);
        h.update("=");
        h.update(f[1]);
        h.update("\n");
    }
    var digest: [32]u8 = undefined;
    h.final(&digest);
    const hex = std.fmt.bytesToHex(digest, .lower);
    return hex[0..16].*;
}

/// The BUILD_INFO tokens the freeze writes (one line, no spaces in a value).
pub fn tokens(arena: Allocator, in: Inputs) Allocator.Error![]const u8 {
    const fp = fingerprint(in);
    return std.fmt.allocPrint(arena, "toolchain={s} zig_sha={s} v8_files={s} target={s} sdk={s} ld={s} v8_root={s} tools_cpu={s}", .{ &fp, in.zig_sha256[0..@min(12, in.zig_sha256.len)], in.engine_files[0..@min(12, in.engine_files.len)], in.target, in.sdk, in.ld, in.engine_root, in.tools_cpu });
}

/// A string field of `zig env`'s output (ZON): `.<name> = "<value>",`.
pub fn zigEnvField(text: []const u8, name: []const u8) ?[]const u8 {
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len < name.len + 1 or line[0] != '.') continue;
        if (!std.mem.eql(u8, line[1 .. 1 + name.len], name)) continue;
        const rest = line[1 + name.len ..];
        const open = " = \"";
        if (!std.mem.startsWith(u8, rest, open)) continue;
        const value = rest[open.len..];
        const close = std.mem.indexOfScalar(u8, value, '"') orelse continue;
        return value[0..close];
    }
    return null;
}

/// ld64's version from `ld -v`: "@(#)PROGRAM:ld PROJECT:ld-27106.1" is 27106.1.
pub fn ldVersion(text: []const u8) ?[]const u8 {
    const marker = "PROJECT:ld-";
    const at = std.mem.indexOf(u8, text, marker) orelse return null;
    const rest = text[at + marker.len ..];
    const end = std.mem.indexOfAny(u8, rest, " \t\r\n") orelse rest.len;
    if (end == 0) return null;
    return rest[0..end];
}

/// The SHA-256 (64 hex) of a file's bytes, the file named relative to `dir`.
fn sha256In(io: Io, dir: Io.Dir, sub_path: []const u8) ![64]u8 {
    var file = try dir.openFile(io, sub_path, .{});
    defer file.close(io);
    var hasher = std.crypto.hash.sha2.Sha256.init(.{});
    var buf: [64 * 1024]u8 = undefined;
    var reader = file.reader(io, &buf);
    while (true) {
        const chunk = reader.interface.peekGreedy(1) catch |err| switch (err) {
            error.EndOfStream => break,
            else => return err,
        };
        hasher.update(chunk);
        reader.interface.toss(chunk.len);
    }
    var digest: [32]u8 = undefined;
    hasher.final(&digest);
    return std.fmt.bytesToHex(digest, .lower);
}

fn lessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}

/// The digest (64 hex) of a directory tree: the SHA-256 of one
/// "<path>\x00<sha256 of the file>\n" line per file, the paths relative to
/// `dir_path` and sorted - the files' bytes and names, whatever order the
/// file system lists them in. A symbolic link counts as the file it names.
pub fn treeDigest(arena: Allocator, io: Io, dir_path: []const u8) ![64]u8 {
    var dir = try Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true });
    defer dir.close(io);
    var paths: std.ArrayList([]const u8) = .empty;
    var walker = try dir.walk(arena);
    defer walker.deinit();
    while (try walker.next(io)) |entry| switch (entry.kind) {
        .file => try paths.append(arena, try arena.dupe(u8, entry.path)),
        .sym_link => {
            const st = dir.statFile(io, entry.path, .{}) catch continue;
            if (st.kind == .file) try paths.append(arena, try arena.dupe(u8, entry.path));
        },
        else => {},
    };
    std.mem.sort([]const u8, paths.items, {}, lessThan);
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    for (paths.items) |p| {
        const hex = try sha256In(io, dir, p);
        h.update(p);
        h.update(&.{0});
        h.update(&hex);
        h.update("\n");
    }
    var digest: [32]u8 = undefined;
    h.final(&digest);
    return std.fmt.bytesToHex(digest, .lower);
}

pub const GatherError = error{ ZigEnvFailed, ZigEnvUnreadable, XcrunFailed, LdUnreadable };

/// This host's `Inputs`: `<zig> env` (the pool's zig on PATH is the shim,
/// which hands `env` to the pinned Zig), the bytes of the Zig executable it
/// names, the V8 archive root's digest, and on macOS the SDK and ld64 that
/// `xcrun` resolves.
pub fn gather(arena: Allocator, io: Io, zig: []const u8, engine_dir: []const u8) !Inputs {
    const env = try std.process.run(arena, io, .{ .argv = &.{ zig, "env" } });
    if (!env.term.success()) return error.ZigEnvFailed;
    const exe = zigEnvField(env.stdout, "zig_exe") orelse return error.ZigEnvUnreadable;
    const version = zigEnvField(env.stdout, "version") orelse return error.ZigEnvUnreadable;
    const target = zigEnvField(env.stdout, "target") orelse return error.ZigEnvUnreadable;
    const zig_sha = try sha256In(io, Io.Dir.cwd(), exe);
    const v8 = try treeDigest(arena, io, engine_dir);
    var sdk: []const u8 = "-";
    var ld: []const u8 = "-";
    if (builtin.os.tag == .macos) {
        const s = try std.process.run(arena, io, .{ .argv = &.{ "xcrun", "--show-sdk-version" } });
        if (!s.term.success()) return error.XcrunFailed;
        sdk = std.mem.trim(u8, s.stdout, " \t\r\n");
        if (sdk.len == 0) return error.XcrunFailed;
        const l = try std.process.run(arena, io, .{ .argv = &.{ "xcrun", "ld", "-v" } });
        ld = ldVersion(l.stderr) orelse ldVersion(l.stdout) orelse return error.LdUnreadable;
    }
    return .{ .zig_version = version, .zig_sha256 = try arena.dupe(u8, &zig_sha), .target = target, .engine_files = try arena.dupe(u8, &v8), .sdk = sdk, .ld = ld, .engine_root = std.fs.path.basename(std.mem.trimEnd(u8, engine_dir, "/")), .tools_cpu = toolsCpu() };
}

const testing = std.testing;

test "zig env's fields: the executable, the version and the resolved native target" {
    const env =
        \\.{
        \\    .zig_exe = "/home/bcardarella/crane-toolchains/zig-0.17.1-dev+77c319a0f0/bin/zig",
        \\    .lib_dir = "crane-toolchains/zig-0.17.1-dev+77c319a0f0/lib/zig",
        \\    .version = "0.17.1-dev+77c319a0f0",
        \\    .target = "x86_64-linux.7.0...7.0-gnu.2.43",
        \\    .env = .{
        \\        .ZIG_GLOBAL_CACHE_DIR = null,
        \\    },
        \\}
    ;
    try testing.expectEqualStrings("/home/bcardarella/crane-toolchains/zig-0.17.1-dev+77c319a0f0/bin/zig", zigEnvField(env, "zig_exe").?);
    try testing.expectEqualStrings("0.17.1-dev+77c319a0f0", zigEnvField(env, "version").?);
    try testing.expectEqualStrings("x86_64-linux.7.0...7.0-gnu.2.43", zigEnvField(env, "target").?);
    // A field whose name another field's ends with is not that field; a null field has no value.
    try testing.expectEqual(@as(?[]const u8, null), zigEnvField(env, "dir"));
    try testing.expectEqual(@as(?[]const u8, null), zigEnvField(env, "ZIG_GLOBAL_CACHE_DIR"));
    try testing.expectEqual(@as(?[]const u8, null), zigEnvField(env, "missing"));
}

test "the harness's CPU is the model it was compiled for" {
    try testing.expectEqualStrings(builtin.cpu.model.name, toolsCpu());
    try testing.expect(toolsCpu().len > 0);
}

test "ld64's version from ld -v" {
    try testing.expectEqualStrings("27106.1", ldVersion("@(#)PROGRAM:ld PROJECT:ld-27106.1\nBUILD 19:06:34 Oct 19 2026\nconfigured to support archs: arm64\n").?);
    try testing.expectEqualStrings("27037.1", ldVersion("@(#)PROGRAM:ld PROJECT:ld-27037.1\n").?);
    try testing.expectEqual(@as(?[]const u8, null), ldVersion("GNU ld (GNU Binutils for Ubuntu) 2.46\n"));
    try testing.expectEqual(@as(?[]const u8, null), ldVersion(""));
}

test "the fingerprint: one value per toolchain, another when any part differs, and its BUILD_INFO tokens" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const chat3: Inputs = .{
        .zig_version = "0.17.1-dev+77c319a0f0",
        .zig_sha256 = "b5e0cf979f1efdc9000000000000000000000000000000000000000000000000",
        .target = "aarch64-macos.27.2.1...27.2.1-none",
        .engine_files = "61d71d051ad9c81d111111111111111111111111111111111111111111111111",
        .sdk = "27.2",
        .ld = "27106.1",
    };
    // The SHA-256 of the six name=value lines (shasum -a 256 of the same text).
    try testing.expectEqualStrings("bb55164c8d4d9856", &fingerprint(chat3));
    const chat = chat3;
    try testing.expectEqualStrings(&fingerprint(chat3), &fingerprint(chat));
    // chat2 (2026-12-13): macOS 27.0.1, Xcode's SDK 27.0, ld-27037.1.
    var chat2 = chat3;
    chat2.target = "aarch64-macos.27.0.1...27.0.1-none";
    try testing.expect(!std.mem.eql(u8, &fingerprint(chat3), &fingerprint(chat2)));
    chat2 = chat3;
    chat2.sdk = "27.0";
    try testing.expect(!std.mem.eql(u8, &fingerprint(chat3), &fingerprint(chat2)));
    chat2 = chat3;
    chat2.ld = "27037.1";
    try testing.expect(!std.mem.eql(u8, &fingerprint(chat3), &fingerprint(chat2)));
    var other_v8 = chat3;
    other_v8.engine_files = "2222222222222222222222222222222222222222222222222222222222222222";
    try testing.expect(!std.mem.eql(u8, &fingerprint(chat3), &fingerprint(other_v8)));
    var other_zig = chat3;
    other_zig.zig_sha256 = "3333333333333333333333333333333333333333333333333333333333333333";
    try testing.expect(!std.mem.eql(u8, &fingerprint(chat3), &fingerprint(other_zig)));
    try testing.expectEqualStrings("toolchain=bb55164c8d4d9856 zig_sha=b5e0cf979f1e v8_files=61d71d051ad9 target=aarch64-macos.27.2.1...27.2.1-none sdk=27.2 ld=27106.1 v8_root=- tools_cpu=-", try tokens(a, chat3));
    // The root's name rides along for a copy's check; it is not part of the fingerprint.
    var named = chat3;
    named.engine_root = "15.7.112.43-icu";
    try testing.expectEqualStrings(&fingerprint(chat3), &fingerprint(named));
    try testing.expect(std.mem.endsWith(u8, try tokens(a, named), " v8_root=15.7.112.43-icu tools_cpu=-"));
    // The harness's own CPU rides along too, outside the fingerprint: a copy checks that its destination runs it.
    var harness = named;
    harness.tools_cpu = "apple_m5";
    try testing.expectEqualStrings(&fingerprint(chat3), &fingerprint(harness));
    try testing.expect(std.mem.endsWith(u8, try tokens(a, harness), " tools_cpu=apple_m5"));
}

test "a tree's digest: its files' names and bytes, whatever order they were made in" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = testing.io;
    var tmp = testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    try tmp.dir.createDirPath(io, "one/out/obj");
    try tmp.dir.createDirPath(io, "two/out/obj");
    // The same files, made in two orders.
    try tmp.dir.writeFile(io, .{ .sub_path = "one/out/obj/libv8.a", .data = "v8 archive" });
    try tmp.dir.writeFile(io, .{ .sub_path = "one/include.h", .data = "header" });
    try tmp.dir.writeFile(io, .{ .sub_path = "two/include.h", .data = "header" });
    try tmp.dir.writeFile(io, .{ .sub_path = "two/out/obj/libv8.a", .data = "v8 archive" });
    const one = try tmp.dir.realPathFileAlloc(io, "one", a);
    const two = try tmp.dir.realPathFileAlloc(io, "two", a);
    const d1 = try treeDigest(a, io, one);
    try testing.expectEqualStrings(&d1, &(try treeDigest(a, io, two)));
    try testing.expect(!std.mem.eql(u8, &d1, &@as([64]u8, @splat('0'))));
    // Another byte, or another name: another digest.
    try tmp.dir.writeFile(io, .{ .sub_path = "two/out/obj/libv8.a", .data = "v8 archivf" });
    try testing.expect(!std.mem.eql(u8, &d1, &(try treeDigest(a, io, two))));
    try tmp.dir.writeFile(io, .{ .sub_path = "two/out/obj/libv8.a", .data = "v8 archive" });
    try testing.expectEqualStrings(&d1, &(try treeDigest(a, io, two)));
    try tmp.dir.rename("two/include.h", tmp.dir, "two/include2.h", io);
    try testing.expect(!std.mem.eql(u8, &d1, &(try treeDigest(a, io, two))));
}
