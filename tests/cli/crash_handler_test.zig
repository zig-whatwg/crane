const std = @import("std");
const testing = std.testing;
const crash_handler = @import("crash_handler");
const cli_fixtures = @import("cli_fixtures");

/// `n` copies of `c`, comptime (Zig 0.17 has no `**`).
fn rep(comptime c: u8, comptime n: usize) *const [n]u8 {
    const a: [n]u8 = comptime @splat(c);
    return &a;
}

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

// ============================================================================
// Lane cli1 (GitHub #113): the crash log. A crash also appends one compact
// entry - a header line, the stack trace, a blank line - to one running log
// per channel, before the stderr banner, so a crash whose stderr nobody keeps
// (an MCP client's pipe) still leaves its record. No banner and no
// issue-reporting text in the log; the banner names the log.
// ============================================================================

const cli1_info: crash_handler.BuildInfo = .{
    .name = "crane-nightly",
    .version = "2026-12-03",
    .git_sha = "4248b0462",
    .build_mode = "ReleaseSafe",
    .os = "macos",
    .arch = "aarch64",
};

test "crash log: a panic's header line names time (UTC), pid, binary, version, commit, build, OS-arch and the message" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    // 2026-12-04T04:31:07Z
    try crash_handler.writeLogHeader(&out.writer, cli1_info, .{ .panic = "index out of bounds: index 5, len 3" }, 1796358667, 48211);
    try testing.expectEqualStrings(
        "2026-12-04T04:31:07Z pid=48211 crane-nightly 2026-12-03 (4248b0462) ReleaseSafe macos-aarch64 panic: index out of bounds: index 5, len 3\n",
        out.written(),
    );
}

test "crash log: a signal's header line names the signal and its address, or no address" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var info = cli1_info;
    info.name = "crane";
    info.os = "linux";
    info.arch = "x86_64";
    try crash_handler.writeLogHeader(&out.writer, info, .{ .signal = .{ .name = "SIGSEGV (Segmentation fault)", .addr = 0x10 } }, 0, 7);
    try testing.expectEqualStrings("1970-01-01T00:00:00Z pid=7 crane 2026-12-03 (4248b0462) ReleaseSafe linux-x86_64 signal: SIGSEGV (Segmentation fault) at 0x10\n", out.written());
    out.clearRetainingCapacity();
    try crash_handler.writeLogHeader(&out.writer, info, .{ .signal = .{ .name = "SIGABRT (Aborted)" } }, 951782400, 7);
    try testing.expectEqualStrings("2000-02-29T00:00:00Z pid=7 crane 2026-12-03 (4248b0462) ReleaseSafe linux-x86_64 signal: SIGABRT (Aborted)\n", out.written());
}

test "crash log: a header stays one line - a message's control characters become spaces, and it is capped" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try crash_handler.writeLogHeader(&out.writer, cli1_info, .{ .panic = "line one\nline two\ttab\r" }, 0, 1);
    try testing.expectStringEndsWith(out.written(), "panic: line one line two tab \n");
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, out.written(), "\n"));

    out.clearRetainingCapacity();
    const long = rep('x', crash_handler.max_log_message_len + 100);
    try crash_handler.writeLogHeader(&out.writer, cli1_info, .{ .panic = long }, 0, 1);
    const tail = out.written()[std.mem.indexOf(u8, out.written(), "panic: ").? + "panic: ".len ..];
    try testing.expectEqual(crash_handler.max_log_message_len + 1, tail.len);
}

/// A log of `count` entries, each a header (a second apart) and `body_lines`
/// trace lines, then a blank line.
fn buildLog(allocator: std.mem.Allocator, count: usize, body_lines: usize) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    for (0..count) |i| {
        try crash_handler.writeLogHeader(&out.writer, cli1_info, .{ .panic = "p" }, @intCast(1796358667 + i), @intCast(i));
        for (0..body_lines) |line| try out.writer.print("/src/x.zig:{d}:1: 0x1234 in frame{d} (crane)\n", .{ line, i });
        try out.writer.writeByte('\n');
    }
    return out.toOwnedSlice();
}

test "crash log: under the cap, the start-up trim keeps everything" {
    const log = try buildLog(testing.allocator, 3, 4);
    defer testing.allocator.free(log);
    try testing.expectEqual(log.len, crash_handler.trimLog(log, crash_handler.log_keep_bytes).len);
}

