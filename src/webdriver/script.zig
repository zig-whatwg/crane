//! W3C WebDriver 13.2, "Executing Script": Execute Script and Execute Async
//! Script, with "JSON deserialize" of the arguments and "JSON clone" of the
//! result - on the remote end's Browser thread, through the engine protocol.
//!
//! "Execute a function body" (13.2) makes the body a function of the current
//! browsing context's window's realm and calls it with the window as `this`
//! and the arguments; the result is awaited as a promise. The function is
//! made from source text, `(function() {<body>})`, as chromedriver and
//! Marionette make it (chromedriver's CallFunction wraps the script in a
//! function's source; Marionette's evaluate.sys.mjs `sandbox.evaluate` the
//! same) - not subject to the document's CSP (the note after 13.2's steps).
//! Execute Async Script's resolving function is made by script too: a small
//! helper of 8.1-8.11's steps (a promise, its resolve appended to the
//! arguments, a returned thenable adopted), as chromedriver's
//! execute_async_script.js does in the page's main world.
//!
//! An answer comes when the promise settles: its reaction (engine
//! reactToPromise) runs the JSON clone and answers, or the session's script
//! timeout answers "script timeout" first. The reaction owns the pending
//! command's memory - exactly one of fulfilled, rejected or dropped runs -
//! so a command abandoned by its timeout, or by its remote end's end, is
//! freed by the reaction, which then answers nothing. A realm that ends
//! with the promise pending drops the reaction: "javascript error", with
//! chromedriver's words ("document unloaded while waiting for result").

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const interfaces = @import("interfaces");
const callbacks = @import("callbacks");
const remote_end = @import("remote_end.zig");

const Instance = runtime.Instance;
const JSValue = runtime.JSValue;
const RemoteEnd = remote_end.RemoteEnd;
const Answer = remote_end.Answer;
const Completion = remote_end.Completion;
const Failure = remote_end.Failure;
const log = std.log.scoped(.webdriver_script);

/// The web element, shadow root, web frame and web window identifiers
/// (12, 12.2, 11.5).
pub const element_identifier = "element-6066-11e4-a52e-4f735466cecf";
pub const shadow_identifier = "shadow-6066-11e4-a52e-4f735466cecf";
pub const frame_identifier = "frame-075b-4da1-b6ba-e579c2d3230a";
pub const window_identifier = "window-fcc6-11e5-b4f8-330a88ab9d7f";

/// Execute Async Script's steps 8.1-8.11 as a function of the body's
/// function and its arguments, called with the window as `this`: its
/// promise settles as the command's does.
const async_helper_source =
    \\(function (fn, args) {
    \\  var resolve, reject;
    \\  var promise = new Promise(function (a, b) { resolve = a; reject = b; });
    \\  args.push(resolve);
    \\  var result;
    \\  try { result = fn.apply(this, args); } catch (e) { reject(e); return promise; }
    \\  if (result === null || (typeof result !== "object" && typeof result !== "function")) return promise;
    \\  var then;
    \\  try { then = result.then; } catch (e) { reject(e); return promise; }
    \\  if (typeof then !== "function") return promise;
    \\  Promise.resolve(result).then(resolve, reject);
    \\  return promise;
    \\})
;

