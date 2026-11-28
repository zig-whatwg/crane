//! The four release targets - the user, 2026-11-26: "releases on github
//! with compilations for macos and linux (probably x86 and aarch64)" - and,
//! for each, where it is built, what `zig build` is told, the floors its
//! binary is held to (tools/release/linkage.zig) and how it is run before it
//! ships. std only.

const std = @import("std");

/// The machine a target is built on: the Linux release host (server1, which
/// runs the nightly) or the macOS one (chat.local, reached over ssh: the
/// macOS SDK, dsymutil and Rosetta are there).
pub const Builder = enum { linux, macos };

/// How a target's binary is run on its builder before it ships: on the
/// builder's own CPU, under Rosetta 2 (an x86_64 macOS binary on Apple
/// silicon: real execution of the shipped file), or under qemu-user (an
/// aarch64 Linux binary on x86_64), with the target's C library from
/// `<libc_runtimes>/<arch>-linux-gnu` (Ubuntu's libc6-arm64-cross).
pub const Run = enum { native, rosetta, qemu };

/// Chromium's Debian Bullseye sysroot's glibc, which both Linux V8 archives
/// are compiled against (scripts/build-v8-15.7.sh LINUX_GLIBC_FLOOR): the
/// oldest glibc a Linux release starts on - Ubuntu 20.04, Debian 11, RHEL 9
/// and newer.
pub const glibc_floor = "2.31";

/// The oldest macOS a macOS release says it runs on (LC_BUILD_VERSION
/// minos), which `-Dtarget=<arch>-macos.<floor>` gives it. Without it a
/// build names the build machine's own macOS (27 on chat.local) and dyld
/// refuses it on every older one.
pub const macos_floor = "13.0";

pub const Target = struct {
    /// The asset name's part: crane-<tag>-<name>.tar.gz.
    name: []const u8,
    builder: Builder,
    /// `-Dtarget` for `zig build`.
    zig_target: []const u8,
    /// `-Dcpu`: the published consoles' CPU (the user: apple_m1 on Apple
    /// silicon, never native), else the architecture's baseline.
    cpu: []const u8,
    run: Run,
    /// Where qemu-user finds the target's C library: the directory holding
    /// `<arch>-linux-gnu/` (the build runner's --libc-runtimes; qemu-aarch64
    /// -L <dir>/aarch64-linux-gnu).
    libc_runtimes: ?[]const u8 = null,

    /// The target's C library for qemu-user (QEMU_LD_PREFIX, or `qemu -L`):
    /// `<libc_runtimes>/<arch>-linux-gnu`.
    pub fn qemuLdPrefix(t: Target, allocator: std.mem.Allocator) ![]const u8 {
        const root = t.libc_runtimes orelse return error.NoLibcRuntimes;
        const arch = t.zig_target[0..std.mem.indexOfScalar(u8, t.zig_target, '-').?];
        return std.fmt.allocPrint(allocator, "{s}/{s}-linux-gnu", .{ root, arch });
    }

    /// The floors `release_linkage` holds the binary to.
    pub fn glibcFloor(t: Target) ?[]const u8 {
        return if (t.builder == .linux) glibc_floor else null;
    }
    pub fn macosFloor(t: Target) ?[]const u8 {
        return if (t.builder == .macos) macos_floor else null;
    }
};

pub const all = [_]Target{
    .{ .name = "linux-x86_64", .builder = .linux, .zig_target = "x86_64-linux-gnu." ++ glibc_floor, .cpu = "baseline", .run = .native },
    .{ .name = "linux-arm64", .builder = .linux, .zig_target = "aarch64-linux-gnu." ++ glibc_floor, .cpu = "baseline", .run = .qemu, .libc_runtimes = "/usr" },
    .{ .name = "macos-arm64", .builder = .macos, .zig_target = "aarch64-macos." ++ macos_floor, .cpu = "apple_m1", .run = .native },
    .{ .name = "macos-x86_64", .builder = .macos, .zig_target = "x86_64-macos." ++ macos_floor, .cpu = "baseline", .run = .rosetta },
};

pub fn byName(name: []const u8) ?Target {
    for (all) |t| if (std.mem.eql(u8, t.name, name)) return t;
    return null;
}

/// The V8 archive directory a target links, under the release host's V8
/// root (~/crane-release-assets/v8/<version>/<name>-static).
pub fn engineDir(buffer: []u8, engine_root: []const u8, t: Target) std.fmt.BufPrintError![]const u8 {
    return std.fmt.bufPrint(buffer, "{s}/{s}-static", .{ engine_root, t.name });
}

/// The `zig build` arguments of a release build of `t`, after the step
/// name: target, CPU, the snapshot generator's emulator, the version
/// stamped into the banner.
pub fn zigArgs(allocator: std.mem.Allocator, t: Target, engine_dir: []const u8, version: []const u8, sha: []const u8) std.mem.Allocator.Error![]const []const u8 {
    var args: std.ArrayList([]const u8) = .empty;
    try args.appendSlice(allocator, &.{
        try std.fmt.allocPrint(allocator, "-Dtarget={s}", .{t.zig_target}),
        try std.fmt.allocPrint(allocator, "-Dcpu={s}", .{t.cpu}),
        try std.fmt.allocPrint(allocator, "-Dv8-dir={s}", .{engine_dir}),
        try std.fmt.allocPrint(allocator, "-Dcrane-version={s}", .{version}),
        try std.fmt.allocPrint(allocator, "-Dcrane-git-sha={s}", .{sha}),
    });
    // The snapshot generator is built for the target and run on the
    // builder, as the binary is run (engine_build.zig addStartupData).
    switch (t.run) {
        .native => {},
        .rosetta => try args.append(allocator, "-frosetta"),
        .qemu => {
            try args.append(allocator, "-fqemu");
            if (t.libc_runtimes) |root| {
                try args.append(allocator, "--libc-runtimes");
                try args.append(allocator, root);
            }
        },
    }
    return args.toOwnedSlice(allocator);
}
