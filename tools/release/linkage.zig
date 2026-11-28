//! What a release binary loads at run time, read from the binary itself: the
//! shared libraries an ELF file names (DT_NEEDED in its .dynamic section) or
//! a Mach-O file loads (its LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB,
//! LC_REEXPORT_DYLIB, LC_LAZY_LOAD_DYLIB and LC_LOAD_UPWARD_DYLIB commands),
//! and, for ELF, the highest GLIBC_x.y symbol version its .gnu.version_r
//! section requires.
//!
//! The user's definition of the shipped binary (2026-11-26): "Default build
//! of crane bin should include all external libs statically compiled into
//! crane". So a release binary may load only what every machine of its
//! system has - the C library and, on macOS, the system frameworks - and
//! `check` fails on anything else (the nightly of 2026-11-27 loaded the
//! system's libsqlite3 on all four targets; its audit allowlisted it).
//!
//! And a Linux release binary runs on every distribution whose glibc is at
//! least the release's stated floor: `check` fails when the binary requires
//! a GLIBC_x.y above it (the same nightly required GLIBC_2.43, so it would
//! not start on Ubuntu 24.04, Debian 12 or RHEL 9).
//!
//! No ldd, otool or readelf: the file is parsed here, so the check runs the
//! same on every host and needs nothing installed (tools/AGENTS.md, "Tools
//! are Zig"). Run as `zig build check-release-linkage` (build.zig) and by
//! tools/release/main.zig before it packages a target.
//!
//!     release_linkage <binary> [--max-glibc=<major.minor>] [--max-os-version=<major.minor>]
//!
//! std only.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// The two object formats Crane's release targets use.
pub const Format = enum { elf, macho };

/// What a binary loads, as `read` found it. Slices point into the file's
/// bytes or into the arena `read` was given.
pub const Linkage = struct {
    format: Format,
    /// The shared libraries the binary names, in the file's order: DT_NEEDED
    /// sonames (ELF) or install names (Mach-O).
    libraries: []const []const u8,
    /// ELF: the highest GLIBC_x.y[.z] any .gnu.version_r entry requires;
    /// null when none does (a static binary, or Mach-O).
    max_glibc: ?std.SemanticVersion = null,
    /// Mach-O: the oldest macOS it says it runs on (LC_BUILD_VERSION's
    /// minos, or LC_VERSION_MIN_MACOSX's version) - dyld refuses to start it
    /// on an older one; null when it names none, or ELF.
    min_macos: ?std.SemanticVersion = null,
};

pub const ReadError = error{ NotAnObject, Truncated, Unsupported } || Allocator.Error;

/// Read `bytes`, a whole ELF or Mach-O file, as `Linkage`.
pub fn read(arena: Allocator, bytes: []const u8) ReadError!Linkage {
    if (bytes.len >= 4 and std.mem.eql(u8, bytes[0..4], "\x7fELF")) return readElf(arena, bytes);
    if (bytes.len >= 4) {
        const magic = std.mem.readInt(u32, bytes[0..4], .little);
        if (magic == std.macho.MH_MAGIC_64) return readMachO(arena, bytes);
        // A universal (fat) file is big-endian; Crane builds one target per
        // binary, so a fat one is not what the build made.
        if (std.mem.readInt(u32, bytes[0..4], .big) == std.macho.FAT_MAGIC) return error.Unsupported;
    }
    return error.NotAnObject;
}

fn slice(bytes: []const u8, offset: u64, len: u64) ReadError![]const u8 {
    if (offset > bytes.len or len > bytes.len - offset) return error.Truncated;
    return bytes[@intCast(offset)..][0..@intCast(len)];
}

fn int(comptime T: type, bytes: []const u8, offset: u64) ReadError!T {
    const s = try slice(bytes, offset, @sizeOf(T));
    return std.mem.readInt(T, s[0..@sizeOf(T)], .little);
}

/// The NUL-terminated string at `offset` in the string table `table`.
fn str(table: []const u8, offset: u64) ReadError![]const u8 {
    if (offset >= table.len) return error.Truncated;
    const rest = table[@intCast(offset)..];
    const end = std.mem.indexOfScalar(u8, rest, 0) orelse return error.Truncated;
    return rest[0..end];
}

