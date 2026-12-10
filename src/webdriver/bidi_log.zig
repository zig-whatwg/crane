//! WebDriver BiDi's session subscriptions (7.2.3 session.subscribe,
//! session.unsubscribe) and the log module's log.entryAdded event (7.8.3.1),
//! on the remote end's Browser thread. Moved from the WPT runner's test
//! driver (tests/wpt_runner/test_driver.zig LogSubscription) into Crane's
//! shipped remote end (lane vendor1, GH #283).
//!
//! The remote end hears what a page prints the way a browser's does: the
//! Console Standard's Printer output reaches its Browser's developer console
//! (dom.developer_console, as Chrome's reaches the DevTools protocol's
//! Runtime.consoleAPICalled, which chromium-bidi turns into log.entryAdded).
//! While a subscription to log.entryAdded stands, a host is attached to it;
//! the host keeps each console message of a subscribed context's realm as a
//! log.ConsoleLogEntry and arms a 0 ms timer of the Browser's loop, which
//! hands the entries to the session's event sink (the local end).
//!
//! Deviations, stated: an entry's `args` carry primitives' values and other
//! values' types alone (`writeRemoteValue`, as the developer console's host
//! runs no script); its `text` is what the Printer printed, which equals the
//! console steps' text outside console.group's indentation; only the window
//! agent's realms are heard (a worker's console messages, on its own thread,
//! are not); and no log event from before a subscription is buffered.

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const clock = @import("clock");
const browser_mod = @import("browser");
const remote_end = @import("remote_end.zig");

const RemoteEnd = remote_end.RemoteEnd;
const Completion = remote_end.Completion;
const Failure = remote_end.Failure;
const JSValue = runtime.JSValue;

fn invalid(message: []const u8) Failure {
    return .{ .code = .invalid_argument, .message = message };
}

const out_of_memory: Failure = .{ .code = .unknown_error, .message = "out of memory" };

/// Where the session's events go: the local end, given each event's method
/// and params (JSON, BORROWED for the call), on the Browser's thread.
pub const EventSink = struct {
    context: *anyopaque,
    emit: *const fn (context: *anyopaque, method: []const u8, params: []const u8) void,
};

/// One subscription: its id, and the top-level browsing contexts it hears
/// (null: every context - a global subscription).
const Subscription = struct {
    id: u32,
    contexts: ?[]u64,
};

