//! tools/release/signing.zig: a release's macOS program is signed with the
//! Developer ID, under the hardened runtime with V8's JIT entitlement, and
//! notarized; a release refuses a macOS asset that is not ([ruling rel01-3],
//! rel01-4). Nightlies are not signed.

const std = @import("std");
const testing = std.testing;
const signing = @import("release_signing");
const fixtures = @import("release_fixtures");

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