/// ELF64 little-endian only: x86_64 and aarch64, Crane's two Linux targets.
fn readElf(arena: Allocator, bytes: []const u8) ReadError!Linkage {
    if (bytes.len < 64) return error.Truncated;
    if (bytes[std.elf.EI.CLASS] != std.elf.ELFCLASS64 or bytes[std.elf.EI.DATA] != std.elf.ELFDATA2LSB) return error.Unsupported;
    const shoff = try int(u64, bytes, 0x28);
    const shentsize = try int(u16, bytes, 0x3a);
    const shnum = try int(u16, bytes, 0x3c);
    if (shentsize < 64) return error.Truncated;

    const Section = struct { type: u32, offset: u64, size: u64, link: u32, info: u32 };
    const sections = try arena.alloc(Section, shnum);
    for (sections, 0..) |*s, i| {
        const at = shoff + @as(u64, i) * shentsize;
        s.* = .{
            .type = try int(u32, bytes, at + 4),
            .offset = try int(u64, bytes, at + 24),
            .size = try int(u64, bytes, at + 32),
            .link = try int(u32, bytes, at + 40),
            .info = try int(u32, bytes, at + 44),
        };
    }

    var libraries: std.ArrayList([]const u8) = .empty;
    var max_glibc: ?std.SemanticVersion = null;
    for (sections) |s| {
        if (s.type == @backingInt(std.elf.SHT.DYNAMIC)) {
            if (s.link >= sections.len) return error.Truncated;
            const strtab = try slice(bytes, sections[s.link].offset, sections[s.link].size);
            const entries = try slice(bytes, s.offset, s.size);
            var at: u64 = 0;
            while (at + 16 <= entries.len) : (at += 16) {
                const tag = try int(i64, entries, at);
                if (tag == std.elf.DT_NULL) break;
                if (tag == std.elf.DT_NEEDED) try libraries.append(arena, try str(strtab, try int(u64, entries, at + 8)));
            }
        } else if (s.type == @backingInt(std.elf.SHT.GNU_VERNEED)) {
            if (s.link >= sections.len) return error.Truncated;
            const strtab = try slice(bytes, sections[s.link].offset, sections[s.link].size);
            const area = try slice(bytes, s.offset, s.size);
            // Elf64_Verneed: version u16, cnt u16, file u32, aux u32, next u32;
            // Elf64_Vernaux: hash u32, flags u16, other u16, name u32, next u32.
            var need: u64 = 0;
            var needs: u32 = 0;
            while (needs < s.info) : (needs += 1) {
                const count = try int(u16, area, need + 2);
                var aux = need + try int(u32, area, need + 8);
                var k: u16 = 0;
                while (k < count) : (k += 1) {
                    const name = try str(strtab, try int(u32, area, aux + 8));
                    if (glibcVersion(name)) |v| {
                        if (max_glibc == null or v.order(max_glibc.?) == .gt) max_glibc = v;
                    }
                    const next = try int(u32, area, aux + 12);
                    if (next == 0) break;
                    aux += next;
                }
                const next = try int(u32, area, need + 12);
                if (next == 0) break;
                need += next;
            }
        }
    }
    return .{ .format = .elf, .libraries = try libraries.toOwnedSlice(arena), .max_glibc = max_glibc };
}

/// `GLIBC_2.31` -> 2.31.0; `GLIBC_2.3.4` -> 2.3.4; anything else -> null
/// (GLIBC_PRIVATE, GCC_3.0, ...).
pub fn glibcVersion(name: []const u8) ?std.SemanticVersion {
    const prefix = "GLIBC_";
    if (!std.mem.startsWith(u8, name, prefix)) return null;
    return parseVersion(name[prefix.len..]);
}

/// `2.31` or `2.3.4` as a version; null when it is not one.
pub fn parseVersion(text: []const u8) ?std.SemanticVersion {
    var parts = std.mem.splitScalar(u8, text, '.');
    var numbers: [3]usize = .{ 0, 0, 0 };
    var n: usize = 0;
    while (parts.next()) |part| {
        if (n == 3 or part.len == 0) return null;
        numbers[n] = std.fmt.parseUnsigned(usize, part, 10) catch return null;
        n += 1;
    }
    if (n < 2) return null;
    return .{ .major = numbers[0], .minor = numbers[1], .patch = numbers[2] };
}

