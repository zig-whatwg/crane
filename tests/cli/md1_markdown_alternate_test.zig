//! Lane md1 batch 3 (GitHub #465): `--html-markdown-alternate` - "when the
//! page links a Markdown version of itself (`<link rel="alternate"
//! type="text/markdown">`), print that file instead of converting the page.
//! Fall back to converting when there is no such link or it does not load as
//! `text/markdown` or `text/plain`." The alternate loads in a tab the host
//! opens; a text/markdown or text/plain answer is a text document (text/
//! markdown since GitHub #527, [ruling text1-1]), whose text - the body as
//! served - the CLI prints.

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");
const cli = crane.browser_cli;
const Site = @import("md1_site.zig").Site;

fn pageLinking(comptime href: []const u8, comptime link_type: []const u8) []const u8 {
    return "<!doctype html><html lang=\"en\"><head><title>Doc</title><link rel=\"alternate\" type=\"" ++ link_type ++ "\" href=\"" ++ href ++ "\"></head>" ++
        "<body><h1>Converted</h1><p>From the DOM.</p></body></html>";
}
const doc_md = "# Doc\n\nServed as *Markdown*, as it is.\n";
const converted = "# Converted\n\nFrom the DOM.\n";

const Run = struct {
    code: u8,
    out: std.Io.Writer.Allocating,
    err: std.Io.Writer.Allocating,

    fn deinit(self: *Run) void {
        self.out.deinit();
        self.err.deinit();
    }
};

fn runDump(args: []const []const u8) !Run {
    var bad: []const u8 = "";
    const options = try cli.parse(.crane, args, &bad);
    var run: Run = .{ .code = 0, .out = .init(testing.allocator), .err = .init(testing.allocator) };
    errdefer run.deinit();
    run.code = try cli.runDump(testing.allocator, "crane", options, &run.out.writer, &run.err.writer);
    return run;
}

test "--html-markdown-alternate parses as a dump flag" {
    var bad: []const u8 = "";
    for ([_]cli.Mode{ .crane, .repl }) |mode| {
        try testing.expect((try cli.parse(mode, &.{ "--html-dump=markdown", "--html-markdown-alternate", "https://a.test/" }, &bad)).html_markdown_alternate);
        try testing.expect(!(try cli.parse(mode, &.{ "--html-dump=markdown", "https://a.test/" }, &bad)).html_markdown_alternate);
    }
}

test "--html-markdown-alternate prints the linked Markdown as served - text/markdown or text/plain - and otherwise converts the page" {
    const site = try Site.start(testing.allocator, &.{
        .{ .path = "/doc", .body = pageLinking("/doc.md", "text/markdown") },
        .{ .path = "/doc.md", .content_type = "text/markdown; charset=utf-8", .body = doc_md },
        .{ .path = "/plain", .body = pageLinking("/notes.txt", "text/markdown") },
        .{ .path = "/notes.txt", .content_type = "text/plain; charset=utf-8", .body = "Plain *notes*.\n" },
        .{ .path = "/broken", .body = pageLinking("/missing.md", "Text/Markdown") },
        .{ .path = "/missing.md", .status = 404, .body = "<!doctype html><p>Missing" },
        .{ .path = "/html-only", .body = pageLinking("/fr", "text/html") },
        // A route of its own: Site.count of a path with no route counts every
        // unrouted request (a favicon's among them), which made this check
        // flaky on macOS (1 batched run in 10).
        .{ .path = "/fr", .body = "<!doctype html><p>Fr" },
    });
    defer site.stop();
    const doc = try site.url(testing.allocator, "/doc");
    defer testing.allocator.free(doc);
    const plain = try site.url(testing.allocator, "/plain");
    defer testing.allocator.free(plain);
    const broken = try site.url(testing.allocator, "/broken");
    defer testing.allocator.free(broken);
    const missing = try site.url(testing.allocator, "/missing.md");
    defer testing.allocator.free(missing);
    const html_only = try site.url(testing.allocator, "/html-only");
    defer testing.allocator.free(html_only);

    // Without the flag: the page, converted; its alternate is not fetched.
    {
        var run = try runDump(&.{ "--html-dump=markdown", doc });
        defer run.deinit();
        try testing.expectEqualStrings(converted, run.out.written());
        try testing.expectEqual(@as(u32, 0), site.count("/doc.md"));
    }
    // text/markdown: the file as served, byte for byte.
    {
        var run = try runDump(&.{ "--html-dump=markdown", "--html-markdown-alternate", doc });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 0), run.code);
        try testing.expectEqualStrings(doc_md, run.out.written());
        try testing.expectEqualStrings("", run.err.written());
        try testing.expectEqual(@as(u32, 1), site.count("/doc.md"));
    }
    // text/plain: its text.
    {
        var run = try runDump(&.{ "--html-dump=markdown", "--html-markdown-alternate", plain });
        defer run.deinit();
        try testing.expectEqualStrings("Plain *notes*.\n", run.out.written());
    }
    // An alternate that does not load as either: the page converted, and
    // stderr says why.
    {
        var run = try runDump(&.{ "--html-dump=markdown", "--html-markdown-alternate", broken });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 0), run.code);
        try testing.expectEqualStrings(converted, run.out.written());
        const want = try std.fmt.allocPrint(testing.allocator, "crane: {s}: --html-markdown-alternate: {s} did not load as text/markdown or text/plain; the page is converted\n", .{ broken, missing });
        defer testing.allocator.free(want);
        try testing.expectEqualStrings(want, run.err.written());
    }
    // No Markdown alternate: converted, quietly.
    {
        var run = try runDump(&.{ "--html-dump=markdown", "--html-markdown-alternate", html_only });
        defer run.deinit();
        try testing.expectEqualStrings(converted, run.out.written());
        try testing.expectEqualStrings("", run.err.written());
        try testing.expectEqual(@as(u32, 0), site.count("/fr"));
    }
    // --json says where the Markdown came from; the links are the page's.
    {
        var run = try runDump(&.{ "--html-dump=markdown,links", "--json", "--html-markdown-alternate", doc, html_only });
        defer run.deinit();
        var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, run.out.written(), "\n"), '\n');
        const first = try std.json.parseFromSlice(std.json.Value, testing.allocator, lines.next().?, .{});
        defer first.deinit();
        try testing.expectEqualStrings(doc_md, first.value.object.get("markdown").?.string);
        try testing.expectEqualStrings("alternate", first.value.object.get("markdown_source").?.string);
        const link = first.value.object.get("links").?.array.items[0].object;
        try testing.expectEqualStrings("text/markdown", link.get("type").?.string);
        const second = try std.json.parseFromSlice(std.json.Value, testing.allocator, lines.next().?, .{});
        defer second.deinit();
        try testing.expectEqualStrings(converted, second.value.object.get("markdown").?.string);
        try testing.expectEqualStrings("converted", second.value.object.get("markdown_source").?.string);
    }
}
