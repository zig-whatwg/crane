//! WebDriver Command Handlers
//!
//! Maps WebDriver HTTP endpoints to browser actions.

const std = @import("std");
const Allocator = std.mem.Allocator;
const protocol = @import("protocol.zig");
const Session = @import("session.zig").Session;
const remote_end = @import("remote_end.zig");
const SessionManager = @import("session.zig").SessionManager;

/// Command result
pub const CommandResult = struct {
    status: std.http.Status,
    body: []const u8,
};

/// Command handler context
pub const CommandContext = struct {
    allocator: Allocator,
    sessions: *SessionManager,
    method: std.http.Method,
    path: []const u8,
    body: []const u8,
};

/// Route a WebDriver command to its handler
pub fn handleCommand(ctx: CommandContext) !CommandResult {
    // Parse path components (use fixed-size buffer)
    var parts_buf: [16][]const u8 = undefined;
    var parts_count: usize = 0;

    var path_iter = std.mem.splitScalar(u8, ctx.path, '/');
    while (path_iter.next()) |part| {
        if (part.len > 0 and parts_count < parts_buf.len) {
            parts_buf[parts_count] = part;
            parts_count += 1;
        }
    }

    const parts = parts_buf[0..parts_count];

    // Route based on path
    if (parts.len == 0) {
        return errorResponse(ctx.allocator, .unknown_command, "Empty path");
    }

    // GET /status
    if (parts.len == 1 and std.mem.eql(u8, parts[0], "status")) {
        if (ctx.method == .GET) {
            return handleStatus(ctx.allocator);
        }
        return errorResponse(ctx.allocator, .unknown_method, "Method not allowed");
    }

    // POST /session - New session
    if (parts.len == 1 and std.mem.eql(u8, parts[0], "session")) {
        if (ctx.method == .POST) {
            return handleNewSession(ctx);
        }
        return errorResponse(ctx.allocator, .unknown_method, "Method not allowed");
    }

    // /session/{sessionId}/...
    if (parts.len >= 2 and std.mem.eql(u8, parts[0], "session")) {
        const session_id = parts[1];
        const session = ctx.sessions.getSession(session_id) orelse {
            return errorResponse(ctx.allocator, .invalid_session_id, "Session not found");
        };

        // DELETE /session/{sessionId} - Delete session
        if (parts.len == 2 and ctx.method == .DELETE) {
            return handleDeleteSession(ctx, session_id);
        }

        // /session/{sessionId}/alert/... - the user prompt commands (W3C
        // WebDriver 16.3-16.6), which work on an open prompt.
        if (parts.len == 4 and std.mem.eql(u8, parts[2], "alert")) {
            return handleAlert(ctx, session, parts[3]);
        }

        // Every other session command but the timeouts first "handles any
        // user prompts" (W3C WebDriver 16.2): an open prompt is dismissed and
        // the command fails with "unexpected alert open" (the default
        // unhandled prompt behaviour, "dismiss and notify").
        if (!(parts.len == 3 and std.mem.eql(u8, parts[2], "timeouts"))) {
            session.handleUserPrompts() catch |err| switch (err) {
                error.UnexpectedAlertOpen => return errorResponse(ctx.allocator, .unexpected_alert_open, "A user prompt was open: it was dismissed"),
            };
        }

        // /session/{sessionId}/url
        if (parts.len == 3 and std.mem.eql(u8, parts[2], "url")) {
            if (ctx.method == .POST) {
                return handleNavigate(ctx, session);
            }
            if (ctx.method == .GET) {
                return handleGetUrl(ctx.allocator, session);
            }
            return errorResponse(ctx.allocator, .unknown_method, "Method not allowed");
        }

        // GET /session/{sessionId}/title
        if (parts.len == 3 and std.mem.eql(u8, parts[2], "title") and ctx.method == .GET) {
            return handleGetTitle(ctx.allocator, session);
        }

        // POST /session/{sessionId}/back, /forward, /refresh (W3C WebDriver
        // 10.3-10.5)
        if (parts.len == 3 and ctx.method == .POST) {
            if (std.mem.eql(u8, parts[2], "back")) return handleHistory(ctx.allocator, session, .back);
            if (std.mem.eql(u8, parts[2], "forward")) return handleHistory(ctx.allocator, session, .forward);
            if (std.mem.eql(u8, parts[2], "refresh")) return handleHistory(ctx.allocator, session, .refresh);
        }

        // /session/{sessionId}/window (W3C WebDriver 11.1-11.5)
        if (parts.len >= 3 and std.mem.eql(u8, parts[2], "window")) {
            if (parts.len == 3) switch (ctx.method) {
                .GET => return handleGetWindowHandle(ctx.allocator, session),
                .POST => return handleSwitchToWindow(ctx, session),
                .DELETE => return handleCloseWindow(ctx, session, session_id),
                else => return errorResponse(ctx.allocator, .unknown_method, "Method not allowed"),
            };
            if (parts.len == 4 and std.mem.eql(u8, parts[3], "handles") and ctx.method == .GET) return handleGetWindowHandles(ctx.allocator, session);
            if (parts.len == 4 and std.mem.eql(u8, parts[3], "new") and ctx.method == .POST) return handleNewWindow(ctx.allocator, session);
        }

        // /session/{sessionId}/timeouts
        if (parts.len == 3 and std.mem.eql(u8, parts[2], "timeouts")) {
            if (ctx.method == .GET) {
                return handleGetTimeouts(ctx.allocator, session);
            }
            if (ctx.method == .POST) {
                return handleSetTimeouts(ctx, session);
            }
            return errorResponse(ctx.allocator, .unknown_method, "Method not allowed");
        }

        // /session/{sessionId}/webauthn/authenticator... - the WebAuthn
        // WebDriver extension commands (WebAuthn 11.3-11.10).
        if (parts.len >= 4 and std.mem.eql(u8, parts[2], "webauthn") and std.mem.eql(u8, parts[3], "authenticator")) {
            return handleWebAuthn(ctx, session, parts[4..]);
        }

        // The commands the remote end runs on the Browser's thread
        // (remote_end.zig): their URI templates.
        if (routeRemote(ctx.method, parts[2..])) |route| {
            return handleRemote(ctx, session, route.command, route.id);
        }

        return errorResponse(ctx.allocator, .unknown_command, "Unknown session command");
    }

    return errorResponse(ctx.allocator, .unknown_command, "Unknown command");
}

