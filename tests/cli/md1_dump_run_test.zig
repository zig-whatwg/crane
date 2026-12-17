//! Lane md1 batch 3 (GitHub #465): when the dump happens and what a run of
//! several pages prints - several URLs, each in its own tab; `--json`;
//! `--fail-on-http-error`; `--wait-until`, `--wait-selector` and `--timeout`
//! (the CLI's too); the response's `X-Robots-Tag` in the page record. Local
//! pages only (tests/cli/md1_site.zig).

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");
const cli = crane.browser_cli;
const site_mod = @import("md1_site.zig");
const Site = site_mod.Site;
const Route = site_mod.Route;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

test "batch 3 flags: several URLs, --json, --fail-on-http-error, --wait-until, --wait-selector and --timeout, each only with a dump" {
    var bad: []const u8 = "";
    for ([_]cli.Mode{ .crane, .repl }) |mode| {
        const o = try cli.parse(mode, &.{ "--html-dump=markdown", "https://a.test/", "--json", "--fail-on-http-error", "--wait-until=domcontentloaded", "--wait-selector=main p", "--timeout=500", "https://b.test/" }, &bad);
        try testing.expectEqual(@as(usize, 2), o.dumpUrls().len);
        try testing.expectEqualStrings("https://a.test/", o.dumpUrls()[0]);
        try testing.expectEqualStrings("https://b.test/", o.dumpUrls()[1]);
        try testing.expectEqualStrings("https://a.test/", o.url);
        try testing.expect(o.json);
        try testing.expect(o.fail_on_http_error);
        try testing.expectEqual(cli.WaitUntil.domcontentloaded, o.wait_until);
        try testing.expectEqualStrings("main p", o.wait_selector.?);
        try testing.expectEqual(@as(u64, 500), o.timeout_ms);

        // The defaults: one URL, Chrome's --dump-dom wait (load), 30 s.
        const d = try cli.parse(mode, &.{ "--html-dump=html", "https://a.test/" }, &bad);
        try testing.expectEqual(@as(usize, 1), d.dumpUrls().len);
        try testing.expectEqual(cli.WaitUntil.load, d.wait_until);
        try testing.expect(!d.json and !d.fail_on_http_error and d.wait_selector == null);
        try testing.expectEqual(cli.default_timeout_ms, d.timeout_ms);
        // No URL: the first window's about:blank, as before.
        try testing.expectEqual(@as(usize, 0), (try cli.parse(mode, &.{"--dump-dom"}, &bad)).dumpUrls().len);

        // The separate-value spellings.
        const s = try cli.parse(mode, &.{ "--dump-dom", "--wait-until", "load", "--wait-selector", "#x" }, &bad);
        try testing.expectEqual(cli.WaitUntil.load, s.wait_until);
        try testing.expectEqualStrings("#x", s.wait_selector.?);
        // Puppeteer's networkidle waits for the engine's network idleness
        // ([ruling md1-10]): refused, saying why and what to use instead.
        try testing.expectError(error.NetworkIdleUnavailable, cli.parse(mode, &.{ "--dump-dom", "--wait-until=networkidle" }, &bad));

        // Each is about a dump: alone it is refused, naming itself.
        for ([_][]const u8{ "--json", "--fail-on-http-error", "--wait-until=load", "--wait-selector=main" }) |flag| {
            try testing.expectError(error.NeedsHtmlDump, cli.parse(mode, &.{ flag, "https://a.test/" }, &bad));
            try testing.expectEqualStrings(flag, bad);
        }
        // Several URLs only with a dump.
        try testing.expectError(error.TooManyArguments, cli.parse(mode, &.{ "https://a.test/", "https://b.test/" }, &bad));
        try testing.expectEqualStrings("https://b.test/", bad);
        try testing.expectError(error.InvalidWaitUntil, cli.parse(mode, &.{ "--dump-dom", "--wait-until=idle" }, &bad));
        try testing.expectEqualStrings("idle", bad);
    }
    // --timeout: the console's own without a dump; the CLI's only with one.
    try testing.expectEqual(@as(u64, 500), (try cli.parse(.repl, &.{"--timeout=500"}, &bad)).timeout_ms);
    try testing.expectError(error.NeedsHtmlDump, cli.parse(.crane, &.{"--timeout=500"}, &bad));
    try testing.expectEqualStrings("--timeout=500", bad);
    try testing.expectError(error.InvalidTimeout, cli.parse(.crane, &.{ "--dump-dom", "--timeout=soon" }, &bad));

    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try cli.writeOptionsError(&out.writer, "crane", error.NeedsHtmlDump, "--json", "");
    try cli.writeOptionsError(&out.writer, "crane", error.InvalidWaitUntil, "idle", "");
    try cli.writeOptionsError(&out.writer, "crane", error.NetworkIdleUnavailable, "networkidle", "");
    try testing.expectEqualStrings(
        \\crane: --json: needs --html-dump (or --dump-dom)
        \\crane: idle: expected load or domcontentloaded
        \\crane: --wait-until=networkidle: not available yet (GitHub #529); wait for an element with --wait-selector=<css> and --timeout=<ms>
        \\
    , out.written());
}

const page_a =
    \\<!doctype html><html lang="en"><head><title>Page A</title><link rel="canonical" href="/a"></head>
    \\<body><nav><a href="/home">Home</a></nav><main><h1>Page A</h1><p>Alpha.</p></main>
    \\<script>window.name = 'tab a';</script></body></html>
;
const page_b =
    \\<!doctype html><html lang="en"><head><title>Page B</title></head>
    \\<body><main><h1>Page B</h1><p id="name"></p></main>
    \\<script>document.getElementById('name').textContent = 'name: ' + (window.name || 'none');</script></body></html>
;
const page_gone =
    \\<!doctype html><title>Gone</title><h1>Not here</h1>
;

/// A port nothing listens on: one the kernel gave a listener just closed.
fn closedPort() !u16 {
    var listener = try LoopbackListener.open(.{ .reuse_address = false });
    const port = listener.port();
    listener.close();
    return port;
}

const Run = struct {
    code: u8,
    out: std.Io.Writer.Allocating,
    err: std.Io.Writer.Allocating,

    fn deinit(self: *Run) void {
        self.out.deinit();
        self.err.deinit();
    }
};

fn runDump(mode: cli.Mode, args: []const []const u8) !Run {
    var bad: []const u8 = "";
    const options = try cli.parse(mode, args, &bad);
    var run: Run = .{ .code = 0, .out = .init(testing.allocator), .err = .init(testing.allocator) };
    errdefer run.deinit();
    run.code = try cli.runDump(testing.allocator, if (mode == .crane) "crane" else "repl", options, &run.out.writer, &run.err.writer);
    return run;
}

/// `text`'s lines, each parsed as JSON. OWNED: `freeLines`.
fn jsonLines(text: []const u8) ![]std.json.Parsed(std.json.Value) {
    var list: std.ArrayList(std.json.Parsed(std.json.Value)) = .empty;
    errdefer {
        for (list.items) |p| p.deinit();
        list.deinit(testing.allocator);
    }
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, text, "\n"), '\n');
    while (lines.next()) |line| try list.append(testing.allocator, try std.json.parseFromSlice(std.json.Value, testing.allocator, line, .{}));
    return list.toOwnedSlice(testing.allocator);
}

