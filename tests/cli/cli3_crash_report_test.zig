//! Lane cli3 (GitHub #129): opt-in crash reports. What may leave the
//! machine is an allowlist of a crash-log entry's fields (tools/
//! crash_report.zig); the setting is the environment, then the settings
//! file, then off; the crashed process starts a fresh reporter process and
//! never waits for it; what the reporter could not send is sent by a later
//! start. The sends here reach a loopback server of the test's own
//! (capture_server.zig) - the testing platform's host requests reach
//! nothing else.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const crane = @import("crane");
const platform = @import("platform");
const give_up = @import("give_up");
const cli_fixtures = @import("cli_fixtures");
const capture = @import("capture_server.zig");

const report = crane.browser_cli.crash_report;

/// A crash-log entry carrying what must never leave the machine: a URL and
/// a token in the panic message, a command line (a line the parser does not
/// know), absolute paths, addresses, the pid and the exact time.
const leaky_entry =
    \\2026-12-04T11:00:36Z pid=48560 crane 0.1.0 (abc1234) ReleaseSafe macos-aarch64 panic: could not load https://secret.example/?token=hunter2 --mcp-token=s3cr3t
    \\Command:    crane --mcp-token=s3cr3t https://secret.example/
    \\/Users/alice/work/crane/tools/crane.zig:745:9: 0x1040bacfb in main (crane)
    \\        @panic("could not load https://secret.example/");
    \\        ^
    \\/Users/alice/crane-toolchains/zig-0.17.1/lib/zig/std/start.zig:827:30: 0x1040bba17 in callMain (crane)
    \\    return wrapMain(root.main(.{
    \\                             ^
    \\???:?:?: 0x19029be7f in start (/usr/lib/dyld)
;

const sentry_dsn = "https://pubkey@o1.ingest.us.sentry.io/42";

fn expectAbsent(haystack: []const u8, needles: []const []const u8) !void {
    for (needles) |needle| {
        if (std.mem.indexOf(u8, haystack, needle) != null) {
            std.debug.print("'{s}' must not be sent, but is in:\n{s}\n", .{ needle, haystack });
            return error.Leaked;
        }
    }
}

fn expectPresent(haystack: []const u8, needles: []const []const u8) !void {
    for (needles) |needle| {
        if (std.mem.indexOf(u8, haystack, needle) == null) {
            std.debug.print("expected '{s}' in:\n{s}\n", .{ needle, haystack });
            return error.Missing;
        }
    }
}

test "crash report: an entry's URL, command-line token, panic message, paths, addresses, pid and exact time never leave the machine" {
    var prepared = try report.prepare(testing.allocator, leaky_entry, sentry_dsn, "nightly", "crane/0.1.0");
    defer prepared.deinit(testing.allocator);
    try expectAbsent(prepared.body, &.{ "secret.example", "hunter2", "s3cr3t", "token", "48560", "pid", "alice", "/Users", "crane-toolchains", "11:00:36", "0x1040", "0x1902", "dyld", "Command", "@panic(", "could not load" });
    try expectPresent(prepared.body, &.{
        "\"filename\":\"tools/crane.zig\"",
        "\"lineno\":745",
        "\"filename\":\"zig/std/start.zig\"",
        "\"function\":\"main\"",
        "\"function\":\"callMain\"",
        "\"timestamp\":\"2026-12-04T11:00:00Z\"",
        "\"release\":\"crane@0.1.0+abc1234\"",
        "\"environment\":\"nightly\"",
    });
    // A panic of Crane's own: the type only, no message.
    try expectAbsent(prepared.body, &.{"\"value\""});
    try testing.expectEqualStrings("https://o1.ingest.us.sentry.io/api/42/envelope/", prepared.url);
    try testing.expectEqualStrings("Sentry sentry_version=7, sentry_key=pubkey, sentry_client=crane/0.1.0", prepared.auth);
}

test "crash report: the envelope is three lines - its header, the item's, and the event with the allowlist's fields, outermost frame first" {
    var prepared = try report.prepare(testing.allocator, leaky_entry, sentry_dsn, "release", "crane/0.1.0");
    defer prepared.deinit(testing.allocator);
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, prepared.body, "\n"), '\n');
    const envelope_head = lines.next().?;
    const item_head = lines.next().?;
    const event_text = lines.next().?;
    try testing.expect(lines.next() == null);
    try testing.expect(std.mem.startsWith(u8, envelope_head, "{\"event_id\":\""));
    try testing.expect(std.mem.startsWith(u8, item_head, "{\"type\":\"event\""));

    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, event_text, .{});
    defer parsed.deinit();
    const event = parsed.value.object;
    const allowed = [_][]const u8{ "event_id", "timestamp", "platform", "level", "release", "environment", "user", "tags", "contexts", "exception" };
    var keys = event.iterator();
    while (keys.next()) |kv| {
        for (allowed) |name| {
            if (std.mem.eql(u8, kv.key_ptr.*, name)) break;
        } else {
            std.debug.print("unexpected field: {s}\n", .{kv.key_ptr.*});
            return error.UnexpectedField;
        }
    }
    const id = event.get("event_id").?.string;
    try testing.expectEqual(@as(usize, 32), id.len);
    for (id) |ch| try testing.expect(std.ascii.isHex(ch) and !std.ascii.isUpper(ch));
    try testing.expect(std.mem.indexOf(u8, envelope_head, id) != null);
    try testing.expectEqualStrings("native", event.get("platform").?.string);
    try testing.expectEqualStrings("fatal", event.get("level").?.string);
    const tags = event.get("tags").?.object;
    try testing.expectEqualStrings("release", tags.get("channel").?.string);
    try testing.expectEqualStrings("crane", tags.get("binary").?.string);
    try testing.expectEqualStrings("ReleaseSafe", tags.get("build").?.string);
    try testing.expectEqualStrings("abc1234", tags.get("commit").?.string);
    const contexts = event.get("contexts").?.object;
    try testing.expectEqualStrings("macOS", contexts.get("os").?.object.get("name").?.string);
    try testing.expectEqualStrings("aarch64", contexts.get("device").?.object.get("arch").?.string);
    const exception = event.get("exception").?.object.get("values").?.array.items[0].object;
    try testing.expectEqualStrings("panic", exception.get("type").?.string);
    try testing.expectEqualStrings("panic", exception.get("mechanism").?.object.get("type").?.string);
    try testing.expectEqual(false, exception.get("mechanism").?.object.get("handled").?.bool);
    const frames = exception.get("stacktrace").?.object.get("frames").?.array.items;
    try testing.expectEqual(@as(usize, 3), frames.len);
    // Outermost first: dyld's start, std's callMain, then the crash in main.
    try testing.expectEqualStrings("start", frames[0].object.get("function").?.string);
    try testing.expect(frames[0].object.get("filename") == null);
    try testing.expectEqual(false, frames[0].object.get("in_app").?.bool);
    try testing.expectEqualStrings("zig/std/start.zig", frames[1].object.get("filename").?.string);
    try testing.expectEqual(false, frames[1].object.get("in_app").?.bool);
    try testing.expectEqualStrings("main", frames[2].object.get("function").?.string);
    try testing.expectEqualStrings("tools/crane.zig", frames[2].object.get("filename").?.string);
    try testing.expectEqual(@as(i64, 745), frames[2].object.get("lineno").?.integer);
    try testing.expectEqual(@as(i64, 9), frames[2].object.get("colno").?.integer);
    try testing.expectEqual(true, frames[2].object.get("in_app").?.bool);
}

