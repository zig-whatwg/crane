//! Lane md1 (GitHub #465): the `--html-` dump flags on Crane's one command
//! line (tools/browser_cli.zig), read the same by both front ends, and
//! `runDump` - load the URL, print the document in each format, exit - with
//! the HTML engine's dump behind it. Local pages only (data: URLs).

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");
const cli = crane.browser_cli;

test "--html-dump flags: formats in order, Chrome's --dump-dom, the selector, the cap and the Markdown options, in both front ends" {
    var bad: []const u8 = "";
    for ([_]cli.Mode{ .crane, .repl }) |mode| {
        const o = try cli.parse(mode, &.{
            "--html-dump=markdown,html",
            "--dump-dom",
            "--html-dump-selector",
            "main article",
            "--html-dump-max-bytes=5000",
            "--html-markdown-mode=fit",
            "--html-markdown-links",
            "references",
            "--html-markdown-images=alt",
            "--html-markdown-front-matter",
            "https://e.test/",
        }, &bad);
        try testing.expect(o.dumping());
        try testing.expectEqualSlices(cli.DumpFormat, &.{ .markdown, .html }, o.dumpFormats());
        try testing.expectEqualStrings("main article", o.html_dump_selector.?);
        try testing.expectEqual(@as(?usize, 5000), o.html_dump_max_bytes);
        try testing.expectEqual(.fit, o.html_markdown.mode);
        try testing.expectEqual(.references, o.html_markdown.links);
        try testing.expectEqual(.alt, o.html_markdown.images);
        try testing.expect(o.html_markdown.front_matter);
        try testing.expectEqualStrings("https://e.test/", o.url);
        // A dump prints and exits, as Chrome's --dump-dom: no listener.
        try testing.expectEqual(@as(?u16, null), o.remote_debugging_port);
        try testing.expectEqual(@as(?u16, null), o.mcp_port);
    }
    const dom = try cli.parse(.crane, &.{ "--dump-dom", "--remote-debugging-port=0" }, &bad);
    try testing.expectEqualSlices(cli.DumpFormat, &.{.html}, dom.dumpFormats());
    // A port asked for by name is kept.
    try testing.expectEqual(@as(?u16, 0), dom.remote_debugging_port);
    // The defaults: raw, inline links, images kept, no front matter.
    const plain = try cli.parse(.crane, &.{"--html-dump=markdown"}, &bad);
    try testing.expectEqual(.raw, plain.html_markdown.mode);
    try testing.expectEqual(.@"inline", plain.html_markdown.links);
    try testing.expectEqual(.keep, plain.html_markdown.images);
    try testing.expect(!plain.html_markdown.front_matter);
    try testing.expect(!(try cli.parse(.crane, &.{}, &bad)).dumping());
}

test "--html-dump flags: a bad value is refused, naming it and what was expected" {
    var bad: []const u8 = "";
    try testing.expectError(error.InvalidHtmlDump, cli.parse(.crane, &.{"--html-dump=pdf"}, &bad));
    try testing.expectEqualStrings("pdf", bad);
    try testing.expectError(error.InvalidHtmlDump, cli.parse(.repl, &.{"--html-dump=markdown,png"}, &bad));
    try testing.expectError(error.MissingValue, cli.parse(.crane, &.{"--html-dump="}, &bad));
    try testing.expectError(error.InvalidMaxBytes, cli.parse(.crane, &.{"--html-dump-max-bytes=0"}, &bad));
    try testing.expectError(error.InvalidMaxBytes, cli.parse(.crane, &.{"--html-dump-max-bytes=lots"}, &bad));
    try testing.expectError(error.InvalidMarkdownMode, cli.parse(.crane, &.{"--html-markdown-mode=reader"}, &bad));
    try testing.expectError(error.InvalidMarkdownLinks, cli.parse(.crane, &.{"--html-markdown-links=footnotes"}, &bad));
    try testing.expectError(error.InvalidMarkdownImages, cli.parse(.crane, &.{"--html-markdown-images=all"}, &bad));

    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    _ = cli.parse(.crane, &.{"--html-dump=pdf"}, &bad) catch |err| try cli.writeOptionsError(&out.writer, "crane", err, bad, "usage\n");
    try testing.expectEqualStrings("crane: pdf: not a dump format (expected html, markdown or links, comma-separated)\nusage\n", out.written());
}

