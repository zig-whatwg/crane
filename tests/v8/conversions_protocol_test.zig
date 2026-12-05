//! The protocol operations the conversions lane added, as V8 implements them:
//! parseJsonInNewGlobal (WebCrypto "parse a JWK"), and IndexedDB's key
//! conversion needs - hasOwnProperty, thisTimeValue, isArrayExoticObject,
//! createDate - and agentHost.
//!
//! engine.parseJsonInNewGlobal: ECMAScript JSON.parse "in the context of a new
//! global object" (WebCrypto "parse a JWK" step 4).
//!
//! `engine.parseJsonToValue` uses the intrinsic parser but parses in the
//! caller's realm, so its result inherits the caller's Object.prototype: an
//! unwrapped JSON object with no `kty` would read `Object.prototype.kty =
//! "oct"` and pass "parse a JWK"'s step 6. These pin the new global: its
//! objects are not the caller's, a SyntaxError is the caller's, and the
//! throwaway global is collected once nothing refers to it.

const std = @import("std");
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const protocol = @import("engine");

var test_isolate: ?*ffi.Isolate = null;
var test_context: ?*ffi.Context = null;
var test_data: ?*runtime.ContextData = null;

/// The test's own agent, ended with the test (test_process.TestAgent);
/// `reset` clears what the file caches of it.
var test_agent: test_process.TestAgent = .{ .reset = reset };

fn reset() void {
    test_isolate = null;
    test_context = null;
    test_data = null;
}

/// The test's isolate and realm, as engine_webidl_conversions_test.zig makes
/// them: its own agent's (test_agent), ended with the test.
fn realm() !runtime.Context {
    const i = try test_agent.open(.{ .realm_allocator = std.heap.page_allocator });
    if (test_data == null) {
        const context = test_agent.context.?;
        const data = try test_agent.contextData(std.heap.page_allocator, .{ .engine_ctx = context });
        data.agent = @ptrCast(i);
        test_isolate = i;
        test_context = context;
        test_data = data;
    }
    return test_data.?;
}

fn eval(code: []const u8) !*ffi.Value {
    const context = test_context.?;
    const text = ffi.v8_String_NewFromUtf8(test_isolate.?, code.ptr, @intCast(code.len)) orelse return error.StringFailed;
    defer ffi.v8_String_Dispose(text);
    const script = ffi.v8_Script_Compile(context, text) orelse return error.CompileFailed;
    defer ffi.v8_Script_Dispose(script);
    return ffi.v8_Script_Run(context, script) orelse error.RunFailed;
}

fn evalInt(code: []const u8) !i32 {
    const value = try eval(code);
    defer ffi.v8_Value_Dispose(value);
    return ffi.v8_Value_Int32Value(value, test_context.?);
}

fn setGlobal(name: []const u8, handle: *anyopaque) !void {
    const context = test_context.?;
    const global = ffi.v8_Context_Global(context) orelse return error.NoGlobal;
    defer ffi.v8_Object_Dispose(global);
    const key = ffi.v8_String_NewFromUtf8(test_isolate.?, name.ptr, @intCast(name.len)) orelse return error.StringFailed;
    defer ffi.v8_String_Dispose(key);
    _ = ffi.v8_Object_Set(global, context, @ptrCast(key), @ptrCast(@alignCast(handle)));
}

/// Whether script's `expression` over `name` (bound to `value`) is true.
fn holds(name: []const u8, value: *anyopaque, expression: []const u8) !bool {
    try setGlobal(name, value);
    return try evalInt(expression) == 1;
}

/// Run `body.run()` under a TryCatch; what it threw (OWNED), or null.
fn thrownBy(body: anytype) ?*ffi.Value {
    const Body = @TypeOf(body.*);
    const Trampoline = struct {
        fn call(data: ?*anyopaque) callconv(.c) void {
            const self: *Body = @ptrCast(@alignCast(data.?));
            self.run();
        }
    };
    var thrown: ?*ffi.Value = null;
    _ = ffi.v8_RunCatching(test_isolate.?, Trampoline.call, body, &thrown);
    return thrown;
}

fn nativeContexts() usize {
    var count: usize = 0;
    ffi.v8_Isolate_GetContextCounts(test_isolate.?, &count, null);
    return count;
}

