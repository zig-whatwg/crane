//! Lanes icon1 and icon2: HTML 4.6.8.9 link rel="icon" selection (sizes,
//! type, media, tree-order tie-break, fallback on failure), default
//! /favicon.ico after load for top-level HTTP(S) documents only, explicit
//! icons in every top-level document whatever its scheme (file:, data:,
//! blob:, about:blank), none in iframes or srcdoc, dynamic updates, CSP
//! img-src, no link load/error events, no document load delay, the icon
//! fetches' resource timing, and 0 leaks on mid-fetch teardown. The
//! three-browser evidence is lane icon2's probe (tmp/plans/icon2-evidence/;
//! Chrome 158.0.8127.37 headless, Firefox 161.0, Safari 27.2, 2026-11-29).

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const html = @import("html");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

const Header = struct {
    name: []const u8,
    value: []const u8,
};

const Route = struct {
    path: []const u8,
    status: u16 = 200,
    content_type: []const u8 = "text/html",
    headers: []const Header = &.{},
    body: []const u8 = "",
    /// Hold response until `Server.release_slow` becomes true.
    hold: bool = false,
};

const RecordedRequest = struct {
    path: []u8,
    accept: []u8,
    cookie: []u8,
    referer: []u8,
    sec_fetch_dest: []u8,
    sec_fetch_mode: []u8,
    sec_fetch_site: []u8,

    fn deinit(self: *RecordedRequest, allocator: std.mem.Allocator) void {
        allocator.free(self.path);
        allocator.free(self.accept);
        allocator.free(self.cookie);
        allocator.free(self.referer);
        allocator.free(self.sec_fetch_dest);
        allocator.free(self.sec_fetch_mode);
        allocator.free(self.sec_fetch_site);
    }
};

const Server = struct {
    allocator: std.mem.Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    release_slow: std.atomic.Value(bool) = .init(false),
    routes: []const Route,
    mutex: std.Io.Mutex = .init,
    requests: std.ArrayListUnmanaged(RecordedRequest) = .empty,

    fn start(allocator: std.mem.Allocator, routes: []const Route) !*Server {
        const self = try allocator.create(Server);
        errdefer allocator.destroy(self);
        self.* = .{
            .allocator = allocator,
            .listener = try LoopbackListener.open(.{}),
            .routes = routes,
        };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    fn stop(self: *Server) void {
        self.release_slow.store(true, .release);
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        for (self.requests.items) |*req| req.deinit(self.allocator);
        self.requests.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    fn url(self: *const Server, buf: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buf, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    fn hasPath(self: *Server, path: []const u8) bool {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        for (self.requests.items) |req| {
            if (std.mem.eql(u8, req.path, path)) return true;
        }
        return false;
    }

    fn countPath(self: *Server, path: []const u8) usize {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        var n: usize = 0;
        for (self.requests.items) |req| {
            if (std.mem.eql(u8, req.path, path)) n += 1;
        }
        return n;
    }

    fn indexOfPath(self: *Server, path: []const u8) ?usize {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        for (self.requests.items, 0..) |req, i| {
            if (std.mem.eql(u8, req.path, path)) return i;
        }
        return null;
    }

    fn findRequest(self: *Server, allocator: std.mem.Allocator, path: []const u8) !?RecordedRequest {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        for (self.requests.items) |req| {
            if (std.mem.eql(u8, req.path, path)) {
                return .{
                    .path = try allocator.dupe(u8, req.path),
                    .accept = try allocator.dupe(u8, req.accept),
                    .cookie = try allocator.dupe(u8, req.cookie),
                    .referer = try allocator.dupe(u8, req.referer),
                    .sec_fetch_dest = try allocator.dupe(u8, req.sec_fetch_dest),
                    .sec_fetch_mode = try allocator.dupe(u8, req.sec_fetch_mode),
                    .sec_fetch_site = try allocator.dupe(u8, req.sec_fetch_site),
                };
            }
        }
        return null;
    }

    fn serve(self: *Server) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const thread = std.Thread.spawn(.{}, answerAndClose, .{ self, stream }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            thread.detach();
        }
    }

    fn answerAndClose(self: *Server, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);
        self.answer(stream) catch {};
    }

    fn headerValue(head: []const u8, name: []const u8) []const u8 {
        var lines = std.mem.splitSequence(u8, head, "\r\n");
        _ = lines.next();
        while (lines.next()) |line| {
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), name)) {
                return std.mem.trim(u8, line[colon + 1 ..], " ");
            }
        }
        return "";
    }

    fn answer(self: *Server, stream: std.Io.net.Stream) !void {
        var input: [8192]u8 = undefined;
        var reader = stream.reader(std.testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) {
            try reader.interface.fillMore();
        }
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;

        {
            var rec: RecordedRequest = .{
                .path = try self.allocator.dupe(u8, target),
                .accept = try self.allocator.dupe(u8, headerValue(head, "accept")),
                .cookie = try self.allocator.dupe(u8, headerValue(head, "cookie")),
                .referer = try self.allocator.dupe(u8, headerValue(head, "referer")),
                .sec_fetch_dest = try self.allocator.dupe(u8, headerValue(head, "sec-fetch-dest")),
                .sec_fetch_mode = try self.allocator.dupe(u8, headerValue(head, "sec-fetch-mode")),
                .sec_fetch_site = try self.allocator.dupe(u8, headerValue(head, "sec-fetch-site")),
            };
            errdefer rec.deinit(self.allocator);
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            try self.requests.append(self.allocator, rec);
        }

        const matched: Route = blk: {
            for (self.routes) |route| {
                if (std.mem.eql(u8, route.path, target)) break :blk route;
            }
            break :blk .{
                .path = "",
                .status = 404,
                .content_type = "text/plain",
                .body = "not found",
            };
        };

        if (matched.hold) {
            while (!self.release_slow.load(.acquire)) {
                std.Io.sleep(std.testing.io, .fromMilliseconds(5), .awake) catch {};
            }
        }

        var output: [0]u8 = .{};
        var writer = stream.writer(std.testing.io, &output);
        const reason = switch (matched.status) {
            200 => "OK",
            else => "Not Found",
        };
        try writer.interface.print(
            "HTTP/1.1 {d} {s}\r\nContent-Type: {s}\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n",
            .{ matched.status, reason, matched.content_type, matched.body.len },
        );
        for (matched.headers) |h| {
            try writer.interface.print("{s}: {s}\r\n", .{ h.name, h.value });
        }
        try writer.interface.writeAll("\r\n");
        try writer.interface.writeAll(matched.body);
        try writer.interface.flush();
    }
};

fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| {
        std.debug.print("failed with {s}\n", .{@errorName(err)});
        return err;
    }
}