/// An Execute (Async) Script awaiting its promise.
pub const Pending = struct {
    allocator: std.mem.Allocator,
    /// Null once the remote end ended: nothing is answered then.
    remote: ?*RemoteEnd,
    completion: Completion,
    realm: runtime.Context,
    /// The navigable whose seen nodes the result's references join.
    navigable: u64,
    answered: bool = false,
    timer: ?runtime.TimerInterface = null,
    timer_id: ?runtime.TimerId = null,

    const steps: engine.PromiseReactionSteps = .{ .fulfilled = fulfilled, .rejected = rejected, .dropped = dropped };

    /// Step 11: fulfilled with `value` - its JSON clone.
    fn fulfilled(data: ?*anyopaque, value: JSValue) void {
        const self: *Pending = @ptrCast(@alignCast(data.?));
        defer self.free();
        if (self.answered) return;
        const remote = self.remote orelse return;
        self.answerClone(remote, value, false);
    }

    /// Step 12: rejected with `reason` - javascript error.
    fn rejected(data: ?*anyopaque, reason: JSValue) void {
        const self: *Pending = @ptrCast(@alignCast(data.?));
        defer self.free();
        if (self.answered) return;
        const remote = self.remote orelse return;
        self.answerClone(remote, reason, true);
    }

    /// The reaction ended unrun: the realm (or its agent) ended first.
    fn dropped(data: ?*anyopaque) void {
        const self: *Pending = @ptrCast(@alignCast(data.?));
        defer self.free();
        if (self.answered or self.remote == null) return;
        self.answer(.{ .failure = .{ .code = .javascript_error, .message = "document unloaded while waiting for result" } });
    }

    /// The script timeout fired first (step 10).
    fn timedOut(data: ?*anyopaque) void {
        const self: *Pending = @ptrCast(@alignCast(data.?));
        self.timer_id = null;
        if (self.answered or self.remote == null) return;
        self.answer(.{ .failure = .{ .code = .script_timeout, .message = "the script did not finish within the session's script timeout" } });
    }

    fn answerClone(self: *Pending, remote: *RemoteEnd, value: JSValue, is_rejection: bool) void {
        var out: std.Io.Writer.Allocating = .init(self.allocator);
        defer out.deinit();
        var clone: Clone = .{ .remote = remote, .realm = self.realm, .navigable = self.navigable, .out = &out.writer };
        defer clone.deinit();
        clone.value(value) catch |err| return self.answer(.{ .failure = cloneFailure(err) });
        if (is_rejection) {
            const message = describe(self.allocator, self.realm, value);
            defer if (message) |text| self.allocator.free(text);
            return self.answer(.{ .failure = .{ .code = .javascript_error, .message = message orelse "the script's promise was rejected" } });
        }
        self.answer(.{ .success = out.written() });
    }

    fn answer(self: *Pending, result: Answer) void {
        self.answered = true;
        self.cancelTimer();
        self.completion.done(self.completion.context, result);
    }

    fn cancelTimer(self: *Pending) void {
        const id = self.timer_id orelse return;
        self.timer_id = null;
        if (self.timer) |timer| _ = timer.clearTimeout(id);
    }

    /// The remote end ends: a command not yet answered is answered now -
    /// its local end may be waiting on it - and nothing more after; the
    /// reaction frees the record when it runs or is dropped.
    pub fn abandon(self: *Pending) void {
        self.cancelTimer();
        if (!self.answered) self.answer(.{ .failure = .{ .code = .unknown_error, .message = "the session ended" } });
        self.remote = null;
    }

    fn free(self: *Pending) void {
        self.cancelTimer();
        if (self.remote) |remote| remote.forgetScript(self);
        self.allocator.destroy(self);
    }
};