/// The session's subscriptions and the developer console host they need.
pub const Events = struct {
    allocator: std.mem.Allocator,
    sink: ?EventSink = null,
    subscriptions: std.ArrayListUnmanaged(Subscription) = .empty,
    next_id: u32 = 0,
    /// Entries waiting for their delivery (JSON, OWNED).
    pending: std.ArrayListUnmanaged([]u8) = .empty,
    attached: bool = false,
    timer: ?runtime.TimerInterface = null,
    timer_id: ?runtime.TimerId = null,
    /// The Browser whose developer console the host is attached to.
    browser: *browser_mod.Browser,

    pub fn init(allocator: std.mem.Allocator, browser: *browser_mod.Browser) Events {
        return .{ .allocator = allocator, .browser = browser };
    }

    /// The session ends: the host is detached first - once that returns no
    /// report runs - then everything is given back.
    pub fn deinit(self: *Events) void {
        self.detach();
        self.cancelTimer();
        for (self.pending.items) |json| self.allocator.free(json);
        self.pending.deinit(self.allocator);
        for (self.subscriptions.items) |s| if (s.contexts) |c| self.allocator.free(c);
        self.subscriptions.deinit(self.allocator);
    }

    fn host(self: *Events) dom.developer_console.Host {
        return .{ .context = self, .report = &report };
    }

    fn detach(self: *Events) void {
        if (!self.attached) return;
        dom.developer_console.detach(self.browser.scope);
        self.attached = false;
    }

    fn cancelTimer(self: *Events) void {
        const id = self.timer_id orelse return;
        self.timer_id = null;
        if (self.timer) |timer| _ = timer.clearTimeout(id);
    }

    /// Whether a console message of `realm` is heard: the window agent's
    /// realm of a context some subscription names (or any, for a global one).
    fn heard(self: *const Events, realm: runtime.Context) bool {
        const agent = self.browser.getAgent() orelse return false;
        if (realm.agent != agent) return false;
        const top = browser_mod.Browser.tabOfRealm(realm) orelse return false;
        for (self.subscriptions.items) |subscription| {
            const contexts = subscription.contexts orelse return true;
            for (contexts) |context| if (context == top) return true;
        }
        return false;
    }

    /// The developer console host's report, on the message's realm's thread
    /// with the console's lock held: runs no script, keeps the entry and arms
    /// the delivery.
    fn report(context: *anyopaque, message: *const dom.developer_console.Message) void {
        const self: *Events = @ptrCast(@alignCast(context));
        if (message.kind != .console) return;
        if (!self.heard(message.realm)) return;
        const json = consoleEntryJson(self.allocator, message) catch return;
        self.pending.append(self.allocator, json) catch {
            self.allocator.free(json);
            return;
        };
        if (self.timer_id != null) return;
        const timer = self.timer orelse return;
        self.timer_id = timer.setTimeout(0, &deliver, self);
    }

    /// "Emit an event" for each entry kept, in order.
    fn deliver(data: ?*anyopaque) void {
        const self: *Events = @ptrCast(@alignCast(data.?));
        self.timer_id = null;
        var batch = self.pending;
        self.pending = .empty;
        defer {
            for (batch.items) |json| self.allocator.free(json);
            batch.deinit(self.allocator);
        }
        const sink = self.sink orelse return;
        for (batch.items) |json| {
            // Unsubscribed meanwhile: nothing more is emitted.
            if (self.subscriptions.items.len == 0) return;
            sink.emit(sink.context, "log.entryAdded", json);
        }
    }

    /// session.subscribe: params {events, contexts?}. Only the log module's
    /// event is known ("log" or "log.entryAdded"); each context is a
    /// browsing context id, heard as its top-level traversable.
    pub fn subscribe(self: *Events, remote: *RemoteEnd, params: std.json.Value, completion: Completion) void {
        const object = switch (params) {
            .object => |o| o,
            else => return remote_end.failWith(completion, invalid("params is not an object")),
        };
        const events = switch (object.get("events") orelse return remote_end.failWith(completion, invalid("events is missing"))) {
            .array => |a| a.items,
            else => return remote_end.failWith(completion, invalid("events is not a list")),
        };
        if (events.len == 0) return remote_end.failWith(completion, invalid("events is empty"));
        for (events) |event| {
            const name = switch (event) {
                .string => |s| s,
                else => return remote_end.failWith(completion, invalid("an event name is not a string")),
            };
            if (!std.mem.eql(u8, name, "log") and !std.mem.eql(u8, name, "log.entryAdded"))
                return remote_end.failWith(completion, invalid("the remote end has no such event"));
        }
        var contexts: ?[]u64 = null;
        if (object.get("contexts")) |value| switch (value) {
            .null => {},
            .array => |list| {
                const ids = self.allocator.alloc(u64, list.items.len) catch return remote_end.failWith(completion, out_of_memory);
                for (list.items, ids) |item, *id| {
                    const context_id = @import("bidi.zig").contextId(item) orelse {
                        self.allocator.free(ids);
                        return remote_end.failWith(completion, invalid("a context is not a browsing context id"));
                    };
                    const context = remote.openContextById(context_id) orelse {
                        self.allocator.free(ids);
                        return remote_end.failWith(completion, .{ .code = .no_such_window, .message = "no browsing context has that id" });
                    };
                    id.* = context.getTop().id;
                }
                contexts = ids;
            },
            else => return remote_end.failWith(completion, invalid("contexts is not a list")),
        };
        if (!self.attached) {
            self.timer = remote.timers();
            dom.developer_console.attach(self.browser.scope, self.host()) catch {
                if (contexts) |c| self.allocator.free(c);
                return remote_end.failWith(completion, out_of_memory);
            };
            self.attached = true;
        }
        self.next_id +%= 1;
        self.subscriptions.append(self.allocator, .{ .id = self.next_id, .contexts = contexts }) catch {
            if (contexts) |c| self.allocator.free(c);
            return remote_end.failWith(completion, out_of_memory);
        };
        var buffer: [48]u8 = undefined;
        const json = std.fmt.bufPrint(&buffer, "{{\"subscription\":\"{d}\"}}", .{self.next_id}) catch return remote_end.failWith(completion, out_of_memory);
        remote_end.succeedWith(completion, json);
    }

    /// session.unsubscribe: params {subscriptions}: each id a subscription of
    /// the session's (an unknown one is invalid argument, and nothing is
    /// removed).
    pub fn unsubscribe(self: *Events, params: std.json.Value, completion: Completion) void {
        const ids = switch (params) {
            .object => |o| switch (o.get("subscriptions") orelse return remote_end.failWith(completion, invalid("subscriptions is missing"))) {
                .array => |a| a.items,
                else => return remote_end.failWith(completion, invalid("subscriptions is not a list")),
            },
            else => return remote_end.failWith(completion, invalid("params is not an object")),
        };
        for (ids) |id_value| {
            const id = subscriptionId(id_value) orelse return remote_end.failWith(completion, invalid("no subscription has that id"));
            const known = for (self.subscriptions.items) |s| {
                if (s.id == id) break true;
            } else false;
            if (!known) return remote_end.failWith(completion, invalid("no subscription has that id"));
        }
        for (ids) |id_value| {
            const id = subscriptionId(id_value).?;
            for (self.subscriptions.items, 0..) |s, i| {
                if (s.id != id) continue;
                if (s.contexts) |c| self.allocator.free(c);
                _ = self.subscriptions.orderedRemove(i);
                break;
            }
        }
        if (self.subscriptions.items.len == 0) {
            self.detach();
            self.cancelTimer();
            for (self.pending.items) |json| self.allocator.free(json);
            self.pending.clearRetainingCapacity();
        }
        remote_end.succeedWith(completion, "{}");
    }

    /// Every subscription ends (wptrunner's unsubscribe_all at each test's
    /// start and end).
    pub fn unsubscribeAll(self: *Events) void {
        for (self.subscriptions.items) |s| if (s.contexts) |c| self.allocator.free(c);
        self.subscriptions.clearRetainingCapacity();
        self.detach();
        self.cancelTimer();
        for (self.pending.items) |json| self.allocator.free(json);
        self.pending.clearRetainingCapacity();
    }

    fn subscriptionId(value: std.json.Value) ?u32 {
        return switch (value) {
            .string => |s| std.fmt.parseInt(u32, s, 10) catch null,
            else => null,
        };
    }
};