fn freeLines(lines: []std.json.Parsed(std.json.Value)) void {
    for (lines) |p| p.deinit();
    testing.allocator.free(lines);
}

fn field(value: std.json.Value, name: []const u8) std.json.Value {
    return value.object.get(name) orelse .null;
}

test "runDump --json: several URLs, each in its own tab, one object per URL in order - a failure does not stop the others" {
    const site = try Site.start(testing.allocator, &.{
        .{ .path = "/a", .body = page_a },
        .{ .path = "/b", .body = page_b },
        .{ .path = "/gone", .status = 404, .body = page_gone },
    });
    defer site.stop();
    const a = try site.url(testing.allocator, "/a");
    defer testing.allocator.free(a);
    const b = try site.url(testing.allocator, "/b");
    defer testing.allocator.free(b);
    const gone = try site.url(testing.allocator, "/gone");
    defer testing.allocator.free(gone);
    const refused = try std.fmt.allocPrint(testing.allocator, "http://127.0.0.1:{d}/", .{try closedPort()});
    defer testing.allocator.free(refused);
    const home = try site.url(testing.allocator, "/home");
    defer testing.allocator.free(home);

    var run = try runDump(.crane, &.{ "--html-dump=markdown,links", "--json", a, b, gone, refused, "http://[bad/" });
    defer run.deinit();
    // Two of the five failed: the run says so in its status.
    try testing.expectEqual(@as(u8, 1), run.code);
    const lines = try jsonLines(run.out.written());
    defer freeLines(lines);
    try testing.expectEqual(@as(usize, 5), lines.len);

    const first = lines[0].value;
    try testing.expectEqualStrings(a, field(first, "url").string);
    try testing.expectEqualStrings(a, field(first, "requested_url").string);
    try testing.expectEqual(@as(i64, 200), field(first, "status").integer);
    try testing.expect(field(first, "error") == .null);
    try testing.expect(!field(first, "timed_out").bool);
    // Raw mode keeps the page's navigation (fit mode drops it).
    const page_a_markdown = try std.fmt.allocPrint(testing.allocator, "[Home]({s})\n\n# Page A\n\nAlpha.\n", .{home});
    defer testing.allocator.free(page_a_markdown);
    try testing.expectEqualStrings(page_a_markdown, field(first, "markdown").string);
    // The page signals at the top, the links as an array of records.
    try testing.expectEqualStrings(a, field(first, "canonical").string);
    try testing.expectEqualStrings("en", field(first, "lang").string);
    const links = field(first, "links").array.items;
    try testing.expectEqual(@as(usize, 2), links.len);
    try testing.expectEqualStrings(a, field(links[0], "url").string);
    try testing.expectEqualStrings("link", field(links[0], "tag").string);
    try testing.expectEqualStrings(home, field(links[1], "url").string);
    try testing.expectEqualStrings("nav", field(links[1], "region").string);
    try testing.expect(links[1].object.get("kind") == null);

    // Its own tab: page A's window.name is not page B's.
    try testing.expectEqualStrings(b, field(lines[1].value, "url").string);
    try testing.expectEqualStrings("# Page B\n\nname: none\n", field(lines[1].value, "markdown").string);

    // An HTTP error is a page, not a failure.
    try testing.expectEqual(@as(i64, 404), field(lines[2].value, "status").integer);
    try testing.expect(field(lines[2].value, "error") == .null);
    try testing.expectEqualStrings("# Not here\n", field(lines[2].value, "markdown").string);

    // A network error and a string that is no URL: named, with no dump.
    try testing.expectEqualStrings(refused, field(lines[3].value, "requested_url").string);
    try testing.expectEqualStrings("net::ERR_CONNECTION_REFUSED", field(lines[3].value, "error").string);
    try testing.expectEqual(@as(i64, 0), field(lines[3].value, "status").integer);
    try testing.expect(lines[3].value.object.get("markdown") == null);
    try testing.expectEqualStrings("http://[bad/", field(lines[4].value, "requested_url").string);
    try testing.expectEqualStrings("net::ERR_INVALID_URL", field(lines[4].value, "error").string);

    // Each page was fetched once.
    try testing.expectEqual(@as(u32, 1), site.count("/a"));
    try testing.expectEqual(@as(u32, 1), site.count("/b"));
    try testing.expectEqual(@as(u32, 1), site.count("/gone"));
}

