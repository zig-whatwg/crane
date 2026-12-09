//! `bundle_archive`: the release library as ONE self-contained static
//! archive (GitHub #116). A Zig static library records its link inputs but
//! does not absorb them, so the nightly's lib/libcrane.a held Crane's own
//! objects and left V8 (339 undefined v8:: symbols), Chromium's libc++ and
//! the kit's C libraries (curl_easy_init, ...) undefined: no C program could
//! link it alone. build.zig (`libraryBundle`) walks the release library's
//! build graph and hands this tool every archive it links - Crane's first,
//! then each static library artifact and archive file - and the system
//! libraries and frameworks the graph names. The tool:
//!
//! - merges the archives with the pinned toolchain's `zig ar` (llvm-ar):
//!   `qcL` appends each input archive's members (llvm-ar's L: members, not
//!   the archive), then `s` writes the symbol table. The archive format is
//!   the inputs' own (`formatOf`): BSD (darwin) for Mach-O objects, GNU for
//!   ELF - so a build for another OS writes that OS's archive;
//! - writes the link line the rest needs (`linkLine`): `-l<lib>` for each
//!   system library, `-framework <name>` for each framework, which the
//!   release ships as lib/crane-link.txt. A glibc target's line also names
//!   glibc's own split libraries (`glibc_split_libs`, GitHub #225): a Zig
//!   link adds libm by itself, so the graph never names it, and a system
//!   cc links only what it is told.
//!
//!   bundle_archive --zig=<zig> --out=<archive> --link-line=<file>
//!                  --target=<zig triple> [--lib=<name>]... [--framework=<name>]...
//!                  <archive>...
//!
//! std only.

const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;

pub const Format = enum { gnu, darwin };

/// The archive format of an archive whose first bytes are `bytes`: darwin
/// when a member name is BSD's (`#1/<len>`, `__.SYMDEF`) or a member is a
/// Mach-O object, else gnu. Looks at the first 16 members at most.
pub fn formatOf(bytes: []const u8) Format {
    const magic = "!<arch>\n";
    if (!std.mem.startsWith(u8, bytes, magic)) return .gnu;
    var at: usize = magic.len;
    var seen: usize = 0;
    while (at + 60 <= bytes.len and seen < 16) : (seen += 1) {
        const header = bytes[at .. at + 60];
        const name = header[0..16];
        if (std.mem.startsWith(u8, name, "#1/") or std.mem.startsWith(u8, name, "__.SYMDEF")) return .darwin;
        const size = std.fmt.parseUnsigned(usize, std.mem.trim(u8, header[48..58], " "), 10) catch return .gnu;
        const data_at = at + 60;
        if (data_at + 4 <= bytes.len) {
            const m = std.mem.readInt(u32, bytes[data_at..][0..4], .little);
            if (m == 0xfeedfacf or m == 0xfeedface or m == 0xcafebabe or m == 0xbebafeca) return .darwin;
            if (std.mem.startsWith(u8, bytes[data_at..], "\x7fELF")) return .gnu;
        }
        at = data_at + size + (size & 1);
    }
    return .gnu;
}

/// The OS and ABI tags of a Zig target triple, `<arch>-<os>[.<versions>]-<abi>[.<version>]`
/// (std.Target.zigTriple), or null for another shape.
pub fn triple(text: []const u8) ?struct { os: []const u8, abi: []const u8 } {
    var it = std.mem.splitScalar(u8, text, '-');
    _ = it.next() orelse return null;
    const os = it.next() orelse return null;
    const abi = it.next() orelse return null;
    if (it.next() != null or os.len == 0 or abi.len == 0) return null;
    return .{ .os = os[0 .. std.mem.indexOfScalar(u8, os, '.') orelse os.len], .abi = abi[0 .. std.mem.indexOfScalar(u8, abi, '.') orelse abi.len] };
}

/// glibc's libraries apart from libc itself, which a program linked by a
/// system cc must name (GitHub #225: the 12-08 linux-x86_64 libcrane failed
/// a gcc/GNU ld link on libm's nearbyint, pow, atan2...). The build graph
/// never carries them: Zig's Module.linkSystemLibrary of a C library's own
/// name (m, pthread, dl, rt, c: std.zig.target.isLibCLibName) only sets
/// link_libc and records no system library - the kit's image_codecs links
/// m and its BoringSSL pthread on Linux, and the 12-08 line still held only
/// -lgcc_s - and a Zig link then adds libc and libm by itself
/// ([ruling infra2-15]: this rule lives here, with the release's other
/// per-target facts, not in build.zig or a platform protocol). Before glibc 2.34
/// - the release's floor is 2.31 - libpthread, libdl and librt are
/// libraries of their own; from 2.34 they are empty stubs, so naming them
/// costs nothing there. libm is its own library in every glibc.
pub const glibc_split_libs = [_][]const u8{ "m", "pthread", "dl", "rt" };