/// Execute Script (13.2.1) or Execute Async Script (13.2.2).
pub fn execute(remote: *RemoteEnd, request: remote_end.Request, completion: Completion, is_async: bool) void {
    const fail = struct {
        fn f(c: Completion, code: @import("protocol.zig").ErrorCode, message: []const u8) void {
            c.done(c.context, .{ .failure = .{ .code = code, .message = message } });
        }
    }.f;
    // Step 1: "extract the script arguments from a request".
    const parameters = switch (request.parameters) {
        .object => |o| o,
        else => return fail(completion, .invalid_argument, "the parameters are not an object"),
    };
    const body = switch (parameters.get("script") orelse return fail(completion, .invalid_argument, "script is not a string")) {
        .string => |s| s,
        else => return fail(completion, .invalid_argument, "script is not a string"),
    };
    const args = switch (parameters.get("args") orelse return fail(completion, .invalid_argument, "args is not an array")) {
        .array => |a| a.items,
        else => return fail(completion, .invalid_argument, "args is not an array"),
    };
    // Step 2: the current browsing context, still open.
    const context = remote.currentBrowsingContext() orelse return fail(completion, .no_such_window, "the current browsing context is no longer open");
    const window: *Instance = @ptrCast(@alignCast(context.getActiveWindow() orelse return fail(completion, .no_such_window, "the current browsing context has no window")));
    const realm = window.ctx;
    const allocator = remote.allocator;

    // Step 1.5: "JSON deserialize" the arguments.
    var holds: std.ArrayListUnmanaged(engine.Owned) = .empty;
    defer {
        for (holds.items) |held| held.release();
        holds.deinit(allocator);
    }
    var values: std.ArrayListUnmanaged(JSValue) = .empty;
    defer values.deinit(allocator);
    var deserializer: Deserializer = .{ .remote = remote, .realm = realm, .holds = &holds };
    for (args) |arg| {
        const value = deserializer.value(arg, 0) catch |err| return completion.done(completion.context, .{ .failure = deserializer.failure(err) });
        values.append(allocator, value) catch return fail(completion, .unknown_error, "out of memory");
    }

    // "Execute a function body", steps 4-8: the body as a function of the
    // window's realm. A body that does not parse completes normally with
    // null (step 4).
    const source = std.mem.concat(allocator, u8, &.{ "(function() {\n", body, "\n})" }) catch return fail(completion, .unknown_error, "out of memory");
    defer allocator.free(source);
    const function = engine.evaluateClassicScript(realm, .{ .utf8 = source }, "", null, quiet) catch {
        return completion.done(completion.context, .{ .success = "null" });
    };
    var callback: engine.CallbackFunction = .{ .function = function, .context = null };
    defer callback.release();

    const pending = allocator.create(Pending) catch return fail(completion, .unknown_error, "out of memory");
    pending.* = .{ .allocator = allocator, .remote = remote, .completion = completion, .realm = realm, .navigable = context.id };

    // The promise whose settling answers the command.
    const promise: engine.Owned = if (is_async) blk: {
        const helper = engine.evaluateClassicScript(realm, .{ .utf8 = async_helper_source }, "", null, quiet) catch {
            allocator.destroy(pending);
            return fail(completion, .unknown_error, "the remote end's script helper did not compile");
        };
        var helper_callback: engine.CallbackFunction = .{ .function = helper, .context = null };
        defer helper_callback.release();
        const list = engine.createSequenceOfValues(realm, values.items) catch {
            allocator.destroy(pending);
            return fail(completion, .unknown_error, "out of memory");
        };
        defer list.release();
        // 8.1-8.11, with the window as `this`.
        // The helper is a Function (callback Function = any (any...
        // arguments)): its generated invoker, the arguments as its any...
        const called = callbacks.call.Function.invoke(realm, &helper_callback, .global_this, .{ .arguments = &.{ function.borrow(), list.borrow() } }, .rethrow, allocator) catch {
            allocator.destroy(pending);
            return fail(completion, .javascript_error, "the script could not be run");
        };
        switch (called) {
            // The promise's hold moves to the caller.
            .normal => |held| break :blk held.js,
            .throw => |thrown| {
                defer thrown.release();
                allocator.destroy(pending);
                return answerThrow(completion, allocator, realm, thrown.borrow());
            },
        }
    } else blk: {
        // Execute Script step 8.1: "promise-calling execute a function body"
        // - step 9, Function.[[Call]](window, parameters) - then its value
        // resolved as a promise (PromiseResolve), or its throw rejected.
        // The body is a Function too: its generated invoker.
        const called = callbacks.call.Function.invoke(realm, &callback, .global_this, .{ .arguments = values.items }, .rethrow, allocator) catch {
            allocator.destroy(pending);
            return fail(completion, .javascript_error, "the script could not be run");
        };
        switch (called) {
            .throw => |thrown| {
                defer thrown.release();
                allocator.destroy(pending);
                return answerThrow(completion, allocator, realm, thrown.borrow());
            },
            .normal => |held| {
                defer held.release(allocator);
                const resolved = engine.promiseResolve(realm, held.value) catch {
                    allocator.destroy(pending);
                    return fail(completion, .unknown_error, "the result could not be resolved");
                };
                switch (resolved) {
                    .normal => |promise| break :blk promise,
                    .throw => |thrown| {
                        defer thrown.release();
                        allocator.destroy(pending);
                        return answerThrow(completion, allocator, realm, thrown.borrow());
                    },
                }
            },
        }
    };
    defer promise.release();

    remote.trackScript(pending) catch {
        allocator.destroy(pending);
        return fail(completion, .unknown_error, "out of memory");
    };
    engine.reactToPromise(realm, promise.borrow(), &Pending.steps, pending) catch {
        remote.forgetScript(pending);
        allocator.destroy(pending);
        return fail(completion, .unknown_error, "the script's promise could not be awaited");
    };
    // Steps 4-6 and 10: the session's script timeout, null for none.
    if (!pending.answered) {
        if (request.timeouts.script) |ms| {
            if (remote.timers()) |timer| {
                pending.timer = timer;
                pending.timer_id = timer.setTimeout(ms, &Pending.timedOut, pending);
            }
        }
    }
}

