//! `crane_release panic-sites <tag> <target> <offset>` (queue 270,
//! [ruling infra1-8]): which checks a crash frame's panic call stands for.
//!
//! In ReleaseSafe every failed safety check of a function calls the same
//! panic handler with the same arguments, and LLVM tail-merges those
//! noreturn calls: several checks branch to ONE call, whose DWARF location
//! is line 0. The nightly's 12-06 macos-arm64 crash was such a call -
//! `bl FullPanic.reachedUnreachable`, entered by four branches - and its
//! report named no check (`atos -i` said frame_timing.zig:0). Zig has no
//! way to keep the calls apart (no `nomerge` for its safety calls; the
//! issue we filed: codeberg.org/ziglang/zig/issues/37915), and Crane's own
//! checks give each site a callee of its own only where they are used
//! (src/base/invariant.zig). For every other merged call this command does
//! what `atos -i` did by hand: from the nightly's archived symbols
//! (~/crane-release-assets/symbols/<tag>/) and its program
//! (~/crane-release-assets/builds/<tag>/), it finds the function and the
//! basic block the frame's offset is in, every branch into that block (and
//! the instruction before it, when that may fall into it), and each
//! branch's source line with its inline chain - the candidate checks.
//!
//! The work is LLVM's tools (llvm-dwarfdump --lookup, llvm-objdump -d,
//! llvm-symbolizer --inlines; LLVM 21 is on the release host for
//! llvm-objcopy); this file reads what they print. Pure: the command in
//! tools/release/main.zig runs them.

const std = @import("std");
const Allocator = std.mem.Allocator;
const mem = std.mem;

/// The Zig issue this works around.
pub const zig_issue = "https://codeberg.org/ziglang/zig/issues/37915";

/// The command's arguments after `panic-sites`: `[--dry-run] <nightly tag>
/// <target> <module offset>`. The command takes its own arguments - the
/// tool's shared option loop takes one positional argument
/// ([ruling infra2-9]: the 12-08 dry run's call failed there).
pub const Args = struct { dry_run: bool, tag: []const u8, target: []const u8, offset: u64 };

/// `args` as `Args`: Usage for any other shape, Offset when the offset is
/// not hex (with or without 0x). The target's name is checked by the caller
/// (tools/release/targets.zig).
pub fn parseArgs(args: []const []const u8) error{ Usage, Offset }!Args {
    const dry_run = args.len > 0 and mem.eql(u8, args[0], "--dry-run");
    const rest = args[@intFromBool(dry_run)..];
    if (rest.len != 3) return error.Usage;
    for (rest) |arg| if (arg.len == 0 or arg[0] == '-') return error.Usage;
    const hex = if (mem.startsWith(u8, rest[2], "0x")) rest[2][2..] else rest[2];
    const offset = std.fmt.parseUnsigned(u64, hex, 16) catch return error.Offset;
    return .{ .dry_run = dry_run, .tag = rest[0], .target = rest[1], .offset = offset };
}

/// The address a module's offsets count from, from its program file's
/// headers: an ELF's lowest PT_LOAD vaddr, a 64-bit Mach-O's __TEXT vmaddr
/// - where crash_handler.zig's module table starts the module, and what a
/// symbolizer adds an offset to (Sentry's symbolic, `load_address`). Null
/// for anything else. `bytes` need hold only the headers.
pub fn loadAddress(bytes: []const u8) ?u64 {
    const le = std.builtin.Endian.little;
    if (bytes.len >= 64 and mem.eql(u8, bytes[0..4], "\x7fELF") and bytes[4] == 2) {
        const phoff: usize = std.math.cast(usize, mem.readInt(u64, bytes[32..40], le)) orelse return null;
        const phentsize = mem.readInt(u16, bytes[54..56], le);
        const phnum = mem.readInt(u16, bytes[56..58], le);
        if (phentsize < 56) return null;
        var low: ?u64 = null;
        for (0..phnum) |i| {
            const at = phoff + i * phentsize;
            if (at + 56 > bytes.len) return null;
            if (mem.readInt(u32, bytes[at..][0..4], le) != 1) continue; // PT_LOAD
            const vaddr = mem.readInt(u64, bytes[at + 16 ..][0..8], le);
            low = if (low) |l| @min(l, vaddr) else vaddr;
        }
        return low;
    }
    if (bytes.len >= 32 and mem.readInt(u32, bytes[0..4], le) == 0xfeedfacf) {
        const ncmds = mem.readInt(u32, bytes[16..20], le);
        var at: usize = 32;
        for (0..ncmds) |_| {
            if (at + 8 > bytes.len) return null;
            const cmd = mem.readInt(u32, bytes[at..][0..4], le);
            const size = mem.readInt(u32, bytes[at + 4 ..][0..4], le);
            if (size < 8) return null;
            if (cmd == 0x19 and at + 32 <= bytes.len and mem.eql(u8, bytes[at + 8 ..][0..7], "__TEXT\x00")) {
                return mem.readInt(u64, bytes[at + 24 ..][0..8], le);
            }
            at += size;
        }
    }
    return null;
}

