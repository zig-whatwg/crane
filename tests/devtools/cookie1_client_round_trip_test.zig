//! Lane cookie1 (GH #229): Puppeteer's and Playwright's cookie APIs, replayed
//! as raw CDP in the order and with the params each sends (the way
//! cdpr_puppeteer_replay_test.zig and cdpr_playwright_replay_test.zig replay
//! their sessions), each round trip checked end to end:
//! - Puppeteer 25.11.0 (puppeteer-core lib/esm/puppeteer/cdp/Page.js
//!   cookies / setCookie / deleteCookie; cdp/BrowserContext.js cookies /
//!   setCookie; api/BrowserContext.js deleteCookie, which sets the cookie
//!   again with expires 1): page.setCookie deletes first - by the page's URL,
//!   then in the page's partition - then Network.setCookies; page.cookies is
//!   Network.getCookies of the page's URL; browser.cookies and setCookie are
//!   Storage.* with no browserContextId for the default context;
//! - Playwright 1.64.1 (playwright-core lib/server/chromium/crBrowser.js
//!   doGetCookies / addCookies / doClearCookies, and lib/server/
//!   browserContext.js clearCookies and rewriteCookies): a context's
//!   addCookies is Storage.setCookies with url, domain, path and secure all
//!   given; cookies is Storage.getCookies; clearCookies with a filter reads
//!   the cookies and sets each again with expires 0 and sameSite "Lax" (its
//!   default for a cookie with none); clearCookies alone is
//!   Storage.clearCookies.
//!
//! CRANE_CDP_TRACE_CHROME_PORT=<port> drives Chrome for Testing 157 instead
//! (see cookie1_cdp_cookies_test.zig).

const std = @import("std");
const testing = std.testing;
const Allocator = std.mem.Allocator;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// A loopback site of one page.
const Site = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),

    fn start(allocator: Allocator) !*Site {
        const self = try allocator.create(Site);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
        return self;
    }

    fn stop(self: *Site) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        self.allocator.destroy(self);
    }

    fn serve(self: *Site) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const thread = std.Thread.spawn(.{}, answer, .{ self, stream }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(testing.io);
                continue;
            };
            thread.detach();
        }
    }

    fn answer(self: *Site, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(testing.io);
        var input: [4096]u8 = undefined;
        var reader = stream.reader(testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) reader.interface.fillMore() catch return;
        const body = "<!doctype html><title>page</title><p>page";
        var output: [512]u8 = undefined;
        var writer = stream.writer(testing.io, &output);
        writer.interface.print("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n{s}", .{ body.len, body }) catch return;
        writer.interface.flush() catch {};
    }
};

fn browserPath(allocator: Allocator, port: u16) ![]u8 {
    var version = try cdp.httpGet(allocator, port, "/json/version", &.{"Host: 127.0.0.1"});
    defer version.deinit();
    const parsed = try std.json.parseFromSlice(std.json.Value, allocator, version.body, .{});
    defer parsed.deinit();
    const ws = parsed.value.object.get("webSocketDebuggerUrl").?.string;
    return allocator.dupe(u8, ws[std.mem.indexOf(u8, ws, "/devtools/").?..]);
}