/// WebAuthn 11.3-11.10's URI templates under
/// /session/{session id}/webauthn/authenticator:
///   POST   (none)                                  Add Virtual Authenticator
///   DELETE {authenticatorId}                       Remove Virtual Authenticator
///   POST   {authenticatorId}/credential            Add Credential
///   GET    {authenticatorId}/credentials           Get Credentials
///   DELETE {authenticatorId}/credentials/{credentialId}  Remove Credential
///   DELETE {authenticatorId}/credentials           Remove All Credentials
///   POST   {authenticatorId}/uv                    Set User Verified
///   POST   {authenticatorId}/credentials/{credentialId}/props  Set Credential Properties
fn handleWebAuthn(ctx: CommandContext, session: *Session, rest: []const []const u8) !CommandResult {
    const route = routeWebAuthn(ctx.method, rest) orelse return errorResponse(ctx.allocator, .unknown_command, "Unknown WebAuthn command");
    const which = route.command;
    const authenticator_id = route.authenticator_id;
    const credential_id = route.credential_id;
    return handleRemoteWith(ctx, session, switch (which) {
        inline else => |tag| @field(remote_end.Command, @tagName(tag)),
    }, authenticator_id, credential_id);
}

const WebAuthnRoute = struct {
    command: WebAuthnCommand,
    authenticator_id: []const u8 = "",
    credential_id: []const u8 = "",
};