fn waitForServerPath(browser: *browser_mod.Browser, server: *Server, path: []const u8) !void {
    for (0..400) |_| {
        if (server.hasPath(path)) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOutWaitingForIconRequest;
}

fn waitForJsTrue(browser: *browser_mod.Browser, ctx: *browser_mod.Context, expr: []const u8) !void {
    for (0..400) |_| {
        const res = try ctx.evaluateScriptToString(expr, testing.allocator);
        defer testing.allocator.free(res);
        if (std.mem.eql(u8, res, "true")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOutWaitingForJs;
}

fn pumpAfterDone(browser: *browser_mod.Browser) !void {
    for (0..10) |_| {
        _ = try browser.runEventLoopBlocking(10);
    }
}

const png_bytes =
    "\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01" ++
    "\x08\x06\x00\x00\x00\x1f\x15\xc4\x89\x00\x00\x00\nIDATx\x9cc\x00\x01" ++
    "\x00\x00\x05\x00\x01\r\n-\xb4\x00\x00\x00\x00IEND\xaeB`\x82";

// ---------------------------------------------------------------------------
// The golden-rule-2 expectations, each decided here, once, with its ruling
// (the user's, relayed by main, 2026-11-29), as in src/html/icon_loading.zig's
// block (the user's rulings icon2-2 to icon2-6).
// ---------------------------------------------------------------------------

/// Icon fetches' resource timing. The initiatorType of the default
/// /favicon.ico's PerformanceResourceTiming entry, or null for none, and of
/// an explicit <link rel=icon>'s. Probe: Chrome and Firefox "other" for both,
/// Safari "icon" for both. The spec: no entry for the default (its request
/// has no initiator type; Fetch marks resource timing only for a non-null
/// one) and "link" for an explicit icon (HTML "default fetch and process the
/// linked resource" step 5). The user's ruling icon2-2 chose "other" for
/// every icon fetch; the user's ruling icon2-12 (2026-11-30) gives the
/// default /favicon.ico the spec's - no entry - which keeps it out of a
/// page's resource timing as the browsers' WPT runs do (Firefox's test
/// profile never requests it; Chrome's entry comes about 52 ms after load).
/// An explicit icon keeps icon2-2's "other".
const default_favicon_initiator_type: ?[]const u8 = null;
const link_icon_initiator_type = "other";

/// A CSP-blocked default /favicon.ico. The user's ruling icon2-3 had it fire
/// securitypolicyviolation and send the report, as Firefox and Safari do (the
/// spec: the fetch's client is the Document); the user's ruling icon2-13
/// (2026-11-30) takes Chrome's - checked silently and fetched nothing
/// (Document::DefaultFaviconAllowedByCSP, crbug.com/820846). An explicit
/// <link rel=icon> still reports.
const default_favicon_csp_reports = false;

/// The user's ruling icon2-4 (about:blank fetches explicit icons). Chrome and Firefox fetch an
/// explicit icon of a top-level about:blank document; WebKit never loads
/// icons for one (DocumentLoader::startIconLoading returns for about: URLs).
const about_blank_fetches_icons = true;

/// The user's ruling icon2-6 (which links are candidates: the head's direct
/// link children, as Chrome and Safari). Chrome
/// (Document::IconURLs) and WebKit (LinkIconCollector::iconsOfTypes) take only
/// the <link> children of the document's head; Gecko any link of the
/// document (LinkHandlerChild's DOMLinkAdded).
const only_head_children = true;

test "[ruling icon2-12] the default /favicon.ico, fetched after load with credentials and image headers and ignoring <base>, makes no resource timing entry; an explicit icon's has initiatorType other" {
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{
                    .path = "/plain.html",
                    .headers = &.{.{ .name = "Set-Cookie", .value = "sid=icon1; Path=/" }},
                    .body =
                    \\<!doctype html>
                    \\<base href="http://other.invalid/sub/">
                    \\<title>Plain</title>
                    \\<script>
                    \\globalThis.__loaded = false;
                    \\window.addEventListener('load', () => { globalThis.__loaded = true; });
                    \\</script>
                    \\<p>plain</p>
                    ,
                },
                .{
                    .path = "/favicon.ico",
                    .content_type = "image/x-icon",
                    .body = png_bytes,
                },
                // The explicit-icon guard: a page declaring its icon.
                .{ .path = "/declared.html", .body = "<!doctype html><head><link rel=icon href=/explicit.png></head><p>declared</p>" },
                .{ .path = "/explicit.png", .content_type = "image/png", .body = png_bytes },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();

            const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();

            var url_buf: [128]u8 = undefined;
            const page_url = try server.url(&url_buf, "/plain.html");
            try browser.navigate(page_url, .window);
            const ctx = browser.current_context orelse return error.NoPage;

            try waitForJsTrue(browser, ctx, "Boolean(globalThis.__loaded)");
            try waitForServerPath(browser, server, "/favicon.ico");
            // Pump until the response settles so ResourceTiming would be populated if wrongly reported.
            try pumpAfterDone(browser);

            var req = (try server.findRequest(testing.allocator, "/favicon.ico")) orelse return error.MissingFaviconRequest;
            defer req.deinit(testing.allocator);

            try testing.expectEqualStrings("image", req.sec_fetch_dest);
            try testing.expectEqualStrings("no-cors", req.sec_fetch_mode);
            try testing.expectEqualStrings("same-origin", req.sec_fetch_site);
            try testing.expect(std.mem.indexOf(u8, req.cookie, "sid=icon1") != null);
            try testing.expectEqualStrings(page_url, req.referer);
            try testing.expect(std.mem.indexOf(u8, req.accept, "image/") != null);

            // The default /favicon.ico's resource timing (above): none (the
            // user's ruling icon2-12, the spec's), where icon2-2 had one
            // "other" entry after load.
            if (default_favicon_initiator_type != null)
                try waitForJsTrue(browser, ctx, "performance.getEntriesByType('resource').some(e => e.name.endsWith('/favicon.ico'))");
            const rt_favicon = try ctx.evaluateScriptToString(
                "JSON.stringify(performance.getEntriesByType('resource').filter(e => e.name.endsWith('/favicon.ico')).map(e => e.initiatorType))",
                testing.allocator,
            );
            defer testing.allocator.free(rt_favicon);
            try testing.expectEqualStrings(if (default_favicon_initiator_type) |t| "[\"" ++ t ++ "\"]" else "[]", rt_favicon);

            // The guard: an explicit icon still has its entry, "other" (the
            // user's ruling icon2-2, which icon2-12 leaves standing for it).
            try browser.navigate(try server.url(&url_buf, "/declared.html"), .window);
            const declared = browser.current_context orelse return error.NoPage;
            try waitForServerPath(browser, server, "/explicit.png");
            try waitForJsTrue(browser, declared, "performance.getEntriesByType('resource').some(e => e.name.endsWith('/explicit.png'))");
            const rt_explicit = try declared.evaluateScriptToString(
                "JSON.stringify(performance.getEntriesByType('resource').filter(e => e.name.endsWith('/explicit.png')).map(e => e.initiatorType))",
                testing.allocator,
            );
            defer testing.allocator.free(rt_explicit);
            try testing.expectEqualStrings("[\"" ++ link_icon_initiator_type ++ "\"]", rt_explicit);
        }
    }.run);
}

