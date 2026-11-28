//! tools/release/linkage.zig: what a release binary loads, read from the
//! file itself, and the rule a release binary is held to - system libraries
//! only, and no GLIBC_x.y above the stated floor.
//!
//! The objects here are assembled byte by byte, as the formats lay them out
//! (ELF: the System V gABI's section header, .dynamic and .gnu.version_r;
//! Mach-O: <mach-o/loader.h>'s mach_header_64 and dylib_command), so each
//! case states exactly what the file says. `zig build check-release-linkage`
//! runs the same reader on the real release binary.

const std = @import("std");
const testing = std.testing;
const linkage = @import("release_linkage");

/// An ELF64 little-endian executable with a .dynstr, a .dynamic naming
/// `needed`, and a .gnu.version_r with one Verneed per `versions` entry
/// (the library's soname, then the version names it requires).
fn elf(allocator: std.mem.Allocator, needed: []const []const u8, versions: []const struct { file: []const u8, names: []const []const u8 }) ![]u8 {
    var strtab: std.ArrayList(u8) = .empty;
    defer strtab.deinit(allocator);
    try strtab.append(allocator, 0);
    const Str = struct {
        fn add(list: *std.ArrayList(u8), gpa: std.mem.Allocator, s: []const u8) !u32 {
            const at: u32 = @intCast(list.items.len);
            try list.appendSlice(gpa, s);
            try list.append(gpa, 0);
            return at;
        }
    };

    var dynamic: std.ArrayList(u8) = .empty;
    defer dynamic.deinit(allocator);
    for (needed) |name| {
        const at = try Str.add(&strtab, allocator, name);
        try dynamic.appendSlice(allocator, &std.mem.toBytes(std.mem.nativeToLittle(i64, std.elf.DT_NEEDED)));
        try dynamic.appendSlice(allocator, &std.mem.toBytes(std.mem.nativeToLittle(u64, at)));
    }
    try dynamic.appendSlice(allocator, &@as([16]u8, @splat(0))); // DT_NULL

    var verneed: std.ArrayList(u8) = .empty;
    defer verneed.deinit(allocator);
    for (versions, 0..) |v, i| {
        const file = try Str.add(&strtab, allocator, v.file);
        const need_size = 16;
        const aux_size = 16;
        const this_size = need_size + aux_size * v.names.len;
        var w: [16]u8 = undefined;
        std.mem.writeInt(u16, w[0..2], 1, .little); // vn_version
        std.mem.writeInt(u16, w[2..4], @intCast(v.names.len), .little);
        std.mem.writeInt(u32, w[4..8], file, .little);
        std.mem.writeInt(u32, w[8..12], need_size, .little); // vn_aux
        std.mem.writeInt(u32, w[12..16], if (i + 1 == versions.len) 0 else @intCast(this_size), .little);
        try verneed.appendSlice(allocator, &w);
        for (v.names, 0..) |name, k| {
            const at = try Str.add(&strtab, allocator, name);
            var a: [16]u8 = undefined;
            std.mem.writeInt(u32, a[0..4], 0, .little); // vna_hash
            std.mem.writeInt(u16, a[4..6], 0, .little);
            std.mem.writeInt(u16, a[6..8], @intCast(k + 2), .little);
            std.mem.writeInt(u32, a[8..12], at, .little);
            std.mem.writeInt(u32, a[12..16], if (k + 1 == v.names.len) 0 else aux_size, .little);
            try verneed.appendSlice(allocator, &a);
        }
    }

    const strtab_off: u64 = 64;
    const dynamic_off = strtab_off + strtab.items.len;
    const verneed_off = dynamic_off + dynamic.items.len;
    const shoff = std.mem.alignForward(u64, verneed_off + verneed.items.len, 8);
    const shnum: u16 = 4;
    var out = try allocator.alloc(u8, shoff + @as(u64, shnum) * 64);
    @memset(out, 0);
    @memcpy(out[0..4], "\x7fELF");
    out[std.elf.EI.CLASS] = std.elf.ELFCLASS64;
    out[std.elf.EI.DATA] = std.elf.ELFDATA2LSB;
    out[std.elf.EI.VERSION] = 1;
    std.mem.writeInt(u64, out[0x28..][0..8], shoff, .little);
    std.mem.writeInt(u16, out[0x3a..][0..2], 64, .little);
    std.mem.writeInt(u16, out[0x3c..][0..2], shnum, .little);
    @memcpy(out[strtab_off..][0..strtab.items.len], strtab.items);
    @memcpy(out[dynamic_off..][0..dynamic.items.len], dynamic.items);
    @memcpy(out[verneed_off..][0..verneed.items.len], verneed.items);
    const Shdr = struct { type: u32, offset: u64, size: u64, link: u32, info: u32 };
    const headers = [_]Shdr{
        .{ .type = 0, .offset = 0, .size = 0, .link = 0, .info = 0 },
        .{ .type = 3, .offset = strtab_off, .size = strtab.items.len, .link = 0, .info = 0 }, // SHT_STRTAB
        .{ .type = 6, .offset = dynamic_off, .size = dynamic.items.len, .link = 1, .info = 0 }, // SHT_DYNAMIC
        .{ .type = 0x6ffffffe, .offset = verneed_off, .size = verneed.items.len, .link = 1, .info = @intCast(versions.len) }, // SHT_GNU_verneed
    };
    for (headers, 0..) |h, i| {
        const at = shoff + i * 64;
        std.mem.writeInt(u32, out[at + 4 ..][0..4], h.type, .little);
        std.mem.writeInt(u64, out[at + 24 ..][0..8], h.offset, .little);
        std.mem.writeInt(u64, out[at + 32 ..][0..8], h.size, .little);
        std.mem.writeInt(u32, out[at + 40 ..][0..4], h.link, .little);
        std.mem.writeInt(u32, out[at + 44 ..][0..4], h.info, .little);
    }
    return out;
}

