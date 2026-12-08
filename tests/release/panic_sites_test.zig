//! tools/release/panic_sites.zig: `crane_release panic-sites <tag> <target>
//! <offset>` (queue 270, [ruling infra1-8]): every branch into the merged
//! panic block a crash frame's module offset lands in, each with its
//! inline chain - what `atos -i` showed by hand for the 12-06 macos-arm64
//! crash, whose four checks shared one panic call (Zig has no `nomerge`:
//! codeberg.org/ziglang/zig/issues/37915). The fixtures are llvm-objdump,
//! llvm-dwarfdump and llvm-symbolizer output of real nightlies, cut short.

const std = @import("std");
const testing = std.testing;
const ps = @import("release_panic_sites");

test "panic-sites: the command line - [--dry-run] <tag> <target> <offset>, the offset hex with or without 0x" {
    // [ruling infra2-9]: the 12-08 dry run's `crane_release panic-sites --dry-run
    // nightly-2026-12-08 linux-x86_64 0x4f5de3c` failed "linux-x86_64: unknown
    // argument" - the tool's shared option loop took one positional only.
    const dry = try ps.parseArgs(&.{ "--dry-run", "nightly-2026-12-08", "linux-x86_64", "0x4f5de3c" });
    try testing.expect(dry.dry_run);
    try testing.expectEqualStrings("nightly-2026-12-08", dry.tag);
    try testing.expectEqualStrings("linux-x86_64", dry.target);
    try testing.expectEqual(@as(u64, 0x4f5de3c), dry.offset);
    const nightly = try ps.parseArgs(&.{ "nightly-2026-12-07", "macos-arm64", "14606c7" });
    try testing.expect(!nightly.dry_run);
    try testing.expectEqualStrings("macos-arm64", nightly.target);
    try testing.expectEqual(@as(u64, 0x14606c7), nightly.offset);
    try testing.expectError(error.Usage, ps.parseArgs(&.{ "--dry-run", "nightly-2026-12-08", "linux-x86_64" }));
    try testing.expectError(error.Usage, ps.parseArgs(&.{ "a", "b", "c", "d" }));
    try testing.expectError(error.Usage, ps.parseArgs(&.{ "--targets=x", "a", "b", "c" }));
    try testing.expectError(error.Offset, ps.parseArgs(&.{ "nightly-2026-12-08", "linux-x86_64", "0xzz" }));
}

test "panic-sites: the module's load address from its program's headers - an ELF's lowest PT_LOAD, a Mach-O's __TEXT" {
    // ELF64: e_phoff 64, e_phentsize 56, e_phnum 2; a PT_NOTE, then a
    // PT_LOAD at 0x1000000 (the 12-07 linux-x86_64 nightly's).
    var elf: [64 + 2 * 56]u8 = @splat(0);
    @memcpy(elf[0..4], "\x7fELF");
    elf[4] = 2;
    elf[5] = 1;
    std.mem.writeInt(u64, elf[32..40], 64, .little);
    std.mem.writeInt(u16, elf[54..56], 56, .little);
    std.mem.writeInt(u16, elf[56..58], 2, .little);
    std.mem.writeInt(u32, elf[64..68], 4, .little); // PT_NOTE
    std.mem.writeInt(u64, elf[64 + 16 ..][0..8], 0x400, .little);
    std.mem.writeInt(u32, elf[120..124], 1, .little); // PT_LOAD
    std.mem.writeInt(u64, elf[120 + 16 ..][0..8], 0x1000000, .little);
    try testing.expectEqual(@as(?u64, 0x1000000), ps.loadAddress(&elf));

    // Mach-O 64: one LC_SEGMENT_64 __PAGEZERO, then __TEXT at 0x100000000.
    var macho: [32 + 2 * 72]u8 = @splat(0);
    std.mem.writeInt(u32, macho[0..4], 0xfeedfacf, .little);
    std.mem.writeInt(u32, macho[16..20], 2, .little);
    std.mem.writeInt(u32, macho[20..24], 2 * 72, .little);
    for (0..2) |i| {
        const at = 32 + i * 72;
        std.mem.writeInt(u32, macho[at..][0..4], 0x19, .little);
        std.mem.writeInt(u32, macho[at + 4 ..][0..4], 72, .little);
        @memcpy(macho[at + 8 ..][0..10], if (i == 0) "__PAGEZERO" else "__TEXT\x00\x00\x00\x00");
        std.mem.writeInt(u64, macho[at + 24 ..][0..8], if (i == 0) 0 else 0x100000000, .little);
    }
    try testing.expectEqual(@as(?u64, 0x100000000), ps.loadAddress(&macho));
    try testing.expectEqual(@as(?u64, null), ps.loadAddress("not a program"));
}

