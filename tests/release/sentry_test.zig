//! tools/release/sentry.zig: the nightly uploads its debug information to
//! Sentry with a pinned, checked sentry-cli before it publishes (queue
//! 268a, [ruling infra1-6] Q2), and the token never reaches a command line.

const std = @import("std");
const testing = std.testing;
const sentry = @import("release_sentry");

test "the pinned sentry-cli: its release asset's URL, and only bytes with its SHA-256 run" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    try testing.expectEqualStrings(
        "https://github.com/getsentry/sentry-cli/releases/download/3.8.2/sentry-cli-Linux-x86_64",
        try sentry.downloadUrl(arena.allocator()),
    );
    try testing.expect(!sentry.isPinned("not sentry-cli"));
    try testing.expect(!sentry.isPinned(""));
    // The digest itself: 64 lowercase hex digits.
    try testing.expectEqual(@as(usize, 64), sentry.cli_sha256.len);
    for (sentry.cli_sha256) |c| try testing.expect(std.ascii.isDigit(c) or (c >= 'a' and c <= 'f'));
}

test "the token file and the project file" {
    try testing.expectEqualStrings("sntrys_abc", sentry.token("  sntrys_abc\n").?);
    try testing.expect(sentry.token(" \n") == null);
    const p = sentry.parseProject("crane-30/native\n").?;
    try testing.expectEqualStrings("crane-30", p.org);
    try testing.expectEqualStrings("native", p.project);
    try testing.expect(sentry.parseProject("crane-30") == null);
    try testing.expect(sentry.parseProject("/native") == null);
    try testing.expect(sentry.parseProject("a/b/c") == null);
}

test "the upload waits for processing and names no token; the check reads JSON" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const up = try sentry.uploadArgv(a, "/t/sentry-cli", .{ .org = "crane-30", .project = "native" }, &.{ "/s/a.debug", "/s/b.dSYM" });
    try testing.expectEqualStrings("/t/sentry-cli debug-files upload --org crane-30 --project native --wait /s/a.debug /s/b.dSYM", try std.mem.join(a, " ", up));
    for (up) |w| {
        try testing.expect(std.mem.indexOf(u8, w, "sntrys_") == null);
        try testing.expect(std.mem.indexOf(u8, w, "token") == null);
    }
    const check = try sentry.checkArgv(a, "/t/sentry-cli", "/s/a.debug");
    try testing.expectEqualStrings("/t/sentry-cli debug-files check --json /s/a.debug", try std.mem.join(a, " ", check));
    try testing.expectEqualStrings("SENTRY_AUTH_TOKEN", sentry.token_variable);
}
