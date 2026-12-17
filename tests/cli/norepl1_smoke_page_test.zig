//! Lane norepl1 ([ruling norepl1-1]): the release smoke's page. The browser
//! console is retired, and the merge smoke proves the binary that ships: the release
//! crane, built as published, runs `crane --dump-dom` on this page, and
//! merge_gate (tools/merge_gate.zig `smoke_url`, `isSmokeLine`) passes the
//! smoke only on exactly the line pinned here. The page's script writes 6*7
//! as the body's text, replacing the script element itself, so `42` is
//! printed only when the page loaded and its script ran - and the number is
//! nowhere in the command. This is the dump crane makes (browser_cli
//! `runDump`, the code `crane --dump-dom` runs), in the Debug build; the
//! smoke makes it in the release build.

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");
const cli = crane.browser_cli;

/// tools/merge_gate.zig's `smoke_url` and `smoke_line`, byte for byte.
const smoke_url = "data:text/html,<body><script>document.body.textContent=6*7</script>";
const smoke_line = "<html><head></head><body>42</body></html>";

test "the release smoke's page: crane --dump-dom prints exactly the one line merge_gate passes, and nothing on stderr" {
    var bad: []const u8 = "";
    const options = try cli.parse(.crane, &.{ "--dump-dom", smoke_url }, &bad);
    // A dump opens no listener: the smoke runs beside other jobs on a pool
    // Mac without a port to collide on.
    try testing.expect(options.remote_debugging_port == null);
    try testing.expect(options.mcp_port == null);
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var err: std.Io.Writer.Allocating = .init(testing.allocator);
    defer err.deinit();
    try testing.expectEqual(@as(u8, 0), try cli.runDump(testing.allocator, "crane", options, &out.writer, &err.writer));
    try testing.expectEqualStrings(smoke_line ++ "\n", out.written());
    try testing.expectEqualStrings("", err.written());
}

test "the release smoke's page: the URL before the switch dumps the same line" {
    var bad: []const u8 = "";
    const options = try cli.parse(.crane, &.{ smoke_url, "--dump-dom" }, &bad);
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var err: std.Io.Writer.Allocating = .init(testing.allocator);
    defer err.deinit();
    try testing.expectEqual(@as(u8, 0), try cli.runDump(testing.allocator, "crane", options, &out.writer, &err.writer));
    try testing.expectEqualStrings(smoke_line ++ "\n", out.written());
}
