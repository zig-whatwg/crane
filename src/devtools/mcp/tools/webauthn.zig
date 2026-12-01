//! `configure_webauthn` (`--categoryWebauthn`; lane mcp4, queue item 51):
//! chrome-devtools-mcp v1.13.0's src/tools/webauthn.ts, McpPage's
//! configureWebAuthn, #resolveWebAuthnOptions and #applyWebAuthnConfig
//! (src/McpPage.ts) and formatters/WebAuthnFormatter.ts (Copyright 2026
//! Google LLC, Apache-2.0; THIRD_PARTY_NOTICES.md), translated. The CDP
//! commands are the ones devtools-frontend's WebAuthnModel sends
//! (front_end/core/sdk/WebAuthnModel.ts: setVirtualAuthEnvEnabled ->
//! WebAuthn.enable {enableUI} / WebAuthn.disable, addAuthenticator,
//! removeAuthenticator, setUserVerified, getCredentials), on the page's
//! DevTools universe session as McpPage's `devtoolsUniverse.target` sends
//! them, answered by Crane's CDP WebAuthn domain (lane webauthn1).

const std = @import("std");
const Allocator = std.mem.Allocator;
const registry = @import("../tools.zig");
const Context = registry.Context;
const Tool = registry.Tool;
const session_mod = @import("../session.zig");
const Page = session_mod.Page;
const str = session_mod.str;
const Response = @import("../response.zig").Response;
const client = @import("../client.zig");

pub const list = [_]Tool{
    .{ .name = "configure_webauthn", .page_tool = true, .blocked_by_dialog = false, .category_webauthn = true, .run = configureWebAuthn },
};

/// The authenticator's options (McpPage's WebAuthnOptions).
pub const Options = struct {
    protocol: Protocol,
    transport: Transport,
    has_resident_key: bool,
    has_user_verification: bool,
    is_user_verified: bool,

    /// WEBAUTHN_CREATION_OPTIONS: a change to one of these replaces the
    /// authenticator.
    fn sameCreation(a: Options, b: Options) bool {
        return a.protocol == b.protocol and a.transport == b.transport and
            a.has_resident_key == b.has_resident_key and a.has_user_verification == b.has_user_verification;
    }
};

pub const Protocol = enum { ctap2, u2f };
pub const Transport = enum { internal, usb, nfc, ble, hybrid };

/// McpPage's #webAuthnEnabled and #webAuthnAuthenticator.
pub const State = struct {
    enabled: bool = false,
    authenticator: ?Authenticator = null,

    pub const Authenticator = struct {
        /// The CDP authenticatorId. OWNED.
        id: []u8,
        options: Options,
    };

    pub fn deinit(self: *State, allocator: Allocator) void {
        self.clearAuthenticator(allocator);
    }

    fn clearAuthenticator(self: *State, allocator: Allocator) void {
        if (self.authenticator) |a| allocator.free(a.id);
        self.authenticator = null;
    }

    /// getWebAuthnLabel: "<protocol>/<transport>" while an authenticator
    /// is on the page.
    pub fn label(self: *const State) ?[2][]const u8 {
        const a = self.authenticator orelse return null;
        return .{ @tagName(a.options.protocol), @tagName(a.options.transport) };
    }
};

/// A failure the CDP domain answered: McpPage's catch wraps it.
const CdpError = error{CdpFailed};