/// What a throw or rejection answers: javascript error, described.
fn answerThrow(completion: Completion, allocator: std.mem.Allocator, realm: runtime.Context, thrown: JSValue) void {
    const message = describe(allocator, realm, thrown);
    defer if (message) |text| allocator.free(text);
    completion.done(completion.context, .{ .failure = .{ .code = .javascript_error, .message = message orelse "the script threw" } });
}

/// A thrown value's string ("Error: boom"), or null when converting it
/// throws. OWNED.
fn describe(allocator: std.mem.Allocator, realm: runtime.Context, value: JSValue) ?[]u8 {
    return engine.convertToDOMString(realm, value, allocator) catch null;
}

/// The remote end's own script is reported to no one: its errors are the
/// command's answer, never the page's error event.
const quiet: engine.Reporter = .{ .report = struct {
    fn report(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}
}.report };

fn cloneFailure(err: Clone.Error) Failure {
    return switch (err) {
        error.StaleElementReference => .{ .code = .stale_element_reference, .message = "the result holds an element that is stale" },
        error.DetachedShadowRoot => .{ .code = .detached_shadow_root, .message = "the result holds a detached shadow root" },
        error.JavascriptError => .{ .code = .javascript_error, .message = "the result could not be cloned: it is cyclic, or reading it threw" },
        error.OutOfMemory, error.WriteFailed => .{ .code = .unknown_error, .message = "out of memory" },
    };
}

// ============================================================================
// JSON clone (13.2)
// ============================================================================

