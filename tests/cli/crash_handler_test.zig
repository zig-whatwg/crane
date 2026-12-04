const std = @import("std");
const testing = std.testing;
const crash_handler = @import("crash_handler");
const cli_fixtures = @import("cli_fixtures");

test "crash_handler: formats panic header with version, sha, build info, and message" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();

    const info: crash_handler.BuildInfo = .{
        .version = "0.1.0",
        .git_sha = "8e14eb4dc",
        .build_mode = "ReleaseSafe",
        .os = "macos",
        .arch = "aarch64",
        .zig_version = "0.17.1-dev",
        .command = "crane --mcp-port=9223 https://example.com",
    };

    try crash_handler.writeHeader(&out.writer, info, .{ .panic = "index out of bounds" });
    const text = out.written();

    try testing.expect(std.mem.indexOf(u8, text, "Crane crashed") != null);
    try testing.expect(std.mem.indexOf(u8, text, "0.1.0") != null);
    try testing.expect(std.mem.indexOf(u8, text, "8e14eb4dc") != null);
    try testing.expect(std.mem.indexOf(u8, text, "ReleaseSafe") != null);
    try testing.expect(std.mem.indexOf(u8, text, "macos") != null);
    try testing.expect(std.mem.indexOf(u8, text, "aarch64") != null);
    try testing.expect(std.mem.indexOf(u8, text, "0.17.1-dev") != null);
    try testing.expect(std.mem.indexOf(u8, text, "Command:    crane --mcp-port=9223 https://example.com") != null);
    try testing.expect(std.mem.indexOf(u8, text, "index out of bounds") != null);
    try testing.expect(std.mem.indexOf(u8, text, "Stack trace:") != null);
}

test "crash_handler: formatCommandLine strips argv0 path, quotes shell chars, redacts secrets, and truncates" {
    var buf: [256]u8 = undefined;

    const basic = crash_handler.formatCommandLine(&buf, &.{
        "/Users/dev/bin/crane",
        "--mcp-port=9223",
        "data:text/html,<script>console.log(\"ran\", 6*7)</script>",
    });
    try testing.expectEqualStrings(
        "crane --mcp-port=9223 'data:text/html,<script>console.log(\"ran\", 6*7)</script>'",
        basic,
    );

    const redacted = crash_handler.formatCommandLine(&buf, &.{
        "/opt/crane",
        "--mcp-token=supersecret",
        "--password",
        "hunter2",
        "--proxy-server=http://alice:pw@proxy.local:8080",
        "https://bob:topsecret@example.com/page",
    });
    try testing.expect(std.mem.indexOf(u8, redacted, "supersecret") == null);
    try testing.expect(std.mem.indexOf(u8, redacted, "hunter2") == null);
    try testing.expect(std.mem.indexOf(u8, redacted, "alice:pw") == null);
    try testing.expect(std.mem.indexOf(u8, redacted, "bob:topsecret") == null);
    try testing.expect(std.mem.indexOf(u8, redacted, "--mcp-token=<redacted>") != null);
    try testing.expect(std.mem.indexOf(u8, redacted, "--password <redacted>") != null);
    try testing.expect(std.mem.indexOf(u8, redacted, "http://<redacted>@proxy.local:8080") != null);
    try testing.expect(std.mem.indexOf(u8, redacted, "https://<redacted>@example.com/page") != null);

    var small: [24]u8 = undefined;
    const trunc = crash_handler.formatCommandLine(&small, &.{
        "/usr/local/bin/crane",
        "--remote-debugging-port=9222",
        "--mcp-port=9223",
    });
    try testing.expect(trunc.len <= small.len);
    try testing.expect(std.mem.endsWith(u8, trunc, " ..."));
}