/// The WebAuthn command a method and the path after
/// /session/{id}/webauthn/authenticator name, with its URI variables.
fn routeWebAuthn(method: std.http.Method, rest: []const []const u8) ?WebAuthnRoute {
    switch (rest.len) {
        0 => if (method == .POST) return .{ .command = .add_virtual_authenticator },
        1 => if (method == .DELETE) return .{ .command = .remove_virtual_authenticator, .authenticator_id = rest[0] },
        2 => {
            const id = rest[0];
            if (std.mem.eql(u8, rest[1], "credential") and method == .POST) return .{ .command = .add_credential, .authenticator_id = id };
            if (std.mem.eql(u8, rest[1], "credentials") and method == .GET) return .{ .command = .get_credentials, .authenticator_id = id };
            if (std.mem.eql(u8, rest[1], "credentials") and method == .DELETE) return .{ .command = .remove_all_credentials, .authenticator_id = id };
            if (std.mem.eql(u8, rest[1], "uv") and method == .POST) return .{ .command = .set_user_verified, .authenticator_id = id };
        },
        3 => if (std.mem.eql(u8, rest[1], "credentials") and method == .DELETE) {
            return .{ .command = .remove_credential, .authenticator_id = rest[0], .credential_id = rest[2] };
        },
        4 => if (std.mem.eql(u8, rest[1], "credentials") and std.mem.eql(u8, rest[3], "props") and method == .POST) {
            return .{ .command = .set_credential_properties, .authenticator_id = rest[0], .credential_id = rest[2] };
        },
        else => {},
    }
    return null;
}

test "the WebAuthn extension commands' URI templates route (WebAuthn 11.3-11.10)" {
    const Case = struct { method: std.http.Method, rest: []const []const u8, command: ?WebAuthnCommand, auth: []const u8 = "", cred: []const u8 = "" };
    const cases = [_]Case{
        .{ .method = .POST, .rest = &.{}, .command = .add_virtual_authenticator },
        .{ .method = .GET, .rest = &.{}, .command = null },
        .{ .method = .DELETE, .rest = &.{"a1"}, .command = .remove_virtual_authenticator, .auth = "a1" },
        .{ .method = .POST, .rest = &.{ "a1", "credential" }, .command = .add_credential, .auth = "a1" },
        .{ .method = .GET, .rest = &.{ "a1", "credentials" }, .command = .get_credentials, .auth = "a1" },
        .{ .method = .DELETE, .rest = &.{ "a1", "credentials" }, .command = .remove_all_credentials, .auth = "a1" },
        .{ .method = .DELETE, .rest = &.{ "a1", "credentials", "AQID" }, .command = .remove_credential, .auth = "a1", .cred = "AQID" },
        .{ .method = .POST, .rest = &.{ "a1", "uv" }, .command = .set_user_verified, .auth = "a1" },
        .{ .method = .POST, .rest = &.{ "a1", "credentials", "AQID", "props" }, .command = .set_credential_properties, .auth = "a1", .cred = "AQID" },
        .{ .method = .POST, .rest = &.{ "a1", "credentials", "AQID", "other" }, .command = null },
    };
    for (cases) |case| {
        const route = routeWebAuthn(case.method, case.rest);
        if (case.command) |want| {
            try std.testing.expectEqual(want, route.?.command);
            try std.testing.expectEqualStrings(case.auth, route.?.authenticator_id);
            try std.testing.expectEqualStrings(case.cred, route.?.credential_id);
        } else try std.testing.expect(route == null);
    }
}

/// GET /status
fn handleStatus(allocator: Allocator) !CommandResult {
    const status = .{
        .ready = true,
        .message = "Crane WebDriver ready",
    };
    return .{
        .status = .ok,
        .body = try protocol.Response.success(allocator, status),
    };
}

