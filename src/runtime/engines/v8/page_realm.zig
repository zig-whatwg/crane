//! The page realm's engine half: the V8 side of the Engine operations a
//! Window's realm needs (AGENTS.md, "The engine boundary").
//!
//! The spec half stays with the host - `src/browser/Context.zig` keeps the map
//! of active timers and the animation frame callbacks, and runs HTML's steps
//! over them. What lives here is what only V8 can do: bind a native function
//! to a global, convert its arguments as WebIDL says, and call back into
//! script.

const std = @import("std");
const runtime = @import("runtime");
const ffi = @import("ffi.zig");
const realm_entry = @import("realm_entry.zig");
const context_manager = @import("context_manager.zig");
const isolate_ownership = @import("isolate_ownership.zig");
const cross_origin = @import("cross_origin.zig");

const EngineError = runtime.EngineError;
const JSValue = runtime.JSValue;

const log = std.log.scoped(.page_realm);

/// The V8 context a realm runs in, or null for one that has none any more (a
/// retired frame's).
fn contextOf(realm: runtime.Context) ?*ffi.Context {
    const engine_ctx = realm.engine_ctx orelse return null;
    return @ptrCast(@alignCast(engine_ctx));
}

/// An OWNED handle for a `Global<Value>*` this file acquired and hands over.
fn ownedHandle(value: *ffi.Value) JSValue {
    return .{ .handle = .{ .ptr = value } };
}

/// The V8 value a JSValue names, and whether it was made for the call (and so
/// is the caller's to dispose) or borrowed from the JSValue.
const Converted = struct {
    value: *ffi.Value,
    made: bool,

    fn release(self: Converted) void {
        if (self.made) ffi.v8_Global_Dispose(self.value);
    }
};

fn toV8(isolate: *ffi.Isolate, context: *ffi.Context, value: JSValue) EngineError!Converted {
    const conversions = @import("conversions.zig");
    const v8_value = conversions.toV8Value(JSValue, isolate, context, value) catch
        return EngineError.OperationFailed;
    // toV8Value hands back a handle as it is and an instance's wrapper
    // borrowed from the wrapper cache; anything else is a new Global.
    const made = switch (value) {
        .handle, .instance => false,
        else => true,
    };
    return .{ .value = v8_value, .made = made };
}

// ============================================================================
// invokeCallbackFunction
// ============================================================================

/// WebIDL "invoke a callback function", exception behavior "report".
///
/// The isolate runs microtasks automatically (the browser leaves V8's kAuto
/// policy in place), so when this call is the outermost one V8 performs the
/// checkpoint as `Call` returns - "clean up after running script" - and the
/// report below follows it, in WebIDL's order.
pub fn invokeCallbackFunction(
    realm: runtime.Context,
    callback: JSValue,
    this_arg: runtime.CallbackThis,
    args: []const JSValue,
    report: runtime.ReportExceptionFn,
    host: ?*anyopaque,
) EngineError!void {
    const context = contextOf(realm) orelse return EngineError.OperationFailed;
    const function: *ffi.Value = switch (callback) {
        .handle => |h| @ptrCast(@alignCast(h.ptr)),
        else => return EngineError.TypeError,
    };

    // Callbacks arrive from the event loop, where V8 has opened no
    // HandleScope and entered no context: the realm's own agent, then a scope
    // on its context (realm_entry.enter) - never whatever isolate is current,
    // which on a thread with a second agent is the other one. It found the
    // right one only while a page kept its agent entered for its life (lane
    // bfh1, [ruling bfh1-4]).
    const entered = try realm_entry.enter(realm);
    defer entered.leave();
    const isolate = entered.isolate;
    isolate_ownership.assertOwned(isolate, "page_realm.invokeCallbackFunction");

    // Step: "If ! IsCallable(F) is false" - only a [LegacyTreatNonObjectAsNull]
    // attribute's value can be - return undefined without calling it.
    if (!ffi.v8_Value_IsFunction(function)) return;

    // The callback this value. Null is undefined to v8_Function_CallCatching.
    var global_proxy: ?*ffi.Object = null;
    defer if (global_proxy) |g| ffi.v8_Object_Dispose(g);
    var this_value: ?Converted = null;
    defer if (this_value) |t| t.release();
    const receiver: ?*ffi.Value = switch (this_arg) {
        .undefined => null,
        // Context::Global is the global proxy: a Window realm's WindowProxy.
        .global_this => blk: {
            global_proxy = ffi.v8_Context_Global(context) orelse return EngineError.OperationFailed;
            break :blk @ptrCast(global_proxy.?);
        },
        .value => |v| blk: {
            this_value = try toV8(isolate, context, v);
            break :blk this_value.?.value;
        },
    };

    // The arguments, as V8 values. Most callbacks take one or two; the timer
    // handlers take whatever `any...` was given. (A platform object's wrapper
    // here, and `this` above, are the wrapper cache's weak handles, borrowed
    // across the later toV8 calls that allocate - the window leaks2's audit
    // found; only tests call this path.)
    var inline_buffer: [4]Converted = undefined;
    const converted: []Converted = if (args.len <= inline_buffer.len)
        inline_buffer[0..args.len]
    else
        realm.allocator.alloc(Converted, args.len) catch return EngineError.OutOfMemory;
    defer if (args.len > inline_buffer.len) realm.allocator.free(converted);
    var count: usize = 0;
    defer for (converted[0..count]) |c| c.release();
    for (args) |arg| {
        converted[count] = try toV8(isolate, context, arg);
        count += 1;
    }
    var inline_values: [4]*ffi.Value = undefined;
    const values: []*ffi.Value = if (args.len <= inline_values.len)
        inline_values[0..args.len]
    else
        realm.allocator.alloc(*ffi.Value, args.len) catch return EngineError.OutOfMemory;
    defer if (args.len > inline_values.len) realm.allocator.free(values);
    for (converted, values) |c, *v| v.* = c.value;

    var threw = false;
    // OWNED: the completion value, or what the call threw.
    const completion = ffi.v8_Function_CallCatching(
        context,
        function,
        receiver,
        @intCast(values.len),
        values.ptr,
        &threw,
    ) orelse return;
    defer ffi.v8_Global_Dispose(completion);
    if (!threw) return;

    reportThrown(context, completion, report, host);
}