test "--categoryContent: Crane's content category is on by default and off with --no-category-content" {
    var bad: []const u8 = "";
    for ([_]cli.Mode{ .crane, .repl }) |mode| {
        try testing.expect((try cli.parse(mode, &.{"--mcp"}, &bad)).categories.content);
        try testing.expect(!(try cli.parse(mode, &.{ "--mcp", "--no-category-content" }, &bad)).categories.content);
        try testing.expect(!(try cli.parse(mode, &.{ "--mcp", "--categoryContent=false" }, &bad)).categories.content);
        try testing.expect((try cli.parse(mode, &.{ "--mcp", "--no-category-content", "--category-content" }, &bad)).categories.content);
        try testing.expect(!(try cli.parse(mode, &.{ "--mcp", "--no-category-content" }, &bad)).mcpOptions().categories.content);
    }
}

const page_url = "data:text/html,<title>T</title><h1>Hi</h1><p>A <b>bold</b> word.</p><p id=two>Two</p>";

fn run(args: []const []const u8, out: *std.Io.Writer.Allocating, err: *std.Io.Writer.Allocating) !u8 {
    var bad: []const u8 = "";
    const options = try cli.parse(.repl, args, &bad);
    return cli.runDump(testing.allocator, "repl", options, &out.writer, &err.writer);
}

test "runDump: the loaded page as Markdown, then as HTML, in the order asked" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var err: std.Io.Writer.Allocating = .init(testing.allocator);
    defer err.deinit();
    try testing.expectEqual(@as(u8, 0), try run(&.{ "--html-dump=markdown,html", page_url }, &out, &err));
    try testing.expectEqualStrings(
        \\<!-- crane html-dump: markdown -->
        \\# Hi
        \\
        \\A **bold** word.
        \\
        \\Two
        \\<!-- crane html-dump: html -->
        \\<html><head><title>T</title></head><body><h1>Hi</h1><p>A <b>bold</b> word.</p><p id="two">Two</p></body></html>
        \\
    , out.written());
    try testing.expectEqualStrings("", err.written());
}

test "runDump: --dump-dom alone prints the HTML with no header line; a selector and a cap scope it" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var err: std.Io.Writer.Allocating = .init(testing.allocator);
    defer err.deinit();
    try testing.expectEqual(@as(u8, 0), try run(&.{ "--dump-dom", page_url }, &out, &err));
    try testing.expectEqualStrings("<html><head><title>T</title></head><body><h1>Hi</h1><p>A <b>bold</b> word.</p><p id=\"two\">Two</p></body></html>\n", out.written());

    out.clearRetainingCapacity();
    try testing.expectEqual(@as(u8, 0), try run(&.{ "--html-dump=markdown", "--html-dump-selector=#two", page_url }, &out, &err));
    try testing.expectEqualStrings("Two\n", out.written());

    out.clearRetainingCapacity();
    try testing.expectEqual(@as(u8, 0), try run(&.{ "--html-dump=markdown", "--html-dump-max-bytes=8", page_url }, &out, &err));
    try testing.expectEqualStrings("# Hi\n\n[truncated]\n", out.written());
}

test "runDump: a selector that matches nothing fails, saying so" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var err: std.Io.Writer.Allocating = .init(testing.allocator);
    defer err.deinit();
    try testing.expectEqual(@as(u8, 1), try run(&.{ "--html-dump=markdown", "--html-dump-selector=.nope", page_url }, &out, &err));
    try testing.expectEqualStrings("", out.written());
    try testing.expectEqualStrings("repl: --html-dump-selector=.nope: no element matches\n", err.written());
}

test "runDump: fit mode that would remove most of the page prints it raw and says so" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    var err: std.Io.Writer.Allocating = .init(testing.allocator);
    defer err.deinit();
    try testing.expectEqual(@as(u8, 0), try run(&.{ "--html-dump=markdown", "--html-markdown-mode=fit", "data:text/html,<nav>Lots of navigation text that outweighs the rest of the page by far.</nav><p>Tiny</p>" }, &out, &err));
    try testing.expectEqualStrings("Lots of navigation text that outweighs the rest of the page by far.\n\nTiny\n", out.written());
    try testing.expectEqualStrings("repl: --html-markdown-mode=fit would remove most of the page's text; it is printed raw\n", err.written());
}