test "crash report: the event names no location - its user is an empty geo, so Sentry looks none up from the sender's address" {
    // Sentry's Relay fills user.geo from the connection's address whenever
    // the event has none (relay-event-normalization normalize_user_geoinfo,
    // given the raw client IP whatever the IP settings say), and stops only
    // for a geo the event already has. NATIVE-3 (2026-12-08) carried
    // country and city that way. An empty geo is stored as nothing.
    var prepared = try report.prepare(testing.allocator, leaky_entry, sentry_dsn, "release", "crane/0.1.0");
    defer prepared.deinit(testing.allocator);
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, prepared.body, "\n"), '\n');
    _ = lines.next().?;
    _ = lines.next().?;
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, lines.next().?, .{});
    defer parsed.deinit();
    const user = (parsed.value.object.get("user") orelse return error.NoUser).object;
    try testing.expectEqual(@as(usize, 1), user.count());
    const geo = (user.get("geo") orelse return error.NoGeo).object;
    try testing.expectEqual(@as(usize, 0), geo.count());
    // Nor an address, nor the "{{auto}}" that asks Sentry to take the sender's.
    try expectAbsent(prepared.body, &.{ "ip_address", "{{auto}}", "\"id\"", "username", "email" });
}

test "crash report: Zig's safety checks keep their message - fixed ones whole, formatted ones without their values; any other panic sends none" {
    var buffer: [256]u8 = undefined;
    for (report.safety_messages) |message| {
        try testing.expectEqualStrings(message, report.safetyMessage(&buffer, message).?);
    }
    const cases = [_]struct { []const u8, ?[]const u8 }{
        .{ "index out of bounds: index 5, len 3", "index out of bounds" },
        .{ "start index 9 is larger than end index 2", "start index is larger than end index" },
        .{ "sentinel mismatch: expected 0, found 255", "sentinel mismatch" },
        .{ "slice length '7' does not divide exactly into destination elements", "slice length does not divide exactly into destination elements" },
        .{ "attempt to unwrap error: OutOfMemory", "attempt to unwrap error: OutOfMemory" },
        .{ "attempt to unwrap error: https://secret.example/", "attempt to unwrap error" },
        .{ "unexpected error code, found error.FileNotFound", "unexpected error code, found error.FileNotFound" },
        .{ "access of union field 'text' while field 'number' is active", "access of union field 'text' while field 'number' is active" },
        .{ "access of union field 'a b' while field 'c' is active", "access of inactive union field" },
        // Crane's own panics, and lookalikes: no message.
        .{ "integer overflow in https://secret.example/", null },
        .{ "index out of bounds: https://secret.example/", null },
        .{ "could not load https://secret.example/", null },
        .{ "OOM", null },
        .{ "", null },
    };
    for (cases) |case| {
        const got = report.safetyMessage(&buffer, case[0]);
        if (case[1]) |want| {
            try testing.expectEqualStrings(want, got orelse return error.MessageDropped);
        } else {
            try testing.expectEqual(@as(?[]const u8, null), got);
        }
    }
    // The event carries a safety check's message as its value.
    var prepared = try report.prepare(testing.allocator,
        \\2026-12-04T11:00:36Z pid=1 crane 0.1.0 (abc1234) ReleaseSafe linux-x86_64 panic: index out of bounds: index 5, len 3
        \\/home/u/crane/src/dom/node.zig:10:5: 0x1 in remove (crane)
    , sentry_dsn, "release", "crane/0.1.0");
    defer prepared.deinit(testing.allocator);
    try expectPresent(prepared.body, &.{ "\"value\":\"index out of bounds\"", "\"filename\":\"src/dom/node.zig\"", "\"name\":\"Linux\"", "\"arch\":\"x86_64\"" });
    try expectAbsent(prepared.body, &.{ "index 5", "len 3", "/home/u" });
}

test "crash report: a fatal signal sends its name and its number on that OS, never the faulting address" {
    const cases = [_]struct { []const u8, []const u8, i64 }{
        .{ "linux-x86_64 signal: SIGSEGV (Segmentation fault) at 0x10", "SIGSEGV", 11 },
        .{ "macos-aarch64 signal: SIGSEGV (Segmentation fault) at 0xdeadbeef", "SIGSEGV", 11 },
        .{ "linux-x86_64 signal: SIGBUS (Bus error) at 0x20", "SIGBUS", 7 },
        .{ "macos-aarch64 signal: SIGBUS (Bus error) at 0x20", "SIGBUS", 10 },
        .{ "linux-aarch64 signal: SIGABRT (Aborted)", "SIGABRT", 6 },
        .{ "macos-aarch64 signal: SIGTRAP (Trace/breakpoint trap) at 0x1000", "SIGTRAP", 5 },
    };
    for (cases) |case| {
        const entry = try std.fmt.allocPrint(testing.allocator, "2026-12-04T11:00:36Z pid=1 crane 0.1.0 (abc1234) ReleaseSafe {s}\n", .{case[0]});
        defer testing.allocator.free(entry);
        var prepared = try report.prepare(testing.allocator, entry, sentry_dsn, "release", "crane/0.1.0");
        defer prepared.deinit(testing.allocator);
        const event_text = prepared.body[std.mem.indexOf(u8, prepared.body, "\n{\"event_id\"").? + 1 ..];
        const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, std.mem.trimEnd(u8, event_text, "\n"), .{});
        defer parsed.deinit();
        const exception = parsed.value.object.get("exception").?.object.get("values").?.array.items[0].object;
        try testing.expectEqualStrings(case[1], exception.get("type").?.string);
        const signal = exception.get("mechanism").?.object.get("meta").?.object.get("signal").?.object;
        try testing.expectEqual(case[2], signal.get("number").?.integer);
        try expectAbsent(prepared.body, &.{ "0x10", "0xdeadbeef", "0x20", "0x1000", "fault" });
    }
}

