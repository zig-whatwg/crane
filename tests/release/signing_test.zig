//! tools/release/signing.zig: a release's macOS program is signed with the
//! Developer ID, under the hardened runtime with V8's JIT entitlement, and
//! notarized; a release refuses a macOS asset that is not ([ruling rel01-3],
//! rel01-4). Nightlies are not signed.

const std = @import("std");
const testing = std.testing;
const signing = @import("release_signing");
const fixtures = @import("release_fixtures");
const remote = @import("release_remote");

test "signing is required for a release's macOS program only" {
    try testing.expect(signing.required(.release, true));
    try testing.expect(!signing.required(.release, false));
    try testing.expect(!signing.required(.nightly, true));
    try testing.expect(!signing.required(.nightly, false));
}

test "a release refuses an unsigned macOS program; a nightly's or a Linux one passes unsigned" {
    try testing.expectError(error.Unsigned, signing.gate(.release, true, false));
    try signing.gate(.release, true, true);
    try signing.gate(.nightly, true, false);
    try signing.gate(.release, false, false);
}

test "codesign: the Developer ID from the release keychain, the hardened runtime, a secure timestamp, the JIT entitlement" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const argv = try signing.codesignArgv(arena.allocator(), "/k/crane-release.keychain-db", "/src/tools/release/crane.entitlements", signing.identity, "/out/bin/crane");
    const want = [_][]const u8{ "codesign", "--force", "--options", "runtime", "--timestamp", "--entitlements", "/src/tools/release/crane.entitlements", "--keychain", "/k/crane-release.keychain-db", "--sign", "Developer ID Application", "/out/bin/crane" };
    try testing.expectEqual(want.len, argv.len);
    for (want, argv) |w, got| try testing.expectEqualStrings(w, got);
}

test "notarytool: the stored profile in the release keychain, waiting for Apple's answer, as JSON" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const argv = try signing.notarySubmitArgv(arena.allocator(), "/out/crane.zip", "/k/crane-release.keychain-db");
    const want = [_][]const u8{ "xcrun", "notarytool", "submit", "/out/crane.zip", "--keychain-profile", "crane-notary", "--keychain", "/k/crane-release.keychain-db", "--wait", "--output-format", "json" };
    try testing.expectEqual(want.len, argv.len);
    for (want, argv) |w, got| try testing.expectEqualStrings(w, got);
}

test "the keychain is unlocked through security's standard input, never its argv; a password it cannot quote is refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqualStrings("unlock-keychain -p Abc123_x-Y /k/crane-release.keychain-db\n", try signing.unlockCommand(a, "/k/crane-release.keychain-db", "Abc123_x-Y\n"));
    try testing.expectError(error.UnsafePassword, signing.unlockCommand(a, "/k/kc", "has space"));
    try testing.expectError(error.UnsafePassword, signing.unlockCommand(a, "/k/kc", "quo\"te"));
    try testing.expectError(error.UnsafePassword, signing.unlockCommand(a, "/k/kc", ""));
    try testing.expectError(error.UnsafePassword, signing.unlockCommand(a, "/k/has space/kc", "abc"));
}

test "notarytool's answer: Accepted, with its submission id; anything else fails the release" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const ok = try signing.parseNotary(a, "{\"id\":\"2efe2717-52ef-43a5-96dc-0797e4ca1041\",\"message\":\"Processing complete\",\"status\":\"Accepted\"}");
    try testing.expectEqualStrings("2efe2717-52ef-43a5-96dc-0797e4ca1041", ok.id);
    try testing.expect(ok.accepted());
    const bad = try signing.parseNotary(a, "{\"id\":\"x\",\"status\":\"Invalid\"}");
    try testing.expect(!bad.accepted());
    try testing.expectError(error.NotaryAnswer, signing.parseNotary(a, "not json"));
}

const developer_id =
    \\Executable=/out/bin/crane
    \\Identifier=crane
    \\Format=Mach-O thin (arm64)
    \\CodeDirectory v=20500 size=12345 flags=0x10000(runtime) hashes=380+7 location=embedded
    \\Signature size=9043
    \\Authority=Developer ID Application: Example Person (ABCDE12345)
    \\Authority=Developer ID Certification Authority
    \\Authority=Apple Root CA
    \\Timestamp=Dec 15, 2026 at 4:00:00 AM
    \\Info.plist=not bound
    \\TeamIdentifier=ABCDE12345
    \\Runtime Version=13.0.0
    \\Sealed Resources=none
;

