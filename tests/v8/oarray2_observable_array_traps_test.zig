//! An observable array exotic object has every proxy trap WebIDL 3.10 gives
//! it, and each one does what its steps say (lane oarray2; queue 67).
//!
//! The V8 adapter's handler had six traps: get, set, ownKeys,
//! getOwnPropertyDescriptor, deleteProperty and a getPrototypeOf WebIDL does
//! not define, on a handler whose prototype was Object.prototype where step 2
//! of "create an observable array exotic object" makes it null. With no `has`
//! trap `i in arr` asked the empty target, so Array.prototype.map, filter,
//! forEach, indexOf, includes, reverse, sort and splice skipped every element
//! or ended in a TypeError; with no defineProperty trap Object.defineProperty
//! wrote on the target; with no preventExtensions trap the target became
//! non-extensible and broke the Proxy invariants after it. The traps that
//! were there answered a fake descriptor for every key ("length" reported
//! configurable: Object.keys threw), read "01" and "1_0" as indices, set the
//! length only from a Number (no RangeError), and passed the target, not the
//! Receiver, to the target's [[Get]] and [[Set]].
//!
//! These pin the generic ObservableArray<any> path; the
//! ObservableArray<CSSStyleSheet> path (adoptedStyleSheets: conversion, the
//! owner's set steps) is tests/html/oarray2_adopted_sheets_traps_test.zig's.
//! Every expectation is a WebIDL 3.10 step (specs/whatwg/webidl.md); where
//! the browsers differ the comment says which.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const protocol = @import("engine");
const interfaces = @import("interfaces");
const v8 = @import("v8");
const ffi = v8.ffi;

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const Reports = struct {
    count: usize = 0,

    fn report(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
        std.debug.print("reported: {s}\n", .{info.message});
    }

    fn reporter(self: *Reports) protocol.Reporter {
        return .{ .report = report, .host = self };
    }
};

const no_hooks: protocol.HostHooks = .{};

/// `source` evaluated in `realm` answers `expected` (and throws nothing past
/// its own try/catch).
fn expectEval(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
    var reports: Reports = .{};
    const answer = try protocol.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, reports.reporter());
    defer testing.allocator.free(answer);
    if (reports.count != 0) {
        std.debug.print("script threw: {s}\n", .{source});
        return error.ScriptThrew;
    }
    if (!std.mem.eql(u8, expected, answer)) std.debug.print("script: {s}\n", .{source});
    try testing.expectEqualStrings(expected, answer);
}

/// Put the array where script sees it, as `globalThis[name]`.
fn expose(realm: runtime.Context, name: []const u8, value: runtime.JSValue) !void {
    const isolate = ffi.v8_Isolate_GetCurrent() orelse return error.NoIsolate;
    const context = realm.getEngineContextAs(ffi.Context) orelse return error.NoContext;
    const global = ffi.v8_Context_Global(context) orelse return error.NoGlobal;
    defer ffi.v8_Object_Dispose(global);
    const key = ffi.v8_String_NewFromUtf8(isolate, name.ptr, @intCast(name.len)) orelse return error.StringFailed;
    defer ffi.v8_String_Dispose(key);
    if (!ffi.v8_Object_Set(global, context, @ptrCast(key), @ptrCast(@alignCast(value.handle.ptr)))) return error.SetFailed;
}