/// Hand a thrown value to the host's "report an exception", with what V8 can
/// say about where it was thrown.
fn reportThrown(context: *ffi.Context, exception: *ffi.Value, report: runtime.ReportExceptionFn, host: ?*anyopaque) void {
    const info = ffi.v8_Exception_GetErrorInfo(context, exception);
    defer ffi.v8_FreeErrorInfo(info);
    var error_info = runtime.ErrorInfo{
        .message = "Uncaught exception",
        .filename = "",
        .lineno = 0,
        .colno = 0,
        // Borrowed: the caller's completion Global outlives the report.
        .error_value = .{ .handle = .{ .ptr = exception } },
        // The realm that threw: an isolated world's error event is that
        // world's only (html report_exception).
        .realm = context_manager.get(context),
    };
    if (info) |i| {
        if (i.getMessage()) |m| error_info.message = m;
        if (i.getResourceName()) |r| error_info.filename = r;
        if (i.line_number > 0) error_info.lineno = @intCast(i.line_number);
        // V8 counts columns from 0; ErrorEvent.colno counts from 1.
        if (i.column_number >= 0) error_info.colno = @intCast(i.column_number + 1);
    }
    report(host, &error_info);
}

// ============================================================================
// installWindowOperations: the window's native timers and animation frames
// ============================================================================

// The host's steps a Window realm's timers and animation frames run are the
// realm's own (`runtime.ContextData.window_operations`): set by
// installWindowOperations for a page's realm, taken from its parent by a
// frame's or a popup's when it is made (`defineOnFrame`), and ended with each
// realm (`endWindowOperations`). They were one per THREAD, ended by whichever
// realm installed them last: one Browser's page end took them from every other
// Browser's windows on the thread (tests/html/gs3_agent_state_one_thread_test.zig).

const NativeOperation = struct {
    name: []const u8,
    callback: ffi.FunctionCallback,
    length: i32,
    /// Whether the function skips WebIDL's "perform a security check" for a
    /// cross-origin `this` (cross_origin.acceptsAnyReceiver, as the generated
    /// binding's Window operations do) [cross_origin_objects].
    accepts_any_receiver: bool,

    fn window(comptime name: []const u8, callback: ffi.FunctionCallback, length: i32) NativeOperation {
        return .{
            .name = name,
            .callback = callback,
            .length = length,
            .accepts_any_receiver = comptime cross_origin.acceptsAnyReceiver("Window", name, .operation),
        };
    }
};