test "link rel=icon selection: filters media/type, prefers sizes=any, last in tree order on tie, falls back on 404" {
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{
                    .path = "/multi.html",
                    .body =
                    \\<!doctype html>
                    \\<head>
                    \\  <link rel="icon" href="/badmedia.png" media="(max-width: 1px)">
                    \\  <link rel="icon" href="/badtype.txt" type="text/plain">
                    \\  <link rel="icon" href="/i16.png" sizes="16x16" type="image/png">
                    \\  <link rel="icon" href="/iany.svg" sizes="any" type="image/svg+xml">
                    \\</head><body>multi</body>
                    ,
                },
                .{
                    .path = "/tie.html",
                    .body =
                    \\<!doctype html>
                    \\<head>
                    \\  <link rel="icon" href="/first.png" sizes="32x32" type="image/png">
                    \\  <link rel="icon" href="/second.png" sizes="32x32" type="image/png">
                    \\</head><body>tie</body>
                    ,
                },
                .{
                    .path = "/fallback.html",
                    .body =
                    \\<!doctype html>
                    \\<head>
                    \\  <link rel="icon" href="/good.png" sizes="16x16" type="image/png">
                    \\  <link rel="icon" href="/missing.svg" sizes="any" type="image/svg+xml">
                    \\</head><body>fallback</body>
                    ,
                },
                .{ .path = "/iany.svg", .content_type = "image/svg+xml", .body = "<svg/>" },
                .{ .path = "/second.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/first.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/good.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/missing.svg", .status = 404, .content_type = "text/plain", .body = "nope" },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();

            const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();

            var url_buf: [128]u8 = undefined;

            // 1. Multi-candidate selection: only /iany.svg should be fetched.
            try browser.navigate(try server.url(&url_buf, "/multi.html"), .window);
            try waitForServerPath(browser, server, "/iany.svg");
            try pumpAfterDone(browser);
            // Its resource timing entry (the user's ruling icon2-2, above).
            const multi = browser.current_context orelse return error.NoPage;
            try waitForJsTrue(browser, multi, "performance.getEntriesByType('resource').some(e => e.name.endsWith('/iany.svg'))");
            const rt_link = try multi.evaluateScriptToString(
                "JSON.stringify(performance.getEntriesByType('resource').filter(e => e.name.endsWith('/iany.svg')).map(e => e.initiatorType))",
                testing.allocator,
            );
            defer testing.allocator.free(rt_link);
            try testing.expectEqualStrings("[\"" ++ link_icon_initiator_type ++ "\"]", rt_link);
            try testing.expect(!server.hasPath("/favicon.ico"));
            try testing.expect(!server.hasPath("/badmedia.png"));
            try testing.expect(!server.hasPath("/badtype.txt"));
            try testing.expect(!server.hasPath("/i16.png"));

            // 2. Tree-order tie-break: HTML §4.6.8.9 picks the LAST equally appropriate icon.
            try browser.navigate(try server.url(&url_buf, "/tie.html"), .window);
            try waitForServerPath(browser, server, "/second.png");
            try pumpAfterDone(browser);
            try testing.expect(!server.hasPath("/first.png"));
            try testing.expect(!server.hasPath("/favicon.ico"));

            // 3. Fallback on 404: tries /missing.svg first, then falls back to /good.png.
            try browser.navigate(try server.url(&url_buf, "/fallback.html"), .window);
            try waitForServerPath(browser, server, "/missing.svg");
            try waitForServerPath(browser, server, "/good.png");
            try pumpAfterDone(browser);
            try testing.expect(!server.hasPath("/favicon.ico"));
        }
    }.run);
}

test "link rel=icon does not fire load/error events and does not delay document load" {
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{
                    .path = "/slow-icon-page.html",
                    .body =
                    \\<!doctype html>
                    \\<head>
                    \\  <script>
                    \\    globalThis.__linkEvents = [];
                    \\    globalThis.__docLoaded = false;
                    \\    window.addEventListener('load', () => { globalThis.__docLoaded = true; });
                    \\  </script>
                    \\  <link rel="icon" href="/slow.png"
                    \\        onload="globalThis.__linkEvents.push('load')"
                    \\        onerror="globalThis.__linkEvents.push('error')">
                    \\</head><body>ok</body>
                    ,
                },
                .{ .path = "/slow.png", .content_type = "image/png", .body = png_bytes, .hold = true },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();

            const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();

            var url_buf: [128]u8 = undefined;
            try browser.navigate(try server.url(&url_buf, "/slow-icon-page.html"), .window);
            const ctx = browser.current_context orelse return error.NoPage;

            // Document load MUST complete while /slow.png is still held!
            try waitForJsTrue(browser, ctx, "Boolean(globalThis.__docLoaded)");
            try waitForServerPath(browser, server, "/slow.png");

            server.release_slow.store(true, .release);
            try pumpAfterDone(browser);

            const events = try ctx.evaluateScriptToString("globalThis.__linkEvents.join(',')", testing.allocator);
            defer testing.allocator.free(events);
            try testing.expectEqualStrings("", events);
        }
    }.run);
}

test "dynamic link rel=icon insertion and href update after load; removal does not re-fetch /favicon.ico" {
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{ .path = "/dyn.html", .body = "<!doctype html><head><title>dyn</title></head><body>ok</body>" },
                .{ .path = "/favicon.ico", .content_type = "image/x-icon", .body = png_bytes },
                .{ .path = "/dyn1.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/dyn2.png", .content_type = "image/png", .body = png_bytes },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();

            const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();

            var url_buf: [128]u8 = undefined;
            try browser.navigate(try server.url(&url_buf, "/dyn.html"), .window);
            const ctx = browser.current_context orelse return error.NoPage;
            try waitForServerPath(browser, server, "/favicon.ico");
            try testing.expectEqual(@as(usize, 1), server.countPath("/favicon.ico"));

            try ctx.runScript(
                \\const l = document.createElement('link');
                \\l.id = 'ic';
                \\l.rel = 'icon';
                \\l.href = '/dyn1.png';
                \\document.head.appendChild(l);
            );
            try waitForServerPath(browser, server, "/dyn1.png");

            try ctx.runScript("document.getElementById('ic').href = '/dyn2.png';");
            try waitForServerPath(browser, server, "/dyn2.png");

            try ctx.runScript("document.getElementById('ic').remove();");
            try pumpAfterDone(browser);
            try testing.expectEqual(@as(usize, 1), server.countPath("/favicon.ico"));
        }
    }.run);
}

