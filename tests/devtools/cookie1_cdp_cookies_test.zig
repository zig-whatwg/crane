//! Lane cookie1 (GH #229): the CDP cookie commands as Chrome for Testing
//! 157.0.8103.78 answers them - Network.getCookies, getAllCookies, setCookie,
//! setCookies, deleteCookies and clearBrowserCookies on a page session, and
//! Storage.getCookies, setCookies and clearCookies on the browser session
//! (browserContextId) and a page's - over raw CDP, with Chrome's answers:
//! the probe tmp/probes/cookie1/probe1.mjs (result-probe1-chrome-1.txt) and
//! this test run against Chrome (below). Crane's implementation:
//! src/devtools/cookies.zig, domains/network.zig, domains/storage.zig.
//!
//! COMPARING with Chrome: run Chrome for Testing 157 with
//! `--headless=new --remote-debugging-port=<port> --user-data-dir=<empty dir> about:blank`
//! and this test with CRANE_CDP_TRACE_CHROME_PORT=<port>: it drives that
//! Chrome instead, and holds it to `Line.chrome` where Chrome's answer is not
//! Crane's - each such line names the ruling or issue it follows.
//! CRANE_CDP_TRACE_VERBOSE prints every line. The hosts a.test, b.test and
//! their kin are never fetched: only the jar sees them. Pages load from
//! 127.0.0.1 and localhost (the loopback site below).

const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const Allocator = std.mem.Allocator;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

fn verbose() bool {
    return std.c.getenv("CRANE_CDP_TRACE_VERBOSE") != null;
}

/// The loopback site: pages, one setting cookies by Set-Cookie, one with a
/// frame on the other loopback host.
const Site = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),

    const set_cookie_headers = [_][]const u8{
        "hs=1",
        "hp=3; Path=/sub",
        "hm=4; Max-Age=3600",
        "hh=6; HttpOnly",
        "hst=7; SameSite=Strict",
        "hl=8; SameSite=Lax",
        "hn=9; SameSite=None",
        "hpr=10; Priority=High",
        "hsec=11; Secure",
    };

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

    fn port(self: *const Site) u16 {
        return self.listener.port();
    }

    fn serve(self: *Site) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const thread = std.Thread.spawn(.{}, answerAndClose, .{ self, stream }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(testing.io);
                continue;
            };
            thread.detach();
        }
    }

    fn answerAndClose(self: *Site, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(testing.io);
        self.answer(stream) catch {};
    }

    fn answer(self: *Site, stream: std.Io.net.Stream) !void {
        var input: [8192]u8 = undefined;
        var reader = stream.reader(testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const target = parts.next() orelse return;
        const path = if (std.mem.indexOfScalar(u8, target, '?')) |q| target[0..q] else target;
        var body_buffer: [512]u8 = undefined;
        var cookies_buffer: [1024]u8 = undefined;
        var extra: []const u8 = "";
        const body: []const u8 = if (std.mem.eql(u8, path, "/set.html")) blk: {
            var w: std.Io.Writer = .fixed(&cookies_buffer);
            for (set_cookie_headers) |h| try w.print("Set-Cookie: {s}\r\n", .{h});
            extra = w.buffered();
            break :blk "<!doctype html><title>set</title><p>set";
        } else if (std.mem.eql(u8, path, "/frames.html"))
            try std.fmt.bufPrint(&body_buffer, "<!doctype html><title>frames</title><iframe src=\"http://localhost:{d}/frame.html\"></iframe>", .{self.port()})
        else if (std.mem.eql(u8, path, "/frame.html"))
            "<!doctype html><title>frame</title><p>frame"
        else
            "<!doctype html><title>page</title><p>page";
        var output: [4096]u8 = undefined;
        var writer = stream.writer(testing.io, &output);
        const out = &writer.interface;
        try out.print("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\n{s}Connection: close\r\n\r\n", .{ body.len, extra });
        try out.writeAll(body);
        try out.flush();
    }
};

/// The browser target's WebSocket path on `port` (/json/version).
fn browserPath(allocator: Allocator, port: u16) ![]u8 {
    var version = try cdp.httpGet(allocator, port, "/json/version", &.{"Host: 127.0.0.1"});
    defer version.deinit();
    const parsed = try std.json.parseFromSlice(std.json.Value, allocator, version.body, .{});
    defer parsed.deinit();
    const ws = parsed.value.object.get("webSocketDebuggerUrl").?.string;
    return allocator.dupe(u8, ws[std.mem.indexOf(u8, ws, "/devtools/").?..]);
}

/// One expected line: Crane's answer, and Chrome's where it differs.
const Line = struct {
    crane: []const u8,
    chrome: ?[]const u8 = null,
};

/// The commands sent and their answers, as lines.
const Probe = struct {
    allocator: Allocator,
    arena: Allocator,
    client: *cdp.Client,
    site: *Site,
    /// The page session.
    session: []const u8 = "",
    /// The wall clock at the start, in seconds (the page's Date.now()).
    t0: f64 = 0,
    /// A capped expiry's bracket: 400 days from the moment of the set,
    /// which the page's wall clock read just before and just after the set
    /// encloses (`cookieText` prints `e=400d` for an expiry inside it).
    capped_between: ?[2]f64 = null,
    record: std.ArrayList([]const u8) = .empty,
    chrome: bool,

    fn attach(self: *Probe) !void {
        const targets = try self.client.call("Target.getTargets", "{}", "");
        defer targets.deinit();
        var target_id: []const u8 = "";
        for (cdp.at(targets.value, "result.targetInfos").?.array.items) |info| {
            if (std.mem.eql(u8, cdp.stringAt(info, "type").?, "page")) target_id = try self.arena.dupe(u8, cdp.stringAt(info, "targetId").?);
        }
        if (target_id.len == 0) return error.NoPage;
        const attached = try self.client.call("Target.attachToTarget", try std.fmt.allocPrint(self.arena, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target_id}), "");
        defer attached.deinit();
        self.session = try self.arena.dupe(u8, cdp.stringAt(attached.value, "result.sessionId").?);
        (try self.client.call("Page.enable", "{}", self.session)).deinit();
        // Every cookie a run before left (a Chrome kept between runs).
        (try self.client.call("Storage.clearCookies", "{}", "")).deinit();
        self.t0 = try self.number(wall_now_s);
    }

    /// A number `expression` evaluates to in the page.
    fn number(self: *Probe, expression: []const u8) !f64 {
        const answer = try self.client.call("Runtime.evaluate", try std.fmt.allocPrint(self.arena, "{{\"expression\":{f},\"returnByValue\":true,\"awaitPromise\":true}}", .{std.json.fmt(expression, .{})}), self.session);
        defer answer.deinit();
        const value = cdp.at(answer.value, "result.result.value") orelse return error.NoValue;
        return switch (value) {
            .float => |f| f,
            .integer => |i| @floatFromInt(i),
            else => error.NoValue,
        };
    }

    /// The string `expression` evaluates to in the page.
    fn text(self: *Probe, expression: []const u8) ![]const u8 {
        const answer = try self.client.call("Runtime.evaluate", try std.fmt.allocPrint(self.arena, "{{\"expression\":{f},\"returnByValue\":true,\"awaitPromise\":true}}", .{std.json.fmt(expression, .{})}), self.session);
        defer answer.deinit();
        return self.arena.dupe(u8, cdp.stringAt(answer.value, "result.result.value") orelse "<none>");
    }

    /// Navigate the page to `url_format` (its "{d}" the site's port) and
    /// wait for the load.
    fn navigate(self: *Probe, comptime url_format: []const u8) !void {
        _ = self.client.dropQueued("Page.loadEventFired");
        const url = try std.fmt.allocPrint(self.arena, url_format, .{self.site.port()});
        (try self.client.call("Page.navigate", try std.fmt.allocPrint(self.arena, "{{\"url\":{f}}}", .{std.json.fmt(url, .{})}), self.session)).deinit();
        (try self.client.waitEventOn("Page.loadEventFired", self.session)).deinit();
    }

    /// Send `method` with `params` on `session` and record its answer as
    /// "<label>: <answer>".
    fn send(self: *Probe, label: []const u8, method: []const u8, params: []const u8, session: []const u8) !void {
        const answer = try self.client.call(method, params, session);
        defer answer.deinit();
        try self.add(label, try self.answerText(answer.value, false));
    }

    /// As `send`, for a cookie list whose order is no order (getCookies:
    /// Chrome's comes from a hash map): its lines sorted.
    fn sendUnordered(self: *Probe, label: []const u8, method: []const u8, params: []const u8, session: []const u8) !void {
        const answer = try self.client.call(method, params, session);
        defer answer.deinit();
        try self.add(label, try self.answerText(answer.value, true));
    }

    /// Clear the default context's cookies, send `method`, then record its
    /// answer and every cookie of the context.
    fn sendThenAll(self: *Probe, label: []const u8, method: []const u8, params: []const u8) !void {
        (try self.client.call("Network.clearBrowserCookies", "{}", self.session)).deinit();
        const answer = try self.client.call(method, params, self.session);
        defer answer.deinit();
        const all = try self.client.call("Network.getAllCookies", "{}", self.session);
        defer all.deinit();
        try self.add(label, try std.fmt.allocPrint(self.arena, "{s} => {s}", .{ try self.answerText(answer.value, false), try self.answerText(all.value, false) }));
    }

    fn add(self: *Probe, label: []const u8, answer: []const u8) !void {
        const line = try std.fmt.allocPrint(self.arena, "{s}: {s}", .{ label, answer });
        if (verbose()) std.debug.print("cookie1: {s}\n", .{line});
        try self.record.append(self.arena, line);
    }

    fn answerText(self: *Probe, message: std.json.Value, unordered: bool) ![]const u8 {
        if (cdp.at(message, "error")) |e| {
            const code = (cdp.at(e, "code") orelse std.json.Value{ .integer = 0 }).integer;
            return std.fmt.allocPrint(self.arena, "error {d} {s}", .{ code, cdp.stringAt(e, "message") orelse "" });
        }
        const result = cdp.at(message, "result") orelse return "no result";
        if (cdp.at(result, "cookies")) |list| {
            var lines: std.ArrayList([]const u8) = .empty;
            for (list.array.items) |cookie| try lines.append(self.arena, try self.cookieText(cookie));
            if (unordered) std.mem.sort([]const u8, lines.items, {}, struct {
                fn less(_: void, a: []const u8, b: []const u8) bool {
                    return std.mem.lessThan(u8, a, b);
                }
            }.less);
            if (lines.items.len == 0) return "[]";
            return std.mem.join(self.arena, " | ", lines.items);
        }
        if (cdp.at(result, "success")) |success| return if (success.bool) "success" else "success=false";
        return "ok";
    }

    /// A Network.Cookie in one line: its fields in their order, the site's
    /// port as P, a persistent expiry as minutes past t0.
    fn cookieText(self: *Probe, cookie: std.json.Value) ![]const u8 {
        var out: std.Io.Writer.Allocating = .init(self.arena);
        const w = &out.writer;
        const object = cookie.object;
        try w.print("{s}={s} d={s} p={s}", .{ object.get("name").?.string, object.get("value").?.string, object.get("domain").?.string, object.get("path").?.string });
        const expires = switch (object.get("expires").?) {
            .float => |f| f,
            .integer => |i| @as(f64, @floatFromInt(i)),
            else => -2,
        };
        if (expires == -1) {
            try w.writeAll(" e=-1");
        } else if (self.capped_between) |bracket| {
            if (expires >= bracket[0] and expires <= bracket[1]) try w.writeAll(" e=400d") else try w.print(" e={d} outside [{d}, {d}]", .{ expires, bracket[0], bracket[1] });
        } else try w.print(" e=+{d}m", .{@as(i64, @intFromFloat(@round((expires - self.t0) / 60.0)))});
        try w.print(" sz={d}", .{object.get("size").?.integer});
        if (object.get("httpOnly").?.bool) try w.writeAll(" httpOnly");
        if (object.get("secure").?.bool) try w.writeAll(" secure");
        if (object.get("session").?.bool) try w.writeAll(" session");
        if (object.get("sameSite")) |same_site| try w.print(" ss={s}", .{same_site.string});
        try w.print(" pr={s} sch={s}", .{ object.get("priority").?.string, object.get("sourceScheme").?.string });
        const port = object.get("sourcePort").?.integer;
        if (port == self.site.port()) try w.writeAll(" port=P") else try w.print(" port={d}", .{port});
        if (object.get("partitionKey")) |key| try w.print(" pk={s}/{}", .{ key.object.get("topLevelSite").?.string, key.object.get("hasCrossSiteAncestor").?.bool });
        if (object.get("partitionKeyOpaque")) |o| try w.print(" pko={}", .{o.bool});
        return out.written();
    }

    /// The keys of a Network.Cookie, in their order.
    fn keysOf(self: *Probe, cookie: std.json.Value) ![]const u8 {
        var keys: std.ArrayList([]const u8) = .empty;
        for (cookie.object.keys()) |key| try keys.append(self.arena, key);
        return std.mem.join(self.arena, ",", keys.items);
    }

    fn check(self: *Probe, comptime name: []const u8, expected: []const Line) !void {
        var lines: std.ArrayList([]const u8) = .empty;
        for (expected) |line| try lines.append(self.arena, if (self.chrome) line.chrome orelse line.crane else line.crane);
        const want = try std.mem.join(self.arena, "\n", lines.items);
        const got = try std.mem.join(self.arena, "\n", self.record.items);
        if (verbose()) std.debug.print("cookie1 " ++ name ++ ": ALL\n{s}\n", .{got});
        try testing.expectEqualStrings(want, got);
    }
};