test "crash report: source paths are cut to the repository's; anything else sends no path" {
    const cases = [_]struct { []const u8, ?[]const u8 }{
        .{ "/Users/a/crane/tools/crane.zig", "tools/crane.zig" },
        .{ "/home/a/src/crane/src/dom/node.zig", "src/dom/node.zig" },
        .{ "/home/a/tools/crane/tests/cli/x_test.zig", "tests/cli/x_test.zig" },
        .{ "/tmp/crane-release-1/capi/crane/api.zig", "capi/crane/api.zig" },
        .{ "/Users/a/crane-toolchains/zig-0.17.1/lib/zig/std/start.zig", "zig/std/start.zig" },
        .{ "/home/a/src/zig/lib/zig/std/debug.zig", "zig/std/debug.zig" },
        .{ "src/heap/heap.cc", "src/heap/heap.cc" },
        .{ "/usr/lib/dyld", null },
        .{ "/Users/a/Desktop/notes.zig", null },
        .{ "???", null },
    };
    for (cases) |case| {
        const got = report.relativeSourcePath(case[0]);
        if (case[1]) |want| {
            try testing.expectEqualStrings(want, got orelse return error.PathDropped);
        } else {
            try testing.expectEqual(@as(?[]const u8, null), got);
        }
    }
}

test "crash report: the environment variable, then the settings file, then off; a build without a DSN never sends" {
    const on = report.Setting.on;
    const off = report.Setting.off;
    const unset = report.Setting.unset;
    try testing.expectEqual(report.Decision.off_by_default, report.decide(sentry_dsn, unset, unset));
    try testing.expectEqual(report.Decision.on, report.decide(sentry_dsn, unset, on));
    try testing.expectEqual(report.Decision.off_by_settings, report.decide(sentry_dsn, unset, off));
    try testing.expectEqual(report.Decision.off_by_environment, report.decide(sentry_dsn, off, on));
    try testing.expectEqual(report.Decision.on, report.decide(sentry_dsn, on, off));
    try testing.expectEqual(report.Decision.no_dsn, report.decide("", on, on));
    try testing.expectEqual(report.Decision.no_dsn, report.decide("", unset, on));

    for ([_][]const u8{ "0", "off", "OFF", "false", "no", " 0\n" }) |word| try testing.expectEqual(off, report.parseSetting(word));
    for ([_][]const u8{ "1", "on", "true", "Yes" }) |word| try testing.expectEqual(on, report.parseSetting(word));
    for ([_][]const u8{ "", "2", "maybe" }) |word| try testing.expectEqual(unset, report.parseSetting(word));
    try testing.expectEqual(unset, report.parseSettingOrUnset(null));

    try testing.expectEqual(unset, report.settingOfFile(""));
    try testing.expectEqual(on, report.settingOfFile("crash-reports=on\n"));
    try testing.expectEqual(off, report.settingOfFile("crash-reports=on\ncrash-reports = off\n"));
    try testing.expectEqual(unset, report.settingOfFile("# crash-reports=on\nother=1\n"));

    const written = try report.withSetting(testing.allocator, "# mine\nother=1\ncrash-reports=off\n", true);
    defer testing.allocator.free(written);
    try testing.expectEqualStrings("# mine\nother=1\ncrash-reports=on\n", written);
}

test "crash report: the test DSN variable replaces a loopback DSN only - a published build's DSN is never redirected" {
    const local = "http://k@127.0.0.1:9/7";
    const other = "http://k@127.0.0.1:4242/7";
    try testing.expectEqualStrings(other, report.effectiveDsn(local, other));
    try testing.expectEqualStrings(other, report.effectiveDsn("http://k@localhost/7", other));
    try testing.expectEqualStrings(other, report.effectiveDsn("http://k@[::1]:9/7", other));
    try testing.expectEqualStrings(local, report.effectiveDsn(local, null));
    try testing.expectEqualStrings(local, report.effectiveDsn(local, "not a dsn"));
    try testing.expectEqualStrings(sentry_dsn, report.effectiveDsn(sentry_dsn, other));
    try testing.expectEqualStrings("https://k@127.0.0.1.example/7", report.effectiveDsn("https://k@127.0.0.1.example/7", other));
    try testing.expectEqualStrings("", report.effectiveDsn("", other));

    const dsn = report.Dsn.parse("https://abc@sentry.example:8443/sub/99").?;
    try testing.expectEqualStrings("abc", dsn.public_key);
    try testing.expectEqualStrings("sentry.example:8443", dsn.host);
    try testing.expectEqualStrings("99", dsn.project);
    const url = try dsn.envelopeUrl(testing.allocator);
    defer testing.allocator.free(url);
    try testing.expectEqualStrings("https://sentry.example:8443/sub/api/99/envelope/", url);
    for ([_][]const u8{ "", "https://sentry.example/1", "ftp://k@h/1", "https://k@h/", "https://k@h/x1", "https://k:secret@h/1" }) |bad| {
        try testing.expect(report.Dsn.parse(bad) == null);
    }
}

test "platform.hostRequestBlocking: the status comes back; headers and body arrive; a stall times out; a closed port and a non-loopback host are refused" {
    const server = try capture.Server.start(testing.allocator, .{ .mode = .ok });
    defer server.deinit();
    const url = try server.url(testing.allocator);
    defer testing.allocator.free(url);
    const headers = [_]platform.Header{.{ .name = .from("X-Sentry-Auth"), .value = .from("Sentry sentry_key=k") }};
    try testing.expectEqual(@as(u16, 200), try platform.hostRequestBlocking(testing.allocator, &.{ .method = "POST", .url = url, .headers = &headers, .body = "{\"a\":1}" }));
    try testing.expect(server.waitReceived(1));
    const got = server.request(0);
    try testing.expect(std.mem.startsWith(u8, got.head, "POST /api/7/envelope/ HTTP/1.1\r\n"));
    try expectPresent(got.head, &.{"X-Sentry-Auth: Sentry sentry_key=k"});
    try testing.expectEqualStrings("{\"a\":1}", got.body);

    server.setMode(.server_error);
    try testing.expectEqual(@as(u16, 500), try platform.hostRequestBlocking(testing.allocator, &.{ .method = "POST", .url = url, .body = "x" }));

    // A server that never answers: the request's own total timeout ends it
    // (curl's CURLOPT_TIMEOUT_MS), never before it - a lower bound, which
    // load cannot break. A timeout not applied would stall the test to the
    // launcher's limit (lane count1: no upper bound on time).
    server.setMode(.stall);
    const stalled: give_up.Elapsed = .start();
    try testing.expectError(error.TimedOut, platform.hostRequestBlocking(testing.allocator, &.{ .method = "POST", .url = url, .body = "x", .total_timeout_ms = 300 }));
    try stalled.expectAtLeast(300, "the request's total timeout");

    const closed = try std.fmt.allocPrint(testing.allocator, "http://127.0.0.1:{d}/", .{try capture.closedPort()});
    defer testing.allocator.free(closed);
    try testing.expectError(error.ConnectFailed, platform.hostRequestBlocking(testing.allocator, &.{ .url = closed, .connect_timeout_ms = 2000 }));
    // The testing platform reaches loopback servers only.
    try testing.expectError(error.ConnectFailed, platform.hostRequestBlocking(testing.allocator, &.{ .url = "https://o1.ingest.us.sentry.io/api/1/envelope/" }));
}

