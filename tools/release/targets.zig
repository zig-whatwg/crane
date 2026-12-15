//! The four release targets - the user, 2026-11-26: "releases on github
//! with compilations for macos and linux (probably x86 and aarch64)" - and,
//! for each, where it is built, what `zig build` is told, the floors its
//! binary is held to (tools/release/linkage.zig) and how it is run before it
//! ships. std only (and tools/crane_channel.zig, std only).

const std = @import("std");
const Channel = @import("crane_channel").Channel;

/// The machine a target is built on: the Linux release host (linux-1, which
/// runs the nightly) or the macOS one (`default_mac_host` unless
/// CRANE_MAC_HOST names another, reached over ssh: the macOS SDK, dsymutil
/// and Rosetta are there).
pub const Builder = enum { linux, macos };

/// The macOS builder when CRANE_MAC_HOST is unset: the pool's macos-1
/// (chat.local before the pool's host rename, the user, 2026-12-15).
pub const default_mac_host = "macos-1.local";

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
/// build names the build machine's own macOS (27 on macos-1) and dyld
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
/// name: target, CPU, the channel (which names the binary: crane-nightly
/// for a nightly, tools/crane_channel.zig), the snapshot generator's
/// emulator, the version stamped into the banner.
pub fn zigArgs(allocator: std.mem.Allocator, t: Target, engine_dir: []const u8, channel: Channel, version: []const u8, sha: []const u8) std.mem.Allocator.Error![]const []const u8 {
    var args: std.ArrayList([]const u8) = .empty;
    try args.appendSlice(allocator, &.{
        try std.fmt.allocPrint(allocator, "-Dtarget={s}", .{t.zig_target}),
        try std.fmt.allocPrint(allocator, "-Dcpu={s}", .{t.cpu}),
        try std.fmt.allocPrint(allocator, "-Dv8-dir={s}", .{engine_dir}),
        try std.fmt.allocPrint(allocator, "-Dchannel={t}", .{channel}),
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

/// The arguments `zig build check-cross-links` configures `t` with (lane
/// infra1, queue 244, [ruling infra1-2]): the nightly's own (`zigArgs`) -
/// target, CPU, channel, the snapshot generator's emulator - without what
/// a configure-only check needs not: the V8 archives (the target OS's
/// default set makes the engine ready, and the graph's shape does not
/// depend on their architecture), the version stamp, and the emulator's
/// libc runtimes (a run's, not the configuration's). tools/merge_gate.zig
/// requires the check with these for each target, on its builder's OS,
/// when a lane changes a release build's graph.
pub fn checkArgs(allocator: std.mem.Allocator, t: Target) std.mem.Allocator.Error![]const []const u8 {
    var args: std.ArrayList([]const u8) = .empty;
    try args.appendSlice(allocator, &.{
        try std.fmt.allocPrint(allocator, "-Dtarget={s}", .{t.zig_target}),
        try std.fmt.allocPrint(allocator, "-Dcpu={s}", .{t.cpu}),
        try std.fmt.allocPrint(allocator, "-Dchannel={t}", .{Channel.nightly}),
    });
    switch (t.run) {
        .native => {},
        .rosetta => try args.append(allocator, "-frosetta"),
        .qemu => try args.append(allocator, "-fqemu"),
    }
    return args.toOwnedSlice(allocator);
}

/// The version a build of `tag` stamps: a nightly's date (the binary's
/// name says the channel: `crane-nightly 2026-12-03 (<sha>)`), a release's
/// tag without its `v` (`crane <version> (<sha>)`), which `releaseVersion`
/// has checked is build.zig.zon's.
pub fn versionOf(channel: Channel, tag: []const u8) []const u8 {
    const prefix = "nightly-";
    return switch (channel) {
        .nightly => if (std.mem.startsWith(u8, tag, prefix)) tag[prefix.len..] else tag,
        .release => if (std.mem.startsWith(u8, tag, "v")) tag[1..] else tag,
    };
}

/// The channel a tag publishes on: `v<major>.<minor>.<patch>[-<pre>]` a
/// release (`crane_release release`), `nightly-YYYY-MM-DD` a nightly; null
/// for every other tag (the library's `libcrane-...`, `v8-prebuilt-...`,
/// the toolchain's). `build-target` builds the channel its tag names.
pub fn channelOf(tag: []const u8) ?Channel {
    if (std.mem.startsWith(u8, tag, "nightly-")) {
        const date = tag["nightly-".len..];
        if (date.len != 10 or date[4] != '-' or date[7] != '-') return null;
        for (date, 0..) |c, i| if (i != 4 and i != 7 and !std.ascii.isDigit(c)) return null;
        return .nightly;
    }
    if (tag.len < 2 or tag[0] != 'v' or !std.ascii.isDigit(tag[1])) return null;
    _ = std.SemanticVersion.parse(tag[1..]) catch return null;
    return .release;
}

/// The version a release tag stamps, checked against build.zig.zon's
/// `.version` (`zon`, the file's text): the one version string (the user,
/// 2026-12-15 3:37 AM ET), so a tag can only publish the tree that says
/// it is that version. A development tree - main between releases, its
/// version the next release's `-dev` pre-release (docs/releasing.md
/// "Versions") - is never released: not under its core's tag ("v9.9.0" of
/// a "9.9.0-dev" tree does not match), and not under its own ("v9.9.0-dev").
pub fn releaseVersion(tag: []const u8, zon: []const u8) error{ NotAReleaseTag, NoVersion, VersionMismatch, DevelopmentVersion }![]const u8 {
    if (channelOf(tag) != .release) return error.NotAReleaseTag;
    const version = versionOf(.release, tag);
    const key = ".version = \"";
    const at = std.mem.indexOf(u8, zon, key) orelse return error.NoVersion;
    const start = at + key.len;
    const end = std.mem.indexOfScalarPos(u8, zon, start, '"') orelse return error.NoVersion;
    if (!std.mem.eql(u8, zon[start..end], version)) return error.VersionMismatch;
    if (isDevelopmentVersion(version)) return error.DevelopmentVersion;
    return version;
}

/// Whether `version` (a semantic version) is a development tree's: its
/// pre-release's first identifier is `dev` ("9.9.0-dev", "9.9.0-dev.2"). A
/// release candidate's ("9.8.7-rc.1") is a release's own.
pub fn isDevelopmentVersion(version: []const u8) bool {
    const parsed = std.SemanticVersion.parse(version) catch return false;
    const pre = parsed.pre orelse return false;
    const first = pre[0 .. std.mem.indexOfScalar(u8, pre, '.') orelse pre.len];
    return std.mem.eql(u8, first, "dev");
}

/// The commit `git ls-remote <remote> refs/tags/<tag>*` says the tag names:
/// an annotated tag's peeled line (`refs/tags/<tag>^{}`) when there is one,
/// else the tag's own line; null when the tag is not there.
pub fn tagCommit(ls_remote: []const u8, tag: []const u8) ?[]const u8 {
    var direct: ?[]const u8 = null;
    var lines = std.mem.splitScalar(u8, ls_remote, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        const tab = std.mem.indexOfScalar(u8, line, '\t') orelse continue;
        const sha = line[0..tab];
        const ref = line[tab + 1 ..];
        if (!std.mem.startsWith(u8, ref, "refs/tags/")) continue;
        const name = ref["refs/tags/".len..];
        if (std.mem.endsWith(u8, name, "^{}") and std.mem.eql(u8, name[0 .. name.len - 3], tag)) return sha;
        if (std.mem.eql(u8, name, tag)) direct = sha;
    }
    return direct;
}

/// Where a release is built from when CRANE_RELEASE_ROOT does not say:
/// a directory the release host's user owns (made once, by root:
/// `sudo install -d -o <user> /opt/crane`), named for nothing on the
/// machine.
pub const default_root = "/opt/crane";

/// The neutral root a release is built under (the user, 2026-12-02, of the
/// builder paths in the shipped binaries: "strip them"). A compiler records
/// the directories it compiles in, and Zig 0.17 has no prefix map: its
/// LLVM backend writes every source directory as an absolute path - the
/// compile unit's directory is the working directory as getcwd() gives it
/// (src/codegen/llvm.zig, `getDebugFile` and `toAbsolute`; its own comment
/// calls that "totally wrong"), and the zig lib directory and the caches as
/// they were given, resolved lexically (lib/std/zig.zig, `resolvePath`:
/// links are not followed). Chromium makes its C++ debug information
/// independent of the checkout with `-fdebug-compilation-dir=.` and
/// relative paths (build/config/compiler/BUILD.gn,
/// `strip_absolute_paths_from_debug_symbols`); Zig code has no such flag,
/// so the release is built from a root that names no machine instead:
///   - `src`: the release checkout, a real directory - the working
///     directory of every compile;
///   - `zig-lib`: a link to the pinned toolchain's lib directory, handed to
///     zig as ZIG_LIB_DIR (`zig build` takes no --zig-lib-dir; it passes
///     the path on to every compile as given);
///   - `v8`: a link to the V8 archives (-Dv8-dir), whose headers clang
///     records by the path it was given;
///   - `cache` and `zig-global-cache`: Zig caches of the release's own. A
///     cache key does not hold the working directory, so a cache another
///     checkout filled hands back objects that name it: the 2026-12-01
///     nightly's libunwind and glibc start files named two pool mirrors.
pub const Root = struct {
    src: []const u8,
    zig_lib: []const u8,
    engine_link: []const u8,
    engine_root: []const u8,
    caches: []const u8,
    global_cache: []const u8,

    pub fn init(allocator: std.mem.Allocator, root: []const u8, engine_version: []const u8) std.mem.Allocator.Error!Root {
        const base = std.mem.trimEnd(u8, root, "/");
        const engine_link = try std.fmt.allocPrint(allocator, "{s}/v8", .{base});
        return .{
            .src = try std.fmt.allocPrint(allocator, "{s}/src", .{base}),
            .zig_lib = try std.fmt.allocPrint(allocator, "{s}/zig-lib", .{base}),
            .engine_link = engine_link,
            .engine_root = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ engine_link, engine_version }),
            .caches = try std.fmt.allocPrint(allocator, "{s}/cache", .{base}),
            .global_cache = try std.fmt.allocPrint(allocator, "{s}/zig-global-cache", .{base}),
        };
    }

    /// The `env ...` prefix of every zig command a release runs: the root's
    /// lib directory and global cache. The pool's zig shim keeps both.
    pub fn zigEnv(r: Root, allocator: std.mem.Allocator) std.mem.Allocator.Error![]const []const u8 {
        const env = try allocator.alloc([]const u8, 3);
        env[0] = "env";
        env[1] = try std.fmt.allocPrint(allocator, "ZIG_LIB_DIR={s}", .{r.zig_lib});
        env[2] = try std.fmt.allocPrint(allocator, "ZIG_GLOBAL_CACHE_DIR={s}", .{r.global_cache});
        return env;
    }
};

/// Makes the root ready to build in: its `zig-lib` link to the toolchain's
/// lib directory `lib_dir` and its `v8` link to the archives' directory
/// `engine_dir`, each to an absolute path (a relative one would be read from
/// the root, not from where the run started: error.RelativeLinkTarget), then
/// its caches. `log.line(fmt, args)` names each link it makes or changes.
/// A dry run prepares the root as the nightly does (lane drain1): it builds
/// exactly as the nightly does, and on a fresh root - a Linux pool host's
/// first dry run - nothing else makes the links.
pub fn prepareRoot(io: std.Io, r: Root, lib_dir: []const u8, engine_dir: []const u8, log: anytype) !void {
    for ([_][2][]const u8{ .{ r.zig_lib, lib_dir }, .{ r.engine_link, engine_dir } }) |link| {
        if (!std.fs.path.isAbsolute(link[1])) {
            log.line("crane_release: {s} would link to the relative path {s}: refused", .{ link[0], link[1] });
            return error.RelativeLinkTarget;
        }
        var buffer: [std.fs.max_path_bytes]u8 = undefined;
        if (std.Io.Dir.cwd().readLink(io, link[0], &buffer)) |n| {
            if (std.mem.eql(u8, buffer[0..n], link[1])) continue;
        } else |_| {}
        log.line("release root: {s} -> {s}", .{ link[0], link[1] });
        try std.Io.Dir.cwd().symLinkAtomic(io, link[1], link[0], .{ .is_directory = true });
    }
    try std.Io.Dir.cwd().createDirPath(io, r.caches);
    try std.Io.Dir.cwd().createDirPath(io, r.global_cache);
}

/// The toolchain's lib directory in `zig env`'s output (a ZON struct whose
/// `.lib_dir` is a string), or null.
pub fn libDirFromZigEnv(text: []const u8) ?[]const u8 {
    const key = ".lib_dir = \"";
    const start = (std.mem.find(u8, text, key) orelse return null) + key.len;
    const end = std.mem.findScalarPos(u8, text, start, '"') orelse return null;
    return text[start..end];
}

/// `lib_dir` as an absolute path: `zig env` prints a lib directory under its
/// working directory relative to it (lib/std/zig.zig, `resolvePath`: "in
/// cwd; extract sub path"; "" for the working directory itself), so it is
/// joined to `cwd`, the absolute working directory `zig env` ran in. The
/// 2026-12-03 nightly ran from the home, which holds the toolchain, and
/// linked /opt/crane/zig-lib to "crane-toolchains/...": a dangling link.
pub fn absoluteLibDir(allocator: std.mem.Allocator, cwd: []const u8, lib_dir: []const u8) std.mem.Allocator.Error![]const u8 {
    if (std.fs.path.isAbsolute(lib_dir)) return lib_dir;
    if (lib_dir.len == 0) return cwd;
    return std.fs.path.join(allocator, &.{ cwd, lib_dir });
}

/// The Linux release host's llvm-objcopy, which strips the program
/// (tools/release/main.zig, stripBinary; [ruling infra1-13]): its major
/// version is part of the release's inputs, so moving to another is a
/// deliberate change here, never a host upgrade the nightly follows silently.
pub const llvm_objcopy_major: u32 = 21;

/// The major version in `llvm-objcopy --version`'s answer ("... LLVM version
/// 21.1.8"); null when it names none.
pub fn llvmMajor(version_text: []const u8) ?u32 {
    const key = "LLVM version ";
    const at = std.mem.indexOf(u8, version_text, key) orelse return null;
    const rest = version_text[at + key.len ..];
    const end = std.mem.indexOfNone(u8, rest, "0123456789") orelse rest.len;
    if (end == 0) return null;
    return std.fmt.parseUnsigned(u32, rest[0..end], 10) catch null;
}
