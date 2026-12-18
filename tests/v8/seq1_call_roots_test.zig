//! A binding call keeps the wrapper of every platform object its conversions
//! reached through a property read or an iteration until the call returns -
//! the call's roots (GitHub #505, lane seq1, [ruling seq1-4]).
//!
//! A dictionary member or a sequence element converts to the `*Instance` its
//! wrapper holds, and the Global the member's Get made was released at once
//! (`interface.argHandleIsCopied`). The wrapper then lived only as long as
//! script still reached it - and a later member's getter can delete it. A
//! collection inside that getter found the wrapper dead: a requested one
//! (TestUtils.gc()) finalized the instance on the spot, and any collection
//! took every value the instance keeps on traced edges from its wrapper
//! (engine.traceValue, engine.traceChild) - the instance lived on, its
//! values gone. A direct argument never had the problem: V8's argument slots
//! root it for the call.
//!
//! Blink keeps what a call converted by scanning the binding's stack (a raw
//! `T*`, a `HeapVector<Member<T>>`), Gecko and WebKit by owning a reference
//! (`OwningNonNull<T>`, `Ref<T>`). Crane keeps the Global the conversion
//! already made, on the agent's call roots, until the binding returns.
//!
//! The observable used here is an expando: a property script set on the
//! wrapper survives only in that wrapper. A dead wrapper replaced by a fresh
//! one when the event keeps the object reads `undefined`.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const protocol = @import("engine");
const interfaces = @import("interfaces");

/// The test's own agent, ended with the test (test_process.TestAgent).
var test_agent: test_process.TestAgent = .{};

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const Ignored = struct {
    fn report(_: ?*anyopaque, _: *const protocol.ErrorInfo) void {}
    const reporter: protocol.Reporter = .{ .report = report, .host = null };
};

/// What script asks for from inside a getter: `collect()` is the collection
/// TestUtils.gc() runs (engine.requestGarbageCollection); `collectAsEngine()`
/// is a full collection V8 runs by itself, which only queues what it found
/// dead (v8_Debug_CollectHoldingFinalizers - the collection an allocation
/// that fails starts).
const Collections = struct {
    fn requested(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        protocol.requestGarbageCollection(test_agent.agent());
        return runtime.JSValue.jsUndefined;
    }

    fn engines(data: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        const isolate: *ffi.Isolate = @ptrCast(@alignCast(data.?));
        ffi.v8_Debug_CollectHoldingFinalizers(isolate);
        return runtime.JSValue.jsUndefined;
    }
};

/// The test agent with a Window realm and the two collections.
const Page = struct {
    isolate: *ffi.Isolate,
    realm: runtime.Context,
    requested: protocol.BuiltinFunction,
    engines: protocol.BuiltinFunction,

    /// `page` is BORROWED by the realm (its builtins) until the agent ends.
    fn open(page: *Page) !void {
        const isolate = try test_agent.open(.{});
        const realm = try test_agent.windowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = test_agent.agent(),
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .create_global_object = WindowHost.createGlobalObject,
        });
        page.* = .{
            .isolate = isolate,
            .realm = realm,
            .requested = .{ .steps = Collections.requested, .data = null },
            .engines = .{ .steps = Collections.engines, .data = isolate },
        };
        try protocol.defineBuiltinFunction(realm, "collect", 0, &page.requested);
        try protocol.defineBuiltinFunction(realm, "collectAsEngine", 0, &page.engines);
        try page.run(
            \\globalThis.makeTarget = () => { const t = new EventTarget(); t.mark = 'kept'; return t; };
            \\globalThis.makeTouch = () => { const t = new Touch({ identifier: 1, target: new EventTarget() }); t.mark = 'kept'; return t; };
        );
    }

    fn run(self: *const Page, source: []const u8) !void {
        try protocol.runClassicScript(self.realm, .{ .utf8 = source }, "", null, Ignored.reporter);
    }

    fn expectEval(self: *const Page, source: []const u8, expected: []const u8) !void {
        const got = try protocol.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "", null, testing.allocator, Ignored.reporter);
        defer testing.allocator.free(got);
        try testing.expectEqualStrings(expected, got);
    }

    /// Two requested collections at depth zero, between steps: what a call
    /// let go of is collected and finalized.
    fn collectAll(self: *const Page) void {
        _ = self;
        protocol.requestGarbageCollection(test_agent.agent());
        protocol.requestGarbageCollection(test_agent.agent());
    }

    fn globalHandleBytes(self: *const Page) i64 {
        return @intCast(ffi.v8_Isolate_GetGlobalHandleBytes(self.isolate));
    }

    /// The global handle bytes `rounds` runs of `source` leave once
    /// everything they made is collected, after a warm-up.
    fn bytesLeftBy(self: *const Page, source: []const u8, rounds: usize) !i64 {
        for (0..8) |_| try self.run(source);
        self.collectAll();
        const before = self.globalHandleBytes();
        for (0..rounds) |_| try self.run(source);
        self.collectAll();
        return self.globalHandleBytes() - before;
    }
};

// MouseEventInit converts in lexicographical order: relatedTarget before
// screenX. screenX's getter deletes the converted target - its last
// reference - and asks for a collection, as TestUtils.gc() does.
test "a dictionary member's platform object keeps its wrapper through a collection a later member's getter asks for" {
    defer test_agent.close();
    var page: Page = undefined;
    try page.open();
    try page.expectEval(
        \\const ev = new MouseEvent('x', { relatedTarget: makeTarget(), get screenX() { delete this.relatedTarget; collect(); return 0; } });
        \\String(ev.relatedTarget && ev.relatedTarget.mark);
    , "kept");
}

