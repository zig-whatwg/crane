//! The CLI's --renderer-process-limit (lane conc1 B2, GH #208): Chrome's
//! switch (content_switches.cc kRendererProcessLimit), how many renderers a
//! browser context's tabs may run on, and the default context's Profile the
//! CLI makes for it (browser_cli.defaultProfile) - only when the limit lets
//! the default context run more than one renderer, with the profile
//! directory when one is in use (lane conc1 B5c-1: the directory is the
//! Profile's, which every renderer of the context reads and writes).

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");

test "--renderer-process-limit: a whole number from 1, either spelling; none given is null (1)" {
    var bad: []const u8 = "";
    const none = try crane.parseOptions(&.{}, &bad);
    try testing.expectEqual(@as(?u32, null), none.renderer_process_limit);
    const five = try crane.parseOptions(&.{"--renderer-process-limit=5"}, &bad);
    try testing.expectEqual(@as(?u32, 5), five.renderer_process_limit);
    const spaced = try crane.parseOptions(&.{ "--renderer-process-limit", "3" }, &bad);
    try testing.expectEqual(@as(?u32, 3), spaced.renderer_process_limit);
    try testing.expectError(error.InvalidRendererLimit, crane.parseOptions(&.{"--renderer-process-limit=0"}, &bad));
    try testing.expectError(error.InvalidRendererLimit, crane.parseOptions(&.{"--renderer-process-limit=many"}, &bad));
}

test "the default context's Profile: made for a limit above 1 - the default, defaultCap - with the profile directory when one is in use; none for a limit of 1" {
    var bad: []const u8 = "";
    // A real directory: the Profile opens its stores there (and locks it).
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const path = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(path);
    const dir_arg = try std.fmt.allocPrint(testing.allocator, "--user-data-dir={s}", .{path});
    defer testing.allocator.free(dir_arg);
    const cases = [_]struct { args: []const []const u8, made: bool }{
        // None given: the default limit, defaultCap - at least Chrome's 3
        // (lane conc1 B6b, [ruling conc1-52]).
        .{ .args = &.{}, .made = true },
        .{ .args = &.{"--renderer-process-limit=1"}, .made = false },
        .{ .args = &.{ "--renderer-process-limit=4", dir_arg }, .made = true },
        .{ .args = &.{ "--renderer-process-limit=4", "--user-data-dir=/nonexistent/conc1", "--isolated" }, .made = true },
        .{ .args = &.{"--renderer-process-limit=4"}, .made = true },
    };
    for (cases) |case| {
        const options = try crane.parseOptions(case.args, &bad);
        const profile = try crane.browser_cli.defaultProfile(testing.allocator, options);
        defer if (profile) |p| p.release();
        try testing.expectEqual(case.made, profile != null);
        const config = crane.browser_cli.browserConfigWith(options, null, profile);
        try testing.expectEqual(profile, config.profile);
    }
}
