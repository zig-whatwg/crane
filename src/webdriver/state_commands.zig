//! The remote end's commands that read or set a browsing context's state:
//! the window commands (11.8), the cookie commands (14), computed role and
//! label (12.4.9-12.4.10), the Permissions specification's Set Permission
//! extension command (Permissions B.1.1) and WebAuthn's (11.3-11.10).
//!
//! Moved from the WPT runner's test driver (tests/wpt_runner/test_driver.zig)
//! into Crane's shipped remote end (lane vendor1, GH #283). Each reads its
//! window and document through the browsing context, never through script's
//! getters, which check the accessor's origin (lesson testing-the-webdriver-
//! remote-end-reads-the-browsing-context-not-script-getters).

const std = @import("std");
const runtime = @import("runtime");
const dom = @import("dom");
const interfaces = @import("interfaces");
const html = @import("html");
const cookiestore = @import("cookiestore");
const permissions = @import("permissions");
const credentials = @import("credentials");
const remote_end = @import("remote_end.zig");

const Instance = runtime.Instance;
const RemoteEnd = remote_end.RemoteEnd;
const Completion = remote_end.Completion;
const Failure = remote_end.Failure;
const BrowsingContext = dom.browser_state.BrowsingContext;

const no_such_window: Failure = .{ .code = .no_such_window, .message = "the current browsing context is no longer open" };
const out_of_memory: Failure = .{ .code = .unknown_error, .message = "out of memory" };

fn invalid(message: []const u8) Failure {
    return .{ .code = .invalid_argument, .message = message };
}

// ============================================================================
// 11.8: the window commands
// ============================================================================

pub const WindowCommand = enum { get_rect, set_rect, minimize };

/// Get Window Rect, Set Window Rect and Minimize Window (11.8.1, 11.8.2,
/// 11.8.4), on the current top-level browsing context. Crane has no window
/// manager: Minimize Window "iconifies" it (its system visibility becomes
/// hidden) and Set Window Rect "restores" it (visible), and both answer its
/// window rect - the outer position and size its Window reports - which
/// stays what it is.
pub fn window(remote: *RemoteEnd, command: WindowCommand, completion: Completion) void {
    const top = remote.openContextById(remote.top orelse return remote_end.failWith(completion, no_such_window)) orelse
        return remote_end.failWith(completion, no_such_window);
    switch (command) {
        .get_rect => {},
        .set_rect => setSystemVisibility(remote.allocator, top, .visible) catch return remote_end.failWith(completion, out_of_memory),
        .minimize => setSystemVisibility(remote.allocator, top, .hidden) catch return remote_end.failWith(completion, out_of_memory),
    }
    const window_instance: *Instance = @ptrCast(@alignCast(top.getActiveWindow() orelse return remote_end.failWith(completion, no_such_window)));
    var buffer: [160]u8 = undefined;
    const json = std.fmt.bufPrint(&buffer, "{{\"x\":{d},\"y\":{d},\"width\":{d},\"height\":{d}}}", .{
        interfaces.Window.get_screenX(window_instance) catch 0,
        interfaces.Window.get_screenY(window_instance) catch 0,
        interfaces.Window.get_outerWidth(window_instance) catch 0,
        interfaces.Window.get_outerHeight(window_instance) catch 0,
    }) catch return remote_end.failWith(completion, out_of_memory);
    remote_end.succeedWith(completion, json);
}

const visibility = dom.visibility_state;

/// "Iconify the window" (hidden) or "restore the window" (visible): the
/// top-level traversable's system visibility state changes, and HTML 6.2
/// updates the visibility state of the active document of each of its
/// inclusive descendant navigables.
fn setSystemVisibility(allocator: std.mem.Allocator, top: *BrowsingContext, state: visibility.State) error{OutOfMemory}!void {
    var navigables: std.ArrayListUnmanaged(*BrowsingContext) = .empty;
    defer navigables.deinit(allocator);
    try top.getTop().collectDescendants(allocator, &navigables);
    for (navigables.items) |navigable| {
        if (navigable.orphaned) continue;
        const document = navigable.getActiveDocument() orelse continue;
        visibility.update(@ptrCast(@alignCast(document)), state);
    }
}

