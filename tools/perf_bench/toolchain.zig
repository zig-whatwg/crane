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
//!   toolchain=<16 hex> zig_sha=<12 hex> v8_files=<12 hex> target=<zig's> sdk=<v|-> ld=<v|->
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
    v8_files: []const u8,
    /// macOS: `xcrun --show-sdk-version`; "-" elsewhere.
    sdk: []const u8,
    /// macOS: the linker's version (`ld -v`); "-" elsewhere.
    ld: []const u8,
};

/// The fingerprint: the first 16 hex digits of the SHA-256 of the inputs, one
/// `name=value` line each.
pub fn fingerprint(in: Inputs) [16]u8 {
    _ = in;
    return @splat('0');
}

/// The BUILD_INFO tokens the freeze writes (one line, no spaces in a value).
pub fn tokens(arena: Allocator, in: Inputs) Allocator.Error![]const u8 {
    _ = arena;
    _ = in;
    return "";
}

/// A string field of `zig env`'s output (ZON): `.<name> = "<value>",`.
pub fn zigEnvField(text: []const u8, name: []const u8) ?[]const u8 {
    _ = text;
    _ = name;
    return null;
}

/// ld64's version from `ld -v`: "@(#)PROGRAM:ld PROJECT:ld-27106.1" is 27106.1.
pub fn ldVersion(text: []const u8) ?[]const u8 {
    _ = text;
    return null;
}

/// The digest (64 hex) of a directory tree: the SHA-256 of one
/// "<path>\x00<sha256 of the file>\n" line per file, the paths relative to
/// `dir_path` and sorted - the files' bytes and names, whatever order the
/// file system lists them in.
pub fn treeDigest(arena: Allocator, io: Io, dir_path: []const u8) ![64]u8 {
    _ = arena;
    _ = io;
    _ = dir_path;
    return @splat('0');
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
        .v8_files = "61d71d051ad9c81d111111111111111111111111111111111111111111111111",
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
    other_v8.v8_files = "2222222222222222222222222222222222222222222222222222222222222222";
    try testing.expect(!std.mem.eql(u8, &fingerprint(chat3), &fingerprint(other_v8)));
    var other_zig = chat3;
    other_zig.zig_sha256 = "3333333333333333333333333333333333333333333333333333333333333333";
    try testing.expect(!std.mem.eql(u8, &fingerprint(chat3), &fingerprint(other_zig)));
    try testing.expectEqualStrings("toolchain=bb55164c8d4d9856 zig_sha=b5e0cf979f1e v8_files=61d71d051ad9 target=aarch64-macos.27.2.1...27.2.1-none sdk=27.2 ld=27106.1", try tokens(a, chat3));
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