/// A crash log directory with entries and pending keys, for sendPending.
const LogDir = struct {
    tmp: testing.TmpDir,
    /// realPathFileAlloc's: freed as the sentinel slice it is.
    path: [:0]u8,

    fn init(log: []const u8, pending: []const u8) !LogDir {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        try tmp.dir.writeFile(testing.io, .{ .sub_path = "crashes.log", .data = log });
        try tmp.dir.writeFile(testing.io, .{ .sub_path = report.pending_file_name, .data = pending });
        const path = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
        return .{ .tmp = tmp, .path = path };
    }

    fn read(self: *LogDir, name: []const u8) ![]u8 {
        return self.tmp.dir.readFileAlloc(testing.io, name, testing.allocator, .limited(1 << 20)) catch |err| switch (err) {
            error.FileNotFound => try testing.allocator.dupe(u8, ""),
            else => return err,
        };
    }

    fn deinit(self: *LogDir) void {
        testing.allocator.free(self.path);
        self.tmp.cleanup();
    }
};

const two_entries =
    \\2026-12-04T10:00:00Z pid=11 crane 0.1.0 (abc1234) ReleaseSafe linux-x86_64 panic: integer overflow
    \\/w/crane/src/a.zig:1:1: 0x1 in f (crane)
    \\
    \\2026-12-04T10:05:00Z pid=12 crane 0.1.0 (abc1234) ReleaseSafe linux-x86_64 signal: SIGSEGV (Segmentation fault) at 0x8
    \\/w/crane/src/b.zig:2:2: 0x2 in g (crane)
    \\
    \\
;
const two_keys = "2026-12-04T10:00:00Z pid=11\n2026-12-04T10:05:00Z pid=12\n2026-12-04T09:00:00Z pid=10\n";

test "crash report: pending entries are sent once and recorded; one the log no longer holds is recorded without a send" {
    const server = try capture.Server.start(testing.allocator, .{ .mode = .ok });
    defer server.deinit();
    const dsn = try server.dsn(testing.allocator);
    defer testing.allocator.free(dsn);
    var dir = try LogDir.init(two_entries, two_keys);
    defer dir.deinit();
    const ctx: report.Context = .{ .log_dir = dir.path, .dsn = dsn, .channel = "release", .client = "crane/0.1.0" };

    const first = try report.sendPending(testing.allocator, ctx);
    try testing.expectEqual(@as(usize, 2), first.sent);
    try testing.expectEqual(@as(usize, 0), first.failed);
    try testing.expectEqual(@as(usize, 1), first.missing);
    try testing.expect(server.waitReceived(2));
    try expectPresent(server.request(0).body, &.{ "\"value\":\"integer overflow\"", "\"filename\":\"src/a.zig\"" });
    try expectPresent(server.request(1).body, &.{ "\"type\":\"SIGSEGV\"", "\"filename\":\"src/b.zig\"" });
    try expectPresent(server.request(0).head, &.{ "X-Sentry-Auth: Sentry sentry_version=7, sentry_key=testkey, sentry_client=crane/0.1.0", "Content-Type: application/x-sentry-envelope" });
    const sent = try dir.read(report.sent_file_name);
    defer testing.allocator.free(sent);
    // Each sent key with its event's id; the missing one with none.
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, sent, "\n"), '\n');
    for ([_][]const u8{ "2026-12-04T10:00:00Z pid=11 event=", "2026-12-04T10:05:00Z pid=12 event=" }) |head| {
        const line = lines.next().?;
        try testing.expect(std.mem.startsWith(u8, line, head));
        const id = line[head.len..];
        try testing.expectEqual(@as(usize, 32), id.len);
        try testing.expect(std.mem.indexOf(u8, server.request(0).body, id) != null or std.mem.indexOf(u8, server.request(1).body, id) != null);
    }
    try testing.expectEqualStrings("2026-12-04T09:00:00Z pid=10", lines.next().?);
    try testing.expect(lines.next() == null);

    // Sent once: nothing is left.
    const second = try report.sendPending(testing.allocator, ctx);
    try testing.expectEqual(@as(usize, 0), second.sent + second.failed + second.missing);
    try testing.expectEqual(@as(u32, 2), server.received.load(.acquire));
    try testing.expect(!report.hasUnsent(testing.allocator, dir.path));
}

test "crash report: a refusal, a server error and a timeout leave the entry pending; the next send delivers it" {
    const server = try capture.Server.start(testing.allocator, .{ .mode = .server_error });
    defer server.deinit();
    const dsn = try server.dsn(testing.allocator);
    defer testing.allocator.free(dsn);
    var dir = try LogDir.init(two_entries, "2026-12-04T10:00:00Z pid=11\n");
    defer dir.deinit();
    var ctx: report.Context = .{ .log_dir = dir.path, .dsn = dsn, .channel = "release", .client = "crane/0.1.0", .total_timeout_ms = 400 };

    // A server error.
    try testing.expectEqual(@as(usize, 1), (try report.sendPending(testing.allocator, ctx)).failed);
    try testing.expect(report.hasUnsent(testing.allocator, dir.path));
    // A server that never answers.
    server.setMode(.stall);
    try testing.expectEqual(@as(usize, 1), (try report.sendPending(testing.allocator, ctx)).failed);
    try testing.expect(report.hasUnsent(testing.allocator, dir.path));
    // A refused connection.
    const closed_dsn = try std.fmt.allocPrint(testing.allocator, "http://testkey@127.0.0.1:{d}/7", .{try capture.closedPort()});
    defer testing.allocator.free(closed_dsn);
    ctx.dsn = closed_dsn;
    try testing.expectEqual(@as(usize, 1), (try report.sendPending(testing.allocator, ctx)).failed);
    try testing.expect(report.hasUnsent(testing.allocator, dir.path));
    // Then it is taken.
    server.setMode(.ok);
    ctx.dsn = dsn;
    try testing.expectEqual(@as(usize, 1), (try report.sendPending(testing.allocator, ctx)).sent);
    try testing.expect(!report.hasUnsent(testing.allocator, dir.path));
}

// ============================================================================
// The crash itself: a fixture that crashes with the reporter armed
// ============================================================================