/// A function's bounds: [low, high).
pub const Function = struct { low: u64, high: u64 };

/// The first DW_TAG_subprogram's bounds in `llvm-dwarfdump --lookup=<addr>`'s
/// output (the function the address is in; the compile unit's own
/// low_pc comes before it and is not one).
pub fn parseLookup(text: []const u8) ?Function {
    var in_subprogram = false;
    var low: ?u64 = null;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (mem.indexOf(u8, line, "DW_TAG_")) |_| {
            if (in_subprogram) break;
            in_subprogram = mem.endsWith(u8, line, "DW_TAG_subprogram");
            continue;
        }
        if (!in_subprogram) continue;
        if (attributeHex(line, "DW_AT_low_pc")) |v| low = v;
        if (attributeHex(line, "DW_AT_high_pc")) |high| {
            const l = low orelse return null;
            return if (high > l) .{ .low = l, .high = high } else null;
        }
    }
    return null;
}

/// `<name> (0x<hex>)` (a tab or spaces between): the value.
fn attributeHex(line: []const u8, name: []const u8) ?u64 {
    if (!mem.startsWith(u8, line, name)) return null;
    const rest = mem.trim(u8, line[name.len..], " \t");
    if (!mem.startsWith(u8, rest, "(0x") or !mem.endsWith(u8, rest, ")")) return null;
    return std.fmt.parseUnsigned(u64, rest[3 .. rest.len - 1], 16) catch null;
}

/// What an instruction does to the flow of control.
pub const Transfer = enum {
    none,
    /// A conditional branch: its target, or the next instruction.
    branch,
    /// An unconditional jump: never the next instruction.
    jump,
    ret,
    /// A trap (ud2, brk, udf): never the next instruction.
    trap,
    /// A call: the next instruction, unless the callee never returns.
    call,
};

pub const Insn = struct {
    address: u64,
    mnemonic: []const u8,
    /// A branch's or jump's direct target.
    target: ?u64 = null,
    transfer: Transfer = .none,
};

/// The instruction lines of `llvm-objdump -d --no-show-raw-insn`
/// (`<hex address>: <mnemonic> <operands>`, tabs or spaces between); every
/// other line (headers, labels, blank) is skipped. Slices of `text`.
pub fn parseDisassembly(a: Allocator, text: []const u8) ![]const Insn {
    var out: std.ArrayList(Insn) = .empty;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        const colon = mem.indexOfScalar(u8, line, ':') orelse continue;
        if (colon == 0 or line.len == colon + 1 or (line[colon + 1] != ' ' and line[colon + 1] != '\t')) continue;
        const address = std.fmt.parseUnsigned(u64, line[0..colon], 16) catch continue;
        var words = mem.tokenizeAny(u8, line[colon + 1 ..], " \t");
        const mnemonic = words.next() orelse continue;
        const transfer = transferOf(mnemonic);
        var insn: Insn = .{ .address = address, .mnemonic = mnemonic, .transfer = transfer };
        if (transfer == .branch or transfer == .jump) insn.target = directTarget(words.rest());
        try out.append(a, insn);
    }
    return out.items;
}

/// aarch64 and x86_64 mnemonics as llvm-objdump prints them.
fn transferOf(m: []const u8) Transfer {
    const eq = mem.eql;
    // aarch64
    if (eq(u8, m, "b")) return .jump;
    if (eq(u8, m, "br") or eq(u8, m, "braa") or eq(u8, m, "brab")) return .jump;
    if (mem.startsWith(u8, m, "b.") or mem.startsWith(u8, m, "bc.")) return .branch;
    if (eq(u8, m, "cbz") or eq(u8, m, "cbnz") or eq(u8, m, "tbz") or eq(u8, m, "tbnz")) return .branch;
    if (eq(u8, m, "bl") or eq(u8, m, "blr") or eq(u8, m, "blraa") or eq(u8, m, "blrab")) return .call;
    if (eq(u8, m, "brk") or eq(u8, m, "udf") or eq(u8, m, "hlt")) return .trap;
    // x86_64
    if (eq(u8, m, "jmp") or eq(u8, m, "jmpq")) return .jump;
    if (eq(u8, m, "call") or eq(u8, m, "callq")) return .call;
    if (eq(u8, m, "ud2") or eq(u8, m, "ud1") or eq(u8, m, "int3")) return .trap;
    if (m.len >= 2 and m[0] == 'j') return .branch; // jcc, jrcxz
    // both
    if (eq(u8, m, "ret") or eq(u8, m, "retq") or eq(u8, m, "retaa") or eq(u8, m, "retab")) return .ret;
    return .none;
}