/// POST /session
fn handleNewSession(ctx: CommandContext) !CommandResult {
    _ = protocol.NewSessionRequest.parse(ctx.allocator, ctx.body) catch {};

    const session = ctx.sessions.createSession() catch |err| {
        std.log.err("Failed to create session: {}", .{err});
        return errorResponse(ctx.allocator, .session_not_created, "Failed to create browser session");
    };

    // se:cdp (Selenium 4) and goog:chromeOptions.debuggerAddress
    // (chromedriver): the session's Browser over the Chrome DevTools
    // Protocol, as Playwright's SELENIUM_REMOTE_URL route takes it
    // (devtools_endpoint.zig). A build without CDP answers neither.
    session.cdp.start(ctx.allocator, session.host) catch |err| {
        const any: anyerror = err;
        if (any != error.CdpNotBuilt) std.log.warn("WebDriver: the session's CDP endpoint did not start: {}", .{err});
    };
    var url_buffer: [160]u8 = undefined;
    var address_buffer: [32]u8 = undefined;
    const cdp_url = session.cdp.url(&url_buffer);
    const debugger_address = session.cdp.debuggerAddress(&address_buffer);

    const Capabilities = struct {
        base: protocol.SessionInfo.SessionCapabilities = .{},
        @"se:cdp": ?[]const u8 = null,
        @"goog:chromeOptions": ?struct { debuggerAddress: []const u8 } = null,

        pub fn jsonStringify(self: @This(), jws: anytype) !void {
            try jws.beginObject();
            inline for (@typeInfo(protocol.SessionInfo.SessionCapabilities).@"struct".field_names) |name| {
                try jws.objectField(name);
                try jws.write(@field(self.base, name));
            }
            if (self.@"se:cdp") |v| {
                try jws.objectField("se:cdp");
                try jws.write(v);
            }
            if (self.@"goog:chromeOptions") |v| {
                try jws.objectField("goog:chromeOptions");
                try jws.write(v);
            }
            // WebAuthn 11.1: the endpoint node supports every Virtual
            // Authenticators command.
            try jws.objectField("webauthn:virtualAuthenticators");
            try jws.write(true);
            // 11.1.1: the authenticator extensions its virtual
            // authenticators carry out (credentials.automation's
            // supported_extensions).
            inline for (.{ "credBlob", "largeBlob", "prf" }) |extension| {
                try jws.objectField("webauthn:extension:" ++ extension);
                try jws.write(true);
            }
            try jws.endObject();
        }
    };
    const info = .{
        .sessionId = session.id,
        .capabilities = Capabilities{
            .@"se:cdp" = cdp_url,
            .@"goog:chromeOptions" = if (debugger_address) |a| .{ .debuggerAddress = a } else null,
        },
    };

    return .{
        .status = .ok,
        .body = try protocol.Response.success(ctx.allocator, info),
    };
}

/// DELETE /session/{sessionId}
fn handleDeleteSession(ctx: CommandContext, session_id: []const u8) !CommandResult {
    if (ctx.sessions.deleteSession(session_id)) {
        return .{
            .status = .ok,
            .body = try protocol.Response.successNull(ctx.allocator),
        };
    }
    return errorResponse(ctx.allocator, .invalid_session_id, "Session not found");
}

/// POST /session/{sessionId}/url
fn handleNavigate(ctx: CommandContext, session: *Session) !CommandResult {
    const parsed = protocol.NavigateRequest.parse(ctx.allocator, ctx.body) catch {
        return errorResponse(ctx.allocator, .invalid_argument, "Invalid navigate request");
    };
    defer parsed.deinit();
    const req = parsed.value;

    session.navigate(req.url) catch |err| {
        std.log.err("Navigation failed: {}", .{err});
        return switch (err) {
            error.NoSuchWindow => errorResponse(ctx.allocator, .no_such_window, "No window"),
            error.Timeout => errorResponse(ctx.allocator, .timeout, "The page load timed out"),
            error.InvalidUrl => errorResponse(ctx.allocator, .invalid_argument, "Invalid URL"),
            else => errorResponse(ctx.allocator, .unknown_error, "Navigation failed"),
        };
    };

    return .{
        .status = .ok,
        .body = try protocol.Response.successNull(ctx.allocator),
    };
}

