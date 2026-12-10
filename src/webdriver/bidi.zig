//! WebDriver BiDi's commands, on the remote end's Browser thread: a method
//! name and its params (JSON), answered through the remote end's
//! completion. Transport-free, as the classic commands are: the in-process
//! local end (the WPT runner, as wptrunner's executor drives a browser's
//! BiDi session) runs them; a WebSocket transport (New Session's
//! webSocketUrl) is its own work (GH #297).
//!
//! The modules here are the ones testdriver.js reaches:
//! - session.subscribe / session.unsubscribe, with the log module's
//!   log.entryAdded event (bidi_log.zig),
//! - permissions.setPermission (the Permissions specification's BiDi
//!   module),
//! - emulation.setGeolocationOverride (WebDriver BiDi 7.4).

const std = @import("std");
const runtime = @import("runtime");
const dom = @import("dom");
const html = @import("html");
const permissions = @import("permissions");
const remote_end = @import("remote_end.zig");
const state_commands = @import("state_commands.zig");

const RemoteEnd = remote_end.RemoteEnd;
const Completion = remote_end.Completion;
const Failure = remote_end.Failure;
const BrowsingContext = dom.browser_state.BrowsingContext;

fn invalid(message: []const u8) Failure {
    return .{ .code = .invalid_argument, .message = message };
}

/// Run the BiDi command `method` with `params`.
pub fn run(remote: *RemoteEnd, method: []const u8, params: std.json.Value, completion: Completion) void {
    if (std.mem.eql(u8, method, "permissions.setPermission")) return setPermission(remote, params, completion);
    if (std.mem.eql(u8, method, "emulation.setGeolocationOverride")) return setGeolocationOverride(remote, params, completion);
    if (std.mem.eql(u8, method, "session.subscribe")) return remote.events.subscribe(remote, params, completion);
    if (std.mem.eql(u8, method, "session.unsubscribe")) return remote.events.unsubscribe(params, completion);
    remote_end.failWith(completion, .{ .code = .unknown_command, .message = "the remote end has no such BiDi command" });
}

/// permissions.setPermission: params {descriptor, state, origin}. The
/// permission is set for `origin` - a URL whose origin's serialization
/// keys the Browser's store, as a top-level origin does (the store's key for
/// a document is its top-level origin: permissions.automation).
fn setPermission(remote: *RemoteEnd, params: std.json.Value, completion: Completion) void {
    const object = switch (params) {
        .object => |o| o,
        else => return remote_end.failWith(completion, invalid("params is not an object")),
    };
    const descriptor = state_commands.parseDescriptorValue(object.get("descriptor")) orelse return remote_end.failWith(completion, invalid("invalid permission descriptor"));
    const state = switch (object.get("state") orelse return remote_end.failWith(completion, invalid("state is missing"))) {
        .string => |s| permissions.PermissionState.fromString(s) orelse return remote_end.failWith(completion, invalid("state is no permission state")),
        else => return remote_end.failWith(completion, invalid("state is not a string")),
    };
    const origin = switch (object.get("origin") orelse return remote_end.failWith(completion, invalid("origin is missing"))) {
        .string => |s| s,
        else => return remote_end.failWith(completion, invalid("origin is not a string")),
    };
    // The origin's serialization: scheme://host[:port], whatever path or
    // query the string carried.
    const key = blk: {
        if (std.mem.indexOf(u8, origin, "://")) |scheme_end| {
            if (std.mem.indexOfAnyPos(u8, origin, scheme_end + 3, "/?#")) |path_start| break :blk origin[0..path_start];
        }
        break :blk origin;
    };
    if (key.len == 0) return remote_end.failWith(completion, invalid("origin is empty"));
    const store = remote.browser.scope.of(permissions.BrowserStore) catch return remote_end.failWith(completion, .{ .code = .unknown_error, .message = "out of memory" });
    const batch = store.set(key, descriptor, state) catch return remote_end.failWith(completion, .{ .code = .unknown_error, .message = "out of memory" });
    state_commands.PermissionWait.start(remote, batch, completion);
}