/// A Browser with its first tab and the remote end on it, or the Chrome
/// CRANE_CDP_TRACE_CHROME_PORT names; a client of its browser target.
const Fixture = struct {
    host: ?*browser_mod.BrowserHost = null,
    server: ?*devtools.Server = null,
    client: *cdp.Client,
    chrome: bool,

    fn start(allocator: Allocator) !Fixture {
        if (std.c.getenv("CRANE_CDP_TRACE_CHROME_PORT")) |port_text| {
            const port = try std.fmt.parseInt(u16, std.mem.span(port_text), 10);
            const path = try browserPath(allocator, port);
            defer allocator.free(path);
            const client = try cdp.Client.openWebSocket(allocator, port, path, null);
            errdefer client.close();
            if (client.upgrade_status != 101) return error.UpgradeRefused;
            return .{ .client = client, .chrome = true };
        }
        const host = try browser_mod.BrowserHost.start(allocator, .{});
        errdefer host.stop();
        _ = try host.createTab(.{});
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        errdefer server.stop();
        const path = try browserPath(allocator, server.port);
        defer allocator.free(path);
        const client = try cdp.Client.openWebSocket(allocator, server.port, path, null);
        errdefer client.close();
        if (client.upgrade_status != 101) return error.UpgradeRefused;
        return .{ .host = host, .server = server, .client = client, .chrome = false };
    }

    fn stop(self: Fixture) void {
        self.client.close();
        if (self.server) |s| s.stop();
        if (self.host) |h| h.stop();
    }
};

fn run(comptime body: fn (*Probe) anyerror!void) !void {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const site = try Site.start(allocator);
    defer site.stop();
    const fixture = try Fixture.start(allocator);
    defer fixture.stop();
    var probe: Probe = .{ .allocator = allocator, .arena = arena_state.allocator(), .client = fixture.client, .site = site, .chrome = fixture.chrome };
    try probe.attach();
    try body(&probe);
}

// ============================================================================
// The Cookie object
// ============================================================================

test "the Cookie object: its fields in Chrome's order, from Set-Cookie and document.cookie, with each one's source" {
    try run(struct {
        fn body(p: *Probe) !void {
            try p.navigate("http://127.0.0.1:{d}/set.html");
            _ = try p.text("document.cookie = 'js=13'; document.cookie = 'jss=14; SameSite=Strict'; ''");
            const all = try p.client.call("Network.getAllCookies", "{}", p.session);
            defer all.deinit();
            const list = cdp.at(all.value, "result.cookies").?.array.items;
            for (list) |cookie| {
                if (std.mem.eql(u8, cookie.object.get("name").?.string, "hs")) try p.add("keys hs", try p.keysOf(cookie));
                if (std.mem.eql(u8, cookie.object.get("name").?.string, "jss")) try p.add("keys jss", try p.keysOf(cookie));
            }
            try p.add("getAllCookies", try p.answerText(all.value, false));
            try p.sendUnordered("getCookies", "Network.getCookies", "{}", p.session);
            try p.add("document.cookie", try p.text("document.cookie"));
            try p.check("cookie object", &.{
                .{ .crane = "keys hs: name,value,domain,path,expires,size,httpOnly,secure,session,priority,sourceScheme,sourcePort" },
                .{ .crane = "keys jss: name,value,domain,path,expires,size,httpOnly,secure,session,sameSite,priority,sourceScheme,sourcePort" },
                // Sorted longer path first, then creation (CookieMonster::
                // GetAllCookies' CookieSorter). Set-Cookie's Priority=High is
                // ignored ([ruling cookie1-2]). A Secure cookie from
                // http://127.0.0.1 is stored, a trustworthy origin's, by
                // both (GH #233, [ruling cookie2-1]): from https as a
                // Set-Cookie's source. SameSite=None without Secure is
                // refused by both.
                .{
                    .crane = "getAllCookies: hp=3 d=127.0.0.1 p=/sub e=-1 sz=3 session pr=Medium sch=NonSecure port=P | hs=1 d=127.0.0.1 p=/ e=-1 sz=3 session pr=Medium sch=NonSecure port=P | hm=4 d=127.0.0.1 p=/ e=+60m sz=3 pr=Medium sch=NonSecure port=P | hh=6 d=127.0.0.1 p=/ e=-1 sz=3 httpOnly session pr=Medium sch=NonSecure port=P | hst=7 d=127.0.0.1 p=/ e=-1 sz=4 session ss=Strict pr=Medium sch=NonSecure port=P | hl=8 d=127.0.0.1 p=/ e=-1 sz=3 session ss=Lax pr=Medium sch=NonSecure port=P | hpr=10 d=127.0.0.1 p=/ e=-1 sz=5 session pr=Medium sch=NonSecure port=P | hsec=11 d=127.0.0.1 p=/ e=-1 sz=6 secure session pr=Medium sch=Secure port=P | js=13 d=127.0.0.1 p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=P | jss=14 d=127.0.0.1 p=/ e=-1 sz=5 session ss=Strict pr=Medium sch=NonSecure port=P",
                    .chrome = "getAllCookies: hp=3 d=127.0.0.1 p=/sub e=-1 sz=3 session pr=Medium sch=NonSecure port=P | hs=1 d=127.0.0.1 p=/ e=-1 sz=3 session pr=Medium sch=NonSecure port=P | hm=4 d=127.0.0.1 p=/ e=+60m sz=3 pr=Medium sch=NonSecure port=P | hh=6 d=127.0.0.1 p=/ e=-1 sz=3 httpOnly session pr=Medium sch=NonSecure port=P | hst=7 d=127.0.0.1 p=/ e=-1 sz=4 session ss=Strict pr=Medium sch=NonSecure port=P | hl=8 d=127.0.0.1 p=/ e=-1 sz=3 session ss=Lax pr=Medium sch=NonSecure port=P | hpr=10 d=127.0.0.1 p=/ e=-1 sz=5 session pr=High sch=NonSecure port=P | hsec=11 d=127.0.0.1 p=/ e=-1 sz=6 secure session pr=Medium sch=Secure port=P | js=13 d=127.0.0.1 p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=P | jss=14 d=127.0.0.1 p=/ e=-1 sz=5 session ss=Strict pr=Medium sch=NonSecure port=P",
                },
                // Every one the page's URL sends - HttpOnly and Strict too -
                // but /sub's.
                .{
                    .crane = "getCookies: hh=6 d=127.0.0.1 p=/ e=-1 sz=3 httpOnly session pr=Medium sch=NonSecure port=P | hl=8 d=127.0.0.1 p=/ e=-1 sz=3 session ss=Lax pr=Medium sch=NonSecure port=P | hm=4 d=127.0.0.1 p=/ e=+60m sz=3 pr=Medium sch=NonSecure port=P | hpr=10 d=127.0.0.1 p=/ e=-1 sz=5 session pr=Medium sch=NonSecure port=P | hs=1 d=127.0.0.1 p=/ e=-1 sz=3 session pr=Medium sch=NonSecure port=P | hsec=11 d=127.0.0.1 p=/ e=-1 sz=6 secure session pr=Medium sch=Secure port=P | hst=7 d=127.0.0.1 p=/ e=-1 sz=4 session ss=Strict pr=Medium sch=NonSecure port=P | js=13 d=127.0.0.1 p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=P | jss=14 d=127.0.0.1 p=/ e=-1 sz=5 session ss=Strict pr=Medium sch=NonSecure port=P",
                    .chrome = "getCookies: hh=6 d=127.0.0.1 p=/ e=-1 sz=3 httpOnly session pr=Medium sch=NonSecure port=P | hl=8 d=127.0.0.1 p=/ e=-1 sz=3 session ss=Lax pr=Medium sch=NonSecure port=P | hm=4 d=127.0.0.1 p=/ e=+60m sz=3 pr=Medium sch=NonSecure port=P | hpr=10 d=127.0.0.1 p=/ e=-1 sz=5 session pr=High sch=NonSecure port=P | hs=1 d=127.0.0.1 p=/ e=-1 sz=3 session pr=Medium sch=NonSecure port=P | hsec=11 d=127.0.0.1 p=/ e=-1 sz=6 secure session pr=Medium sch=Secure port=P | hst=7 d=127.0.0.1 p=/ e=-1 sz=4 session ss=Strict pr=Medium sch=NonSecure port=P | js=13 d=127.0.0.1 p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=P | jss=14 d=127.0.0.1 p=/ e=-1 sz=5 session ss=Strict pr=Medium sch=NonSecure port=P",
                },
                .{ .crane = "document.cookie: hs=1; hm=4; hst=7; hl=8; hpr=10; hsec=11; js=13; jss=14" },
            });
        }
    }.body);
}