// ============================================================================
// 14: cookies - "all associated cookies" of the current browsing context's
// active document, in the Browser's cookie store (the jar its browsing
// context shares)
// ============================================================================

pub const CookieCommand = enum { get_all, get_named, delete_all };

/// Get All Cookies, Get Named Cookie and Delete All Cookies (14.1, 14.2,
/// 14.5).
pub fn cookies(remote: *RemoteEnd, command: CookieCommand, name: []const u8, completion: Completion) void {
    const allocator = remote.allocator;
    // Step 1: the current browsing context no longer open: no such window.
    const context = remote.currentBrowsingContext() orelse return remote_end.failWith(completion, no_such_window);
    // "The current browsing context's active document": the browsing
    // context's, not Window.document's.
    const document: *Instance = @ptrCast(@alignCast(context.getActiveDocument() orelse return remote_end.failWith(completion, no_such_window)));
    const url = interfaces.Document.get_URL(document) catch return remote_end.failWith(completion, out_of_memory);
    defer document.ctx.allocator.free(url);
    // The user agent's store as this context reaches it: a frame's is its
    // top-level context's (`cookie_jar` is set on top-level contexts only).
    const jar = context.cookieJar() orelse {
        // No store: a document no cookie can be associated with.
        return switch (command) {
            .get_all => remote_end.succeedWith(completion, "[]"),
            .get_named => remote_end.failWith(completion, .{ .code = .no_such_cookie, .message = "no cookie has that name" }),
            .delete_all => remote_end.succeedWith(completion, "null"),
        };
    };
    switch (command) {
        // 14.5 step 3: delete cookies, no filter.
        .delete_all => {
            _ = cookiestore.webdriverDeleteCookies(jar, url, null);
            remote_end.succeedWith(completion, "null");
        },
        .get_all, .get_named => {
            var found = cookiestore.webdriverAssociatedCookies(jar, url, if (command == .get_named) name else null) catch return remote_end.failWith(completion, out_of_memory);
            defer {
                for (found.items) |*c| c.deinit();
                found.deinit(jar.allocator);
            }
            // 14.2 step 3: the serialized cookie, or no such cookie.
            if (command == .get_named and found.items.len == 0) return remote_end.failWith(completion, .{ .code = .no_such_cookie, .message = "no cookie has that name" });
            var out: std.Io.Writer.Allocating = .init(allocator);
            defer out.deinit();
            writeCookies(&out.writer, found.items, command == .get_named) catch return remote_end.failWith(completion, out_of_memory);
            remote_end.succeedWith(completion, out.written());
        },
    }
}

fn writeCookies(w: *std.Io.Writer, list: []const cookiestore.Cookie, single: bool) !void {
    if (single) return writeCookie(w, &list[0]);
    try w.writeByte('[');
    for (list, 0..) |*cookie, i| {
        if (i > 0) try w.writeByte(',');
        try writeCookie(w, cookie);
    }
    try w.writeByte(']');
}

/// 14 "serialized cookie": the table for cookie conversion's JSON keys.
/// `expiry` (seconds since the epoch) only for a cookie that has one; a
/// cookie with no SameSite attribute reads as "Lax" - RFC 6265bis enforces it
/// as Lax by default, and browsers report it so (cookies/samesite/
/// get_named_cookie-default-samesite.html).
fn writeCookie(w: *std.Io.Writer, cookie: *const cookiestore.Cookie) !void {
    try w.writeAll("{\"name\":");
    try std.json.Stringify.encodeJsonString(cookie.name, .{}, w);
    try w.writeAll(",\"value\":");
    try std.json.Stringify.encodeJsonString(cookie.value, .{}, w);
    try w.writeAll(",\"path\":");
    try std.json.Stringify.encodeJsonString(cookie.path, .{}, w);
    try w.writeAll(",\"domain\":");
    try std.json.Stringify.encodeJsonString(cookie.domain orelse "", .{}, w);
    try w.print(",\"secure\":{},\"httpOnly\":{}", .{ cookie.secure, cookie.http_only });
    if (cookie.expiry_time) |ms| try w.print(",\"expiry\":{d}", .{@divFloor(ms, 1000)});
    try w.print(",\"sameSite\":\"{s}\"}}", .{switch (cookie.same_site) {
        .strict => "Strict",
        .lax, .unset => "Lax",
        .none => "None",
    }});
}