/// "Internal JSON clone" of a value, written as JSON text.
pub const Clone = struct {
    remote: *RemoteEnd,
    realm: runtime.Context,
    navigable: u64,
    out: *std.Io.Writer,
    /// "seen": the objects being cloned, outermost first (BORROWED handles,
    /// alive while their clone runs).
    seen: std.ArrayListUnmanaged(JSValue) = .empty,

    pub const Error = error{ StaleElementReference, DetachedShadowRoot, JavascriptError, OutOfMemory, WriteFailed };

    /// No nesting deeper than this: a structure that deep is no result a
    /// local end can use, and recursing on would run out of stack.
    const max_depth = 512;

    pub fn deinit(self: *Clone) void {
        self.seen.deinit(self.remote.allocator);
    }

    pub fn value(self: *Clone, v: JSValue) Error!void {
        const realm = self.realm;
        const w = self.out;
        switch (engine.typeOf(realm, v)) {
            // "undefined, null: success with data null."
            .undefined, .null => try w.writeAll("null"),
            // "type Boolean, Number, String: success with data value."
            .boolean => try w.writeAll(if (engine.toBoolean(realm, v)) "true" else "false"),
            .number => try writeNumber(w, engine.convertToUnrestrictedDouble(realm, v) catch return error.JavascriptError),
            .string => {
                const text = engine.convertToDOMString(realm, v, self.remote.allocator) catch return error.JavascriptError;
                defer self.remote.allocator.free(text);
                try std.json.Stringify.encodeJsonString(text, .{}, w);
            },
            // Neither JSON nor a reference: JSON.stringify throws on them.
            .symbol, .bigint => return error.JavascriptError,
            .object => try self.object(v),
        }
    }

    fn object(self: *Clone, v: JSValue) Error!void {
        const realm = self.realm;
        const w = self.out;
        if (engine.convertToPlatformObject(realm, v)) |instance| {
            // "instance of Element": stale, or its reference object.
            if (instance.implements(interfaces.Element.State)) {
                if (self.remote.isStale(instance)) return error.StaleElementReference;
                return self.reference(element_identifier, instance);
            }
            // "instance of ShadowRoot": detached, or its reference object.
            if (instance.implements(interfaces.ShadowRoot.State)) {
                if (self.remote.isDetachedShadowRoot(instance)) return error.DetachedShadowRoot;
                return self.reference(shadow_identifier, instance);
            }
            // "a WindowProxy object": its browsing context destroyed is
            // stale element reference; else the WindowProxy reference
            // object - a window's for a top-level browsing context, a
            // frame's for any other (11.5).
            if (instance.stateAs(interfaces.Window.State) != null) {
                const context = dom.browser_state.browsingContextOf(instance) orelse return error.StaleElementReference;
                if (context.is_closed or context.orphaned) return error.StaleElementReference;
                try w.print("{{\"{s}\":\"{d}\"}}", .{ if (context.isTopLevel()) window_identifier else frame_identifier, context.id });
                return;
            }
        }
        // "has an own property named toJSON that is a Function": the value
        // it returns.
        if (engine.hasOwnProperty(realm, v, "toJSON") catch return error.JavascriptError) {
            const to_json = engine.getProperty(realm, v, "toJSON") catch return error.JavascriptError;
            if (engine.isCallable(realm, to_json.borrow())) {
                var callback: engine.CallbackFunction = .{ .function = to_json, .context = null };
                defer callback.release();
                const called = callbacks.call.Function.invoke(realm, &callback, .{ .value = v }, .{}, .rethrow, self.remote.allocator) catch return error.JavascriptError;
                switch (called) {
                    .throw => |thrown| {
                        thrown.release();
                        return error.JavascriptError;
                    },
                    .normal => |held| {
                        defer held.release(self.remote.allocator);
                        return self.value(held.value);
                    },
                }
            }
            to_json.release();
        }
        try self.cloneAnObject(v);
    }

    /// "Clone an object" with internal JSON clone as the clone algorithm.
    fn cloneAnObject(self: *Clone, v: JSValue) Error!void {
        const realm = self.realm;
        const w = self.out;
        const allocator = self.remote.allocator;
        // Step 1: "If value is in seen, return error javascript error."
        for (self.seen.items) |earlier| if (engine.sameValue(realm, earlier, v)) return error.JavascriptError;
        if (self.seen.items.len >= max_depth) return error.JavascriptError;
        // Step 2.
        try self.seen.append(allocator, v);
        defer _ = self.seen.pop();
        // Step 3, "a collection": a new Array of its length.
        if (self.isCollection(v)) {
            const length_value = engine.getProperty(realm, v, "length") catch return error.JavascriptError;
            defer length_value.release();
            const length = engine.convertToUnrestrictedDouble(realm, length_value.borrow()) catch return error.JavascriptError;
            const count: u32 = if (length >= 0 and length <= std.math.maxInt(u32)) @intFromFloat(@floor(length)) else 0;
            try w.writeByte('[');
            var i: u32 = 0;
            while (i < count) : (i += 1) {
                if (i > 0) try w.writeByte(',');
                var name_buffer: [16]u8 = undefined;
                const name = std.fmt.bufPrint(&name_buffer, "{d}", .{i}) catch return error.OutOfMemory;
                // Step 4.2: Get, whose throw is javascript error.
                const item = engine.getProperty(realm, v, name) catch return error.JavascriptError;
                defer item.release();
                try self.value(item.borrow());
            }
            try w.writeByte(']');
            return;
        }
        // Otherwise a new Object, with each enumerable own property.
        const keys = engine.enumerableOwnPropertyKeys(realm, v, allocator) catch return error.JavascriptError;
        defer {
            for (keys) |key| allocator.free(key);
            allocator.free(keys);
        }
        try w.writeByte('{');
        for (keys, 0..) |key, i| {
            if (i > 0) try w.writeByte(',');
            try std.json.Stringify.encodeJsonString(key, .{}, w);
            try w.writeByte(':');
            const property = engine.getProperty(realm, v, key) catch return error.JavascriptError;
            defer property.release();
            try self.value(property.borrow());
        }
        try w.writeByte('}');
    }

    /// A collection (13.2): an Array, or an instance of DOMTokenList,
    /// FileList, HTMLAllCollection, HTMLCollection (its options and form
    /// controls collections derive from it) or NodeList.
    fn isCollection(self: *Clone, v: JSValue) bool {
        if (engine.isArrayExoticObject(self.realm, v)) return true;
        const instance = engine.convertToPlatformObject(self.realm, v) orelse return false;
        return instance.implements(interfaces.NodeList.State) or
            instance.implements(interfaces.HTMLCollection.State) or
            instance.implements(interfaces.HTMLAllCollection.State) or
            instance.implements(interfaces.DOMTokenList.State) or
            instance.implements(interfaces.FileList.State);
    }

    /// `{"<identifier>": "<node id>"}`: get or create the node's reference,
    /// seen in the navigable the command ran in.
    fn reference(self: *Clone, identifier: []const u8, node: *Instance) Error!void {
        const id = self.remote.nodes.getOrCreate(node, self.navigable) catch return error.OutOfMemory;
        try self.out.print("{{\"{s}\":\"{s}\"}}", .{ identifier, &id });
    }
};