/// HOME, the XDG directories and TMPDIR of a fixture run, all in a fresh
/// temporary directory.
const Machine = struct {
    tmp: testing.TmpDir,
    /// realPathFileAlloc's: freed as the sentinel slice it is.
    root: [:0]u8,
    home: []u8,
    state: []u8,
    config: []u8,
    log_dir: []u8,

    fn init() !Machine {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        for ([_][]const u8{ "home", "state", "config", "t" }) |d| try tmp.dir.createDirPath(testing.io, d);
        const root = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
        const home = try std.fs.path.join(testing.allocator, &.{ root, "home" });
        const state = try std.fs.path.join(testing.allocator, &.{ root, "state" });
        const config = try std.fs.path.join(testing.allocator, &.{ root, "config" });
        const log_dir = (try platform.adapter.logDirectoryFor(testing.allocator, report.settings_directory, builtin.os.tag, home, state)).?;
        return .{ .tmp = tmp, .root = root, .home = home, .state = state, .config = config, .log_dir = log_dir };
    }

    fn deinit(m: *Machine) void {
        testing.allocator.free(m.root);
        for ([_][]u8{ m.home, m.state, m.config, m.log_dir }) |p| testing.allocator.free(p);
        m.tmp.cleanup();
    }

    /// Run the fixture in `mode` with `extra` environment variables.
    fn run(m: *Machine, mode: []const u8, extra: []const [2][]const u8) !std.process.RunResult {
        var env: std.process.Environ.Map = .init(testing.allocator);
        defer env.deinit();
        try env.put("HOME", m.home);
        try env.put("XDG_STATE_HOME", m.state);
        try env.put("XDG_CONFIG_HOME", m.config);
        const tmpdir = try std.fs.path.join(testing.allocator, &.{ m.root, "t" });
        defer testing.allocator.free(tmpdir);
        try env.put("TMPDIR", tmpdir);
        // A variable outside the reporter's allowlist, which it must not get.
        try env.put("CRANE_TEST_SECRET", "hunter2");
        for (extra) |kv| try env.put(kv[0], kv[1]);
        return std.process.run(testing.allocator, testing.io, .{ .argv = &.{ cli_fixtures.report_fixture, mode }, .environ_map = &env });
    }

    fn exists(m: *Machine, name: []const u8) bool {
        const path = std.fs.path.join(testing.allocator, &.{ m.log_dir, name }) catch return false;
        defer testing.allocator.free(path);
        std.Io.Dir.cwd().access(testing.io, path, .{}) catch return false;
        return true;
    }

    fn read(m: *Machine, name: []const u8) ![]u8 {
        const path = try std.fs.path.join(testing.allocator, &.{ m.log_dir, name });
        defer testing.allocator.free(path);
        return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(1 << 20)) catch |err| switch (err) {
            error.FileNotFound => try testing.allocator.dupe(u8, ""),
            else => return err,
        };
    }

    /// Wait until `name` exists in the log directory.
    fn waitFor(m: *Machine, name: []const u8) bool {
        const deadline: give_up.Deadline = .default();
        while (!m.exists(name)) {
            if (deadline.expired()) return false;
            platform.sleepThread(20 * std.time.ns_per_ms);
        }
        return true;
    }

    /// Print what a failed fixture test needs: the run's output, the server's
    /// count, and the log directory's files.
    fn dump(m: *Machine, r: ?std.process.RunResult, server: *capture.Server) void {
        if (r) |result| std.debug.print("\nfixture term: {any}\nstdout:\n{s}\nstderr:\n{s}\n", .{ result.term, result.stdout, result.stderr });
        const received = server.received.load(.acquire);
        std.debug.print("server: received {d}, answered {d} ({d} whole)\n", .{ received, server.answered.load(.acquire), server.answered_whole.load(.acquire) });
        for (0..received) |i| std.debug.print("request {d} head:\n{s}\n", .{ i, server.request(i).head });
        for ([_][]const u8{ "crashes.log", report.pending_file_name, report.sent_file_name, "reporter-ran", "reporter-done" }) |name| {
            const bytes = m.read(name) catch continue;
            defer testing.allocator.free(bytes);
            std.debug.print("{s} ({d} bytes):\n{s}\n", .{ name, bytes.len, bytes });
        }
    }

    /// Wait until the sent record names a key.
    fn waitSent(m: *Machine) !bool {
        const deadline: give_up.Deadline = .default();
        while (!deadline.expired()) {
            if (try m.sentNow()) return true;
            platform.sleepThread(20 * std.time.ns_per_ms);
        }
        return false;
    }

    /// Whether the sent record names a key now.
    fn sentNow(m: *Machine) !bool {
        const sent = try m.read(report.sent_file_name);
        defer testing.allocator.free(sent);
        return std.mem.indexOf(u8, sent, " pid=") != null;
    }

    /// Whether `name` exists in the log directory now or within `looks`
    /// looks 20 ms apart: an ABSENCE window, counted - a stalled host only
    /// sees less of it, it never fails a run that made nothing.
    fn appearsWithin(m: *Machine, name: []const u8, looks: u32) bool {
        for (0..looks) |_| {
            if (m.exists(name)) return true;
            platform.sleepThread(20 * std.time.ns_per_ms);
        }
        return m.exists(name);
    }
};

fn freeRun(r: std.process.RunResult) void {
    testing.allocator.free(r.stdout);
    testing.allocator.free(r.stderr);
}

fn crashed(r: std.process.RunResult) bool {
    return switch (r.term) {
        .exited => |code| code != 0,
        else => true,
    };
}

test "crash report: a crash with the setting on starts the reporter, whose event reaches the server; the crashed process exits without waiting for it, and its stdout stays empty" {
    // Held until the test releases it, after the crashed run has returned.
    const server = try capture.Server.start(testing.allocator, .{ .mode = .hold });
    defer server.deinit();
    const dsn = try server.dsn(testing.allocator);
    defer testing.allocator.free(dsn);
    var m = try Machine.init();
    defer m.deinit();

    const r = try m.run("panic", &.{ .{ report.environment_variable, "1" }, .{ report.test_dsn_variable, dsn } });
    defer freeRun(r);
    errdefer m.dump(r, server);
    try testing.expect(crashed(r));
    // Nothing of the reporter's on the crashed process's stdout (an MCP
    // client's), and the run ended - every pipe closed - while the server
    // still held its answer: the crash did not wait for the send.
    try testing.expectEqualStrings("", r.stdout);
    try testing.expectEqual(@as(u32, 0), server.answered.load(.acquire));
    server.release();
    try testing.expect(server.waitReceived(1));
    const event = server.request(0).body;
    // Chrome's model (queue 268a): the fixture's own module and its frames
    // as offsets inside it, symbolized by the server - no file or function.
    try expectPresent(event, &.{ "\"binary\":\"cli_report_fixture\"", "\"release\":\"cli_report_fixture@0.1.0-test+deadbeef0\"", "\"type\":\"panic\"", "\"debug_meta\"", "\"addr_mode\":\"rel:0\"", "\"in_app\":true" });
    try expectAbsent(event, &.{ "secret.example", "hunter2", "could not load", m.root, "\"filename\"", "\"function\"", "report_fixture.zig" });
    try testing.expect(try m.waitSent());
    // The entry stays in the log as it always was.
    const log = try m.read("crashes.log");
    defer testing.allocator.free(log);
    try expectPresent(log, &.{"could not load https://secret.example/"});
}

