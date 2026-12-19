//! Lane webauthn1: every way a WebAuthn ceremony ends (integrator ruling D6,
//! 2026-11-28: "a leak-checked test covers each ending (timeout, abort,
//! document detached mid-ceremony, tab closed mid-ceremony)"), with the
//! Browser's pending ceremonies (credentials.client.Ceremonies) counted
//! after each: a ceremony that ended holds nothing.
//!
//! The authenticator never answers (CDP automaticPresenceSimulation false,
//! WebDriver's isUserConsenting false), so each request stays issued until
//! its lifetimeTimer, its signal or its environment ends it.

const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const replay = @import("cdpr_replay.zig");
const cdp = @import("cdp_client.zig");
const site_mod = @import("cdpt2_site.zig");
const browser_mod = @import("browser");
const devtools = @import("devtools");
const credentials = @import("credentials");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const LeakChecked = replay.LeakChecked;

const Fixture = struct {
    allocator: std.mem.Allocator,
    site: *site_mod.Site,
    host: *BrowserHost,
    tab: Browser.TabId,
    server: *devtools.Server,
    client: *cdp.Client,
    session: []u8,

    fn open(allocator: std.mem.Allocator) !Fixture {
        const site = try site_mod.Site.start(allocator);
        errdefer site.stop();
        const host = try BrowserHost.start(allocator, .{});
        errdefer host.stop();
        const tab = try host.createTab(.{});
        try navigate(allocator, host, tab, site);
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        errdefer server.stop();
        var path_buf: [96]u8 = undefined;
        const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buf, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
        errdefer client.close();
        var self: Fixture = .{ .allocator = allocator, .site = site, .host = host, .tab = tab, .server = server, .client = client, .session = &.{} };
        self.session = try self.attachTo(tab);
        return self;
    }

    fn navigate(allocator: std.mem.Allocator, host: *BrowserHost, tab: Browser.TabId, site: *site_mod.Site) !void {
        var url_buf: [96]u8 = undefined;
        const url = try std.fmt.bufPrint(&url_buf, "http://localhost:{d}/echo", .{site.listener.port()});
        const loaded = try host.navigate(allocator, tab, url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) });
        allocator.free(loaded);
    }

    /// A session on the page target of tab `tab`, OWNED.
    fn attachTo(self: *Fixture, tab: Browser.TabId) ![]u8 {
        var targets = try self.client.call("Target.getTargets", "{}", "");
        defer targets.deinit();
        var target_id: []const u8 = "";
        var count: usize = 0;
        for (cdp.at(targets.value, "result.targetInfos").?.array.items) |info| {
            if (!std.mem.eql(u8, cdp.stringAt(info, "type") orelse "", "page")) continue;
            count += 1;
            target_id = cdp.stringAt(info, "targetId").?;
        }
        _ = tab;
        var params_buf: [128]u8 = undefined;
        var attached = try self.client.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buf, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target_id}), "");
        defer attached.deinit();
        return self.allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId").?);
    }

    fn close(self: *Fixture) void {
        self.allocator.free(self.session);
        self.client.close();
        self.server.stop();
        self.host.stop();
        self.site.stop();
    }

    fn call(self: *Fixture, session: []const u8, method: []const u8, params: []const u8) !void {
        var r = try self.client.call(method, params, session);
        defer r.deinit();
        if (cdp.at(r.value, "error") != null) return error.CommandFailed;
    }

    /// A virtual authenticator that never collects the user's consent.
    fn silentAuthenticator(self: *Fixture, session: []const u8) !void {
        try self.call(session, "WebAuthn.enable", "{}");
        try self.call(session, "WebAuthn.addVirtualAuthenticator", "{\"options\":{\"protocol\":\"ctap2\",\"transport\":\"usb\",\"automaticPresenceSimulation\":false}}");
    }

    /// Runtime.evaluate (awaiting a promise) of `expression` on `session`:
    /// its string result, OWNED.
    fn evaluate(self: *Fixture, session: []const u8, expression: []const u8) ![]u8 {
        var params: std.ArrayList(u8) = .empty;
        defer params.deinit(self.allocator);
        try params.appendSlice(self.allocator, "{\"awaitPromise\":true,\"returnByValue\":true,\"expression\":");
        const quoted = try std.json.Stringify.valueAlloc(self.allocator, expression, .{});
        defer self.allocator.free(quoted);
        try params.appendSlice(self.allocator, quoted);
        try params.appendSlice(self.allocator, "}");
        var response = try self.client.call("Runtime.evaluate", params.items, session);
        defer response.deinit();
        const value = cdp.stringAt(response.value, "result.result.value") orelse {
            // What the page threw instead, for the failure's log.
            std.debug.print("evaluate: no string result; exception: {s}\n", .{cdp.stringAt(response.value, "result.exceptionDetails.exception.description") orelse cdp.stringAt(response.value, "result.exceptionDetails.text") orelse "(none)"});
            return error.NoStringResult;
        };
        return self.allocator.dupe(u8, value);
    }

    /// The Browser's pending ceremonies.
    fn pending(self: *Fixture) !usize {
        const Count = struct {
            n: usize = 0,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                const registry = b.scope.existing(credentials.client.Ceremonies) orelse return;
                c.n = registry.list.items.len;
            }
        };
        var count: Count = .{};
        try self.host.call(&count, Count.run);
        return count.n;
    }
};