/// /session/{sessionId}/alert/dismiss, /accept (POST), /text (GET, POST).
fn handleAlert(ctx: CommandContext, session: *Session, action: []const u8) !CommandResult {
    const allocator = ctx.allocator;
    const result: anyerror!?[]u8 = if (std.mem.eql(u8, action, "dismiss") and ctx.method == .POST)
        if (session.dismissAlert()) null else |err| err
    else if (std.mem.eql(u8, action, "accept") and ctx.method == .POST)
        if (session.acceptAlert()) null else |err| err
    else if (std.mem.eql(u8, action, "text") and ctx.method == .GET)
        if (session.alertText(allocator)) |text| text else |err| err
    else if (std.mem.eql(u8, action, "text") and ctx.method == .POST) blk: {
        const parsed = std.json.parseFromSlice(struct { text: []const u8 }, allocator, ctx.body, .{ .ignore_unknown_fields = true }) catch
            return errorResponse(allocator, .invalid_argument, "Send Alert Text needs a string 'text'");
        defer parsed.deinit();
        break :blk if (session.sendAlertText(parsed.value.text)) null else |err| err;
    } else return errorResponse(allocator, .unknown_command, "Unknown alert command");
    const text = result catch |err| return switch (err) {
        error.NoSuchAlert => errorResponse(allocator, .no_such_alert, "No user prompt is open"),
        error.ElementNotInteractable => errorResponse(allocator, .element_not_interactable, "The open prompt takes no text"),
        else => errorResponse(allocator, .unknown_error, "The user prompt could not be handled"),
    };
    if (text) |t| {
        defer allocator.free(t);
        return .{ .status = .ok, .body = try protocol.Response.success(allocator, t) };
    }
    return .{ .status = .ok, .body = try protocol.Response.successNull(allocator) };
}

/// POST /session/{sessionId}/back, /forward, /refresh: the browser's own
/// back, forward and reload (HTML traverse the history by a delta, reload),
/// then the wait for the navigation to complete.
fn handleHistory(allocator: Allocator, session: *Session, action: enum { back, forward, refresh }) !CommandResult {
    const result = switch (action) {
        .back => session.back(),
        .forward => session.forward(),
        .refresh => session.refresh(),
    };
    result catch |err| return switch (err) {
        error.NoSuchWindow => errorResponse(allocator, .no_such_window, "No window"),
        error.Timeout => errorResponse(allocator, .timeout, "The page load timed out"),
        else => errorResponse(allocator, .unknown_error, "Navigation failed"),
    };
    return .{ .status = .ok, .body = try protocol.Response.successNull(allocator) };
}

/// GET /session/{sessionId}/window
fn handleGetWindowHandle(allocator: Allocator, session: *Session) !CommandResult {
    const handle = session.windowHandle(allocator) catch return errorResponse(allocator, .no_such_window, "No window");
    defer allocator.free(handle);
    return .{ .status = .ok, .body = try protocol.Response.success(allocator, handle) };
}

/// GET /session/{sessionId}/window/handles
fn handleGetWindowHandles(allocator: Allocator, session: *Session) !CommandResult {
    const handles = session.windowHandles(allocator) catch return errorResponse(allocator, .unknown_error, "No handles");
    defer {
        for (handles) |h| allocator.free(h);
        allocator.free(handles);
    }
    return .{ .status = .ok, .body = try protocol.Response.success(allocator, handles) };
}

/// POST /session/{sessionId}/window {handle}
fn handleSwitchToWindow(ctx: CommandContext, session: *Session) !CommandResult {
    const parsed = std.json.parseFromSlice(struct { handle: []const u8 }, ctx.allocator, ctx.body, .{ .ignore_unknown_fields = true }) catch
        return errorResponse(ctx.allocator, .invalid_argument, "Invalid handle");
    defer parsed.deinit();
    session.switchToWindow(parsed.value.handle) catch return errorResponse(ctx.allocator, .no_such_window, "No such window");
    return .{ .status = .ok, .body = try protocol.Response.successNull(ctx.allocator) };
}