/// A Mach-O 64 executable whose load commands are one LC_LOAD_DYLIB per
/// `dylibs` entry (and one LC_LOAD_WEAK_DYLIB for `weak`), with a segment
/// command between them that loads nothing.
fn macho(allocator: std.mem.Allocator, dylibs: []const []const u8, weak: ?[]const u8) ![]u8 {
    var commands: std.ArrayList(u8) = .empty;
    defer commands.deinit(allocator);
    var ncmds: u32 = 0;
    const Cmd = struct {
        fn dylib(list: *std.ArrayList(u8), gpa: std.mem.Allocator, cmd: u32, name: []const u8) !void {
            const size: u32 = @intCast(std.mem.alignForward(usize, 24 + name.len + 1, 8));
            var head: [24]u8 = @splat(0);
            std.mem.writeInt(u32, head[0..4], cmd, .little);
            std.mem.writeInt(u32, head[4..8], size, .little);
            std.mem.writeInt(u32, head[8..12], 24, .little); // dylib.name: right after the struct
            try list.appendSlice(gpa, &head);
            try list.appendSlice(gpa, name);
            try list.appendNTimes(gpa, 0, size - 24 - name.len);
        }
    };
    for (dylibs, 0..) |name, i| {
        try Cmd.dylib(&commands, allocator, 0xc, name); // LC_LOAD_DYLIB
        ncmds += 1;
        if (i == 0) {
            var seg: [72]u8 = @splat(0); // segment_command_64, no sections
            std.mem.writeInt(u32, seg[0..4], 0x19, .little); // LC_SEGMENT_64
            std.mem.writeInt(u32, seg[4..8], 72, .little);
            try commands.appendSlice(allocator, &seg);
            ncmds += 1;
        }
    }
    if (weak) |name| {
        try Cmd.dylib(&commands, allocator, 0x80000018, name); // LC_LOAD_WEAK_DYLIB
        ncmds += 1;
    }
    const out = try allocator.alloc(u8, 32 + commands.items.len);
    @memset(out[0..32], 0);
    std.mem.writeInt(u32, out[0..4], 0xfeedfacf, .little); // MH_MAGIC_64
    std.mem.writeInt(u32, out[12..16], 2, .little); // MH_EXECUTE
    std.mem.writeInt(u32, out[16..20], ncmds, .little);
    std.mem.writeInt(u32, out[20..24], @intCast(commands.items.len), .little);
    @memcpy(out[32..], commands.items);
    return out;
}

