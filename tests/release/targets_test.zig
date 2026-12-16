//! tools/release/targets.zig: the four release targets, their floors and
//! the release build's arguments.

const std = @import("std");
const testing = std.testing;
const targets = @import("release_targets");
const Channel = @import("crane_channel").Channel;

test "four targets, each built where its SDK and runner are, each with its floor" {
    try testing.expectEqual(@as(usize, 4), targets.all.len);
    const linux_x64 = targets.byName("linux-x86_64").?;
    try testing.expectEqual(targets.Builder.linux, linux_x64.builder);
    try testing.expectEqualStrings("x86_64-linux-gnu.2.31", linux_x64.zig_target);
    try testing.expectEqualStrings("2.31", linux_x64.glibcFloor().?);
    try testing.expectEqual(@as(?[]const u8, null), linux_x64.macosFloor());

    const linux_arm = targets.byName("linux-arm64").?;
    try testing.expectEqualStrings("aarch64-linux-gnu.2.31", linux_arm.zig_target);
    try testing.expectEqual(targets.Run.qemu, linux_arm.run);
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    // Ubuntu's libc6-arm64-cross: /usr/aarch64-linux-gnu/lib/ld-linux-aarch64.so.1.
    try testing.expectEqualStrings("/usr/aarch64-linux-gnu", try linux_arm.qemuLdPrefix(arena.allocator()));

    const mac_arm = targets.byName("macos-arm64").?;
    try testing.expectEqual(targets.Builder.macos, mac_arm.builder);
    // The published consoles' CPU (the user): apple_m1, never native.
    try testing.expectEqualStrings("apple_m1", mac_arm.cpu);
    try testing.expectEqualStrings("aarch64-macos.13.0", mac_arm.zig_target);
    try testing.expectEqualStrings("13.0", mac_arm.macosFloor().?);

    const mac_x64 = targets.byName("macos-x86_64").?;
    try testing.expectEqual(targets.Run.rosetta, mac_x64.run);
    try testing.expectEqual(@as(?targets.Target, null), targets.byName("windows-x86_64"));
}

test "every target names its OS version: none builds for the build machine's own" {
    for (targets.all) |t| {
        // <arch>-<os>.<version>[-<abi>.<version>]: the OS (or glibc) is
        // pinned, so the binary does not inherit the builder's.
        try testing.expect(std.mem.indexOfScalar(u8, t.zig_target, '.') != null);
    }
}

test "the build arguments name the target, CPU, V8, the channel, the stamp and the generator's emulator" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const arm = try targets.zigArgs(a, targets.byName("linux-arm64").?, "/v8/linux-arm64-static", .nightly, "2026-11-28", "abc123def");
    const want = [_][]const u8{
        "-Dtarget=aarch64-linux-gnu.2.31",
        "-Dcpu=baseline",
        "-Dv8-dir=/v8/linux-arm64-static",
        "-Dchannel=nightly",
        "-Dcrane-version=2026-11-28",
        "-Dcrane-git-sha=abc123def",
        "-fqemu",
        "--libc-runtimes",
        "/usr",
    };
    try testing.expectEqual(want.len, arm.len);
    for (want, arm) |w, got| try testing.expectEqualStrings(w, got);

    const mac = try targets.zigArgs(a, targets.byName("macos-x86_64").?, "/v8/macos-x86_64-static", .nightly, "v", "s");
    try testing.expectEqualStrings("-frosetta", mac[mac.len - 1]);
    const native = try targets.zigArgs(a, targets.byName("macos-arm64").?, "/v8", .nightly, "v", "s");
    try testing.expectEqual(@as(usize, 6), native.len);
    const release = try targets.zigArgs(a, targets.byName("macos-arm64").?, "/v8", .release, "9.8.7", "s");
    try testing.expectEqualStrings("-Dchannel=release", release[3]);

    var buffer: [256]u8 = undefined;
    try testing.expectEqualStrings("/r/v8/15.7.112.43/linux-x86_64-static", try targets.engineDir(&buffer, "/r/v8/15.7.112.43", targets.byName("linux-x86_64").?));
}

