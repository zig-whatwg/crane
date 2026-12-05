//! A platform object handed to script whose wrapper its realm's cache could
//! not record is an error, never `undefined` (lane traceerr1, ruling
//! traceerr1-4: the unchecked instanceToV8 class).
//!
//! conversions.instanceToV8 turned a wrap that ran out of memory into
//! undefined, and every conversion built on it handed script that undefined
//! as the platform object: an attribute's or operation's return value, a
//! value of the binding's own conversions (toV8Value), a handle the engine
//! table retained for a caller (value_operations.retainValue), a frozen array
//! of platform objects, and the QuotaExceededError a DOMException name makes
//! (whose unwrapped instance was then owned by nothing). Each now reports
//! OutOfMemory through instanceToV8Checked, and the step throws. Blink cannot
//! fail here: its wrapper association has no allocation-failure path
//! (DOMDataStore::SetWrapper, third_party/blink/renderer/platform/bindings/
//! dom_data_store.h); Crane's own bookkeeping reports its OutOfMemory as an
//! error (ruling traceerr1-2), so the conversion must too.
//!
//! The paths with no test here say why at their site: a node's wrap
//! (legacy_factory_functions, protocol_scripts' handler scopes) uses no
//! wrapper cache and fails only after engine.releaseNodeWrappers, when no
//! script runs; FormData's entries and a StylePropertyMap's snapshot convert
//! values their owners already keep wrapped.
//!
//! The cache's inserts are made to fail as
//! tests/v8/flakes4_traced_child_wrap_failure_test.zig does them: every
//! allocation of the realm cache's allocator, its free records set aside.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const protocol = @import("engine");
const interfaces = @import("interfaces");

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

const Page = struct {
    agent: *protocol.Agent,
    realm: runtime.Context,

    fn open() !Page {
        test_process.start();
        const no_hooks: protocol.HostHooks = .{};
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
        errdefer protocol.destroyAgent(agent);
        const realm = try protocol.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .create_global_object = WindowHost.createGlobalObject,
        });
        return .{ .agent = agent, .realm = realm };
    }

    fn close(self: Page) void {
        protocol.destroyWindowRealm(self.realm, .global_detached);
        protocol.destroyAgent(self.agent);
    }

    /// The string `source` completes with.
    fn string(self: Page, source: []const u8) ![]u8 {
        var reports: Reports = .{};
        const got = try protocol.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "", null, testing.allocator, reports.reporter());
        errdefer testing.allocator.free(got);
        try testing.expectEqual(@as(usize, 0), reports.count);
        return got;
    }

    fn cache(self: Page) *v8.wrapper_cache_mod.WrapperCache {
        return @ptrCast(@alignCast(self.realm.getV8WrapperCacheStorage().?));
    }

    /// Give `instance` its wrapper, with memory: from here its wrapper owns
    /// it, and the realm's end frees it.
    fn wrap(self: Page, instance: *runtime.Instance) !void {
        const held = try protocol.retainValue(self.realm, .{ .instance = instance });
        held.release();
    }
};

/// The realm cache's inserts fail until `restore`: its allocator fails every
/// allocation, and its free records are set aside so an insert must
/// allocate a chunk.
const FailingInserts = struct {
    cache: *v8.wrapper_cache_mod.WrapperCache,
    failing: std.testing.FailingAllocator,
    saved: std.mem.Allocator,
    spare: bool,

    fn start(self: *FailingInserts, page: Page) void {
        self.cache = page.cache();
        self.saved = self.cache.allocator;
        self.failing = std.testing.FailingAllocator.init(self.saved, .{ .fail_index = 0 });
        self.cache.allocator = self.failing.allocator();
        self.spare = self.cache.takeFreeRecordsForTest();
    }

    fn restore(self: *FailingInserts) void {
        self.cache.allocator = self.saved;
        self.cache.giveFreeRecordsForTest(self.spare);
    }
};

/// The standalone scope's live platform object slots.
fn liveSlots() usize {
    return runtime.BrowserScope.standalone().?.slab.stats().currently_allocated;
}