/// The Window members bound natively (see installWindowOperations'
/// declaration for why these are not the generated binding).
const window_operation_natives = [_]NativeOperation{
    .window("setTimeout", setTimeoutCallback, 1),
    .window("clearTimeout", clearTimeoutCallback, 0),
    .window("setInterval", setIntervalCallback, 1),
    .window("clearInterval", clearTimeoutCallback, 0),
    .window("requestAnimationFrame", requestAnimationFrameCallback, 1),
    .window("cancelAnimationFrame", cancelAnimationFrameCallback, 1),
};

pub fn installWindowOperations(realm: runtime.Context, operations: *const runtime.WindowOperations) EngineError!void {
    const context = contextOf(realm) orelse return EngineError.OperationFailed;
    // The realm's own agent, then a scope on its context (realm_entry.enter):
    // the host installs them outside any call, where the current isolate is
    // the thread's agent's - another agent's for a second agent's realm
    // ([ruling bfh1-4]; tests/v8/gs3_frame_window_operations_test.zig).
    const entered = try realm_entry.enter(realm);
    defer entered.leave();
    const global = ffi.v8_Context_Global(context) orelse return EngineError.OperationFailed;
    // Owned, and a handle to the global keeps the page alive.
    defer ffi.v8_Object_Dispose(global);

    // The realm's own; every window created under it - an iframe's, a popup's
    // - takes them from it (defineOnFrame), and gives up its timers when its
    // realm ends (`windowDestroyed`).
    realm.window_operations = operations;
    try defineNatives(entered.isolate, context, global, &window_operation_natives);
}

/// The end of `realm`'s window operations (destroyWindowRealm): a frame
/// made from it from now on gets none, and nothing reaches its steps through
/// it again. Only `realm`'s: its frames' - and every other window's - are
/// their own. After `windowDestroyed`, which runs them one last time.
pub fn endWindowOperations(realm: runtime.Context) void {
    realm.window_operations = null;
}

/// Define each of `natives` on `global`, as functions of `context`'s realm:
/// each one a regular operation of the [Global] Window, as WebIDL 3.7.6
/// makes it - "create an operation function" (its `length` the shortest
/// overload's required argument count, its `name` the identifier, no
/// constructor and so no `prototype`) - and its property defined
/// { [[Writable]]: true, [[Enumerable]]: true, [[Configurable]]: true }.
/// Defined, never assigned: a [[Set]] would run whatever the prototype chain
/// has under the name. They read `name` "" and had a `prototype` before.
fn defineNatives(isolate: *ffi.Isolate, context: *ffi.Context, global: *ffi.Object, natives: []const NativeOperation) EngineError!void {
    for (natives) |native| {
        // Every one of these returns a Global the caller owns; the function
        // keeps its template, and the property keeps the function.
        const template = ffi.v8_FunctionTemplate_New(isolate, native.callback, null) orelse return EngineError.OperationFailed;
        defer ffi.v8_FunctionTemplate_Dispose(template);
        ffi.v8_FunctionTemplate_SetLength(template, native.length);
        ffi.v8_FunctionTemplate_RemovePrototype(template);
        // WebIDL 3.7.6 step 2.3, "perform a security check" (HTML 7.2.1.1):
        // none of these is in CrossOriginProperties, so a cross-origin
        // WindowProxy `this` throws SecurityError before the arguments are
        // looked at - V8's access check on the receiver.
        if (!native.accepts_any_receiver) ffi.v8_FunctionTemplate_SetAcceptAnyReceiver(template, false);
        const function = ffi.v8_FunctionTemplate_GetFunction(template, context) orelse return EngineError.OperationFailed;
        defer ffi.v8_Function_Dispose(function);
        const key = ffi.v8_String_NewFromUtf8(isolate, native.name.ptr, @intCast(native.name.len)) orelse return EngineError.OperationFailed;
        defer ffi.v8_String_Dispose(key);
        ffi.v8_Function_SetName(function, key);
        _ = ffi.v8_Object_DefineProperty(global, context, @ptrCast(key), @ptrCast(function), true, true, true);
    }
}

