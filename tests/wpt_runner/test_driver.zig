//! testdriver.js's transport in the WPT runner, for now: the natives the
//! vendor file calls in each test realm - the test document's and every
//! frame's or popup's that loads the vendor file.
//!
//! The commands themselves are Crane's shipped WebDriver remote end's
//! (src/webdriver), and the WPT runner is their local end, as wptrunner's
//! executor is a browser's (testdriver_client.zig): a test_driver call is an
//! action message - {action, params}, built by the vendor file as
//! testdriver-extra.js builds it - which `__crane_test_driver_action` hands to
//! the client as JSON (the remote end's own JSON clone, as Execute Async
//! Script answers it), and whose promise the client's answer settles: the
//! action's result, or a rejection with testdriver-extra.js's words
//! ("<status>: <message>"). Lane vendor1 (GH #283) replaces this transport
//! with wptrunner's own - testdriver-extra.js's message queue, drained through
//! Execute Async Script - and deletes it and html.embedder_scripts with it.
//!
//! WebDriver BiDi's log.entryAdded (test_driver.bidi.log.entry_added) is still
//! answered here: `bidi_log_subscribe` / `bidi_log_unsubscribe`.
//!
//! Lifetimes. A pending action's promise is the caller realm's; `endTest` -
//! run when a test ends, before its page goes, and at shutdown - gives back
//! every promise still pending, and the client forgets their actions.

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const html = @import("html_full");
const testdriver_client = @import("testdriver_client.zig");

const Instance = runtime.Instance;
const JSValue = runtime.JSValue;
const user_input = html.user_input;
const Weak = user_input.Weak;
const browser_state = @import("dom").browser_state;
const dom = @import("dom");
const clock = @import("clock");
const log = std.log.scoped(.test_driver);

/// The vendor file, served for /resources/testdriver-vendor.js.
pub const vendor_js = @embedFile("resources/testdriver-vendor.js");

/// The URL the vendor file is served at.
pub const vendor_path = "/resources/testdriver-vendor.js";

// ============================================================================
// The driver: its natives, and the actions waiting for their answer
// ============================================================================

const Native = enum {
    action,
    bidi_log_subscribe,
    bidi_log_unsubscribe,
};

fn nativeName(comptime native: Native) []const u8 {
    return "__crane_test_driver_" ++ @tagName(native);
}

