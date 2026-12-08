//! tools/release/bundle_archive.zig: the release library as one archive
//! (GitHub #116). The whole proof is the nightly's C consumer linking only
//! the shipped files (examples/c-consumer); these pin the tool's parts.

const std = @import("std");
const testing = std.testing;
const bundle = @import("release_bundle_archive");

/// An ar archive of one member `name` whose data starts with `data`.
fn archive(comptime name: []const u8, comptime data: []const u8) []const u8 {
    const size = std.fmt.comptimePrint("{d}", .{data.len});
    const spaces = "                ";
    return "!<arch>\n" ++ name ++ spaces[0 .. 16 - name.len] ++ "0           0     0     644     " ++ size ++ spaces[0 .. 10 - size.len] ++ "`\n" ++ data;
}

test "the archive format is the members': Mach-O or a BSD name is darwin, ELF gnu" {
    try testing.expectEqual(bundle.Format.darwin, bundle.formatOf(archive("a.o/", "\xcf\xfa\xed\xfe\x0c\x00\x00\x01")));
    try testing.expectEqual(bundle.Format.darwin, bundle.formatOf(archive("#1/12", "a_long_name.o")));
    try testing.expectEqual(bundle.Format.darwin, bundle.formatOf(archive("__.SYMDEF SORTED", "\x00\x00\x00\x00")));
    try testing.expectEqual(bundle.Format.gnu, bundle.formatOf(archive("a.o/", "\x7fELF\x02\x01\x01\x00")));
    try testing.expectEqual(bundle.Format.gnu, bundle.formatOf(archive("/", "\x00\x00\x00\x00")));
    try testing.expectEqual(bundle.Format.gnu, bundle.formatOf("not an archive"));
}

test "the link line: each system library and framework once, in order" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqualStrings("-lm -lpthread -ldl\n", try bundle.linkLine(a, "macos", "none", &.{ "m", "pthread", "m", "dl" }, &.{}));
    try testing.expectEqualStrings("-framework CoreFoundation -framework Security\n", try bundle.linkLine(a, "macos", "none", &.{}, &.{ "CoreFoundation", "Security", "CoreFoundation" }));
    try testing.expectEqualStrings("\n", try bundle.linkLine(a, "macos", "none", &.{}, &.{}));
}

test "the link line of a glibc target names glibc's split libraries: a system cc links only what it is told (#225)" {
    // GitHub #225: the 12-08 linux-x86_64 libcrane's crane-link.txt was `-lgcc_s`,
    // and a gcc/GNU ld link of examples/c-consumer failed on libm's symbols
    // (nearbyint, pow, atan2...). A Zig link adds libm by itself, so the graph
    // never names it, and the release's own check linked with zig cc. Before
    // glibc 2.34 (the floor is 2.31) libm, libpthread, libdl and librt are
    // libraries of their own.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqualStrings("-lgcc_s -lm -lpthread -ldl -lrt\n", try bundle.linkLine(a, "linux", "gnu", &.{"gcc_s"}, &.{}));
    // Each once, the graph's own first.
    try testing.expectEqualStrings("-lm -lgcc_s -lpthread -ldl -lrt\n", try bundle.linkLine(a, "linux", "gnu", &.{ "m", "gcc_s" }, &.{}));
    try testing.expectEqualStrings("-lm -lpthread -ldl -lrt\n", try bundle.linkLine(a, "linux", "gnueabihf", &.{}, &.{}));
    // Not another C library's, nor macOS's (libSystem holds them).
    try testing.expectEqualStrings("-lgcc_s\n", try bundle.linkLine(a, "linux", "musl", &.{"gcc_s"}, &.{}));
    try testing.expectEqualStrings("-framework Security\n", try bundle.linkLine(a, "macos", "none", &.{}, &.{"Security"}));
}

test "the target comes as Zig's triple: its OS and ABI tags, versions dropped" {
    // build.zig passes the library's target whole (std.Target.zigTriple) and decides
    // nothing about it (lint-build): the tool reads the tags it needs.
    const linux = bundle.triple("x86_64-linux.4.19...6.18-gnu.2.31").?;
    try testing.expectEqualStrings("linux", linux.os);
    try testing.expectEqualStrings("gnu", linux.abi);
    const mac = bundle.triple("aarch64-macos.13.0...26.1-none").?;
    try testing.expectEqualStrings("macos", mac.os);
    try testing.expectEqualStrings("none", mac.abi);
    try testing.expect(bundle.triple("x86_64-linux") == null);
    try testing.expect(bundle.triple("a-b-c-d") == null);
}

test "zig ar appends every input's members in order, then writes the symbol table" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const cmds = try bundle.arCommands(a, "/z/zig", .darwin, "out.a", &.{ "crane.a", "v8.a" });
    try testing.expectEqualStrings("/z/zig ar qcL --format=darwin out.a crane.a v8.a", try std.mem.join(a, " ", cmds[0]));
    try testing.expectEqualStrings("/z/zig ar s --format=darwin out.a", try std.mem.join(a, " ", cmds[1]));
}
