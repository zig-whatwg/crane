//! Lane webauthn1: the CDP WebAuthn domain on a page session, driven the way
//! chrome-devtools-mcp v1.13.0's configure_webauthn drives it (src/McpPage.ts
//! #applyWebAuthnConfig: WebAuthn.enable {enableUI:false},
//! addVirtualAuthenticator, setUserVerified, getCredentials,
//! removeVirtualAuthenticator, disable) while the page registers and uses a
//! passkey with navigator.credentials - and Chromium's error answers
//! (content/browser/devtools/protocol/webauthn_handler.cc).
//!
//! The page is http://localhost:<port>: a secure context whose effective
//! domain is a valid domain (an IP address is not, WebAuthn 5.1.3 step 7).

const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const replay = @import("cdpr_replay.zig");
const cdp = @import("cdp_client.zig");
const site_mod = @import("cdpt2_site.zig");
const browser_mod = @import("browser");
const devtools = @import("devtools");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const LeakChecked = replay.LeakChecked;

const Page = struct {
    allocator: std.mem.Allocator,
    site: *site_mod.Site,
    host: *BrowserHost,
    server: *devtools.Server,
    client: *cdp.Client,
    session: []u8,

    fn open(allocator: std.mem.Allocator) !Page {
        const site = try site_mod.Site.start(allocator);
        errdefer site.stop();
        const host = try BrowserHost.start(allocator, .{});
        errdefer host.stop();
        const tab = try host.createTab(.{});
        var url_buf: [96]u8 = undefined;
        const url = try std.fmt.bufPrint(&url_buf, "http://localhost:{d}/echo", .{site.listener.port()});
        const loaded = try host.navigate(allocator, tab, url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) });
        allocator.free(loaded);
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        errdefer server.stop();
        var path_buf: [96]u8 = undefined;
        const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buf, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
        errdefer client.close();
        const session = try attach(allocator, client);
        return .{ .allocator = allocator, .site = site, .host = host, .server = server, .client = client, .session = session };
    }

    fn attach(allocator: std.mem.Allocator, client: *cdp.Client) ![]u8 {
        var targets = try client.call("Target.getTargets", "{}", "");
        defer targets.deinit();
        const infos = cdp.at(targets.value, "result.targetInfos").?.array.items;
        var target_id: []const u8 = "";
        for (infos) |info| {
            if (std.mem.eql(u8, cdp.stringAt(info, "type") orelse "", "page")) target_id = cdp.stringAt(info, "targetId").?;
        }
        var params_buf: [128]u8 = undefined;
        var attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buf, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target_id}), "");
        defer attached.deinit();
        return allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId").?);
    }

    fn close(self: *Page) void {
        self.allocator.free(self.session);
        self.client.close();
        self.server.stop();
        self.host.stop();
        self.site.stop();
    }

    fn call(self: *Page, method: []const u8, params: []const u8) !std.json.Parsed(std.json.Value) {
        return self.client.call(method, params, self.session);
    }

    /// Runtime.evaluate with awaitPromise; the result's string value, OWNED.
    fn evaluate(self: *Page, expression: []const u8) ![]u8 {
        var params: std.ArrayList(u8) = .empty;
        defer params.deinit(self.allocator);
        try params.appendSlice(self.allocator, "{\"awaitPromise\":true,\"returnByValue\":true,\"expression\":");
        const quoted = try std.json.Stringify.valueAlloc(self.allocator, expression, .{});
        defer self.allocator.free(quoted);
        try params.appendSlice(self.allocator, quoted);
        try params.appendSlice(self.allocator, "}");
        var response = try self.call("Runtime.evaluate", params.items);
        defer response.deinit();
        const value = cdp.stringAt(response.value, "result.result.value") orelse {
            // What the page threw instead, for the failure's log.
            std.debug.print("evaluate: no string result; exception: {s}\n", .{cdp.stringAt(response.value, "result.exceptionDetails.exception.description") orelse cdp.stringAt(response.value, "result.exceptionDetails.text") orelse "(none)"});
            return error.NoStringResult;
        };
        return self.allocator.dupe(u8, value);
    }
};

