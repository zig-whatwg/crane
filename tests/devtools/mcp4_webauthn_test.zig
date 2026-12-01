//! Lane mcp4 (queue item 51): configure_webauthn under --categoryWebauthn,
//! as chrome-devtools-mcp v1.13.0 answers it (src/tools/webauthn.ts,
//! McpPage.configureWebAuthn / #resolveWebAuthnOptions /
//! #applyWebAuthnConfig, formatters/WebAuthnFormatter.ts, McpResponse's
//! " webauthn=<protocol>/<transport>" page label) over webauthn1's CDP
//! WebAuthn domain, while the page registers and uses a passkey. The
//! differential's "webauthn:" case is the same sequence against the
//! reference.
//!
//! The page is http://localhost:<port>: a secure context whose effective
//! domain is a valid domain (WebAuthn 5.1.3 step 7).

const std = @import("std");
const testing = std.testing;
const Harness = @import("mcp1_harness.zig").Harness;
const site_mod = @import("cdpt2_site.zig");

const create_script =
    \\async () => navigator.credentials.create({publicKey: {
    \\  challenge: new Uint8Array(16),
    \\  rp: {name: "Crane"},
    \\  user: {id: new Uint8Array([1, 2, 3]), name: "madeline", displayName: "Madeline"},
    \\  pubKeyCredParams: [{type: "public-key", alg: -7}],
    \\  authenticatorSelection: {residentKey: "required", userVerification: "required"},
    \\}}).then(c => c.type + " " + c.authenticatorAttachment, e => "rejected " + e.name)
;

const get_script =
    \\async () => navigator.credentials.get({publicKey: {challenge: new Uint8Array(8), userVerification: "required"}})
    \\  .then(c => c.type + " " + new Uint8Array(c.response.userHandle).join(), e => "rejected " + e.name)
;

fn has(text: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, text, needle) != null;
}

fn expectHas(text: []const u8, needle: []const u8) !void {
    if (!has(text, needle)) {
        std.log.err("expected {f} in {f}", .{ std.json.fmt(needle, .{}), std.json.fmt(text, .{}) });
        return error.TestUnexpectedResult;
    }
}

fn evaluate(h: *Harness, script: []const u8) ![]const u8 {
    const a = h.arena.allocator();
    const r = try h.tool("evaluate_script", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"function\":{f}}}", .{std.json.fmt(script, .{})}));
    try testing.expect(!r.is_error);
    return r.text;
}

test "configure_webauthn is listed only under --categoryWebauthn" {
    {
        var h: Harness = .{};
        try h.start();
        defer h.stop();
        try testing.expect(try h.definition("configure_webauthn") == null);
    }
    var h: Harness = .{ .options = .{ .category_webauthn = true } };
    try h.start();
    defer h.stop();
    const d = (try h.definition("configure_webauthn")) orelse return error.TestUnexpectedResult;
    const properties = d.object.get("inputSchema").?.object.get("properties").?.object;
    for ([_][]const u8{ "pageId", "enabled", "protocol", "transport", "hasResidentKey", "hasUserVerification", "isUserVerified" }) |name| {
        try testing.expect(properties.get(name) != null);
    }
}