test "crash log: over the cap, the trim keeps the newest whole entries that fit, cut at a header line" {
    // About 10 KiB an entry: well over 1 MiB in all.
    const log = try buildLog(testing.allocator, 150, 200);
    defer testing.allocator.free(log);
    try testing.expect(log.len > crash_handler.log_size_cap);
    const kept = crash_handler.trimLog(log, crash_handler.log_keep_bytes);
    try testing.expect(kept.len <= crash_handler.log_keep_bytes);
    // It is a suffix that starts at an entry's header...
    try testing.expect(std.mem.endsWith(u8, log, kept));
    try testing.expectStringStartsWith(kept, "2026-12-0");
    try testing.expect(log[log.len - kept.len - 1] == '\n' and log[log.len - kept.len - 2] == '\n');
    // ...holding the newest entry (pid=149), and as many whole entries as
    // fit: one more would not.
    try testing.expect(std.mem.indexOf(u8, kept, "pid=149 ") != null);
    const entries = std.mem.count(u8, kept, " pid=");
    const entry_len = kept.len / entries;
    try testing.expect(kept.len + entry_len > crash_handler.log_keep_bytes);
}

test "crash log: an entry longer than what is kept is kept alone; a log with no entry is emptied" {
    const log = try buildLog(testing.allocator, 2, 13000);
    defer testing.allocator.free(log);
    try testing.expect(log.len > crash_handler.log_size_cap);
    const kept = crash_handler.trimLog(log, 1024);
    try testing.expectStringStartsWith(kept, "2026-12-0");
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, kept, " pid="));
    try testing.expect(std.mem.indexOf(u8, kept, "pid=1 ") != null);

    const junk = try testing.allocator.alloc(u8, crash_handler.log_size_cap + 1);
    defer testing.allocator.free(junk);
    @memset(junk, 'j');
    try testing.expectEqual(@as(usize, 0), crash_handler.trimLog(junk, 1024).len);
}

test "crash log: setCrashLog takes a path once, refuses an empty or too long one" {
    // The process-wide path is the crash handler's; this test leaves it as
    // it found it (none) - no crash happens here.
    try testing.expectEqual(@as(?[]const u8, null), crash_handler.crashLogPath());
    try testing.expect(!crash_handler.setCrashLog(""));
    try testing.expect(!crash_handler.setCrashLog(rep('x', crash_handler.max_log_path_len + 1)));
    try testing.expectEqual(@as(?[]const u8, null), crash_handler.crashLogPath());
}

/// A scratch directory's absolute path, OWNED; `tmp` holds it.
fn scratchPath(tmp: *std.testing.TmpDir) ![:0]u8 {
    return tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
}

fn readLog(path: []const u8) ![]u8 {
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(1 << 22));
}

/// The log entries' header lines, in order.
fn expectEntry(entry: []const u8, kind: []const u8) !void {
    const header_end = std.mem.indexOfScalar(u8, entry, '\n').?;
    const header = entry[0..header_end];
    try testing.expect(std.mem.indexOf(u8, header, " pid=") == "YYYY-MM-DDTHH:MM:SSZ".len);
    try testing.expect(std.mem.indexOf(u8, header, " cli_crash_fixture 0.1.0-test (deadbeef0) ReleaseSafe ") != null or
        std.mem.indexOf(u8, header, " crane 0.1.0-test (deadbeef0) ReleaseSafe ") != null);
    try testing.expect(std.mem.indexOf(u8, header, kind) != null);
    // The trace follows: it names the fixture's frames.
    const body = entry[header_end + 1 ..];
    try testing.expect(body.len > 0);
    try testing.expect(std.mem.indexOf(u8, body, "crash_fixture.zig") != null or std.mem.indexOf(u8, body, "cli_crash_fixture") != null);
    // No empty line inside an entry: a blank line only ever ends one.
    try testing.expect(std.mem.indexOf(u8, body, "\n\n") == null);
    // No banner and no issue-reporting text.
    try testing.expect(std.mem.indexOf(u8, entry, "Crane crashed") == null);
    try testing.expect(std.mem.indexOf(u8, entry, "=====") == null);
    try testing.expect(std.mem.indexOf(u8, entry, "github.com") == null);
    try testing.expect(std.mem.indexOf(u8, entry, "Command:") == null);
}

/// The log's entries: split at the blank lines that end them.
fn entriesOf(allocator: std.mem.Allocator, log: []const u8) ![]const []const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    errdefer list.deinit(allocator);
    try testing.expect(std.mem.endsWith(u8, log, "\n\n"));
    var it = std.mem.splitSequence(u8, log[0 .. log.len - 2], "\n\n");
    while (it.next()) |e| try list.append(allocator, e);
    return list.toOwnedSlice(allocator);
}

