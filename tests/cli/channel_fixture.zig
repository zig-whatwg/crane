//! The channel fixture (tests/cli/crane_cli_test.zig): prints what
//! crane_channel's snapshot lookup finds for this running executable and the
//! channel named in argv[1] - the path, or "none" - so a test can run it
//! through a symlink and see which directory the lookup started from.

const std = @import("std");
const crane_channel = @import("crane_channel");

pub fn main(init: std.process.Init) !u8 {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len != 2) return 2;
    const channel = crane_channel.Channel.fromName(args[1]) orelse return 2;
    const found = crane_channel.snapshotPathForThisExecutable(init.io, init.arena.allocator(), channel);
    var buffer: [std.fs.max_path_bytes + 2]u8 = undefined;
    const line = try std.fmt.bufPrint(&buffer, "{s}\n", .{found orelse "none"});
    try std.Io.File.stdout().writeStreamingAll(init.io, line);
    return 0;
}
