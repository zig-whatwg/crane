//! Lane mcp4 batch F1 ([ruling mcp4-16]; queue 112, GH #35): a URL pattern
//! constructed and tested with no engine - a null realm - as Chrome's
//! url_pattern::SimpleUrlPatternMatcher (components/url_pattern/
//! simple_url_pattern_matcher.h, Chromium 157) does for
//! Network.emulateNetworkConditionsByRule's urlPattern in its network
//! service: a constructor string with no base URL, no regexp group and no
//! ignoreCase, matched with `test` only. The cases are the raw-CDP probe's
//! (tmp/probes/mcp4-netrules, Chrome for Testing 157, 2:14 AM ET
//! 2026-12-02) and the shapes the generated regular expressions take.
//!
//! In tests/v8 although no engine runs: constructing a pattern references
//! the engine's RegExp operations (regexp.zig takes either path), which the
//! engine-free tests/urlpattern binary does not link.

const std = @import("std");
const up = @import("urlpattern");
const A = std.testing.allocator;

fn create(pattern: []const u8) !up.URLPattern {
    return up.URLPattern.create(A, null, .{ .string = pattern }, .{});
}

fn expectRejected(pattern: []const u8) !void {
    if (create(pattern)) |p| {
        var copy = p;
        copy.deinit(A);
        std.log.err("accepted {s}", .{pattern});
        return error.TestUnexpectedResult;
    } else |err| switch (err) {
        error.OutOfMemory => return err,
        else => {},
    }
}

fn expectMatches(pattern: []const u8, cases: []const struct { []const u8, bool }) !void {
    var p = try create(pattern);
    defer p.deinit(A);
    for (cases) |case| {
        const got = try up.testMatch(A, null, &p, case[0], null);
        if (got != case[1]) {
            std.log.err("{s} on {s}: {} (expected {})", .{ pattern, case[0], got, case[1] });
            return error.TestUnexpectedResult;
        }
    }
}

test "with no engine, a pattern Chrome's simple matcher refuses is refused" {
    // A relative pattern (no base URL), a regexp group, a bad host, a lone
    // group opener and a bare glob: Chrome answers "failed to parse as a
    // URLPattern" for each.
    try expectRejected("/relative/*");
    try expectRejected("http://127.0.0.1:8080/(a|b)");
    try expectRejected("http://[");
    // As Chrome's URLPattern constructor refuses them (lane mcp4 probe
    // ctor.mjs): a host with a lone "[", an unescaped ":" read as a group
    // with no name.
    try expectRejected("http://a[b/");
    try expectRejected("http://[::1]/x");
    try expectRejected("(");
    try expectRejected("*example*");
    try expectRejected("http://a.test/:id(\\d+)");
    // ignoreCase is not supported without an engine (Chrome's simple
    // matcher has none either).
    try std.testing.expectError(error.NotSupported, up.URLPattern.create(A, null, .{ .string = "http://a.test/*" }, .{ .ignore_case = true }));
}

test "with no engine, wildcards, named groups and modifiers match as their regular expressions do" {
    try expectMatches("http://127.0.0.1:8080/blocked*", &.{
        .{ "http://127.0.0.1:8080/blocked", true },
        .{ "http://127.0.0.1:8080/blocked/x", true },
        .{ "http://127.0.0.1:8080/ok", false },
        .{ "http://127.0.0.1:8081/blocked", false },
    });
    try expectMatches("http://127.0.0.1:8080/:seg", &.{
        .{ "http://127.0.0.1:8080/x", true },
        .{ "http://127.0.0.1:8080/x/y", false },
        .{ "http://127.0.0.1:8080/", false },
    });
    try expectMatches("http://127.0.0.1:*/q*", &.{
        .{ "http://127.0.0.1:8080/q", true },
        .{ "http://127.0.0.1:9/qq", true },
        .{ "http://127.0.0.1:8080/r", false },
    });
    // An omitted port is the scheme's default port only.
    try expectMatches("http://127.0.0.1/*", &.{
        .{ "http://127.0.0.1:8080/x", false },
        .{ "http://127.0.0.1/x", true },
    });
    try expectMatches("http://127.0.0.1:8080/s?a=*", &.{
        .{ "http://127.0.0.1:8080/s?a=1", true },
        .{ "http://127.0.0.1:8080/s?b=1", false },
        .{ "http://127.0.0.1:8080/s", false },
    });
    try expectMatches("https://*.example.com/*", &.{
        .{ "https://a.example.com/x", true },
        .{ "https://a.b.example.com/", true },
        .{ "https://example.com/x", false },
    });
    try expectMatches("*://*:*/*", &.{
        .{ "http://x.test/", true },
        .{ "https://x.test:8443/a?b#c", true },
    });
    try expectMatches("http://h.test/a/:x?/b", &.{
        .{ "http://h.test/a/b", true },
        .{ "http://h.test/a/q/b", true },
        .{ "http://h.test/a/q/r/b", false },
    });
    try expectMatches("http://h.test/files/:p+", &.{
        .{ "http://h.test/files/a", true },
        .{ "http://h.test/files/a/b", true },
        .{ "http://h.test/files", false },
    });
    try expectMatches("http://h.test/files/:p*", &.{
        .{ "http://h.test/files", true },
        .{ "http://h.test/files/a/b", true },
        .{ "http://h.test/filesx", false },
    });
    try expectMatches("http://h.test/{a}?b", &.{
        .{ "http://h.test/ab", true },
        .{ "http://h.test/b", true },
        .{ "http://h.test/aab", false },
    });
    // The pattern and the URL are both canonicalized: an upper-case host,
    // a non-ASCII path.
    try expectMatches("http://H.TEST/caf\u{e9}", &.{
        .{ "http://h.test/caf%C3%A9", true },
        .{ "http://h.test/cafe", false },
    });
}

test "with no engine, exec is not supported: it needs the engine's captures" {
    var p = try create("http://h.test/:x");
    defer p.deinit(A);
    try std.testing.expectError(error.NotSupported, up.exec(A, null, &p, "http://h.test/a", null));
}