fn problems(l: linkage.Linkage, floors: linkage.Floors) !struct { count: usize, text: []u8 } {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    const count = try linkage.check(l, floors, &out.writer);
    return .{ .count = count, .text = try testing.allocator.dupe(u8, out.written()) };
}

test "an ELF binary's DT_NEEDED sonames are read in the file's order" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const bytes = try elf(arena.allocator(), &.{ "libm.so.6", "libc.so.6", "ld-linux-x86-64.so.2" }, &.{});
    const l = try linkage.read(arena.allocator(), bytes);
    try testing.expectEqual(linkage.Format.elf, l.format);
    try testing.expectEqual(@as(usize, 3), l.libraries.len);
    try testing.expectEqualStrings("libm.so.6", l.libraries[0]);
    try testing.expectEqualStrings("libc.so.6", l.libraries[1]);
    try testing.expectEqualStrings("ld-linux-x86-64.so.2", l.libraries[2]);
    try testing.expectEqual(@as(?std.SemanticVersion, null), l.max_glibc);
}

test "the 2026-11-27 nightly's libsqlite3.so.0 fails the check: it is not glibc's" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const bytes = try elf(arena.allocator(), &.{ "libsqlite3.so.0", "libm.so.6", "libc.so.6" }, &.{});
    const p = try problems(try linkage.read(arena.allocator(), bytes), .{});
    defer testing.allocator.free(p.text);
    try testing.expectEqual(@as(usize, 1), p.count);
    try testing.expect(std.mem.indexOf(u8, p.text, "loads libsqlite3.so.0, which is not the system's") != null);
}

test "only glibc's own libraries pass on ELF: not libgcc_s, libstdc++ or libz" {
    for ([_][]const u8{ "libc.so.6", "libm.so.6", "libpthread.so.0", "libdl.so.2", "librt.so.1", "libresolv.so.2", "ld-linux-aarch64.so.1" }) |name| {
        try testing.expect(linkage.isSystemLibrary(.elf, name));
    }
    for ([_][]const u8{ "libgcc_s.so.1", "libstdc++.so.6", "libz.so.1", "libsqlite3.so.0", "libv8.so", "libc.so" }) |name| {
        try testing.expect(!linkage.isSystemLibrary(.elf, name));
    }
}

test "the highest GLIBC_x.y across every library's Verneed entries is the binary's requirement" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const bytes = try elf(arena.allocator(), &.{ "libm.so.6", "libc.so.6" }, &.{
        .{ .file = "libm.so.6", .names = &.{ "GLIBC_2.2.5", "GLIBC_2.29" } },
        .{ .file = "libc.so.6", .names = &.{ "GLIBC_2.3.4", "GLIBC_PRIVATE", "GLIBC_2.43", "GLIBC_2.38" } },
    });
    const l = try linkage.read(arena.allocator(), bytes);
    try testing.expectEqual(std.SemanticVersion{ .major = 2, .minor = 43, .patch = 0 }, l.max_glibc.?);

    // The 2026-11-27 linux-x86_64 nightly: GLIBC_2.43, against a 2.31 floor.
    const p = try problems(l, .{ .glibc = .{ .major = 2, .minor = 31, .patch = 0 } });
    defer testing.allocator.free(p.text);
    try testing.expectEqual(@as(usize, 1), p.count);
    try testing.expect(std.mem.indexOf(u8, p.text, "requires GLIBC_2.43, above the stated floor 2.31") != null);

    // At the floor, or with no floor stated, it passes.
    const at = try problems(l, .{ .glibc = .{ .major = 2, .minor = 43, .patch = 0 } });
    defer testing.allocator.free(at.text);
    try testing.expectEqual(@as(usize, 0), at.count);
}