/// A branch's direct target: the operand that is a bare hex address (not an
/// immediate - `#0x3`, `$0x0` - nor inside a memory operand), before any
/// `<symbol+offset>` comment.
fn directTarget(operands: []const u8) ?u64 {
    const end = mem.indexOfScalar(u8, operands, '<') orelse operands.len;
    var tokens = mem.tokenizeAny(u8, operands[0..end], " \t,");
    var found: ?u64 = null;
    while (tokens.next()) |t| {
        if (!mem.startsWith(u8, t, "0x")) continue;
        if (mem.indexOfAny(u8, t, "()[]") != null) continue;
        found = std.fmt.parseUnsigned(u64, t[2..], 16) catch continue;
    }
    return found;
}

/// The instruction `address` is in: the last at or below it.
pub fn indexAt(insns: []const Insn, address: u64) ?usize {
    var found: ?usize = null;
    for (insns, 0..) |insn, i| {
        if (insn.address > address) break;
        found = i;
    }
    return found;
}

fn isTarget(insns: []const Insn, address: u64) bool {
    for (insns) |insn| if (insn.target == address) return true;
    return false;
}

/// The start of the basic block holding `insns[at]`: walking back, the
/// nearest instruction some branch targets, or the one after a jump, a
/// return or a trap; else the function's first.
pub fn blockStart(insns: []const Insn, at: usize) u64 {
    var i = at;
    while (true) {
        if (i < at) switch (insns[i].transfer) {
            .jump, .ret, .trap => return insns[i + 1].address,
            else => {},
        };
        if (isTarget(insns, insns[i].address)) return insns[i].address;
        if (i == 0) return insns[0].address;
        i -= 1;
    }
}

/// A way into a block: a branch or jump to it, or the instruction before
/// it, which falls into it unless it never returns (a call to a noreturn
/// function, say).
pub const Site = struct { address: u64, mnemonic: []const u8, fallthrough: bool };

/// Every way into the block starting at `block`: each branch or jump that
/// targets it, in address order, then the instruction before it when that
/// is no jump, return or trap.
pub fn sitesInto(a: Allocator, insns: []const Insn, block: u64) ![]const Site {
    var out: std.ArrayList(Site) = .empty;
    for (insns) |insn| if (insn.target == block) try out.append(a, .{ .address = insn.address, .mnemonic = insn.mnemonic, .fallthrough = false });
    for (insns, 0..) |insn, i| {
        if (insn.address != block or i == 0) continue;
        const before = insns[i - 1];
        switch (before.transfer) {
            .jump, .ret, .trap => {},
            else => try out.append(a, .{ .address = before.address, .mnemonic = before.mnemonic, .fallthrough = true }),
        }
    }
    return out.items;
}

/// One frame of an address's inline chain, innermost first.
pub const InlineFrame = struct { function: []const u8, file: []const u8, line: u32, column: u32 };

/// `llvm-symbolizer --output-style=JSON --inlines <addresses...>`: per
/// address in order, its inline chain (innermost first), each file cut to
/// the repository's or Zig's library (`repoPath`).
pub fn parseSymbolizer(a: Allocator, json: []const u8) ![]const []const InlineFrame {
    const Symbol = struct { FunctionName: []const u8 = "", FileName: []const u8 = "", Line: u32 = 0, Column: u32 = 0 };
    const Entry = struct { Address: []const u8 = "", Symbol: []const Symbol = &.{} };
    // The tool prints one JSON array per call, or one line per address.
    var out: std.ArrayList([]const InlineFrame) = .empty;
    const trimmed = mem.trim(u8, json, " \t\r\n");
    const entries: []const Entry = if (mem.startsWith(u8, trimmed, "["))
        try std.json.parseFromSliceLeaky([]const Entry, a, trimmed, .{ .ignore_unknown_fields = true })
    else blk: {
        var list: std.ArrayList(Entry) = .empty;
        var lines = mem.tokenizeScalar(u8, trimmed, '\n');
        while (lines.next()) |l| try list.append(a, try std.json.parseFromSliceLeaky(Entry, a, l, .{ .ignore_unknown_fields = true }));
        break :blk list.items;
    };
    for (entries) |e| {
        const chain = try a.alloc(InlineFrame, e.Symbol.len);
        for (e.Symbol, chain) |s, *f| f.* = .{ .function = s.FunctionName, .file = repoPath(s.FileName), .line = s.Line, .column = s.Column };
        try out.append(a, chain);
    }
    return out.items;
}

/// A source path cut to the repository's (from the release root's
/// checkout, /opt/crane/src/, or the last src/, tools/, tests/ directory) or
/// to Zig's library (from lib/zig/); else as it is.
pub fn repoPath(path: []const u8) []const u8 {
    if (mem.lastIndexOf(u8, path, "/lib/zig/")) |i| return path[i + 1 ..];
    if (mem.indexOf(u8, path, "/opt/crane/src/")) |i| return path[i + "/opt/crane/src/".len ..];
    var best: ?usize = null;
    for ([_][]const u8{ "/src/", "/tools/", "/tests/" }) |marker| {
        if (mem.lastIndexOf(u8, path, marker)) |i| {
            if (best == null or i > best.?) best = i;
        }
    }
    return if (best) |i| path[i + 1 ..] else path;
}