test "crash_handler: formatCommandLine redacts secret values in a URL's query and fragment" {
    var buf: [1024]u8 = undefined;
    const out = crash_handler.formatCommandLine(&buf, &.{
        "/opt/crane",
        "https://example.com/cb?token=tok123&page=2&access_token=at456&api_key=ak789#id_token=idt000&state=keepme",
        "--url=https://s3.example.com/b/o?X-Amz-Signature=sig111&X-Amz-Credential=cred222&sig=sig333&code=oauth444&key=k555&x=1",
        "http://example.com/plain?a=1&b=2#frag",
    });
    inline for (.{ "tok123", "at456", "ak789", "idt000", "sig111", "cred222", "sig333", "oauth444", "k555" }) |secret| {
        try testing.expect(std.mem.indexOf(u8, out, secret) == null);
    }
    // Names and the rest of the URL stay.
    try testing.expect(std.mem.indexOf(u8, out, "token=<redacted>") != null);
    try testing.expect(std.mem.indexOf(u8, out, "access_token=<redacted>") != null);
    try testing.expect(std.mem.indexOf(u8, out, "#id_token=<redacted>&state=keepme") != null);
    try testing.expect(std.mem.indexOf(u8, out, "page=2") != null);
    try testing.expect(std.mem.indexOf(u8, out, "X-Amz-Signature=<redacted>") != null);
    try testing.expect(std.mem.indexOf(u8, out, "&x=1") != null);
    // A URL with nothing sensitive is untouched.
    try testing.expect(std.mem.indexOf(u8, out, "'http://example.com/plain?a=1&b=2#frag'") != null);
}

test "crash_handler: real SIGTRAP subprocess prints the SIGTRAP banner and GitHub issue URL" {
    const res = try std.process.run(testing.allocator, testing.io, .{
        .argv = &.{ cli_fixtures.crash_fixture, "trap" },
    });
    defer testing.allocator.free(res.stdout);
    defer testing.allocator.free(res.stderr);
    errdefer std.debug.print("\ntrap stderr:\n{s}\n", .{res.stderr});

    try testing.expect(res.term == .signal);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "Crane crashed") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "SIGTRAP") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "https://github.com/zig-whatwg/crane/issues/new") != null);
}

test "crash_handler: real SIGILL subprocess prints the SIGILL banner and GitHub issue URL" {
    const res = try std.process.run(testing.allocator, testing.io, .{
        .argv = &.{ cli_fixtures.crash_fixture, "ill" },
    });
    defer testing.allocator.free(res.stdout);
    defer testing.allocator.free(res.stderr);
    errdefer std.debug.print("\nill stderr:\n{s}\n", .{res.stderr});

    try testing.expect(res.term == .signal);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "Crane crashed") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "SIGILL") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "https://github.com/zig-whatwg/crane/issues/new") != null);
}

test "crash_handler: formats signal header with address and without address" {
    var out1: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out1.deinit();

    const info: crash_handler.BuildInfo = .{
        .version = "0.1.0",
        .git_sha = "abc1234",
        .build_mode = "ReleaseSafe",
        .os = "linux",
        .arch = "x86_64",
        .zig_version = "0.17.1-dev",
    };

    try crash_handler.writeHeader(&out1.writer, info, .{ .signal = .{ .name = "SIGSEGV (Segmentation fault)", .addr = 0x1234 } });
    const text1 = out1.written();
    try testing.expect(std.mem.indexOf(u8, text1, "SIGSEGV (Segmentation fault)") != null);
    try testing.expect(std.mem.indexOf(u8, text1, "0x1234") != null);

    var out2: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out2.deinit();
    try crash_handler.writeHeader(&out2.writer, info, .{ .signal = .{ .name = "SIGABRT (Aborted)", .addr = null } });
    const text2 = out2.written();
    try testing.expect(std.mem.indexOf(u8, text2, "SIGABRT (Aborted)") != null);
    try testing.expect(std.mem.indexOf(u8, text2, "0x") == null);
}

