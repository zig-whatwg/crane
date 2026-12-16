//! tools/release/signing.zig: a release's macOS program is signed with the
//! Developer ID and notarized ([ruling rel01-3], 2026-12-15: the user has a
//! Developer ID; rel01-4: build and sign on the macOS release host, the
//! JIT entitlement, the smoke run again on the signed program, the notary
//! log a release asset, and a release that refuses an unsigned macOS
//! asset). Nightlies are not signed: their macOS host holds no signing
//! keychain, and signing never blocks a nightly.
//!
//! What `build-target` runs for a release's macOS target, after the smoke
//! and before the archive is written (so the tarball and SHA256SUMS hold
//! the signed program):
//!   1. `security -i`, told `unlock-keychain -p <password> <keychain>` on its
//!      standard input: the release keychain, ~/Library/Keychains/
//!      crane-release.keychain-db, its password in ~/.crane-release/
//!      keychain.pass (mode 600). The password is never on a command line
//!      (where `ps` shows it) and never in the log.
//!   2. `codesign --force --options runtime --timestamp --entitlements
//!      tools/release/crane.entitlements --keychain <keychain> --sign
//!      "Developer ID Application" bin/crane` - the hardened runtime (which
//!      notarization requires) with com.apple.security.cs.allow-jit, without
//!      which V8 cannot map executable memory under it; the identity is
//!      named, never its key.
//!   3. `ditto -c -k --keepParent bin/crane <zip>` and `xcrun notarytool
//!      submit <zip> --keychain-profile crane-notary --keychain <keychain>
//!      --wait --output-format json`; anything but `Accepted` fails the
//!      target, and `notarytool log` fetches the notary's log either way.
//!   4. `codesign -dvv` must show a Developer ID Application authority, the
//!      runtime flag and a secure timestamp (`check`), `codesign --verify
//!      --strict` must pass, and `spctl -a -vv -t open --context
//!      context:primary-signature` must answer "accepted" from a "Notarized
//!      Developer ID" (`spctlAccepted`) - the assessment for a program
//!      outside an app bundle, which cannot carry a stapled ticket.
//!   5. The smoke runs again, on the signed program.
//! std only (and tools/crane_channel.zig, std only).

const std = @import("std");
const Allocator = std.mem.Allocator;
const Channel = @import("crane_channel").Channel;

/// The signing identity, by name: the keychain holds its certificate and
/// key, which never leave it. The release keychain holds one Developer ID
/// Application identity, which this prefix names; a host whose keychain
/// holds more names the one to use by its SHA-1 in `identity_in_home`.
pub const identity = "Developer ID Application";
/// An optional file, under the macOS release host's home, holding the
/// identity's SHA-1 (or full name) - not a secret: every signed program
/// shows its certificate.
pub const identity_in_home = ".crane-release/identity";
/// The notarytool credentials stored in the release keychain
/// (`xcrun notarytool store-credentials crane-notary`).
pub const notary_profile = "crane-notary";
/// The release keychain, under the macOS release host's home.
pub const keychain_in_home = "Library/Keychains/crane-release.keychain-db";
/// Its password, under the same home (mode 600).
pub const password_in_home = ".crane-release/keychain.pass";
/// The entitlements the program is signed with, in the checkout.
pub const entitlements_in_repo = "tools/release/crane.entitlements";

/// Whether a build must be signed and notarized: a release's macOS program.
pub fn required(channel: Channel, macos: bool) bool {
    return channel == .release and macos;
}

/// A release refuses a macOS program that is not signed and notarized
/// (`verified`: steps 3 and 4 passed for it).
pub fn gate(channel: Channel, macos: bool, verified: bool) error{Unsigned}!void {
    if (required(channel, macos) and !verified) return error.Unsigned;
}

/// Step 2's command, signing as `sign_as` (`identity`, or the SHA-1 or
/// full name `identity_in_home` gives).
pub fn codesignArgv(a: Allocator, keychain: []const u8, entitlements: []const u8, sign_as: []const u8, binary: []const u8) Allocator.Error![]const []const u8 {
    return a.dupe([]const u8, &.{ "codesign", "--force", "--options", "runtime", "--timestamp", "--entitlements", entitlements, "--keychain", keychain, "--sign", sign_as, binary });
}

/// Step 3's archive for the notary service.
pub fn zipArgv(a: Allocator, binary: []const u8, zip: []const u8) Allocator.Error![]const []const u8 {
    return a.dupe([]const u8, &.{ "ditto", "-c", "-k", "--keepParent", binary, zip });
}

/// Step 3's submission, waiting for the answer.
pub fn notarySubmitArgv(a: Allocator, zip: []const u8, keychain: []const u8) Allocator.Error![]const []const u8 {
    return a.dupe([]const u8, &.{ "xcrun", "notarytool", "submit", zip, "--keychain-profile", notary_profile, "--keychain", keychain, "--wait", "--output-format", "json" });
}

/// The notary's log of submission `id`, written to `out`.
pub fn notaryLogArgv(a: Allocator, id: []const u8, keychain: []const u8, out: []const u8) Allocator.Error![]const []const u8 {
    return a.dupe([]const u8, &.{ "xcrun", "notarytool", "log", id, "--keychain-profile", notary_profile, "--keychain", keychain, out });
}

