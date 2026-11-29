//! Lane netnav2: how many requests a 401 Basic challenge costs before the
//! prompt, when no one answers prompts (a Browser with no host handler).
//!
//! Fetch's HTTP-network-or-cache fetch step 15.3 prompts only "if request's
//! use-URL-credentials flag is unset or isAuthenticationFetch is true";
//! otherwise step 15.4 runs HTTP-network-or-cache fetch again with
//! isAuthenticationFetch true, which with no credentials in the URL (step
//! 8.21.2.3) sends the same request again, and prompts at ITS 401. A
//! navigation's request sets the flag (HTML "create navigation params by
//! fetching" step 3), so the spec's text costs two requests before a prompt.
//!
//! Probe, 2026-11-28 (lane netnav2 tmp/netnav2/probe: a server logging every
//! request; Chrome 157.0.8103.51 headless, Firefox 161.0 headless, Safari
//! 27.0): a top-level navigation to a 401 Basic URL with no credentials in it
//! reached the server ONCE in all three (the 401 was then prompted for or, in
//! headless Chrome, shown). Chromium's HttpAuthController::
//! SelectNextAuthIdentityToTry tries the URL's identity, the auth cache and
//! default credentials, then none - the prompt - and resends nothing first.
//! User ruling 2026-11-28: prompt at the first 401, as all three browsers do
//! (the stated deviation at http_fetch.zig httpNetworkOrCacheFetchFinish).

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const LoopbackListener = @import("loopback_listener").LoopbackListener;

/// Requests a navigation to a 401 Basic URL with no credentials sends before
/// its 401 is handed on with no one to prompt: the three browsers' 1 (the
/// spec text's would be 2).
const navigation_requests_before_prompt: u32 = 1;

const AuthSite = struct {
    allocator: std.mem.Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    protected_hits: std.atomic.Value(u32) = .init(0),
    authorized_hits: std.atomic.Value(u32) = .init(0),

    fn start(allocator: std.mem.Allocator) !*AuthSite {
        const self = try allocator.create(AuthSite);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, acceptLoop, .{self});
        return self;
    }

    fn stop(self: *AuthSite) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        self.allocator.destroy(self);
    }

    fn url(self: *const AuthSite, buf: []u8, userinfo: []const u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buf, "http://{s}127.0.0.1:{d}{s}", .{ userinfo, self.listener.port(), path });
    }

    fn acceptLoop(self: *AuthSite) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const t = std.Thread.spawn(.{}, serve, .{ self, stream }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            t.detach();
        }
    }

    fn serve(self: *AuthSite, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);
        var in_buf: [4096]u8 = undefined;
        var reader = stream.reader(std.testing.io, &in_buf);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) {
            reader.interface.fillMore() catch return;
        }
        const head = reader.interface.buffered();
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const path = parts.next() orelse return;
        const authorized = std.ascii.findIgnoreCase(head, "\r\nauthorization:") != null;

        var out_buf: [1024]u8 = undefined;
        var writer = stream.writer(std.testing.io, &out_buf);
        if (std.mem.eql(u8, path, "/protected")) {
            if (authorized) {
                _ = self.authorized_hits.fetchAdd(1, .acq_rel);
                const body = "<!doctype html><title>authed</title>";
                writer.interface.print("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n{s}", .{ body.len, body }) catch return;
            } else {
                _ = self.protected_hits.fetchAdd(1, .acq_rel);
                const body = "<!doctype html><title>401</title>";
                writer.interface.print("HTTP/1.1 401 Unauthorized\r\nWWW-Authenticate: Basic realm=\"probe\"\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n{s}", .{ body.len, body }) catch return;
            }
        } else {
            const body = "<!doctype html><title>start</title>";
            writer.interface.print("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: {d}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n{s}", .{ body.len, body }) catch return;
        }
        writer.interface.flush() catch return;
    }
};

fn waitForTitle(browser: *browser_mod.Browser, title: []const u8) !void {
    var waited: usize = 0;
    while (waited < 5_000) : (waited += 10) {
        if (browser.current_context) |page| {
            const value = try page.evaluateScriptToString("document.title", testing.allocator);
            defer testing.allocator.free(value);
            if (std.mem.eql(u8, value, title)) return;
        }
        _ = try browser.runEventLoopBlocking(10);
    }
    return error.TimedOut;
}

test "netnav2: a navigation to a 401 Basic URL with no credentials reaches the server as often as the browsers send it" {
    const site = try AuthSite.start(testing.allocator);
    defer site.stop();
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();

    var start_buf: [96]u8 = undefined;
    try browser.navigate(try site.url(&start_buf, "", "/start"), .window);
    try waitForTitle(browser, "start");

    const page = browser.current_context orelse return error.NoContext;
    const go = try page.evaluateScriptToString("location.href = '/protected'; 'ok'", testing.allocator);
    testing.allocator.free(go);
    // No one answers the prompt: the 401's own document is shown.
    try waitForTitle(browser, "401");
    try testing.expectEqual(navigation_requests_before_prompt, site.protected_hits.load(.acquire));
    try testing.expectEqual(@as(u32, 0), site.authorized_hits.load(.acquire));
}

test "netnav2: a navigation to a 401 Basic URL with credentials resends them once (spec step 15.4, Chrome and Firefox)" {
    // Step 15.3 skips the prompt (use-URL-credentials set, not an
    // authentication fetch); 15.4's authentication fetch sends the URL's
    // credentials (8.21.2.3). The probe: Chrome and Firefox sent the request
    // twice, the second with `Authorization: Basic dTpw`.
    const site = try AuthSite.start(testing.allocator);
    defer site.stop();
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();

    var url_buf: [96]u8 = undefined;
    try browser.navigate(try site.url(&url_buf, "u:p@", "/protected"), .window);
    try waitForTitle(browser, "authed");
    try testing.expectEqual(@as(u32, 1), site.protected_hits.load(.acquire));
    try testing.expectEqual(@as(u32, 1), site.authorized_hits.load(.acquire));
}