test "GLIBC version names parse; other version names are not glibc's" {
    try testing.expectEqual(std.SemanticVersion{ .major = 2, .minor = 31, .patch = 0 }, linkage.glibcVersion("GLIBC_2.31").?);
    try testing.expectEqual(std.SemanticVersion{ .major = 2, .minor = 3, .patch = 4 }, linkage.glibcVersion("GLIBC_2.3.4").?);
    try testing.expectEqual(@as(?std.SemanticVersion, null), linkage.glibcVersion("GLIBC_PRIVATE"));
    try testing.expectEqual(@as(?std.SemanticVersion, null), linkage.glibcVersion("GCC_3.0"));
    try testing.expectEqual(@as(?std.SemanticVersion, null), linkage.glibcVersion("GLIBC_2"));
    try testing.expectEqual(@as(?std.SemanticVersion, null), linkage.parseVersion("2.31.0.1"));
}

test "a Mach-O binary's load commands give its dylibs, weak ones included; other commands are skipped" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const bytes = try macho(arena.allocator(), &.{
        "/System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation",
        "/usr/lib/libSystem.B.dylib",
    }, "/usr/lib/libobjc.A.dylib");
    const l = try linkage.read(arena.allocator(), bytes);
    try testing.expectEqual(linkage.Format.macho, l.format);
    try testing.expectEqual(@as(usize, 3), l.libraries.len);
    try testing.expectEqualStrings("/usr/lib/libSystem.B.dylib", l.libraries[1]);
    try testing.expectEqualStrings("/usr/lib/libobjc.A.dylib", l.libraries[2]);
    const p = try problems(l, .{});
    defer testing.allocator.free(p.text);
    try testing.expectEqual(@as(usize, 0), p.count);
}

test "the 2026-11-27 macOS nightly's /usr/lib/libsqlite3.dylib fails the check" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const bytes = try macho(arena.allocator(), &.{
        "/System/Library/Frameworks/CoreText.framework/Versions/A/CoreText",
        "/usr/lib/libSystem.B.dylib",
        "/usr/lib/libsqlite3.dylib",
    }, null);
    const p = try problems(try linkage.read(arena.allocator(), bytes), .{});
    defer testing.allocator.free(p.text);
    try testing.expectEqual(@as(usize, 1), p.count);
    try testing.expect(std.mem.indexOf(u8, p.text, "loads /usr/lib/libsqlite3.dylib") != null);
}

test "on macOS only libSystem, libobjc and the system frameworks pass" {
    try testing.expect(linkage.isSystemLibrary(.macho, "/System/Library/Frameworks/SystemConfiguration.framework/Versions/A/SystemConfiguration"));
    for ([_][]const u8{
        "/usr/lib/libsqlite3.dylib",
        "/usr/lib/libc++.1.dylib",
        "/usr/lib/libz.1.dylib",
        "/opt/homebrew/lib/libv8.dylib",
        "@rpath/libv8.dylib",
        "/System/Library/PrivateFrameworks/Foo.framework/Foo",
        "/System/Library/Frameworks/",
    }) |name| try testing.expect(!linkage.isSystemLibrary(.macho, name));
}

