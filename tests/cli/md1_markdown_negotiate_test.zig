//! Lane md1 batch 3 (GitHub #465): `--html-markdown-negotiate` - "ask the
//! server for Markdown on the navigation (`Accept: text/markdown` ahead of
//! `text/html`), and print it as served when the response is
//! `text/markdown`. This is off by default: by default the navigation
//! request is exactly a browser's." The header goes on the navigation
//! request alone, as an embedder adds headers to one navigation (Chrome's
//! LoadURLParams.extra_headers, Gecko's LoadURIOptions.headers, WebKit's
//! loadRequest with its NSURLRequest's headers; [ruling md1-9] G5). A
//! text/markdown answer commits a text document (GitHub #527, [ruling
//! text1-1]: Crane shows text/* inline as all three browsers do), whose text
//! - the body as served - the CLI prints; one sent as an attachment is still
//! handed to external software, and reaches the CLI through that hand-off
//! ([ruling md1-11]).

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");
const cli = crane.browser_cli;
const Site = @import("md1_site.zig").Site;

const doc_html = "<!doctype html><html lang=\"en\"><title>Doc</title><h1>Converted</h1><p>From the DOM.</p></html>";
const doc_md = "# Doc\n\nServed as *Markdown*, as it is.\n";
const html_only = "<!doctype html><html lang=\"en\"><title>HTML</title><h1>Only HTML</h1><img src=\"/pic.png\" alt=\"pic\"></html>";
const negotiate_accept = "text/markdown, text/html;q=0.9, application/xhtml+xml;q=0.9, */*;q=0.8";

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

fn expectAccept(site: *Site, path: []const u8, comptime check: enum { negotiated, browser }) !void {
    const accept = (try site.lastAccept(testing.allocator, path)) orelse return error.NoAccept;
    defer testing.allocator.free(accept);
    switch (check) {
        .negotiated => try testing.expectEqualStrings(negotiate_accept, accept),
        .browser => try testing.expect(std.mem.indexOf(u8, accept, "text/markdown") == null),
    }
}

test "--html-markdown-negotiate parses as a dump flag, off by default" {
    var bad: []const u8 = "";
    for ([_]cli.Mode{ .crane, .repl }) |mode| {
        try testing.expect((try cli.parse(mode, &.{ "--html-dump=markdown", "--html-markdown-negotiate", "https://a.test/" }, &bad)).html_markdown_negotiate);
        try testing.expect(!(try cli.parse(mode, &.{ "--html-dump=markdown", "https://a.test/" }, &bad)).html_markdown_negotiate);
    }
}