test "crash_handler: footer contains agent/human triage workflow, both GitHub URLs, and 4-step checklist" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();

    try crash_handler.writeFooter(&out.writer);
    const text = out.written();

    try testing.expect(std.mem.indexOf(u8, text, "copy/paste") != null);
    try testing.expect(std.mem.indexOf(u8, text, "AI agent") != null);
    // Step 1: Search open and closed issues first.
    try testing.expect(std.mem.indexOf(u8, text, "1.") != null);
    try testing.expect(std.mem.indexOf(u8, text, "open and closed") != null);
    try testing.expect(std.mem.indexOf(u8, text, "https://github.com/zig-whatwg/crane/issues\n") != null);
    // Step 2: Closed matching issue rules (wontfix, released -> upgrade, unreleased -> nightly).
    try testing.expect(std.mem.indexOf(u8, text, "2.") != null);
    try testing.expect(std.mem.indexOf(u8, text, "wontfix") != null);
    try testing.expect(std.mem.indexOf(u8, text, "not planned") != null);
    try testing.expect(std.mem.indexOf(u8, text, "upgrade Crane") != null);
    try testing.expect(std.mem.indexOf(u8, text, "nightly release channel") != null);
    // Step 3: Open matching issue rule (no duplicate, comment if helpful).
    try testing.expect(std.mem.indexOf(u8, text, "3.") != null);
    try testing.expect(std.mem.indexOf(u8, text, "duplicate") != null);
    try testing.expect(std.mem.indexOf(u8, text, "comment") != null);
    // Step 4: New issue URL and required details.
    try testing.expect(std.mem.indexOf(u8, text, "4.") != null);
    try testing.expect(std.mem.indexOf(u8, text, "https://github.com/zig-whatwg/crane/issues/new") != null);
    try testing.expect(std.mem.indexOf(u8, text, "version, build, command, cause") != null);
    try testing.expect(std.mem.indexOf(u8, text, "URL/HTML") != null);
    try testing.expect(std.mem.indexOf(u8, text, "stack trace") != null);
}

test "crash_handler: real panic subprocess prints banner, version, command, stack trace, and GitHub issue URL" {
    const res = try std.process.run(testing.allocator, testing.io, .{
        .argv = &.{ cli_fixtures.crash_fixture, "panic", "--mcp-port=9223" },
    });
    defer testing.allocator.free(res.stdout);
    defer testing.allocator.free(res.stderr);
    errdefer std.debug.print("\npanic stderr:\n{s}\n", .{res.stderr});

    // Must terminate abnormally (signal or non-zero exit).
    switch (res.term) {
        .exited => |code| try testing.expect(code != 0),
        .signal => {},
        else => {},
    }

    try testing.expect(std.mem.indexOf(u8, res.stderr, "Crane crashed") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "0.1.0-test") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "deadbeef0") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "ReleaseSafe") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "Command:    cli_crash_fixture panic --mcp-port=9223") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "intentional crash fixture panic") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "https://github.com/zig-whatwg/crane/issues\n") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "https://github.com/zig-whatwg/crane/issues/new") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "wontfix") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "nightly release channel") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "1.") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "4.") != null);
    // Symbolized stack trace must reference triggerPanic or crash_fixture.zig.
    try testing.expect(std.mem.indexOf(u8, res.stderr, "triggerPanic") != null or
        std.mem.indexOf(u8, res.stderr, "crash_fixture.zig") != null);
}

test "crash_handler: real SIGABRT subprocess prints signal banner, command, stack trace, and GitHub issue URL" {
    const res = try std.process.run(testing.allocator, testing.io, .{
        .argv = &.{ cli_fixtures.crash_fixture, "abort", "--viewport=1280x720" },
    });
    defer testing.allocator.free(res.stdout);
    defer testing.allocator.free(res.stderr);
    errdefer std.debug.print("\nabort stderr:\n{s}\n", .{res.stderr});

    switch (res.term) {
        .exited => |code| try testing.expect(code != 0),
        .signal => {},
        else => {},
    }

    try testing.expect(std.mem.indexOf(u8, res.stderr, "Crane crashed") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "0.1.0-test") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "Command:    cli_crash_fixture abort --viewport=1280x720") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "SIGABRT") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "https://github.com/zig-whatwg/crane/issues/new") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "1.") != null);
    try testing.expect(std.mem.indexOf(u8, res.stderr, "4.") != null);
}

test "crash_handler: the Version line names the binary, so a nightly's report says crane-nightly" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try crash_handler.writeHeader(&out.writer, .{ .name = "crane-nightly", .version = "2026-12-03", .git_sha = "abc123def" }, .{ .panic = "x" });
    try testing.expect(std.mem.indexOf(u8, out.written(), "Version:    crane-nightly 2026-12-03 (abc123def)\n") != null);
    out.clearRetainingCapacity();
    try crash_handler.writeHeader(&out.writer, .{ .version = "0.1.0", .git_sha = "abc123def" }, .{ .panic = "x" });
    try testing.expect(std.mem.indexOf(u8, out.written(), "Version:    crane 0.1.0 (abc123def)\n") != null);
}