test "runDump: without --json each URL's dumps print under a line naming the format and the URL; --fail-on-http-error fails a 404 and still prints it" {
    const site = try Site.start(testing.allocator, &.{
        .{ .path = "/a", .body = page_a },
        .{ .path = "/gone", .status = 404, .body = page_gone },
    });
    defer site.stop();
    const a = try site.url(testing.allocator, "/a");
    defer testing.allocator.free(a);
    const gone = try site.url(testing.allocator, "/gone");
    defer testing.allocator.free(gone);

    {
        var run = try runDump(.repl, &.{ "--html-dump=markdown", a, gone });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 0), run.code);
        const want = try std.fmt.allocPrint(testing.allocator, "<!-- crane html-dump: markdown {s} -->\n[Home]({s}/home)\n\n# Page A\n\nAlpha.\n<!-- crane html-dump: markdown {s} -->\n# Not here\n", .{ a, a[0 .. a.len - "/a".len], gone });
        defer testing.allocator.free(want);
        try testing.expectEqualStrings(want, run.out.written());
        try testing.expectEqualStrings("", run.err.written());
    }
    {
        var run = try runDump(.crane, &.{ "--html-dump=markdown", "--fail-on-http-error", gone });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 1), run.code);
        try testing.expectEqualStrings("# Not here\n", run.out.written());
        const want = try std.fmt.allocPrint(testing.allocator, "crane: {s}: HTTP status 404\n", .{gone});
        defer testing.allocator.free(want);
        try testing.expectEqualStrings(want, run.err.written());
    }
}

const page_dcl =
    \\<!doctype html><html><body><main><h1>Waiting</h1><p id="state">parsing</p></main>
    \\<img src="/slow" alt="pic">
    \\<script>document.addEventListener('DOMContentLoaded', () => { document.getElementById('state').textContent = 'interactive'; });</script>
    \\</body></html>
;

