//! Lane cli3 (GitHub #129): where a host keeps its settings -
//! platform.defaultConfigDirectory. The CLI's one settings file (opt-in crash
//! reports) lives there, the same file for every channel, so the front ends
//! ask with the release names. The rule is pure (kit/posix/root.zig
//! configDirectoryFor), tested for every OS through the testing platform's
//! control `platform.adapter.configDirectoryFor`.
//!
//!   macOS     <home>/Library/Application Support/<display>   ("Crane")
//!   iOS       none (an app's settings are in its container)
//!   elsewhere $XDG_CONFIG_HOME/<id>, else <home>/.config/<id>   ("crane")
//!             (XDG Base Directory Specification 0.8: $XDG_CONFIG_HOME holds
//!             "user-specific configuration files"; an empty or relative
//!             value is ignored)

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");

const release: platform.DataDirectoryName = .{ .display = "Crane", .id = "crane" };

fn expectDirectory(expected: ?[]const u8, os: std.Target.Os.Tag, home: ?[]const u8, config: ?[]const u8) !void {
    const got = try platform.adapter.configDirectoryFor(testing.allocator, release, os, home, config);
    defer if (got) |g| testing.allocator.free(g);
    if (expected) |e| {
        try testing.expect(got != null);
        try testing.expectEqualStrings(e, got.?);
    } else {
        try testing.expectEqual(@as(?[]u8, null), got);
    }
}

test "defaultConfigDirectory: macOS keeps the settings in ~/Library/Application Support under the display name" {
    try expectDirectory("/Users/a/Library/Application Support/Crane", .macos, "/Users/a", null);
    // XDG is not macOS's: $XDG_CONFIG_HOME is not read there.
    try expectDirectory("/Users/a/Library/Application Support/Crane", .macos, "/Users/a", "/x/config");
    try expectDirectory(null, .macos, null, null);
    try expectDirectory(null, .ios, "/var/mobile", null);
}

test "defaultConfigDirectory: Linux uses $XDG_CONFIG_HOME/<id>, else ~/.config/<id>; an empty or relative value is unset" {
    try expectDirectory("/x/config/crane", .linux, "/home/a", "/x/config");
    try expectDirectory("/home/a/.config/crane", .linux, "/home/a", null);
    try expectDirectory("/home/a/.config/crane", .linux, "/home/a", "");
    try expectDirectory("/home/a/.config/crane", .linux, "/home/a", "rel/config");
    try expectDirectory("/x/config/crane", .freebsd, null, "/x/config");
    try expectDirectory(null, .linux, null, null);
    try expectDirectory(null, .linux, "", null);
}

test "defaultConfigDirectory: on this machine, the settings directory is not the log directory" {
    const config = (try platform.defaultConfigDirectory(testing.allocator, release)) orelse return error.SkipZigTest;
    defer testing.allocator.free(config);
    const logs = (try platform.defaultLogDirectory(testing.allocator, release)) orelse return error.SkipZigTest;
    defer testing.allocator.free(logs);
    try testing.expect(!std.mem.eql(u8, config, logs));
    var lower: [64]u8 = undefined;
    const base = std.fs.path.basename(config);
    try testing.expectEqualStrings("crane", std.ascii.lowerString(lower[0..base.len], base));
}
