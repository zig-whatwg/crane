//! HTML 4.6.7 hyperlink auditing (lane flakes8, queue 151, GitHub #103): a
//! hyperlink's ping goes on when the navigation it accompanies aborts the
//! document that sent it.
//!
//! Following a hyperlink audits it, then navigates; the navigation a page
//! starts aborts its active document at once (HTMLIFrameElement
//! runBeforeUnload, navigate step 24.3), in the same task as the click. The
//! ping's request leaves on the Browser's network thread, so a ping the
//! abort cancelled reached the server only when that thread had sent it
//! first (html/semantics/links/hyperlink-auditing/headers.optional.html,
//! flaky). The browsers never cancel a ping with its document: Blink's
//! PingLoader::SendLinkAuditPing and WebKit's PingLoader::startPingLoad make
//! it a keepalive load, which document loader cancellation leaves (Blink
//! ResourceFetcher::StopFetching, kExcludingKeepaliveLoaders); Gecko's
//! SendPing (docshell/base/nsPingListener.cpp) gives its channel a load
//! group of its own, not the document's.
//!
//! The test makes the order certain: the host page holds all six of the
//! origin's connection slots (network_context.max_connections_per_host) with
//! fetches the server answers only when released, so the ping waits for a
//! slot when the click aborts its document - a page with six loads in flight
//! is that page. Released, the slots go to the waiters, and the ping must be
//! among them.
//!
//! Pages come from a loopback HTTP server (module1_http_server.zig) through
//! the Browser's proxy, so their URLs are HTTP.
//!
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const platform = @import("platform");
const engine = @import("engine");
const browser_mod = @import("browser");
const http = @import("module1_http_server.zig");

const Browser = browser_mod.Browser;

const host_url = "http://flakes8.test/host.html";

const routes = [_]http.Route{
    .{ .path = "/frame.html", .content_type = "text/html", .body = "<!doctype html><title>frame</title><body>" },
    .{ .path = "/next.html", .content_type = "text/html", .body = "<!doctype html><title>next</title>" },
    .{ .path = "/ping", .content_type = "text/plain", .body = "" },
    // Answered only once the test releases it: six of them hold the origin's
    // six connection slots.
    .{ .path = "/held", .content_type = "text/plain", .body = "held", .held = true },
};

const Fixture = struct {
    server: *http.Server,
    browser: *Browser,
    proxy_buf: [64]u8 = undefined,

    fn start() !*Fixture {
        const self = try testing.allocator.create(Fixture);
        errdefer testing.allocator.destroy(self);
        self.server = try http.Server.start(testing.allocator, &routes);
        errdefer self.server.stop();
        const proxy = try self.server.proxyUrl(&self.proxy_buf);
        self.browser = try Browser.init(testing.allocator, .{
            .snapshot_path = "",
            .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
        });
        errdefer self.browser.deinit();
        try self.browser.navigateWithOptions(host_url, .window, .{ .skip_load = true });
        const context = self.browser.current_context orelse return error.NoPage;
        try context.loadHTML("<!doctype html><iframe id=i src=/frame.html></iframe>", .{ .base_url = host_url });
        return self;
    }

    fn stop(self: *Fixture) void {
        self.browser.deinit();
        self.server.stop();
        testing.allocator.destroy(self);
    }

    fn realm(self: *Fixture) !runtime.Context {
        return self.browser.getRealm() orelse error.NoRealm;
    }

    /// Turn the loop until `source`, evaluated in the host page, is "true";
    /// bounded only to stop a test that never meets its condition.
    fn turnUntil(self: *Fixture, source: []const u8) !void {
        const deadline = platform.monotonicMillis() + 30_000;
        while (true) {
            const answer = try evaluateIn(try self.realm(), source);
            defer testing.allocator.free(answer);
            if (std.mem.eql(u8, answer, "true")) return;
            if (platform.monotonicMillis() >= deadline) return error.ConditionNeverMet;
            _ = try self.browser.runEventLoopBlocking(10);
        }
    }

    /// Turn the loop until the server has had `n` requests for `path`;
    /// bounded the same way.
    fn awaitRequests(self: *Fixture, comptime path: []const u8, n: u32) !void {
        const deadline = platform.monotonicMillis() + 30_000;
        while (self.server.count(path) < n) {
            if (platform.monotonicMillis() >= deadline) return error.RequestsNeverArrived;
            _ = try self.browser.runEventLoopBlocking(10);
        }
    }
};

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

/// `source` evaluated in `realm`, ToString'd: owned by testing.allocator.
fn evaluateIn(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
}

test "a link's ping is sent although the navigation it accompanies aborts the frame's document while the ping waits for a connection" {
    const fixture = try Fixture.start();
    defer fixture.stop();
    try fixture.turnUntil("i.contentDocument.readyState === 'complete' && i.contentDocument.title === 'frame'");

    // Six fetches of the host page - a document the click does not abort -
    // take the origin's six connection slots and stay at the server.
    const started = try evaluateIn(try fixture.realm(), "for (let k = 0; k < 6; k++) fetch('/held'); 'started'");
    defer testing.allocator.free(started);
    try testing.expectEqualStrings("started", started);
    try fixture.awaitRequests("/held", 6);

    // WPT's shape (headers.optional.html): an a element appended to the
    // frame's body and clicked from the host page. The click audits it -
    // the ping waits for a slot - then navigates the frame, whose document
    // the navigation aborts before click() returns.
    const clicked = try evaluateIn(try fixture.realm(), "const a = document.createElement('a'); a.ping = '/ping'; a.href = '/next.html';" ++
        " i.contentDocument.body.append(a); a.click(); 'clicked'");
    defer testing.allocator.free(clicked);
    try testing.expectEqualStrings("clicked", clicked);
    try testing.expectEqual(@as(u32, 0), fixture.server.count("/ping"));

    // The slots come back: the frame's navigation and its ping both go out.
    fixture.server.release("/held");
    try fixture.turnUntil("i.contentDocument.title === 'next'");
    try fixture.awaitRequests("/ping", 1);
    try testing.expectEqual(@as(u32, 1), fixture.server.count("/ping"));
}
