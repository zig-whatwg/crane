//! A Profile shared by several Browsers (lane conc1 B1b, GH #208;
//! tmp/plans/conc1-design.md 4.2): the web state every tab of a browser
//! context shares, kept apart from any one Browser - Chrome's
//! BrowserContext beside its renderer processes. B1b moves the cookie jar
//! into it: two Browsers on one Profile - each its own thread, isolate and
//! heap (BrowserHost) - read and write one jar, below the network as well as
//! from script, and each Browser's CookieStores hear what the other changed.
//! The Profile outlives the Browser that ends first. A Profile with a
//! profile directory is not shared yet (its stores ride one Browser's loop).
//!
//! tests/html is one executable: nothing here assumes it runs first.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const Profile = browser_mod.Profile;

/// A loopback page: potentially trustworthy, so cookieStore is exposed.
const page_url = "http://127.0.0.1/page.html";

/// Script run on a Browser's own thread (`BrowserHost.call`): its page made
/// first when `html` is given, then `source`'s completion value ToBoolean'd.
const Job = struct {
    source: []const u8 = "true",
    url: []const u8 = page_url,
    html: ?[]const u8 = null,
    result: bool = false,
    /// With `want_text`: the completion value as a string (testing.allocator).
    want_text: bool = false,
    text: ?[]u8 = null,
    failure: ?anyerror = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *Job = @ptrCast(@alignCast(ctx.?));
        self.steps(b) catch |err| {
            self.failure = err;
        };
    }

    fn steps(self: *Job, b: *Browser) !void {
        if (self.html) |html| {
            try b.navigateWithOptions(self.url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML(html, .{ .base_url = self.url });
        }
        const held = try b.evaluateScript(self.source);
        defer held.release();
        const realm = b.getRealm() orelse return error.NoRealm;
        if (self.want_text) {
            self.text = try engine.convertToDOMString(realm, held.borrow(), testing.allocator);
            return;
        }
        self.result = engine.toBoolean(realm, held.borrow());
    }
};

/// `source`'s completion value on `host`'s page, as a string (OWNED).
fn textOn(host: *BrowserHost, source: []const u8) ![]u8 {
    var job: Job = .{ .source = source, .want_text = true };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    return job.text.?;
}

fn openPage(host: *BrowserHost, url: []const u8) !void {
    var job: Job = .{ .url = url, .html = "<!doctype html><body></body>" };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    // The Browser's current realm is the new page's only from its loop's
    // next turn (it runs on its own thread meanwhile): until then a script
    // runs in the about:blank page it replaced.
    var tries: usize = 0;
    while (tries < 250) : (tries += 1) {
        const href = try textOn(host, "location.href");
        defer testing.allocator.free(href);
        if (std.mem.eql(u8, href, url)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    return error.PageNotShown;
}

fn truthy(host: *BrowserHost, source: []const u8) !bool {
    var job: Job = .{ .source = source };
    try host.call(&job, Job.run);
    if (job.failure) |err| return err;
    return job.result;
}

fn expectOn(host: *BrowserHost, source: []const u8) !void {
    if (!try truthy(host, source)) {
        std.debug.print("false: {s}\n", .{source});
        return error.ScriptAnsweredFalse;
    }
}

/// Until `source` answers true on `host`'s page (its loop runs on its own
/// thread meanwhile).
fn waitOn(host: *BrowserHost, source: []const u8) !void {
    var tries: usize = 0;
    while (tries < 250) : (tries += 1) {
        if (try truthy(host, source)) return;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    std.debug.print("timed out waiting for: {s}\n", .{source});
    return error.TimedOut;
}

fn start(profile: ?*Profile) !*BrowserHost {
    return BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
}

test "a shared Profile: a cookie one Browser's page sets by script reads in the other's, and outlives the first Browser" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const b = try start(profile);
    defer b.stop();
    {
        const a = try start(profile);
        defer a.stop();
        try openPage(a, page_url);
        try openPage(b, page_url);
        try expectOn(b, "location.href === 'http://127.0.0.1/page.html' && document.cookie === ''");
        try expectOn(a, "document.cookie = 'shared=1; path=/'; document.cookie === 'shared=1'");
        try expectOn(b, "document.cookie === 'shared=1'");
    }
    // A ended: the jar is the Profile's, not A's.
    try expectOn(b, "document.cookie === 'shared=1'");
    try openPage(b, page_url);
    try expectOn(b, "document.cookie === 'shared=1'");
}

test "a shared Profile: B's cookieStore hears a change A made" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(profile);
    defer a.stop();
    const b = try start(profile);
    defer b.stop();
    try openPage(a, page_url);
    try openPage(b, page_url);
    try expectOn(b,
        \\globalThis.heard = [];
        \\cookieStore.addEventListener('change', event => {
        \\  for (const item of event.changed) heard.push(item.name + '=' + item.value);
        \\  for (const item of event.deleted) heard.push('-' + item.name);
        \\});
        \\true
    );
    try expectOn(a, "document.cookie = 'told=yes; path=/'; true");
    try waitOn(b, "heard.length > 0");
    try expectOn(b, "heard.join() === 'told=yes'");
    try expectOn(a, "document.cookie = 'told=; expires=Thu, 01 Jan 1970 00:00:00 GMT; path=/'; true");
    try waitOn(b, "heard.length > 1");
    try expectOn(b, "heard.join() === 'told=yes,-told'");
}

/// Answers `/set` with a cookie, `net=1`, and anything else (the page's icon
/// request) with none.
const CookieServer = struct {
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    served: std.atomic.Value(u32) = .init(0),

    fn start(self: *CookieServer) !void {
        self.* = .{ .listener = try LoopbackListener.open(.{}) };
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
    }

    /// The accept thread first, then the listener (tests/support/loopback_listener.zig).
    fn stop(self: *CookieServer) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
    }

    fn serve(self: *CookieServer) void {
        while (self.listener.accept()) |stream| {
            defer stream.close(testing.io);
            self.reply(stream) catch {};
        }
    }

    fn reply(self: *CookieServer, stream: std.Io.net.Stream) !void {
        var input: [8192]u8 = undefined;
        var reader = stream.reader(testing.io, &input);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) try reader.interface.fillMore();
        const head = reader.interface.buffered();
        const line = head[0 .. std.mem.indexOf(u8, head, "\r\n") orelse head.len];
        const set = std.mem.indexOf(u8, line, " /set ") != null;
        if (set) _ = self.served.fetchAdd(1, .acq_rel);
        var output: [0]u8 = .{};
        var writer = stream.writer(testing.io, &output);
        try writer.interface.print("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\n{s}Content-Length: 2\r\nCache-Control: no-store\r\nConnection: close\r\n\r\nok", .{if (set) "Set-Cookie: net=1; Path=/\r\n" else ""});
        try writer.interface.flush();
    }
};