fn configureWebAuthn(ctx: *Context, args: std.json.ObjectMap, page: ?*Page, response: *Response) anyerror!void {
    const target = page.?;
    // configureWebAuthn: the page's DevTools universe holds the model.
    const universe = target.debugger_session_id orelse return ctx.fail("WebAuthn is not available for page {d}.", .{target.id});
    const enabled = registry.boolArg(args, "enabled") orelse false;
    const options: ?Options = if (enabled) try resolveOptions(ctx, target, args) else null;
    var cdp_message: []const u8 = "";
    const formatted = applyConfig(ctx, target, universe, options, &cdp_message) catch |err| switch (err) {
        error.CdpFailed => {
            // The catch: forget the authenticator, remove an orphan, and
            // name the page.
            const orphan = target.webauthn.authenticator;
            target.webauthn.enabled = false;
            if (orphan) |o| {
                const params = try std.fmt.allocPrint(ctx.arena, "{{\"authenticatorId\":{f}}}", .{std.json.fmt(o.id, .{})});
                // Already gone, e.g. another client disabled the environment.
                if (ctx.session.client.call("WebAuthn.removeVirtualAuthenticator", params, universe, session_mod.command_timeout_ms)) |r| {
                    var answer = r;
                    answer.deinit();
                } else |call_err| if (call_err == error.OutOfMemory) return error.OutOfMemory;
            }
            target.webauthn.clearAuthenticator(ctx.session.allocator);
            return ctx.fail("Failed to configure WebAuthn for page {d}: {s}", .{ target.id, cdp_message });
        },
        else => return err,
    };
    // McpResponse.attachWebAuthnAuthenticator: WebAuthnFormatter's text.
    response.webauthn = formatted.text;
    response.webauthn_json = formatted.json;
}

/// #resolveWebAuthnOptions: the call's values over the current
/// authenticator's over the defaults; u2f has no resident keys nor user
/// verification.
fn resolveOptions(ctx: *Context, page: *Page, args: std.json.ObjectMap) !Options {
    const current: ?Options = if (page.webauthn.authenticator) |a| a.options else null;
    const protocol = enumArg(Protocol, args, "protocol") orelse if (current) |c| c.protocol else .ctap2;
    const transport = enumArg(Transport, args, "transport") orelse if (current) |c| c.transport else .internal;
    const is_user_verified = registry.boolArg(args, "isUserVerified") orelse if (current) |c| c.is_user_verified else true;
    if (protocol == .u2f) {
        if ((registry.boolArg(args, "hasResidentKey") orelse false) or (registry.boolArg(args, "hasUserVerification") orelse false)) {
            return ctx.fail("protocol 'u2f' does not support hasResidentKey or hasUserVerification. Set them to false or omit them.", .{});
        }
        return .{ .protocol = protocol, .transport = transport, .has_resident_key = false, .has_user_verification = false, .is_user_verified = is_user_verified };
    }
    return .{
        .protocol = protocol,
        .transport = transport,
        .has_resident_key = registry.boolArg(args, "hasResidentKey") orelse if (current) |c| c.has_resident_key else true,
        .has_user_verification = registry.boolArg(args, "hasUserVerification") orelse if (current) |c| c.has_user_verification else true,
        .is_user_verified = is_user_verified,
    };
}

fn enumArg(comptime E: type, args: std.json.ObjectMap, key: []const u8) ?E {
    const text = registry.stringArg(args, key) orelse return null;
    return std.meta.stringToEnum(E, text);
}

/// One WebAuthn command on the universe session; a CDP error is
/// devtools-frontend's throwIfError of Puppeteer's protocol error.
fn send(ctx: *Context, universe: []const u8, method: []const u8, params: []const u8, message: *[]const u8) !client.Response {
    var r = try ctx.session.client.call(method, params, universe, session_mod.command_timeout_ms);
    if (r.errorMessage()) |text| {
        // The universe's session is Puppeteer's: CallbackRegistry rejects
        // with "Protocol error (<method>): <message>", which
        // WebAuthnModel's throwIfError rethrows.
        message.* = try std.fmt.allocPrint(ctx.arena, "Protocol error ({s}): {s}", .{ method, text });
        r.deinit();
        return error.CdpFailed;
    }
    return r;
}

/// #applyWebAuthnConfig, then WebAuthnFormatter.toString: the response's
/// section.
/// The section's text and its structuredContent (WebAuthnFormatter's
/// toString and toJSON).
const Formatted = struct { text: []const u8, json: std.json.Value };

