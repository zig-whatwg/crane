//! The binding converts a `sequence<T>` argument itself, in argument order,
//! and frees what it converted (GitHub #505, lane seq1, [ruling seq1-1]).
//!
//! A sequence argument reaches the impl as the slice of its converted
//! elements, `[]const T`. The V8 binding reads a slice parameter as a
//! variadic `T...` unless codegen says otherwise: `sequence_arguments` names
//! the slice parameters that are sequences, bit i for argument i, as Blink,
//! Gecko and WebKit take it from the IDL. The binding then runs WebIDL
//! 3.2.21 on that one argument - an Array index by index, any other iterable
//! through its iterator - before it converts the next argument (3.7.x
//! overload resolution step 16: in order), brand-checks each element by
//! `interface_arguments`, keeps each element's wrapper until the call
//! returns (the call roots), and frees the slice after the call and on every
//! error path.
//!
//! The probe is a static operation of a test interface, `order(sequence<
//! EventTarget> items, DOMString label)`, bound by the real binding; the
//! agent allocates with std.testing.allocator, so a slice left behind fails
//! the test as a leak.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const protocol = @import("engine");

/// The test's own agent, ended with the test (test_process.TestAgent);
/// `reset` clears what the file caches of it.
var test_agent: test_process.TestAgent = .{ .reset = reset };
var test_isolate: ?*ffi.Isolate = null;
var test_context: ?*ffi.Context = null;

fn reset() void {
    test_isolate = null;
    test_context = null;
}

/// `collect()`: the collection TestUtils.gc() asks for, from script.
fn collectSteps(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    ffi.v8_Isolate_RequestGarbageCollection(test_isolate.?);
    return runtime.JSValue.jsUndefined;
}
const collect_builtin: protocol.BuiltinFunction = .{ .steps = collectSteps, .data = null };

/// What the probe's operations saw, for the test to read.
var seen: struct { calls: usize = 0, items: usize = 0 } = .{};

/// `Seq1SequenceProbe.order(items, label)` and `.first(items, label)`:
/// sequence<EventTarget> then DOMString.
const Probe = struct {
    pub const Meta = struct {
        pub const name = "Seq1SequenceProbe";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{};
        pub const exposed_in_all_contexts = true;
        pub const properties = .{};
        pub const methods = .{};
        pub const static_methods = .{ .{ "order", "call_static_order", 2 }, .{ "first", "call_static_first", 2 }, .{ "objects", "call_static_objects", 2 } };
        pub const own_methods = .{ "order", "first", "objects" };
        pub const inherited_methods = .{};
        pub const eager_properties = .{};
        pub const lazy_properties = .{};
        pub const has_constructor = false;
    };

    pub const State = runtime.FlattenedState(Meta.BaseType, Meta.MixinTypes, struct {});

    /// Codegen's tables for `sequence<EventTarget> items, DOMString label`,
    /// and for `objects`' `sequence<object> items, DOMString label`.
    pub const sequence_arguments = .{
        .{ "call_static_order", 0b1 },
        .{ "call_static_first", 0b1 },
        .{ "call_static_objects", 0b1 },
    };
    pub const object_arguments = .{
        .{ "call_static_objects", 0b1 },
    };
    pub const interface_arguments = .{
        .{ "call_static_order", 0, "EventTarget" },
        .{ "call_static_first", 0, "EventTarget" },
    };

    pub fn call_static_order(instance: *runtime.Instance, items: []const *runtime.Instance, label: runtime.DOMString) anyerror!void {
        _ = instance;
        _ = label;
        seen.calls += 1;
        seen.items = items.len;
    }

    /// `objects(sequence<object> items, DOMString label)`: elements that keep
    /// handles of their own, as postMessage's transfer list's do.
    pub fn call_static_objects(instance: *runtime.Instance, items: []const runtime.JSValue, label: runtime.DOMString) anyerror!void {
        _ = instance;
        _ = label;
        seen.calls += 1;
        seen.items = items.len;
    }

    /// The first element, as the operation got it.
    pub fn call_static_first(instance: *runtime.Instance, items: []const *runtime.Instance, label: runtime.DOMString) anyerror!*runtime.Instance {
        _ = instance;
        _ = label;
        if (items.len == 0) return error.TypeError;
        return items[0];
    }
};