/// An agent with a window realm and a fresh ObservableArray<any> as `arr`
/// (and a second, `other`); `body` runs with them, then the realm and agent
/// end. `arr` starts empty for every test.
fn withArray(comptime body: fn (realm: runtime.Context) anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,

        fn thread(self: *@This()) void {
            self.steps() catch |err| {
                self.failure = err;
            };
        }

        fn steps(_: *@This()) !void {
            var scope = runtime.BrowserScope.init(std.heap.c_allocator);
            defer scope.deinit();
            const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
            defer protocol.destroyAgent(agent);
            const realm = try protocol.createWindowRealm(&.{
                .agent_cluster_cross_origin_isolated = true,
                .agent = agent,
                .allocator = std.heap.c_allocator,
                .from_snapshot = false,
                .timer = null,
                .origin = "https://arrays.test",
                .browser_scope = &scope,
                .create_global_object = WindowHost.createGlobalObject,
            });
            defer protocol.destroyWindowRealm(realm, .global_detached);
            {
                const context = realm.getEngineContextAs(ffi.Context) orelse return error.NoContext;
                ffi.v8_Context_Enter(context);
                defer ffi.v8_Context_Exit(context);
                // ENGINE-OWNED: never released here.
                try expose(realm, "arr", try protocol.createObservableArray(realm, .{}));
                try expose(realm, "other", try protocol.createObservableArray(realm, .{}));
            }
            try body(realm);
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{ .stack_size = 16 * 1024 * 1024 }, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

fn begin() void {
    test_process.start();
    interfaces.process_hooks.startHooksForTest();
}

test "has (WebIDL 3.10.5): an index below the length, \"length\", and the target's [[HasProperty]] for the rest" {
    begin();
    try withArray(struct {
        fn body(realm: runtime.Context) !void {
            try expectEval(realm, "{ arr.push('a', 'b', 'c'); [0 in arr, 2 in arr, 3 in arr, 'length' in arr, 'push' in arr, 'nope' in arr].join() }", "true,true,false,true,true,false");
            // 3.9.7: an array index is a canonical numeric string under 2^32 - 1.
            try expectEval(realm, "{ ['01' in arr, '+1' in arr, '1_0' in arr, '1.0' in arr, '-0' in arr, Reflect.has(arr, '4294967295')].join() }", "false,false,false,false,false,false");
            try expectEval(realm, "{ [Symbol.iterator in arr, Reflect.has(arr, Symbol('x'))].join() }", "true,false");
        }
    }.body);
}

test "Array.prototype methods that read HasProperty see every element" {
    begin();
    try withArray(struct {
        fn body(realm: runtime.Context) !void {
            try expectEval(realm, "{ arr.push(3, 1, 2); let sum = 0; arr.forEach((x) => { sum += x; }); [arr.map((x) => x * 2).join(), arr.filter((x) => x > 1).join(), sum, arr.indexOf(2), arr.lastIndexOf(3), arr.includes(1), arr.some((x) => x === 2), arr.every((x) => x > 0), arr.reduce((a, x) => a + x, 0), arr.findIndex((x) => x === 1)].join('|') }", "6,2,4|3,2|6|2|0|true|true|true|6|1");
            try expectEval(realm, "{ [arr.sort().join(), arr.join(), arr.reverse().join(), arr.join()].join('|') }", "1,2,3|1,2,3|3,2,1|3,2,1");
            try expectEval(realm, "{ [arr.splice(1, 1).join(), arr.join(), arr.length].join('|') }", "2|3,1|2");
            try expectEval(realm, "{ arr.unshift(0); arr.splice(1, 0, 'x'); [arr.join(), arr.shift(), arr.join(), arr.copyWithin(0, 1).join(), arr.fill(7, 1).join()].join('|') }", "0,x,3,1|0|x,3,1|3,1,1|3,7,7");
            try expectEval(realm, "{ [Array.isArray(arr), [...arr].join(), Array.from(arr).join(), [].concat(arr).length, JSON.stringify(arr), arr.slice(1).join(), arr.at(-1)].join('|') }", "true|3,7,7|3,7,7|3|[3,7,7]|7,7|7");
        }
    }.body);
}

test "defineProperty (WebIDL 3.10.1): an index or \"length\" as data properties of their fixed shape, the target for the rest" {
    begin();
    try withArray(struct {
        fn body(realm: runtime.Context) !void {
            // An index: a [[Value]] sets the indexed value; at the length it
            // appends, past it refuses; no [[Value]] changes nothing.
            try expectEval(realm, "{ arr.push('a'); Object.defineProperty(arr, 0, { value: 'b' }); [Reflect.defineProperty(arr, 1, { value: 'c' }), Reflect.defineProperty(arr, 3, { value: 'd' }), Reflect.defineProperty(arr, 0, {}), arr.join(), arr.length].join('|') }", "true|false|true|b,c|2");
            // An accessor, or configurable / enumerable / writable false: false.
            try expectEval(realm, "{ [Reflect.defineProperty(arr, 0, { get() { return 1; } }), Reflect.defineProperty(arr, 0, { value: 'z', configurable: false }), Reflect.defineProperty(arr, 0, { value: 'z', enumerable: false }), Reflect.defineProperty(arr, 0, { value: 'z', writable: false }), Reflect.defineProperty(arr, 0, { value: 'z', configurable: true, enumerable: true, writable: true }), arr.join()].join('|') }", "false|false|false|false|true|z,c");
            // "length": accessor, configurable / enumerable true, writable false: false;
            // a [[Value]] sets the length (shorter only), none changes nothing.
            try expectEval(realm, "{ [Reflect.defineProperty(arr, 'length', { get() { return 1; } }), Reflect.defineProperty(arr, 'length', { configurable: true }), Reflect.defineProperty(arr, 'length', { enumerable: true }), Reflect.defineProperty(arr, 'length', { writable: false }), Reflect.defineProperty(arr, 'length', {}), Reflect.defineProperty(arr, 'length', { value: 5 }), Reflect.defineProperty(arr, 'length', { value: 1, writable: true }), arr.join()].join('|') }", "false|false|false|false|true|false|true|z");
            try expectEval(realm, "{ try { Object.defineProperty(arr, 'length', { value: 1.5 }); 'no throw' } catch (e) { e.constructor.name } }", "RangeError");
            // Any other key is the target's own [[DefineOwnProperty]], whatever its shape.
            // Step 2 reads the descriptor object's own fields - the caller's
            // descriptor, which keeps its "!" true - so a "get" a page puts on
            // Object.prototype between the caller's conversion and the trap's
            // changes nothing ([ruling oarray2-3]: Firefox and Safari; Chrome
            // re-reads with [[HasProperty]] and throws a TypeError).
            try expectEval(realm, "{ const numeric = Object.create(null); numeric.value = 1; numeric.writable = true; numeric.configurable = true; const descriptor = new Proxy(Object.create(null), { has(t, k) { if (k === 'set') { Object.defineProperty(Object.prototype, 'get', numeric); Object.defineProperty(Object.prototype, 'set', numeric); } return false; } }); let r; try { r = Reflect.defineProperty(arr, 'reentrant', descriptor); } catch (e) { r = e.constructor.name; } finally { delete Object.prototype.get; delete Object.prototype.set; } const d = Object.getOwnPropertyDescriptor(arr, 'reentrant'); [r, d !== undefined, d.writable, d.configurable].join() }", "true,true,false,false");
            try expectEval(realm, "{ Object.defineProperty(arr, 'hidden', { value: 1 }); const d = Object.getOwnPropertyDescriptor(arr, 'hidden'); [d.value, d.writable, d.enumerable, d.configurable, Object.getOwnPropertyNames(arr).join()].join('|') }", "1|false|false|false|0,length,reentrant,hidden");
        }
    }.body);
}

test "deleteProperty (WebIDL 3.10.2): only the last index, never \"length\", the target for the rest" {
    begin();
    try withArray(struct {
        fn body(realm: runtime.Context) !void {
            try expectEval(realm, "{ arr.push('a', 'b', 'c'); [Reflect.deleteProperty(arr, 0), Reflect.deleteProperty(arr, 2), Reflect.deleteProperty(arr, 'length'), Reflect.deleteProperty(arr, 5), arr.join()].join('|') }", "false|true|false|false|a,b");
            try expectEval(realm, "'use strict'; { try { delete arr[0]; 'no throw' } catch (e) { e.constructor.name } }", "TypeError");
            try expectEval(realm, "{ arr.expando = 1; [delete arr.expando, 'expando' in arr, Reflect.deleteProperty(arr, '01')].join() }", "true,false,true");
        }
    }.body);
}

test "get (WebIDL 3.10.3): the backing list for an index, its size for \"length\", the target's [[Get]] with the Receiver for the rest" {
    begin();
    try withArray(struct {
        fn body(realm: runtime.Context) !void {
            try expectEval(realm, "{ arr.push('a', 'b'); [arr[0], arr[1], String(arr[2]), arr.length, String(arr['01']), String(arr['1_0'])].join() }", "a,b,undefined,2,undefined,undefined");
            // Step 5's Receiver: an Array.prototype getter sees the array (or
            // the object reading through it), never the proxy's target. Spec,
            // Firefox (ForwardingProxyHandler::get) and Safari; Chrome passes
            // the target (ruling R1).
            try expectEval(realm, "{ Object.defineProperty(Array.prototype, 'self', { get() { 'use strict'; return this; }, configurable: true }); const child = Object.create(arr); const r = [arr.self === arr, child.self === child, Reflect.get(arr, 'self', other) === other, Reflect.get(arr, 'self', 5) === 5].join(); delete Array.prototype.self; r }", "true,true,true,true");
        }
    }.body);
}

test "getOwnPropertyDescriptor (WebIDL 3.10.4): \"length\" non-configurable, indices configurable, nothing made up for the rest" {
    begin();
    try withArray(struct {
        fn body(realm: runtime.Context) !void {
            try expectEval(realm, "{ arr.push('a'); const l = Object.getOwnPropertyDescriptor(arr, 'length'); const i = Object.getOwnPropertyDescriptor(arr, 0); [l.value, l.writable, l.enumerable, l.configurable, i.value, i.writable, i.enumerable, i.configurable].join() }", "1,true,false,false,a,true,true,true");
            try expectEval(realm, "{ [String(Object.getOwnPropertyDescriptor(arr, 1)), String(Object.getOwnPropertyDescriptor(arr, 'push')), String(Object.getOwnPropertyDescriptor(arr, Symbol.iterator)), arr.hasOwnProperty('push'), arr.hasOwnProperty(0), Object.keys(arr).join(), Object.entries(arr).join()].join('|') }", "undefined|undefined|undefined|false|true|0|0,a");
            // FromPropertyDescriptor defines its fields (CreateDataProperty): an
            // Object.prototype setter a page adds sees none of them.
            try expectEval(realm, "{ let hits = 0; for (const k of ['value', 'writable', 'enumerable', 'configurable']) Object.defineProperty(Object.prototype, k, Object.assign(Object.create(null), { set(v) { hits++; }, configurable: true })); Object.getOwnPropertyDescriptor(arr, 0); Object.getOwnPropertyDescriptor(arr, 'length'); for (const k of ['value', 'writable', 'enumerable', 'configurable']) delete Object.prototype[k]; String(hits) }", "0");
        }
    }.body);
}

test "ownKeys (WebIDL 3.10.6): the indices, then the target's own keys, every kind" {
    begin();
    try withArray(struct {
        fn body(realm: runtime.Context) !void {
            try expectEval(realm, "{ arr.push(1, 2); arr.zzz = 1; Object.defineProperty(arr, 'hidden', { value: 1 }); arr['4294967295'] = 3; arr['01'] = 4; const s = Symbol('s'); arr[s] = 5; [Reflect.ownKeys(arr).map(String).join(), Object.getOwnPropertyNames(arr).join(), Object.getOwnPropertySymbols(arr).length, arr.length].join('|') }", "0,1,length,zzz,hidden,4294967295,01,Symbol(s)|0,1,length,zzz,hidden,4294967295,01|1|2");
        }
    }.body);
}

test "preventExtensions (WebIDL 3.10.7) answers false: the array stays extensible and its invariants hold" {
    begin();
    try withArray(struct {
        fn body(realm: runtime.Context) !void {
            try expectEval(realm, "{ const t = []; for (const f of [() => Object.preventExtensions(arr), () => Object.seal(arr), () => Object.freeze(arr)]) { try { f(); t.push('no throw'); } catch (e) { t.push(e.constructor.name); } } [t.join(), Reflect.preventExtensions(arr), Object.isExtensible(arr)].join('|') }", "TypeError,TypeError,TypeError|false|true");
            try expectEval(realm, "{ arr.push('a'); [Object.getOwnPropertyDescriptor(arr, 0).value, Object.isFrozen(arr), Object.keys(arr).join()].join() }", "a,false,0");
        }
    }.body);
}

test "set (WebIDL 3.10.8): set the length (ToUint32, ToNumber, RangeError), set the indexed value, the target's [[Set]] with the Receiver" {
    begin();
    try withArray(struct {
        fn body(realm: runtime.Context) !void {
            // Set the length: ToUint32 then ToNumber (valueOf runs twice), a
            // RangeError when they differ, false (a TypeError in strict code)
            // for a length past the size. The three browsers agree.
            try expectEval(realm, "{ arr.push('a', 'b', 'c'); arr.length = '2'; let calls = 0; arr.length = { valueOf() { calls++; return 1; } }; [arr.join(), calls].join('|') }", "a|2");
            try expectEval(realm, "{ const r = []; for (const v of [1.5, -1, 'x', 2 ** 32]) { try { arr.length = v; r.push('no throw'); } catch (e) { r.push(e.constructor.name); } } r.join() }", "RangeError,RangeError,RangeError,RangeError");
            try expectEval(realm, "'use strict'; { const r = [Reflect.set(arr, 'length', 3)]; try { arr.length = 3; r.push('no throw'); } catch (e) { r.push(e.constructor.name); } r.push(arr.length); r.join() }", "false,TypeError,1");
            // Set the indexed value: at the length appends, past it refuses.
            try expectEval(realm, "{ [Reflect.set(arr, 1, 'b'), Reflect.set(arr, 3, 'd'), Reflect.set(arr, '01', 'x'), arr.join(), arr.length, arr['01']].join('|') }", "true|false|true|a,b|2|x");
            // Step 4's Receiver: an Array.prototype setter's `this` is the array,
            // and an object reading through it gets its own property (spec,
            // Firefox, Safari; Chrome passes the target: ruling R1).
            try expectEval(realm, "{ let seen = null; Object.defineProperty(Array.prototype, 'sink', { set(v) { seen = this; }, configurable: true }); arr.sink = 1; const child = Object.create(arr); child.own = 2; const r = [seen === arr, child.hasOwnProperty('own'), arr.hasOwnProperty('own'), Reflect.set(arr, 'prim', 1, 5)].join(); delete Array.prototype.sink; r }", "true,true,false,false");
        }
    }.body);
}

test "the handler is a null-prototype object with WebIDL's eight traps: nothing on Object.prototype is asked, nothing leaks" {
    begin();
    try withArray(struct {
        fn body(realm: runtime.Context) !void {
            // WebIDL 3.10 step 2: OrdinaryObjectCreate(null). A trap the handler
            // does not have is undefined, never Object.prototype's (Blink:
            // ObservableArrayBase::GetProxyHandlerObject sets the prototype to
            // null).
            try expectEval(realm, "{ let leaked = 0; const names = ['getPrototypeOf', 'setPrototypeOf', 'isExtensible', 'apply', 'construct']; for (const k of names) Object.defineProperty(Object.prototype, k, { get() { leaked++; return undefined; }, configurable: true }); Object.getPrototypeOf(arr); Object.setPrototypeOf(arr, Array.prototype); Object.isExtensible(arr); for (const k of names) delete Object.prototype[k]; String(leaked) }", "0");
            // No getPrototypeOf trap: the target, an Array of the realm, answers -
            // whatever a page did to globalThis.Array.
            try expectEval(realm, "{ const proto = Array.prototype; const saved = globalThis.Array; globalThis.Array = undefined; let r; try { r = Object.getPrototypeOf(arr) === proto; } finally { globalThis.Array = saved; } String(r) }", "true");
        }
    }.body);
}

test "the defineProperty trap's descriptor has one layout on both sides of the seam" {
    // v8_wrapper.cpp ObservableArrayDescriptor and ffi.ObservableArrayDescriptor.
    try testing.expectEqual(@sizeOf(ffi.ObservableArrayDescriptor), ffi.v8_ObservableArrayDescriptor_Size());
}