/// What one conversion answered: its error, or whether it made undefined.
const Answer = struct {
    err: ?anyerror = null,
    undefined_value: bool = false,

    fn of(result: anyerror!*v8.ffi.Value) Answer {
        const value = result catch |err| return .{ .err = err };
        // A wrapper is the cache's (borrowed); an undefined is the
        // conversion's own.
        if (!v8.ffi.v8_Value_IsUndefined(value)) return .{};
        v8.ffi.v8_Value_Dispose(value);
        return .{ .undefined_value = true };
    }
};

const Convert = struct {
    instance: *runtime.Instance,
    realm: runtime.Context,
    typed: Answer = .{},
    any: Answer = .{},

    fn steps(data: ?*anyopaque) void {
        const self: *Convert = @ptrCast(@alignCast(data.?));
        const isolate = v8.ffi.v8_Isolate_GetCurrent().?;
        const context: *v8.ffi.Context = @ptrCast(@alignCast(self.realm.engine_ctx.?));
        self.typed = Answer.of(v8.conversions.toV8Value(*runtime.Instance, isolate, context, self.instance));
        self.any = Answer.of(v8.conversions.toV8Value(runtime.JSValue, isolate, context, .{ .instance = self.instance }));
    }
};

test "the binding's conversion of a platform object it could not wrap is OutOfMemory, never undefined" {
    const page = try Page.open();
    defer page.close();
    const headers = try interfaces.Headers.init(std.heap.c_allocator, page.realm);

    var convert: Convert = .{ .instance = headers, .realm = page.realm };
    var inserts: FailingInserts = undefined;
    inserts.start(page);
    const ran = protocol.runInRealm(page.realm, Convert.steps, &convert);
    inserts.restore();
    try ran;
    if (convert.typed.undefined_value) std.debug.print("toV8Value(*Instance) of an object it could not wrap answered undefined\n", .{});
    if (convert.any.undefined_value) std.debug.print("toV8Value(JSValue .instance) of an object it could not wrap answered undefined\n", .{});
    try testing.expectEqual(@as(?anyerror, error.OutOfMemory), convert.typed.err);
    try testing.expectEqual(@as(?anyerror, error.OutOfMemory), convert.any.err);
    try page.wrap(headers);
}

test "the engine table's retainValue of a platform object it could not wrap is OutOfMemory, never a handle to undefined" {
    const page = try Page.open();
    defer page.close();
    const headers = try interfaces.Headers.init(std.heap.c_allocator, page.realm);

    var inserts: FailingInserts = undefined;
    inserts.start(page);
    const result = v8.value_operations.retainValue(page.realm, .{ .instance = headers });
    inserts.restore();
    if (result) |held| {
        const handle: *v8.ffi.Value = @ptrCast(@alignCast(held.handle.ptr));
        if (v8.ffi.v8_Value_IsUndefined(handle)) std.debug.print("retainValue of an object it could not wrap held undefined\n", .{});
        v8.ffi.v8_Global_Dispose(handle);
        return error.TestUnexpectedResult;
    } else |err| try testing.expectEqual(error.OutOfMemory, err);
    try page.wrap(headers);
}

test "a frozen array of platform objects one of which could not be wrapped is OutOfMemory, never an array holding undefined" {
    const page = try Page.open();
    defer page.close();
    const headers = try interfaces.Headers.init(std.heap.c_allocator, page.realm);

    var inserts: FailingInserts = undefined;
    inserts.start(page);
    const result = v8.value_operations.createFrozenArrayOfPlatformObjects(page.realm, &[_]*runtime.Instance{headers});
    inserts.restore();
    if (result) |array| {
        std.debug.print("a frozen array was made for an object that could not be wrapped\n", .{});
        v8.ffi.v8_Global_Dispose(@ptrCast(@alignCast(array.handle.ptr)));
        return error.TestUnexpectedResult;
    } else |err| try testing.expectEqual(error.OutOfMemory, err);
    try page.wrap(headers);
}

