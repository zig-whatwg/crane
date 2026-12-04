//! tools/release/notes.zig: the text the nightly publishes or ships - the
//! per-target summary, BUILD_INFO.txt (inside every tarball) and NOTES.md
//! (the GitHub release body). Pure functions, std only.
//!
//! None of it may name or fingerprint the machine that built it: no host
//! name, no domain, no OS release or build of the builder (the user,
//! 2026-12-01 2:09 PM ET: "I don't want the nightly or any build release
//! notes to identify which machine built what, that could be an attack
//! vector"). What users need stays: the target, its runtime floor, that it
//! loads system libraries only, how it was smoke-tested, the commit, the Zig
//! version, the V8 line and the build time.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// How a binary was smoke-run before it shipped.
pub const Smoke = enum {
    native,
    rosetta,
    qemu,
    /// The emulator's C library was missing, so nothing ran.
    not_run,

    pub fn text(self: Smoke) []const u8 {
        return switch (self) {
            .native => "smoke-tested natively",
            .rosetta => "smoke-tested under emulation (Rosetta 2)",
            .qemu => "smoke-tested under emulation (qemu-aarch64)",
            .not_run => "not smoke-tested (no arm64 C library for emulation)",
        };
    }
};

/// One target's line of NOTES.md.
pub fn summaryLine(a: Allocator, cross: bool, floor: []const u8, smoke: Smoke) ![]u8 {
    return std.fmt.allocPrint(a, "{s}; runs on {s}; loads system libraries only; {s}", .{ if (cross) "cross-compiled" else "built", floor, smoke.text() });
}

pub const Info = struct {
    target: []const u8,
    tag: []const u8,
    commit: []const u8,
    zig: []const u8,
    v8: []const u8,
    floor: []const u8,
    linkage: []const u8,
    smoke: Smoke,
    summary: []const u8,
};

/// BUILD_INFO.txt (and the .info record the tool reads back): no builder line.
pub fn buildInfo(a: Allocator, i: Info) ![]u8 {
    return std.fmt.allocPrint(a,
        \\target={s}
        \\tag={s}
        \\commit={s}
        \\zig={s}
        \\v8={s}
        \\floor={s}
        \\linkage={s}
        \\smoke={s}
        \\summary={s}
        \\
    , .{ i.target, i.tag, i.commit, i.zig, i.v8, i.floor, i.linkage, i.smoke.text(), i.summary });
}

/// The engine line of a PROVENANCE file: "V8 <tag> (<commit>)" and nothing
/// after it. The build scripts write the host that built the engine later on
/// that same first line, which must never ship.
pub fn v8Line(provenance: []const u8) []const u8 {
    const unrecorded = "V8 (unrecorded)";
    const first = std.mem.sliceTo(provenance, '\n');
    if (!std.mem.startsWith(u8, first, "V8 ")) return unrecorded;
    const open = std.mem.indexOfScalarPos(u8, first, 3, '(') orelse return unrecorded;
    const close = std.mem.indexOfScalarPos(u8, first, open, ')') orelse return unrecorded;
    if (open != 3 and first[open - 1] != ' ') return unrecorded;
    if (std.mem.indexOfScalar(u8, first[3 .. open - 1], ' ') != null) return unrecorded;
    return first[0 .. close + 1];
}

pub const Entry = struct {
    asset: []const u8,
    summary: []const u8,
};

/// NOTES.md, the GitHub release body. `built_at` is a time in ET.
pub fn releaseNotes(a: Allocator, tag: []const u8, short_sha: []const u8, full_sha: []const u8, entries: []const Entry, built_at: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(a);
    try out.print(a, "Automated nightly build of `main` at `{s}` ({s}). Not a release: Crane 0.1 is not tagged yet.\n\nEach asset was built, checked and smoke-tested before it was published:\n\n", .{ short_sha, full_sha });
    for (entries) |e| try out.print(a, "- `{s}`: {s}\n", .{ e.asset, e.summary });
    try out.print(a, "\nBuilt at {s}. Verify with `sha256sum -c SHA256SUMS.txt` (macOS: `shasum -a 256 -c SHA256SUMS.txt`).\n", .{built_at});
    try out.print(a, install_text, .{ .tag = tag });
    return out.toOwnedSlice(a);
}

/// How to install this nightly (README.md, "Install a nightly", says the
/// same): as `crane-nightly`, never `crane`, so it sits beside a release
/// (tools/crane_channel.zig); and macOS's quarantine of an un-notarized
/// binary that a browser downloaded, with the ways around it that keep
/// Gatekeeper on.
const install_text =
    \\
    \\## Install
    \\
    \\This nightly installs as `crane-nightly`, beside any release `crane`: the two never share a binary name, a `share/` directory or a profile directory.
    \\
    \\One line, on macOS or Linux (it checks the archive against SHA256SUMS.txt and links `crane-nightly` into `~/.local/bin`):
    \\
    \\```bash
    \\curl -fsSL https://raw.githubusercontent.com/zig-whatwg/crane/main/install | bash -s -- --version {[tag]s}
    \\```
    \\
    \\Or by hand, with `<target>` one of `linux-x86_64`, `linux-arm64`, `macos-arm64`, `macos-x86_64`:
    \\
    \\```bash
    \\tar -xzf crane-{[tag]s}-<target>.tar.gz
    \\mkdir -p ~/.local/bin
    \\ln -sf "$PWD/crane-{[tag]s}-<target>/bin/crane-nightly" ~/.local/bin/crane-nightly
    \\crane-nightly --version
    \\```
    \\
    \\Keep the extracted directory where it is: the binary reads `whatwg_snapshot.bin` (and on macOS `crane-nightly.dSYM`) from beside itself, through the link.
    \\
    \\**macOS:** these binaries are not notarized yet, so macOS refuses one that a browser downloaded ("Apple could not verify ... is free of malware"). Install with the line above, or download with `curl -L` or `gh release download`, which do not quarantine the file; after a browser download, run `xattr -dr com.apple.quarantine crane-{[tag]s}-<target>` once on the extracted directory.
    \\
;
