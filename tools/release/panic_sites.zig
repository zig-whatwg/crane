//! `crane_release panic-sites` (queue 270): TODO(270a) red stub.

const std = @import("std");
const Allocator = std.mem.Allocator;

pub const zig_issue = "";

pub fn loadAddress(bytes: []const u8) ?u64 {
    _ = bytes;
    return null;
}

pub const Function = struct { low: u64, high: u64 };

pub fn parseLookup(text: []const u8) ?Function {
    _ = text;
    return null;
}

pub const Transfer = enum { none, branch, jump, ret, trap, call };

pub const Insn = struct { address: u64, mnemonic: []const u8, target: ?u64 = null, transfer: Transfer = .none };

pub fn parseDisassembly(a: Allocator, text: []const u8) ![]const Insn {
    _ = .{ a, text };
    return &.{};
}

pub fn indexAt(insns: []const Insn, address: u64) ?usize {
    _ = .{ insns, address };
    return null;
}

pub fn blockStart(insns: []const Insn, at: usize) u64 {
    _ = .{ insns, at };
    return 0;
}

pub const Site = struct { address: u64, mnemonic: []const u8, fallthrough: bool };

pub fn sitesInto(a: Allocator, insns: []const Insn, block: u64) ![]const Site {
    _ = .{ a, insns, block };
    return &.{};
}

pub const InlineFrame = struct { function: []const u8, file: []const u8, line: u32, column: u32 };

pub fn parseSymbolizer(a: Allocator, json: []const u8) ![]const []const InlineFrame {
    _ = .{ a, json };
    return &.{};
}