/// WebDriver BiDi's console steps for one Printer call: a log.entryAdded's
/// params, a log.ConsoleLogEntry, as JSON. OWNED.
fn consoleEntryJson(allocator: std.mem.Allocator, message: *const dom.developer_console.Message) ![]u8 {
    const method = @tagName(message.level);
    // Step 1.1: the level.
    const level: []const u8 = switch (message.level) {
        .@"error", .assert => "error",
        .debug, .trace => "debug",
        .warn => "warn",
        else => "info",
    };
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    const w = &out.writer;
    try w.writeAll("{\"type\":\"console\",\"method\":");
    try std.json.Stringify.encodeJsonString(method, .{}, w);
    try w.writeAll(",\"level\":");
    try std.json.Stringify.encodeJsonString(level, .{}, w);
    try w.writeAll(",\"text\":");
    try std.json.Stringify.encodeJsonString(message.text, .{}, w);
    try w.print(",\"timestamp\":{d},\"source\":{{\"realm\":\"{x}\"", .{ clock.wallMillis(), @intFromPtr(message.realm) });
    if (browser_mod.Browser.tabOfRealm(message.realm)) |_| {
        if (contextOfRealm(message.realm)) |id| try w.print(",\"context\":\"{d}\"", .{id});
    }
    try w.writeAll("},\"args\":[");
    // Steps 7-9: each argument serialized as a remote value.
    for (message.args, 0..) |arg, i| {
        if (i > 0) try w.writeByte(',');
        try writeRemoteValue(w, allocator, message.realm, arg);
    }
    try w.writeAll("]}");
    return out.toOwnedSlice();
}