const linker_signed =
    \\Executable=/out/bin/crane
    \\Identifier=crane
    \\Format=Mach-O thin (arm64)
    \\CodeDirectory v=20400 size=12345 flags=0x20002(adhoc,linker-signed) hashes=380+0 location=embedded
    \\Signature=adhoc
    \\Info.plist=not bound
    \\TeamIdentifier=not set
    \\Sealed Resources=none
;

test "codesign -dvv: a Developer ID signature under the hardened runtime with a timestamp passes; the linker's ad-hoc one does not" {
    try signing.check(signing.parseDisplay(developer_id));
    try testing.expectError(error.AdHoc, signing.check(signing.parseDisplay(linker_signed)));
    const no_runtime = try std.mem.replaceOwned(u8, testing.allocator, developer_id, "flags=0x10000(runtime)", "flags=0x0(none)");
    defer testing.allocator.free(no_runtime);
    try testing.expectError(error.NoHardenedRuntime, signing.check(signing.parseDisplay(no_runtime)));
    const no_stamp = try std.mem.replaceOwned(u8, testing.allocator, developer_id, "Timestamp=Dec 15, 2026 at 4:00:00 AM\n", "");
    defer testing.allocator.free(no_stamp);
    try testing.expectError(error.NoTimestamp, signing.check(signing.parseDisplay(no_stamp)));
    const other = try std.mem.replaceOwned(u8, testing.allocator, developer_id, "Developer ID Application:", "Apple Development:");
    defer testing.allocator.free(other);
    try testing.expectError(error.NotDeveloperId, signing.check(signing.parseDisplay(other)));
}

test "spctl's assessment of a bare program: accepted, from a notarized Developer ID" {
    try testing.expect(signing.spctlAccepted("/out/bin/crane: accepted\nsource=Notarized Developer ID\norigin=Developer ID Application: Example Person (ABCDE12345)\n"));
    try testing.expect(!signing.spctlAccepted("/out/bin/crane: accepted\nsource=Developer ID\n"));
    try testing.expect(!signing.spctlAccepted("/out/bin/crane: rejected\nsource=Unnotarized Developer ID\n"));
}

/// The entitlements a plist grants: each `<key>` of its dictionary whose
/// value is `<true/>`, in order. XML comments are skipped (the plist's own
/// comment names entitlements); a key whose value is anything but `<true/>`
/// is an error, so a `<false/>` or a string can never pass for a grant.
fn grantedEntitlements(a: std.mem.Allocator, plist: []const u8) ![]const []const u8 {
    var text: std.ArrayList(u8) = .empty;
    var rest = plist;
    while (std.mem.indexOf(u8, rest, "<!--")) |open| {
        try text.appendSlice(a, rest[0..open]);
        const close = std.mem.indexOfPos(u8, rest, open, "-->") orelse return error.UnclosedComment;
        rest = rest[close + "-->".len ..];
    }
    try text.appendSlice(a, rest);
    var keys: std.ArrayList([]const u8) = .empty;
    var at: usize = 0;
    while (std.mem.indexOfPos(u8, text.items, at, "<key>")) |start| {
        const name_start = start + "<key>".len;
        const name_end = std.mem.indexOfPos(u8, text.items, name_start, "</key>") orelse return error.UnclosedKey;
        const after = std.mem.trimStart(u8, text.items[name_end + "</key>".len ..], " \t\r\n");
        if (!std.mem.startsWith(u8, after, "<true/>")) return error.NotTrue;
        try keys.append(a, text.items[name_start..name_end]);
        at = name_end;
    }
    return keys.items;
}

test "the release program's entitlements: V8's JIT and unsigned executable memory, both true, nothing else" {
    // tools/release/crane.entitlements, which codesign signs every release's
    // macOS program with. allow-jit: V8's MAP_JIT code memory under the
    // hardened runtime. allow-unsigned-executable-memory: the signed
    // macos-x86_64 program aborted at start without it (the 0.1 release dry
    // run, 2026-12-15: v8::base::OS::SetPermissions on the code range in
    // CodeRange::InitReservation, mprotect refused); GitHub #495 asks why its
    // code range is not MAP_JIT. Node signs its macOS binary with the same
    // pair (nodejs/node tools/osx-entitlements.plist).
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const plist = try std.Io.Dir.cwd().readFileAlloc(testing.io, fixtures.entitlements, a, .limited(1 << 16));
    const granted = try grantedEntitlements(a, plist);
    const want = [_][]const u8{ "com.apple.security.cs.allow-jit", "com.apple.security.cs.allow-unsigned-executable-memory" };
    try testing.expectEqual(want.len, granted.len);
    for (want) |w| {
        var found = false;
        for (granted) |g| found = found or std.mem.eql(u8, g, w);
        if (!found) std.debug.print("crane.entitlements does not grant {s}\n", .{w});
        try testing.expect(found);
    }
}