/// Step 4's assessment.
pub fn spctlArgv(a: Allocator, binary: []const u8) Allocator.Error![]const []const u8 {
    return a.dupe([]const u8, &.{ "spctl", "-a", "-vv", "-t", "open", "--context", "context:primary-signature", binary });
}

/// Step 1's command for `security -i`: the password goes on its standard
/// input, which `security` splits on white space, so a password or path
/// holding white space, a quote or a control character is refused (choose
/// another password) rather than quoted. The pass file's trailing newline
/// is not part of the password.
pub fn unlockCommand(a: Allocator, keychain: []const u8, password_file: []const u8) error{ UnsafePassword, OutOfMemory }![]u8 {
    const password = std.mem.trimEnd(u8, password_file, "\r\n");
    if (password.len == 0 or !plainWord(password) or !plainWord(keychain)) return error.UnsafePassword;
    return std.fmt.allocPrint(a, "unlock-keychain -p {s} {s}\n", .{ password, keychain });
}

fn plainWord(text: []const u8) bool {
    for (text) |c| {
        if (c <= ' ' or c == 0x7f or c == '"' or c == '\'' or c == '\\') return false;
    }
    return true;
}

/// notarytool's JSON answer.
pub const Notary = struct {
    id: []const u8,
    status: []const u8,

    pub fn accepted(n: Notary) bool {
        return std.mem.eql(u8, n.status, "Accepted");
    }
};

pub fn parseNotary(a: Allocator, json: []const u8) error{ NotaryAnswer, OutOfMemory }!Notary {
    const Answer = struct { id: []const u8 = "", status: []const u8 = "" };
    const parsed = std.json.parseFromSliceLeaky(Answer, a, json, .{ .ignore_unknown_fields = true, .allocate = .alloc_always }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.NotaryAnswer,
    };
    if (parsed.id.len == 0 or parsed.status.len == 0) return error.NotaryAnswer;
    return .{ .id = parsed.id, .status = parsed.status };
}

/// What `codesign -dvv` (its standard error) says of a signature.
pub const Signature = struct {
    adhoc: bool = false,
    developer_id: bool = false,
    runtime: bool = false,
    timestamp: bool = false,
};

pub fn parseDisplay(text: []const u8) Signature {
    var sig: Signature = .{};
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (std.mem.eql(u8, line, "Signature=adhoc")) sig.adhoc = true;
        if (std.mem.startsWith(u8, line, "Authority=" ++ identity ++ ":")) sig.developer_id = true;
        if (std.mem.startsWith(u8, line, "Timestamp=")) sig.timestamp = true;
        if (std.mem.startsWith(u8, line, "CodeDirectory ")) {
            const at = std.mem.indexOf(u8, line, "flags=") orelse continue;
            const flags = line[at..(std.mem.indexOfScalarPos(u8, line, at, ' ') orelse line.len)];
            if (std.mem.indexOf(u8, flags, "runtime") != null) sig.runtime = true;
            if (std.mem.indexOf(u8, flags, "adhoc") != null) sig.adhoc = true;
        }
    }
    return sig;
}

/// A release's signature: a Developer ID's, under the hardened runtime,
/// with a secure timestamp - what notarization requires.
pub fn check(sig: Signature) error{ AdHoc, NotDeveloperId, NoHardenedRuntime, NoTimestamp }!void {
    if (sig.adhoc) return error.AdHoc;
    if (!sig.developer_id) return error.NotDeveloperId;
    if (!sig.runtime) return error.NoHardenedRuntime;
    if (!sig.timestamp) return error.NoTimestamp;
}

/// `spctl`'s assessment: accepted, as a notarized Developer ID's.
pub fn spctlAccepted(text: []const u8) bool {
    var accepted = false;
    var notarized = false;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (std.mem.endsWith(u8, line, ": accepted")) accepted = true;
        if (std.mem.eql(u8, line, "source=Notarized Developer ID")) notarized = true;
    }
    return accepted and notarized;
}

// ---- The signing host, checked before a release builds (GitHub #494) ----

/// A valid code-signing identity, as `security find-identity -v -p
/// codesigning <keychain>` lists it.
pub const Identity = struct {
    sha1: []const u8,
    name: []const u8,

    pub fn developerId(id: Identity) bool {
        _ = id;
        return false;
    }
};

pub fn parseIdentityLine(line: []const u8) ?Identity {
    _ = line;
    return null;
}

pub const HostProbe = struct {
    answered: bool = false,
    keychain: bool = false,
    password: bool = false,
    unlocked: ?bool = null,
    identities: []const Identity = &.{},
    named: ?[]const u8 = null,
    notary: ?u32 = null,
    notary_said: []const u8 = "",
};

pub fn parseHostProbe(a: Allocator, output: []const u8) Allocator.Error!HostProbe {
    _ = a;
    _ = output;
    return .{};
}

pub fn hostProblems(a: Allocator, probe: HostProbe) Allocator.Error![]const []const u8 {
    _ = a;
    _ = probe;
    return &.{};
}

pub fn hostProbeScript(a: Allocator) Allocator.Error![]const u8 {
    return a.dupe(u8, "true\n");
}