test "--html-markdown-negotiate asks the navigation alone - through its redirects - for Markdown and prints a text/markdown answer as served" {
    const site = try Site.start(testing.allocator, &.{
        .{ .path = "/doc", .body = doc_html, .markdown_body = doc_md },
        .{ .path = "/old", .status = 302, .headers = &.{.{ "Location", "/doc" }} },
        .{ .path = "/html-only", .body = html_only },
        .{ .path = "/pic.png", .content_type = "image/png", .body = "not really a png" },
    });
    defer site.stop();
    const doc = try site.url(testing.allocator, "/doc");
    defer testing.allocator.free(doc);
    const plain = try site.url(testing.allocator, "/html-only");
    defer testing.allocator.free(plain);

    // Off: exactly a browser's navigation request, and the page converted.
    {
        var run = try runDump(&.{ "--html-dump=markdown", doc });
        defer run.deinit();
        try testing.expectEqualStrings("# Converted\n\nFrom the DOM.\n", run.out.written());
        try expectAccept(site, "/doc", .browser);
    }
    // On: Markdown first, and the answer as served, byte for byte.
    {
        var run = try runDump(&.{ "--html-dump=markdown", "--html-markdown-negotiate", doc });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 0), run.code);
        try testing.expectEqualStrings(doc_md, run.out.written());
        try testing.expectEqualStrings("", run.err.written());
        try expectAccept(site, "/doc", .negotiated);
    }
    // A redirect: the next hop's request carries the header too
    // ([ruling md1-12]).
    {
        const old = try site.url(testing.allocator, "/old");
        defer testing.allocator.free(old);
        var run = try runDump(&.{ "--html-dump=markdown", "--html-markdown-negotiate", old });
        defer run.deinit();
        try testing.expectEqualStrings(doc_md, run.out.written());
        try expectAccept(site, "/old", .negotiated);
        try expectAccept(site, "/doc", .negotiated);
    }
    // A server that answers HTML anyway: converted - and the page's own
    // requests carry the browser's Accept, not the navigation's.
    {
        var run = try runDump(&.{ "--html-dump=markdown", "--html-markdown-negotiate", "--html-markdown-images=none", plain });
        defer run.deinit();
        try testing.expectEqualStrings("# Only HTML\n", run.out.written());
        try expectAccept(site, "/html-only", .negotiated);
        try expectAccept(site, "/pic.png", .browser);
    }
    // --json names where the Markdown came from. The answer is a text
    // document, so its links dump is that document's: the page record (its
    // URL and status) and no links, and stderr is quiet.
    {
        var run = try runDump(&.{ "--html-dump=markdown,links", "--json", "--html-markdown-negotiate", doc });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 0), run.code);
        const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, std.mem.trimEnd(u8, run.out.written(), "\n"), .{});
        defer parsed.deinit();
        const object = parsed.value.object;
        try testing.expectEqualStrings(doc_md, object.get("markdown").?.string);
        try testing.expectEqualStrings("negotiated", object.get("markdown_source").?.string);
        try testing.expectEqual(@as(i64, 200), object.get("status").?.integer);
        try testing.expectEqualStrings(doc, object.get("url").?.string);
        try testing.expect(object.get("links") != null);
        try testing.expectEqualStrings("", run.err.written());
    }
    // The html dump of a negotiated answer (negotiation asks for Markdown
    // only when the markdown format is dumped): its text document's markup,
    // the Markdown as the text of one pre.
    {
        var run = try runDump(&.{ "--html-dump=markdown,html", "--html-markdown-negotiate", doc });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 0), run.code);
        try testing.expectEqualStrings("<!-- crane html-dump: markdown -->\n" ++ doc_md ++
            "<!-- crane html-dump: html -->\n<html><head></head><body><pre># Doc\n\nServed as *Markdown*, as it is.\n</pre></body></html>\n", run.out.written());
        try testing.expectEqualStrings("", run.err.written());
    }
}

test "--html-markdown-negotiate prints a text/markdown attachment, which HTML hands to external software, as served - with no HTML document" {
    const site = try Site.start(testing.allocator, &.{
        .{ .path = "/notes", .body = doc_html, .markdown_body = doc_md, .headers = &.{.{ "Content-Disposition", "attachment; filename=notes.md" }} },
    });
    defer site.stop();
    const notes = try site.url(testing.allocator, "/notes");
    defer testing.allocator.free(notes);
    {
        var run = try runDump(&.{ "--html-dump=markdown", "--html-markdown-negotiate", notes });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 0), run.code);
        try testing.expectEqualStrings(doc_md, run.out.written());
        try testing.expectEqualStrings("", run.err.written());
    }
    {
        var run = try runDump(&.{ "--html-dump=markdown,links", "--json", "--html-markdown-negotiate", notes });
        defer run.deinit();
        const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, std.mem.trimEnd(u8, run.out.written(), "\n"), .{});
        defer parsed.deinit();
        const object = parsed.value.object;
        try testing.expectEqualStrings(doc_md, object.get("markdown").?.string);
        try testing.expectEqualStrings("negotiated", object.get("markdown_source").?.string);
        try testing.expectEqualStrings(notes, object.get("url").?.string);
        try testing.expect(object.get("links") == null);
        const want = try std.fmt.allocPrint(testing.allocator, "crane: {s}: the server answered text/markdown: no HTML document for --html-dump=links\n", .{notes});
        defer testing.allocator.free(want);
        try testing.expectEqualStrings(want, run.err.written());
    }
}
