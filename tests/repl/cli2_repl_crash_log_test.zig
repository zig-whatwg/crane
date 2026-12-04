//! Lane cli2 (queue 189): the browser console (tools/repl.zig) keeps the
//! crash record the CLI keeps (GitHub #113, lane cli1). The console is the
//! headless browser's own front end, so it reaches the record exactly as
//! the CLI does: the same crash handler as its panic handler and
//! fatal-signal hook, the same per-channel crashes.log set up by the same
//! code (tools/browser_cli.zig setUpCrashLog), and an entry whose header
//! names the console. A real crash of the console - with stderr kept,
//! closed, and a pipe whose reader has gone - is the lane's
//! `repl --smoke-crash` job; the handler's own subprocess tests are
//! tests/cli/crash_handler_test.zig's.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const repl = @import("repl");
const crash_handler = @import("crash_handler");
const crane_options = @import("crane_options");

test "the console takes --smoke-crash, the CLI's deliberate crash" {
    var bad: []const u8 = "";
    const options = try repl.parseOptions(&.{"--smoke-crash"}, &bad);
    try testing.expect(options.smoke_crash);
}

test "the console's panics and fatal signals go to the crash handler, whose report names the console" {
    // Its root's panic handler and std's segfault hook are the CLI's.
    try testing.expect(repl.panic == crash_handler.PanicHandler(repl.build_info));
    try testing.expect(&repl.debug.handleSegfault == &crash_handler.handleSegfault);
    // The binary is the console; the version and commit are the build's.
    try testing.expectEqualStrings("repl", repl.build_info.name);
    try testing.expectEqualStrings(crane_options.version, repl.build_info.version);
    try testing.expectEqualStrings(crane_options.git_sha, repl.build_info.git_sha);
    // So a crash-log entry's header line says which front end crashed.
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try crash_handler.writeLogHeader(&out.writer, repl.build_info, .{ .panic = "repl --smoke-crash test panic" }, 0, 7);
    const head = try std.fmt.allocPrint(testing.allocator, "1970-01-01T00:00:00Z pid=7 repl {s} ({s}) ", .{ crane_options.version, crane_options.git_sha });
    defer testing.allocator.free(head);
    try testing.expectStringStartsWith(out.written(), head);
    try testing.expectStringEndsWith(out.written(), " panic: repl --smoke-crash test panic\n");
}

test "the console's crash log is its channel's crashes.log, the file the CLI of that channel appends to" {
    const path = (try repl.crashLogPath(testing.allocator)) orelse return error.SkipZigTest;
    defer testing.allocator.free(path);
    const nightly = repl.channel == .nightly;
    switch (builtin.os.tag) {
        .macos => try testing.expectStringEndsWith(path, if (nightly) "/Library/Logs/Crane Nightly/crashes.log" else "/Library/Logs/Crane/crashes.log"),
        else => try testing.expectStringEndsWith(path, if (nightly) "/crane-nightly/crashes.log" else "/crane/crashes.log"),
    }
}