fn writeNumber(w: *std.Io.Writer, n: f64) error{WriteFailed}!void {
    // JSON has no NaN or infinity: JSON.stringify writes null.
    if (std.math.isNan(n) or std.math.isInf(n)) return w.writeAll("null");
    if (n == @trunc(n) and @abs(n) < 9007199254740992.0) {
        if (n == 0) return w.writeAll("0");
        return w.print("{d}", .{@as(i64, @intFromFloat(n))});
    }
    return w.print("{d}", .{n});
}

// ============================================================================
// JSON deserialize (13.2)
// ============================================================================

/// "JSON deserialize": a request's JSON value as a script value of
/// `realm`, its references as their nodes and windows.
const Deserializer = struct {
    remote: *RemoteEnd,
    realm: runtime.Context,
    /// The arrays and objects made, released after the call.
    holds: *std.ArrayListUnmanaged(engine.Owned),
    failed: Failure = .{ .code = .invalid_argument, .message = "invalid argument" },

    const Error = error{ Failed, OutOfMemory };
    const max_depth = 512;

    fn failure(self: *const Deserializer, err: Error) Failure {
        return switch (err) {
            error.Failed => self.failed,
            error.OutOfMemory => .{ .code = .unknown_error, .message = "out of memory" },
        };
    }

    fn fail(self: *Deserializer, f: Failure) Error {
        self.failed = f;
        return error.Failed;
    }

    fn value(self: *Deserializer, json: std.json.Value, depth: usize) Error!JSValue {
        if (depth > max_depth) return self.fail(.{ .code = .invalid_argument, .message = "the arguments nest too deeply" });
        switch (json) {
            .null => return JSValue.jsNull,
            .bool => |b| return JSValue.fromBoolean(b),
            .integer => |i| return JSValue.fromNumber(@floatFromInt(i)),
            .float => |f| return JSValue.fromNumber(f),
            .number_string => |s| return JSValue.fromNumber(std.fmt.parseFloat(f64, s) catch std.math.nan(f64)),
            .string => |s| return JSValue.fromStringRef(s),
            .array => |list| {
                const allocator = self.remote.allocator;
                const items = try allocator.alloc(JSValue, list.items.len);
                defer allocator.free(items);
                for (list.items, items) |item, *out| out.* = try self.value(item, depth + 1);
                const array = engine.createSequenceOfValues(self.realm, items) catch return error.OutOfMemory;
                errdefer array.release();
                try self.holds.append(allocator, array);
                return array.borrow();
            },
            .object => |object| {
                // An object that represents a web element, shadow root, web
                // frame or web window: the node or window it names.
                if (object.get(element_identifier)) |reference| {
                    const id = switch (reference) {
                        .string => |s| s,
                        else => return self.fail(.{ .code = .invalid_argument, .message = "a web element reference is not a string" }),
                    };
                    return switch (self.remote.knownElement(id)) {
                        .node => |node| .{ .instance = node },
                        .failure => |f| self.fail(f),
                    };
                }
                if (object.get(shadow_identifier)) |reference| {
                    const id = switch (reference) {
                        .string => |s| s,
                        else => return self.fail(.{ .code = .invalid_argument, .message = "a shadow root reference is not a string" }),
                    };
                    return switch (self.remote.knownShadowRoot(id)) {
                        .node => |node| .{ .instance = node },
                        .failure => |f| self.fail(f),
                    };
                }
                if (object.get(frame_identifier)) |reference| return self.window(reference, false);
                if (object.get(window_identifier)) |reference| return self.window(reference, true);
                const allocator = self.remote.allocator;
                const members = try allocator.alloc(engine.DictionaryMember, object.count());
                defer allocator.free(members);
                var it = object.iterator();
                var i: usize = 0;
                while (it.next()) |entry| : (i += 1) {
                    members[i] = .{ .name = entry.key_ptr.*, .value = try self.value(entry.value_ptr.*, depth + 1) };
                }
                const made = engine.createDictionaryObject(self.realm, members) catch return error.OutOfMemory;
                errdefer made.release();
                try self.holds.append(allocator, made);
                return made.borrow();
            },
        }
    }

    /// "Deserialize a web frame" (top_level false) or "a web window" (true):
    /// the browsing context whose window handle the reference is - a frame
    /// is no top-level one (no such frame), a window is (no such window) -
    /// and its associated window.
    fn window(self: *Deserializer, reference: std.json.Value, top_level: bool) Error!JSValue {
        const handle = switch (reference) {
            .string => |s| s,
            else => return self.fail(.{ .code = .invalid_argument, .message = "a window reference is not a string" }),
        };
        const missing: Failure = if (top_level)
            .{ .code = .no_such_window, .message = "no window has that handle" }
        else
            .{ .code = .no_such_frame, .message = "no frame has that handle" };
        const id = std.fmt.parseInt(u64, handle, 10) catch return self.fail(missing);
        const context = self.remote.openContextById(id) orelse return self.fail(missing);
        if (context.isTopLevel() != top_level) return self.fail(missing);
        const window_instance: *Instance = @ptrCast(@alignCast(context.getActiveWindow() orelse return self.fail(missing)));
        return .{ .instance = window_instance };
    }
};
