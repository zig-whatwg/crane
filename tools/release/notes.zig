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

/// The GitHub repository the nightly publishes to (tools/release/main.zig
/// publishes there; each release body links the other release in it).
pub const repo_slug = "zig-whatwg/crane";

/// A release's page.
const release_url = "https://github.com/" ++ repo_slug ++ "/releases/tag/";

/// NOTES.md, the GitHub release body. `built_at` is a time in ET. Its first
/// line links the library's own release ([ruling infra2-12], 2026-12-08: a
/// user looking for libcrane on this page found it named only in prose).
pub fn releaseNotes(a: Allocator, tag: []const u8, short_sha: []const u8, full_sha: []const u8, entries: []const Entry, built_at: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(a);
    try out.print(a, "**Looking for `libcrane`?** The embeddable library is its own release: [libcrane-{s}](" ++ release_url ++ "libcrane-{s}) (one `.tar.gz` per platform, with `SHA256SUMS.txt`).\n\n", .{ tag, tag });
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
    \\The engine's startup snapshot is inside the binary, so it starts wherever it is copied or moved; unpack the `-symbols` asset beside it for source lines in a crash trace (crash reports are symbolized by the server without it).
    \\
    \\**macOS:** these binaries are not notarized yet, so macOS refuses one that a browser downloaded ("Apple could not verify ... is free of malware"). Install with the line above, or download with `curl -L` or `gh release download`, which do not quarantine the file; after a browser download, run `xattr -dr com.apple.quarantine crane-{[tag]s}-<target>` once on the extracted directory.
    \\
;

/// The CLI release's line for a symbols asset (queue 268): the program
/// ships without its debug information.
pub const symbols_summary_dsym = "the program's debug information (crane-nightly.dSYM): unpack it over the program's directory for source lines in a crash trace; crash reports are symbolized by the server without it";
pub const symbols_summary_debug = "the program's debug information (crane-nightly.debug, named by the program's .gnu_debuglink): unpack it over the program's directory for source lines in a crash trace; crash reports are symbolized by the server without it";

/// NOTES.md of the library's own release (`libcrane-nightly-YYYY-MM-DD`,
/// queue 268, GitHub #116). `built_at` is a time in ET. Its first line links
/// back to the program's release ([ruling infra2-12]).
pub fn libraryNotes(a: Allocator, tag: []const u8, short_sha: []const u8, full_sha: []const u8, entries: []const Entry, built_at: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(a);
    const program_tag = tag["libcrane-".len..];
    try out.print(a, "**Looking for the `crane-nightly` program?** It is its own release: [{s}](" ++ release_url ++ "{s}).\n\n", .{ program_tag, program_tag });
    try out.print(a, "Automated nightly build of Crane's C ABI library from `main` at `{s}` ({s}). Not a release: Crane 0.1 is not tagged yet. The program (`crane-nightly`) is the `{s}` release.\n\n", .{ short_sha, full_sha, tag["libcrane-".len..] });
    try out.appendSlice(a, "Each archive holds `lib/libcrane.a` - one self-contained static library: Crane, its JavaScript engine, the engine's C++ runtime and the C libraries Crane uses, so nothing else of Crane's is linked; it keeps its debug information (DWARF), so it is large - `lib/crane-link.txt` (the system libraries and frameworks to link beside it), `include/crane.h`, the notices and `BUILD_INFO.txt`. The engine's startup snapshot is inside `lib/libcrane.a`: a program that passes no `snapshot_path` starts from it.\n\nEach was built, linked into a C program that loads a page and printed `ran 42` before it was published:\n\n");
    for (entries) |e| try out.print(a, "- `{s}`: {s}\n", .{ e.asset, e.summary });
    try out.print(a,
        \\
        \\Built at {s}. Verify with `sha256sum -c SHA256SUMS.txt` (macOS: `shasum -a 256 -c SHA256SUMS.txt`).
        \\
        \\## Link
        \\
        \\```bash
        \\tar -xzf {s}-<target>.tar.gz
        \\L={s}-<target>
        \\cc app.c -I"$L/include" "$L/lib/libcrane.a" $(cat "$L/lib/crane-link.txt") -o app
        \\```
        \\
    , .{ built_at, tag, tag });
    return out.toOwnedSlice(a);
}

/// `releaseNotes` with the "Changes since" section (tools/release/changes.zig)
/// ahead of the rest, which follows it unchanged; null leaves the body as it
/// was.
pub fn releaseNotesWith(a: Allocator, tag: []const u8, short_sha: []const u8, full_sha: []const u8, entries: []const Entry, built_at: []const u8, changes: ?[]const u8) ![]u8 {
    const body = try releaseNotes(a, tag, short_sha, full_sha, entries, built_at);
    return prefixed(a, changes, body);
}

/// `libraryNotes` with the one-line pointer to the program release's section.
pub fn libraryNotesWith(a: Allocator, tag: []const u8, short_sha: []const u8, full_sha: []const u8, entries: []const Entry, built_at: []const u8, pointer: ?[]const u8) ![]u8 {
    const body = try libraryNotes(a, tag, short_sha, full_sha, entries, built_at);
    return prefixed(a, pointer, body);
}

fn prefixed(a: Allocator, head: ?[]const u8, body: []u8) ![]u8 {
    const text = head orelse return body;
    defer a.free(body);
    return std.mem.concat(a, u8, &.{ text, body });
}