// ============================================================================
// Network.getCookies
// ============================================================================

test "Network.getCookies: the page's frames by default, a urls list as given, each URL's path, Secure, domain and partition" {
    try run(struct {
        fn body(p: *Probe) !void {
            const s = p.session;
            for ([_][2][]const u8{ .{ "ca", "127.0.0.1" }, .{ "cb", "localhost" }, .{ "cc", "c.test" } }) |pair| {
                (try p.client.call("Network.setCookie", try std.fmt.allocPrint(p.arena, "{{\"name\":\"{s}\",\"value\":\"1\",\"domain\":\"{s}\"}}", .{ pair[0], pair[1] }), s)).deinit();
            }
            try p.navigate("http://127.0.0.1:{d}/frames.html");
            try p.sendUnordered("no urls (a 127.0.0.1 page, a localhost frame)", "Network.getCookies", "{}", s);
            try p.sendUnordered("urls []", "Network.getCookies", "{\"urls\":[]}", s);
            try p.sendUnordered("urls [c.test twice]", "Network.getCookies", "{\"urls\":[\"http://c.test:81/\",\"http://c.test/x\"]}", s);
            try p.sendUnordered("urls [not a url]", "Network.getCookies", "{\"urls\":[\"not a url\"]}", s);
            try p.sendUnordered("urls [about:blank, data:, file:]", "Network.getCookies", "{\"urls\":[\"about:blank\",\"data:,x\",\"file:///x\"]}", s);
            (try p.client.call("Network.clearBrowserCookies", "{}", s)).deinit();
            (try p.client.call("Network.setCookies",
                \\{"cookies":[
                \\{"name":"root","value":"1","domain":"a.test","path":"/"},
                \\{"name":"deep","value":"1","domain":"a.test","path":"/x/y"},
                \\{"name":"sec","value":"1","domain":"a.test","secure":true},
                \\{"name":"dom","value":"1","domain":".a.test"},
                \\{"name":"ho","value":"1","domain":"a.test","httpOnly":true},
                \\{"name":"strict","value":"1","domain":"a.test","sameSite":"Strict"},
                \\{"name":"sub","value":"1","domain":"sub.a.test"},
                \\{"name":"part","value":"1","url":"https://a.test/","partitionKey":{"topLevelSite":"https://a.test","hasCrossSiteAncestor":false}},
                \\{"name":"lhsame","value":"1","url":"https://localhost/","partitionKey":{"topLevelSite":"http://localhost","hasCrossSiteAncestor":false}},
                \\{"name":"lhcross","value":"1","url":"https://localhost/","partitionKey":{"topLevelSite":"http://localhost","hasCrossSiteAncestor":true}}
                \\]}
            , s)).deinit();
            for ([_][]const u8{ "http://a.test/", "https://a.test/x/y/z", "http://sub.a.test/", "http://b.a.test/x", "http://A.TEST/", "http://a.test:81/x/y" }) |url| {
                try p.sendUnordered(try std.fmt.allocPrint(p.arena, "[{s}]", .{url}), "Network.getCookies", try std.fmt.allocPrint(p.arena, "{{\"urls\":[\"{s}\"]}}", .{url}), s);
            }
            // A partitioned cookie is the page's own partition's only: on a
            // localhost page, an https://localhost URL is cross-site to its
            // http top-level site (schemeful), so it reads the cookie whose
            // key has a cross-site ancestor.
            try p.navigate("http://localhost:{d}/page.html");
            try p.sendUnordered("[https://localhost/] on a localhost page", "Network.getCookies", "{\"urls\":[\"https://localhost/\"]}", s);
            try p.check("getCookies", &.{
                .{ .crane = "no urls (a 127.0.0.1 page, a localhost frame): ca=1 d=127.0.0.1 p=/ e=-1 sz=3 session pr=Medium sch=NonSecure port=80 | cb=1 d=localhost p=/ e=-1 sz=3 session pr=Medium sch=NonSecure port=80" },
                .{ .crane = "urls []: []" },
                .{ .crane = "urls [c.test twice]: cc=1 d=c.test p=/ e=-1 sz=3 session pr=Medium sch=NonSecure port=80" },
                .{ .crane = "urls [not a url]: []" },
                .{ .crane = "urls [about:blank, data:, file:]: []" },
                .{ .crane = "[http://a.test/]: dom=1 d=.a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80 | ho=1 d=a.test p=/ e=-1 sz=3 httpOnly session pr=Medium sch=NonSecure port=80 | root=1 d=a.test p=/ e=-1 sz=5 session pr=Medium sch=NonSecure port=80 | strict=1 d=a.test p=/ e=-1 sz=7 session ss=Strict pr=Medium sch=NonSecure port=80" },
                .{ .crane = "[https://a.test/x/y/z]: deep=1 d=a.test p=/x/y e=-1 sz=5 session pr=Medium sch=NonSecure port=80 | dom=1 d=.a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80 | ho=1 d=a.test p=/ e=-1 sz=3 httpOnly session pr=Medium sch=NonSecure port=80 | root=1 d=a.test p=/ e=-1 sz=5 session pr=Medium sch=NonSecure port=80 | sec=1 d=a.test p=/ e=-1 sz=4 secure session pr=Medium sch=Secure port=443 | strict=1 d=a.test p=/ e=-1 sz=7 session ss=Strict pr=Medium sch=NonSecure port=80" },
                .{ .crane = "[http://sub.a.test/]: dom=1 d=.a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80 | sub=1 d=sub.a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80" },
                .{ .crane = "[http://b.a.test/x]: dom=1 d=.a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80" },
                .{ .crane = "[http://A.TEST/]: dom=1 d=.a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80 | ho=1 d=a.test p=/ e=-1 sz=3 httpOnly session pr=Medium sch=NonSecure port=80 | root=1 d=a.test p=/ e=-1 sz=5 session pr=Medium sch=NonSecure port=80 | strict=1 d=a.test p=/ e=-1 sz=7 session ss=Strict pr=Medium sch=NonSecure port=80" },
                .{ .crane = "[http://a.test:81/x/y]: deep=1 d=a.test p=/x/y e=-1 sz=5 session pr=Medium sch=NonSecure port=80 | dom=1 d=.a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80 | ho=1 d=a.test p=/ e=-1 sz=3 httpOnly session pr=Medium sch=NonSecure port=80 | root=1 d=a.test p=/ e=-1 sz=5 session pr=Medium sch=NonSecure port=80 | strict=1 d=a.test p=/ e=-1 sz=7 session ss=Strict pr=Medium sch=NonSecure port=80" },
                .{ .crane = "[https://localhost/] on a localhost page: lhcross=1 d=localhost p=/ e=-1 sz=8 secure session pr=Medium sch=Secure port=443 pk=http://localhost/true" },
            });
        }
    }.body);
}

// ============================================================================
// Network.setCookie
// ============================================================================

const SetCase = struct { label: []const u8, params: []const u8 };