pub const TestDriver = struct {
    allocator: std.mem.Allocator,
    builtins: [std.enums.values(Native).len]runtime.BuiltinFunction,
    /// The local end the actions go to.
    client: *testdriver_client.Client,
    /// The actions sent and not answered yet.
    pending: std.ArrayListUnmanaged(*PendingAction) = .empty,
    /// The test's BiDi session's log.entryAdded subscription, if it has one.
    log_subscription: ?*LogSubscription = null,
    next_subscription_id: u32 = 0,

    pub fn create(allocator: std.mem.Allocator, client: *testdriver_client.Client) !*TestDriver {
        const self = try allocator.create(TestDriver);
        self.* = .{ .allocator = allocator, .builtins = undefined, .client = client };
        inline for (comptime std.enums.values(Native), 0..) |native, i| {
            self.builtins[i] = .{ .steps = nativeSteps(native), .data = self };
        }
        return self;
    }

    pub fn destroy(self: *TestDriver) void {
        self.endTest();
        self.pending.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// Define the natives on `realm`'s global, for the vendor file there.
    pub fn defineNatives(self: *TestDriver, realm: runtime.Context) void {
        inline for (comptime std.enums.values(Native), 0..) |native, i| {
            engine.defineBuiltinFunction(realm, nativeName(native), 1, &self.builtins[i]) catch |err| {
                log.warn("{s} not defined: {}", .{ nativeName(native), err });
            };
        }
    }

    /// The test is over: its BiDi subscription ends, every pending promise
    /// is given back, and the client forgets their actions. Run while the
    /// test's realms still exist.
    pub fn endTest(self: *TestDriver) void {
        if (self.log_subscription) |subscription| subscription.end();
        while (self.pending.pop()) |action| {
            self.client.forget(action);
            action.free();
        }
        self.client.endTest();
    }

    /// The automation's permission reset before a test: every override a
    /// set_permission made is dropped, and every status it changed told so.
    /// wptrunner's Chrome executor sends CDP Browser.resetPermissions before
    /// every test (ChromeDriverTestharnessProtocolPart.reset_browser_state,
    /// tools/wptrunner/wptrunner/executors/executorchrome.py), which Chromium
    /// implements as PermissionControllerImpl::ResetPermissionOverrides. One
    /// Browser serves every file of a runner process, so without it an
    /// override outlived the file that set it (permissions/event-model.
    /// https.html leaves geolocation "granted": a later permissions-cg.https.
    /// html in the process heard no change and timed out). As the CDP command
    /// answers once the overrides are gone, this does not wait for the
    /// notifications, which go to the documents of the test that ended.
    pub fn resetPermissions(scope: *runtime.BrowserScope) void {
        const store = scope.existing(@import("permissions").BrowserStore) orelse return;
        const batch = store.resetOverrides() catch |err| {
            log.warn("the permission overrides were not reset: {}", .{err});
            return;
        };
        batch.release();
    }
};

/// One action sent and not answered yet: its promise, in the caller's realm.
const PendingAction = struct {
    driver: *TestDriver,
    realm: runtime.Context,
    capability: engine.PromiseCapability,
    /// The caller's window, weakly: an action whose window closed is
    /// answered to no one.
    window: ?Weak,

    fn reply(self: *PendingAction) testdriver_client.Reply {
        return .{ .context = self, .done = answered };
    }

    /// The client's answer: testdriver-extra.js's on_success resolves with
    /// JSON.parse(message).result; its on_failure rejects with
    /// "<status>: <message>".
    fn answered(context: *anyopaque, success: bool, message: []const u8) void {
        const self: *PendingAction = @ptrCast(@alignCast(context));
        const driver = self.driver;
        for (driver.pending.items, 0..) |item, i| {
            if (item != self) continue;
            _ = driver.pending.swapRemove(i);
            break;
        }
        defer self.free();
        if (!self.windowOpen()) return;
        if (!success) {
            const text = std.fmt.allocPrint(driver.allocator, "error: {s}", .{message}) catch return;
            defer driver.allocator.free(text);
            engine.rejectPromise(&self.capability, JSValue.fromStringRef(text)) catch |err| log.debug("reject: {}", .{err});
            return;
        }
        const data = engine.parseJsonToValue(self.realm, message) catch |err| {
            log.debug("answer: {}", .{err});
            return;
        };
        defer data.release();
        const result = engine.getProperty(self.realm, data.borrow(), "result") catch return;
        defer result.release();
        engine.resolvePromise(&self.capability, result.borrow()) catch |err| log.debug("resolve: {}", .{err});
    }

    /// Whether the window that asked is still some browsing context's active
    /// window: HTML's "no longer open" check.
    fn windowOpen(self: *PendingAction) bool {
        const weak = self.window orelse return true;
        const window = weak.get() orelse return false;
        const context = browser_state.browsingContextOf(window) orelse return false;
        return !context.is_closed;
    }

    fn free(self: *PendingAction) void {
        engine.releasePromiseCapability(&self.capability);
        self.driver.allocator.destroy(self);
    }
};

/// `__crane_test_driver_action(message)`: the action message, as the
/// remote end's JSON clone gives it (windows as window references), to the
/// client; its promise settles with the answer.
fn sendAction(driver: *TestDriver, realm: runtime.Context, args: []const JSValue) runtime.EngineError!JSValue {
    const allocator = driver.allocator;
    const caller = windowOfRealm(realm);
    const context = if (caller) |w| browser_state.browsingContextOf(w) else null;
    const json = driver.client.remote.cloneJson(realm, argument(args, 0), if (context) |c| c.id else 0) catch return error.TypeError;
    defer allocator.free(json);
    const action = allocator.create(PendingAction) catch return error.OperationFailed;
    action.* = .{
        .driver = driver,
        .realm = realm,
        .capability = engine.createPromise(realm) catch {
            allocator.destroy(action);
            return error.OperationFailed;
        },
        .window = if (caller) |w| Weak.of(w) else null,
    };
    const promise = engine.retainValue(realm, action.capability.promiseValue().?) catch {
        action.free();
        return error.OperationFailed;
    };
    driver.pending.append(allocator, action) catch {
        action.free();
        promise.release();
        return error.OperationFailed;
    };
    driver.client.submit(json, action.reply()) catch {
        _ = driver.pending.pop();
        action.free();
        promise.release();
        return error.OperationFailed;
    };
    return promise.take();
}

// ============================================================================
// WebDriver BiDi: the log module's log.entryAdded (7.8.3.1)
// ============================================================================

/// The test session's subscription to log.entryAdded (WebDriver BiDi
/// session.subscribe, events ["log.entryAdded"], with contexts or globally),
/// and the console steps' entries waiting for delivery.
///
/// The remote end hears what a page prints the way a browser's does: the
/// Console Standard's Printer output reaches its Browser's developer console
/// (dom.developer_console, as Chrome's reaches the DevTools protocol's
/// Runtime.consoleAPICalled, which chromium-bidi turns into log.entryAdded).
/// The subscription attaches a host to it; the host keeps each message of a
/// subscribed context's realm as a log.ConsoleLogEntry and queues a task on
/// the subscriber's event loop, which emits it - testdriver's
/// `test_driver_internal.bidi.log.entry_added` listeners get the event object
/// (resources/testdriver-vendor.js parses the JSON this sends).
///
/// Deviations, stated: the entry's `args` carry primitives' values and other
/// values' types alone (`writeRemoteValue`); its `text` is what the Printer
/// printed, which equals the console steps' text (the arguments, formatted,
/// joined with spaces) outside console.group's indentation; only the
/// subscribed contexts' realms are heard (a global subscription: the realms
/// of the subscriber's agent); and no log event from before the
/// subscription is buffered.
const LogSubscription = struct {
    driver: *TestDriver,
    /// The subscriber's realm, where `emit` is called, and its window.
    realm: runtime.Context,
    window: ?Weak,
    /// testdriver-vendor.js's emitter: called with one log.Entry as JSON.
    emit: engine.CallbackFunction,
    /// The Browser whose developer console the host is attached to.
    scope: *runtime.BrowserScope,
    /// The subscribed contexts' realms; null: every realm (global).
    contexts: ?[]runtime.Context,
    /// Entries waiting for the emitting task (JSON, OWNED by the driver's
    /// allocator). Written by `report`, on the subscribed realms' thread,
    /// read by `deliver` on the same thread.
    pending: std.ArrayListUnmanaged([]u8) = .empty,
    /// The subscriber realm's timers: the emitting step is a 0 ms timer
    /// task there, cancelled when the subscription ends first.
    timer: ?runtime.TimerInterface,
    timer_id: ?runtime.TimerId = null,
    /// The subscription's id, which session.unsubscribe names.
    id: u32,

    fn host(self: *LogSubscription) dom.developer_console.Host {
        return .{ .context = self, .report = &report };
    }

    fn matches(self: *const LogSubscription, realm: runtime.Context) bool {
        // Global: the subscriber's agent's realms - its own and its frames',
        // on its thread (a worker's messages, on another, are not read).
        const contexts = self.contexts orelse return realm == self.realm or (realm.agent != null and realm.agent == self.realm.agent);
        for (contexts) |context| if (context == realm) return true;
        return false;
    }

    /// The developer console host's report, on the message's realm's thread
    /// with the console's lock held: runs no script, keeps the entry and
    /// queues the task that emits it.
    fn report(context: *anyopaque, message: *const dom.developer_console.Message) void {
        const self: *LogSubscription = @ptrCast(@alignCast(context));
        if (message.kind != .console) return;
        if (!self.matches(message.realm)) return;
        const json = consoleEntryJson(self.driver.allocator, message) catch return;
        self.pending.append(self.driver.allocator, json) catch {
            self.driver.allocator.free(json);
            return;
        };
        if (self.timer_id != null) return;
        const timer = self.timer orelse return;
        self.timer_id = timer.setTimeout(0, &fire, self);
    }

    fn fire(data: ?*anyopaque) void {
        const self: *LogSubscription = @ptrCast(@alignCast(data orelse return));
        self.timer_id = null;
        self.deliver();
    }

    /// "Emit an event" for each entry kept, in order: the emitter is called
    /// in the subscriber's realm with the entry's JSON.
    fn deliver(self: *LogSubscription) void {
        const allocator = self.driver.allocator;
        const driver = self.driver;
        // The entries to emit now, taken: a listener may print (more entries,
        // for the next step) or unsubscribe (which frees `self`).
        var batch = self.pending;
        self.pending = .empty;
        defer {
            for (batch.items) |json| allocator.free(json);
            batch.deinit(allocator);
        }
        for (batch.items) |json| {
            // The subscription ended by a listener, or its window gone:
            // nothing more is emitted.
            if (driver.log_subscription != self) return;
            if (self.window) |window| if (window.get() == null) return;
            const completion = engine.invokeCallbackFunction(self.realm, "", &self.emit, .undefined, &.{JSValue.fromStringRef(json)}, .rethrow) catch continue;
            switch (completion) {
                inline else => |value| value.release(),
            }
        }
    }

    /// session.unsubscribe, or the test's end: the host is detached first -
    /// once that returns no report runs - then everything is given back.
    fn end(self: *LogSubscription) void {
        const driver = self.driver;
        dom.developer_console.detach(self.scope);
        if (driver.log_subscription == self) driver.log_subscription = null;
        // The emitting step, if armed, never runs: its context is freed here.
        if (self.timer_id) |id| {
            self.timer_id = null;
            if (self.timer) |timer| _ = timer.clearTimeout(id);
        }
        for (self.pending.items) |json| driver.allocator.free(json);
        self.pending.deinit(driver.allocator);
        if (self.contexts) |contexts| driver.allocator.free(contexts);
        self.emit.release();
        driver.allocator.destroy(self);
    }
};

/// WebDriver BiDi's console steps for one Printer call: a log.EntryAdded's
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
    try writeJsonString(w, method);
    try w.writeAll(",\"level\":");
    try writeJsonString(w, level);
    try w.writeAll(",\"text\":");
    try writeJsonString(w, message.text);
    try w.print(",\"timestamp\":{d},\"source\":{{\"realm\":\"{x}\"}},\"args\":[", .{ clock.wallMillis(), @intFromPtr(message.realm) });
    // Steps 7-9: each argument serialized as a remote value.
    for (message.args, 0..) |arg, i| {
        if (i > 0) try w.writeByte(',');
        try writeRemoteValue(w, allocator, message.realm, arg);
    }
    try w.writeAll("]}");
    return out.toOwnedSlice();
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
            try writeJsonString(w, text.data);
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
            try writeJsonString(w, text);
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

fn writeJsonString(w: *std.Io.Writer, text: []const u8) !void {
    try w.writeByte('"');
    for (text) |c| switch (c) {
        '"' => try w.writeAll("\\\""),
        '\\' => try w.writeAll("\\\\"),
        '\n' => try w.writeAll("\\n"),
        '\r' => try w.writeAll("\\r"),
        '\t' => try w.writeAll("\\t"),
        0...0x08, 0x0b, 0x0c, 0x0e...0x1f => try w.print("\\u{x:0>4}", .{c}),
        else => try w.writeByte(c),
    };
    try w.writeByte('"');
}

/// session.subscribe for log.entryAdded: `args` are the emitter, whether the
/// subscription is global, and the contexts (WindowProxies). Returns the
/// subscription's id. One subscription per test session: a second replaces
/// the first.
fn logSubscribe(driver: *TestDriver, realm: runtime.Context, args: []const JSValue) runtime.EngineError!JSValue {
    const allocator = driver.allocator;
    const scope = realm.browserScope() orelse return error.OperationFailed;
    const emit_value = argument(args, 0);
    if (!engine.isCallable(realm, emit_value)) return error.TypeError;
    const global = switch (argument(args, 1)) {
        .boolean => |b| b,
        else => false,
    };
    var contexts: ?[]runtime.Context = null;
    if (!global) {
        const list = allocator.alloc(runtime.Context, if (args.len > 2) args.len - 2 else 0) catch return error.OperationFailed;
        for (args[@min(args.len, 2)..], 0..) |value, i| {
            // "invalid argument" for anything that is no browsing context.
            const window = windowArgument(realm, value) orelse {
                allocator.free(list);
                return error.TypeError;
            };
            list[i] = window.ctx;
        }
        contexts = list;
    }
    const emit = engine.retainValue(realm, emit_value) catch {
        if (contexts) |list| allocator.free(list);
        return error.OperationFailed;
    };
    const subscription = allocator.create(LogSubscription) catch {
        emit.release();
        if (contexts) |list| allocator.free(list);
        return error.OperationFailed;
    };
    if (driver.log_subscription) |previous| previous.end();
    driver.next_subscription_id +%= 1;
    subscription.* = .{
        .driver = driver,
        .realm = realm,
        .window = if (windowOfRealm(realm)) |w| Weak.of(w) else null,
        .emit = .{ .function = emit, .context = null },
        .scope = scope,
        .contexts = contexts,
        .timer = realm.getOptionalTimer(),
        .id = driver.next_subscription_id,
    };
    driver.log_subscription = subscription;
    dom.developer_console.attach(scope, subscription.host()) catch {
        subscription.end();
        return error.OperationFailed;
    };
    return .{ .number = @floatFromInt(subscription.id) };
}

/// session.unsubscribe of the subscription `args[0]` names.
fn logUnsubscribe(driver: *TestDriver, args: []const JSValue) runtime.EngineError!JSValue {
    const subscription = driver.log_subscription orelse return JSValue.jsUndefined;
    const id: u32 = switch (argument(args, 0)) {
        .number => |n| if (n >= 0 and n <= std.math.maxInt(u32)) @intFromFloat(n) else 0,
        else => 0,
    };
    if (id == subscription.id) subscription.end();
    return JSValue.jsUndefined;
}

// ============================================================================
// The natives
// ============================================================================

fn nativeSteps(comptime native: Native) runtime.BuiltinSteps {
    return &struct {
        fn steps(data: ?*anyopaque, args: []const JSValue) runtime.EngineError!JSValue {
            const driver: *TestDriver = @ptrCast(@alignCast(data orelse return error.OperationFailed));
            const realm = engine.currentRealm() orelse return error.OperationFailed;
            return switch (native) {
                .action => sendAction(driver, realm, args),
                .bidi_log_subscribe => logSubscribe(driver, realm, args),
                .bidi_log_unsubscribe => logUnsubscribe(driver, args),
            };
        }
    }.steps;
}

/// The window of `realm`: the active window of the browsing context whose
/// window is in it.
fn windowOfRealm(realm: runtime.Context) ?*Instance {
    const navigables = browser_state.navigablesOf(realm) orelse return null;
    for (navigables.contexts()) |context| {
        if (context.orphaned) continue;
        const window_ptr = context.getActiveWindow() orelse continue;
        const window: *Instance = @ptrCast(@alignCast(window_ptr));
        if (window.ctx == realm) return window;
    }
    return null;
}

fn argument(args: []const JSValue, index: usize) JSValue {
    return if (index < args.len) args[index] else JSValue.jsUndefined;
}

/// A WindowProxy argument (a `context`), or null for null/undefined.
fn windowArgument(realm: runtime.Context, value: JSValue) ?*Instance {
    if (value.isNullOrUndefined()) return null;
    const instance = engine.convertToPlatformObject(realm, value) orelse return null;
    if (instance.stateAs(interfaces.Window.State) == null) return null;
    return instance;
}

// ============================================================================
// The vendor file, for every document the tests drive
// ============================================================================

/// The driver whose natives the frame loader defines.
threadlocal var frame_driver: ?*TestDriver = null;

/// Register `driver` as the answer for every document - the page's, its
/// frames' and its popups' - of the
/// Browser whose scope is `scope` (src/html/embedder_scripts.zig): called
/// once, at startup.
pub fn registerForFrames(driver: *TestDriver, scope: *runtime.BrowserScope) !void {
    frame_driver = driver;
    try html.embedder_scripts.register(scope, &frameLoader);
}

pub fn unregisterForFrames(scope: *runtime.BrowserScope) void {
    html.embedder_scripts.unregister(scope);
    frame_driver = null;
}

/// The vendor file, for a document in `realm`, with the natives defined
/// there first; owned by the realm's allocator.
pub fn vendorFor(driver: *TestDriver, realm: runtime.Context) ?[]const u8 {
    driver.defineNatives(realm);
    return realm.allocator.dupe(u8, vendor_js) catch null;
}

fn frameLoader(realm: runtime.Context, src: []const u8) ?[]const u8 {
    if (!std.mem.eql(u8, src, vendor_path)) return null;
    const driver = frame_driver orelse return null;
    return vendorFor(driver, realm);
}