/// A frame's or a popup's window, `realm`, made by engine.createWindowRealm
/// with `parent`: it takes the window operations its parent's window has -
/// the page's, through every level of frames - and defines them on its
/// global. Without them every frame ran the WebIDL stubs - setTimeout threw
/// NotSupportedError in every iframe. `context` is `realm`'s, entered.
pub fn defineOnFrame(isolate: *ffi.Isolate, context: *ffi.Context, realm: runtime.Context, parent: runtime.Context) void {
    const operations = parent.window_operations orelse return;
    realm.window_operations = operations;
    const global = ffi.v8_Context_Global(context) orelse return;
    // Owned, and a handle to the global keeps the frame alive.
    defer ffi.v8_Object_Dispose(global);
    defineNatives(isolate, context, global, &window_operation_natives) catch |err| {
        log.warn("a frame's window operations were not defined: {}", .{err});
    };
}

/// `realm`'s window ends (engine.destroyWindowRealm): its timers and
/// animation frames go with it, through its own window operations
/// (WindowOperations.windowDestroyed) - before `endWindowOperations` ends
/// them. A realm with none (ended already, or never given any) has nothing
/// to run.
pub fn frameWindowDestroyed(realm: runtime.Context) void {
    const operations = realm.window_operations orelse return;
    operations.windowDestroyed(realm);
}

/// `v8_Integer_New` allocates a Global and SetReturnValue only reads it, so
/// the caller still owns it - an undisposed one per return is how 14,774
/// `v8_Number_New` handles leaked in a single timers file.
fn setIntegerReturn(info: *const ffi.FunctionCallbackInfo, isolate: *ffi.Isolate, value: i32) void {
    const boxed = ffi.v8_Integer_New(isolate, value);
    defer ffi.v8_Global_Dispose(@ptrCast(boxed));
    info.setReturnValue(@ptrCast(boxed));
}

fn throwTypeError(isolate: *ffi.Isolate, message: []const u8) void {
    // Both are owned Globals; ThrowException takes its own reference.
    const text = ffi.v8_String_NewFromUtf8(isolate, message.ptr, @intCast(message.len)) orelse return;
    defer ffi.v8_String_Dispose(text);
    const exception = ffi.v8_Exception_TypeError(@ptrCast(text)) orelse return;
    defer ffi.v8_Global_Dispose(exception);
    ffi.v8_Isolate_ThrowException(isolate, exception);
}

fn setTimeoutCallback(info: *const ffi.FunctionCallbackInfo) callconv(.c) void {
    const realm = receiverWindowRealm(info) orelse return;
    timerInitializationFromCall(info, realm, false);
}

fn setIntervalCallback(info: *const ffi.FunctionCallbackInfo) callconv(.c) void {
    const realm = receiverWindowRealm(info) orelse return;
    timerInitializationFromCall(info, realm, true);
}

/// WebIDL 3.7.6 "create an operation function" step 2.1, for these Window
/// operations: "If esValue is null or undefined, set esValue to realm's
/// global object" - V8 hands a FunctionTemplate function the global proxy
/// for those - and step 2.1.3: "If esValue does not implement the interface
/// target, throw a TypeError." So `Object.create(globalThis).setInterval(f)`
/// and `clearTimeout.call({}, 0)` throw, as in Chrome 157, Firefox 160 and
/// Safari 27.2 (webidl/ecmascript-binding/global-object-implicit-this-value
/// {.any,-cross-realm}.html; a worker's global scope already did). The
/// function's own Window - its realm's global - is the answer without a
/// handle; any other receiver goes by THE Window-receiver rule
/// (binding_plumbing.windowOf), which every generated Window member uses.
///
/// The answer is the realm of that Window - esValue's, which the operation
/// acts on: HTML's timer initialization steps run for `this` ("global"), so
/// `window.setTimeout.call(frame, "...")` makes the timer in the frame's map,
/// under the frame's Content Security Policy, and
/// `frame.setTimeout.call(window, ...)` in the window's
/// (content-security-policy/unsafe-eval/eval-scripts-setTimeout-setInterval-
/// cross-realm.html; Chrome 157, Firefox 160 and Safari 27.2 pass). They acted
/// on the function's realm. Null, with the TypeError thrown, when the
/// receiver is no Window.
fn receiverWindowRealm(info: *const ffi.FunctionCallbackInfo) ?runtime.Context {
    const isolate = info.getIsolate();
    const own_id = ffi.FunctionCallbackInfo.v8_FunctionCallbackInfo_ContextIdIfThisIsCurrentGlobal(info);
    // An isolated world's global (protocol_worlds.zig) answers its world
    // realm: the host keeps the Window's state on the Window's main realm
    // (engine.mainRealmOf) - one map of active timers whatever world calls,
    // Blink's DOMTimerCoordinator per window - and runs what the world gave
    // it IN the world: a string handler is compiled there, a callback's this
    // is the world's WindowProxy (Blink's ScheduledAction keeps the caller's
    // ScriptState).
    if (own_id != 0) return context_manager.getByKey(own_id);
    const this_obj = info.getThis();
    defer ffi.v8_Object_Dispose(this_obj);
    if (@import("binding_plumbing.zig").windowOf(isolate, this_obj)) |found| {
        const window: *runtime.Instance = @ptrCast(@alignCast(found));
        return window.ctx;
    }
    throwTypeError(isolate, "Illegal invocation");
    return null;
}