/// Each setCookie case's params after `"name":"n","value":"v",`, unless it
/// names its own.
const set_cases = [_]SetCase{
    .{ .label = "url http with path and port", .params = "\"url\":\"http://a.test:8080/x/y?q#f\"" },
    .{ .label = "url https", .params = "\"url\":\"https://a.test/x/\"" },
    .{ .label = "url https with port", .params = "\"url\":\"https://a.test:8443/\"" },
    .{ .label = "domain", .params = "\"domain\":\"a.test\"" },
    .{ .label = "domain with dot", .params = "\"domain\":\".a.test\"" },
    .{ .label = "domain uppercase", .params = "\"domain\":\"A.Test\"" },
    .{ .label = "domain with dot uppercase", .params = "\"domain\":\".A.Test\"" },
    .{ .label = "domain and path", .params = "\"domain\":\"a.test\",\"path\":\"/p/q\"" },
    .{ .label = "path without slash", .params = "\"domain\":\"a.test\",\"path\":\"p\"" },
    .{ .label = "path empty", .params = "\"domain\":\"a.test\",\"path\":\"\"" },
    .{ .label = "url and another domain with dot", .params = "\"url\":\"http://a.test/x\",\"domain\":\".b.test\"" },
    .{ .label = "url and another domain", .params = "\"url\":\"http://a.test/x\",\"domain\":\"b.test\"" },
    .{ .label = "neither url nor domain", .params = "\"path\":\"/\"" },
    .{ .label = "url empty", .params = "\"url\":\"\"" },
    .{ .label = "url ftp", .params = "\"url\":\"ftp://a.test/\"" },
    .{ .label = "url about:blank", .params = "\"url\":\"about:blank\"" },
    .{ .label = "url not a url", .params = "\"url\":\"not a url\"" },
    .{ .label = "url ws", .params = "\"url\":\"ws://a.test/\"" },
    .{ .label = "secure on an http url", .params = "\"url\":\"http://a.test/\",\"secure\":true" },
    .{ .label = "not secure on an https url", .params = "\"url\":\"https://a.test/\",\"secure\":false" },
    .{ .label = "httpOnly", .params = "\"domain\":\"a.test\",\"httpOnly\":true" },
    .{ .label = "sameSite None, not secure", .params = "\"domain\":\"a.test\",\"sameSite\":\"None\"" },
    .{ .label = "sameSite None, secure", .params = "\"domain\":\"a.test\",\"sameSite\":\"None\",\"secure\":true" },
    .{ .label = "sameSite Lax", .params = "\"domain\":\"a.test\",\"sameSite\":\"Lax\"" },
    .{ .label = "sameSite Strict", .params = "\"domain\":\"a.test\",\"sameSite\":\"Strict\"" },
    .{ .label = "sameSite Bogus", .params = "\"domain\":\"a.test\",\"sameSite\":\"Bogus\"" },
    .{ .label = "sameSite lax", .params = "\"domain\":\"a.test\",\"sameSite\":\"lax\"" },
    .{ .label = "expires -1", .params = "\"domain\":\"a.test\",\"expires\":-1" },
    .{ .label = "expires -5", .params = "\"domain\":\"a.test\",\"expires\":-5" },
    .{ .label = "expires 0", .params = "\"domain\":\"a.test\",\"expires\":0" },
    .{ .label = "expires in the past", .params = "\"domain\":\"a.test\",\"expires\":1000000000" },
    .{ .label = "expires a string", .params = "\"domain\":\"a.test\",\"expires\":\"123\"" },
    .{ .label = "priority High", .params = "\"domain\":\"a.test\",\"priority\":\"High\"" },
    .{ .label = "priority Low", .params = "\"domain\":\"a.test\",\"priority\":\"Low\"" },
    .{ .label = "priority Bogus", .params = "\"domain\":\"a.test\",\"priority\":\"Bogus\"" },
    .{ .label = "sourceScheme Secure, not secure", .params = "\"domain\":\"a.test\",\"sourceScheme\":\"Secure\"" },
    .{ .label = "sourceScheme NonSecure, secure", .params = "\"domain\":\"a.test\",\"secure\":true,\"sourceScheme\":\"NonSecure\"" },
    .{ .label = "sourceScheme Unset", .params = "\"url\":\"https://a.test/\",\"sourceScheme\":\"Unset\"" },
    .{ .label = "sourceScheme Bogus", .params = "\"domain\":\"a.test\",\"sourceScheme\":\"Bogus\"" },
    .{ .label = "sourcePort 8080", .params = "\"domain\":\"a.test\",\"sourcePort\":8080" },
    .{ .label = "sourcePort -1, url port 81", .params = "\"url\":\"http://a.test:81/\",\"sourcePort\":-1" },
    .{ .label = "sourcePort 0", .params = "\"domain\":\"a.test\",\"sourcePort\":0" },
    .{ .label = "sourcePort 70000", .params = "\"domain\":\"a.test\",\"sourcePort\":70000" },
    .{ .label = "sourcePort 82, url port 81", .params = "\"url\":\"http://a.test:81/\",\"sourcePort\":82" },
    .{ .label = "sourcePort 82, url default port", .params = "\"url\":\"http://a.test/\",\"sourcePort\":82" },
    .{ .label = "partitionKey, secure", .params = "\"url\":\"https://a.test/\",\"partitionKey\":{\"topLevelSite\":\"https://a.test\",\"hasCrossSiteAncestor\":false}" },
    .{ .label = "partitionKey, not secure", .params = "\"url\":\"http://a.test/\",\"partitionKey\":{\"topLevelSite\":\"https://a.test\",\"hasCrossSiteAncestor\":false}" },
    .{ .label = "partitionKey no site", .params = "\"url\":\"https://a.test/\",\"partitionKey\":{\"topLevelSite\":\"notasite\",\"hasCrossSiteAncestor\":false}" },
    .{ .label = "partitionKey site with a path", .params = "\"url\":\"https://a.test/\",\"partitionKey\":{\"topLevelSite\":\"https://a.test/x\",\"hasCrossSiteAncestor\":false}" },
    .{ .label = "partitionKey site of a subdomain", .params = "\"url\":\"https://a.test/\",\"partitionKey\":{\"topLevelSite\":\"https://sub.a.test\",\"hasCrossSiteAncestor\":false}" },
    .{ .label = "partitionKey site http", .params = "\"url\":\"https://a.test/\",\"partitionKey\":{\"topLevelSite\":\"http://a.test\",\"hasCrossSiteAncestor\":false}" },
    .{ .label = "partitionKey empty site", .params = "\"url\":\"https://a.test/\",\"partitionKey\":{\"topLevelSite\":\"\",\"hasCrossSiteAncestor\":false}" },
    .{ .label = "partitionKey cross-site ancestor", .params = "\"url\":\"https://a.test/\",\"partitionKey\":{\"topLevelSite\":\"https://b.test\",\"hasCrossSiteAncestor\":true}" },
    .{ .label = "name with ;", .params = "\"name\":\"a;b\",\"value\":\"v\",\"domain\":\"a.test\"" },
    .{ .label = "name with a space", .params = "\"name\":\"a b\",\"value\":\"v\",\"domain\":\"a.test\"" },
    .{ .label = "name with =", .params = "\"name\":\"a=b\",\"value\":\"v\",\"domain\":\"a.test\"" },
    .{ .label = "value with ;", .params = "\"name\":\"n\",\"value\":\"v;w\",\"domain\":\"a.test\"" },
    .{ .label = "value with a space inside", .params = "\"name\":\"n\",\"value\":\"v w\",\"domain\":\"a.test\"" },
    .{ .label = "value with a leading space", .params = "\"name\":\"n\",\"value\":\" v\",\"domain\":\"a.test\"" },
    .{ .label = "value with quotes", .params = "\"name\":\"n\",\"value\":\"\\\"v\\\"\",\"domain\":\"a.test\"" },
    .{ .label = "value not ascii", .params = "\"name\":\"n\",\"value\":\"v\\u00e9\",\"domain\":\"a.test\"" },
    .{ .label = "name empty", .params = "\"name\":\"\",\"value\":\"nameless\",\"domain\":\"a.test\"" },
    .{ .label = "name and value empty", .params = "\"name\":\"\",\"value\":\"\",\"domain\":\"a.test\"" },
    .{ .label = "value empty", .params = "\"name\":\"n\",\"value\":\"\",\"domain\":\"a.test\"" },
    .{ .label = "name with NUL", .params = "\"name\":\"a\\u0000b\",\"value\":\"v\",\"domain\":\"a.test\"" },
    .{ .label = "domain a public suffix, dot", .params = "\"domain\":\".com\"" },
    .{ .label = "domain a public suffix", .params = "\"domain\":\"com\"" },
    .{ .label = "domain an IP address", .params = "\"domain\":\"127.0.0.1\"" },
    .{ .label = "domain localhost", .params = "\"domain\":\"localhost\"" },
    .{ .label = "domain localhost, dot", .params = "\"domain\":\".localhost\"" },
    .{ .label = "domain not ascii", .params = "\"domain\":\"b\\u00fccher.test\"" },
    .{ .label = "domain with a port", .params = "\"domain\":\"a.test:80\"" },
    .{ .label = "domain with a trailing dot", .params = "\"domain\":\"a.test.\"" },
    .{ .label = "domain only a dot", .params = "\"domain\":\".\"" },
    .{ .label = "domain empty, url", .params = "\"url\":\"http://a.test/\",\"domain\":\"\"" },
    .{ .label = "__Host- ok", .params = "\"name\":\"__Host-x\",\"value\":\"v\",\"url\":\"https://a.test/\",\"path\":\"/\"" },
    .{ .label = "__Host- with a domain", .params = "\"name\":\"__Host-x\",\"value\":\"v\",\"domain\":\".a.test\",\"secure\":true,\"path\":\"/\"" },
    .{ .label = "__Host- not secure", .params = "\"name\":\"__Host-x\",\"value\":\"v\",\"domain\":\"a.test\",\"path\":\"/\"" },
    .{ .label = "__Host- path /p", .params = "\"name\":\"__Host-x\",\"value\":\"v\",\"url\":\"https://a.test/\",\"path\":\"/p\"" },
    .{ .label = "__Secure- not secure", .params = "\"name\":\"__Secure-x\",\"value\":\"v\",\"domain\":\"a.test\"" },
    .{ .label = "__Secure- secure", .params = "\"name\":\"__Secure-x\",\"value\":\"v\",\"domain\":\"a.test\",\"secure\":true" },
    .{ .label = "__Http- secure, not httpOnly", .params = "\"name\":\"__Http-x\",\"value\":\"v\",\"domain\":\"a.test\",\"secure\":true" },
    .{ .label = "__Http- secure and httpOnly", .params = "\"name\":\"__Http-x\",\"value\":\"v\",\"domain\":\"a.test\",\"secure\":true,\"httpOnly\":true" },
    .{ .label = "nameless, value __Host-", .params = "\"name\":\"\",\"value\":\"__Host-x\",\"domain\":\"a.test\"" },
    .{ .label = "name empty, value with =", .params = "\"name\":\"\",\"value\":\"a=b\",\"domain\":\"a.test\"" },
    .{ .label = "path with a space", .params = "\"domain\":\"a.test\",\"path\":\"/a b\"" },
    .{ .label = "path with dot segments", .params = "\"domain\":\"a.test\",\"path\":\"/a/../b\"" },
    .{ .label = "path with ?", .params = "\"domain\":\"a.test\",\"path\":\"/a?b\"" },
    .{ .label = "domain with dot, not ascii", .params = "\"domain\":\".b\\u00fccher.test\"" },
    .{ .label = "name missing", .params = "\"value\":\"v\",\"domain\":\"a.test\"" },
    .{ .label = "an unknown field", .params = "\"domain\":\"a.test\",\"bogusField\":1" },
};