fn applyConfig(ctx: *Context, page: *Page, universe: []const u8, options_opt: ?Options, message: *[]const u8) !Formatted {
    const allocator = ctx.session.allocator;
    const state = &page.webauthn;
    const options = options_opt orelse {
        state.clearAuthenticator(allocator);
        state.enabled = false;
        var r = try send(ctx, universe, "WebAuthn.disable", "{}", message);
        r.deinit();
        // toJSON: null with no authenticator.
        return .{ .text = "No virtual authenticator on this page.", .json = .null };
    };
    if (!state.enabled) {
        var r = try send(ctx, universe, "WebAuthn.enable", "{\"enableUI\":false}", message);
        r.deinit();
        state.enabled = true;
    }
    const replace = if (state.authenticator) |a| !a.options.sameCreation(options) else true;
    if (replace) {
        if (state.authenticator) |a| {
            const params = try std.fmt.allocPrint(ctx.arena, "{{\"authenticatorId\":{f}}}", .{std.json.fmt(a.id, .{})});
            var r = try send(ctx, universe, "WebAuthn.removeVirtualAuthenticator", params, message);
            r.deinit();
            state.clearAuthenticator(allocator);
        }
        // addAuthenticator({...options, protocol, transport,
        // automaticPresenceSimulation: true}).
        const params = try std.fmt.allocPrint(
            ctx.arena,
            "{{\"options\":{{\"protocol\":\"{t}\",\"transport\":\"{t}\",\"hasResidentKey\":{},\"hasUserVerification\":{},\"isUserVerified\":{},\"automaticPresenceSimulation\":true}}}}",
            .{ options.protocol, options.transport, options.has_resident_key, options.has_user_verification, options.is_user_verified },
        );
        var r = try send(ctx, universe, "WebAuthn.addVirtualAuthenticator", params, message);
        defer r.deinit();
        const id = str((r.result() orelse return error.CdpFailed).object.get("authenticatorId"));
        state.authenticator = .{ .id = try allocator.dupe(u8, id), .options = options };
    } else if (options.is_user_verified != state.authenticator.?.options.is_user_verified) {
        const params = try std.fmt.allocPrint(ctx.arena, "{{\"authenticatorId\":{f},\"isUserVerified\":{}}}", .{ std.json.fmt(state.authenticator.?.id, .{}), options.is_user_verified });
        var r = try send(ctx, universe, "WebAuthn.setUserVerified", params, message);
        r.deinit();
        state.authenticator.?.options.is_user_verified = options.is_user_verified;
    }
    const authenticator = state.authenticator.?;
    const params = try std.fmt.allocPrint(ctx.arena, "{{\"authenticatorId\":{f}}}", .{std.json.fmt(authenticator.id, .{})});
    var r = try send(ctx, universe, "WebAuthn.getCredentials", params, message);
    defer r.deinit();
    const credentials: []const std.json.Value = if (r.result()) |result| switch (result.object.get("credentials") orelse .null) {
        .array => |a| a.items,
        else => &.{},
    } else &.{};
    // Copied out of the getCredentials answer, freed on return.
    return .{ .text = try format(ctx.arena, authenticator.options, credentials), .json = try @import("../response.zig").ownJson(ctx.arena, try toJson(ctx.arena, authenticator.options, credentials)) };
}

/// WebAuthnFormatter.toString (formatAuthenticator), its toJSON's
/// credentialId as base64url, "as the page sees PublicKeyCredential.id".
fn format(arena: Allocator, options: Options, credentials: []const std.json.Value) ![]const u8 {
    var out: std.Io.Writer.Allocating = .init(arena);
    const w = &out.writer;
    try w.print("## Virtual authenticator\nprotocol={t}, transport={t}, hasResidentKey={}, hasUserVerification={}, isUserVerified={}", .{
        options.protocol, options.transport, options.has_resident_key, options.has_user_verification, options.is_user_verified,
    });
    if (credentials.len == 0) {
        try w.writeAll("\nNo credentials.");
        return out.written();
    }
    try w.writeAll("\n### Credentials");
    for (credentials) |credential| {
        if (credential != .object) continue;
        const c = credential.object;
        try w.print("\n- credentialId={s}, rpId={s}, discoverable={}, signCount=", .{
            try base64url(arena, str(c.get("credentialId"))),
            if (c.get("rpId")) |rp| if (rp == .string) rp.string else "unknown" else "unknown",
            if (c.get("isResidentCredential")) |v| v == .bool and v.bool else false,
        });
        try writeNumber(w, c.get("signCount") orelse .null);
        const user_name = str(c.get("userName"));
        if (user_name.len != 0) try w.print(", userName={s}", .{user_name});
    }
    return out.written();
}