test "no default /favicon.ico for data: or about:blank, and no icon fetch in iframes or srcdoc" {
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{
                    .path = "/host.html",
                    .body =
                    \\<!doctype html>
                    \\<head><link rel="icon" href="data:,"></head>
                    \\<body>
                    \\  <script>
                    \\    globalThis.__framesDone = 0;
                    \\    globalThis.markFrame = () => { globalThis.__framesDone++; };
                    \\  </script>
                    \\  <iframe src="/child-plain.html" onload="markFrame()"></iframe>
                    \\  <iframe src="/child-link.html" onload="markFrame()"></iframe>
                    \\  <iframe srcdoc="<link rel='icon' href='/srcdoc-icon.png'><p>sd</p>" onload="markFrame()"></iframe>
                    \\</body>
                    ,
                },
                .{ .path = "/child-plain.html", .body = "<!doctype html><p>plain child</p>" },
                .{ .path = "/child-link.html", .body = "<!doctype html><link rel='icon' href='/child-icon.png'><p>link child</p>" },
                .{ .path = "/favicon.ico", .content_type = "image/x-icon", .body = png_bytes },
                .{ .path = "/child-icon.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/srcdoc-icon.png", .content_type = "image/png", .body = png_bytes },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();

            const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();

            // 1. data: and about:blank
            try browser.navigate("about:blank", .window);
            try pumpAfterDone(browser);
            try browser.navigate("data:text/html,<p>hello</p>", .window);
            try pumpAfterDone(browser);

            // 2. Top-level with data:, icon + 3 iframes
            var url_buf: [128]u8 = undefined;
            try browser.navigate(try server.url(&url_buf, "/host.html"), .window);
            const ctx = browser.current_context orelse return error.NoPage;
            try waitForJsTrue(browser, ctx, "globalThis.__framesDone === 3");
            try pumpAfterDone(browser);

            try testing.expect(!server.hasPath("/favicon.ico"));
            try testing.expect(!server.hasPath("/child-icon.png"));
            try testing.expect(!server.hasPath("/srcdoc-icon.png"));
        }
    }.run);
}

test "[ruling icon2-13] CSP img-src none: a blocked default /favicon.ico is checked silently, no securitypolicyviolation; a blocked explicit link rel=icon still reports" {
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{
                    .path = "/csp-plain.html",
                    .body =
                    \\<!doctype html>
                    \\<meta http-equiv="Content-Security-Policy" content="img-src 'none'">
                    \\<script>
                    \\  globalThis.__spv = [];
                    \\  globalThis.__loaded = false;
                    \\  document.addEventListener('securitypolicyviolation', e => globalThis.__spv.push(e.effectiveDirective + ':' + e.blockedURI));
                    \\  window.addEventListener('load', () => { globalThis.__loaded = true; });
                    \\</script>
                    \\<p>csp plain</p>
                    ,
                },
                .{
                    .path = "/csp-link.html",
                    .body =
                    \\<!doctype html>
                    \\<meta http-equiv="Content-Security-Policy" content="img-src 'none'">
                    \\<link rel="icon" href="/blocked.png">
                    \\<script>
                    \\  globalThis.__spv = [];
                    \\  document.addEventListener('securitypolicyviolation', e => globalThis.__spv.push(e.effectiveDirective + ':' + e.blockedURI));
                    \\</script>
                    \\<p>csp link</p>
                    ,
                },
                .{ .path = "/favicon.ico", .content_type = "image/x-icon", .body = png_bytes },
                .{ .path = "/blocked.png", .content_type = "image/png", .body = png_bytes },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();

            const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();

            var url_buf: [128]u8 = undefined;

            // 1. The default /favicon.ico is blocked: no HTTP request, and no
            // securitypolicyviolation (the user's ruling icon2-13, Chrome's
            // silent check; icon2-3 had one, above).
            try browser.navigate(try server.url(&url_buf, "/csp-plain.html"), .window);
            var ctx = browser.current_context orelse return error.NoPage;
            try waitForJsTrue(browser, ctx, "Boolean(globalThis.__loaded)");
            if (default_favicon_csp_reports) try waitForJsTrue(browser, ctx, "globalThis.__spv.length >= 1");
            try pumpAfterDone(browser);
            try testing.expect(!server.hasPath("/favicon.ico"));
            const plain_spv = try ctx.evaluateScriptToString("JSON.stringify(globalThis.__spv.map(v => v.replace(/:.*\\//, ':/')))", testing.allocator);
            defer testing.allocator.free(plain_spv);
            try testing.expectEqualStrings(if (default_favicon_csp_reports) "[\"img-src:/favicon.ico\"]" else "[]", plain_spv);

            // 2. Explicit <link rel="icon"> blocked WITH securitypolicyviolation.
            try browser.navigate(try server.url(&url_buf, "/csp-link.html"), .window);
            ctx = browser.current_context orelse return error.NoPage;
            try waitForJsTrue(browser, ctx, "globalThis.__spv.length >= 1");
            try pumpAfterDone(browser);
            try testing.expect(!server.hasPath("/blocked.png"));
            const link_spv = try ctx.evaluateScriptToString("globalThis.__spv[0]", testing.allocator);
            defer testing.allocator.free(link_spv);
            try testing.expect(std.mem.startsWith(u8, link_spv, "img-src:"));
            try testing.expect(std.mem.endsWith(u8, link_spv, "/blocked.png"));
        }
    }.run);
}

test "zero leaks when document tears down or navigates away mid-icon-fetch" {
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{ .path = "/slow-default.html", .body = "<!doctype html><p>slow default</p>" },
                .{ .path = "/slow-link.html", .body = "<!doctype html><link rel='icon' href='/slow-link.png'><p>slow link</p>" },
                .{ .path = "/favicon.ico", .content_type = "image/x-icon", .body = png_bytes, .hold = true },
                .{ .path = "/slow-link.png", .content_type = "image/png", .body = png_bytes, .hold = true },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();

            // Case A: navigate away while default /favicon.ico is in flight.
            {
                const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
                defer browser.deinit();
                var url_buf: [128]u8 = undefined;
                try browser.navigate(try server.url(&url_buf, "/slow-default.html"), .window);
                try waitForServerPath(browser, server, "/favicon.ico");
                try browser.navigate("about:blank", .window);
                try pumpAfterDone(browser);
            }

            // Case B: destroy Browser while <link rel="icon"> fetch is in flight.
            {
                const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
                defer browser.deinit();
                var url_buf: [128]u8 = undefined;
                try browser.navigate(try server.url(&url_buf, "/slow-link.html"), .window);
                try waitForServerPath(browser, server, "/slow-link.png");
                // Browser.deinit() runs while /slow-link.png is still held open on the server.
            }

            server.release_slow.store(true, .release);
        }
    }.run);
}