test "Network.setCookie: the url and domain rules, the cookie each makes, and Chrome's refusals" {
    try run(struct {
        fn body(p: *Probe) !void {
            for (set_cases) |case| {
                const names_own = std.mem.startsWith(u8, case.params, "\"name\"") or std.mem.startsWith(u8, case.params, "\"value\"");
                const params = if (names_own)
                    try std.fmt.allocPrint(p.arena, "{{{s}}}", .{case.params})
                else
                    try std.fmt.allocPrint(p.arena, "{{\"name\":\"n\",\"value\":\"v\",{s}}}", .{case.params});
                try p.sendThenAll(case.label, "Network.setCookie", params);
            }
            // An expiry past the cap, and one with a fraction (t0-relative).
            const in_a_day = try std.fmt.allocPrint(p.arena, "{{\"name\":\"n\",\"value\":\"v\",\"domain\":\"a.test\",\"expires\":{d}}}", .{@floor(p.t0) + 86400.25});
            try p.sendThenAll("expires in a day", "Network.setCookie", in_a_day);
            // Capped at 400 days from the set: the page's wall clock read
            // just before and just after the set brackets it (whole
            // seconds out), with no assumption on how long the steps took.
            const in_500_days = try std.fmt.allocPrint(p.arena, "{{\"name\":\"n\",\"value\":\"v\",\"domain\":\"a.test\",\"expires\":{d}}}", .{@floor(p.t0) + 500 * 86400});
            const before = try p.number(wall_now_s);
            try p.sendThenAll("expires in 500 days (capped at 400)", "Network.setCookie", in_500_days);
            const after = try p.number(wall_now_s);
            _ = p.record.pop();
            p.capped_between = .{ @floor(before) + cap_s, @ceil(after) + cap_s };
            defer p.capped_between = null;
            const all = try p.client.call("Network.getAllCookies", "{}", p.session);
            defer all.deinit();
            try p.add("expires in 500 days (capped at 400)", try std.fmt.allocPrint(p.arena, "success => {s}", .{try p.answerText(all.value, false)}));
            try p.check("setCookie", &set_expected);
        }
    }.body);
}

/// The page's wall clock, in seconds.
const wall_now_s = "Date.now() / 1000";

/// RFC 6265bis 5.6.1's cap on an expiry: 400 days, in seconds.
const cap_s: f64 = 400 * 86400;

const plain_cookie = "n=v d=a.test p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80";
const secure_cookie = "n=v d=a.test p=/ e=-1 sz=2 secure session pr=Medium sch=Secure port=443";
const sanitize = "error -32602 Sanitizing cookie failed => []";

