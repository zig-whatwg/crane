//! tools/release/notes.zig: the published nightly text (NOTES.md, the
//! per-target summary, BUILD_INFO.txt) never names the machine that built it
//! (the user, 2026-12-01: "I don't want the nightly or any build release
//! notes to identify which machine built what, that could be an attack
//! vector").

const std = @import("std");
const testing = std.testing;
const notes = @import("release_notes");

/// Strings a published text must never carry: a fake builder's identity.
const forbidden = [_][]const u8{ "server1", "chat.local", "chat2", "localdomain", "Ubuntu", "26.04", "27.2", "arm64)", "ran here", "Gathered", "built_on", "built on", "hostname" };

fn expectClean(text: []const u8) !void {
    for (forbidden) |needle| {
        if (std.mem.indexOf(u8, text, needle) != null) {
            std.debug.print("published text names '{s}':\n{s}\n", .{ needle, text });
            return error.NamesTheBuilder;
        }
    }
}

test "releases publish to crane-casa/crane, the organization's name since 2026-12-17" {
    // The release tool's `gh release` calls, every release body's links and the
    // installer line all read this slug: github.com/zig-whatwg only redirects
    // here, and only until another account takes that name.
    try testing.expectEqualStrings("crane-casa/crane", notes.repo_slug);
}

test "the per-target summary says the floor, system libraries and how the binary was smoke-tested, with no host" {
    const a = testing.allocator;
    const native = try notes.summaryLine(a, false, "glibc 2.31+", .native);
    defer a.free(native);
    try testing.expectEqualStrings("built; runs on glibc 2.31+; loads system libraries only; smoke-tested natively", native);
    try expectClean(native);

    const rosetta = try notes.summaryLine(a, true, "macOS 13.0+", .rosetta);
    defer a.free(rosetta);
    try testing.expectEqualStrings("cross-compiled; runs on macOS 13.0+; loads system libraries only; smoke-tested under emulation (Rosetta 2)", rosetta);
    try expectClean(rosetta);

    const qemu = try notes.summaryLine(a, true, "glibc 2.31+", .qemu);
    defer a.free(qemu);
    try testing.expectEqualStrings("cross-compiled; runs on glibc 2.31+; loads system libraries only; smoke-tested under emulation (qemu-aarch64)", qemu);

    const skipped = try notes.summaryLine(a, true, "glibc 2.31+", .not_run);
    defer a.free(skipped);
    try testing.expectEqualStrings("cross-compiled; runs on glibc 2.31+; loads system libraries only; not smoke-tested (no arm64 C library for emulation)", skipped);
    try expectClean(skipped);
}

test "BUILD_INFO.txt carries the target, commit, tools and floors and no builder line" {
    const a = testing.allocator;
    const text = try notes.buildInfo(a, .{
        .target = "linux-x86_64",
        .tag = "nightly-2026-12-01",
        .commit = "abc123def",
        .zig = "0.17.1-dev+77c319a0f0",
        .v8 = "V8 15.7.112.43 (0123456789abcdef)",
        .floor = "glibc 2.31+",
        .linkage = "linkage: ELF, 3 libraries: libc.so.6",
        .smoke = .native,
        .summary = "built; runs on glibc 2.31+; loads system libraries only; smoke-tested natively",
    });
    defer a.free(text);
    try testing.expectEqualStrings(
        \\target=linux-x86_64
        \\tag=nightly-2026-12-01
        \\commit=abc123def
        \\zig=0.17.1-dev+77c319a0f0
        \\v8=V8 15.7.112.43 (0123456789abcdef)
        \\floor=glibc 2.31+
        \\linkage=linkage: ELF, 3 libraries: libc.so.6
        \\smoke=smoke-tested natively
        \\summary=built; runs on glibc 2.31+; loads system libraries only; smoke-tested natively
        \\
    , text);
    try expectClean(text);
}

test "the V8 line keeps the tag and commit and drops the builder V8's PROVENANCE names" {
    // The first lines scripts/build-v8-*.sh write, host name included.
    const lines = [_][]const u8{
        "V8 15.7.112.43 (0123456789abcdef) for linux x86_64, built 2026-11-20T10:00:00Z on server1 by scripts/build-v8-15.7.sh\nICU: 77",
        "V8 15.7.112.43 (0123456789abcdef), built by scripts/build-v8-official.sh on chat.localdomain 2026-11-20T10:00:00Z\nclang: x",
        "V8 15.7.112.43 (0123456789abcdef) dynamic component build for mac arm64, built 2026-11-20T10:00:00Z on chat.local by x",
    };
    for (lines) |line| {
        try testing.expectEqualStrings("V8 15.7.112.43 (0123456789abcdef)", notes.v8Line(line));
    }
    try testing.expectEqualStrings("V8 (unrecorded)", notes.v8Line(""));
    try testing.expectEqualStrings("V8 (unrecorded)", notes.v8Line("garbage on server1\n"));
}