const options =
    \\{publicKey: {
    \\  challenge: new Uint8Array(16), rp: {name: "Crane"},
    \\  user: {id: new Uint8Array([7]), name: "u", displayName: "U"},
    \\  pubKeyCredParams: [{type: "public-key", alg: -7}],
;

test "a ceremony whose lifetimeTimer expires rejects with NotAllowedError and holds nothing" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    var f = try Fixture.open(gpa.allocator());
    defer f.close();
    try f.silentAuthenticator(f.session);
    const answer = try f.evaluate(f.session, "navigator.credentials.create(" ++ options ++ " timeout: 50}}).then(() => 'resolved', e => e.name)");
    defer f.allocator.free(answer);
    try testing.expectEqualStrings("NotAllowedError", answer);
    try testing.expectEqual(@as(usize, 0), try f.pending());
}

test "an aborted ceremony rejects with its signal's reason and holds nothing" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    var f = try Fixture.open(gpa.allocator());
    defer f.close();
    try f.silentAuthenticator(f.session);
    const answer = try f.evaluate(f.session,
        \\(() => {
        \\  const controller = new AbortController();
        \\  const p = navigator.credentials.create(
    ++ options ++
        \\ timeout: 60000}, signal: controller.signal});
        \\  controller.abort("stop");
        \\  return p.then(() => 'resolved', e => String(e));
        \\})()
    );
    defer f.allocator.free(answer);
    try testing.expectEqualStrings("stop", answer);
    try testing.expectEqual(@as(usize, 0), try f.pending());
    // An already-aborted signal rejects without a ceremony.
    const early = try f.evaluate(f.session, "navigator.credentials.get({publicKey: {challenge: new Uint8Array(1)}, signal: AbortSignal.abort()}).then(() => 'resolved', e => e.name)");
    defer f.allocator.free(early);
    try testing.expectEqualStrings("AbortError", early);
    try testing.expectEqual(@as(usize, 0), try f.pending());
}

test "a frame's document detached mid-ceremony drops its ceremony" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    var f = try Fixture.open(gpa.allocator());
    defer f.close();
    try f.silentAuthenticator(f.session);
    const answer = try f.evaluate(f.session,
        \\(async () => {
        \\  const frame = document.createElement('iframe');
        \\  frame.src = '/echo';
        \\  await new Promise(resolve => { frame.onload = resolve; document.documentElement.append(frame); });
        \\  frame.contentWindow.navigator.credentials.create(
    ++ options ++
        \\ timeout: 60000}});
        \\  return 'issued';
        \\})()
    );
    defer f.allocator.free(answer);
    try testing.expectEqualStrings("issued", answer);
    try testing.expectEqual(@as(usize, 1), try f.pending());
    // Removed, then a turn of the page's loop: the frame's document is
    // destroyed, and its unloading document cleanup steps ran.
    const removed = try f.evaluate(f.session, "(document.querySelector('iframe').remove(), new Promise(r => setTimeout(() => r('removed'), 10)))");
    defer f.allocator.free(removed);
    try testing.expectEqualStrings("removed", removed);
    try testing.expectEqual(@as(usize, 0), try f.pending());
}