const set_expected = [_]Line{
    // The url's path and port go no further.
    .{ .crane = "url http with path and port: success => " ++ plain_cookie },
    .{ .crane = "url https: success => " ++ secure_cookie },
    .{ .crane = "url https with port: success => " ++ secure_cookie },
    .{ .crane = "domain: success => " ++ plain_cookie },
    .{ .crane = "domain with dot: success => n=v d=.a.test p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "domain uppercase: success => " ++ plain_cookie },
    .{ .crane = "domain with dot uppercase: success => n=v d=.a.test p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "domain and path: success => n=v d=a.test p=/p/q e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "path without slash: " ++ sanitize },
    .{ .crane = "path empty: success => " ++ plain_cookie },
    .{ .crane = "url and another domain with dot: success => n=v d=.b.test p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "url and another domain: success => n=v d=b.test p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "neither url nor domain: error -32602 At least one of the url or domain needs to be specified => []" },
    .{ .crane = "url empty: error -32602 At least one of the url or domain needs to be specified => []" },
    .{ .crane = "url ftp: error -32602 URL must have scheme http or https => []" },
    .{ .crane = "url about:blank: error -32602 URL must have scheme http or https => []" },
    .{ .crane = "url not a url: error -32602 URL must have scheme http or https => []" },
    .{ .crane = "url ws: error -32602 URL must have scheme http or https => []" },
    .{ .crane = "secure on an http url: success => " ++ secure_cookie },
    .{ .crane = "not secure on an https url: success => " ++ secure_cookie },
    .{ .crane = "httpOnly: success => n=v d=a.test p=/ e=-1 sz=2 httpOnly session pr=Medium sch=NonSecure port=80" },
    // The store refuses it: success false.
    .{ .crane = "sameSite None, not secure: success=false => []" },
    .{ .crane = "sameSite None, secure: success => n=v d=a.test p=/ e=-1 sz=2 secure session ss=None pr=Medium sch=Secure port=443" },
    .{ .crane = "sameSite Lax: success => n=v d=a.test p=/ e=-1 sz=2 session ss=Lax pr=Medium sch=NonSecure port=80" },
    .{ .crane = "sameSite Strict: success => n=v d=a.test p=/ e=-1 sz=2 session ss=Strict pr=Medium sch=NonSecure port=80" },
    .{ .crane = "sameSite Bogus: success => " ++ plain_cookie },
    .{ .crane = "sameSite lax: success => " ++ plain_cookie },
    .{ .crane = "expires -1: success => " ++ plain_cookie },
    .{ .crane = "expires -5: success => " ++ plain_cookie },
    .{ .crane = "expires 0: success => []" },
    .{ .crane = "expires in the past: success => []" },
    .{ .crane = "expires a string: error -32602 Invalid parameters => []" },
    .{ .crane = "priority High: success => n=v d=a.test p=/ e=-1 sz=2 session pr=High sch=NonSecure port=80" },
    .{ .crane = "priority Low: success => n=v d=a.test p=/ e=-1 sz=2 session pr=Low sch=NonSecure port=80" },
    .{ .crane = "priority Bogus: success => " ++ plain_cookie },
    .{ .crane = "sourceScheme Secure, not secure: success => n=v d=a.test p=/ e=-1 sz=2 session pr=Medium sch=Secure port=80" },
    .{ .crane = "sourceScheme NonSecure, secure: error -32602 Secure attribute cannot be set for a cookie with an insecure source scheme => []" },
    .{ .crane = "sourceScheme Unset: success => n=v d=a.test p=/ e=-1 sz=2 secure session pr=Medium sch=Unset port=443" },
    .{ .crane = "sourceScheme Bogus: error -32602 Invalid cookie source scheme => []" },
    .{ .crane = "sourcePort 8080: success => n=v d=a.test p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=8080" },
    .{ .crane = "sourcePort -1, url port 81: error -32602 Source port does not match the url's specified port => []" },
    .{ .crane = "sourcePort 0: error -32602 Invalid source port => []" },
    .{ .crane = "sourcePort 70000: error -32602 Invalid source port => []" },
    .{ .crane = "sourcePort 82, url port 81: error -32602 Source port does not match the url's specified port => []" },
    .{ .crane = "sourcePort 82, url default port: success => n=v d=a.test p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=82" },
    .{ .crane = "partitionKey, secure: success => " ++ secure_cookie ++ " pk=https://a.test/false" },
    .{ .crane = "partitionKey, not secure: " ++ sanitize },
    .{ .crane = "partitionKey no site: error -32602 Deserializing cookie partition key failed => []" },
    .{ .crane = "partitionKey site with a path: success => " ++ secure_cookie ++ " pk=https://a.test/false" },
    .{ .crane = "partitionKey site of a subdomain: success => " ++ secure_cookie ++ " pk=https://a.test/false" },
    .{ .crane = "partitionKey site http: success => " ++ secure_cookie ++ " pk=http://a.test/false" },
    .{ .crane = "partitionKey empty site: success => " ++ secure_cookie },
    .{ .crane = "partitionKey cross-site ancestor: success => " ++ secure_cookie ++ " pk=https://b.test/true" },
    .{ .crane = "name with ;: " ++ sanitize },
    .{ .crane = "name with a space: success => a b=v d=a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "name with =: " ++ sanitize },
    .{ .crane = "value with ;: " ++ sanitize },
    .{ .crane = "value with a space inside: success => n=v w d=a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "value with a leading space: " ++ sanitize },
    .{ .crane = "value with quotes: success => n=\"v\" d=a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "value not ascii: success => n=v\u{e9} d=a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "name empty: success => =nameless d=a.test p=/ e=-1 sz=8 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "name and value empty: " ++ sanitize },
    .{ .crane = "value empty: success => n= d=a.test p=/ e=-1 sz=1 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "name with NUL: " ++ sanitize },
    // A public suffix that is the host: host-only.
    .{ .crane = "domain a public suffix, dot: success => n=v d=com p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "domain a public suffix: success => n=v d=com p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "domain an IP address: success => n=v d=127.0.0.1 p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "domain localhost: success => n=v d=localhost p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "domain localhost, dot: success => n=v d=localhost p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "domain not ascii: success => n=v d=xn--bcher-kva.test p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "domain with a port: success => " ++ plain_cookie },
    .{ .crane = "domain with a trailing dot: success => n=v d=a.test. p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "domain only a dot: " ++ sanitize },
    .{ .crane = "domain empty, url: success => " ++ plain_cookie },
    .{ .crane = "__Host- ok: success => __Host-x=v d=a.test p=/ e=-1 sz=9 secure session pr=Medium sch=Secure port=443" },
    .{ .crane = "__Host- with a domain: " ++ sanitize },
    .{ .crane = "__Host- not secure: " ++ sanitize },
    .{ .crane = "__Host- path /p: " ++ sanitize },
    .{ .crane = "__Secure- not secure: " ++ sanitize },
    .{ .crane = "__Secure- secure: success => __Secure-x=v d=a.test p=/ e=-1 sz=11 secure session pr=Medium sch=Secure port=443" },
    .{ .crane = "__Http- secure, not httpOnly: " ++ sanitize },
    .{ .crane = "__Http- secure and httpOnly: success => __Http-x=v d=a.test p=/ e=-1 sz=9 httpOnly secure session pr=Medium sch=Secure port=443" },
    .{ .crane = "nameless, value __Host-: " ++ sanitize },
    .{ .crane = "name empty, value with =: " ++ sanitize },
    .{ .crane = "path with a space: success => n=v d=a.test p=/a%20b e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "path with dot segments: success => n=v d=a.test p=/b e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "path with ?: success => n=v d=a.test p=/a%3Fb e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "domain with dot, not ascii: success => n=v d=.xn--bcher-kva.test p=/ e=-1 sz=2 session pr=Medium sch=NonSecure port=80" },
    .{ .crane = "name missing: error -32602 Invalid parameters => []" },
    .{ .crane = "an unknown field: success => " ++ plain_cookie },
    .{ .crane = "expires in a day: success => n=v d=a.test p=/ e=+1440m sz=2 pr=Medium sch=NonSecure port=80" },
    .{ .crane = "expires in 500 days (capped at 400): success => n=v d=a.test p=/ e=400d sz=2 pr=Medium sch=NonSecure port=80" },
};

// ============================================================================
// Network.setCookies
// ============================================================================

test "Network.setCookies: an invalid entry stores none; one the store refuses is dropped, the rest stored" {
    try run(struct {
        fn body(p: *Probe) !void {
            try p.sendThenAll("an invalid entry", "Network.setCookies", "{\"cookies\":[{\"name\":\"ok1\",\"value\":\"1\",\"domain\":\"a.test\"},{\"name\":\"bad\",\"value\":\"1\"},{\"name\":\"ok2\",\"value\":\"1\",\"domain\":\"a.test\"}]}");
            try p.sendThenAll("a refused entry", "Network.setCookies", "{\"cookies\":[{\"name\":\"ok3\",\"value\":\"1\",\"domain\":\"a.test\"},{\"name\":\"none\",\"value\":\"1\",\"domain\":\"a.test\",\"sameSite\":\"None\"}]}");
            try p.sendThenAll("none", "Network.setCookies", "{\"cookies\":[]}");
            try p.sendThenAll("no cookies", "Network.setCookies", "{}");
            // expires 0 deletes what it replaces.
            (try p.client.call("Network.setCookie", "{\"name\":\"gone\",\"value\":\"1\",\"domain\":\"a.test\"}", p.session)).deinit();
            try p.send("expires 0 replacing", "Network.setCookies", "{\"cookies\":[{\"name\":\"gone\",\"value\":\"x\",\"domain\":\"a.test\",\"expires\":0}]}", p.session);
            try p.send("left", "Network.getAllCookies", "{}", p.session);
            try p.check("setCookies", &.{
                .{ .crane = "an invalid entry: error -32602 Invalid cookie fields => []" },
                .{ .crane = "a refused entry: ok => ok3=1 d=a.test p=/ e=-1 sz=4 session pr=Medium sch=NonSecure port=80" },
                .{ .crane = "none: ok => []" },
                .{ .crane = "no cookies: error -32602 Invalid parameters => []" },
                .{ .crane = "expires 0 replacing: ok" },
                .{ .crane = "left: []" },
            });
        }
    }.body);
}

// ============================================================================
// Network.deleteCookies
// ============================================================================

const seed_cookies =
    \\{"cookies":[
    \\{"name":"x","value":"host-only","domain":"a.test"},
    \\{"name":"x","value":"domain","domain":".a.test"},
    \\{"name":"x","value":"path","domain":"a.test","path":"/p"},
    \\{"name":"x","value":"sub","domain":"sub.a.test"},
    \\{"name":"x","value":"secure","domain":"b.test","secure":true},
    \\{"name":"x","value":"part","url":"https://a.test/","partitionKey":{"topLevelSite":"https://a.test","hasCrossSiteAncestor":false}},
    \\{"name":"y","value":"other","domain":"a.test"}
    \\]}
;

test "Network.deleteCookies: name, then the domain exactly as Chrome writes it, the path and the partition key" {
    try run(struct {
        fn body(p: *Probe) !void {
            const cases = [_][2][]const u8{
                .{ "name only", "{\"name\":\"x\"}" },
                .{ "url", "{\"name\":\"x\",\"url\":\"http://a.test/\"}" },
                .{ "url with a path", "{\"name\":\"x\",\"url\":\"http://a.test/p/q\"}" },
                .{ "https url", "{\"name\":\"x\",\"url\":\"https://a.test/\"}" },
                .{ "domain", "{\"name\":\"x\",\"domain\":\"a.test\"}" },
                .{ "domain with dot", "{\"name\":\"x\",\"domain\":\".a.test\"}" },
                .{ "domain uppercase", "{\"name\":\"x\",\"domain\":\"A.TEST\"}" },
                .{ "domain and path", "{\"name\":\"x\",\"domain\":\"a.test\",\"path\":\"/p\"}" },
                .{ "url and path", "{\"name\":\"x\",\"url\":\"http://a.test/\",\"path\":\"/p\"}" },
                .{ "url and domain", "{\"name\":\"x\",\"url\":\"http://sub.a.test/\",\"domain\":\".a.test\"}" },
                .{ "url of a Secure cookie's host, http", "{\"name\":\"x\",\"url\":\"http://b.test/\"}" },
                .{ "url ftp", "{\"name\":\"x\",\"url\":\"ftp://a.test/\"}" },
                .{ "url not a url", "{\"name\":\"x\",\"url\":\"nope\"}" },
                .{ "domain empty", "{\"name\":\"x\",\"domain\":\"\"}" },
                .{ "partitionKey", "{\"name\":\"x\",\"url\":\"https://a.test/\",\"partitionKey\":{\"topLevelSite\":\"https://a.test\",\"hasCrossSiteAncestor\":false}}" },
                .{ "partitionKey, other ancestor", "{\"name\":\"x\",\"url\":\"https://a.test/\",\"partitionKey\":{\"topLevelSite\":\"https://a.test\",\"hasCrossSiteAncestor\":true}}" },
                .{ "partitionKey, empty site", "{\"name\":\"x\",\"url\":\"https://a.test/\",\"partitionKey\":{\"topLevelSite\":\"\",\"hasCrossSiteAncestor\":false}}" },
                .{ "no name", "{\"url\":\"http://a.test/\"}" },
                .{ "empty name", "{\"name\":\"\",\"url\":\"http://a.test/\"}" },
                .{ "Puppeteer's (a whole Cookie)", "{\"name\":\"x\",\"value\":\"host-only\",\"domain\":\"a.test\",\"path\":\"/\",\"expires\":-1,\"size\":10,\"httpOnly\":false,\"secure\":false,\"session\":true,\"priority\":\"Medium\",\"sourceScheme\":\"NonSecure\"}" },
            };
            for (cases) |case| {
                (try p.client.call("Network.clearBrowserCookies", "{}", p.session)).deinit();
                (try p.client.call("Network.setCookies", seed_cookies, p.session)).deinit();
                const answer = try p.client.call("Network.deleteCookies", case[1], p.session);
                defer answer.deinit();
                const all = try p.client.call("Network.getAllCookies", "{}", p.session);
                defer all.deinit();
                var left: std.ArrayList([]const u8) = .empty;
                for (cdp.at(all.value, "result.cookies").?.array.items) |c| try left.append(p.arena, try std.fmt.allocPrint(p.arena, "{s}={s}", .{ c.object.get("name").?.string, c.object.get("value").?.string }));
                std.mem.sort([]const u8, left.items, {}, struct {
                    fn less(_: void, a: []const u8, b: []const u8) bool {
                        return std.mem.lessThan(u8, a, b);
                    }
                }.less);
                try p.add(case[0], try std.fmt.allocPrint(p.arena, "{s} => {s}", .{ try p.answerText(answer.value, false), try std.mem.join(p.arena, ",", left.items) }));
            }
            const all_seven = "x=domain,x=host-only,x=part,x=path,x=secure,x=sub,y=other";
            try p.check("deleteCookies", &.{
                .{ .crane = "name only: error -32602 At least one of the url and domain needs to be specified => " ++ all_seven },
                // A url, or a domain without a dot, names host-only cookies.
                .{ .crane = "url: ok => x=domain,x=part,x=secure,x=sub,y=other" },
                .{ .crane = "url with a path: ok => x=domain,x=part,x=secure,x=sub,y=other" },
                .{ .crane = "https url: ok => x=domain,x=part,x=secure,x=sub,y=other" },
                .{ .crane = "domain: ok => x=domain,x=part,x=secure,x=sub,y=other" },
                .{ .crane = "domain with dot: ok => x=host-only,x=part,x=path,x=secure,x=sub,y=other" },
                .{ .crane = "domain uppercase: ok => " ++ all_seven },
                .{ .crane = "domain and path: ok => x=domain,x=host-only,x=part,x=secure,x=sub,y=other" },
                .{ .crane = "url and path: ok => x=domain,x=host-only,x=part,x=secure,x=sub,y=other" },
                .{ .crane = "url and domain: ok => x=host-only,x=part,x=path,x=secure,x=sub,y=other" },
                .{ .crane = "url of a Secure cookie's host, http: ok => x=domain,x=host-only,x=part,x=path,x=sub,y=other" },
                .{ .crane = "url ftp: error -32602 An http or https url URL must be specified => " ++ all_seven },
                .{ .crane = "url not a url: error -32602 An http or https url URL must be specified => " ++ all_seven },
                .{ .crane = "domain empty: error -32602 An http or https url URL must be specified => " ++ all_seven },
                .{ .crane = "partitionKey: ok => x=domain,x=host-only,x=path,x=secure,x=sub,y=other" },
                .{ .crane = "partitionKey, other ancestor: ok => " ++ all_seven },
                .{ .crane = "partitionKey, empty site: ok => " ++ all_seven },
                .{ .crane = "no name: error -32602 Invalid parameters => " ++ all_seven },
                .{ .crane = "empty name: ok => " ++ all_seven },
                .{ .crane = "Puppeteer's (a whole Cookie): ok => x=domain,x=part,x=path,x=secure,x=sub,y=other" },
            });
        }
    }.body);
}

// ============================================================================
// clearBrowserCookies; the browser session's Network
// ============================================================================

test "Network.clearBrowserCookies clears every cookie; Network's cookie commands are not the browser session's" {
    try run(struct {
        fn body(p: *Probe) !void {
            (try p.client.call("Network.setCookies", seed_cookies, p.session)).deinit();
            try p.send("browser getAllCookies", "Network.getAllCookies", "{}", "");
            try p.send("browser getCookies", "Network.getCookies", "{}", "");
            try p.send("browser setCookie", "Network.setCookie", "{\"name\":\"n\",\"value\":\"v\",\"domain\":\"a.test\"}", "");
            try p.send("browser clearBrowserCookies", "Network.clearBrowserCookies", "{}", "");
            try p.send("clearBrowserCookies", "Network.clearBrowserCookies", "{}", p.session);
            try p.send("left", "Network.getAllCookies", "{}", p.session);
            try p.check("clear", &.{
                .{ .crane = "browser getAllCookies: error -32601 'Network.getAllCookies' wasn't found" },
                .{ .crane = "browser getCookies: error -32601 'Network.getCookies' wasn't found" },
                .{ .crane = "browser setCookie: error -32601 'Network.setCookie' wasn't found" },
                .{ .crane = "browser clearBrowserCookies: error -32601 'Network.clearBrowserCookies' wasn't found" },
                .{ .crane = "clearBrowserCookies: ok" },
                .{ .crane = "left: []" },
            });
        }
    }.body);
}

// ============================================================================
// Storage
// ============================================================================

test "Storage cookie commands: the default context or the one named, a page's session the default's, a tab's none" {
    try run(struct {
        fn body(p: *Probe) !void {
            const created = try p.client.call("Target.createBrowserContext", "{\"disposeOnDetach\":true}", "");
            defer created.deinit();
            const context = try p.arena.dupe(u8, cdp.stringAt(created.value, "result.browserContextId").?);
            const target = try p.client.call("Target.createTarget", try std.fmt.allocPrint(p.arena, "{{\"url\":\"about:blank\",\"browserContextId\":\"{s}\"}}", .{context}), "");
            defer target.deinit();
            const target_id = try p.arena.dupe(u8, cdp.stringAt(target.value, "result.targetId").?);
            const attached = try p.client.call("Target.attachToTarget", try std.fmt.allocPrint(p.arena, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target_id}), "");
            defer attached.deinit();
            const other = try p.arena.dupe(u8, cdp.stringAt(attached.value, "result.sessionId").?);
            const with_id = try std.fmt.allocPrint(p.arena, "{{\"browserContextId\":\"{s}\"}}", .{context});
            (try p.client.call("Network.setCookie", "{\"name\":\"default\",\"value\":\"1\",\"domain\":\"a.test\"}", p.session)).deinit();
            (try p.client.call("Network.setCookie", "{\"name\":\"other\",\"value\":\"1\",\"domain\":\"a.test\"}", other)).deinit();
            try p.send("getCookies, browser, no id", "Storage.getCookies", "{}", "");
            try p.send("getCookies, browser, the new context", "Storage.getCookies", with_id, "");
            try p.send("getCookies, browser, a bad id", "Storage.getCookies", "{\"browserContextId\":\"NOPE\"}", "");
            try p.send("getCookies, the new context's page, no id", "Storage.getCookies", "{}", other);
            try p.send("getCookies, a page, with an id", "Storage.getCookies", with_id, other);
            try p.send("setCookies, browser, the new context", "Storage.setCookies", try std.fmt.allocPrint(p.arena, "{{\"browserContextId\":\"{s}\",\"cookies\":[{{\"name\":\"s\",\"value\":\"1\",\"url\":\"https://a.test/p/\"}}]}}", .{context}), "");
            try p.send("the new context's cookies", "Network.getAllCookies", "{}", other);
            try p.send("setCookies, an invalid entry", "Storage.setCookies", try std.fmt.allocPrint(p.arena, "{{\"browserContextId\":\"{s}\",\"cookies\":[{{\"name\":\"s\",\"value\":\"1\"}}]}}", .{context}), "");
            try p.send("setCookies, a bad id", "Storage.setCookies", "{\"browserContextId\":\"NOPE\",\"cookies\":[]}", "");
            try p.send("setCookies, no cookies", "Storage.setCookies", with_id, "");
            try p.send("clearCookies, browser, the new context", "Storage.clearCookies", with_id, "");
            try p.send("the new context's cookies after", "Network.getAllCookies", "{}", other);
            try p.send("the default context's cookies after", "Network.getAllCookies", "{}", p.session);
            try p.send("clearCookies, a bad id", "Storage.clearCookies", "{\"browserContextId\":\"NOPE\"}", "");
            try p.send("clearCookies, browser, no id", "Storage.clearCookies", "{}", "");
            try p.send("the default context's cookies at last", "Network.getAllCookies", "{}", p.session);
            try p.send("clearCookies, a page, with an id", "Storage.clearCookies", with_id, other);
            (try p.client.call("Storage.setCookies", "{\"cookies\":[{\"name\":\"c1\",\"value\":\"1\",\"domain\":\"a.test\",\"path\":\"/\"},{\"name\":\"c2\",\"value\":\"1\",\"domain\":\"a.test\",\"path\":\"/a/b\"},{\"name\":\"c3\",\"value\":\"1\",\"domain\":\"b.test\",\"path\":\"/a\"},{\"name\":\"c0\",\"value\":\"1\",\"domain\":\"a.test\",\"path\":\"/\"}]}", "")).deinit();
            try p.send("getCookies, sorted", "Storage.getCookies", "{}", "");
            // A tab target's session: no StorageHandler.
            const tab_attached = try p.client.call("Target.attachToTarget", try std.fmt.allocPrint(p.arena, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{try tabOf(p, context)}), "");
            defer tab_attached.deinit();
            const tab = try p.arena.dupe(u8, cdp.stringAt(tab_attached.value, "result.sessionId").?);
            try p.send("getCookies, a tab", "Storage.getCookies", "{}", tab);
            (try p.client.call("Storage.clearCookies", "{}", "")).deinit();
            try p.check("storage", &.{
                .{ .crane = "getCookies, browser, no id: default=1 d=a.test p=/ e=-1 sz=8 session pr=Medium sch=NonSecure port=80" },
                .{ .crane = "getCookies, browser, the new context: other=1 d=a.test p=/ e=-1 sz=6 session pr=Medium sch=NonSecure port=80" },
                .{ .crane = "getCookies, browser, a bad id: error -32602 Failed to find browser context for id NOPE" },
                .{ .crane = "getCookies, the new context's page, no id: default=1 d=a.test p=/ e=-1 sz=8 session pr=Medium sch=NonSecure port=80" },
                .{ .crane = "getCookies, a page, with an id: error -32602 browserContextId is only allowed for Browser target" },
                .{ .crane = "setCookies, browser, the new context: ok" },
                .{ .crane = "the new context's cookies: other=1 d=a.test p=/ e=-1 sz=6 session pr=Medium sch=NonSecure port=80 | s=1 d=a.test p=/ e=-1 sz=2 secure session pr=Medium sch=Secure port=443" },
                .{ .crane = "setCookies, an invalid entry: error -32602 Invalid cookie fields" },
                .{ .crane = "setCookies, a bad id: error -32602 Failed to find browser context for id NOPE" },
                .{ .crane = "setCookies, no cookies: error -32602 Invalid parameters" },
                .{ .crane = "clearCookies, browser, the new context: ok" },
                .{ .crane = "the new context's cookies after: []" },
                .{ .crane = "the default context's cookies after: default=1 d=a.test p=/ e=-1 sz=8 session pr=Medium sch=NonSecure port=80" },
                .{ .crane = "clearCookies, a bad id: error -32602 Failed to find browser context for id NOPE" },
                .{ .crane = "clearCookies, browser, no id: ok" },
                .{ .crane = "the default context's cookies at last: []" },
                .{ .crane = "clearCookies, a page, with an id: error -32602 browserContextId is only allowed for Browser target" },
                .{ .crane = "getCookies, sorted: c2=1 d=a.test p=/a/b e=-1 sz=3 session pr=Medium sch=NonSecure port=80 | c3=1 d=b.test p=/a e=-1 sz=3 session pr=Medium sch=NonSecure port=80 | c1=1 d=a.test p=/ e=-1 sz=3 session pr=Medium sch=NonSecure port=80 | c0=1 d=a.test p=/ e=-1 sz=3 session pr=Medium sch=NonSecure port=80" },
                .{ .crane = "getCookies, a tab: error -32601 'Storage.getCookies' wasn't found" },
            });
        }
    }.body);
}

/// The tab target of the context `context`'s one page (Target.getTargets
/// with tab targets: a tab's TargetInfo names its context).
fn tabOf(p: *Probe, context: []const u8) ![]const u8 {
    const all = try p.client.call("Target.getTargets", "{\"filter\":[{\"type\":\"tab\"}]}", "");
    defer all.deinit();
    for (cdp.at(all.value, "result.targetInfos").?.array.items) |info| {
        if (!std.mem.eql(u8, cdp.stringAt(info, "type").?, "tab")) continue;
        const of = cdp.stringAt(info, "browserContextId") orelse continue;
        if (std.mem.eql(u8, of, context)) return p.arena.dupe(u8, cdp.stringAt(info, "targetId").?);
    }
    return error.NoTab;
}

// ============================================================================
// What the page sees
// ============================================================================

test "what CDP sets and deletes reaches document.cookie at once, and cookieStore's change events" {
    try run(struct {
        fn body(p: *Probe) !void {
            try p.navigate("http://localhost:{d}/page.html");
            _ = try p.text(
                \\window.changes = []; cookieStore.onchange = (e) => changes.push(e.changed.map((c) => 'changed ' + c.name + '=' + c.value).concat(e.deleted.map((c) => 'deleted ' + c.name)).join(',')); ''
            );
            const url = try std.fmt.allocPrint(p.arena, "http://localhost:{d}/", .{p.site.port()});
            (try p.client.call("Network.setCookie", try std.fmt.allocPrint(p.arena, "{{\"name\":\"seen\",\"value\":\"1\",\"url\":\"{s}\"}}", .{url}), p.session)).deinit();
            (try p.client.call("Network.setCookie", try std.fmt.allocPrint(p.arena, "{{\"name\":\"hidden\",\"value\":\"1\",\"url\":\"{s}\",\"httpOnly\":true}}", .{url}), p.session)).deinit();
            try p.add("document.cookie after setCookie", try p.text("document.cookie"));
            (try p.client.call("Network.deleteCookies", try std.fmt.allocPrint(p.arena, "{{\"name\":\"seen\",\"url\":\"{s}\"}}", .{url}), p.session)).deinit();
            try p.add("document.cookie after deleteCookies", try p.text("document.cookie"));
            (try p.client.call("Network.setCookie", try std.fmt.allocPrint(p.arena, "{{\"name\":\"later\",\"value\":\"1\",\"url\":\"{s}\"}}", .{url}), p.session)).deinit();
            (try p.client.call("Network.clearBrowserCookies", "{}", p.session)).deinit();
            // The change events come in tasks: wait until the clear's has.
            try p.add("cookieStore change events", try p.text(
                \\new Promise((resolve) => { const check = () => changes.some((c) => c.includes('deleted later')) ? resolve(JSON.stringify(changes)) : setTimeout(check, 10); check(); })
            ));
            try p.check("page", &.{
                .{ .crane = "document.cookie after setCookie: seen=1" },
                .{ .crane = "document.cookie after deleteCookies: " },
                // The HttpOnly one's changes are not the page's to hear; the
                // clear's two deletions in one event or two.
                .{ .crane = "cookieStore change events: [\"changed seen=1\",\"deleted seen\",\"changed later=1\",\"deleted later\"]" },
            });
        }
    }.body);
}

// ============================================================================
// A Profile several Browsers share
// ============================================================================

test "the context's jar is its Profile's: what CDP sets reads in another Browser on the same Profile, and what it sets reads over CDP" {
    if (std.c.getenv("CRANE_CDP_TRACE_CHROME_PORT") != null) return;
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const site = try Site.start(allocator);
    defer site.stop();
    // Two Browsers on one Profile (lane conc1 B1b): the remote end serves
    // the first; the second is another of the context's renderers.
    const profile = try browser_mod.Profile.create(allocator, .{});
    defer profile.release();
    const served = try browser_mod.BrowserHost.start(allocator, .{ .profile = profile });
    defer served.stop();
    _ = try served.createTab(.{});
    const other = try browser_mod.BrowserHost.start(allocator, .{ .profile = profile });
    defer other.stop();
    const other_tab = try other.createTab(.{});
    var url_buffer: [64]u8 = undefined;
    const page = try std.fmt.bufPrint(&url_buffer, "http://127.0.0.1:{d}/page.html", .{site.port()});
    allocator.free(try other.navigate(allocator, other_tab, page, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) }));
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = served });
    defer server.stop();
    const path = try browserPath(allocator, server.port);
    defer allocator.free(path);
    const client = try cdp.Client.openWebSocket(allocator, server.port, path, null);
    defer client.close();

    (try client.call("Storage.setCookies", "{\"cookies\":[{\"name\":\"from_cdp\",\"value\":\"1\",\"domain\":\"127.0.0.1\"}]}", "")).deinit();
    const read = try other.evaluate(allocator, other_tab, "document.cookie = 'from_page=2'; document.cookie", .{}, give_up.hostCall(give_up.default_ms));
    defer read.deinit(allocator);
    try testing.expectEqualStrings("{\"type\":\"string\",\"value\":\"from_cdp=1; from_page=2\"}", read.json);
    const all = try client.call("Storage.getCookies", "{}", "");
    defer all.deinit();
    const list = cdp.at(all.value, "result.cookies").?.array.items;
    try testing.expectEqual(@as(usize, 2), list.len);
    try testing.expectEqualStrings("from_cdp", cdp.stringAt(list[0], "name").?);
    try testing.expectEqualStrings("from_page", cdp.stringAt(list[1], "name").?);
    // A clear over CDP clears the other Browser's view too.
    (try client.call("Storage.clearCookies", "{}", "")).deinit();
    const cleared = try other.evaluate(allocator, other_tab, "document.cookie", .{}, give_up.hostCall(give_up.default_ms));
    defer cleared.deinit(allocator);
    try testing.expectEqualStrings("{\"type\":\"string\",\"value\":\"\"}", cleared.json);
}

test "a context of several renderers: each page's Network cookie commands and Storage's reach the context's one jar" {
    if (std.c.getenv("CRANE_CDP_TRACE_CHROME_PORT") != null) return;
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // The default context with a Profile of its own and up to two renderers
    // (lane conc1 B2): its first tab on the first, a created tab on a
    // second (Server.placeTab: a renderer with a tab is not idle).
    const profile = try browser_mod.Profile.create(allocator, .{});
    defer profile.release();
    const host = try browser_mod.BrowserHost.start(allocator, .{ .profile = profile });
    defer host.stop();
    _ = try host.createTab(.{});
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host, .default_profile = profile, .renderer_limit = 2 });
    defer server.stop();
    const path = try browserPath(allocator, server.port);
    defer allocator.free(path);
    const client = try cdp.Client.openWebSocket(allocator, server.port, path, null);
    defer client.close();

    const sessionOf = struct {
        fn get(c: *cdp.Client, a: Allocator, target: []const u8) ![]const u8 {
            const attached = try c.call("Target.attachToTarget", try std.fmt.allocPrint(a, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target}), "");
            defer attached.deinit();
            return a.dupe(u8, cdp.stringAt(attached.value, "result.sessionId").?);
        }
    }.get;
    const listed = try client.call("Target.getTargets", "{}", "");
    defer listed.deinit();
    var first: []const u8 = "";
    for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
        if (std.mem.eql(u8, cdp.stringAt(info, "type").?, "page")) first = try arena.dupe(u8, cdp.stringAt(info, "targetId").?);
    }
    const a = try sessionOf(client, arena, first);
    const created = try client.call("Target.createTarget", "{\"url\":\"about:blank\"}", "");
    defer created.deinit();
    const b = try sessionOf(client, arena, cdp.stringAt(created.value, "result.targetId").?);
    // Two renderers hold the Profile now (its count less the test's own).
    try testing.expectEqual(@as(u32, 2), profile.refs.load(.acquire) - 1);

    const names = struct {
        fn of(c: *cdp.Client, a2: Allocator, method: []const u8, session: []const u8) ![]const u8 {
            const answer = try c.call(method, "{}", session);
            defer answer.deinit();
            var list: std.ArrayList([]const u8) = .empty;
            for (cdp.at(answer.value, "result.cookies").?.array.items) |cookie| try list.append(a2, try a2.dupe(u8, cdp.stringAt(cookie, "name").?));
            return std.mem.join(a2, ",", list.items);
        }
    }.of;
    (try client.call("Network.setCookie", "{\"name\":\"from_a\",\"value\":\"1\",\"domain\":\"a.test\"}", a)).deinit();
    try testing.expectEqualStrings("from_a", try names(client, arena, "Network.getAllCookies", b));
    (try client.call("Storage.setCookies", "{\"cookies\":[{\"name\":\"from_storage\",\"value\":\"1\",\"domain\":\"a.test\"}]}", "")).deinit();
    try testing.expectEqualStrings("from_a,from_storage", try names(client, arena, "Network.getAllCookies", a));
    try testing.expectEqualStrings("from_a,from_storage", try names(client, arena, "Network.getAllCookies", b));
    (try client.call("Network.deleteCookies", "{\"name\":\"from_a\",\"domain\":\"a.test\"}", b)).deinit();
    try testing.expectEqualStrings("from_storage", try names(client, arena, "Storage.getCookies", ""));
    (try client.call("Network.clearBrowserCookies", "{}", a)).deinit();
    try testing.expectEqualStrings("", try names(client, arena, "Network.getAllCookies", b));
}