test "the graph check's arguments: the nightly's own, but for the archives and the stamp (queue 244)" {
    // `zig build check-cross-links` configures each release target as the
    // nightly builds it - target, CPU, channel, the generator's emulator -
    // and compiles nothing, so neither the V8 archives (the target OS's
    // default set makes the engine ready) nor the version stamp matter.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    for (targets.all) |t| {
        const check = try targets.checkArgs(a, t);
        const full = try targets.zigArgs(a, t, "/v8", .nightly, "v", "s");
        var kept: usize = 0;
        for (full) |arg| {
            const per_build = std.mem.startsWith(u8, arg, "-Dv8-dir=") or std.mem.startsWith(u8, arg, "-Dcrane-version=") or std.mem.startsWith(u8, arg, "-Dcrane-git-sha=") or std.mem.eql(u8, arg, "--libc-runtimes") or std.mem.eql(u8, arg, "/usr");
            if (per_build) continue;
            try testing.expectEqualStrings(arg, check[kept]);
            kept += 1;
        }
        try testing.expectEqual(kept, check.len);
    }
    const cross = try targets.checkArgs(a, targets.byName("macos-x86_64").?);
    try testing.expectEqual(@as(usize, 4), cross.len);
    try testing.expectEqualStrings("-Dtarget=x86_64-macos.13.0", cross[0]);
    try testing.expectEqualStrings("-Dcpu=baseline", cross[1]);
    try testing.expectEqualStrings("-Dchannel=nightly", cross[2]);
    try testing.expectEqualStrings("-frosetta", cross[3]);
}

test "a release builds under one neutral root: the checkout, the toolchain's lib, V8, and caches of its own" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqualStrings("/opt/crane", targets.default_root);
    const root = try targets.Root.init(a, "/opt/crane/", "15.7.112.43");
    // The checkout is the build's working directory, so it is a real
    // directory there; the rest may be links to where the files live.
    try testing.expectEqualStrings("/opt/crane/src", root.src);
    try testing.expectEqualStrings("/opt/crane/zig-lib", root.zig_lib);
    try testing.expectEqualStrings("/opt/crane/v8", root.engine_link);
    try testing.expectEqualStrings("/opt/crane/v8/15.7.112.43", root.engine_root);
    try testing.expectEqualStrings("/opt/crane/cache", root.caches);
    try testing.expectEqualStrings("/opt/crane/zig-global-cache", root.global_cache);

    // Every zig the release runs is told the root's lib directory and global
    // cache, by environment: `zig build` takes no --zig-lib-dir.
    const env = try root.zigEnv(a);
    const want = [_][]const u8{ "env", "ZIG_LIB_DIR=/opt/crane/zig-lib", "ZIG_GLOBAL_CACHE_DIR=/opt/crane/zig-global-cache" };
    try testing.expectEqual(want.len, env.len);
    for (want, env) |w, got| try testing.expectEqualStrings(w, got);
}

test "the toolchain's lib directory is read from `zig env`" {
    const text =
        \\.{
        \\    .zig_exe = "/home/builder/crane-toolchains/zig-0.17.1-dev+77c319a0f0/bin/zig",
        \\    .lib_dir = "/home/builder/crane-toolchains/zig-0.17.1-dev+77c319a0f0/lib/zig",
        \\    .std_dir = "/home/builder/crane-toolchains/zig-0.17.1-dev+77c319a0f0/lib/zig/std",
        \\    .version = "0.17.1-dev+77c319a0f0",
        \\}
    ;
    try testing.expectEqualStrings("/home/builder/crane-toolchains/zig-0.17.1-dev+77c319a0f0/lib/zig", targets.libDirFromZigEnv(text).?);
    try testing.expectEqual(@as(?[]const u8, null), targets.libDirFromZigEnv(".{ .version = \"0.17.1\" }"));
    try testing.expectEqual(@as(?[]const u8, null), targets.libDirFromZigEnv(".{ .lib_dir = \"unterminated"));
}

test "a lib directory `zig env` prints relative to its working directory is made absolute against it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // Run with the home as its working directory (the systemd unit), zig
    // prints the lib directory under it relative (lib/std/zig.zig,
    // resolvePath): the nightly of 2026-12-03 linked
    // /opt/crane/zig-lib -> "crane-toolchains/...", a dangling link.
    try testing.expectEqualStrings(
        "/home/builder/crane-toolchains/zig-0.17.1-dev+77c319a0f0/lib/zig",
        try targets.absoluteLibDir(a, "/home/builder", "crane-toolchains/zig-0.17.1-dev+77c319a0f0/lib/zig"),
    );
    // An absolute one is kept as it is.
    try testing.expectEqualStrings("/opt/zig/lib/zig", try targets.absoluteLibDir(a, "/home/builder", "/opt/zig/lib/zig"));
    // The working directory itself ("" from zig's resolvePath).
    try testing.expectEqualStrings("/home/builder/zig/lib", try targets.absoluteLibDir(a, "/home/builder/zig/lib", ""));
}