/// Collections enough for a dropped context to go: V8 frees a native context
/// once no object refers to it, which can take more than one full GC.
fn collect() void {
    for (0..4) |_| ffi.v8_Isolate_RequestGarbageCollection(test_isolate.?);
}

test "the result's objects and arrays are the new global's, not the caller's" {
    defer test_agent.close();
    const ctx = try realm();
    _ = try evalInt("Object.prototype.kty = 'oct'; Array.prototype.polluted = 1; 1");
    defer _ = evalInt("delete Object.prototype.kty; delete Array.prototype.polluted; 1") catch {};
    const parsed = try protocol.parseJsonInNewGlobal(ctx, "{\"a\":[1,2],\"b\":{}}");
    defer parsed.release();
    try std.testing.expect(try holds("fresh", parsed.value.handle.ptr,
        \\Object.getPrototypeOf(fresh) !== Object.prototype &&
        \\Object.getPrototypeOf(fresh.a) !== Array.prototype &&
        \\fresh.kty === undefined && fresh.b.kty === undefined && fresh.a.polluted === undefined &&
        \\fresh.a.length === 2 && fresh.a[1] === 2 ? 1 : 0
    ));
    // parseJsonToValue, the control: the caller's realm shows through.
    const same = try protocol.parseJsonToValue(ctx, "{}");
    defer same.release();
    try std.testing.expect(try holds("same", same.value.handle.ptr, "same.kty === 'oct' ? 1 : 0"));
}

test "a replaced JSON.parse is not what parses, and a BOM is dropped" {
    defer test_agent.close();
    const ctx = try realm();
    _ = try evalInt("globalThis.savedJSON = JSON; globalThis.JSON = { parse() { return 42; } }; 1");
    defer _ = evalInt("globalThis.JSON = savedJSON; 1") catch {};
    const parsed = try protocol.parseJsonInNewGlobal(ctx, "\xEF\xBB\xBF[\"x\"]");
    defer parsed.release();
    try std.testing.expect(try holds("bom", parsed.value.handle.ptr, "bom.length === 1 && bom[0] === 'x' ? 1 : 0"));
}

test "a SyntaxError is thrown in the caller's realm, with the new global's message" {
    defer test_agent.close();
    const ctx = try realm();
    var body: struct {
        ctx: runtime.Context,
        result: protocol.Error!protocol.Owned = undefined,
        fn run(self: *@This()) void {
            self.result = protocol.parseJsonInNewGlobal(self.ctx, "{nope");
        }
    } = .{ .ctx = ctx };
    const thrown = thrownBy(&body) orelse return error.NothingThrown;
    defer ffi.v8_Global_Dispose(thrown);
    try std.testing.expectError(error.ExceptionPending, body.result);
    try std.testing.expect(try holds("jsonError", thrown,
        \\jsonError instanceof SyntaxError &&
        \\Object.getPrototypeOf(jsonError) === SyntaxError.prototype &&
        \\typeof jsonError.message === 'string' && jsonError.message.length > 0 ? 1 : 0
    ));
}

test "the new global is collected once the result is dropped, and no handle is left" {
    defer test_agent.close();
    const ctx = try realm();
    const isolate = test_isolate.?;
    // One first, for what the first parse makes and later ones reuse.
    (try protocol.parseJsonInNewGlobal(ctx, "{}")).release();
    collect();
    const contexts_before = nativeContexts();
    // The isolate's own global handles - every Global<Context> among them -
    // not the process's live context count, which any other Browser of the
    // process moves (docs/testing/test-variant-findings-2026-11-02.tsv M2).
    const handles_before = ffi.v8_Isolate_GetGlobalHandleBytes(isolate);
    for (0..16) |_| {
        const parsed = try protocol.parseJsonInNewGlobal(ctx, "{\"kty\":\"oct\",\"k\":\"AAAA\"}");
        parsed.release();
    }
    // Held, a result keeps its global alive.
    const kept = try protocol.parseJsonInNewGlobal(ctx, "{\"kept\":true}");
    collect();
    try std.testing.expect(nativeContexts() > contexts_before);
    try std.testing.expect(try holds("kept", kept.value.handle.ptr, "kept.kept === true ? 1 : 0"));
    _ = try evalInt("delete globalThis.kept; 1");
    kept.release();
    collect();
    const contexts_after = nativeContexts();
    if (contexts_after > contexts_before) {
        std.debug.print("native contexts {d} -> {d} after 17 parses dropped\n", .{ contexts_before, contexts_after });
        return error.ContextsLeaked;
    }
    try std.testing.expect(ffi.v8_Isolate_GetGlobalHandleBytes(isolate) <= handles_before);
}