/// DELETE /session/{sessionId}/window: the remaining handles; with none
/// left the session ends (W3C WebDriver 11.2 step 5).
fn handleCloseWindow(ctx: CommandContext, session: *Session, session_id: []const u8) !CommandResult {
    const closed = session.closeWindow(ctx.allocator) catch return errorResponse(ctx.allocator, .no_such_window, "No window");
    defer {
        for (closed.handles) |h| ctx.allocator.free(h);
        ctx.allocator.free(closed.handles);
    }
    const body = try protocol.Response.success(ctx.allocator, closed.handles);
    if (closed.ended) _ = ctx.sessions.deleteSession(session_id);
    return .{ .status = .ok, .body = body };
}

/// POST /session/{sessionId}/window/new
fn handleNewWindow(allocator: Allocator, session: *Session) !CommandResult {
    const handle = session.newWindow(allocator) catch return errorResponse(allocator, .unknown_error, "No new window");
    defer allocator.free(handle);
    return .{ .status = .ok, .body = try protocol.Response.success(allocator, .{ .handle = handle, .type = "tab" }) };
}

/// GET /session/{sessionId}/url
fn handleGetUrl(allocator: Allocator, session: *Session) !CommandResult {
    const url = session.getUrl(allocator) catch |err| {
        std.log.err("Get URL failed: {}", .{err});
        return errorResponse(allocator, .no_such_window, "No window");
    };
    defer allocator.free(url);

    return .{
        .status = .ok,
        .body = try protocol.Response.success(allocator, url),
    };
}

/// GET /session/{sessionId}/title
fn handleGetTitle(allocator: Allocator, session: *Session) !CommandResult {
    const title = session.getTitle(allocator) catch |err| {
        std.log.err("Get title failed: {}", .{err});
        return errorResponse(allocator, .no_such_window, "No window");
    };
    defer allocator.free(title);

    return .{
        .status = .ok,
        .body = try protocol.Response.success(allocator, title),
    };
}

/// GET /session/{sessionId}/timeouts
fn handleGetTimeouts(allocator: Allocator, session: *Session) !CommandResult {
    return .{
        .status = .ok,
        .body = try protocol.Response.success(allocator, session.timeouts),
    };
}

/// POST /session/{sessionId}/timeouts
fn handleSetTimeouts(ctx: CommandContext, session: *Session) !CommandResult {
    const timeouts = protocol.Timeouts.parse(ctx.allocator, ctx.body) catch {
        return errorResponse(ctx.allocator, .invalid_argument, "Invalid timeouts");
    };

    if (timeouts.script) |v| session.timeouts.script = v;
    if (timeouts.pageLoad) |v| session.timeouts.pageLoad = v;
    if (timeouts.implicit) |v| session.timeouts.implicit = v;

    return .{
        .status = .ok,
        .body = try protocol.Response.successNull(ctx.allocator),
    };
}

/// The WebAuthn extension commands, as the remote end names them.
const WebAuthnCommand = @import("state_commands.zig").WebAuthnCommand;

/// A remote end command (remote_end.zig): run on the session's Browser
/// thread, its answer as the response - success data as "value", or the
/// error.
fn handleRemote(ctx: CommandContext, session: *Session, command: remote_end.Command, id: []const u8) !CommandResult {
    return handleRemoteWith(ctx, session, command, id, "");
}

fn handleRemoteWith(ctx: CommandContext, session: *Session, command: remote_end.Command, id: []const u8, id2: []const u8) !CommandResult {
    const answer = session.runRemote(ctx.allocator, command, id, id2, ctx.body) catch |err| return switch (err) {
        error.InvalidJson => errorResponse(ctx.allocator, .invalid_argument, "The request body is not JSON"),
        error.Timeout => errorResponse(ctx.allocator, .timeout, "The browser did not answer the command"),
        error.BrowserGone => errorResponse(ctx.allocator, .no_such_window, "The browser has ended"),
        else => errorResponse(ctx.allocator, .unknown_error, "The command failed"),
    };
    defer answer.deinit(ctx.allocator);
    return switch (answer) {
        .success => |json| .{ .status = .ok, .body = try std.fmt.allocPrint(ctx.allocator, "{{\"value\":{s}}}", .{json}) },
        .failure => |f| errorResponse(ctx.allocator, f.code, f.message),
    };
}