test "grantedEntitlements reads the keys set true, skips comments, and refuses a key that is not true" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const granted = try grantedEntitlements(a, "<plist><dict>\n<!-- <key>commented</key><true/> -->\n\t<key>one</key>\n\t<true/>\n\t<key>two</key><true/>\n</dict></plist>\n");
    try testing.expectEqual(@as(usize, 2), granted.len);
    try testing.expectEqualStrings("one", granted[0]);
    try testing.expectEqualStrings("two", granted[1]);
    try testing.expectError(error.NotTrue, grantedEntitlements(a, "<dict><key>one</key><false/></dict>"));
    try testing.expectError(error.NotTrue, grantedEntitlements(a, "<dict><key>one</key><string>x</string></dict>"));
    try testing.expectError(error.UnclosedComment, grantedEntitlements(a, "<!-- <key>one</key><true/>"));
}

// ---- The signing host, checked before a release builds (GitHub #494) ----
//
// On 2026-12-15 the 0.1 release dry run built for several minutes before
// its macos-x86_64 target failed on a host with no Rosetta 2; nothing had
// asked the signing host first. A release (and its dry run) now asks it at
// the start: the base probe (Rosetta 2 among it, tools/release/
// nightly_hold.zig) and these signing checks - the release keychain, its
// password file, one valid Developer ID Application identity, and the
// notarytool profile answering - and refuses with what is missing. The
// probe prints facts (`sign.<key>=<value>` lines); these pure functions
// decide. No secret is read into the probe's output or the log.

const dev_id_sha = "0123456789ABCDEF0123456789ABCDEF01234567";
const other_sha = "89ABCDEF0123456789ABCDEF0123456789ABCDEF";

/// What `security find-identity -v -p codesigning <keychain>` prints.
const one_identity =
    \\  1) 0123456789ABCDEF0123456789ABCDEF01234567 "Developer ID Application: Example Person (ABCDE12345)"
    \\     1 valid identities found
;

test "find-identity's lines: a valid identity's SHA-1 and name; its summary line is no identity" {
    const id = signing.parseIdentityLine("  1) " ++ dev_id_sha ++ " \"Developer ID Application: Example Person (ABCDE12345)\"").?;
    try testing.expectEqualStrings(dev_id_sha, id.sha1);
    try testing.expectEqualStrings("Developer ID Application: Example Person (ABCDE12345)", id.name);
    try testing.expect(id.developerId());
    const dev = signing.parseIdentityLine("  2) " ++ other_sha ++ " \"Apple Development: Example Person (ZZZZZ99999)\"").?;
    try testing.expect(!dev.developerId());
    try testing.expectEqual(@as(?signing.Identity, null), signing.parseIdentityLine("     1 valid identities found"));
    try testing.expectEqual(@as(?signing.Identity, null), signing.parseIdentityLine("  1) not-a-sha1 \"Developer ID Application: X\""));
    try testing.expectEqual(@as(?signing.Identity, null), signing.parseIdentityLine(""));
}

fn probeText(a: std.mem.Allocator, lines: []const []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(a, "ready=1 run_left=0 holds=- why=-\nsign.answered=1\n");
    for (lines) |l| {
        try out.appendSlice(a, l);
        try out.append(a, '\n');
    }
    return out.items;
}

fn identityLines(a: std.mem.Allocator, listing: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var it = std.mem.splitScalar(u8, listing, '\n');
    while (it.next()) |l| try out.print(a, "sign.identity={s}\n", .{l});
    return out.items;
}

fn problemsOf(a: std.mem.Allocator, text: []const u8) ![]const []const u8 {
    return signing.hostProblems(a, try signing.parseHostProbe(a, text));
}

fn expectProblems(got: []const []const u8, want: []const []const u8) !void {
    if (got.len != want.len) {
        for (got) |g| std.debug.print("problem: {s}\n", .{g});
    }
    try testing.expectEqual(want.len, got.len);
    for (want, got) |w, g| try testing.expectEqualStrings(w, g);
}