// ---------------------------------------------------------------------------
// IndexedDB's key conversion: HasOwnProperty, thisTimeValue, Array exotic
// objects, Date creation
// ---------------------------------------------------------------------------

fn handleValue(handle: *ffi.Value) runtime.JSValue {
    return .{ .handle = .{ .ptr = @ptrCast(handle) } };
}

test "hasOwnProperty: own, not inherited, and a Proxy trap's throw surfaces" {
    defer test_agent.close();
    const ctx = try realm();
    const object = try eval("({ own: 1, __proto__: { inherited: 2 } })");
    defer ffi.v8_Value_Dispose(object);
    try std.testing.expect(try protocol.hasOwnProperty(ctx, handleValue(object), "own"));
    try std.testing.expect(!try protocol.hasOwnProperty(ctx, handleValue(object), "inherited"));
    try std.testing.expect(!try protocol.hasOwnProperty(ctx, handleValue(object), "absent"));
    try std.testing.expectError(error.TypeError, protocol.hasOwnProperty(ctx, .{ .number = 1 }, "own"));

    const proxy = try eval("new Proxy({}, { getOwnPropertyDescriptor() { throw globalThis.trapError = new Error('trap'); } })");
    defer ffi.v8_Value_Dispose(proxy);
    var body: struct {
        ctx: runtime.Context,
        object: runtime.JSValue,
        result: protocol.Error!bool = undefined,
        fn run(self: *@This()) void {
            self.result = protocol.hasOwnProperty(self.ctx, self.object, "x");
        }
    } = .{ .ctx = ctx, .object = handleValue(proxy) };
    const thrown = thrownBy(&body) orelse return error.NothingThrown;
    defer ffi.v8_Global_Dispose(thrown);
    try std.testing.expectError(error.ExceptionPending, body.result);
    try std.testing.expect(try holds("hasOwnThrown", thrown, "hasOwnThrown === trapError ? 1 : 0"));
}

test "thisTimeValue: a Date's [[DateValue]], and null for anything without the slot" {
    defer test_agent.close();
    const ctx = try realm();
    const date = try eval("new Date(5)");
    defer ffi.v8_Value_Dispose(date);
    try std.testing.expectEqual(@as(?f64, 5), protocol.thisTimeValue(ctx, handleValue(date)));
    const invalid = try eval("new Date(NaN)");
    defer ffi.v8_Value_Dispose(invalid);
    try std.testing.expect(std.math.isNan(protocol.thisTimeValue(ctx, handleValue(invalid)).?));
    // An object inheriting from Date.prototype has no [[DateValue]]; nor does
    // a number.
    const fake = try eval("Object.create(Date.prototype)");
    defer ffi.v8_Value_Dispose(fake);
    try std.testing.expectEqual(@as(?f64, null), protocol.thisTimeValue(ctx, handleValue(fake)));
    try std.testing.expectEqual(@as(?f64, null), protocol.thisTimeValue(ctx, .{ .number = 5 }));
    // And reading it runs no script.
    _ = try evalInt("globalThis.savedDateMethods = [Date.prototype.valueOf, Date.prototype.getTime]; Date.prototype.valueOf = () => { throw new Error('ran'); }; Date.prototype.getTime = Date.prototype.valueOf; 1");
    defer _ = evalInt("[Date.prototype.valueOf, Date.prototype.getTime] = savedDateMethods; 1") catch {};
    try std.testing.expectEqual(@as(?f64, 5), protocol.thisTimeValue(ctx, handleValue(date)));
}

test "isArrayExoticObject: an array, a subclass instance; not a Proxy of one" {
    defer test_agent.close();
    const ctx = try realm();
    const cases = [_]struct { code: []const u8, is: bool }{
        .{ .code = "[]", .is = true },
        .{ .code = "new (class extends Array {})()", .is = true },
        .{ .code = "new Proxy([], {})", .is = false },
        .{ .code = "({ length: 0 })", .is = false },
        .{ .code = "new Uint8Array(1)", .is = false },
    };
    for (cases) |case| {
        const value = try eval(case.code);
        defer ffi.v8_Value_Dispose(value);
        try std.testing.expectEqual(case.is, protocol.isArrayExoticObject(ctx, handleValue(value)));
    }
    try std.testing.expect(!protocol.isArrayExoticObject(ctx, .{ .number = 1 }));
}