const RemoteRoute = struct {
    command: remote_end.Command,
    /// The template's URL variable: an element id or a shadow id.
    id: []const u8 = "",
};

/// The remote end command a method and the path after /session/{session id}
/// name (W3C WebDriver's table of endpoints), with its URL variable.
fn routeRemote(method: std.http.Method, rest: []const []const u8) ?RemoteRoute {
    const is = std.mem.eql;
    switch (rest.len) {
        1 => {
            if (method == .POST and is(u8, rest[0], "frame")) return .{ .command = .switch_to_frame };
            if (method == .POST and is(u8, rest[0], "element")) return .{ .command = .find_element };
            if (method == .POST and is(u8, rest[0], "elements")) return .{ .command = .find_elements };
            if (is(u8, rest[0], "cookie")) {
                if (method == .GET) return .{ .command = .get_all_cookies };
                if (method == .DELETE) return .{ .command = .delete_all_cookies };
            }
            if (is(u8, rest[0], "actions")) {
                if (method == .POST) return .{ .command = .perform_actions };
                if (method == .DELETE) return .{ .command = .release_actions };
            }
            // The Permissions specification's extension command (B.1.1).
            if (method == .POST and is(u8, rest[0], "permissions")) return .{ .command = .set_permission };
        },
        2 => {
            if (method == .POST and is(u8, rest[0], "frame") and is(u8, rest[1], "parent")) return .{ .command = .switch_to_parent_frame };
            if (method == .GET and is(u8, rest[0], "element") and is(u8, rest[1], "active")) return .{ .command = .get_active_element };
            if (method == .POST and is(u8, rest[0], "execute") and is(u8, rest[1], "sync")) return .{ .command = .execute_script };
            if (method == .POST and is(u8, rest[0], "execute") and is(u8, rest[1], "async")) return .{ .command = .execute_async_script };
            if (is(u8, rest[0], "window") and is(u8, rest[1], "rect")) {
                if (method == .GET) return .{ .command = .get_window_rect };
                if (method == .POST) return .{ .command = .set_window_rect };
            }
            if (method == .POST and is(u8, rest[0], "window") and is(u8, rest[1], "minimize")) return .{ .command = .minimize_window };
            if (method == .GET and is(u8, rest[0], "cookie")) return .{ .command = .get_named_cookie, .id = rest[1] };
        },
        3 => {
            const id = rest[1];
            if (is(u8, rest[0], "element")) {
                if (method == .POST and is(u8, rest[2], "element")) return .{ .command = .find_element_from_element, .id = id };
                if (method == .POST and is(u8, rest[2], "elements")) return .{ .command = .find_elements_from_element, .id = id };
                if (method == .GET and is(u8, rest[2], "shadow")) return .{ .command = .get_element_shadow_root, .id = id };
                if (method == .POST and is(u8, rest[2], "click")) return .{ .command = .element_click, .id = id };
                if (method == .POST and is(u8, rest[2], "value")) return .{ .command = .element_send_keys, .id = id };
                if (method == .GET and is(u8, rest[2], "computedrole")) return .{ .command = .get_computed_role, .id = id };
                if (method == .GET and is(u8, rest[2], "computedlabel")) return .{ .command = .get_computed_label, .id = id };
            }
            if (is(u8, rest[0], "shadow") and method == .POST) {
                if (is(u8, rest[2], "element")) return .{ .command = .find_element_from_shadow_root, .id = id };
                if (is(u8, rest[2], "elements")) return .{ .command = .find_elements_from_shadow_root, .id = id };
            }
        },
        else => {},
    }
    return null;
}