test "runDump --wait-until=domcontentloaded dumps at DOMContentLoaded; at load, a subresource that never answers runs into --timeout and what is there is dumped" {
    const site = try Site.start(testing.allocator, &.{
        .{ .path = "/dcl", .body = page_dcl },
        .{ .path = "/slow", .hang = true },
    });
    defer site.stop();
    const page = try site.url(testing.allocator, "/dcl");
    defer testing.allocator.free(page);
    {
        var run = try runDump(.crane, &.{ "--html-dump=markdown", "--json", "--wait-until=domcontentloaded", "--html-markdown-images=none", page });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 0), run.code);
        const lines = try jsonLines(run.out.written());
        defer freeLines(lines);
        try testing.expect(!field(lines[0].value, "timed_out").bool);
        try testing.expectEqualStrings("# Waiting\n\ninteractive\n", field(lines[0].value, "markdown").string);
        try testing.expectEqualStrings("", run.err.written());
    }
    {
        var run = try runDump(.crane, &.{ "--html-dump=markdown", "--json", "--timeout=400", "--html-markdown-images=none", page });
        defer run.deinit();
        // Giving up is not a failure: the page is dumped as it is.
        try testing.expectEqual(@as(u8, 0), run.code);
        const lines = try jsonLines(run.out.written());
        defer freeLines(lines);
        try testing.expect(field(lines[0].value, "timed_out").bool);
        try testing.expectEqualStrings("# Waiting\n\ninteractive\n", field(lines[0].value, "markdown").string);
        const want = try std.fmt.allocPrint(testing.allocator, "crane: {s}: not ready after 400 ms; dumping what is there\n", .{page});
        defer testing.allocator.free(want);
        try testing.expectEqualStrings(want, run.err.written());
    }
}

const page_late =
    \\<!doctype html><html><body><main><h1>Late</h1></main>
    \\<script>addEventListener('load', () => setTimeout(() => { const p = document.createElement('p'); p.id = 'late'; p.textContent = 'arrived'; document.querySelector('main').append(p); }, 300));</script>
    \\</body></html>
;

test "runDump --wait-selector waits past load until an element matches; one that never matches runs into --timeout" {
    const site = try Site.start(testing.allocator, &.{.{ .path = "/late", .body = page_late }});
    defer site.stop();
    const page = try site.url(testing.allocator, "/late");
    defer testing.allocator.free(page);
    {
        var run = try runDump(.repl, &.{ "--html-dump=markdown", page });
        defer run.deinit();
        try testing.expectEqualStrings("# Late\n", run.out.written());
    }
    {
        var run = try runDump(.repl, &.{ "--html-dump=markdown", "--wait-selector=main > #late", page });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 0), run.code);
        try testing.expectEqualStrings("# Late\n\narrived\n", run.out.written());
        try testing.expectEqualStrings("", run.err.written());
    }
    {
        var run = try runDump(.repl, &.{ "--html-dump=markdown", "--wait-selector=#never", "--timeout=900", page });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 0), run.code);
        try testing.expectEqualStrings("# Late\n\narrived\n", run.out.written());
        const want = try std.fmt.allocPrint(testing.allocator, "repl: {s}: not ready after 900 ms; dumping what is there\n", .{page});
        defer testing.allocator.free(want);
        try testing.expectEqualStrings(want, run.err.written());
    }
    {
        var run = try runDump(.repl, &.{ "--html-dump=markdown", "--wait-selector=main >", page });
        defer run.deinit();
        try testing.expectEqual(@as(u8, 1), run.code);
        try testing.expectEqualStrings("repl: --wait-selector=main >: not a valid CSS selector\n", run.err.written());
    }
}

const page_robots =
    \\<!doctype html><html lang="en"><head><title>Robots</title><meta name="robots" content="noarchive"></head><body><p>Hi</p></body></html>
;

test "the page record carries the response's X-Robots-Tag, its values combined as Fetch gets a header" {
    const site = try Site.start(testing.allocator, &.{
        .{ .path = "/robots", .body = page_robots, .headers = &.{ .{ "X-Robots-Tag", "noindex, nofollow" }, .{ "X-Robots-Tag", "googlebot: noarchive" } } },
        .{ .path = "/plain", .body = page_robots },
    });
    defer site.stop();
    const robots = try site.url(testing.allocator, "/robots");
    defer testing.allocator.free(robots);
    const plain = try site.url(testing.allocator, "/plain");
    defer testing.allocator.free(plain);

    var run = try runDump(.crane, &.{ "--html-dump=links", "--json", robots, plain });
    defer run.deinit();
    try testing.expectEqual(@as(u8, 0), run.code);
    const lines = try jsonLines(run.out.written());
    defer freeLines(lines);
    const with = lines[0].value;
    try testing.expectEqualStrings("noindex, nofollow, googlebot: noarchive", field(with, "x_robots_tag").string);
    try testing.expectEqualStrings("noarchive", field(with, "robots").array.items[0].string);
    // A response without the header: none.
    try testing.expect(lines[1].value.object.get("x_robots_tag") == null);

    // The links dump's own page record says the same.
    var plain_run = try runDump(.crane, &.{ "--html-dump=links", robots });
    defer plain_run.deinit();
    const record = std.mem.sliceTo(plain_run.out.written(), '\n');
    try testing.expect(std.mem.indexOf(u8, record, "\"x_robots_tag\":\"noindex, nofollow, googlebot: noarchive\"") != null);
}
