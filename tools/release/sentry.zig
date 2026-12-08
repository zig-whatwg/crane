//! The nightly's debug information on Sentry (queue 268a, [ruling infra1-6]
//! Q2): crash reports send module-relative addresses and each module's
//! build ID (tools/crash_report.zig), and Sentry names the frames from the
//! debug files the nightly uploads before it publishes anything - a failed
//! upload publishes nothing. The upload is sentry-cli's `debug-files upload`,
//! a pinned release whose SHA-256 is checked before it runs; the auth token
//! (an organization token in ~/crane-release-assets/sentry-auth-token on the
//! release host) reaches it only through its environment, never its command
//! line or the log. std only.

const std = @import("std");
const Allocator = std.mem.Allocator;

/// The pinned sentry-cli: 3.8.2 (2026-10-22), the newest stable release more
/// than two weeks old on 12-06; the Linux x86_64 asset and the SHA-256
/// GitHub publishes for it.
pub const cli_version = "3.8.2";
pub const cli_asset = "sentry-cli-Linux-x86_64";
pub const cli_sha256 = "c958865f9d4000183509ea21b1f04925d5390de6d8d87386b9e69f2b305070c3";

/// Where the pinned asset is downloaded from.
pub fn downloadUrl(a: Allocator) Allocator.Error![]const u8 {
    return std.fmt.allocPrint(a, "https://github.com/getsentry/sentry-cli/releases/download/{s}/{s}", .{ cli_version, cli_asset });
}

/// Whether `bytes` are the pinned asset (their SHA-256 is `cli_sha256`).
pub fn isPinned(bytes: []const u8) bool {
    var digest: [std.crypto.hash.sha2.Sha256.digest_length]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
    const hex = std.fmt.bytesToHex(digest, .lower);
    return std.mem.eql(u8, &hex, cli_sha256);
}

/// The token file's token: its text trimmed; null when empty.
pub fn token(text: []const u8) ?[]const u8 {
    const t = std.mem.trim(u8, text, " \t\r\n");
    return if (t.len == 0) null else t;
}

pub const Project = struct { org: []const u8, project: []const u8 };

/// ~/crane-release-assets/sentry-project: `<org>/<project>`.
pub fn parseProject(text: []const u8) ?Project {
    const t = std.mem.trim(u8, text, " \t\r\n");
    const slash = std.mem.indexOfScalar(u8, t, '/') orelse return null;
    const org = t[0..slash];
    const project = t[slash + 1 ..];
    if (org.len == 0 or project.len == 0 or std.mem.indexOfScalar(u8, project, '/') != null) return null;
    return .{ .org = org, .project = project };
}

/// The environment variable sentry-cli reads the token from.
pub const token_variable = "SENTRY_AUTH_TOKEN";

/// `sentry-cli debug-files check --json <file>`: what the file holds.
pub fn checkArgv(a: Allocator, cli: []const u8, file: []const u8) Allocator.Error![]const []const u8 {
    return a.dupe([]const u8, &.{ cli, "debug-files", "check", "--json", file });
}

/// `sentry-cli debug-files upload --org O --project P --wait <files...>`:
/// the upload, waiting until Sentry has processed every file. No token.
pub fn uploadArgv(a: Allocator, cli: []const u8, project: Project, files: []const []const u8) Allocator.Error![]const []const u8 {
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.appendSlice(a, &.{ cli, "debug-files", "upload", "--org", project.org, "--project", project.project, "--wait" });
    try argv.appendSlice(a, files);
    return argv.items;
}