test "post-load icon fetch runs in a queued task after tasks already queued during parse" {
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{
                    .path = "/order.html",
                    .body =
                    \\<!doctype html>
                    \\<head>
                    \\  <script>
                    \\    const ch = new MessageChannel();
                    \\    ch.port1.onmessage = () => {
                    \\      const xhr = new XMLHttpRequest();
                    \\      xhr.open('GET', '/queued-during-parse', false);
                    \\      xhr.send();
                    \\      globalThis.__taskRan = true;
                    \\    };
                    \\    ch.port2.postMessage('go');
                    \\  </script>
                    \\</head><body>ok</body>
                    ,
                },
                .{ .path = "/queued-during-parse", .content_type = "text/plain", .body = "ok" },
                .{ .path = "/favicon.ico", .content_type = "image/x-icon", .body = png_bytes },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();

            const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();

            var url_buf: [128]u8 = undefined;
            try browser.navigate(try server.url(&url_buf, "/order.html"), .window);
            const ctx = browser.current_context orelse return error.NoPage;
            try waitForJsTrue(browser, ctx, "Boolean(globalThis.__taskRan)");
            try waitForServerPath(browser, server, "/favicon.ico");

            const task_idx = server.indexOfPath("/queued-during-parse") orelse return error.MissingTaskRequest;
            const icon_idx = server.indexOfPath("/favicon.ico") orelse return error.MissingFaviconRequest;
            try testing.expect(task_idx < icon_idx);
        }
    }.run);
}

test "an explicit icon is fetched in a top-level file:, data:, blob: and about:blank document; the default /favicon.ico only for HTTP(S)" {
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                // The blob: and about:blank documents' creator: its own icon is a
                // data: URL, so that it asks for no /favicon.ico.
                .{
                    .path = "/creator.html",
                    .body =
                    \\<!doctype html>
                    \\<head><link rel="icon" href="data:,"></head>
                    \\<body>creator</body>
                    ,
                },
                .{ .path = "/file-icon.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/data-icon.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/blob-icon.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/aboutblank-icon.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/favicon.ico", .content_type = "image/x-icon", .body = png_bytes },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();

            var url_buf: [128]u8 = undefined;
            var icon_buf: [128]u8 = undefined;

            // file: (Chrome, Firefox and Safari fetch it, the probe).
            {
                var tmp = testing.tmpDir(.{});
                defer tmp.cleanup();
                const page = try std.fmt.allocPrint(testing.allocator, "<!doctype html><head><link rel=icon href=\"{s}\"></head><p>file</p>", .{try server.url(&icon_buf, "/file-icon.png")});
                defer testing.allocator.free(page);
                try tmp.dir.writeFile(testing.io, .{ .sub_path = "icon.html", .data = page });
                const base = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
                defer testing.allocator.free(base);
                const url = try std.fmt.allocPrint(testing.allocator, "file://{s}/icon.html", .{base});
                defer testing.allocator.free(url);
                const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
                defer browser.deinit();
                try browser.navigate("about:blank", .window);
                try browser.navigateInPlace(url);
                try waitForServerPath(browser, server, "/file-icon.png");
            }

            // data: (Safari fetches; Chrome sends the request).
            {
                const url = try std.fmt.allocPrint(testing.allocator, "data:text/html,<head><link rel=icon href=\"{s}\"></head><p>data</p>", .{try server.url(&icon_buf, "/data-icon.png")});
                defer testing.allocator.free(url);
                const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
                defer browser.deinit();
                try browser.navigate(url, .window);
                try waitForServerPath(browser, server, "/data-icon.png");
            }

            // blob: a top-level navigation to a blob: URL (all three fetch).
            {
                const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
                defer browser.deinit();
                try browser.navigate(try server.url(&url_buf, "/creator.html"), .window);
                const ctx = browser.current_context orelse return error.NoPage;
                try waitForJsTrue(browser, ctx, "document.readyState === 'complete'");
                const script = try std.fmt.allocPrint(testing.allocator,
                    \\location.href = URL.createObjectURL(new Blob(['<head><link rel=icon href="{s}"></head><p>blob</p>'], {{ type: 'text/html' }}));
                , .{try server.url(&icon_buf, "/blob-icon.png")});
                defer testing.allocator.free(script);
                try ctx.runScript(script);
                try waitForServerPath(browser, server, "/blob-icon.png");
            }

            // about:blank: a popup's initial about:blank document, given an
            // icon after it loaded (the user's ruling icon2-4, above).
            {
                const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
                defer browser.deinit();
                try browser.navigate(try server.url(&url_buf, "/creator.html"), .window);
                const ctx = browser.current_context orelse return error.NoPage;
                try waitForJsTrue(browser, ctx, "document.readyState === 'complete'");
                const script = try std.fmt.allocPrint(testing.allocator,
                    \\globalThis.__popup = window.open('about:blank');
                    \\const l = __popup.document.createElement('link');
                    \\l.rel = 'icon';
                    \\l.href = '{s}';
                    \\__popup.document.head.appendChild(l);
                , .{try server.url(&icon_buf, "/aboutblank-icon.png")});
                defer testing.allocator.free(script);
                try ctx.runScript(script);
                try waitForJsTrue(browser, ctx, "__popup.location.href === 'about:blank'");
                if (about_blank_fetches_icons) {
                    try waitForServerPath(browser, server, "/aboutblank-icon.png");
                } else {
                    try pumpAfterDone(browser);
                    try testing.expect(!server.hasPath("/aboutblank-icon.png"));
                }
            }

            // None of these documents is HTTP(S): none asked for /favicon.ico.
            try testing.expect(!server.hasPath("/favicon.ico"));
        }
    }.run);
}