test "crash report: with the setting off a crash starts no reporter and sends nothing; the entry is still logged" {
    const server = try capture.Server.start(testing.allocator, .{ .mode = .ok });
    defer server.deinit();
    const dsn = try server.dsn(testing.allocator);
    defer testing.allocator.free(dsn);
    var m = try Machine.init();
    defer m.deinit();

    for ([_][]const u8{ "0", "" }) |value| {
        const r = if (value.len == 0)
            try m.run("panic", &.{.{ report.test_dsn_variable, dsn }})
        else
            try m.run("panic", &.{ .{ report.environment_variable, value }, .{ report.test_dsn_variable, dsn } });
        defer freeRun(r);
        try testing.expect(crashed(r));
    }
    try testing.expect(!m.appearsWithin("reporter-ran", 100));
    try testing.expect(!m.exists(report.pending_file_name));
    try testing.expectEqual(@as(u32, 0), server.received.load(.acquire));
    const log = try m.read("crashes.log");
    defer testing.allocator.free(log);
    try testing.expectEqual(@as(usize, 2), std.mem.count(u8, log, " pid="));
}

test "crash report: the reporter starts even when a fork handler would block (as malloc's does while another thread holds its lock)" {
    const server = try capture.Server.start(testing.allocator, .{ .mode = .ok });
    defer server.deinit();
    const dsn = try server.dsn(testing.allocator);
    defer testing.allocator.free(dsn);
    var m = try Machine.init();
    defer m.deinit();

    // fork() would run the blocking handler and never return: the crash
    // would hang here. The reporter's start runs no fork handler.
    const r = try m.run("panic-atfork-blocked", &.{ .{ report.environment_variable, "1" }, .{ report.test_dsn_variable, dsn } });
    defer freeRun(r);
    errdefer m.dump(r, server);
    try testing.expect(crashed(r));
    try testing.expect(server.waitReceived(1));
    try testing.expect(try m.waitSent());
}

test "crash report: macOS - with every malloc zone locked (as fork() locks them), the crash is still logged and the reporter still starts" {
    if (comptime !builtin.os.tag.isDarwin()) return error.SkipZigTest;
    const server = try capture.Server.start(testing.allocator, .{ .mode = .ok });
    defer server.deinit();
    const dsn = try server.dsn(testing.allocator);
    defer testing.allocator.free(dsn);
    var m = try Machine.init();
    defer m.deinit();

    // A crash path that allocated would wait on the locked zone for ever.
    const r = try m.run("panic-malloc-locked", &.{ .{ report.environment_variable, "1" }, .{ report.test_dsn_variable, dsn } });
    defer freeRun(r);
    errdefer m.dump(r, server);
    try testing.expect(crashed(r));
    try testing.expect(server.waitReceived(1));
    try testing.expect(try m.waitSent());
}

test "crash report: a send that failed at the crash is made by the next start" {
    const server = try capture.Server.start(testing.allocator, .{ .mode = .server_error });
    defer server.deinit();
    const dsn = try server.dsn(testing.allocator);
    defer testing.allocator.free(dsn);
    var m = try Machine.init();
    defer m.deinit();
    const env = [_][2][]const u8{ .{ report.environment_variable, "1" }, .{ report.test_dsn_variable, dsn } };

    const crash = try m.run("panic", &env);
    defer freeRun(crash);
    errdefer m.dump(crash, server);
    try testing.expect(crashed(crash));
    try testing.expect(server.waitReceived(1));
    // Refused: still pending, once the reporter has ended (it writes
    // reporter-done last, after its sends and its sent record).
    try testing.expect(m.waitFor("reporter-done"));
    try testing.expect(!try m.sentNow());

    server.setMode(.ok);
    const start = try m.run("start", &env);
    defer freeRun(start);
    try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, start.term);
    try testing.expect(server.waitReceived(2));
    try testing.expect(try m.waitSent());
}

// ============================================================================
// Chrome's crash model (queue 268a, 270; [ruling infra1-6], -7, -8)
// ============================================================================

/// An entry of a build that records its modules: one ELF and one Mach-O
/// image (a parser's case, not a real process), the frames as module
/// offsets, then the symbolized trace as before - which must not leave.
const module_entry =
    \\2026-12-08T07:00:36Z pid=4242 crane-nightly 2026-12-08 (abc1234) ReleaseSafe linux-x86_64 signal: SIGSEGV (Segmentation fault) at 0x10
    \\Context: entry=mcp thread=browser uptime=lt1h tabs=5-9
    \\Images:
    \\  0 elf x86_64 0102030405060708090a0b0c0d0e0f1011121314 0x5f5e100 crane
    \\  1 macho x86_64 4c4c44c2555531441a2e1234567890ab 0x2000 system
    \\Frames:
    \\  0 0x1a2b3c
    \\  1 0x44
    \\  - ?
    \\  0 0x2b3c4d
    \\/home/alice/crane/src/dom/node.zig:10:5: 0x41a2b3c in remove (crane-nightly)
    \\    node.remove();
    \\???:?:?: 0x7f0000000044 in ??? (libc.so.6)
;

/// The event of an envelope `prepare` made, parsed.
fn eventOf(prepared: report.Prepared) !std.json.Parsed(std.json.Value) {
    const at = std.mem.indexOf(u8, prepared.body, "\n{\"event_id\"").? + 1;
    return std.json.parseFromSlice(std.json.Value, testing.allocator, std.mem.trimEnd(u8, prepared.body[at..], "\n"), .{});
}

