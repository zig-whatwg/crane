//! A test harness's Browser starts from the snapshot its own build graph
//! made, never from one it finds in its working directory (lane snapstamp1,
//! GitHub #105).
//!
//! browser.Process searched zig-out/bin/whatwg_snapshot.bin, then
//! ./whatwg_snapshot.bin and ../whatwg_snapshot.bin, relative to the
//! current directory, for every Browser started with no snapshot path. A
//! test run therefore restored whatever build last installed a snapshot
//! there - on 2026-12-03 another tree's, in a shared pool mirror - or, with
//! none usable there, started without a snapshot and said nothing. Here the
//! working directory holds only snapshots no build can restore: a harness
//! that searched it starts without one; one that takes its build's own
//! starts with it.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;

test "a test harness's Browser starts from its build's own snapshot, never one in the working directory" {
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    // What a working directory may hold: stray blobs at every place the
    // old search looked (zig-out/bin first, then the directory itself).
    try tmp.dir.createDirPath(io, "zig-out/bin");
    try tmp.dir.writeFile(io, .{ .sub_path = "zig-out/bin/whatwg_snapshot.bin", .data = "a snapshot another build left here" });
    try tmp.dir.writeFile(io, .{ .sub_path = "whatwg_snapshot.bin", .data = "a snapshot another build left here" });

    const saved = try std.process.currentPathAlloc(io, testing.allocator);
    defer testing.allocator.free(saved);
    try std.process.setCurrentDir(io, tmp.dir);
    // The process's working directory is the launcher's again before the
    // test returns: the next test of this process may read relative paths.
    defer std.process.setCurrentPath(io, saved) catch @panic("could not restore the working directory");

    // No snapshot path: the build's own snapshot, whatever the directory
    // holds.
    const browser = try Browser.init(testing.allocator, .{});
    defer browser.deinit();
    try testing.expect(browser_mod.Process.hasSnapshot());
    try testing.expect(browser.isUsingSnapshot());
}
