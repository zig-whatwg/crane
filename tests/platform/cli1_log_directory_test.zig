//! Lane cli1 (GitHub #113): where a host keeps its logs -
//! platform.defaultLogDirectory, named per release channel as the profile
//! root is. The CLI's crash log lives there. The rule is pure
//! (kit/posix/root.zig logDirectoryFor), tested for every OS through the
//! testing platform's control `platform.adapter.logDirectoryFor`; the
//! operation itself, on this machine's environment, in
//! tests/cli/crane_cli_test.zig.
//!
//!   macOS     <home>/Library/Logs/<display>       ("Crane", "Crane Nightly")
//!   iOS       none (an app's logs are in its container)
//!   elsewhere $XDG_STATE_HOME/<id>, else <home>/.local/state/<id>
//!             ("crane", "crane-nightly"; XDG Base Directory Specification
//!             0.8: $XDG_STATE_HOME holds "state data that should persist
//!             between (application) restarts ... logs, history"; an empty
//!             or relative value is ignored)

const std = @import("std");
const testing = std.testing;
const platform = @import("platform");

const release: platform.DataDirectoryName = .{ .display = "Crane", .id = "crane" };
const nightly: platform.DataDirectoryName = .{ .display = "Crane Nightly", .id = "crane-nightly" };

fn expectDirectory(expected: ?[]const u8, name: platform.DataDirectoryName, os: std.Target.Os.Tag, home: ?[]const u8, state: ?[]const u8) !void {
    const got = try platform.adapter.logDirectoryFor(testing.allocator, name, os, home, state);
    defer if (got) |g| testing.allocator.free(g);
    if (expected) |e| {
        try testing.expect(got != null);
        try testing.expectEqualStrings(e, got.?);
    } else {
        try testing.expectEqual(@as(?[]u8, null), got);
    }
}

test "defaultLogDirectory: macOS keeps each channel's logs in ~/Library/Logs under its display name" {
    try expectDirectory("/Users/a/Library/Logs/Crane", release, .macos, "/Users/a", null);
    try expectDirectory("/Users/a/Library/Logs/Crane Nightly", nightly, .macos, "/Users/a", null);
    // XDG is not macOS's: $XDG_STATE_HOME is not read there.
    try expectDirectory("/Users/a/Library/Logs/Crane", release, .macos, "/Users/a", "/x/state");
    try expectDirectory(null, release, .macos, null, null);
    try expectDirectory(null, release, .ios, "/var/mobile", null);
}

test "defaultLogDirectory: Linux uses $XDG_STATE_HOME/<id>, else ~/.local/state/<id>" {
    try expectDirectory("/x/state/crane", release, .linux, "/home/a", "/x/state");
    try expectDirectory("/x/state/crane-nightly", nightly, .linux, "/home/a", "/x/state");
    try expectDirectory("/home/a/.local/state/crane", release, .linux, "/home/a", null);
    try expectDirectory("/home/a/.local/state/crane-nightly", nightly, .linux, "/home/a", null);
    // Empty is unset, and a relative value is invalid (the specification:
    // "If an implementation encounters a relative path in any of these
    // variables it should consider the path invalid and ignore it").
    try expectDirectory("/home/a/.local/state/crane", release, .linux, "/home/a", "");
    try expectDirectory("/home/a/.local/state/crane", release, .linux, "/home/a", "rel/state");
    try expectDirectory("/x/state/crane", release, .freebsd, null, "/x/state");
    try expectDirectory(null, release, .linux, null, null);
    try expectDirectory(null, release, .linux, "", null);
}

test "defaultLogDirectory: on this machine, a nightly's log directory is never a release's" {
    const r = (try platform.defaultLogDirectory(testing.allocator, release)) orelse return error.SkipZigTest;
    defer testing.allocator.free(r);
    const n = (try platform.defaultLogDirectory(testing.allocator, nightly)).?;
    defer testing.allocator.free(n);
    try testing.expect(!std.mem.eql(u8, r, n));
    try testing.expectEqualStrings(std.fs.path.dirname(r).?, std.fs.path.dirname(n).?);
}