/// WebAuthnFormatter.toJSON over #applyWebAuthnConfig's object:
/// `{...options, credentials: [{credentialId (base64url), rpId,
/// isResidentCredential, userName, signCount}]}`, undefined members left
/// out as JSON.stringify leaves them.
fn toJson(arena: Allocator, options: Options, credentials: []const std.json.Value) !std.json.Value {
    var o: std.json.ObjectMap = .empty;
    try o.put(arena, "protocol", .{ .string = @tagName(options.protocol) });
    try o.put(arena, "transport", .{ .string = @tagName(options.transport) });
    try o.put(arena, "hasResidentKey", .{ .bool = options.has_resident_key });
    try o.put(arena, "hasUserVerification", .{ .bool = options.has_user_verification });
    try o.put(arena, "isUserVerified", .{ .bool = options.is_user_verified });
    var credentials_json: std.json.Array = .init(arena);
    for (credentials) |credential| {
        if (credential != .object) continue;
        const c = credential.object;
        var entry: std.json.ObjectMap = .empty;
        try entry.put(arena, "credentialId", .{ .string = try base64url(arena, str(c.get("credentialId"))) });
        if (c.get("rpId")) |rp| if (rp == .string) try entry.put(arena, "rpId", rp);
        if (c.get("isResidentCredential")) |v| try entry.put(arena, "isResidentCredential", v);
        if (c.get("userName")) |v| if (v == .string) try entry.put(arena, "userName", v);
        if (c.get("signCount")) |v| try entry.put(arena, "signCount", v);
        try credentials_json.append(.{ .object = entry });
    }
    try o.put(arena, "credentials", .{ .array = credentials_json });
    return .{ .object = o };
}

/// A JSON number as JavaScript's template literal prints it.
fn writeNumber(w: *std.Io.Writer, value: std.json.Value) !void {
    switch (value) {
        .integer => |i| try w.print("{d}", .{i}),
        .float => |f| if (f == @floor(f) and @abs(f) < 1e21) try w.print("{d}", .{@as(i64, @intFromFloat(f))}) else try w.print("{d}", .{f}),
        .number_string => |s| try w.writeAll(s),
        else => try w.writeAll("undefined"),
    }
}

/// Buffer.from(text, 'base64').toString('base64url'): no padding.
fn base64url(arena: Allocator, text: []const u8) ![]const u8 {
    const decoder = std.base64.standard.Decoder;
    const size = decoder.calcSizeForSlice(text) catch return text;
    const bytes = try arena.alloc(u8, size);
    decoder.decode(bytes, text) catch return text;
    const encoder = std.base64.url_safe_no_pad.Encoder;
    const out = try arena.alloc(u8, encoder.calcSize(bytes.len));
    return encoder.encode(out, bytes);
}

test "WebAuthnFormatter: the authenticator line, no credentials, and a credential's base64url id" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const options: Options = .{ .protocol = .ctap2, .transport = .internal, .has_resident_key = true, .has_user_verification = true, .is_user_verified = false };
    try std.testing.expectEqualStrings(
        "## Virtual authenticator\nprotocol=ctap2, transport=internal, hasResidentKey=true, hasUserVerification=true, isUserVerified=false\nNo credentials.",
        try format(arena, options, &.{}),
    );
    const parsed = try std.json.parseFromSliceLeaky(std.json.Value, arena, "[{\"credentialId\":\"+/8=\",\"rpId\":\"a.test\",\"isResidentCredential\":true,\"signCount\":3,\"userName\":\"m\"},{\"credentialId\":\"AQ==\",\"isResidentCredential\":false,\"signCount\":0,\"userName\":\"\"}]", .{});
    try std.testing.expectEqualStrings(
        "## Virtual authenticator\nprotocol=ctap2, transport=internal, hasResidentKey=true, hasUserVerification=true, isUserVerified=false\n### Credentials\n- credentialId=-_8, rpId=a.test, discoverable=true, signCount=3, userName=m\n- credentialId=AQ, rpId=unknown, discoverable=false, signCount=0",
        try format(arena, options, parsed.array.items),
    );
}
