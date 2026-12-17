//! engine.objectKind and engine.collectionEntries as V8 implements them
//! (lane rv1, GitHub #536): WebDriver BiDi "serialize as a remote value"
//! step 6 picks its production by an object's internal slots, in order, and
//! reads a Map's and a Set's contents as CreateMapIterator and
//! CreateSetIterator do - without running script. Values are made by script,
//! as the binding hands them over.

const std = @import("std");
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const protocol = @import("engine");

var test_isolate: ?*ffi.Isolate = null;
var test_context: ?*ffi.Context = null;
var test_data: ?*runtime.ContextData = null;

/// The test's own agent, ended with the test (test_process.TestAgent).
var test_agent: test_process.TestAgent = .{ .reset = reset };

fn reset() void {
    test_isolate = null;
    test_context = null;
    test_data = null;
}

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

fn handleValue(handle: *ffi.Value) runtime.JSValue {
    return .{ .handle = .{ .ptr = @ptrCast(handle) } };
}

test "objectKind: each kind BiDi's step 6 names, in its order, and other for the rest" {
    defer test_agent.close();
    const ctx = try realm();
    const Kind = protocol.ObjectKind;
    const cases = [_]struct { code: []const u8, kind: Kind }{
        .{ .code = "[]", .kind = .array },
        .{ .code = "new (class extends Array {})()", .kind = .array },
        // IsArray looks through a Proxy, however deep.
        .{ .code = "new Proxy([], {})", .kind = .array },
        .{ .code = "new Proxy(new Proxy([1], {}), {})", .kind = .array },
        // A revoked one is a proxy (IsArray would throw: w3c/webdriver-bidi#1238).
        .{ .code = "(() => { const r = Proxy.revocable([], {}); r.revoke(); return r.proxy; })()", .kind = .proxy },
        .{ .code = "/x/g", .kind = .reg_exp },
        .{ .code = "new Date(0)", .kind = .date },
        .{ .code = "new Date(NaN)", .kind = .date },
        .{ .code = "new Map()", .kind = .map },
        .{ .code = "new Set()", .kind = .set },
        .{ .code = "new WeakMap()", .kind = .weak_map },
        .{ .code = "new WeakSet()", .kind = .weak_set },
        .{ .code = "(function* () {})()", .kind = .generator },
        .{ .code = "(async function* () {})()", .kind = .generator },
        .{ .code = "new Error('e')", .kind = .@"error" },
        .{ .code = "new (class extends TypeError {})()", .kind = .@"error" },
        .{ .code = "new Proxy({}, {})", .kind = .proxy },
        .{ .code = "new Proxy(new Date(0), {})", .kind = .proxy },
        .{ .code = "Promise.resolve(1)", .kind = .promise },
        .{ .code = "new Uint8Array(1)", .kind = .typed_array },
        .{ .code = "new ArrayBuffer(1)", .kind = .array_buffer },
        // None of the slots.
        .{ .code = "({})", .kind = .other },
        .{ .code = "(() => {})", .kind = .other },
        .{ .code = "(function* () {})", .kind = .other },
        .{ .code = "new DataView(new ArrayBuffer(1))", .kind = .other },
        .{ .code = "Object.create(Date.prototype)", .kind = .other },
        .{ .code = "Object.create(Map.prototype)", .kind = .other },
        .{ .code = "({ then() {} })", .kind = .other },
        .{ .code = "Symbol('s')", .kind = .other },
        .{ .code = "'text'", .kind = .other },
    };
    for (cases) |case| {
        const value = try eval(case.code);
        defer ffi.v8_Value_Dispose(value);
        const got = protocol.objectKind(ctx, handleValue(value));
        if (got != case.kind) std.debug.print("{s}: expected {s}, got {s}\n", .{ case.code, @tagName(case.kind), @tagName(got) });
        try std.testing.expectEqual(case.kind, got);
    }
    try std.testing.expectEqual(Kind.other, protocol.objectKind(ctx, .{ .number = 1 }));
    try std.testing.expectEqual(Kind.other, protocol.objectKind(ctx, .undefined));
    // It runs no script: a proxy's traps are never called.
    const trapped = try eval("globalThis.trapsRan = 0; new Proxy([], new Proxy({}, { get() { trapsRan++; return undefined; } }))");
    defer ffi.v8_Value_Dispose(trapped);
    try std.testing.expectEqual(Kind.array, protocol.objectKind(ctx, handleValue(trapped)));
    try std.testing.expectEqual(@as(i32, 0), try evalInt("trapsRan"));
}

test "collectionEntries: a Map's keys and values, a Set's values, in order, with no script run" {
    defer test_agent.close();
    const ctx = try realm();
    // The page's iterator methods, replaced, are not run.
    _ = try evalInt("globalThis.ran = 0; Object.getPrototypeOf(new Map().entries()).next = Object.getPrototypeOf(new Set().values()).next = function () { ran++; return { done: true }; }; Map.prototype[Symbol.iterator] = Map.prototype.entries = Set.prototype[Symbol.iterator] = Set.prototype.values = function () { ran++; return [][Symbol.iterator](); }; 1");

    const map = try eval("(() => { const m = new Map([['a', 1], [2, 'b'], ['gone', 0]]); m.delete('gone'); return m; })()");
    defer ffi.v8_Value_Dispose(map);
    const map_entries = try protocol.collectionEntries(ctx, handleValue(map));
    defer map_entries.release();
    try std.testing.expect(try holds("mapEntries", map_entries.value.handle.ptr, "Array.isArray(mapEntries) && mapEntries.length === 4 && mapEntries[0] === 'a' && mapEntries[1] === 1 && mapEntries[2] === 2 && mapEntries[3] === 'b' ? 1 : 0"));

    const set = try eval("new Set([3, 'x', 3])");
    defer ffi.v8_Value_Dispose(set);
    const set_values = try protocol.collectionEntries(ctx, handleValue(set));
    defer set_values.release();
    try std.testing.expect(try holds("setValues", set_values.value.handle.ptr, "Array.isArray(setValues) && setValues.length === 2 && setValues[0] === 3 && setValues[1] === 'x' ? 1 : 0"));
    try std.testing.expectEqual(@as(i32, 0), try evalInt("ran"));

    // Anything else is a TypeError, a WeakMap and a Map-like object included.
    for ([_][]const u8{ "new WeakMap()", "({ size: 0 })", "[]" }) |code| {
        const value = try eval(code);
        defer ffi.v8_Value_Dispose(value);
        try std.testing.expectError(error.TypeError, protocol.collectionEntries(ctx, handleValue(value)));
    }
    try std.testing.expectError(error.TypeError, protocol.collectionEntries(ctx, .{ .number = 1 }));
}
