//! The release channel a `crane` binary was built for (`-Dchannel`,
//! build.zig): `release`, or `nightly`, a pre-release channel that installs
//! side by side with a release and never shares a name with it - Chrome
//! Canary's and Firefox Nightly's model. Every place two installed channels
//! could meet has a channel-specific name here: the binary (`crane` /
//! `crane-nightly`), the `share/` directory its snapshot may live in, and
//! the default profile directory's name. The channel is chosen when the
//! binary is built, never guessed from the name it was started by.
//!
//! std only: the CLI (tools/crane.zig), the release tool (tools/release/)
//! and their tests import it.

const std = @import("std");

pub const Channel = enum {
    release,
    nightly,

    /// The `-Dchannel` value, as build.zig's options module carries it.
    pub fn fromName(name: []const u8) ?Channel {
        return std.meta.stringToEnum(Channel, name);
    }

    /// The executable's name, which `--version`, the startup banner and the
    /// crash report also print.
    pub fn binaryName(channel: Channel) []const u8 {
        return switch (channel) {
            .release => "crane",
            .nightly => "crane-nightly",
        };
    }

    /// `<prefix>/share/<name>/`: where a packaged install keeps the engine's
    /// startup snapshot when it is not beside the binary, so one prefix
    /// (/usr/local) holds both channels.
    pub fn shareDirName(channel: Channel) []const u8 {
        return channel.binaryName();
    }

    /// The default profile directory's names: a display name ("Crane",
    /// "Crane Nightly", as Chrome's "Google/Chrome" and "Google/Chrome
    /// Canary") where the OS shows the folder to people, and a lower-case
    /// one elsewhere; the platform picks (platform.defaultDataDirectory).
    pub fn dataDirectoryName(channel: Channel) DataDirectoryName {
        return switch (channel) {
            .release => .{ .display = "Crane", .id = "crane" },
            .nightly => .{ .display = "Crane Nightly", .id = "crane-nightly" },
        };
    }

    /// `<name> <version> (<sha>)`: the first line of `--version` and of the
    /// startup banner.
    pub fn writeVersionLine(channel: Channel, writer: *std.Io.Writer, version: []const u8, git_sha: []const u8) std.Io.Writer.Error!void {
        try writer.print("{s} {s} ({s})\n", .{ channel.binaryName(), version, git_sha });
    }
};

/// The profile root's directory names (the platform's defaultDataDirectory
/// takes them).
pub const DataDirectoryName = struct {
    display: []const u8,
    id: []const u8,
};

/// The engine's startup snapshot for an executable in `exe_dir`: beside it,
/// else in `<exe_dir>/../share/<channel's share dir>/`. OWNED; null when
/// neither exists. `exe_dir` is the executable's real directory
/// (`snapshotPathForThisExecutable`), so a symlink to the binary on PATH
/// finds the files beside the binary it names.
pub fn snapshotPath(io: std.Io, allocator: std.mem.Allocator, channel: Channel, exe_dir: []const u8) ?[]u8 {
    const candidates = [_][]const []const u8{
        &.{ exe_dir, snapshot_file },
        &.{ exe_dir, "..", "share", channel.shareDirName(), snapshot_file },
    };
    for (candidates) |parts| {
        const path = std.fs.path.join(allocator, parts) catch return null;
        if (std.Io.Dir.cwd().access(io, path, .{})) |_| return path else |_| allocator.free(path);
    }
    return null;
}

/// `snapshotPath` for the running executable. Its directory is the real one:
/// std.process.executableDirPathAlloc resolves symlinks (it asks the OS for
/// the executable's path and resolves it), which tests/cli/crane_cli_test.zig
/// proves by running a binary through a link.
pub fn snapshotPathForThisExecutable(io: std.Io, allocator: std.mem.Allocator, channel: Channel) ?[]u8 {
    const exe_dir = std.process.executableDirPathAlloc(io, allocator) catch return null;
    defer allocator.free(exe_dir);
    return snapshotPath(io, allocator, channel, exe_dir);
}

pub const snapshot_file = "whatwg_snapshot.bin";