// ============================================================================
// 12.4.9-12.4.10: computed role and label
// ============================================================================

/// Get Computed Role and Get Computed Label: the role is the accessibility
/// tree's, as the Accessibility domain answers getPartialAXTree
/// (chromedriver's source); the label is AccName, the browser majority's
/// (accessibility_tree.webdriverLabel) - both with HTML's answers for focus,
/// inertness and disabledness (lane a11y1).
pub fn computedAccessibility(remote: *RemoteEnd, role: bool, reference: []const u8, completion: Completion) void {
    // Step 1.
    _ = remote.currentBrowsingContext() orelse return remote_end.failWith(completion, no_such_window);
    // Step 3: "get a known element".
    const element = switch (remote.knownElement(reference)) {
        .node => |node| node,
        .failure => |f| return remote_end.failWith(completion, f),
    };
    var arena_state = std.heap.ArenaAllocator.init(remote.allocator);
    defer arena_state.deinit();
    const tree = dom.accessibility_tree;
    const options = html.accessibility_host.options;
    const answer = (if (role)
        tree.webdriverRole(arena_state.allocator(), element, options)
    else
        tree.webdriverLabel(arena_state.allocator(), element, options)) catch return remote_end.failWith(completion, out_of_memory);
    var out: std.Io.Writer.Allocating = .init(remote.allocator);
    defer out.deinit();
    std.json.Stringify.encodeJsonString(answer, .{}, &out.writer) catch return remote_end.failWith(completion, out_of_memory);
    remote_end.succeedWith(completion, out.written());
}

// ============================================================================
// Permissions B.1.1: Set Permission
// ============================================================================

/// The Set Permission extension command (POST /session/{session id}/
/// permissions), on the current browsing context: steps 1-6 now, step 7's
/// wait - every target's change notification task has run or been dropped -
/// on a timer (`PermissionWait`).
pub fn setPermission(remote: *RemoteEnd, parameters: std.json.Value, completion: Completion) void {
    // Steps 1-4: the parameters, the descriptor of the matching type, the
    // state.
    const object = switch (parameters) {
        .object => |o| o,
        else => return remote_end.failWith(completion, invalid("the parameters are not an object")),
    };
    const descriptor = parseDescriptorValue(object.get("descriptor")) orelse return remote_end.failWith(completion, invalid("invalid permission descriptor"));
    const state = switch (object.get("state") orelse return remote_end.failWith(completion, invalid("state is missing"))) {
        .string => |s| permissions.PermissionState.fromString(s) orelse return remote_end.failWith(completion, invalid("state is no permission state")),
        else => return remote_end.failWith(completion, invalid("state is not a string")),
    };
    // Steps 5-6: the current browsing context's settings: its top-level
    // origin keys the Browser's store.
    const context = remote.currentBrowsingContext() orelse return remote_end.failWith(completion, no_such_window);
    const window_instance: *Instance = @ptrCast(@alignCast(context.getActiveWindow() orelse return remote_end.failWith(completion, no_such_window)));
    const scope = window_instance.ctx.browser_scope orelse return remote_end.failWith(completion, no_such_window);
    const store = scope.of(permissions.BrowserStore) catch return remote_end.failWith(completion, out_of_memory);
    const key = permissionKeyForWindow(window_instance, descriptor) catch return remote_end.failWith(completion, out_of_memory);
    defer if (key) |owned| window_instance.ctx.allocator.free(owned);
    const permission_key = key orelse return remote_end.failWith(completion, invalid("the current browsing context has no permission key"));
    const batch = store.set(permission_key, descriptor, state) catch return remote_end.failWith(completion, out_of_memory);
    PermissionWait.start(remote, batch, completion);
}