test "a tab closed mid-ceremony drops its ceremony" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    var f = try Fixture.open(gpa.allocator());
    defer f.close();
    try f.silentAuthenticator(f.session);
    const answer = try f.evaluate(f.session, "(navigator.credentials.create(" ++ options ++ " timeout: 60000}}), 'issued')");
    defer f.allocator.free(answer);
    try testing.expectEqualStrings("issued", answer);
    try testing.expectEqual(@as(usize, 1), try f.pending());
    // A second tab keeps the Browser; the first closes with its ceremony.
    const other = try f.host.createTab(.{});
    try Fixture.navigate(f.allocator, f.host, other, f.site);
    try f.host.closeTab(f.tab, .{});
    try testing.expectEqual(@as(usize, 0), try f.pending());
}

test "an authenticator the user touches that cannot do the request ends the ceremony at once; one never touched leaves it waiting" {
    // Integrator ruling Q3 (2026-11-28 5:15 AM ET): Chrome's
    // SignalFailureToRequestDelegate ends such a request with
    // NotAllowedError at once - never for a user who does not consent.
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    var f = try Fixture.open(gpa.allocator());
    defer f.close();
    // A user who never consents, on an authenticator with no resident
    // keys: a request for one waits.
    try f.silentAuthenticator(f.session);
    const waiting = try f.evaluate(f.session,
        \\(() => {
        \\  window.controller = new AbortController();
        \\  const p = navigator.credentials.create(
    ++ options ++
        \\ authenticatorSelection: {residentKey: "required"}, timeout: 60000}, signal: controller.signal}).then(() => 'resolved', e => e.name);
        \\  return Promise.race([p, new Promise(r => setTimeout(() => r('waiting'), 200))]);
        \\})()
    );
    defer f.allocator.free(waiting);
    try testing.expectEqualStrings("waiting", waiting);
    try testing.expectEqual(@as(usize, 1), try f.pending());
    const aborted = try f.evaluate(f.session, "(controller.abort(), new Promise(r => setTimeout(() => r('aborted'), 10)))");
    defer f.allocator.free(aborted);
    try testing.expectEqualStrings("aborted", aborted);
    try testing.expectEqual(@as(usize, 0), try f.pending());

    // A user who consents (automatic presence) on the same kind of
    // authenticator: the touch ends the request, not its lifetimeTimer -
    // the longest there is (client.max_timeout_ms, 120 s), which a page
    // timer of half that gives up before (a give-up, never a bound: no
    // clock is read; lane count1).
    try f.call(f.session, "WebAuthn.disable", "{}");
    try f.call(f.session, "WebAuthn.enable", "{}");
    try f.call(f.session, "WebAuthn.addVirtualAuthenticator", "{\"options\":{\"protocol\":\"ctap2\",\"transport\":\"usb\",\"automaticPresenceSimulation\":true}}");
    const ended = try f.evaluate(f.session,
        \\Promise.race([
        \\  navigator.credentials.create(
    ++ options ++
        \\ authenticatorSelection: {residentKey: "required"}, timeout: 120000}}).then(() => 'resolved', e => e.name),
        \\  new Promise(r => setTimeout(() => r('still waiting at the give-up'), 60000)),
        \\])
    );
    defer f.allocator.free(ended);
    try testing.expectEqualStrings("NotAllowedError", ended);
    try testing.expectEqual(@as(usize, 0), try f.pending());
}