fn readMachO(arena: Allocator, bytes: []const u8) ReadError!Linkage {
    const ncmds = try int(u32, bytes, 16);
    const sizeofcmds = try int(u32, bytes, 20);
    const commands = try slice(bytes, 32, sizeofcmds);
    var libraries: std.ArrayList([]const u8) = .empty;
    var min_macos: ?std.SemanticVersion = null;
    var at: u64 = 0;
    var i: u32 = 0;
    while (i < ncmds) : (i += 1) {
        const cmd = try int(u32, commands, at);
        const size = try int(u32, commands, at + 4);
        if (size < 8) return error.Truncated;
        const loads = switch (cmd) {
            @backingInt(std.macho.LC.LOAD_DYLIB),
            @backingInt(std.macho.LC.LOAD_WEAK_DYLIB),
            @backingInt(std.macho.LC.REEXPORT_DYLIB),
            @backingInt(std.macho.LC.LAZY_LOAD_DYLIB),
            @backingInt(std.macho.LC.LOAD_UPWARD_DYLIB),
            => true,
            else => false,
        };
        if (loads) {
            const command = try slice(commands, at, size);
            // dylib_command: cmd, cmdsize, then dylib.name, an offset from
            // the command's start to its NUL-terminated install name.
            const name_offset = try int(u32, command, 8);
            try libraries.append(arena, try str(command, name_offset));
        } else if (cmd == @backingInt(std.macho.LC.BUILD_VERSION)) {
            // build_version_command: cmd, cmdsize, platform, minos, sdk,
            // ntools; a version is xxxx.yy.zz in nibbles (<mach-o/loader.h>).
            if (try int(u32, commands, at + 8) == @backingInt(std.macho.PLATFORM.MACOS)) min_macos = nibbleVersion(try int(u32, commands, at + 12));
        } else if (cmd == @backingInt(std.macho.LC.VERSION_MIN_MACOSX)) {
            // version_min_command: cmd, cmdsize, version, sdk.
            min_macos = nibbleVersion(try int(u32, commands, at + 8));
        }
        at += size;
    }
    return .{ .format = .macho, .libraries = try libraries.toOwnedSlice(arena), .min_macos = min_macos };
}

/// A Mach-O version, xxxx.yy.zz: 0x000c0000 is 12.0.0.
pub fn nibbleVersion(encoded: u32) std.SemanticVersion {
    return .{ .major = encoded >> 16, .minor = (encoded >> 8) & 0xff, .patch = encoded & 0xff };
}

/// glibc's own libraries - the C library every Linux machine with glibc
/// has - by soname. Nothing else may be loaded: not libgcc_s, not
/// libstdc++, not a distribution's libsqlite3.
const glibc_sonames = [_][]const u8{
    "libc.so.6",
    "libm.so.6",
    "libpthread.so.0",
    "libdl.so.2",
    "librt.so.1",
    "libresolv.so.2",
    "libutil.so.1",
    "ld-linux-x86-64.so.2",
    "ld-linux-aarch64.so.1",
};

/// Whether a binary of `format` may load `name` and still be "all external
/// libs statically compiled": glibc's own libraries (ELF), or, on macOS,
/// the system's C library (libSystem), the Objective-C runtime the system
/// frameworks need (libobjc) and the system frameworks themselves.
pub fn isSystemLibrary(format: Format, name: []const u8) bool {
    switch (format) {
        .elf => {
            for (glibc_sonames) |soname| if (std.mem.eql(u8, name, soname)) return true;
            return false;
        },
        .macho => {
            if (std.mem.eql(u8, name, "/usr/lib/libSystem.B.dylib")) return true;
            if (std.mem.eql(u8, name, "/usr/lib/libobjc.A.dylib")) return true;
            const frameworks = "/System/Library/Frameworks/";
            return std.mem.startsWith(u8, name, frameworks) and std.mem.indexOf(u8, name, ".framework/") != null;
        },
    }
}

/// The floors a release states: the oldest glibc (Linux) and the oldest
/// macOS its binaries start on. Null: not checked.
pub const Floors = struct {
    glibc: ?std.SemanticVersion = null,
    macos: ?std.SemanticVersion = null,
};