test "createDate: a Date of the realm, its time clipped" {
    defer test_agent.close();
    const ctx = try realm();
    const date = try protocol.createDate(ctx, 1000);
    defer date.release();
    try std.testing.expect(try holds("createdDate", date.value.handle.ptr, "Object.getPrototypeOf(createdDate) === Date.prototype ? 1 : 0"));
    try std.testing.expectEqual(@as(?f64, 1000), protocol.thisTimeValue(ctx, date.value));
    const clipped = try protocol.createDate(ctx, 8.64e15 + 1);
    defer clipped.release();
    try std.testing.expect(std.math.isNan(protocol.thisTimeValue(ctx, clipped.value).?));
}

test "agentHost: the host pointer the agent was made with, and null once it is destroyed" {
    defer test_agent.close();
    _ = try realm();
    test_process.start();
    const no_hooks: protocol.HostHooks = .{};
    var marker: u32 = 7;
    const agent = try protocol.createAgent(.{ .can_block = true, .from_snapshot = false, .hooks = &no_hooks, .host = &marker, .allocator = std.heap.c_allocator });
    try std.testing.expectEqual(@as(?*anyopaque, @ptrCast(&marker)), protocol.agentHost(agent));
    const without = try protocol.createAgent(.{ .can_block = true, .from_snapshot = false, .hooks = &no_hooks, .allocator = std.heap.c_allocator });
    try std.testing.expectEqual(@as(?*anyopaque, null), protocol.agentHost(without));
    protocol.destroyAgent(without);
    protocol.destroyAgent(agent);
    try std.testing.expectEqual(@as(?*anyopaque, null), protocol.agentHost(agent));
}

// ---------------------------------------------------------------------------
// The bytes of an AllowSharedBufferSource
// ---------------------------------------------------------------------------

test "getCopyOfAllowSharedBufferSourceBytes takes a SharedArrayBuffer and a view over one; the BufferSource form still refuses both" {
    defer test_agent.close();
    const ctx = try realm();
    const allocator = std.testing.allocator;
    const shared = try eval("globalThis.sharedBytes = new SharedArrayBuffer(4); new Uint8Array(sharedBytes).set([1, 2, 3, 4]); sharedBytes");
    defer ffi.v8_Value_Dispose(shared);
    const shared_view = try eval("new Uint8Array(sharedBytes, 1, 2)");
    defer ffi.v8_Value_Dispose(shared_view);
    const plain = try eval("new Uint16Array([0x0201]).buffer");
    defer ffi.v8_Value_Dispose(plain);
    const detached = try eval("(() => { const b = new ArrayBuffer(8); b.transfer(); return b; })()");
    defer ffi.v8_Value_Dispose(detached);
    const object = try eval("({ byteLength: 4 })");
    defer ffi.v8_Value_Dispose(object);

    const all = (try protocol.getCopyOfAllowSharedBufferSourceBytes(ctx, handleValue(shared), allocator)).?;
    defer allocator.free(all);
    try std.testing.expectEqualSlices(u8, &.{ 1, 2, 3, 4 }, all);
    const window = (try protocol.getCopyOfAllowSharedBufferSourceBytes(ctx, handleValue(shared_view), allocator)).?;
    defer allocator.free(window);
    try std.testing.expectEqualSlices(u8, &.{ 2, 3 }, window);
    const bytes = (try protocol.getCopyOfAllowSharedBufferSourceBytes(ctx, handleValue(plain), allocator)).?;
    defer allocator.free(bytes);
    try std.testing.expectEqualSlices(u8, &.{ 1, 2 }, bytes);
    const none = (try protocol.getCopyOfAllowSharedBufferSourceBytes(ctx, handleValue(detached), allocator)).?;
    defer allocator.free(none);
    try std.testing.expectEqual(@as(usize, 0), none.len);
    try std.testing.expectEqual(@as(?[]u8, null), try protocol.getCopyOfAllowSharedBufferSourceBytes(ctx, handleValue(object), allocator));
    try std.testing.expectEqual(@as(?[]u8, null), try protocol.getCopyOfAllowSharedBufferSourceBytes(ctx, .{ .number = 1 }, allocator));

    // The BufferSource form (not [AllowShared]) is unchanged: null for the
    // SharedArrayBuffer, a TypeError for a view over one.
    try std.testing.expectEqual(@as(?[]u8, null), try protocol.getCopyOfBufferSourceBytes(ctx, handleValue(shared), allocator));
    try std.testing.expectError(error.TypeError, protocol.getCopyOfBufferSourceBytes(ctx, handleValue(shared_view), allocator));
}