/// The test's isolate and realm, every interface installed and the probe on
/// the global, its agent allocating with std.testing.allocator - what the
/// binding converts arguments with. The realm makes its objects with the
/// allocator of the agent's own Browser scope, as a Browser's realm does
/// (an EventTarget made otherwise is refused at its init).
fn open() !void {
    seen = .{};
    const isolate = try test_agent.open(.{ .allocator = testing.allocator, .realm_allocator = std.heap.page_allocator });
    if (test_context != null) return;
    const context = test_agent.context.?;
    const realm = try v8.context_manager.getOrCreate(context, std.heap.page_allocator);
    v8.interface_bindings.registerAllInterfaces(isolate, context);
    v8.V8Interface(Probe).registerGlobal(isolate, context, Probe.Meta.name);
    test_isolate = isolate;
    test_context = context;
    try protocol.defineBuiltinFunction(realm, "collect", 0, &collect_builtin);
    const ready = try evalString(
        \\globalThis.makeTarget = () => { const t = new EventTarget(); t.mark = 'kept'; return t; };
        \\return 'ready';
    );
    testing.allocator.free(ready);
}

/// `code`'s completion value as a string (an exception's message, prefixed
/// "threw: ").
fn evalString(code: []const u8) ![]u8 {
    const isolate = test_isolate orelse test_agent.isolate.?;
    const context = test_context orelse test_agent.context.?;
    const wrapped = try std.fmt.allocPrint(testing.allocator, "(() => {{ try {{ return String((() => {{ {s} }})()); }} catch (e) {{ return 'threw: ' + e.message; }} }})()", .{code});
    defer testing.allocator.free(wrapped);
    const text = ffi.v8_String_NewFromUtf8(isolate, wrapped.ptr, @intCast(wrapped.len)) orelse return error.StringFailed;
    defer ffi.v8_String_Dispose(text);
    const script = ffi.v8_Script_Compile(context, text) orelse return error.CompileFailed;
    defer ffi.v8_Script_Dispose(script);
    const value = ffi.v8_Script_Run(context, script) orelse return error.RunFailed;
    defer ffi.v8_Value_Dispose(value);
    const string = ffi.v8_Value_ToString(value, context) orelse return error.StringFailed;
    defer ffi.v8_String_Dispose(string);
    const length = ffi.v8_String_Utf8Length(string);
    const buffer = try testing.allocator.alloc(u8, @intCast(length));
    _ = ffi.v8_String_WriteUtf8(string, buffer.ptr, length);
    return buffer;
}