test "crash log: a real panic and a real SIGABRT each append one entry, and the banner names the log" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try scratchPath(&tmp);
    defer testing.allocator.free(dir);
    const log_path = try std.fs.path.join(testing.allocator, &.{ dir, "crashes.log" });
    defer testing.allocator.free(log_path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--crash-log={s}", .{log_path});
    defer testing.allocator.free(flag);

    for ([_][]const u8{ "panic", "abort" }) |mode| {
        const res = try std.process.run(testing.allocator, testing.io, .{ .argv = &.{ cli_fixtures.crash_fixture, mode, flag } });
        defer testing.allocator.free(res.stdout);
        defer testing.allocator.free(res.stderr);
        errdefer std.debug.print("\n{s} stderr:\n{s}\n", .{ mode, res.stderr });
        try testing.expect(std.mem.indexOf(u8, res.stderr, "Crane crashed") != null);
        const line = try std.fmt.allocPrint(testing.allocator, "Crash log:  {s}\n", .{log_path});
        defer testing.allocator.free(line);
        try testing.expect(std.mem.indexOf(u8, res.stderr, line) != null);
    }

    const log = try readLog(log_path);
    defer testing.allocator.free(log);
    errdefer std.debug.print("\nlog:\n{s}\n", .{log});
    const entries = try entriesOf(testing.allocator, log);
    defer testing.allocator.free(entries);
    try testing.expectEqual(@as(usize, 2), entries.len);
    try expectEntry(entries[0], "panic: intentional crash fixture panic");
    try expectEntry(entries[1], "signal: SIGABRT (Aborted)");

    // The file is its owner's alone.
    const st = try std.Io.Dir.cwd().statFile(testing.io, log_path, .{});
    try testing.expectEqual(@as(u32, 0o600), @as(u32, @intCast(st.permissions.toMode() & 0o777)));
}

test "crash log: a crash with stderr closed still writes its entry" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try scratchPath(&tmp);
    defer testing.allocator.free(dir);
    const log_path = try std.fs.path.join(testing.allocator, &.{ dir, "crashes.log" });
    defer testing.allocator.free(log_path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--crash-log={s}", .{log_path});
    defer testing.allocator.free(flag);

    const res = try std.process.run(testing.allocator, testing.io, .{ .argv = &.{ cli_fixtures.crash_fixture, "panic-stderr-closed", flag } });
    defer testing.allocator.free(res.stdout);
    defer testing.allocator.free(res.stderr);
    try testing.expect(res.term != .exited or res.term.exited != 0);
    try testing.expectEqual(@as(usize, 0), res.stderr.len);

    const log = try readLog(log_path);
    defer testing.allocator.free(log);
    errdefer std.debug.print("\nlog:\n{s}\n", .{log});
    const entries = try entriesOf(testing.allocator, log);
    defer testing.allocator.free(entries);
    try testing.expectEqual(@as(usize, 1), entries.len);
    try expectEntry(entries[0], "panic: intentional crash fixture panic");
}

test "crash log: a crash whose stderr pipe's reader has gone (an MCP client that exited) still writes its entry" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try scratchPath(&tmp);
    defer testing.allocator.free(dir);
    const log_path = try std.fs.path.join(testing.allocator, &.{ dir, "crashes.log" });
    defer testing.allocator.free(log_path);
    const flag = try std.fmt.allocPrint(testing.allocator, "--crash-log={s}", .{log_path});
    defer testing.allocator.free(flag);

    var child = try std.process.spawn(testing.io, .{
        .argv = &.{ cli_fixtures.crash_fixture, "panic-after-stdin", flag },
        .stdin = .pipe,
        .stdout = .ignore,
        .stderr = .pipe,
    });
    // The reader goes first; then the fixture is told to crash.
    child.stderr.?.close(testing.io);
    child.stderr = null;
    child.stdin.?.close(testing.io);
    child.stdin = null;
    const term = try child.wait(testing.io);
    try testing.expect(term != .exited or term.exited != 0);

    const log = try readLog(log_path);
    defer testing.allocator.free(log);
    errdefer std.debug.print("\nlog:\n{s}\n", .{log});
    const entries = try entriesOf(testing.allocator, log);
    defer testing.allocator.free(entries);
    try testing.expectEqual(@as(usize, 1), entries.len);
    try expectEntry(entries[0], "panic: intentional crash fixture panic");
}