/// A JSON number as f64, however it was written (crdtp writes doubles).
fn number(value: ?std.json.Value) f64 {
    return switch (value orelse return std.math.nan(f64)) {
        .integer => |n| @floatFromInt(n),
        .float => |f| f,
        .number_string => |t| std.fmt.parseFloat(f64, t) catch std.math.nan(f64),
        else => std.math.nan(f64),
    };
}

fn expectError(response: std.json.Value, code: i64, message: []const u8) !void {
    try testing.expectEqual(code, cdp.at(response, "error.code").?.integer);
    try testing.expectEqualStrings(message, cdp.stringAt(response, "error.message").?);
}

const create_script =
    \\navigator.credentials.create({publicKey: {
    \\  challenge: new Uint8Array(16),
    \\  rp: {name: "Crane"},
    \\  user: {id: new Uint8Array([1, 2, 3]), name: "madeline", displayName: "Madeline"},
    \\  pubKeyCredParams: [{type: "public-key", alg: -7}],
    \\  authenticatorSelection: {residentKey: "required", userVerification: "required"},
    \\}}).then(c => c.type + " " + c.authenticatorAttachment + " " + c.response.getTransports().join(), e => "rejected " + e.name)
;

const get_discouraged_script =
    \\navigator.credentials.get({publicKey: {challenge: new Uint8Array(8), userVerification: "discouraged"}})
    \\  .then(c => c.type + " " + (c.response.userHandle ? new Uint8Array(c.response.userHandle).join() : "null"), e => "rejected " + e.name)
;

const get_script =
    \\navigator.credentials.get({publicKey: {challenge: new Uint8Array(8), userVerification: "required"}})
    \\  .then(c => c.type + " " + (c.response.userHandle ? new Uint8Array(c.response.userHandle).join() : "null"), e => "rejected " + e.name)
;