fn expectEval(code: []const u8, expected: []const u8) !void {
    const got = try evalString(code);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

test "a sequence argument converts as one argument, before the next one" {
    defer test_agent.close();
    try open();
    try expectEval(
        \\const log = [];
        \\function* items() { log.push('first item'); yield new EventTarget(); log.push('second item'); yield new EventTarget(); log.push('done'); }
        \\Seq1SequenceProbe.order(items(), { toString() { log.push('label'); return 'x'; } });
        \\return log.join(', ');
    , "first item, second item, done, label");
    try testing.expectEqual(@as(usize, 1), seen.calls);
    try testing.expectEqual(@as(usize, 2), seen.items);
    // An Array, index by index.
    try expectEval("Seq1SequenceProbe.order([new EventTarget(), new EventTarget(), new EventTarget()], 'x'); return 'ok';", "ok");
    try testing.expectEqual(@as(usize, 3), seen.items);
}

test "a throwing iterator ends the call before the next argument converts, and frees what it converted" {
    defer test_agent.close();
    try open();
    try expectEval(
        \\const log = [];
        \\const items = { [Symbol.iterator]() { let n = 0; return { next() { if (n++ === 1) throw new Error('boom'); return { value: new EventTarget(), done: false }; } }; } };
        \\try { Seq1SequenceProbe.order(items, { toString() { log.push('label'); return 'x'; } }); } catch (e) { log.push(e.message); }
        \\return log.join(', ');
    , "boom");
    try testing.expectEqual(@as(usize, 0), seen.calls);
}

test "an element that is not the interface is a TypeError before the next argument converts" {
    defer test_agent.close();
    try open();
    try expectEval(
        \\const log = [];
        \\try { Seq1SequenceProbe.order([new EventTarget(), {}], { toString() { log.push('label'); return 'x'; } }); } catch (e) { log.push(e.constructor.name); }
        \\return log.join(', ');
    , "TypeError");
    try testing.expectEqual(@as(usize, 0), seen.calls);
}

test "an element a later argument drops is still the object it was when the operation runs" {
    defer test_agent.close();
    try open();
    try expectEval(
        \\const items = [makeTarget()];
        \\const got = Seq1SequenceProbe.first(items, { toString() { items.length = 0; collect(); return 'x'; } });
        \\return got.mark;
    , "kept");
}

// 256 calls that each left their slice or a root would leak a handle or a
// slice apiece: the testing allocator names a slice, the handle bytes a root.
test "the converted sequence goes after the call, a thrown conversion's too" {
    defer test_agent.close();
    try open();
    const isolate = test_isolate.?;
    const rounds =
        \\for (let i = 0; i < 256; i++) {
        \\  Seq1SequenceProbe.order([new EventTarget(), new EventTarget()], 'x');
        \\  try { Seq1SequenceProbe.order([new EventTarget(), 1], 'x'); } catch (e) {}
        \\  try { Seq1SequenceProbe.order([new EventTarget()], { toString() { throw new Error('label'); } }); } catch (e) {}
        \\}
        \\return 'done';
    ;
    try expectEval(rounds, "done");
    ffi.v8_Isolate_RequestGarbageCollection(isolate);
    const before: i64 = @intCast(ffi.v8_Isolate_GetGlobalHandleBytes(isolate));
    try expectEval(rounds, "done");
    ffi.v8_Isolate_RequestGarbageCollection(isolate);
    const left = @as(i64, @intCast(ffi.v8_Isolate_GetGlobalHandleBytes(isolate))) - before;
    if (left >= 2048) std.debug.print("768 calls left {d} bytes of global handles\n", .{left});
    try testing.expect(left < 2048);
}

// A sequence whose elements keep handles of their own - `object`, as
// postMessage's transfer list; a buffer source, as a BlobPart - is not a
// copied type, but the slice never keeps the SEQUENCE's handle: each element
// was read through a handle of its own, freed with the slice. The array's (or
// the iterable's) goes at conversion. Kept, each call left it behind:
// `new Blob(['x'])` one Global a call (tests/v8/streams_lifetime_test.zig).
test "a sequence of objects leaves no handle of its own behind: the array's goes at conversion, each element's with the slice" {
    defer test_agent.close();
    try open();
    const isolate = test_isolate.?;
    const rounds =
        \\for (let i = 0; i < 256; i++) {
        \\  Seq1SequenceProbe.objects([{}, []], 'x');
        \\  Seq1SequenceProbe.objects((function* () { yield {}; })(), 'x');
        \\  try { Seq1SequenceProbe.objects([{}, 1], 'x'); } catch (e) {}
        \\}
        \\return 'done';
    ;
    try expectEval(rounds, "done");
    try testing.expectEqual(@as(usize, 1), seen.items);
    ffi.v8_Isolate_RequestGarbageCollection(isolate);
    const before: i64 = @intCast(ffi.v8_Isolate_GetGlobalHandleBytes(isolate));
    try expectEval(rounds, "done");
    ffi.v8_Isolate_RequestGarbageCollection(isolate);
    const left = @as(i64, @intCast(ffi.v8_Isolate_GetGlobalHandleBytes(isolate))) - before;
    if (left >= 2048) std.debug.print("768 calls of sequence<object> left {d} bytes of global handles\n", .{left});
    try testing.expect(left < 2048);
}

// WebIDL 3.2.21: a sequence is created from V's @@iterator - an Array's too.
// An Array whose @@iterator was replaced (its own, or Array.prototype's) is
// iterated through the replacement, gotten once; and the array iterator
// reads the length at each step, so an element whose getter shrinks the
// array ends the sequence there. Read index by index up to the length it
// had at the start, the binding ignored a replaced @@iterator and read the
// popped element (webidl/ecmascript-binding/sequence-conversion.html,
// FileAPI/blob/Blob-constructor.any.js "Changes to the blobParts array").
test "an Array is iterated as any iterable: its own @@iterator, gotten once, and the length at each step" {
    defer test_agent.close();
    try open();
    try expectEval(
        \\let gets = 0;
        \\const items = [new EventTarget(), new EventTarget(), new EventTarget()];
        \\Object.defineProperty(items, Symbol.iterator, { get() { gets++; return function* () { yield new EventTarget(); }; } });
        \\Seq1SequenceProbe.order(items, 'x');
        \\return gets;
    , "1");
    try testing.expectEqual(@as(usize, 1), seen.items);
    try expectEval(
        \\const items = [{}, {}, {}];
        \\Object.defineProperty(items, 0, { get() { items.pop(); return {}; } });
        \\Seq1SequenceProbe.objects(items, 'x');
        \\return 'ok';
    , "ok");
    try testing.expectEqual(@as(usize, 2), seen.items);
    try expectEval(
        \\const original = Array.prototype[Symbol.iterator];
        \\Array.prototype[Symbol.iterator] = function* () { yield {}; };
        \\try { Seq1SequenceProbe.objects([{}, {}, {}], 'x'); } finally { Array.prototype[Symbol.iterator] = original; }
        \\return 'ok';
    , "ok");
    try testing.expectEqual(@as(usize, 1), seen.items);
}