test "a nightly's version is its tag's date: the binary's name says the channel (crane-nightly 2026-12-03)" {
    try testing.expectEqualStrings("2026-12-03", targets.versionOf(.nightly, "nightly-2026-12-03"));
    try testing.expectEqualStrings("nightly", Channel.nightly.binaryName()["crane-".len..]);
}

test "a release's version is its tag without the v: crane 9.8.7, never crane v9.8.7" {
    try testing.expectEqualStrings("9.8.7", targets.versionOf(.release, "v9.8.7"));
    try testing.expectEqualStrings("9.8.7-rc.1", targets.versionOf(.release, "v9.8.7-rc.1"));
}

test "the Linux host's llvm-objcopy: its major version, read from --version, must be the recorded one ([ruling infra1-13])" {
    try testing.expectEqual(@as(u32, 21), targets.llvm_objcopy_major);
    try testing.expectEqual(@as(?u32, 21), targets.llvmMajor("llvm-objcopy, compatible with GNU objcopy\nUbuntu LLVM version 21.1.8\n  Optimized build.\n"));
    try testing.expectEqual(@as(?u32, 18), targets.llvmMajor("Homebrew LLVM version 18.1.0\n"));
    try testing.expectEqual(@as(?u32, null), targets.llvmMajor("llvm-objcopy, compatible with GNU objcopy\n"));
    try testing.expectEqual(@as(?u32, null), targets.llvmMajor("LLVM version x.1"));
}

/// A log that keeps the lines `prepareRoot` names.
const RootLog = struct {
    lines: std.ArrayList([]const u8) = .empty,
    arena: std.mem.Allocator,

    pub fn line(l: *RootLog, comptime fmt: []const u8, args: anytype) void {
        l.lines.append(l.arena, std.fmt.allocPrint(l.arena, fmt, args) catch return) catch return;
    }
};

test "a dry run makes a fresh release root as the nightly does: both links and the caches" {
    // Lane drain1 ([ruling drain1-5]): a dry run may now take any Linux pool
    // host, and on a fresh root (server2's /opt/crane, 2026-12-09) the dry
    // run made neither link nor cache - it only named them - so its first
    // build found no zig-lib and no v8 there. A dry run builds exactly as the
    // nightly does; only GitHub is left alone.
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const base = try tmp.dir.realPathFileAlloc(testing.io, ".", a);
    try tmp.dir.createDirPath(testing.io, "opt-crane");
    try tmp.dir.createDirPath(testing.io, "toolchain/lib/zig");
    try tmp.dir.createDirPath(testing.io, "assets/v8");
    const root = try targets.Root.init(a, try std.fs.path.join(a, &.{ base, "opt-crane" }), "15.7.112.43");
    const lib_dir = try std.fs.path.join(a, &.{ base, "toolchain/lib/zig" });
    const engine_dir = try std.fs.path.join(a, &.{ base, "assets/v8" });
    var log: RootLog = .{ .arena = a };
    try targets.prepareRoot(testing.io, root, lib_dir, engine_dir, &log);
    var buffer: [std.fs.max_path_bytes]u8 = undefined;
    const n_lib = try std.Io.Dir.cwd().readLink(testing.io, root.zig_lib, &buffer);
    try testing.expectEqualStrings(lib_dir, buffer[0..n_lib]);
    const n_engine = try std.Io.Dir.cwd().readLink(testing.io, root.engine_link, &buffer);
    try testing.expectEqualStrings(engine_dir, buffer[0..n_engine]);
    try std.Io.Dir.cwd().access(testing.io, root.caches, .{});
    try std.Io.Dir.cwd().access(testing.io, root.global_cache, .{});
    try testing.expectEqual(@as(usize, 2), log.lines.items.len);
    // A second run finds both links right and names neither.
    log.lines.clearRetainingCapacity();
    try targets.prepareRoot(testing.io, root, lib_dir, engine_dir, &log);
    try testing.expectEqual(@as(usize, 0), log.lines.items.len);
    // A relative target is refused: the link would be read from the root.
    try testing.expectError(error.RelativeLinkTarget, targets.prepareRoot(testing.io, root, "toolchain/lib/zig", engine_dir, &log));
}