/// A Browser and the remote end on it (or Chrome), a browser-target client,
/// and a page session on the first tab at the site's page.
const Fixture = struct {
    allocator: Allocator,
    arena: Allocator,
    host: ?*browser_mod.BrowserHost = null,
    server: ?*devtools.Server = null,
    client: *cdp.Client,
    session: []const u8 = "",
    page_url: []const u8 = "",

    fn start(allocator: Allocator, arena: Allocator, site: *Site) !Fixture {
        var self: Fixture = blk: {
            if (std.c.getenv("CRANE_CDP_TRACE_CHROME_PORT")) |port_text| {
                const port = try std.fmt.parseInt(u16, std.mem.span(port_text), 10);
                const path = try browserPath(allocator, port);
                defer allocator.free(path);
                const client = try cdp.Client.openWebSocket(allocator, port, path, null);
                break :blk .{ .allocator = allocator, .arena = arena, .client = client };
            }
            const host = try browser_mod.BrowserHost.start(allocator, .{});
            errdefer host.stop();
            _ = try host.createTab(.{});
            const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
            errdefer server.stop();
            const path = try browserPath(allocator, server.port);
            defer allocator.free(path);
            const client = try cdp.Client.openWebSocket(allocator, server.port, path, null);
            break :blk .{ .allocator = allocator, .arena = arena, .host = host, .server = server, .client = client };
        };
        errdefer self.stop();
        if (self.client.upgrade_status != 101) return error.UpgradeRefused;
        (try self.client.call("Storage.clearCookies", "{}", "")).deinit();
        const targets = try self.client.call("Target.getTargets", "{}", "");
        defer targets.deinit();
        var target_id: []const u8 = "";
        for (cdp.at(targets.value, "result.targetInfos").?.array.items) |info| {
            if (std.mem.eql(u8, cdp.stringAt(info, "type").?, "page")) target_id = try arena.dupe(u8, cdp.stringAt(info, "targetId").?);
        }
        const attached = try self.client.call("Target.attachToTarget", try std.fmt.allocPrint(arena, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target_id}), "");
        defer attached.deinit();
        self.session = try arena.dupe(u8, cdp.stringAt(attached.value, "result.sessionId").?);
        (try self.client.call("Page.enable", "{}", self.session)).deinit();
        self.page_url = try std.fmt.allocPrint(arena, "http://127.0.0.1:{d}/page.html", .{site.listener.port()});
        _ = self.client.dropQueued("Page.loadEventFired");
        (try self.client.call("Page.navigate", try std.fmt.allocPrint(arena, "{{\"url\":\"{s}\"}}", .{self.page_url}), self.session)).deinit();
        (try self.client.waitEventOn("Page.loadEventFired", self.session)).deinit();
        return self;
    }

    fn stop(self: Fixture) void {
        self.client.close();
        if (self.server) |s| s.stop();
        if (self.host) |h| h.stop();
    }

    /// Send, and fail the test on an error answer; the result, OWNED.
    fn ok(self: *Fixture, method: []const u8, params: []const u8, session: []const u8) !std.json.Parsed(std.json.Value) {
        const answer = try self.client.call(method, params, session);
        if (cdp.at(answer.value, "error")) |e| {
            std.debug.print("{s} {s}: {s}\n", .{ method, params, cdp.stringAt(e, "message") orelse "" });
            answer.deinit();
            return error.CommandFailed;
        }
        return answer;
    }

    /// "name=value domain path [secure] [httpOnly]" of each cookie in
    /// `answer`'s result, sorted, joined by " | ".
    fn names(self: *Fixture, answer: std.json.Value) ![]const u8 {
        var list: std.ArrayList([]const u8) = .empty;
        for (cdp.at(answer, "result.cookies").?.array.items) |c| {
            const o = c.object;
            try list.append(self.arena, try std.fmt.allocPrint(self.arena, "{s}={s} {s} {s}{s}{s}", .{
                o.get("name").?.string,                        o.get("value").?.string,                           o.get("domain").?.string, o.get("path").?.string,
                if (o.get("secure").?.bool) " secure" else "", if (o.get("httpOnly").?.bool) " httpOnly" else "",
            }));
        }
        std.mem.sort([]const u8, list.items, {}, struct {
            fn less(_: void, a: []const u8, b: []const u8) bool {
                return std.mem.lessThan(u8, a, b);
            }
        }.less);
        return std.mem.join(self.arena, " | ", list.items);
    }
};

