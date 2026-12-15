//! The release channel a `crane` binary was built for (`-Dchannel`,
//! build.zig): `release`, or `nightly`, a pre-release channel that installs
//! side by side with a release and never shares a name with it - Chrome
//! Canary's and Firefox Nightly's model. Every place two installed channels
//! could meet has a channel-specific name here: the binary (`crane` /
//! `crane-nightly`) and the default profile directory's name. The engine's
//! snapshot is inside the binary (GitHub #211), so no file of it is shared
//! or looked up. The channel is chosen when the binary is built, never
//! guessed from the name it was started by.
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
    /// startup banner. A full commit (the release tool passes one, which
    /// CDP's Browser.getVersion revision states whole) is shown by its first
    /// nine hex digits, as `git rev-parse --short=9` names it.
    pub fn writeVersionLine(channel: Channel, writer: *std.Io.Writer, version: []const u8, git_sha: []const u8) std.Io.Writer.Error!void {
        try writer.print("{s} {s} ({s})\n", .{ channel.binaryName(), version, shortCommit(git_sha) });
    }
};

/// A 40-hex-digit commit's first nine digits; anything else as it is.
pub fn shortCommit(git_sha: []const u8) []const u8 {
    if (git_sha.len != 40) return git_sha;
    for (git_sha) |c| if (!std.ascii.isHex(c)) return git_sha;
    return git_sha[0..9];
}

/// The profile root's directory names (the platform's defaultDataDirectory
/// takes them).
pub const DataDirectoryName = struct {
    display: []const u8,
    id: []const u8,
};