test "a signing host with everything: no problem" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const text = try probeText(a, &.{ "sign.keychain=1", "sign.password=1", "sign.unlocked=1", try identityLines(a, one_identity), "sign.notary=0" });
    const probe = try signing.parseHostProbe(a, text);
    try testing.expect(probe.answered and probe.keychain and probe.password);
    try testing.expectEqual(@as(?bool, true), probe.unlocked);
    try testing.expectEqual(@as(usize, 1), probe.identities.len);
    try testing.expectEqual(@as(?u32, 0), probe.notary);
    try expectProblems(try signing.hostProblems(a, probe), &.{});
}

test "a signing host says what is missing, each once, in the order a release needs it" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // No answer at all (ssh failed): one line.
    try expectProblems(try problemsOf(a, "ssh: connect to host macos-2.local port 22: Host is down\n"), &.{"no answer to the signing checks"});
    // No keychain: nothing else can be checked.
    try expectProblems(try problemsOf(a, try probeText(a, &.{ "sign.keychain=0", "sign.password=0" })), &.{
        "no release keychain (~/Library/Keychains/crane-release.keychain-db): the account holder sets it up once (docs/releasing.md, \"Signing\")",
    });
    // The keychain, no password file: the identity is still listed (it
    // needs no unlock), the notary profile cannot be asked.
    try expectProblems(try problemsOf(a, try probeText(a, &.{ "sign.keychain=1", "sign.password=0", try identityLines(a, one_identity) })), &.{
        "no keychain password file (~/.crane-release/keychain.pass, mode 600): the release cannot unlock the keychain to sign",
    });
    // The password does not unlock it.
    try expectProblems(try problemsOf(a, try probeText(a, &.{ "sign.keychain=1", "sign.password=1", "sign.unlocked=0", try identityLines(a, one_identity) })), &.{
        "the release keychain did not unlock with ~/.crane-release/keychain.pass (security -i, the password on its standard input)",
    });
    // The notary profile does not answer: what notarytool said, never more.
    try expectProblems(try problemsOf(a, try probeText(a, &.{ "sign.keychain=1", "sign.password=1", "sign.unlocked=1", try identityLines(a, one_identity), "sign.notary=69", "sign.notary_said=Error: HTTP status code: 401. Unable to authenticate." })), &.{
        "the notarytool profile crane-notary does not answer (xcrun notarytool history exited 69: Error: HTTP status code: 401. Unable to authenticate.)",
    });
}

test "the identity: exactly one valid Developer ID Application, or the one ~/.crane-release/identity names" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const ok = [_][]const u8{ "sign.keychain=1", "sign.password=1", "sign.unlocked=1", "sign.notary=0" };
    const with = struct {
        fn lines(ar: std.mem.Allocator, extra: []const []const u8) ![]const u8 {
            return probeText(ar, try std.mem.concat(ar, []const u8, &.{ &ok, extra }));
        }
    };
    // None valid: the certificate without its key or its intermediates, or
    // only a development identity.
    const dev_only = "  1) " ++ other_sha ++ " \"Apple Development: Example Person (ZZZZZ99999)\"\n     1 valid identities found";
    const none_valid = "     0 valid identities found";
    const want_none = "no valid Developer ID Application identity in the release keychain (security find-identity -v -p codesigning lists it only with its private key and Apple's Developer ID G2 intermediate and DeveloperIDCA certificates)";
    for ([_][]const u8{ dev_only, none_valid }) |listing| {
        try expectProblems(try problemsOf(a, try with.lines(a, &.{try identityLines(a, listing)})), &.{want_none});
    }
    // Two: codesign --sign "Developer ID Application" is ambiguous.
    const two = "  1) " ++ dev_id_sha ++ " \"Developer ID Application: Example Person (ABCDE12345)\"\n  2) " ++ other_sha ++ " \"Developer ID Application: Example Person (ABCDE12345)\"\n     2 valid identities found";
    try expectProblems(try problemsOf(a, try with.lines(a, &.{try identityLines(a, two)})), &.{
        "2 valid Developer ID Application identities in the release keychain: name the one to sign with by its SHA-1 in ~/.crane-release/identity",
    });
    // Named by SHA-1 (any case) or by full name: that one, if it is valid.
    const lower = try std.ascii.allocLowerString(a, other_sha);
    for ([_][]const u8{ other_sha, lower, "Developer ID Application: Example Person (ABCDE12345)" }) |named| {
        const line = try std.fmt.allocPrint(a, "sign.named={s}", .{named});
        try expectProblems(try problemsOf(a, try with.lines(a, &.{ line, try identityLines(a, two) })), &.{});
    }
    // Named, but not among the valid Developer ID identities.
    try expectProblems(try problemsOf(a, try with.lines(a, &.{ "sign.named=FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF", try identityLines(a, two) })), &.{
        "~/.crane-release/identity names no valid Developer ID Application identity of the release keychain",
    });
    try expectProblems(try problemsOf(a, try with.lines(a, &.{ "sign.named=" ++ other_sha, try identityLines(a, dev_only) })), &.{
        "~/.crane-release/identity names no valid Developer ID Application identity of the release keychain",
    });
}