// ---------------------------------------------------------------------------
// enumerableOwnPropertyKeys: ECMAScript EnumerableOwnProperties(O, key), the
// names Web Animations' "process a keyframe-like object" reads (rendering2)
// ---------------------------------------------------------------------------

fn freeKeys(keys: [][]u8) void {
    for (keys) |key| std.testing.allocator.free(key);
    std.testing.allocator.free(keys);
}

test "enumerableOwnPropertyKeys: own enumerable String keys in property order, nothing Got" {
    defer test_agent.close();
    const ctx = try realm();
    _ = try evalInt("globalThis.keyGetterRan = 0; 1");
    const object = try eval(
        \\(() => {
        \\  const o = { b: 1, a: 2, 1: 3, [Symbol('s')]: 4, get g() { globalThis.keyGetterRan++; return 5; }, __proto__: { inherited: 6 } };
        \\  Object.defineProperty(o, 'hidden', { value: 7, enumerable: false });
        \\  o['--custom'] = 8;
        \\  return o;
        \\})()
    );
    defer ffi.v8_Value_Dispose(object);
    const keys = try protocol.enumerableOwnPropertyKeys(ctx, handleValue(object), std.testing.allocator);
    defer freeKeys(keys);
    const expected = [_][]const u8{ "1", "b", "a", "g", "--custom" };
    try std.testing.expectEqual(expected.len, keys.len);
    for (expected, keys) |want, got| try std.testing.expectEqualStrings(want, got);
    // No property was Got: the getter never ran.
    try std.testing.expectEqual(@as(i32, 0), try evalInt("globalThis.keyGetterRan"));
    try std.testing.expectError(error.TypeError, protocol.enumerableOwnPropertyKeys(ctx, .{ .number = 1 }, std.testing.allocator));
}

test "enumerableOwnPropertyKeys: a Proxy is asked ownKeys, then getOwnPropertyDescriptor for String keys only" {
    defer test_agent.close();
    const ctx = try realm();
    const proxy = try eval(
        \\(() => {
        \\  globalThis.trapLog = [];
        \\  const sym = Symbol('skip');
        \\  return new Proxy({ k: 1, j: 2 }, {
        \\    ownKeys(t) { trapLog.push('ownKeys'); return ['k', sym, 'j']; },
        \\    getOwnPropertyDescriptor(t, key) { trapLog.push(String(key)); return key === 'j' ? { value: 2, enumerable: false, configurable: true } : Reflect.getOwnPropertyDescriptor(t, key); },
        \\    get() { trapLog.push('get'); return 0; },
        \\  });
        \\})()
    );
    defer ffi.v8_Value_Dispose(proxy);
    const keys = try protocol.enumerableOwnPropertyKeys(ctx, handleValue(proxy), std.testing.allocator);
    defer freeKeys(keys);
    try std.testing.expectEqual(@as(usize, 1), keys.len);
    try std.testing.expectEqualStrings("k", keys[0]);
    try std.testing.expectEqual(@as(i32, 1), try evalInt("trapLog.join() === 'ownKeys,k,j' ? 1 : 0"));

    const throwing = try eval("new Proxy({}, { ownKeys() { throw globalThis.ownKeysError = new Error('trap'); } })");
    defer ffi.v8_Value_Dispose(throwing);
    var body: struct {
        ctx: runtime.Context,
        object: runtime.JSValue,
        result: protocol.Error![][]u8 = undefined,
        fn run(self: *@This()) void {
            self.result = protocol.enumerableOwnPropertyKeys(self.ctx, self.object, std.testing.allocator);
        }
    } = .{ .ctx = ctx, .object = handleValue(throwing) };
    const thrown = thrownBy(&body) orelse return error.NothingThrown;
    defer ffi.v8_Global_Dispose(thrown);
    try std.testing.expectError(error.ExceptionPending, body.result);
    try std.testing.expect(try holds("ownKeysThrown", thrown, "ownKeysThrown === ownKeysError ? 1 : 0"));
}