test "NOTES.md names the commit, the assets with their summaries and the build time, and no host" {
    const a = testing.allocator;
    const text = try notes.releaseNotes(a, "nightly-2026-12-01", "abc123def", "abc123def0000000000000000000000000000000", &.{
        .{ .asset = "crane-nightly-2026-12-01-linux-x86_64.tar.gz", .summary = "built; runs on glibc 2.31+; loads system libraries only; smoke-tested natively" },
        .{ .asset = "crane-nightly-2026-12-01-macos-x86_64.tar.gz", .summary = "cross-compiled; runs on macOS 13.0+; loads system libraries only; smoke-tested under emulation (Rosetta 2)" },
    }, "5:14 AM ET 2026-12-01");
    defer a.free(text);
    try testing.expectStringStartsWith(text,
        \\**Looking for `libcrane`?** The embeddable library is its own release: [libcrane-nightly-2026-12-01](https://github.com/crane-casa/crane/releases/tag/libcrane-nightly-2026-12-01) (one `.tar.gz` per platform, with `SHA256SUMS.txt`).
        \\
        \\Automated nightly build of `main` at `abc123def` (abc123def0000000000000000000000000000000). Not a release: releases are the `vX.Y.Z` tags, which the one-line installer installs by default.
        \\
        \\Each asset was built, checked and smoke-tested before it was published:
        \\
        \\- `crane-nightly-2026-12-01-linux-x86_64.tar.gz`: built; runs on glibc 2.31+; loads system libraries only; smoke-tested natively
        \\- `crane-nightly-2026-12-01-macos-x86_64.tar.gz`: cross-compiled; runs on macOS 13.0+; loads system libraries only; smoke-tested under emulation (Rosetta 2)
        \\
        \\Built at 5:14 AM ET 2026-12-01. Verify with `sha256sum -c SHA256SUMS.txt` (macOS: `shasum -a 256 -c SHA256SUMS.txt`).
        \\
    );
    try expectClean(text);
}

test "the library's NOTES.md opens with a link back to the program's release ([ruling infra2-12])" {
    // 12-08: a user could not find libcrane from the program's release page, whose
    // body named the library's release only in prose; each body's first line now
    // links the other release.
    const a = testing.allocator;
    const text = try notes.libraryNotes(a, "libcrane-nightly-2026-12-08", "abc123def", "abc123def0000000000000000000000000000000", &.{
        .{ .asset = "libcrane-nightly-2026-12-08-linux-x86_64.tar.gz", .summary = "built" },
    }, "5:14 AM ET 2026-12-08");
    defer a.free(text);
    try testing.expectStringStartsWith(text,
        \\**Looking for the `crane-nightly` program?** It is its own release: [nightly-2026-12-08](https://github.com/crane-casa/crane/releases/tag/nightly-2026-12-08).
        \\
        \\Automated nightly build of Crane's C ABI library
    );
    try expectClean(text);
}

test "NOTES.md says how to install the nightly beside a release: the one-line installer, by hand, and macOS's quarantine" {
    const a = testing.allocator;
    const text = try notes.releaseNotes(a, "nightly-2026-12-03", "abc123def", "abc123def0000000000000000000000000000000", &.{
        .{ .asset = "crane-nightly-2026-12-03-linux-x86_64.tar.gz", .summary = "built" },
    }, "5:14 AM ET 2026-12-03");
    defer a.free(text);
    for ([_][]const u8{
        // The installer, pinned to this nightly.
        "curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --version nightly-2026-12-03",
        // By hand: the binary is crane-nightly, linked onto PATH.
        "tar -xzf crane-nightly-2026-12-03-<target>.tar.gz",
        "ln -sf \"$PWD/crane-nightly-2026-12-03-<target>/bin/crane-nightly\" ~/.local/bin/crane-nightly",
        "crane-nightly --version",
        // A release's crane is untouched.
        "beside any release `crane`",
        // macOS: not notarized; a browser download is quarantined.
        "not notarized yet",
        "xattr -dr com.apple.quarantine crane-nightly-2026-12-03-<target>",
        "gh release download",
    }) |needle| {
        if (std.mem.indexOf(u8, text, needle) == null) {
            std.debug.print("NOTES.md lacks '{s}':\n{s}\n", .{ needle, text });
            return error.MissingInstallText;
        }
    }
    // Source lines come from the -symbols asset unpacked beside the program
    // (queue 268): the CLI asset holds no dSYM, so no binary reads one from
    // beside itself (main, 12-08).
    if (std.mem.indexOf(u8, text, "unpack the `-symbols` asset beside it for source lines") == null) {
        std.debug.print("NOTES.md lacks the symbols asset's line:\n{s}\n", .{text});
        return error.MissingInstallText;
    }
    try testing.expect(std.mem.indexOf(u8, text, "crane-nightly.dSYM`) from beside itself") == null);
    // Never the release's name for the nightly's binary, never "disable Gatekeeper".
    try testing.expect(std.mem.indexOf(u8, text, "bin/crane\"") == null);
    try testing.expect(std.mem.indexOf(u8, text, "bin/crane ") == null);
    try testing.expect(std.ascii.findIgnoreCase(text, "disable gatekeeper") == null);
    try expectClean(text);
}

test "both releases' NOTES.md say the snapshot is built in, and name no snapshot file (GitHub #211)" {
    const a = testing.allocator;
    const program = try notes.releaseNotes(a, "nightly-2026-12-08", "abc123def", "abc123def0000000000000000000000000000000", &.{
        .{ .asset = "crane-nightly-2026-12-08-linux-x86_64.tar.gz", .summary = "built" },
    }, "5:14 AM ET 2026-12-08");
    defer a.free(program);
    const library = try notes.libraryNotes(a, "libcrane-nightly-2026-12-08", "abc123def", "abc123def0000000000000000000000000000000", &.{
        .{ .asset = "libcrane-nightly-2026-12-08-linux-x86_64.tar.gz", .summary = "built" },
    }, "5:14 AM ET 2026-12-08");
    defer a.free(library);
    // A copied or moved binary starts with its snapshot: nothing to keep
    // beside it, and nothing for an embedder to pass.
    try testing.expect(std.mem.indexOf(u8, program, "startup snapshot is inside the binary") != null);
    try testing.expect(std.mem.indexOf(u8, library, "startup snapshot is inside `lib/libcrane.a`") != null);
    for ([_][]const u8{ program, library }) |text| try testing.expect(std.mem.indexOf(u8, text, "_snapshot.bin") == null);
}

test "a release's NOTES.md: Crane <version> from its tag, the crane program, the installer pinned to it, signed and notarized on macOS" {
    const a = testing.allocator;
    const text = try notes.releaseNotes(a, "v9.8.7", "abc123def", "abc123def0000000000000000000000000000000", &.{
        .{ .asset = "crane-v9.8.7-macos-arm64.tar.gz", .summary = "built" },
    }, "5:14 AM ET 2026-12-15");
    defer a.free(text);
    try testing.expectStringStartsWith(text,
        \\**Looking for `libcrane`?** The embeddable library is its own release: [libcrane-v9.8.7](https://github.com/crane-casa/crane/releases/tag/libcrane-v9.8.7) (one `.tar.gz` per platform, with `SHA256SUMS.txt`).
        \\
        \\Crane 9.8.7, built from the tag `v9.8.7` at `abc123def` (abc123def0000000000000000000000000000000).
        \\
    );
    for ([_][]const u8{
        "curl -fsSL https://raw.githubusercontent.com/crane-casa/crane/main/install | bash -s -- --version v9.8.7",
        "tar -xzf crane-v9.8.7-<target>.tar.gz",
        "ln -sf \"$PWD/crane-v9.8.7-<target>/bin/crane\" ~/.local/bin/crane",
        "crane --version",
        "signed with a Developer ID and notarized by Apple",
        "crane-v9.8.7-<target>.notary.json",
        "--channel nightly",
        "unpack the `-symbols` asset beside it for source lines",
    }) |needle| {
        if (std.mem.indexOf(u8, text, needle) == null) {
            std.debug.print("a release's NOTES.md lacks '{s}':\n{s}\n", .{ needle, text });
            return error.MissingReleaseText;
        }
    }
    // Not a nightly's text: no "Not a release", no crane-nightly binary, no quarantine workaround.
    try testing.expect(std.mem.indexOf(u8, text, "Not a release") == null);
    try testing.expect(std.mem.indexOf(u8, text, "bin/crane-nightly") == null);
    try testing.expect(std.mem.indexOf(u8, text, "not notarized") == null);
    try expectClean(text);
}

test "a release's library NOTES.md links the crane program's release and says no nightly" {
    const a = testing.allocator;
    const text = try notes.libraryNotes(a, "libcrane-v9.8.7", "abc123def", "abc123def0000000000000000000000000000000", &.{
        .{ .asset = "libcrane-v9.8.7-linux-x86_64.tar.gz", .summary = "built" },
    }, "5:14 AM ET 2026-12-15");
    defer a.free(text);
    try testing.expectStringStartsWith(text,
        \\**Looking for the `crane` program?** It is its own release: [v9.8.7](https://github.com/crane-casa/crane/releases/tag/v9.8.7).
        \\
        \\Crane 9.8.7's C ABI library, built from the tag `v9.8.7` at `abc123def` (abc123def0000000000000000000000000000000).
    );
    try testing.expect(std.ascii.findIgnoreCase(text, "nightly") == null);
    try expectClean(text);
}

test "the symbols asset's line names the channel's program" {
    try testing.expect(std.mem.indexOf(u8, notes.symbolsSummary("v9.8.7", .dsym), "(crane.dSYM)") != null);
    try testing.expect(std.mem.indexOf(u8, notes.symbolsSummary("v9.8.7", .debuglink), "(crane.debug,") != null);
    try testing.expect(std.mem.indexOf(u8, notes.symbolsSummary("nightly-2026-12-15", .dsym), "(crane-nightly.dSYM)") != null);
    try testing.expect(std.mem.indexOf(u8, notes.symbolsSummary("nightly-2026-12-15", .debuglink), "(crane-nightly.debug,") != null);
}