test "configure_webauthn's CDP sequence: a passkey made and used by the page, events to the session that added the authenticator" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();
    var page = try Page.open(allocator);
    defer page.close();

    // No environment yet: Chromium's server error.
    {
        var r = try page.call("WebAuthn.addVirtualAuthenticator", "{\"options\":{\"protocol\":\"ctap2\",\"transport\":\"internal\"}}");
        defer r.deinit();
        try expectError(r.value, -32000, "The Virtual Authenticator Environment has not been enabled for this session");
    }
    {
        var r = try page.call("WebAuthn.enable", "{\"enableUI\":false}");
        defer r.deinit();
        try testing.expect(cdp.at(r.value, "error") == null);
    }
    // U2F speaks over every transport but hybrid (cable): Chromium 157
    // device/fido/virtual_u2f_device.cc VirtualU2fDevice::IsTransportSupported
    // takes usb, ble, nfc, internal and smart-card, whatever
    // kCableNotSupportedOnU2f's text says (lane mcp4, [ruling mcp4-5]; the
    // differential's webauthn case: chrome-devtools-mcp's u2f/internal).
    {
        var r = try page.call("WebAuthn.addVirtualAuthenticator", "{\"options\":{\"protocol\":\"u2f\",\"transport\":\"hybrid\"}}");
        defer r.deinit();
        try expectError(r.value, -32602, "U2F only supports the \"usb\", \"ble\" and \"nfc\" transports");
    }
    for ([_][]const u8{ "internal", "smart-card" }) |transport| {
        var buf: [128]u8 = undefined;
        var r = try page.call("WebAuthn.addVirtualAuthenticator", try std.fmt.bufPrint(&buf, "{{\"options\":{{\"protocol\":\"u2f\",\"transport\":\"{s}\"}}}}", .{transport}));
        defer r.deinit();
        const u2f_id = cdp.stringAt(r.value, "result.authenticatorId") orelse {
            std.log.err("u2f over {s} refused", .{transport});
            return error.TestUnexpectedResult;
        };
        var remove_buf: [128]u8 = undefined;
        var removed = try page.call("WebAuthn.removeVirtualAuthenticator", try std.fmt.bufPrint(&remove_buf, "{{\"authenticatorId\":\"{s}\"}}", .{u2f_id}));
        defer removed.deinit();
        try testing.expect(cdp.at(removed.value, "error") == null);
    }
    // largeBlob needs a CTAP 2.1 authenticator with resident keys.
    {
        var r = try page.call("WebAuthn.addVirtualAuthenticator", "{\"options\":{\"protocol\":\"ctap2\",\"transport\":\"usb\",\"hasResidentKey\":true,\"hasLargeBlob\":true}}");
        defer r.deinit();
        try expectError(r.value, -32602, "Specified options require a CTAP 2.1 authenticator");
    }
    // McpPage's authenticator: ctap2, internal, resident keys, user verification.
    var add = try page.call("WebAuthn.addVirtualAuthenticator", "{\"options\":{\"protocol\":\"ctap2\",\"transport\":\"internal\",\"hasResidentKey\":true,\"hasUserVerification\":true,\"isUserVerified\":true,\"automaticPresenceSimulation\":true}}");
    defer add.deinit();
    const id = cdp.stringAt(add.value, "result.authenticatorId").?;
    try testing.expectEqual(@as(usize, 36), id.len);
    // One internal authenticator per environment.
    {
        var r = try page.call("WebAuthn.addVirtualAuthenticator", "{\"options\":{\"protocol\":\"ctap2\",\"transport\":\"internal\"}}");
        defer r.deinit();
        try expectError(r.value, -32602, "Chrome only supports one internal authenticator per environment");
    }
    var params_buf: [256]u8 = undefined;
    {
        var r = try page.call("WebAuthn.getCredentials", try std.fmt.bufPrint(&params_buf, "{{\"authenticatorId\":\"{s}\"}}", .{id}));
        defer r.deinit();
        try testing.expectEqual(@as(usize, 0), cdp.at(r.value, "result.credentials").?.array.items.len);
    }

    // The page registers a passkey: credentialAdded reaches this session.
    const created = try page.evaluate(create_script);
    defer allocator.free(created);
    try testing.expectEqualStrings("public-key platform internal", created);
    {
        var event = try page.client.waitEvent("WebAuthn.credentialAdded");
        defer event.deinit();
        try testing.expectEqualStrings(id, cdp.stringAt(event.value, "params.authenticatorId").?);
        try testing.expect(cdp.at(event.value, "params.credential.isResidentCredential").?.bool);
        try testing.expectEqualStrings("localhost", cdp.stringAt(event.value, "params.credential.rpId").?);
        try testing.expectEqualStrings("madeline", cdp.stringAt(event.value, "params.credential.userName").?);
        try testing.expectEqualStrings("AQID", cdp.stringAt(event.value, "params.credential.userHandle").?);
    }
    {
        var r = try page.call("WebAuthn.getCredentials", try std.fmt.bufPrint(&params_buf, "{{\"authenticatorId\":\"{s}\"}}", .{id}));
        defer r.deinit();
        const list = cdp.at(r.value, "result.credentials").?.array.items;
        try testing.expectEqual(@as(usize, 1), list.len);
        try testing.expectEqual(@as(f64, 0), number(cdp.at(list[0], "signCount")));
    }

    // It signs in with it: the discoverable credential and its user handle.
    const asserted = try page.evaluate(get_script);
    defer allocator.free(asserted);
    try testing.expectEqualStrings("public-key 1,2,3", asserted);
    {
        var event = try page.client.waitEvent("WebAuthn.credentialAsserted");
        defer event.deinit();
        try testing.expectEqualStrings(id, cdp.stringAt(event.value, "params.authenticatorId").?);
    }

    // Failed user verification: NotAllowedError.
    {
        var r = try page.call("WebAuthn.setUserVerified", try std.fmt.bufPrint(&params_buf, "{{\"authenticatorId\":\"{s}\",\"isUserVerified\":false}}", .{id}));
        defer r.deinit();
        try testing.expect(cdp.at(r.value, "error") == null);
    }
    const refused = try page.evaluate(get_script);
    defer allocator.free(refused);
    try testing.expectEqualStrings("rejected NotAllowedError", refused);

    // An unknown authenticator.
    {
        var r = try page.call("WebAuthn.removeVirtualAuthenticator", "{\"authenticatorId\":\"no-such-authenticator\"}");
        defer r.deinit();
        try expectError(r.value, -32602, "Could not find a Virtual Authenticator matching the ID");
    }
    // configure_webauthn {enabled: false}: WebAuthn.disable ends the
    // environment with its authenticators.
    {
        var r = try page.call("WebAuthn.disable", "{}");
        defer r.deinit();
        try testing.expect(cdp.at(r.value, "error") == null);
    }
    {
        var r = try page.call("WebAuthn.getCredentials", try std.fmt.bufPrint(&params_buf, "{{\"authenticatorId\":\"{s}\"}}", .{id}));
        defer r.deinit();
        try expectError(r.value, -32000, "The Virtual Authenticator Environment has not been enabled for this session");
    }
}