test "the remote end commands' URI templates route (W3C WebDriver 11.6-11.7, 12.3, 13.2)" {
    const Case = struct { method: std.http.Method, rest: []const []const u8, command: ?remote_end.Command, id: []const u8 = "" };
    const cases = [_]Case{
        .{ .method = .POST, .rest = &.{"frame"}, .command = .switch_to_frame },
        .{ .method = .POST, .rest = &.{ "frame", "parent" }, .command = .switch_to_parent_frame },
        .{ .method = .POST, .rest = &.{"element"}, .command = .find_element },
        .{ .method = .POST, .rest = &.{"elements"}, .command = .find_elements },
        .{ .method = .GET, .rest = &.{ "element", "active" }, .command = .get_active_element },
        .{ .method = .POST, .rest = &.{ "element", "e1", "element" }, .command = .find_element_from_element, .id = "e1" },
        .{ .method = .POST, .rest = &.{ "element", "e1", "elements" }, .command = .find_elements_from_element, .id = "e1" },
        .{ .method = .GET, .rest = &.{ "element", "e1", "shadow" }, .command = .get_element_shadow_root, .id = "e1" },
        .{ .method = .POST, .rest = &.{ "shadow", "s1", "element" }, .command = .find_element_from_shadow_root, .id = "s1" },
        .{ .method = .POST, .rest = &.{ "shadow", "s1", "elements" }, .command = .find_elements_from_shadow_root, .id = "s1" },
        .{ .method = .POST, .rest = &.{ "execute", "sync" }, .command = .execute_script },
        .{ .method = .POST, .rest = &.{ "execute", "async" }, .command = .execute_async_script },
        .{ .method = .POST, .rest = &.{ "element", "e1", "click" }, .command = .element_click, .id = "e1" },
        .{ .method = .POST, .rest = &.{ "element", "e1", "value" }, .command = .element_send_keys, .id = "e1" },
        .{ .method = .GET, .rest = &.{ "element", "e1", "computedrole" }, .command = .get_computed_role, .id = "e1" },
        .{ .method = .GET, .rest = &.{ "element", "e1", "computedlabel" }, .command = .get_computed_label, .id = "e1" },
        .{ .method = .GET, .rest = &.{ "window", "rect" }, .command = .get_window_rect },
        .{ .method = .POST, .rest = &.{ "window", "rect" }, .command = .set_window_rect },
        .{ .method = .POST, .rest = &.{ "window", "minimize" }, .command = .minimize_window },
        .{ .method = .GET, .rest = &.{"cookie"}, .command = .get_all_cookies },
        .{ .method = .GET, .rest = &.{ "cookie", "c1" }, .command = .get_named_cookie, .id = "c1" },
        .{ .method = .DELETE, .rest = &.{"cookie"}, .command = .delete_all_cookies },
        .{ .method = .POST, .rest = &.{"actions"}, .command = .perform_actions },
        .{ .method = .DELETE, .rest = &.{"actions"}, .command = .release_actions },
        .{ .method = .POST, .rest = &.{"permissions"}, .command = .set_permission },
        .{ .method = .GET, .rest = &.{"element"}, .command = null },
        .{ .method = .POST, .rest = &.{ "element", "active" }, .command = null },
        .{ .method = .POST, .rest = &.{ "shadow", "s1", "shadow" }, .command = null },
    };
    for (cases) |case| {
        const route = routeRemote(case.method, case.rest);
        if (case.command) |want| {
            try std.testing.expectEqual(want, route.?.command);
            try std.testing.expectEqualStrings(case.id, route.?.id);
        } else try std.testing.expect(route == null);
    }
}

/// Create error response
fn errorResponse(allocator: Allocator, code: protocol.ErrorCode, message: []const u8) !CommandResult {
    return .{
        .status = code.httpStatus(),
        .body = try protocol.Response.err(allocator, code, message),
    };
}