test "Puppeteer's page.setCookie, page.cookies, page.deleteCookie and browser.cookies, setCookie, deleteCookie round trip" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    var fx = try Fixture.start(allocator, arena, site);
    defer fx.stop();
    const s = fx.session;
    const page = fx.page_url;

    // page.setCookie({name: 'a', value: '1'}): the page's URL is the
    // cookie's url; it is deleted first, unpartitioned then in the page's
    // partition (url.origin without its port), then set.
    const delete_a = try std.fmt.allocPrint(arena, "{{\"name\":\"a\",\"value\":\"1\",\"url\":\"{s}\"}}", .{page});
    const delete_a_partition = try std.fmt.allocPrint(arena, "{{\"name\":\"a\",\"value\":\"1\",\"url\":\"{s}\",\"partitionKey\":{{\"topLevelSite\":\"http://127.0.0.1\",\"hasCrossSiteAncestor\":false}}}}", .{page});
    (try fx.ok("Network.deleteCookies", delete_a, s)).deinit();
    (try fx.ok("Network.deleteCookies", delete_a_partition, s)).deinit();
    (try fx.ok("Network.setCookies", try std.fmt.allocPrint(arena, "{{\"cookies\":[{{\"name\":\"a\",\"value\":\"1\",\"url\":\"{s}\"}}]}}", .{page}), s)).deinit();

    // page.cookies(): Network.getCookies of the page's URL.
    const page_cookies_params = try std.fmt.allocPrint(arena, "{{\"urls\":[\"{s}\"]}}", .{page});
    {
        const got = try fx.ok("Network.getCookies", page_cookies_params, s);
        defer got.deinit();
        try testing.expectEqualStrings("a=1 127.0.0.1 /", try fx.names(got.value));
        // The page reads it.
        const read = try fx.ok("Runtime.evaluate", "{\"expression\":\"document.cookie\",\"returnByValue\":true}", s);
        defer read.deinit();
        try testing.expectEqualStrings("a=1", cdp.stringAt(read.value, "result.result.value").?);
    }

    // browser.setCookie({name: 'b', value: '2', domain: '127.0.0.1', path: '/'})
    // and browser.cookies(): the default context, no browserContextId.
    (try fx.ok("Storage.setCookies", "{\"cookies\":[{\"name\":\"b\",\"value\":\"2\",\"domain\":\"127.0.0.1\",\"path\":\"/\"}]}", "")).deinit();
    var b_cookie: []const u8 = "";
    {
        const got = try fx.ok("Storage.getCookies", "{}", "");
        defer got.deinit();
        try testing.expectEqualStrings("a=1 127.0.0.1 / | b=2 127.0.0.1 /", try fx.names(got.value));
        for (cdp.at(got.value, "result.cookies").?.array.items) |c| {
            if (!std.mem.eql(u8, c.object.get("name").?.string, "b")) continue;
            // browser.deleteCookie(cookie): the whole Cookie object back,
            // with expires 1.
            var out: std.Io.Writer.Allocating = .init(arena);
            var json: std.json.Stringify = .{ .writer = &out.writer };
            try json.beginObject();
            var fields = c.object.iterator();
            while (fields.next()) |field| {
                try json.objectField(field.key_ptr.*);
                if (std.mem.eql(u8, field.key_ptr.*, "expires")) try json.write(1) else try json.write(field.value_ptr.*);
            }
            try json.endObject();
            b_cookie = out.written();
        }
    }
    (try fx.ok("Storage.setCookies", try std.fmt.allocPrint(arena, "{{\"cookies\":[{s}]}}", .{b_cookie}), "")).deinit();

    // page.deleteCookie({name: 'a'}).
    (try fx.ok("Network.deleteCookies", try std.fmt.allocPrint(arena, "{{\"name\":\"a\",\"url\":\"{s}\"}}", .{page}), s)).deinit();
    (try fx.ok("Network.deleteCookies", try std.fmt.allocPrint(arena, "{{\"name\":\"a\",\"url\":\"{s}\",\"partitionKey\":{{\"topLevelSite\":\"http://127.0.0.1\",\"hasCrossSiteAncestor\":false}}}}", .{page}), s)).deinit();
    {
        const got = try fx.ok("Storage.getCookies", "{}", "");
        defer got.deinit();
        try testing.expectEqualStrings("", try fx.names(got.value));
    }
}