test "a file that is neither, or is cut short, is refused rather than read as clean" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    try testing.expectError(error.NotAnObject, linkage.read(arena.allocator(), "#!/bin/sh\necho hi\n"));
    const whole = try elf(arena.allocator(), &.{"libc.so.6"}, &.{});
    // The last section header's offset and size are gone: 40 of its 64 bytes.
    try testing.expectError(error.Truncated, linkage.read(arena.allocator(), whole[0 .. whole.len - 40]));
    const mach = try macho(arena.allocator(), &.{"/usr/lib/libSystem.B.dylib"}, null);
    try testing.expectError(error.Truncated, linkage.read(arena.allocator(), mach[0 .. mach.len - 4]));
}

/// A Mach-O 64 executable with an LC_BUILD_VERSION for `platform` naming
/// `minos` (xxxx.yy.zz in nibbles) and an LC_LOAD_DYLIB of libSystem.
fn machoWithMinos(allocator: std.mem.Allocator, platform: u32, minos: u32) ![]u8 {
    var cmds: [24 + 56]u8 = @splat(0);
    std.mem.writeInt(u32, cmds[0..4], 0x32, .little); // LC_BUILD_VERSION
    std.mem.writeInt(u32, cmds[4..8], 24, .little);
    std.mem.writeInt(u32, cmds[8..12], platform, .little);
    std.mem.writeInt(u32, cmds[12..16], minos, .little);
    std.mem.writeInt(u32, cmds[16..20], 0x001b0000, .little); // sdk 27.0
    std.mem.writeInt(u32, cmds[24..28], 0xc, .little); // LC_LOAD_DYLIB
    std.mem.writeInt(u32, cmds[28..32], 56, .little);
    std.mem.writeInt(u32, cmds[32..36], 24, .little);
    @memcpy(cmds[48..][0.."/usr/lib/libSystem.B.dylib".len], "/usr/lib/libSystem.B.dylib");
    const out = try allocator.alloc(u8, 32 + cmds.len);
    @memset(out[0..32], 0);
    std.mem.writeInt(u32, out[0..4], 0xfeedfacf, .little);
    std.mem.writeInt(u32, out[16..20], 2, .little);
    std.mem.writeInt(u32, out[20..24], cmds.len, .little);
    @memcpy(out[32..], &cmds);
    return out;
}

test "a Mach-O binary's minimum macOS is held to the stated floor: a native build names the build machine's" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    // minos 27.0 - what a build for the build machine's own macOS names.
    const native = try linkage.read(arena.allocator(), try machoWithMinos(arena.allocator(), 1, 0x001b0000));
    try testing.expectEqual(std.SemanticVersion{ .major = 27, .minor = 0, .patch = 0 }, native.min_macos.?);
    try testing.expectEqualStrings("/usr/lib/libSystem.B.dylib", native.libraries[0]);
    const p = try problems(native, .{ .macos = .{ .major = 13, .minor = 0, .patch = 0 } });
    defer testing.allocator.free(p.text);
    try testing.expectEqual(@as(usize, 1), p.count);
    try testing.expect(std.mem.indexOf(u8, p.text, "needs macOS 27.0, above the stated floor 13.0") != null);

    const floor = try linkage.read(arena.allocator(), try machoWithMinos(arena.allocator(), 1, 0x000d0000));
    const ok = try problems(floor, .{ .macos = .{ .major = 13, .minor = 0, .patch = 0 } });
    defer testing.allocator.free(ok.text);
    try testing.expectEqual(@as(usize, 0), ok.count);

    // An iOS build version is not a macOS one.
    const ios = try linkage.read(arena.allocator(), try machoWithMinos(arena.allocator(), 2, 0x00110000));
    try testing.expectEqual(@as(?std.SemanticVersion, null), ios.min_macos);
}

test "Mach-O versions are nibble-encoded xxxx.yy.zz" {
    try testing.expectEqual(std.SemanticVersion{ .major = 12, .minor = 0, .patch = 0 }, linkage.nibbleVersion(0x000c0000));
    try testing.expectEqual(std.SemanticVersion{ .major = 10, .minor = 15, .patch = 7 }, linkage.nibbleVersion(0x000a0f07));
}