/// Permissions B.1.1 step 4: the descriptor converted to the "permission
/// descriptor type matching" its name - the names a WebDriver remote end
/// sets (permissions.automation.setPermissionName, GH #205), with the
/// members of the types that have them.
pub fn parseDescriptorValue(value: ?std.json.Value) ?permissions.PermissionDescriptor {
    const object = switch (value orelse return null) {
        .object => |o| o,
        else => return null,
    };
    const name_text = switch (object.get("name") orelse return null) {
        .string => |s| s,
        else => return null,
    };
    const name = permissions.automation.setPermissionName(name_text) orelse return null;
    const flag = struct {
        fn get(o: std.json.ObjectMap, member: []const u8) bool {
            return switch (o.get(member) orelse return false) {
                .bool => |b| b,
                else => false,
            };
        }
    }.get;
    return switch (name) {
        .midi => permissions.PermissionDescriptor.midi(flag(object, "sysex")),
        .camera => permissions.PermissionDescriptor.camera(flag(object, "panTiltZoom")),
        .push => permissions.PermissionDescriptor.push(flag(object, "userVisibleOnly")),
        else => permissions.PermissionDescriptor.simple(name),
    };
}

/// The permission key of `window`'s settings: its top-level origin, and for
/// storage-access (Storage Access 4) the pair of the top-level and requester
/// sites. OWNED by the window's realm's allocator.
fn permissionKeyForWindow(window_instance: *Instance, descriptor: permissions.PermissionDescriptor) error{OutOfMemory}!?[]u8 {
    const global_settings = dom.global_settings;
    const allocator = window_instance.ctx.allocator;
    const top = (try global_settings.topLevelOriginOf(window_instance)) orelse return null;
    if (descriptor.name != .storage_access) return top;
    defer allocator.free(top);
    const settings = global_settings.of(window_instance) orelse return null;
    const origin = settings.origin(window_instance) catch |err| return if (err == error.OutOfMemory) error.OutOfMemory else null;
    defer allocator.free(origin);
    const top_site = html.agent_clusters.siteOf(allocator, top) catch |err| return if (err == error.OutOfMemory) error.OutOfMemory else null;
    defer allocator.free(top_site);
    const requester_site = html.agent_clusters.siteOf(allocator, origin) catch |err| return if (err == error.OutOfMemory) error.OutOfMemory else null;
    defer allocator.free(requester_site);
    return try std.mem.concat(allocator, u8, &.{ top_site, "\x00", requester_site });
}