/// The link line a program needs beside the bundled archive, for a target
/// whose OS and ABI tags are `os` and `abi` (std.Target's names): each
/// system library as -l<name> - the graph's, then for a glibc target
/// (linux, an ABI of the gnu family) `glibc_split_libs` - then each
/// framework as -framework <name>, in the order given, each once; one line
/// ending in a newline.
pub fn linkLine(arena: Allocator, os: []const u8, abi: []const u8, libs: []const []const u8, frameworks: []const []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    const glibc = std.mem.eql(u8, os, "linux") and std.mem.startsWith(u8, abi, "gnu");
    const all_libs = if (glibc) try std.mem.concat(arena, []const u8, &.{ libs, &glibc_split_libs }) else libs;
    for (all_libs) |l| {
        if ((try seen.getOrPut(arena, try std.fmt.allocPrint(arena, "l:{s}", .{l}))).found_existing) continue;
        if (out.items.len > 0) try out.append(arena, ' ');
        try out.print(arena, "-l{s}", .{l});
    }
    for (frameworks) |f| {
        if ((try seen.getOrPut(arena, try std.fmt.allocPrint(arena, "f:{s}", .{f}))).found_existing) continue;
        if (out.items.len > 0) try out.append(arena, ' ');
        try out.print(arena, "-framework {s}", .{f});
    }
    try out.append(arena, '\n');
    return out.items;
}

/// The `zig ar` commands that write `out` from `inputs` in `format`: the
/// members of every input appended in order, then the symbol table.
pub fn arCommands(arena: Allocator, zig: []const u8, format: Format, out: []const u8, inputs: []const []const u8) ![2][]const []const u8 {
    var merge: std.ArrayList([]const u8) = .empty;
    try merge.appendSlice(arena, &.{ zig, "ar", "qcL", try std.fmt.allocPrint(arena, "--format={t}", .{format}), out });
    try merge.appendSlice(arena, inputs);
    const index = try arena.dupe([]const u8, &.{ zig, "ar", "s", try std.fmt.allocPrint(arena, "--format={t}", .{format}), out });
    return .{ merge.items, index };
}

pub fn main(init: std.process.Init) !u8 {
    const io = init.io;
    var arena_state: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const args = try init.minimal.args.toSlice(arena);

    var zig: ?[]const u8 = null;
    var out: ?[]const u8 = null;
    var link_out: ?[]const u8 = null;
    var target: ?[]const u8 = null;
    var libs: std.ArrayList([]const u8) = .empty;
    var frameworks: std.ArrayList([]const u8) = .empty;
    var inputs: std.ArrayList([]const u8) = .empty;
    for (args[1..]) |a| {
        if (std.mem.startsWith(u8, a, "--zig=")) {
            zig = a["--zig=".len..];
        } else if (std.mem.startsWith(u8, a, "--out=")) {
            out = a["--out=".len..];
        } else if (std.mem.startsWith(u8, a, "--link-line=")) {
            link_out = a["--link-line=".len..];
        } else if (std.mem.startsWith(u8, a, "--target=")) {
            target = a["--target=".len..];
        } else if (std.mem.startsWith(u8, a, "--lib=")) {
            try libs.append(arena, a["--lib=".len..]);
        } else if (std.mem.startsWith(u8, a, "--framework=")) {
            try frameworks.append(arena, a["--framework=".len..]);
        } else if (std.mem.startsWith(u8, a, "--")) {
            std.log.err("bundle_archive: unknown option {s}", .{a});
            return 2;
        } else try inputs.append(arena, a);
    }
    const parts = if (target) |t| triple(t) else null;
    if (zig == null or out == null or link_out == null or parts == null or inputs.items.len == 0) {
        std.log.err("usage: bundle_archive --zig=<zig> --out=<archive> --link-line=<file> --target=<zig triple> [--lib=<name>]... [--framework=<name>]... <archive>...", .{});
        return 2;
    }
    const os = parts.?.os;
    const abi = parts.?.abi;

    // The format from the first input (Crane's own archive).
    var head: [64 << 10]u8 = undefined;
    const first = try Io.Dir.cwd().openFile(io, inputs.items[0], .{});
    const n = try first.readPositionalAll(io, &head, 0);
    first.close(io);
    const format = formatOf(head[0..n]);

    Io.Dir.cwd().deleteFile(io, out.?) catch {};
    const commands = try arCommands(arena, zig.?, format, out.?, inputs.items);
    for (commands) |argv| {
        var child = try std.process.spawn(io, .{ .argv = argv, .stdin = .ignore });
        const term = try child.wait(io);
        if (!term.success()) {
            std.log.err("bundle_archive: {s} {s} failed: {any}", .{ argv[1], argv[2], term });
            return 1;
        }
    }
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = link_out.?, .data = try linkLine(arena, os, abi, libs.items, frameworks.items) });
    return 0;
}