test "only the head's link children are icon candidates; a link elsewhere neither fetches nor suppresses /favicon.ico" {
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{
                    .path = "/body-link.html",
                    .body =
                    \\<!doctype html>
                    \\<head><title>body link</title></head>
                    \\<body><link rel="icon" href="/body-icon.png"><p>body</p></body>
                    ,
                },
                .{
                    .path = "/nested-link.html",
                    .body =
                    \\<!doctype html>
                    \\<head><title>nested</title><link rel="icon" href="/head-icon.png"></head>
                    \\<body><div><link rel="icon" href="/nested-icon.png" sizes="any"></div></body>
                    ,
                },
                .{ .path = "/body-icon.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/head-icon.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/nested-icon.png", .content_type = "image/png", .body = png_bytes },
                .{ .path = "/favicon.ico", .content_type = "image/x-icon", .body = png_bytes },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();

            const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();
            var url_buf: [128]u8 = undefined;

            // The user's ruling icon2-6 (above): Chrome and WebKit read the
            // head's children only, so a body link is no icon at all and the
            // default /favicon.ico is fetched; Gecko would fetch the body link.
            try browser.navigate(try server.url(&url_buf, "/body-link.html"), .window);
            if (only_head_children) {
                try waitForServerPath(browser, server, "/favicon.ico");
                try pumpAfterDone(browser);
                try testing.expect(!server.hasPath("/body-icon.png"));
            } else {
                try waitForServerPath(browser, server, "/body-icon.png");
                try pumpAfterDone(browser);
                try testing.expect(!server.hasPath("/favicon.ico"));
            }

            // A nested body link (here the better candidate, sizes=any) loses
            // to the head's.
            try browser.navigate(try server.url(&url_buf, "/nested-link.html"), .window);
            try waitForServerPath(browser, server, if (only_head_children) "/head-icon.png" else "/nested-icon.png");
            try pumpAfterDone(browser);
            try testing.expect(!server.hasPath(if (only_head_children) "/nested-icon.png" else "/head-icon.png"));
        }
    }.run);
}

test "the default /favicon.ico waits for the first idle point after load: none while posted messages keep the loop busy; after them it comes, and makes no resource timing entry" {
    // The user's ruling icon2-8: Chrome's timing. Blink hands the icon URLs to
    // the browser only once the load event has finished (LocalFrame::
    // UpdateFaviconURL), the browser acts once the document's onload has
    // completed (ContentFaviconDriver::DidUpdateFaviconURL) and downloads after
    // an asynchronous favicon-database lookup (FaviconHandler) - Chrome 157
    // headless started the fetch 11-15 ms after load, its entry visible about
    // 52 ms after, never at load or after a setTimeout(0) (lane icon2's probe,
    // tmp/plans/icon2-evidence/probe2/). Crane starts it at the first idle
    // period after load. Here a chain of 300 window.postMessage tasks, each
    // queuing the next on the posted message task source, keeps a task
    // runnable from the load event on, so no idle period starts until the
    // last has made its synchronous request; a fetch queued in the task right
    // after load (the old timing) would go out in the middle of the chain.
    // Neither due timers (they run ahead of the queued tasks) nor a
    // MessageChannel chain (an idle period can start while a port message
    // waits in the loop's cross-thread sink - lane idleattr1's, reported by
    // lane icon2) tells the two timings apart. The fetch makes no resource
    // timing entry (the user's ruling icon2-12, the spec's: its request has no
    // initiator type), so the server's request order is the proof of the
    // timing: the chain's last request comes first.
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{
                    .path = "/idle-posted.html",
                    .body =
                    \\<!doctype html>
                    \\<head><title>idle posted</title></head>
                    \\<script>
                    \\globalThis.__markerDone = false;
                    \\window.addEventListener('load', () => {
                    \\  let n = 0;
                    \\  window.addEventListener('message', () => {
                    \\    if (++n < 300) { window.postMessage(n, '*'); return; }
                    \\    const x = new XMLHttpRequest();
                    \\    x.open('GET', '/after-posted', false);
                    \\    x.send();
                    \\    globalThis.__markerDone = true;
                    \\  });
                    \\  window.postMessage(0, '*');
                    \\});
                    \\</script>
                    \\<p>idle posted</p>
                    ,
                },
                .{ .path = "/after-posted", .content_type = "text/plain", .body = "ok" },
                .{ .path = "/favicon.ico", .content_type = "image/x-icon", .body = png_bytes },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();

            const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();
            var url_buf: [128]u8 = undefined;
            try browser.navigate(try server.url(&url_buf, "/idle-posted.html"), .window);
            const ctx = browser.current_context orelse return error.NoPage;

            try waitForJsTrue(browser, ctx, "globalThis.__markerDone === true");
            try waitForServerPath(browser, server, "/favicon.ico");
            // The fetch began only after the chain: the server heard the last
            // message's synchronous request first.
            const marker = server.indexOfPath("/after-posted") orelse return error.MissingMarker;
            const favicon = server.indexOfPath("/favicon.ico") orelse return error.MissingFavicon;
            if (marker >= favicon) {
                std.debug.print("the server heard /favicon.ico at {d}, the chain's last request at {d}\n", .{ favicon, marker });
                return error.FaviconBeforeTheChainEnded;
            }
            // And it makes no resource timing entry (the user's ruling
            // icon2-12), read once the fetch has ended - its icon load
            // released - and the loop has run on.
            try waitForIconLoadsGone(browser, ctx);
            try pumpAfterDone(browser);
            const entries = try ctx.evaluateScriptToString(
                "JSON.stringify(performance.getEntriesByType('resource').filter(e => e.name.endsWith('/favicon.ico')).map(e => e.initiatorType))",
                testing.allocator,
            );
            defer testing.allocator.free(entries);
            try testing.expectEqualStrings("[]", entries);
        }
    }.run);
}

/// How many icon loads `ctx`'s realm keeps: html.icon_loading's records of a
/// fetch in flight, a task queued, or a default /favicon.ico waiting for its
/// idle point (the realm's `icon_loads` list).
fn iconLoadsIn(ctx: *browser_mod.Context) usize {
    const realm = ctx.realm orelse return 0;
    return realm.objects(.icon_loads).items.len;
}

