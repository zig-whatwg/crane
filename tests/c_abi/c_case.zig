//! Running one C case of the suite (c_api.h) as a Zig test: the case
//! answers 0 when it passed, else 1 and why - its file and line, the check
//! and the values - which the test prints before it fails.

const std = @import("std");

pub const Case = *const fn (why: [*]u8, len: usize) callconv(.c) c_int;

pub fn run(case: Case) !void {
    var why: [4096]u8 = undefined;
    why[0] = 0;
    if (case(&why, why.len) == 0) return;
    std.debug.print("C case failed: {s}\n", .{std.mem.sliceTo(&why, 0)});
    return error.CCaseFailed;
}