test "Playwright's context.addCookies, cookies and clearCookies (filtered and whole) round trip in a context of its own" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    var fx = try Fixture.start(allocator, arena, site);
    defer fx.stop();

    // browser.newContext(): a context of its own, disposed on detach.
    const created = try fx.ok("Target.createBrowserContext", "{\"disposeOnDetach\":true}", "");
    defer created.deinit();
    const context = try arena.dupe(u8, cdp.stringAt(created.value, "result.browserContextId").?);
    const url = try std.fmt.allocPrint(arena, "http://127.0.0.1:{d}/dir/page", .{site.listener.port()});

    // context.addCookies([{name: 'c', value: '3', url}, {name: 'e', value:
    // '5', domain: 'a.test', path: '/', httpOnly: true, secure: true,
    // sameSite: 'Strict'}]): rewriteCookies gives a url's cookie its
    // hostname, its path up to the last "/" and secure from its scheme, and
    // toChromiumCookie sends them all.
    (try fx.ok("Storage.setCookies", try std.fmt.allocPrint(arena, "{{\"cookies\":[{{\"name\":\"c\",\"value\":\"3\",\"url\":\"{s}\",\"domain\":\"127.0.0.1\",\"path\":\"/dir/\",\"secure\":false}},{{\"name\":\"e\",\"value\":\"5\",\"domain\":\"a.test\",\"path\":\"/\",\"httpOnly\":true,\"secure\":true,\"sameSite\":\"Strict\"}}],\"browserContextId\":\"{s}\"}}", .{ url, context }), "")).deinit();
    const get_params = try std.fmt.allocPrint(arena, "{{\"browserContextId\":\"{s}\"}}", .{context});
    var c_cookie: []const u8 = "";
    {
        const got = try fx.ok("Storage.getCookies", get_params, "");
        defer got.deinit();
        try testing.expectEqualStrings("c=3 127.0.0.1 /dir/ | e=5 a.test / secure httpOnly", try fx.names(got.value));
        // The default context has none of them.
        const default = try fx.ok("Storage.getCookies", "{}", "");
        defer default.deinit();
        try testing.expectEqualStrings("", try fx.names(default.value));
        for (cdp.at(got.value, "result.cookies").?.array.items) |c| {
            if (!std.mem.eql(u8, c.object.get("name").?.string, "c")) continue;
            const o = c.object;
            // clearCookies({name: 'c'}): doGetCookies' copy (sameSite
            // "Lax" when it has none) set again with expires 0.
            c_cookie = try std.fmt.allocPrint(arena, "{{\"name\":\"c\",\"value\":\"3\",\"domain\":\"{s}\",\"path\":\"{s}\",\"expires\":0,\"httpOnly\":{},\"secure\":{},\"sameSite\":\"{s}\"}}", .{
                o.get("domain").?.string, o.get("path").?.string, o.get("httpOnly").?.bool, o.get("secure").?.bool, if (o.get("sameSite")) |v| v.string else "Lax",
            });
        }
    }
    (try fx.ok("Storage.setCookies", try std.fmt.allocPrint(arena, "{{\"cookies\":[{s}],\"browserContextId\":\"{s}\"}}", .{ c_cookie, context }), "")).deinit();
    {
        const got = try fx.ok("Storage.getCookies", get_params, "");
        defer got.deinit();
        try testing.expectEqualStrings("e=5 a.test / secure httpOnly", try fx.names(got.value));
    }
    // clearCookies(): every cookie of the context.
    (try fx.ok("Storage.clearCookies", get_params, "")).deinit();
    {
        const got = try fx.ok("Storage.getCookies", get_params, "");
        defer got.deinit();
        try testing.expectEqualStrings("", try fx.names(got.value));
    }
    (try fx.ok("Target.disposeBrowserContext", get_params, "")).deinit();
}
