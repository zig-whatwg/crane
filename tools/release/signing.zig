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
//
// On 2026-12-15 the 0.1 release dry run built for several minutes, then
// failed its macos-x86_64 target: the signing host had no Rosetta 2, which
// runs that target's x86_64 snapshot generator, and nothing had asked. A
// release (and its dry run) now asks the signing host first, before any
// build: the probe every dry-run Mac answers (tools/release/nightly_hold.zig
// `macProbeScript`, Rosetta 2 among it) and `hostProbeScript`'s checks of
// what signing needs. The probe prints facts as `sign.<key>=<value>` lines;
// `parseHostProbe` reads them and `hostProblems` decides, so the decisions
// are tested with fixtures. Nothing secret is read into its output: the
// keychain's password goes from its file straight into `security -i`'s
// standard input, as `signAndNotarize` gives it (main.zig), and the
// notarytool profile is only asked for its history.

/// A valid code-signing identity, as `security find-identity -v -p
/// codesigning <keychain>` lists it: `  1) <SHA-1> "<name>"`.
pub const Identity = struct {
    sha1: []const u8,
    name: []const u8,

    /// A Developer ID Application identity, the one a release signs with.
    pub fn developerId(id: Identity) bool {
        return std.mem.startsWith(u8, id.name, identity ++ ":");
    }

    /// `~/.crane-release/identity` names it: its SHA-1 (any case) or its
    /// full name.
    pub fn namedBy(id: Identity, named: []const u8) bool {
        return std.ascii.eqlIgnoreCase(id.sha1, named) or std.mem.eql(u8, id.name, named);
    }
};

/// One line of `security find-identity -v`'s listing, or null for any other
/// line (its "N valid identities found" summary).
pub fn parseIdentityLine(line: []const u8) ?Identity {
    const t = std.mem.trim(u8, line, " \t\r");
    const paren = std.mem.indexOf(u8, t, ") ") orelse return null;
    if (paren == 0) return null;
    for (t[0..paren]) |c| if (!std.ascii.isDigit(c)) return null;
    const rest = t[paren + 2 ..];
    if (rest.len < 40 + 3) return null;
    const sha1 = rest[0..40];
    for (sha1) |c| if (!std.ascii.isHex(c)) return null;
    const quoted = std.mem.trim(u8, rest[40..], " ");
    if (quoted.len < 2 or quoted[0] != '"') return null;
    const close = std.mem.lastIndexOfScalar(u8, quoted, '"') orelse return null;
    if (close == 0) return null;
    return .{ .sha1 = sha1, .name = quoted[1..close] };
}

/// What the signing host answered to `hostProbeScript`.
pub const HostProbe = struct {
    /// The probe ran (its first line came back).
    answered: bool = false,
    /// The release keychain exists.
    keychain: bool = false,
    /// Its password file exists and is not empty (never read here).
    password: bool = false,
    /// Whether `security -i` unlocked it; null when not tried.
    unlocked: ?bool = null,
    /// The keychain's valid code-signing identities.
    identities: []const Identity = &.{},
    /// What `~/.crane-release/identity` names (a SHA-1 or a full name).
    named: ?[]const u8 = null,
    /// `xcrun notarytool history`'s exit status; null when not run.
    notary: ?u32 = null,
    /// The first line notarytool wrote when it failed.
    notary_said: []const u8 = "",
};

/// `hostProbeScript`'s answer: its `sign.<key>=<value>` lines, any other
/// line (a login banner, the base probe's `ready=` line) skipped.
pub fn parseHostProbe(a: Allocator, output: []const u8) Allocator.Error!HostProbe {
    var probe: HostProbe = .{};
    var identities: std.ArrayList(Identity) = .empty;
    var lines = std.mem.splitScalar(u8, output, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (!std.mem.startsWith(u8, line, "sign.")) continue;
        const eq = std.mem.indexOfScalar(u8, line, '=') orelse continue;
        const key = line["sign.".len..eq];
        const value = line[eq + 1 ..];
        if (std.mem.eql(u8, key, "answered")) {
            probe.answered = std.mem.eql(u8, value, "1");
        } else if (std.mem.eql(u8, key, "keychain")) {
            probe.keychain = std.mem.eql(u8, value, "1");
        } else if (std.mem.eql(u8, key, "password")) {
            probe.password = std.mem.eql(u8, value, "1");
        } else if (std.mem.eql(u8, key, "unlocked")) {
            probe.unlocked = std.mem.eql(u8, value, "1");
        } else if (std.mem.eql(u8, key, "identity")) {
            if (parseIdentityLine(value)) |id| try identities.append(a, id);
        } else if (std.mem.eql(u8, key, "named")) {
            const n = std.mem.trim(u8, value, " \t");
            if (n.len > 0) probe.named = n;
        } else if (std.mem.eql(u8, key, "notary")) {
            probe.notary = std.fmt.parseUnsigned(u32, std.mem.trim(u8, value, " "), 10) catch 255;
        } else if (std.mem.eql(u8, key, "notary_said")) {
            probe.notary_said = std.mem.trim(u8, value, " \t");
        }
    }
    probe.identities = identities.items;
    return probe;
}