const MakeQuotaError = struct {
    realm: runtime.Context,

    fn steps(data: ?*anyopaque) void {
        const isolate = v8.ffi.v8_Isolate_GetCurrent().?;
        // Whatever the fallback DOMException's construction throws is caught
        // here, not left pending.
        var thrown: ?*v8.ffi.Value = null;
        _ = v8.ffi.v8_RunCatching(isolate, make, data, &thrown);
        if (thrown) |value| v8.ffi.v8_Value_Dispose(value);
    }

    fn make(data: ?*anyopaque) callconv(.c) void {
        const self: *MakeQuotaError = @ptrCast(@alignCast(data.?));
        const isolate = v8.ffi.v8_Isolate_GetCurrent().?;
        const context: *v8.ffi.Context = @ptrCast(@alignCast(self.realm.engine_ctx.?));
        // The QuotaExceededError interface's own instance is made first; its
        // wrap fails, and so does the DOMException made in its place.
        if (v8.conversions.newDOMExceptionFromContext(isolate, context, "QuotaExceededError", "traceerr1")) |made| v8.ffi.v8_Value_Dispose(made);
    }
};

test "a QuotaExceededError whose wrap failed is freed, not left owned by nothing" {
    const page = try Page.open();
    defer page.close();
    // Its interface object made with memory, so only the instance's wrap
    // can fail below.
    const ready = try page.string("typeof QuotaExceededError");
    defer testing.allocator.free(ready);
    try testing.expectEqualStrings("function", ready);

    const before = liveSlots();
    var make: MakeQuotaError = .{ .realm = page.realm };
    var inserts: FailingInserts = undefined;
    inserts.start(page);
    const ran = protocol.runInRealm(page.realm, MakeQuotaError.steps, &make);
    inserts.restore();
    try ran;
    const left = liveSlots() - before;
    if (left != 0) std.debug.print("{d} QuotaExceededError instance(s) whose wrap failed were left with nothing to free them\n", .{left});
    try testing.expectEqual(@as(usize, 0), left);
}

test "an attribute's platform object that could not be wrapped throws, never reads as undefined" {
    const page = try Page.open();
    defer page.close();
    // A rule script holds; its `style` ([SameObject]) is made on first read.
    const setup = try page.string(
        \\const doc = new Document().implementation.createHTMLDocument("");
        \\const style = doc.createElement("style");
        \\style.textContent = "a { color: red }";
        \\doc.head.appendChild(style);
        \\globalThis.rule = style.sheet.cssRules[0];
        \\rule.constructor.name
    );
    defer testing.allocator.free(setup);
    try testing.expectEqualStrings("CSSStyleRule", setup);

    var inserts: FailingInserts = undefined;
    inserts.start(page);
    const read = page.string(
        \\let got;
        \\try { const s = rule.style; got = s === undefined ? "undefined" : "returned"; } catch (e) { got = "threw"; }
        \\got
    ) catch |err| {
        inserts.restore();
        return err;
    };
    inserts.restore();
    defer testing.allocator.free(read);
    if (!std.mem.eql(u8, read, "threw")) std.debug.print("rule.style, which could not be wrapped, read as {s}\n", .{read});
    try testing.expectEqualStrings("threw", read);

    // With memory, the same object ([SameObject]), wrapped now.
    const again = try page.string("rule.style === rule.style && rule.style.color === 'red' ? 'same' : 'not same'");
    defer testing.allocator.free(again);
    try testing.expectEqualStrings("same", again);
}

test "only a value the binding could not make is newly thrown: OutOfMemory, never another step's error" {
    // conversions.isValueNotMade, the one predicate every site ruling
    // traceerr1-4 touched asks (main's review): OutOfMemory throws.
    try testing.expect(v8.conversions.isValueNotMade(error.OutOfMemory));
    // The errors those sites meet, which keep their old answers: a getter's
    // own (NotFoundError, InvalidStateError, IndexSizeError), a
    // conversion's (TypeError, RangeError, StringError, NullContext,
    // GlobalHandleCreationFailed), a pending exception, and a snapshot's
    // failure (`SnapshotFailed`, interface.zig snapshotPairs).
    inline for (.{ error.NotFoundError, error.InvalidStateError, error.IndexSizeError, error.TypeError, error.RangeError, error.StringError, error.NullContext, error.GlobalHandleCreationFailed, error.ExceptionPending, error.SnapshotFailed }) |other| {
        try testing.expect(!v8.conversions.isValueNotMade(other));
    }
}