/// emulation.setGeolocationOverride (WebDriver BiDi 7.4): params
/// {coordinates | error, contexts}. Each context's top-level traversable's
/// emulated position data becomes the coordinates, the position-unavailable
/// error, or none (coordinates null).
fn setGeolocationOverride(remote: *RemoteEnd, params: std.json.Value, completion: Completion) void {
    const object = switch (params) {
        .object => |o| o,
        else => return remote_end.failWith(completion, invalid("params is not an object")),
    };
    const data: ?html.geolocation.GeolocationOverride = if (object.get("error")) |err_value| blk: {
        if (object.get("coordinates") != null) return remote_end.failWith(completion, invalid("coordinates and error are exclusive"));
        const err_object = switch (err_value) {
            .object => |o| o,
            else => return remote_end.failWith(completion, invalid("error is not an object")),
        };
        const kind = switch (err_object.get("type") orelse return remote_end.failWith(completion, invalid("error has no type"))) {
            .string => |s| s,
            else => return remote_end.failWith(completion, invalid("error's type is not a string")),
        };
        if (!std.mem.eql(u8, kind, "positionUnavailable")) return remote_end.failWith(completion, invalid("error's type is not positionUnavailable"));
        break :blk .position_unavailable;
    } else if (object.get("coordinates")) |coordinates_value| switch (coordinates_value) {
        .null => null,
        .object => |coordinates| coords: {
            const latitude = number(coordinates.get("latitude")) orelse return remote_end.failWith(completion, invalid("latitude is not a number"));
            const longitude = number(coordinates.get("longitude")) orelse return remote_end.failWith(completion, invalid("longitude is not a number"));
            if (std.math.isNan(latitude) or latitude < -90.0 or latitude > 90.0) return remote_end.failWith(completion, invalid("latitude is out of range"));
            if (std.math.isNan(longitude) or longitude < -180.0 or longitude > 180.0) return remote_end.failWith(completion, invalid("longitude is out of range"));
            // emulation.GeolocationCoordinates: accuracy defaults to 1.
            const accuracy = number(coordinates.get("accuracy")) orelse 1.0;
            if (std.math.isNan(accuracy) or accuracy < 0.0) return remote_end.failWith(completion, invalid("accuracy is out of range"));
            break :coords .{ .coordinates = .{
                .latitude = latitude,
                .longitude = longitude,
                .accuracy = accuracy,
                .altitude = number(coordinates.get("altitude")),
                .altitude_accuracy = number(coordinates.get("altitudeAccuracy")),
                .heading = number(coordinates.get("heading")),
                .speed = number(coordinates.get("speed")),
            } };
        },
        else => return remote_end.failWith(completion, invalid("coordinates is not an object or null")),
    } else null;
    const contexts = switch (object.get("contexts") orelse return remote_end.failWith(completion, invalid("contexts is missing"))) {
        .array => |a| a.items,
        else => return remote_end.failWith(completion, invalid("contexts is not a list")),
    };
    for (contexts) |context_value| {
        const id = contextId(context_value) orelse return remote_end.failWith(completion, invalid("a context is not a browsing context id"));
        const context = remote.openContextById(id) orelse return remote_end.failWith(completion, .{ .code = .no_such_window, .message = "no browsing context has that id" });
        html.geolocation.setEmulatedPositionData(context, @intFromPtr(remote), data);
    }
    remote_end.succeedWith(completion, "{}");
}

/// A browsing context id as BiDi sends it: a string (Crane's ids are their
/// decimal browsing context ids, the classic window handles).
pub fn contextId(value: std.json.Value) ?u64 {
    return switch (value) {
        .string => |s| std.fmt.parseInt(u64, s, 10) catch null,
        .integer => |i| if (i >= 0) @intCast(i) else null,
        else => null,
    };
}

fn number(value: ?std.json.Value) ?f64 {
    return switch (value orelse return null) {
        .integer => |i| @floatFromInt(i),
        .float => |f| f,
        .number_string => |s| std.fmt.parseFloat(f64, s) catch null,
        else => null,
    };
}