test "configure_webauthn: an authenticator, the page's passkey, a replacement, u2f and its refusals, disabling" {
    const site = try site_mod.Site.start(testing.allocator);
    defer site.stop();
    var h: Harness = .{ .options = .{ .category_webauthn = true } };
    try h.start();
    defer h.stop();
    const a = h.arena.allocator();
    var url_buf: [96]u8 = undefined;
    const url = try std.fmt.bufPrint(&url_buf, "http://localhost:{d}/echo", .{site.listener.port()});
    _ = try h.tool("navigate_page", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":\"{s}\"}}", .{url}));

    // The defaults: ctap2, internal, resident keys, user verification.
    const enabled = try h.tool("configure_webauthn", "{\"pageId\":1,\"enabled\":true}");
    try testing.expect(!enabled.is_error);
    try testing.expectEqualStrings(
        "## Virtual authenticator\nprotocol=ctap2, transport=internal, hasResidentKey=true, hasUserVerification=true, isUserVerified=true\nNo credentials.",
        enabled.text,
    );
    try expectHas((try h.tool("list_pages", "{}")).text, " webauthn=ctap2/internal");

    // The page registers a passkey; isUserVerified alone changes in place,
    // so the credential stays and is listed with its base64url id.
    try expectHas(try evaluate(&h, create_script), "public-key platform");
    const unverified = try h.tool("configure_webauthn", "{\"pageId\":1,\"enabled\":true,\"isUserVerified\":false}");
    try testing.expect(!unverified.is_error);
    try expectHas(unverified.text, "protocol=ctap2, transport=internal, hasResidentKey=true, hasUserVerification=true, isUserVerified=false\n### Credentials\n- credentialId=");
    try expectHas(unverified.text, ", rpId=localhost, discoverable=true, signCount=0, userName=madeline");
    const id_start = std.mem.indexOf(u8, unverified.text, "credentialId=").? + "credentialId=".len;
    const id_end = std.mem.indexOfScalarPos(u8, unverified.text, id_start, ',').?;
    for (unverified.text[id_start..id_end]) |c| try testing.expect(std.ascii.isAlphanumeric(c) or c == '-' or c == '_');
    // A failed verification refuses the sign-in.
    try expectHas(try evaluate(&h, get_script), "rejected NotAllowedError");

    // u2f takes neither resident keys nor user verification.
    const refused = try h.tool("configure_webauthn", "{\"pageId\":1,\"enabled\":true,\"protocol\":\"u2f\",\"hasResidentKey\":true}");
    try testing.expect(refused.is_error);
    try expectHas(refused.text, "Error: protocol 'u2f' does not support hasResidentKey or hasUserVerification. Set them to false or omit them.");
    // u2f over the kept "internal" transport: a U2F device Chromium's
    // VirtualU2fDevice takes (IsTransportSupported); the creation options
    // changed, so the authenticator is replaced and has no credentials.
    const u2f_internal = try h.tool("configure_webauthn", "{\"pageId\":1,\"enabled\":true,\"protocol\":\"u2f\"}");
    try testing.expect(!u2f_internal.is_error);
    try testing.expectEqualStrings(
        "## Virtual authenticator\nprotocol=u2f, transport=internal, hasResidentKey=false, hasUserVerification=false, isUserVerified=false\nNo credentials.",
        u2f_internal.text,
    );
    try expectHas((try h.tool("list_pages", "{}")).text, " webauthn=u2f/internal");
    // u2f over hybrid: the CDP domain refuses the replacement, and the page
    // is left with no authenticator.
    const u2f_hybrid = try h.tool("configure_webauthn", "{\"pageId\":1,\"enabled\":true,\"transport\":\"hybrid\"}");
    try testing.expect(u2f_hybrid.is_error);
    try expectHas(u2f_hybrid.text, "Error: Failed to configure WebAuthn for page 1: Protocol error (WebAuthn.addVirtualAuthenticator): U2F only supports the \"usb\", \"ble\" and \"nfc\" transports");
    try testing.expect(!has((try h.tool("list_pages", "{}")).text, "webauthn="));
    // A u2f security key: no resident keys, no user verification; with no
    // current authenticator, isUserVerified is the default again.
    const u2f = try h.tool("configure_webauthn", "{\"pageId\":1,\"enabled\":true,\"protocol\":\"u2f\",\"transport\":\"usb\"}");
    try testing.expect(!u2f.is_error);
    try testing.expectEqualStrings(
        "## Virtual authenticator\nprotocol=u2f, transport=usb, hasResidentKey=false, hasUserVerification=false, isUserVerified=true\nNo credentials.",
        u2f.text,
    );
    try expectHas((try h.tool("list_pages", "{}")).text, " webauthn=u2f/usb");

    // enabled=false removes it; twice is the same answer.
    for (0..2) |_| {
        const off = try h.tool("configure_webauthn", "{\"pageId\":1,\"enabled\":false}");
        try testing.expect(!off.is_error);
        try testing.expectEqualStrings("No virtual authenticator on this page.", off.text);
    }
    try testing.expect(!has((try h.tool("list_pages", "{}")).text, "webauthn="));
}