// The same with a full collection the engine runs by itself: it finalizes
// nothing there, but a dead wrapper takes what the instance keeps through it.
test "a dictionary member's platform object keeps its wrapper through a full collection the engine runs in a later member's getter" {
    defer test_agent.close();
    var page: Page = undefined;
    try page.open();
    try page.expectEval(
        \\const ev = new MouseEvent('x', { relatedTarget: makeTarget(), get screenX() { delete this.relatedTarget; collectAsEngine(); return 0; } });
        \\String(ev.relatedTarget && ev.relatedTarget.mark);
    , "kept");
}

// TouchEventInit's own members convert in lexicographical order:
// changedTouches before targetTouches. The sequence member's elements are
// read through Gets of their own; targetTouches' getter empties the array.
test "a sequence member's platform object elements keep their wrappers through a collection a later member's getter asks for" {
    defer test_agent.close();
    var page: Page = undefined;
    try page.open();
    try page.expectEval(
        \\const ev = new TouchEvent('x', { changedTouches: [makeTouch()], get targetTouches() { this.changedTouches.length = 0; collect(); return []; } });
        \\String(ev.changedTouches.length && ev.changedTouches[0].mark);
    , "kept");
}

test "a sequence member's platform object elements keep their wrappers through a full collection the engine runs in a later member's getter" {
    defer test_agent.close();
    var page: Page = undefined;
    try page.open();
    try page.expectEval(
        \\const ev = new TouchEvent('x', { changedTouches: [makeTouch()], get targetTouches() { this.changedTouches.length = 0; collectAsEngine(); return []; } });
        \\String(ev.changedTouches.length && ev.changedTouches[0].mark);
    , "kept");
}

// The predicate that decides which converted values the call keeps a root
// for (conversions.mayHoldPlatformObject, holdsPlatformObject): a platform
// object, and anything that is one through a nullable, an optional or a union
// arm. Its default - every other type - is "nothing to keep": a dictionary's
// members, a sequence's elements and a record's values are each kept as they
// convert, and no other type holds an instance. Pinned so that a new wrapper
// type that does hold one is added here, not missed.
test "the call keeps roots for platform objects, through nullables, optionals and union arms, and for nothing else" {
    const conversions = v8.conversions;
    const webidl = @import("webidl");
    const Instance = runtime.Instance;
    const Union = union(enum) { instance: *Instance, text: []const u8, nothing: void };
    const Dictionary = struct {
        pub const webidl_dictionary = true;
        member: ?*Instance = null,
    };
    try testing.expect(conversions.mayHoldPlatformObject(*Instance));
    try testing.expect(conversions.mayHoldPlatformObject(?*Instance));
    try testing.expect(conversions.mayHoldPlatformObject(webidl.Opt(?*Instance)));
    try testing.expect(conversions.mayHoldPlatformObject(Union));
    try testing.expect(conversions.mayHoldPlatformObject(?Union));
    // The default.
    try testing.expect(!conversions.mayHoldPlatformObject(u32));
    try testing.expect(!conversions.mayHoldPlatformObject(runtime.DOMString));
    try testing.expect(!conversions.mayHoldPlatformObject([]const *Instance));
    try testing.expect(!conversions.mayHoldPlatformObject(Dictionary));
    try testing.expect(!conversions.mayHoldPlatformObject(union(enum) { text: []const u8, number: f64 }));
    // And at run time, by the value: present, absent, the other arm.
    var instance: Instance = undefined;
    try testing.expect(conversions.holdsPlatformObject(?*Instance, &instance));
    try testing.expect(!conversions.holdsPlatformObject(?*Instance, null));
    try testing.expect(conversions.holdsPlatformObject(webidl.Opt(?*Instance), .passed(&instance)));
    try testing.expect(!conversions.holdsPlatformObject(webidl.Opt(?*Instance), .notPassed()));
    try testing.expect(conversions.holdsPlatformObject(Union, .{ .instance = &instance }));
    try testing.expect(!conversions.holdsPlatformObject(Union, .{ .text = "x" }));
    try testing.expect(!conversions.holdsPlatformObject(Union, .nothing));
}

// The roots go with their call: whether it returns, throws or makes calls of
// its own, nothing it kept outlives it. 512 rounds that each left one root
// would leave its handle and its target's weak one - over 16 KB.
test "a call's roots go when it returns: no handle is left after calls that return, throw or nest" {
    defer test_agent.close();
    var page: Page = undefined;
    try page.open();
    const returned = try page.bytesLeftBy(
        \\void new MouseEvent('x', { relatedTarget: makeTarget(), get screenX() { return 0; } });
    , 512);
    const thrown = try page.bytesLeftBy(
        \\try { new MouseEvent('x', { relatedTarget: makeTarget(), get screenX() { throw new Error('later member'); } }); } catch (e) {}
    , 512);
    const nested = try page.bytesLeftBy(
        \\void new MouseEvent('x', { relatedTarget: makeTarget(), get screenX() { void new MouseEvent('y', { relatedTarget: makeTarget() }); return 0; } });
    , 512);
    const elements = try page.bytesLeftBy(
        \\void new TouchEvent('x', { changedTouches: [makeTouch(), makeTouch()], touches: [makeTouch()] });
    , 512);
    if (returned >= 2048 or thrown >= 2048 or nested >= 2048 or elements >= 2048) {
        std.debug.print("global handle bytes left by 512 calls: returned {d}, thrown {d}, nested {d}, sequence elements {d}\n", .{ returned, thrown, nested, elements });
    }
    try testing.expect(returned < 2048);
    try testing.expect(thrown < 2048);
    try testing.expect(nested < 2048);
    try testing.expect(elements < 2048);
}