test "panic-sites: the function around the address, from llvm-dwarfdump --lookup" {
    const text =
        \\0x001da72b: DW_TAG_compile_unit
        \\              DW_AT_name    ("crane-nightly")
        \\              DW_AT_low_pc    (0x0000000000000000)
        \\0x00d1ae17:   DW_TAG_subprogram
        \\                DW_AT_low_pc    (0x0000000005087ec0)
        \\                DW_AT_high_pc    (0x0000000005088ebe)
        \\                DW_AT_name    ("queueLongAnimationFrameEntry")
        \\
    ;
    const f = ps.parseLookup(text).?;
    try testing.expectEqual(@as(u64, 0x5087ec0), f.low);
    try testing.expectEqual(@as(u64, 0x5088ebe), f.high);
    try testing.expect(ps.parseLookup("0x1: DW_TAG_compile_unit\n") == null);
    // As llvm-dwarfdump prints it: a tab before each value.
    const tabbed = ps.parseLookup("0x2:   DW_TAG_subprogram\n    DW_AT_low_pc\t(0x0000000000000010)\n    DW_AT_high_pc\t(0x0000000000000020)\n").?;
    try testing.expectEqual(@as(u64, 0x20), tabbed.high);
}

/// aarch64, as llvm-objdump -d --no-show-raw-insn prints it: four checks
/// branch to one block that calls the panic (the 12-06 shape), one of them
/// from after the block.
const aarch64_text =
    \\
    \\crane-nightly:    file format mach-o arm64
    \\
    \\Disassembly of section __TEXT,__text:
    \\
    \\0000000100bd2a00 <_frame_timing.queueLongAnimationFrameEntry>:
    \\100bd2a00:      stp    x29, x30, [sp, #-0x10]!
    \\100bd2a04:      cbz    x0, 0x100bd2a30 <_frame_timing.queueLongAnimationFrameEntry+0x30>
    \\100bd2a08:      ldr    x8, [x0, #0x90]
    \\100bd2a0c:      cbnz    x8, 0x100bd2a30 <_frame_timing.queueLongAnimationFrameEntry+0x30>
    \\100bd2a10:      tbnz    w8, #0x3, 0x100bd2a30 <_frame_timing.queueLongAnimationFrameEntry+0x30>
    \\100bd2a14:      b.hi    0x100bd2a20 <_frame_timing.queueLongAnimationFrameEntry+0x20>
    \\100bd2a18:      ldp    x29, x30, [sp], #0x10
    \\100bd2a1c:      ret
    \\100bd2a20:      add    x0, x0, #0x1
    \\100bd2a24:      b    0x100bd2a3c <_frame_timing.queueLongAnimationFrameEntry+0x3c>
    \\100bd2a28:      nop
    \\100bd2a2c:      b    0x100bd2a18 <_frame_timing.queueLongAnimationFrameEntry+0x18>
    \\100bd2a30:      mov    x0, #0x0
    \\100bd2a34:      mov    x1, #0x0
    \\100bd2a38:      bl    0x1011f2000 <_debug.FullPanic.reachedUnreachable>
    \\100bd2a3c:      cmp    x0, #0x4
    \\100bd2a40:      b.eq    0x100bd2a30 <_frame_timing.queueLongAnimationFrameEntry+0x30>
    \\100bd2a44:      b    0x100bd2a18 <_frame_timing.queueLongAnimationFrameEntry+0x18>
    \\
;

test "panic-sites: aarch64 - the merged block the address is in, and every branch into it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const insns = try ps.parseDisassembly(a, aarch64_text);
    try testing.expectEqual(@as(usize, 18), insns.len);
    try testing.expectEqual(@as(u64, 0x100bd2a04), insns[1].address);
    try testing.expectEqualStrings("cbz", insns[1].mnemonic);
    try testing.expectEqual(@as(?u64, 0x100bd2a30), insns[1].target);
    // tbnz's bit number (#0x3) is no target.
    try testing.expectEqual(@as(?u64, 0x100bd2a30), insns[4].target);
    // A call is no branch into a block; an immediate is no target.
    try testing.expectEqual(ps.Transfer.call, insns[14].transfer);
    try testing.expectEqual(@as(?u64, null), insns[12].target);

    // The crash frame: inside the `bl` (a return address less one).
    const at = ps.indexAt(insns, 0x100bd2a3b).?;
    try testing.expectEqual(@as(u64, 0x100bd2a38), insns[at].address);
    const block = ps.blockStart(insns, at);
    try testing.expectEqual(@as(u64, 0x100bd2a30), block);
    const sites = try ps.sitesInto(a, insns, block);
    try testing.expectEqual(@as(usize, 4), sites.len);
    const want = [_]u64{ 0x100bd2a04, 0x100bd2a0c, 0x100bd2a10, 0x100bd2a40 };
    for (sites, want) |s, w| {
        try testing.expectEqual(w, s.address);
        try testing.expect(!s.fallthrough);
    }
}

/// x86_64 (the 12-07 linux-x86_64 nightly): noreturn calls laid out one
/// after another, each its own block; a block that the code before it falls
/// into.
const x86_text =
    \\ 5087ec0:          pushq    %rbp
    \\ 5087eeb:          cmpq    $0x0, 0x90(%rdx)
    \\ 5087ef3:          jne    0x5088e9f <.text+0x2841e9f>
    \\ 5087ef9:          cmpq    $0x0, 0xc8(%r8)
    \\ 5087f01:          je    0x5088ea7 <.text+0x2841ea7>
    \\ 5087f07:          movq    -0x148(%rbp), %rax
    \\ 5087f0e:          jmp    0x5087f30 <.text+0x2840f30>
    \\ 5088e9f:          movq    %r8, %rdi
    \\ 5088ea2:          callq    0x5089090 <.text+0x2842090>
    \\ 5088ea7:          callq    0x6bd1ff0 <.text+0x438aff0>
    \\ 5088eac:          callq    0x6614470 <.text+0x3dcd470>
    \\ 5088eb1:          ud2
    \\
;

test "panic-sites: x86_64 - a block entered by a branch, and one that the code before it may fall into" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const insns = try ps.parseDisassembly(a, x86_text);
    try testing.expectEqual(@as(usize, 12), insns.len);
    // As llvm-objdump prints it: tabs between the fields.
    const tabbed = try ps.parseDisassembly(a, " 5087ef3:      \tjne\t0x5088e9f <.text+0x2841e9f>\n");
    try testing.expectEqual(@as(?u64, 0x5088e9f), tabbed[0].target);
    try testing.expectEqual(ps.Transfer.branch, insns[2].transfer);
    try testing.expectEqual(ps.Transfer.jump, insns[6].transfer);
    try testing.expectEqual(ps.Transfer.trap, insns[11].transfer);
    // A memory operand's displacement is no target.
    try testing.expectEqual(@as(?u64, null), insns[1].target);

    // The call at 0x5088ea7 is a branch target: its block starts there.
    const at = ps.indexAt(insns, 0x5088eab).?;
    const block = ps.blockStart(insns, at);
    try testing.expectEqual(@as(u64, 0x5088ea7), block);
    const sites = try ps.sitesInto(a, insns, block);
    // je from 0x5087f01, and the call before it, which falls through
    // unless it never returns.
    try testing.expectEqual(@as(usize, 2), sites.len);
    try testing.expectEqual(@as(u64, 0x5087f01), sites[0].address);
    try testing.expect(!sites[0].fallthrough);
    try testing.expectEqual(@as(u64, 0x5088ea2), sites[1].address);
    try testing.expect(sites[1].fallthrough);

    // The call at 0x5088ea2: its block starts at the jne's target.
    const at2 = ps.indexAt(insns, 0x5088ea6).?;
    try testing.expectEqual(@as(u64, 0x5088e9f), ps.blockStart(insns, at2));
}