/// Runs the loop until `ctx`'s realm keeps no icon load: every icon fetch of
/// its documents has ended and its load is released.
fn waitForIconLoadsGone(browser: *browser_mod.Browser, ctx: *browser_mod.Context) !void {
    for (0..400) |_| {
        if (iconLoadsIn(ctx) == 0) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOutWaitingForIconLoads;
}

/// A page that, from its load event on, keeps a window.postMessage task
/// runnable until the test sets `__stop`: the loop starts no idle period
/// meanwhile (the icon2-8 test above says why a posted-message chain).
const busy_after_load_page =
    \\<!doctype html><head><title>busy</title></head><script>
    \\globalThis.__n = 0; globalThis.__stop = false;
    \\addEventListener('load', () => {
    \\  addEventListener('message', () => { ++globalThis.__n; if (!globalThis.__stop) postMessage(0, '*'); });
    \\  postMessage(0, '*');
    \\});
    \\</script><p>busy</p>
;

test "only an HTTP(S) document waits for the default /favicon.ico: a data: document keeps no icon load once its icons are chosen" {
    // HTML 4.6.8.9: "In the absence of a link with the icon keyword, for
    // Document objects whose URL's scheme is an HTTP(S) scheme, user agents
    // may instead run these steps in parallel" - the default /favicon.ico. A
    // document of any other scheme has no default icon, so once its icons are
    // chosen (the task after load) nothing of it waits: a load kept waiting
    // for an idle point it would only find nothing to fetch at lived on
    // until then, or past its realm's end when that came first.
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{ .path = "/busy.html", .body = busy_after_load_page },
                .{ .path = "/favicon.ico", .content_type = "image/x-icon", .body = png_bytes },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();
            var url_buf: [128]u8 = undefined;

            // HTTP: the default /favicon.ico waits for the first idle point
            // after load, which the chain holds off (the user's ruling icon2-8).
            {
                const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
                defer browser.deinit();
                try browser.navigate(try server.url(&url_buf, "/busy.html"), .window);
                const ctx = browser.current_context orelse return error.NoPage;
                try waitForJsTrue(browser, ctx, "globalThis.__n > 20");
                try testing.expectEqual(@as(usize, 1), iconLoadsIn(ctx));
                try testing.expect(!server.hasPath("/favicon.ico"));
                try ctx.runScript("globalThis.__stop = true;");
                try waitForServerPath(browser, server, "/favicon.ico");
            }

            // data: the same page keeps no icon load: nothing waits.
            {
                const url = "data:text/html," ++ busy_after_load_page;
                const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
                defer browser.deinit();
                try browser.navigate(url, .window);
                const ctx = browser.current_context orelse return error.NoPage;
                try waitForJsTrue(browser, ctx, "globalThis.__n > 20");
                try testing.expectEqual(@as(usize, 0), iconLoadsIn(ctx));
                try ctx.runScript("globalThis.__stop = true;");
                try pumpAfterDone(browser);
            }
            try testing.expectEqual(@as(usize, 1), server.countPath("/favicon.ico"));
        }
    }.run);
}

/// The Browser's one open top-level browsing context besides its page's: the
/// popup a test opened.
fn popupOf(browser: *browser_mod.Browser) ?*html.BrowsingContext {
    const realm = browser.getRealm() orelse return null;
    const navigables = dom.browser_state.navigablesOf(realm) orelse return null;
    const record = realm.getRealm() orelse return null;
    const page_window: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    const page_bc = dom.browser_state.browsingContextOf(page_window);
    for (navigables.contexts()) |bc| {
        if (bc.parent != null or bc.orphaned or bc.is_closed) continue;
        if (page_bc != null and bc == page_bc.?) continue;
        return bc;
    }
    return null;
}

/// The realm of `bc`'s active Window.
fn activeRealmOf(bc: *html.BrowsingContext) ?runtime.Context {
    const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return null));
    return window.ctx;
}

fn ignoreScriptError(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

/// `source` evaluated in `realm`, ToString'd: owned by testing.allocator.
fn evaluateIn(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = ignoreScriptError });
}

/// Turn `browser`'s loop until `source`, evaluated in the realm the popup
/// shows, is "true": the popup's browsing context.
fn waitForPopupTrue(browser: *browser_mod.Browser, source: []const u8) !*html.BrowsingContext {
    for (0..500) |_| {
        if (popupOf(browser)) |bc| if (activeRealmOf(bc)) |realm| {
            const answer = try evaluateIn(realm, source);
            defer testing.allocator.free(answer);
            if (std.mem.eql(u8, answer, "true")) return bc;
        };
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOutWaitingForPopup;
}

test "a page the back/forward cache keeps while its default /favicon.ico waits for its idle point lets its icon load go when the cache evicts it" {
    // A traversal aborts nothing (HTML "apply the history step" has no "abort
    // a document"), so a page that history.back() leaves while its default
    // /favicon.ico still waits for the first idle point after its load (the
    // user's ruling icon2-8) is kept in the back/forward cache with its icon
    // load. When the cache evicts the page, HTML "destroy a document" step 2
    // aborts it ("cancel any instances of the fetch algorithm in the context
    // of document") before its realm ends. Without that step the icon load
    // stayed in the ended realm's list until the Browser's end: A/B #3's
    // bug-finding heap leak (one 96 B block made in onDocumentLoaded), in the
    // runner that had run fetch/fetch-later/activate-after.https.window.js,
    // whose noopener popup is navigated and sent back "so that BFCache will
    // work".
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{ .path = "/host.html", .body = "<!doctype html><head><link rel=icon href='data:,'></head><p>host</p>" },
                .{ .path = "/a.html", .body = "<!doctype html><head><link rel=icon href='data:,'></head><p>a</p>" },
                .{ .path = "/b.html", .body = busy_after_load_page },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();
            var url_buf: [128]u8 = undefined;

            var leaked: usize = 0;
            {
                const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
                defer browser.deinit();
                try browser.navigate(try server.url(&url_buf, "/host.html"), .window);
                const page = browser.current_context orelse return error.NoPage;
                try waitForJsTrue(browser, page, "document.readyState === 'complete'");

                // A noopener popup - alone in its browsing context group, as a
                // kept page must be - at /a.html, navigated to /b.html: A is
                // kept, and B loads, its default /favicon.ico waiting for an
                // idle point that B's posted-message chain holds off.
                try page.runScript("window.open('/a.html', '_blank', 'noopener');");
                const popup = try waitForPopupTrue(browser, "location.pathname === '/a.html' && document.readyState === 'complete'");
                testing.allocator.free(try evaluateIn(activeRealmOf(popup).?, "location.href = '/b.html'; 'navigating'"));
                _ = try waitForPopupTrue(browser, "location.pathname === '/b.html' && globalThis.__n > 20");
                const realm_b = activeRealmOf(popup).?;
                try testing.expectEqual(@as(usize, 1), realm_b.objects(.icon_loads).items.len);

                // Back to A: B is kept, and its icon load with it.
                testing.allocator.free(try evaluateIn(realm_b, "history.back(); 'traversing'"));
                _ = try waitForPopupTrue(browser, "location.pathname === '/a.html'");
                const cache = browser.scope.existing(browser_mod.back_forward_cache.BackForwardCache) orelse return error.NoBackForwardCache;
                try testing.expectEqual(@as(usize, 1), cache.count());
                try testing.expectEqual(@as(usize, 1), realm_b.objects(.icon_loads).items.len);

                // The cache lets B go, as the next navigation of the Browser's
                // page does (Browser.navigate): its document is destroyed, its
                // icon load ending with its fetches, before its realm ends.
                browser_mod.back_forward_cache.evictAllIn(browser.scope);
                try pumpAfterDone(browser);
                try testing.expectEqual(@as(usize, 0), cache.count());
                try testing.expectEqual(@as(usize, 0), realm_b.objects(.icon_loads).items.len);

                // And nothing of it is left at the Browser's end.
                browser.scope.heap_leak_count_out = &leaked;
            }
            try testing.expectEqual(@as(usize, 0), leaked);
            // B never reached its idle point: nothing asked for /favicon.ico.
            try testing.expect(!server.hasPath("/favicon.ico"));
        }
    }.run);
}