test "addCredential, getCredential, setCredentialProperties and removeCredential follow webauthn_handler.cc" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();
    var page = try Page.open(allocator);
    defer page.close();
    {
        var r = try page.call("WebAuthn.enable", "{}");
        defer r.deinit();
    }
    var add = try page.call("WebAuthn.addVirtualAuthenticator", "{\"options\":{\"protocol\":\"ctap2\",\"transport\":\"usb\",\"hasResidentKey\":true}}");
    defer add.deinit();
    const id = cdp.stringAt(add.value, "result.authenticatorId").?;
    // A P-256 PKCS#8 key (RFC 5958), base64: d = 1.
    const key = "MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGhRANCAARrF9Hy4SxCR/i85uVjpEDydwN9gS3rM6D0oTlF2JjClk/jQuL+Gn+bjufrSnwPnhYrzjNXazFezsu2QGg3v1H1";
    var body_buf: [1024]u8 = undefined;
    // A resident credential needs a user handle.
    {
        var r = try page.call("WebAuthn.addCredential", try std.fmt.bufPrint(&body_buf, "{{\"authenticatorId\":\"{s}\",\"credential\":{{\"credentialId\":\"AQID\",\"isResidentCredential\":true,\"rpId\":\"localhost\",\"privateKey\":\"{s}\",\"signCount\":0}}}}", .{ id, key }));
        defer r.deinit();
        try expectError(r.value, -32602, "The User Handle is required for Resident Credentials");
    }
    // A signature counter below -1.
    {
        var r = try page.call("WebAuthn.addCredential", try std.fmt.bufPrint(&body_buf, "{{\"authenticatorId\":\"{s}\",\"credential\":{{\"credentialId\":\"AQID\",\"isResidentCredential\":false,\"rpId\":\"localhost\",\"privateKey\":\"{s}\",\"signCount\":-2}}}}", .{ id, key }));
        defer r.deinit();
        try expectError(r.value, -32602, "Signature counter must be greater than or equal to -1");
    }
    {
        var r = try page.call("WebAuthn.addCredential", try std.fmt.bufPrint(&body_buf, "{{\"authenticatorId\":\"{s}\",\"credential\":{{\"credentialId\":\"AQID\",\"isResidentCredential\":true,\"rpId\":\"localhost\",\"privateKey\":\"{s}\",\"userHandle\":\"dXNlcg==\",\"userName\":\"u\",\"signCount\":7}}}}", .{ id, key }));
        defer r.deinit();
        try testing.expect(cdp.at(r.value, "error") == null);
    }
    {
        var r = try page.call("WebAuthn.getCredential", try std.fmt.bufPrint(&body_buf, "{{\"authenticatorId\":\"{s}\",\"credentialId\":\"AQID\"}}", .{id}));
        defer r.deinit();
        try testing.expectEqualStrings(key, cdp.stringAt(r.value, "result.credential.privateKey").?);
        try testing.expectEqualStrings("dXNlcg==", cdp.stringAt(r.value, "result.credential.userHandle").?);
        try testing.expectEqual(@as(f64, 7), number(cdp.at(r.value, "result.credential.signCount")));
    }
    // The page signs in with the injected passkey: its counter moves to 8.
    const asserted = try page.evaluate(get_discouraged_script);
    defer allocator.free(asserted);
    try testing.expectEqualStrings("public-key 117,115,101,114", asserted);
    {
        var r = try page.call("WebAuthn.setCredentialProperties", try std.fmt.bufPrint(&body_buf, "{{\"authenticatorId\":\"{s}\",\"credentialId\":\"AQID\",\"backupEligibility\":true,\"signCount\":-1}}", .{id}));
        defer r.deinit();
        try testing.expect(cdp.at(r.value, "error") == null);
    }
    {
        var r = try page.call("WebAuthn.getCredential", try std.fmt.bufPrint(&body_buf, "{{\"authenticatorId\":\"{s}\",\"credentialId\":\"AQID\"}}", .{id}));
        defer r.deinit();
        try testing.expect(cdp.at(r.value, "result.credential.backupEligibility").?.bool);
        try testing.expectEqual(@as(f64, -1), number(cdp.at(r.value, "result.credential.signCount")));
    }
    {
        var r = try page.call("WebAuthn.removeCredential", try std.fmt.bufPrint(&body_buf, "{{\"authenticatorId\":\"{s}\",\"credentialId\":\"AQID\"}}", .{id}));
        defer r.deinit();
        try testing.expect(cdp.at(r.value, "error") == null);
        var event = try page.client.waitEvent("WebAuthn.credentialDeleted");
        defer event.deinit();
        try testing.expectEqualStrings("AQID", cdp.stringAt(event.value, "params.credentialId").?);
    }
    {
        var r = try page.call("WebAuthn.removeCredential", try std.fmt.bufPrint(&body_buf, "{{\"authenticatorId\":\"{s}\",\"credentialId\":\"AQID\"}}", .{id}));
        defer r.deinit();
        try expectError(r.value, -32602, "Could not find a credential matching the ID");
    }
}

test "a session's end disables the tab's environment" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();
    var page = try Page.open(allocator);
    defer page.close();
    {
        var r = try page.call("WebAuthn.enable", "{}");
        defer r.deinit();
    }
    {
        var r = try page.call("WebAuthn.addVirtualAuthenticator", "{\"options\":{\"protocol\":\"ctap2\",\"transport\":\"usb\"}}");
        defer r.deinit();
        try testing.expect(cdp.at(r.value, "error") == null);
    }
    {
        var params_buf: [128]u8 = undefined;
        var r = try page.client.call("Target.detachFromTarget", try std.fmt.bufPrint(&params_buf, "{{\"sessionId\":\"{s}\"}}", .{page.session}), "");
        defer r.deinit();
    }
    allocator.free(page.session);
    page.session = try Page.attach(allocator, page.client);
    {
        var r = try page.call("WebAuthn.addVirtualAuthenticator", "{\"options\":{\"protocol\":\"ctap2\",\"transport\":\"usb\"}}");
        defer r.deinit();
        try expectError(r.value, -32000, "The Virtual Authenticator Environment has not been enabled for this session");
    }
}