test "crash report (268a): an entry with Images and Frames sends debug_meta for each module and module-relative frames - no function, file or address" {
    var prepared = try report.prepare(testing.allocator, module_entry, sentry_dsn, "nightly", "crane-nightly/2026-12-08");
    defer prepared.deinit(testing.allocator);
    try expectAbsent(prepared.body, &.{ "alice", "/home", "node.zig", "remove", "\"function\"", "\"filename\"", "\"lineno\"", "0x41a2b3c", "0x7f0000000044", "libc.so", "4242" });
    const parsed = try eventOf(prepared);
    defer parsed.deinit();
    const event = parsed.value.object;

    const images = event.get("debug_meta").?.object.get("images").?.array.items;
    try testing.expectEqual(@as(usize, 2), images.len);
    const elf = images[0].object;
    try testing.expectEqualStrings("elf", elf.get("type").?.string);
    // An ELF build ID's first 16 bytes as a little-endian GUID; the whole ID
    // is its code_id (Sentry's and Breakpad's rule).
    try testing.expectEqualStrings("04030201-0605-0807-090a-0b0c0d0e0f10", elf.get("debug_id").?.string);
    try testing.expectEqualStrings("0102030405060708090a0b0c0d0e0f1011121314", elf.get("code_id").?.string);
    try testing.expectEqualStrings("0x0", elf.get("image_addr").?.string);
    try testing.expectEqual(@as(i64, 0x5f5e100), elf.get("image_size").?.integer);
    try testing.expectEqualStrings("x86_64", elf.get("arch").?.string);
    const macho = images[1].object;
    try testing.expectEqualStrings("macho", macho.get("type").?.string);
    // A Mach-O UUID is the debug ID as it is.
    try testing.expectEqualStrings("4c4c44c2-5555-3144-1a2e-1234567890ab", macho.get("debug_id").?.string);
    try testing.expectEqualStrings("0x0", macho.get("image_addr").?.string);
    try testing.expectEqual(@as(i64, 0x2000), macho.get("image_size").?.integer);

    const exception = event.get("exception").?.object.get("values").?.array.items[0].object;
    try testing.expectEqualStrings("SIGSEGV", exception.get("type").?.string);
    const stacktrace = exception.get("stacktrace").?.object;
    // The addresses are the ones the crash's own trace symbolized (a
    // return address less one): Sentry adjusts none.
    try testing.expectEqualStrings("none", stacktrace.get("instruction_addr_adjustment").?.string);
    const frames = stacktrace.get("frames").?.array.items;
    // Outermost first; the frame in no module is not sent.
    try testing.expectEqual(@as(usize, 3), frames.len);
    const want = [_]struct { []const u8, []const u8, bool }{ .{ "0x2b3c4d", "rel:0", true }, .{ "0x44", "rel:1", false }, .{ "0x1a2b3c", "rel:0", true } };
    for (frames, want) |frame, w| {
        try testing.expectEqualStrings(w[0], frame.object.get("instruction_addr").?.string);
        try testing.expectEqualStrings(w[1], frame.object.get("addr_mode").?.string);
        try testing.expectEqual(w[2], frame.object.get("in_app").?.bool);
    }
    // The Context line's fields are tags.
    const tags = event.get("tags").?.object;
    try testing.expectEqualStrings("mcp", tags.get("entry").?.string);
    try testing.expectEqualStrings("browser", tags.get("thread").?.string);
    try testing.expectEqualStrings("lt1h", tags.get("uptime").?.string);
    try testing.expectEqualStrings("5-9", tags.get("tabs").?.string);
}

test "crash report (270): a Context key or value outside the allowlist is never sent" {
    var prepared = try report.prepare(testing.allocator,
        \\2026-12-08T07:00:36Z pid=1 crane 0.1.0 (abc1234) ReleaseSafe linux-x86_64 signal: SIGABRT (Aborted)
        \\Context: entry=evil thread=alice-secret uptime=lt1h tabs=5-9 secret=hunter2
        \\Images:
        \\  0 elf x86_64 0102030405060708090a0b0c0d0e0f1011121314 0x1000 crane
        \\Frames:
        \\  0 0x10
    , sentry_dsn, "release", "crane/0.1.0");
    defer prepared.deinit(testing.allocator);
    try expectAbsent(prepared.body, &.{ "evil", "alice", "secret", "hunter2", "\"entry\"", "\"thread\"" });
    try expectPresent(prepared.body, &.{ "\"uptime\":\"lt1h\"", "\"tabs\":\"5-9\"" });
}

test "crash report (268a): `crane crash-reports show` prints the new body for a new entry" {
    // `show` prints what `prepare` makes (browser_cli.crashReportsCommand):
    // the module-relative event, for an entry that has the sections.
    var prepared = try report.prepare(testing.allocator, module_entry, sentry_dsn, "nightly", "crane-nightly/2026-12-08");
    defer prepared.deinit(testing.allocator);
    try expectPresent(prepared.body, &.{ "\"debug_meta\"", "\"addr_mode\":\"rel:0\"" });
}

test "crash report (270): Crane's own checks send line 1 of their panic rebuilt from its parts, never anything else" {
    var buffer: [256]u8 = undefined;
    const accepted = [_][]const u8{
        "assertion failed at dom:frame_timing.zig:734:5 in queueLongAnimationFrameEntry",
        "invariant failed at css:values/units.zig:88:20 in parseUnit",
        "unexpected error OutOfMemory at html:tokens.zig:590:31 in emit",
        "assertion failed at dom2:a/b_c-d.zig:1:1 in f_1",
        "assertion failed at root:main.zig:12:3 in main",
    };
    for (accepted) |m| try testing.expectEqualStrings(m, report.safetyMessage(&buffer, m) orelse return error.Refused);
    const refused = [_][]const u8{
        "assertion failed at dom:../x.zig:1:1 in f",
        "assertion failed at dom:a/../x.zig:1:1 in f",
        "assertion failed at dom:/abs/x.zig:1:1 in f",
        "assertion failed at dom:a//x.zig:1:1 in f",
        "assertion failed at dom:x.zig:1:0 in f",
        "assertion failed at dom:x.zig:0:1 in f",
        "assertion failed at dom:x.zig:1 in f",
        "assertion failed at dom:x.txt:1:1 in f",
        "assertion failed at dom:x.zig:1:1 in test.foo",
        "assertion failed at dom:x.zig:1:1",
        "assertion failed at dom:x.zig:1:1 in f g",
        "assertion failed at my-mod:x.zig:1:1 in f",
        "assertion failed at dom:x y.zig:1:1 in f",
        "assertion failed at :x.zig:1:1 in f",
        "unexpected error error.Foo at dom:x.zig:1:1 in f",
        "unexpected error OutOfMemory https://secret.example/ at dom:x.zig:1:1 in f",
        "invariant failed at dom:x.zig:1:1 in f https://secret.example/",
        "assertion failed https://secret.example/ at dom:x.zig:1:1 in f",
    };
    for (refused) |m| {
        if (report.safetyMessage(&buffer, m)) |got| {
            std.debug.print("'{s}' must not be sent, but is: '{s}'\n", .{ m, got });
            return error.Leaked;
        }
    }
    // A two-line panic: line 1 in the header, its `what` indented under it.
    // The event sends line 1 and the site's tags; line 2 stays in the log.
    var prepared = try report.prepare(testing.allocator,
        \\2026-12-08T07:00:36Z pid=1 crane 0.1.0 (abc1234) ReleaseSafe macos-aarch64 panic: invariant failed at dom:frame_timing.zig:734:5 in queueLongAnimationFrameEntry
        \\    the entry for https://secret.example/ was 7
        \\/Users/a/crane/src/dom/frame_timing.zig:734:5: 0x1 in queueLongAnimationFrameEntry (crane)
    , sentry_dsn, "release", "crane/0.1.0");
    defer prepared.deinit(testing.allocator);
    try expectAbsent(prepared.body, &.{ "secret.example", "was 7" });
    try expectPresent(prepared.body, &.{
        "\"value\":\"invariant failed at dom:frame_timing.zig:734:5 in queueLongAnimationFrameEntry\"",
        "\"check_site\":\"dom:frame_timing.zig:734:5\"",
        "\"check_fn\":\"queueLongAnimationFrameEntry\"",
    });
}