test "a page the back/forward cache keeps with an XMLHttpRequest in flight has nothing of the request left once the cache evicts it" {
    // Lane nav4's case (tests/html/nav4_inflight_fetch_bfcache_test.zig): the
    // navigation's "abort a document" leaves an XMLHttpRequest in flight
    // (XMLHttpRequest.zig prepareNavigationDocumentAbort), the page is kept,
    // and the request ends as the page is stored, its network error waiting
    // with the page (Safari's behaviour). The page then leaves the cache for
    // good: "destroy a document" - its fetches aborted (step 2), its tasks
    // removed (step 5) - and nothing of the request outlives the realm.
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{ .path = "/host.html", .body = "<!doctype html><head><link rel=icon href='data:,'></head><p>host</p>" },
                .{
                    .path = "/xhr.html",
                    .body = "<!doctype html><head><link rel=icon href='data:,'></head><script>" ++
                        "var events = [];" ++
                        "function go() { const x = new XMLHttpRequest(); x.open('GET', '/held.txt');" ++
                        " for (const type of ['load', 'error', 'abort', 'loadend']) x.addEventListener(type, () => events.push(type));" ++
                        " x.send(); }" ++
                        "</script><p>xhr</p>",
                },
                .{ .path = "/b.html", .body = "<!doctype html><head><link rel=icon href='data:,'></head><p>b</p>" },
                .{ .path = "/held.txt", .content_type = "text/plain", .body = "held", .hold = true },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();
            var url_buf: [128]u8 = undefined;

            var leaked: usize = 0;
            {
                const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
                defer browser.deinit();
                try browser.navigate(try server.url(&url_buf, "/host.html"), .window);
                const page = browser.current_context orelse return error.NoPage;
                try waitForJsTrue(browser, page, "document.readyState === 'complete'");

                try page.runScript("window.open('/xhr.html', '_blank', 'noopener');");
                const popup = try waitForPopupTrue(browser, "location.pathname === '/xhr.html' && document.readyState === 'complete'");
                const realm_x = activeRealmOf(popup).?;
                testing.allocator.free(try evaluateIn(realm_x, "go(); 'sent'"));
                try waitForServerPath(browser, server, "/held.txt");
                try testing.expectEqual(@as(usize, 1), realm_x.objects(.xhr_fetches).items.len);

                // Left for /b.html with the request in flight: kept.
                testing.allocator.free(try evaluateIn(realm_x, "location.href = '/b.html'; 'navigating'"));
                _ = try waitForPopupTrue(browser, "location.pathname === '/b.html' && document.readyState === 'complete'");
                const cache = browser.scope.existing(browser_mod.back_forward_cache.BackForwardCache) orelse return error.NoBackForwardCache;
                try testing.expectEqual(@as(usize, 1), cache.count());

                // Evicted: nothing of the request is left in its realm.
                browser_mod.back_forward_cache.evictAllIn(browser.scope);
                try pumpAfterDone(browser);
                try testing.expectEqual(@as(usize, 0), cache.count());
                try testing.expectEqual(@as(usize, 0), realm_x.objects(.xhr_fetches).items.len);

                browser.scope.heap_leak_count_out = &leaked;
            }
            try testing.expectEqual(@as(usize, 0), leaked);
        }
    }.run);
}

test "a page the back/forward cache keeps with an image load in flight lets the image go when the cache evicts it" {
    // [ruling icon2-10] for every fetch owner, not only icons: a page that
    // history.back() leaves with an <img>'s "update the image data" in flight
    // is kept with it - a traversal aborts nothing, and images have no store
    // step. The update holds its element (HTMLImageElement's load_ref) until
    // it ends. When the cache evicts the page, "destroy a document" step 2
    // aborts it, which ends the update and lets the element go. Without that
    // step the hold outlived the page's realm - the fetch's `gone` frees its
    // record, not the hold - and the agent's end found the element's tree
    // alive (refcount_teardown.agentEnded logs it: an error, which fails this
    // test), as frames' documents did at a Browser's end before lane wr7
    // (tests/html/wr7_browser_end_destroys_documents_test.zig).
    try onFreshThread(struct {
        fn run() !void {
            const routes = [_]Route{
                .{ .path = "/host.html", .body = "<!doctype html><head><link rel=icon href='data:,'></head><p>host</p>" },
                .{ .path = "/a.html", .body = "<!doctype html><head><link rel=icon href='data:,'></head><p>a</p>" },
                .{ .path = "/img.html", .body = "<!doctype html><head><link rel=icon href='data:,'></head><p>img</p>" },
                // Answered only as the server stops, after the Browser ended:
                // the image's fetch is in flight for the whole test.
                .{ .path = "/held.png", .content_type = "image/png", .body = png_bytes, .hold = true },
            };
            const server = try Server.start(testing.allocator, &routes);
            defer server.stop();
            var url_buf: [128]u8 = undefined;

            const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
            defer browser.deinit();
            try browser.navigate(try server.url(&url_buf, "/host.html"), .window);
            const page = browser.current_context orelse return error.NoPage;
            try waitForJsTrue(browser, page, "document.readyState === 'complete'");

            // A noopener popup at /a.html, navigated to /img.html (A is kept),
            // whose image update starts after its load and stays in flight.
            try page.runScript("window.open('/a.html', '_blank', 'noopener');");
            const popup = try waitForPopupTrue(browser, "location.pathname === '/a.html' && document.readyState === 'complete'");
            testing.allocator.free(try evaluateIn(activeRealmOf(popup).?, "location.href = '/img.html'; 'navigating'"));
            _ = try waitForPopupTrue(browser, "location.pathname === '/img.html' && document.readyState === 'complete'");
            const realm_img = activeRealmOf(popup).?;
            testing.allocator.free(try evaluateIn(realm_img, "document.body.append(Object.assign(document.createElement('img'), { src: '/held.png' })); 'inserted'"));
            try waitForServerPath(browser, server, "/held.png");

            // Back to A: the image's page is kept with its update in flight.
            testing.allocator.free(try evaluateIn(realm_img, "history.back(); 'traversing'"));
            _ = try waitForPopupTrue(browser, "location.pathname === '/a.html'");
            const cache = browser.scope.existing(browser_mod.back_forward_cache.BackForwardCache) orelse return error.NoBackForwardCache;
            try testing.expectEqual(@as(usize, 1), cache.count());

            // Evicted: the page is destroyed and its update aborted, so the
            // element is let go before the page's realm ends. The Browser's
            // end (the defer above) then finds nothing of it alive.
            browser_mod.back_forward_cache.evictAllIn(browser.scope);
            try pumpAfterDone(browser);
            try testing.expectEqual(@as(usize, 0), cache.count());
        }
    }.run);
}