/// The browsing context whose window `realm` is.
fn contextOfRealm(realm: runtime.Context) ?u64 {
    const record = realm.getRealm() orelse return null;
    const global = record.global_object orelse return null;
    const window: *runtime.Instance = @ptrCast(@alignCast(global));
    const context = dom.browser_state.browsingContextOf(window) orelse return null;
    return context.id;
}

/// WebDriver BiDi "serialize as a remote value" (7.6.3.2) for a console
/// argument, as far as the remote end can without running script (the
/// developer console's host runs none): a primitive's type and value
/// (script.PrimitiveProtocolValue), and for a symbol, a bigint or an object
/// its type alone - no handle, no properties (a stated deviation).
fn writeRemoteValue(w: *std.Io.Writer, allocator: std.mem.Allocator, realm: runtime.Context, value: JSValue) !void {
    switch (value) {
        .undefined => return w.writeAll("{\"type\":\"undefined\"}"),
        .null => return w.writeAll("{\"type\":\"null\"}"),
        .boolean => |b| return w.print("{{\"type\":\"boolean\",\"value\":{}}}", .{b}),
        .number => |n| return writeNumberValue(w, n),
        .string => |text| {
            try w.writeAll("{\"type\":\"string\",\"value\":");
            try std.json.Stringify.encodeJsonString(text.data, .{}, w);
            return w.writeByte('}');
        },
        .instance => return w.writeAll("{\"type\":\"object\"}"),
        .handle => {},
    }
    switch (engine.typeOf(realm, value)) {
        .undefined => try w.writeAll("{\"type\":\"undefined\"}"),
        .null => try w.writeAll("{\"type\":\"null\"}"),
        .string => {
            // A string primitive converts with no script.
            const text = engine.convertToDOMString(realm, value, allocator) catch return w.writeAll("{\"type\":\"string\"}");
            defer allocator.free(text);
            try w.writeAll("{\"type\":\"string\",\"value\":");
            try std.json.Stringify.encodeJsonString(text, .{}, w);
            try w.writeByte('}');
        },
        .symbol => try w.writeAll("{\"type\":\"symbol\"}"),
        .bigint => try w.writeAll("{\"type\":\"bigint\"}"),
        .boolean => try w.writeAll("{\"type\":\"boolean\"}"),
        .number => try w.writeAll("{\"type\":\"number\"}"),
        .object => try w.writeAll(if (engine.isCallable(realm, value)) "{\"type\":\"function\"}" else "{\"type\":\"object\"}"),
    }
}

/// A number's remote value: NaN, -0 and the infinities as their special
/// strings (script.SpecialNumber), every other value as a JSON number.
fn writeNumberValue(w: *std.Io.Writer, n: f64) !void {
    try w.writeAll("{\"type\":\"number\",\"value\":");
    if (std.math.isNan(n)) {
        try w.writeAll("\"NaN\"");
    } else if (std.math.isInf(n)) {
        try w.writeAll(if (n > 0) "\"Infinity\"" else "\"-Infinity\"");
    } else if (n == 0 and std.math.signbit(n)) {
        try w.writeAll("\"-0\"");
    } else {
        try w.print("{d}", .{n});
    }
    try w.writeByte('}');
}