test "panic-sites: llvm-symbolizer's inline chains, paths cut to the repository's" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const json =
        \\[{"Address":"0x5087ef3","ModuleName":"x.debug","Symbol":[{"Column":71,"Discriminator":0,"FileName":"/opt/crane/src/lib/zig/std/array_list.zig","FunctionName":"array_list.Aligned.assertUnlocked","Line":45,"StartAddress":"0x5087ec0","StartFileName":"","StartLine":0},{"Column":5,"Discriminator":0,"FileName":"/opt/crane/src/src/dom/frame_timing.zig","FunctionName":"frame_timing.queueLongAnimationFrameEntry","Line":737,"StartAddress":"0x5087ec0","StartFileName":"/opt/crane/src/src/dom/frame_timing.zig","StartLine":722}]},
        \\{"Address":"0x5087f01","ModuleName":"x.debug","Symbol":[{"Column":5,"Discriminator":0,"FileName":"/opt/crane/src/src/dom/frame_timing.zig","FunctionName":"frame_timing.queueLongAnimationFrameEntry","Line":734,"StartAddress":"0x5087ec0","StartFileName":"/opt/crane/src/src/dom/frame_timing.zig","StartLine":722}]}]
    ;
    const chains = try ps.parseSymbolizer(arena.allocator(), json);
    try testing.expectEqual(@as(usize, 2), chains.len);
    try testing.expectEqual(@as(usize, 2), chains[0].len);
    try testing.expectEqualStrings("array_list.Aligned.assertUnlocked", chains[0][0].function);
    try testing.expectEqualStrings("lib/zig/std/array_list.zig", chains[0][0].file);
    try testing.expectEqual(@as(u32, 45), chains[0][0].line);
    try testing.expectEqualStrings("src/dom/frame_timing.zig", chains[0][1].file);
    try testing.expectEqual(@as(u32, 737), chains[0][1].line);
    try testing.expectEqual(@as(u32, 734), chains[1][0].line);
}

test "panic-sites: its doc names the Zig issue it works around" {
    try testing.expectEqualStrings("https://codeberg.org/ziglang/zig/issues/37915", ps.zig_issue);
}