/// What keeps the signing host from signing and notarizing a release's
/// macOS programs, one sentence each, in the order signing needs them;
/// empty when nothing does. No identity's name or SHA-1 is repeated.
pub fn hostProblems(a: Allocator, probe: HostProbe) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    if (!probe.answered) {
        try out.append(a, "no answer to the signing checks");
        return out.items;
    }
    if (!probe.keychain) {
        try out.append(a, "no release keychain (~/" ++ keychain_in_home ++ "): the account holder sets it up once (docs/releasing.md, \"Signing\")");
        return out.items;
    }
    if (!probe.password) {
        try out.append(a, "no keychain password file (~/" ++ password_in_home ++ ", mode 600): the release cannot unlock the keychain to sign");
    } else if (probe.unlocked) |unlocked| {
        if (!unlocked) try out.append(a, "the release keychain did not unlock with ~/" ++ password_in_home ++ " (security -i, the password on its standard input)");
    }
    var developer_ids: usize = 0;
    var named_valid = false;
    for (probe.identities) |id| {
        if (!id.developerId()) continue;
        developer_ids += 1;
        if (probe.named) |n| {
            if (id.namedBy(n)) named_valid = true;
        }
    }
    if (probe.named != null) {
        if (!named_valid) try out.append(a, "~/" ++ identity_in_home ++ " names no valid Developer ID Application identity of the release keychain");
    } else if (developer_ids == 0) {
        try out.append(a, "no valid Developer ID Application identity in the release keychain (security find-identity -v -p codesigning lists it only with its private key and Apple's Developer ID G2 intermediate and DeveloperIDCA certificates)");
    } else if (developer_ids > 1) {
        try out.append(a, try std.fmt.allocPrint(a, "{d} valid Developer ID Application identities in the release keychain: name the one to sign with by its SHA-1 in ~/" ++ identity_in_home, .{developer_ids}));
    }
    if (probe.unlocked orelse false) {
        if (probe.notary) |status| {
            if (status != 0) try out.append(a, try std.fmt.allocPrint(a, "the notarytool profile " ++ notary_profile ++ " does not answer (xcrun notarytool history exited {d}: {s})", .{ status, if (probe.notary_said.len > 0) probe.notary_said else "it said nothing" }));
        } else try out.append(a, "the notarytool profile " ++ notary_profile ++ " was not asked");
    }
    return out.items;
}

/// The bash script that checks the signing host, run there under bash
/// (tools/release/remote.zig) after the base probe. Each fact is one
/// `sign.<key>=<value>` line:
///   - `answered`, first, so a probe that never ran is told from one that
///     found nothing;
///   - `keychain`, `password`: the release keychain and its password file
///     exist (the file is tested, not read);
///   - `named`: the first line of ~/.crane-release/identity (not a secret:
///     every signed program shows its certificate);
///   - `unlocked`: `security -i` unlocked the keychain, its password piped
///     from the file into its standard input - never into a variable, an
///     argument or this output;
///   - `identity`: each line of `security find-identity -v -p codesigning`
///     over the keychain;
///   - `notary`, `notary_said`: `xcrun notarytool history` with the stored
///     profile (Apple answers; nothing is submitted), its exit status and,
///     when it failed, the first line it wrote, printable characters only.
pub fn hostProbeScript(a: Allocator) Allocator.Error![]const u8 {
    return a.dupe(u8,
        \\echo "sign.answered=1"
        \\kc="$HOME/
    ++ keychain_in_home ++
        \\"; pf="$HOME/
    ++ password_in_home ++
        \\"; idf="$HOME/
    ++ identity_in_home ++
        \\"
        \\if [ -f "$kc" ]; then echo "sign.keychain=1"; else echo "sign.keychain=0"; fi
        \\if [ -s "$pf" ]; then echo "sign.password=1"; else echo "sign.password=0"; fi
        \\if [ -s "$idf" ]; then echo "sign.named=$(head -n 1 "$idf" | tr -cd '[:print:]')"; fi
        \\unlocked=0
        \\if [ -f "$kc" ] && [ -s "$pf" ]; then
        \\  if { printf 'unlock-keychain -p '; tr -d '\r\n' < "$pf"; printf ' %s\n' "$kc"; } | security -i > /dev/null 2>&1; then unlocked=1; fi
        \\  echo "sign.unlocked=$unlocked"
        \\fi
        \\if [ -f "$kc" ]; then security find-identity -v -p codesigning "$kc" 2>&1 | sed 's/^/sign.identity=/'; fi
        \\if [ "$unlocked" = 1 ]; then
        \\  said=$(xcrun notarytool history --keychain-profile
    ++ " " ++ notary_profile ++
        \\ --keychain "$kc" --output-format json 2>&1 > /dev/null); rc=$?
        \\  echo "sign.notary=$rc"
        \\  [ "$rc" = 0 ] || echo "sign.notary_said=$(printf '%s\n' "$said" | head -n 1 | tr -cd '[:print:]' | cut -c 1-200)"
        \\fi
        \\
    );
}