test "crash report (270): the reporter's copy of the checks' panic grammar is invariant.zig's" {
    const invariant = @import("invariant");
    try testing.expectEqual(invariant.kinds.len, report.invariant_kinds.len);
    for (invariant.kinds, report.invariant_kinds) |a, b| try testing.expectEqualStrings(a, b);
    try testing.expectEqualStrings(invariant.unexpected_prefix, report.invariant_unexpected_prefix);
    try testing.expectEqualStrings(invariant.site_separator, report.invariant_site_separator);
    try testing.expectEqualStrings(invariant.fn_separator, report.invariant_fn_separator);
}

const three_entries =
    \\2026-12-08T10:00:00Z pid=21 crane 0.1.0 (abc1234) ReleaseSafe linux-x86_64 panic: integer overflow
    \\/w/crane/src/a.zig:1:1: 0x1 in f (crane)
    \\
    \\2026-12-08T10:00:01Z pid=22 crane 0.1.0 (abc1234) ReleaseSafe linux-x86_64 panic: integer overflow
    \\/w/crane/src/b.zig:2:2: 0x2 in g (crane)
    \\
    \\2026-12-08T10:00:02Z pid=23 crane 0.1.0 (abc1234) ReleaseSafe linux-x86_64 panic: integer overflow
    \\/w/crane/src/c.zig:3:3: 0x3 in h (crane)
    \\
    \\
;
const three_keys = "2026-12-08T10:00:00Z pid=21\n2026-12-08T10:00:01Z pid=22\n2026-12-08T10:00:02Z pid=23\n";

test "crash report (270): two reporters at once send each pending entry once, and the sent record names each once" {
    // Three crashes in one second started three reporters on 2026-12-06,
    // which sent 8 events for 4 entries: each read the pending keys, sent
    // them all, and rewrote the sent record whole.
    const server = try capture.Server.start(testing.allocator, .{ .mode = .hold, .hold_ms = 1000 });
    defer server.deinit();
    const dsn = try server.dsn(testing.allocator);
    defer testing.allocator.free(dsn);
    var m = try Machine.init();
    defer m.deinit();
    try platform.makeDirectoryPath(platform.Str.from(m.log_dir));
    for ([_][2][]const u8{ .{ "crashes.log", three_entries }, .{ report.pending_file_name, three_keys } }) |f| {
        const path = try std.fs.path.join(testing.allocator, &.{ m.log_dir, f[0] });
        defer testing.allocator.free(path);
        try platform.writeFilePrivate(platform.Str.from(path), platform.Bytes.from(f[1]));
    }
    var env: std.process.Environ.Map = .init(testing.allocator);
    defer env.deinit();
    try env.put("HOME", m.home);
    try env.put("XDG_STATE_HOME", m.state);
    try env.put("XDG_CONFIG_HOME", m.config);
    try env.put(report.environment_variable, "1");
    try env.put(report.test_dsn_variable, dsn);
    var reporters: [2]std.process.Child = undefined;
    for (&reporters) |*r| r.* = try std.process.spawn(testing.io, .{ .argv = &.{ cli_fixtures.report_fixture, report.reporter_switch }, .environ_map = &env, .stdin = .ignore, .stdout = .ignore, .stderr = .ignore });
    for (&reporters) |*r| _ = try r.wait(testing.io);
    errdefer m.dump(null, server);
    try testing.expectEqual(@as(u32, 3), server.received.load(.acquire));
    const sent = try m.read(report.sent_file_name);
    defer testing.allocator.free(sent);
    var keys = std.mem.splitScalar(u8, three_keys[0 .. three_keys.len - 1], '\n');
    while (keys.next()) |key| try testing.expectEqual(@as(usize, 1), std.mem.count(u8, sent, key));
    try testing.expectEqual(@as(usize, 3), std.mem.count(u8, sent, "\n"));
}

test "crash report (270): the CLI takes --smoke-crash=merged-checks, a crash in several merged safety checks of one function" {
    var bad: []const u8 = "";
    const options = try crane.browser_cli.parse(.crane, &.{"--smoke-crash=merged-checks"}, &bad);
    try testing.expect(options.smoke_crash_merged);
    try testing.expect(!options.smoke_crash);
    try testing.expect(!(try crane.browser_cli.parse(.crane, &.{"--smoke-crash"}, &bad)).smoke_crash_merged);
}

test "crash report (268a): when Crane's own module has no build ID, nothing could symbolize its offsets: the frames are sent the old way" {
    // A build without a build ID (Zig's own ELF linker, a Debug build on
    // Linux, writes none): its module offsets name no debug file.
    var prepared = try report.prepare(testing.allocator,
        \\2026-12-08T07:00:36Z pid=1 crane 0.1.0 (abc1234) Debug linux-x86_64 panic: integer overflow
        \\Images:
        \\  0 elf x86_64 - 0x12fa380 crane
        \\  1 elf x86_64 9851d79b1f32e900a27f8d0a68e29d750303f0c6 0x220d90 system
        \\Frames:
        \\  0 0x49d16a
        \\  1 0x2a600
        \\/home/u/crane/src/dom/node.zig:10:5: 0x149d16a in remove (crane)
        \\???:?:?: 0x74d13002a600 in ??? (/usr/lib/x86_64-linux-gnu/libc.so.6)
    , sentry_dsn, "release", "crane/0.1.0");
    defer prepared.deinit(testing.allocator);
    try expectPresent(prepared.body, &.{ "\"function\":\"remove\"", "\"filename\":\"src/dom/node.zig\"", "\"in_app\":true" });
    try expectAbsent(prepared.body, &.{ "\"debug_meta\"", "\"addr_mode\"", "/home/u", "0x149d16a", "libc.so" });
}