test "a tag's channel: v<semver> is a release, nightly-YYYY-MM-DD a nightly, anything else neither" {
    try testing.expectEqual(@as(?Channel, .release), targets.channelOf("v9.8.7"));
    try testing.expectEqual(@as(?Channel, .release), targets.channelOf("v9.8.7-rc.1"));
    try testing.expectEqual(@as(?Channel, .nightly), targets.channelOf("nightly-2026-12-03"));
    try testing.expectEqual(@as(?Channel, null), targets.channelOf("9.8.7"));
    try testing.expectEqual(@as(?Channel, null), targets.channelOf("v9.8"));
    try testing.expectEqual(@as(?Channel, null), targets.channelOf("libcrane-v9.8.7"));
    try testing.expectEqual(@as(?Channel, null), targets.channelOf("v8-prebuilt-15.7.112.43"));
}

test "a release tag must name build.zig.zon's version: v9.8.7 of a 9.8.7 tree, nothing else" {
    const zon =
        \\.{
        \\    .name = .crane,
        \\    .version = "9.8.7",
        \\    .minimum_zig_version = "0.17.0",
        \\}
    ;
    try testing.expectEqualStrings("9.8.7", try targets.releaseVersion("v9.8.7", zon));
    try testing.expectError(error.VersionMismatch, targets.releaseVersion("v9.8.8", zon));
    try testing.expectError(error.NotAReleaseTag, targets.releaseVersion("nightly-2026-12-03", zon));
    try testing.expectError(error.NoVersion, targets.releaseVersion("v9.8.7", ".{ .name = .crane, .minimum_zig_version = \"9.8.7\" }"));
    // A development tree (its version a pre-release) is never released under its core.
    try testing.expectError(error.VersionMismatch, targets.releaseVersion("v9.9.0", ".{ .version = \"9.9.0-dev\" }"));
}

test "a development tree is never released, not even under its own -dev tag; a release candidate is" {
    // Main's build.zig.zon between releases is the next release's `-dev`
    // pre-release (docs/releasing.md "Versions"): `crane_release release
    // v9.9.0-dev` names the tree's version exactly, and must still refuse.
    try testing.expectError(error.DevelopmentVersion, targets.releaseVersion("v9.9.0-dev", ".{ .version = \"9.9.0-dev\" }"));
    try testing.expectError(error.DevelopmentVersion, targets.releaseVersion("v9.9.0-dev.2", ".{ .version = \"9.9.0-dev.2\" }"));
    // Any other pre-release is a release's own (channelOf takes v9.8.7-rc.1).
    try testing.expectEqualStrings("9.8.7-rc.1", try targets.releaseVersion("v9.8.7-rc.1", ".{ .version = \"9.8.7-rc.1\" }"));
    try testing.expectEqualStrings("9.8.7-devtools.1", try targets.releaseVersion("v9.8.7-devtools.1", ".{ .version = \"9.8.7-devtools.1\" }"));
}

test "the commit a remote tag names: an annotated tag's peeled line wins, and only that tag's" {
    const annotated = "1111111111111111111111111111111111111111\trefs/tags/v9.8.7\n2222222222222222222222222222222222222222\trefs/tags/v9.8.7^{}\n";
    try testing.expectEqualStrings("2222222222222222222222222222222222222222", targets.tagCommit(annotated, "v9.8.7").?);
    const lightweight = "3333333333333333333333333333333333333333\trefs/tags/v9.8.7\n";
    try testing.expectEqualStrings("3333333333333333333333333333333333333333", targets.tagCommit(lightweight, "v9.8.7").?);
    try testing.expect(targets.tagCommit("", "v9.8.7") == null);
    try testing.expect(targets.tagCommit("4444444444444444444444444444444444444444\trefs/tags/v9.8.70\n", "v9.8.7") == null);
}

test "a release build is told the full commit, which CDP's Browser.getVersion revision states" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const full = "0123456789abcdef0123456789abcdef01234567";
    const args = try targets.zigArgs(a, targets.byName("linux-x86_64").?, "/v8", .release, "9.8.7", full);
    var found = false;
    for (args) |arg| {
        if (std.mem.eql(u8, arg, "-Dcrane-git-sha=" ++ full)) found = true;
    }
    try testing.expect(found);
}

test "the macOS builder's default host is macos-1.local, chat.local before the pool's host rename (the user, 2026-12-15)" {
    try testing.expectEqualStrings("macos-1.local", targets.default_mac_host);
}