/// Write each problem with `linkage` to `out` - a library that is not the
/// system's, a GLIBC version above the glibc floor, a minimum macOS above
/// the macOS floor - and answer how many there were.
pub fn check(linkage: Linkage, floors: Floors, out: *std.Io.Writer) std.Io.Writer.Error!usize {
    var problems: usize = 0;
    for (linkage.libraries) |library| {
        if (isSystemLibrary(linkage.format, library)) continue;
        try out.print("linkage: loads {s}, which is not the system's: link it statically\n", .{library});
        problems += 1;
    }
    if (floors.glibc) |floor| if (linkage.max_glibc) |needed| if (needed.order(floor) == .gt) {
        try out.print("linkage: requires GLIBC_{d}.{d}", .{ needed.major, needed.minor });
        if (needed.patch != 0) try out.print(".{d}", .{needed.patch});
        try out.print(", above the stated floor {d}.{d}: it would not start on a system with glibc {d}.{d}\n", .{ floor.major, floor.minor, floor.major, floor.minor });
        problems += 1;
    };
    if (floors.macos) |floor| {
        if (linkage.min_macos) |needed| {
            if (needed.order(floor) == .gt) {
                try out.print("linkage: says it needs macOS {d}.{d}, above the stated floor {d}.{d}: dyld would refuse to start it on macOS {d}.{d}\n", .{ needed.major, needed.minor, floor.major, floor.minor, floor.major, floor.minor });
                problems += 1;
            }
        } else if (linkage.format == .macho) {
            try out.print("linkage: names no minimum macOS (no LC_BUILD_VERSION for macOS)\n", .{});
            problems += 1;
        }
    }
    return problems;
}

/// The line that says what `linkage` loads.
pub fn summary(linkage: Linkage, out: *std.Io.Writer) std.Io.Writer.Error!void {
    try out.print("linkage: {t}, {d} libraries:", .{ linkage.format, linkage.libraries.len });
    for (linkage.libraries) |library| try out.print(" {s}", .{library});
    if (linkage.max_glibc) |v| {
        try out.print("; highest GLIBC_{d}.{d}", .{ v.major, v.minor });
        if (v.patch != 0) try out.print(".{d}", .{v.patch});
    }
    if (linkage.min_macos) |v| try out.print("; minimum macOS {d}.{d}", .{ v.major, v.minor });
    try out.writeByte('\n');
}

pub fn main(init: std.process.Init) !u8 {
    const arena = init.arena.allocator();
    const io = init.io;
    var out_buffer: [4096]u8 = undefined;
    var out_file = std.Io.File.stdout().writerStreaming(io, &out_buffer);
    const out = &out_file.interface;
    defer out.flush() catch {};

    const args = try init.minimal.args.toSlice(arena);
    var path: ?[]const u8 = null;
    var floors: Floors = .{};
    for (args[1..]) |arg| {
        if (std.mem.startsWith(u8, arg, "--max-glibc=")) {
            floors.glibc = parseVersion(arg["--max-glibc=".len..]) orelse {
                try out.print("release_linkage: {s}: not a version (expected <major>.<minor>)\n", .{arg});
                return 2;
            };
        } else if (std.mem.startsWith(u8, arg, "--max-os-version=")) {
            floors.macos = parseVersion(arg["--max-os-version=".len..]) orelse {
                try out.print("release_linkage: {s}: not a version (expected <major>.<minor>)\n", .{arg});
                return 2;
            };
        } else if (path == null) {
            path = arg;
        } else {
            try out.print("usage: release_linkage <binary> [--max-glibc=<major.minor>] [--max-os-version=<major.minor>]\n", .{});
            return 2;
        }
    }
    const binary = path orelse {
        try out.print("usage: release_linkage <binary> [--max-glibc=<major.minor>] [--max-os-version=<major.minor>]\n", .{});
        return 2;
    };
    const bytes = std.Io.Dir.cwd().readFileAlloc(io, binary, arena, .limited(4 << 30)) catch |err| {
        try out.print("release_linkage: {s}: {t}\n", .{ binary, err });
        return 2;
    };
    const linkage = read(arena, bytes) catch |err| {
        try out.print("release_linkage: {s}: {t}\n", .{ binary, err });
        return 2;
    };
    try out.print("{s}\n", .{binary});
    try summary(linkage, out);
    const problems = try check(linkage, floors, out);
    if (problems != 0) {
        try out.print("linkage: FAIL ({d} problem{s})\n", .{ problems, if (problems == 1) "" else "s" });
        return 1;
    }
    try out.print("linkage: OK (system libraries only", .{});
    if (floors.glibc) |floor| try out.print("; glibc floor {d}.{d}", .{ floor.major, floor.minor });
    if (floors.macos) |floor| try out.print("; macOS floor {d}.{d}", .{ floor.major, floor.minor });
    try out.print(")\n", .{});
    return 0;
}