test "a shared Profile: a Set-Cookie on a response A's page fetched reads in B's document.cookie" {
    var server: CookieServer = undefined;
    try server.start();
    defer server.stop();
    var url_buf: [64]u8 = undefined;
    const server_page = try std.fmt.bufPrint(&url_buf, "http://127.0.0.1:{d}/page.html", .{server.listener.port()});

    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(profile);
    defer a.stop();
    const b = try start(profile);
    defer b.stop();
    try openPage(a, server_page);
    try openPage(b, page_url);
    // Below the network: the response's Set-Cookie, stored by A's fetch.
    try expectOn(a, "globalThis.got = null; fetch('/set').then(r => r.text()).then(t => { got = t; }); true");
    try waitOn(a, "got === 'ok'");
    try testing.expectEqual(@as(u32, 1), server.served.load(.acquire));
    try expectOn(b, "document.cookie === 'net=1'");
}

test "a Browser made with no Profile keeps a jar of its own" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const shared = try start(profile);
    defer shared.stop();
    const alone = try start(null);
    defer alone.stop();
    try openPage(shared, page_url);
    try openPage(alone, page_url);
    try expectOn(shared, "document.cookie = 'mine=1; path=/'; true");
    try expectOn(alone, "document.cookie === ''");
}

test "a Profile made in memory: a Browser made on it with a profile directory is refused - the directory is the Profile's (B5c-1)" {
    // Flipped on purpose in lane conc1 B5c-1: a shared Profile may now have
    // a directory (Profile.Options.profile_dir), and a Browser of it names
    // its Profile's own directory or none (tests/html/conc1_profile_dir_test).
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const dir = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(dir);
    try testing.expectError(error.ProfileDirectoryDiffers, BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile, .profile_dir = dir }));
}

/// The jar a Browser's pages use, read on its own thread.
const JarOf = struct {
    jar: ?*anyopaque = null,

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *JarOf = @ptrCast(@alignCast(ctx.?));
        self.jar = b.cookie_jar;
    }
};

test "two Browsers on one Profile hold one jar" {
    const profile = try Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try start(profile);
    defer a.stop();
    const b = try start(profile);
    defer b.stop();
    var of_a: JarOf = .{};
    var of_b: JarOf = .{};
    try a.call(&of_a, JarOf.run);
    try b.call(&of_b, JarOf.run);
    try testing.expect(of_a.jar != null);
    try testing.expectEqual(of_a.jar, of_b.jar);
}