/// The binding of `long setTimeout(TimerHandler handler, optional long
/// timeout = 0, any... arguments)` and of setInterval: WebIDL argument
/// conversion, then the host's timer initialization steps.
fn timerInitializationFromCall(info: *const ffi.FunctionCallbackInfo, realm: runtime.Context, repeat: bool) void {
    const isolate = info.getIsolate();
    const argc: usize = @intCast(@max(info.length(), 0));

    // `handler` is required: WebIDL throws a TypeError for a call without it.
    if (argc < 1) {
        return throwTypeError(isolate, if (repeat)
            "Failed to execute 'setInterval' on 'Window': 1 argument required, but only 0 present."
        else
            "Failed to execute 'setTimeout' on 'Window': 1 argument required, but only 0 present.");
    }

    const context = ffi.v8_Isolate_GetCurrentContext(isolate) orelse return;
    defer ffi.v8_Context_Dispose(context);

    // The receiver's realm (receiverWindowRealm) and its own window
    // operations. Found before any argument is converted: the handler's
    // conversion asks the host about a platform object.
    const operations = realm.window_operations orelse return setIntegerReturn(info, isolate, 0);

    // TimerHandler is (TrustedScript or DOMString or Function), converted as
    // the union algorithm does (WebIDL 3.2.24): a platform object the host
    // says implements TrustedScript is that member (step 4), as it is; a
    // callable is the Function member (step 10); anything else is converted
    // by ToString HERE, at the call (step 15) - which runs script
    // (evil-spec-example.any.js has a toString() that itself calls
    // setTimeout) and can throw. A null from ToString means it threw: the
    // exception is pending, and returning rethrows it. The callable test
    // comes first here, as no platform object is callable (platformObjectOf
    // answers null for every function): the same result, and a Function
    // handler - nearly every timer - is never asked about.
    const handler_value = info.get(0);
    const handler: runtime.WindowTimerHandler = if (ffi.v8_Value_IsFunction(handler_value))
        .{ .function = ownedHandle(handler_value) }
    else if (if (@import("conversions.zig").platformObjectOf(handler_value)) |instance| operations.isTrustedScript(instance) else false)
        .{ .trusted_script = ownedHandle(handler_value) }
    else blk: {
        defer ffi.v8_Global_Dispose(handler_value);
        const source = ffi.v8_Value_ToString(handler_value, context) orelse return;
        // A Global<Value> of the string for the host, which releases it with
        // releaseValue; the Global<String> goes back through its own dispose,
        // which keeps the live-string counter balanced.
        defer ffi.v8_String_Dispose(source);
        const value = ffi.v8_Global_Clone(@ptrCast(source)) orelse return;
        break :blk .{ .string = ownedHandle(value) };
    };
    var handler_owned = true;
    defer if (handler_owned) switch (handler) {
        .function, .trusted_script, .string => |h| ffi.v8_Global_Dispose(@ptrCast(@alignCast(h.handle.ptr))),
    };

    // `optional long timeout = 0` is ToInt32: ToNumber - script again, and it
    // can throw - then modulo 2^32, so 2**32 is 0 rather than 49 days.
    var timeout: i32 = 0;
    if (argc >= 2) {
        const timeout_value = info.get(1);
        defer ffi.v8_Global_Dispose(timeout_value);
        if (!ffi.v8_Value_IsUndefined(timeout_value) and
            !ffi.v8_Value_ToInt32(timeout_value, context, &timeout)) return;
    }

    // `any... arguments`, for every run of a Function handler. Each is an
    // owned Global handed to the host; the slice is only lent for the call.
    const arguments = realm.allocator.alloc(JSValue, argc -| 2) catch return setIntegerReturn(info, isolate, 0);
    defer realm.allocator.free(arguments);
    for (arguments, 2..) |*argument, i| argument.* = ownedHandle(info.get(@intCast(i)));

    handler_owned = false;
    const id = operations.initializeTimer(realm, handler, timeout, arguments, repeat) catch |err| switch (err) {
        // The host's steps ran script that threw (a Trusted Types default
        // policy): leave it in flight.
        error.ExceptionPending => return,
        else => return @import("conversions.zig").throwWebIDLErrorFromContext(isolate, context, @errorName(err)),
    };
    setIntegerReturn(info, isolate, id);
}