/// Set Permission's step 7: the command answers once every target task of
/// the change has run or been dropped (the batch is done), looked at again
/// each millisecond.
pub const PermissionWait = struct {
    remote: *RemoteEnd,
    completion: Completion,
    batch: *permissions.ChangeBatch,
    timer: runtime.TimerInterface,
    timer_id: ?runtime.TimerId = null,

    pub fn start(remote: *RemoteEnd, batch: *permissions.ChangeBatch, completion: Completion) void {
        if (batch.isDone()) {
            batch.release();
            return remote_end.succeedWith(completion, "null");
        }
        const timer = remote.timers() orelse {
            batch.release();
            return remote_end.succeedWith(completion, "null");
        };
        const self = remote.allocator.create(PermissionWait) catch {
            batch.release();
            return remote_end.failWith(completion, out_of_memory);
        };
        self.* = .{ .remote = remote, .completion = completion, .batch = batch, .timer = timer };
        remote.permission_waits.append(remote.allocator, self) catch {
            batch.release();
            remote.allocator.destroy(self);
            return remote_end.failWith(completion, out_of_memory);
        };
        self.timer_id = timer.setTimeout(1, &fire, self);
    }

    fn fire(data: ?*anyopaque) void {
        const self: *PermissionWait = @ptrCast(@alignCast(data.?));
        self.timer_id = null;
        if (!self.batch.isDone()) {
            self.timer_id = self.timer.setTimeout(1, &fire, self);
            return;
        }
        const completion = self.completion;
        self.end();
        remote_end.succeedWith(completion, "null");
    }

    /// The remote end ends: the wait stops, answered. A worker's queued
    /// delivery owns its own share of the batch and may end after this.
    pub fn cancel(self: *PermissionWait) void {
        const completion = self.completion;
        self.end();
        remote_end.failWith(completion, .{ .code = .unknown_error, .message = "the session ended" });
    }

    fn end(self: *PermissionWait) void {
        const remote = self.remote;
        if (self.timer_id) |id| _ = self.timer.clearTimeout(id);
        self.timer_id = null;
        for (remote.permission_waits.items, 0..) |item, i| {
            if (item != self) continue;
            _ = remote.permission_waits.swapRemove(i);
            break;
        }
        self.batch.release();
        remote.allocator.destroy(self);
    }
};

// ============================================================================
// WebAuthn 11.3-11.10: the WebDriver extension commands
// ============================================================================

pub const WebAuthnCommand = enum {
    add_virtual_authenticator,
    remove_virtual_authenticator,
    add_credential,
    get_credentials,
    remove_credential,
    remove_all_credentials,
    set_user_verified,
    set_credential_properties,
};

/// Run WebAuthn extension command `command` on the current top-level
/// browsing context's tab - its virtual authenticator environment, enabled
/// first as chromedriver's ExecuteWebAuthnCommand enables it
/// (credentials.automation).
pub fn webauthn(remote: *RemoteEnd, command: WebAuthnCommand, authenticator_id: []const u8, credential_id: []const u8, parameters: std.json.Value, completion: Completion) void {
    const allocator = remote.allocator;
    const top = remote.openContextById(remote.top orelse return remote_end.failWith(completion, no_such_window)) orelse
        return remote_end.failWith(completion, no_such_window);
    const state = (credentials.client.tabStateOfTab(remote.browser.scope, top.id) catch return remote_end.failWith(completion, out_of_memory)) orelse
        return remote_end.failWith(completion, no_such_window);
    switch (command) {
        .add_virtual_authenticator, .add_credential, .set_user_verified, .set_credential_properties => switch (parameters) {
            .object => {},
            else => return remote_end.failWith(completion, invalid("the request body is not a JSON object")),
        },
        else => {},
    }
    const random = credentials.client.random;
    const automation = credentials.automation;
    const outcome = switch (command) {
        .add_virtual_authenticator => automation.addVirtualAuthenticator(allocator, state, random, parameters),
        .remove_virtual_authenticator => automation.removeVirtualAuthenticator(allocator, state, random, authenticator_id),
        .add_credential => automation.addCredential(allocator, state, random, authenticator_id, parameters),
        .get_credentials => automation.getCredentials(allocator, state, random, authenticator_id),
        .remove_credential => automation.removeCredential(allocator, state, random, authenticator_id, credential_id),
        .remove_all_credentials => automation.removeAllCredentials(allocator, state, random, authenticator_id),
        .set_user_verified => automation.setUserVerified(allocator, state, random, authenticator_id, parameters),
        .set_credential_properties => automation.setCredentialProperties(allocator, state, random, authenticator_id, credential_id, parameters),
    } catch return remote_end.failWith(completion, out_of_memory);
    defer outcome.deinit(allocator);
    switch (outcome) {
        .failure => |f| remote_end.failWith(completion, .{ .code = switch (f.code) {
            .invalid_argument => .invalid_argument,
            .unsupported_operation => .unsupported_operation,
        }, .message = f.message }),
        .success => |data| remote_end.succeedWith(completion, data),
    }
}