/// `security` on a fake signing host: `-i` unlocks the keychain only when its
/// standard input carries the right password for the right keychain;
/// `find-identity -v -p codesigning <keychain>` lists one Developer ID.
const fake_security =
    \\#!/bin/sh
    \\kc="$HOME/Library/Keychains/crane-release.keychain-db"
    \\case "$1" in
    \\  -i) read -r line; [ "$line" = "unlock-keychain -p Correct_Horse-1 $kc" ] && exit 0; exit 1 ;;
    \\  find-identity) [ "$2 $3 $4 $5" = "-v -p codesigning $kc" ] || exit 2
    \\    printf '  1) 0123456789ABCDEF0123456789ABCDEF01234567 "Developer ID Application: Example Person (ABCDE12345)"\n     1 valid identities found\n'; exit 0 ;;
    \\esac
    \\exit 2
    \\
;

/// `xcrun notarytool history` on a fake signing host: Apple answers when
/// $HOME/notary-ok exists, else a 401.
const fake_xcrun =
    \\#!/bin/sh
    \\[ "$1 $2 $3 $4 $5 $6" = "notarytool history --keychain-profile crane-notary --keychain $HOME/Library/Keychains/crane-release.keychain-db" ] || exit 2
    \\if [ -f "$HOME/notary-ok" ]; then echo '{"history":[]}'; exit 0; fi
    \\echo "Error: HTTP status code: 401. Unable to authenticate." >&2
    \\exit 69
    \\
;

test "the signing probe, run under bash on a fake signing host: it unlocks through standard input and never prints the password" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const home = try tmp.dir.realPathFileAlloc(testing.io, ".", a);
    try tmp.dir.createDirPath(testing.io, "bin");
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "bin/security", .data = fake_security, .flags = .{ .permissions = .executable_file } });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "bin/xcrun", .data = fake_xcrun, .flags = .{ .permissions = .executable_file } });
    var env: std.process.Environ.Map = .init(testing.allocator);
    defer env.deinit();
    try env.put("HOME", home);
    try env.put("PATH", try std.fmt.allocPrint(a, "{s}/bin:/usr/bin:/bin", .{home}));
    const command = try remote.bashCommand(a, try signing.hostProbeScript(a));
    const run = struct {
        fn probe(ar: std.mem.Allocator, e: *const std.process.Environ.Map, cmd: []const u8) ![]const []const u8 {
            const r = try std.process.run(ar, testing.io, .{ .argv = &.{ "/bin/sh", "-c", cmd }, .environ_map = e });
            try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, r.term);
            // The password is never in what the probe prints.
            try testing.expect(std.mem.indexOf(u8, r.stdout, "Correct_Horse") == null);
            try testing.expect(std.mem.indexOf(u8, r.stderr, "Correct_Horse") == null);
            return signing.hostProblems(ar, try signing.parseHostProbe(ar, r.stdout));
        }
    };
    // Nothing set up: no keychain.
    try expectProblems(try run.probe(a, &env, command), &.{
        "no release keychain (~/Library/Keychains/crane-release.keychain-db): the account holder sets it up once (docs/releasing.md, \"Signing\")",
    });
    try tmp.dir.createDirPath(testing.io, "Library/Keychains");
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "Library/Keychains/crane-release.keychain-db", .data = "fixture" });
    try tmp.dir.createDirPath(testing.io, ".crane-release");
    // A wrong password: it does not unlock, and the notary is not asked.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = ".crane-release/keychain.pass", .data = "Wrong_Horse-2\n" });
    try expectProblems(try run.probe(a, &env, command), &.{
        "the release keychain did not unlock with ~/.crane-release/keychain.pass (security -i, the password on its standard input)",
    });
    // The right one; Apple refuses the profile's key.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = ".crane-release/keychain.pass", .data = "Correct_Horse-1\n" });
    try expectProblems(try run.probe(a, &env, command), &.{
        "the notarytool profile crane-notary does not answer (xcrun notarytool history exited 69: Error: HTTP status code: 401. Unable to authenticate.)",
    });
    // Apple answers: ready to sign.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "notary-ok", .data = "" });
    try expectProblems(try run.probe(a, &env, command), &.{});
}