/// clearTimeout(id) and clearInterval(id): one algorithm, "clear the timer
/// with id from the map of setTimeout and setInterval IDs", so either clears
/// either kind.
fn clearTimeoutCallback(info: *const ffi.FunctionCallbackInfo) callconv(.c) void {
    const isolate = info.getIsolate();
    const realm = receiverWindowRealm(info) orelse return;
    if (info.length() < 1) return;

    const id_value = info.get(0);
    defer ffi.v8_Global_Dispose(id_value);
    const context = ffi.v8_Isolate_GetCurrentContext(isolate) orelse return;
    defer ffi.v8_Context_Dispose(context);

    // `optional long id = 0`: ToInt32, like the timeout - so "5" is 5, and a
    // throwing valueOf propagates.
    var id: i32 = 0;
    if (!ffi.v8_Value_ToInt32(id_value, context, &id)) return;

    // The receiver's realm: an id names a timer in ITS window's map only.
    const operations = realm.window_operations orelse return;
    operations.clearTimer(realm, id);
}

/// requestAnimationFrame(callback).
fn requestAnimationFrameCallback(info: *const ffi.FunctionCallbackInfo) callconv(.c) void {
    const isolate = info.getIsolate();
    const realm = receiverWindowRealm(info) orelse return;

    // WebIDL: `FrameRequestCallback callback` is required and not nullable,
    // so a call without it, or with anything not callable (null, a number, a
    // plain object), throws a TypeError - as setTimeout's missing handler
    // does - with Chrome's messages; Firefox and Safari throw too. It used to
    // return the 0 sentinel, which zone.js's own suite (Angular's) asserts
    // against ("should be tolerant of invalid arguments": toThrow()).
    if (info.length() < 1) return throwTypeError(isolate, "Failed to execute 'requestAnimationFrame' on 'Window': 1 argument required, but only 0 present.");

    // OWNED from here: handed to the host, or disposed on the way out.
    const callback_value = info.get(0);
    if (!ffi.v8_Value_IsFunction(callback_value)) {
        ffi.v8_Global_Dispose(callback_value);
        return throwTypeError(isolate, "Failed to execute 'requestAnimationFrame' on 'Window': The callback provided as parameter 1 is not a function.");
    }
    // The receiver's realm: its window's map of animation frame callbacks.
    const operations = realm.window_operations orelse {
        ffi.v8_Global_Dispose(callback_value);
        return setIntegerReturn(info, isolate, 0);
    };

    const handle = operations.requestAnimationFrame(realm, ownedHandle(callback_value));
    setIntegerReturn(info, isolate, @intCast(handle));
}

/// cancelAnimationFrame(handle). An unknown handle must do nothing.
fn cancelAnimationFrameCallback(info: *const ffi.FunctionCallbackInfo) callconv(.c) void {
    const isolate = info.getIsolate();
    const realm = receiverWindowRealm(info) orelse return;
    if (info.length() < 1) return;

    const handle_value = info.get(0);
    defer ffi.v8_Global_Dispose(handle_value);
    if (!ffi.v8_Value_IsNumber(handle_value)) return;
    const context = ffi.v8_Isolate_GetCurrentContext(isolate) orelse return;
    defer ffi.v8_Context_Dispose(context);
    const as_f64 = ffi.v8_Value_NumberValue(handle_value, context);
    if (std.math.isNan(as_f64) or as_f64 < 1 or as_f64 > @as(f64, @floatFromInt(std.math.maxInt(u32)))) return;

    const operations = realm.window_operations orelse return;
    operations.cancelAnimationFrame(realm, @intFromFloat(as_f64));
}
