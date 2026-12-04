//! A typed callback argument that is a sequence of platform objects fails the
//! invocation when one of its objects cannot be wrapped (lane bindfix2,
//! [ruling bindfix2-1]).
//!
//! WebIDL "invoke a callback function" step 10 converts the IDL arguments to
//! JavaScript values; a sequence<T> becomes a new Array of F's realm with each
//! element converted (3.2.27), a platform object to its wrapper. A wrap that
//! runs out of memory (its wrapper cache could not take the instance: Codex
//! row 15 Q22) is an abrupt conversion, so the call must not run - exactly
//! what the single-object argument does (protocol_support.relevantWrapper
//! fails it). The typed path converted the sequence through
//! conversions.toV8Sequence -> instanceToV8, which turns that failure into an
//! `undefined` element and called the callback anyway; the object it could
//! not wrap stayed unwrapped while script saw a hole. Every observer that
//! moves onto its generated invoker (ResizeObserver, IntersectionObserver,
//! MutationObserver entries and records) passes its entries this way, and
//! frees after the call exactly the entries left unwrapped - which only holds
//! if a failed wrap fails the call (lesson
//! architecture-a-conversion-that-fails-part-way-converted-the-rest.md).
//!
//! The wrap is made to fail the way tests/v8/wrap_cache_insert_failure_test
//! does: the realm's wrapper cache takes its records from a FailingAllocator
//! with no free record left, so each wrap asks it for a chunk.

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

const no_hooks: protocol.HostHooks = .{};

const Page = struct {
    agent: *protocol.Agent,
    realm: runtime.Context,

    fn open() !Page {
        test_process.start();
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

    fn evalOwned(self: Page, source: []const u8) !protocol.Owned {
        var reports: Reports = .{};
        const owned = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        try testing.expectEqual(@as(usize, 0), reports.count);
        return owned;
    }

    fn expect(self: Page, source: []const u8, want: []const u8) !void {
        var reports: Reports = .{};
        const got = try protocol.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "", null, testing.allocator, reports.reporter());
        defer testing.allocator.free(got);
        try testing.expectEqual(@as(usize, 0), reports.count);
        try testing.expectEqualStrings(want, got);
    }

    fn cache(self: Page) *v8.wrapper_cache_mod.WrapperCache {
        return @ptrCast(@alignCast(self.realm.getV8WrapperCacheStorage().?));
    }
};

/// Wrap `instance` (its wrapper owns it from here: the realm's end frees it).
fn hand(page: Page, instance: *runtime.Instance) !void {
    const held = try protocol.retainValue(page.realm, .{ .instance = instance });
    held.release();
}

test "a sequence argument whose second platform object cannot be wrapped fails the call, which never runs" {
    const page = try Page.open();
    defer page.close();
    const a = testing.allocator;

    const callback: protocol.CallbackFunction = .{
        .function = try page.evalOwned("globalThis.calls = 0; globalThis.got = ''; (function (list) { calls++; got = list.map(String).join(','); })"),
        .context = page.realm,
    };
    defer callback.release();

    var entries: [3]*runtime.Instance = undefined;
    for (&entries) |*entry| entry.* = try interfaces.Headers.init(a, page.realm);
    const sequence: []const *runtime.Instance = &entries;

    // The first wrap takes the one chunk the allocator gives; the second
    // asks for another, and that (and every later) request fails.
    const cache = page.cache();
    var failing = std.testing.FailingAllocator.init(cache.allocator, .{ .fail_index = 1 });
    const saved = cache.allocator;
    cache.allocator = failing.allocator();
    const spare = cache.takeFreeRecordsForTest();
    const outcome = protocol.invokeCallbackFunctionAs(void, .{}, page.realm, &callback, .undefined, .{sequence}, .rethrow, a);
    cache.allocator = saved;
    cache.giveFreeRecordsForTest(spare);

    // The call failed with the conversion's error, before F was called.
    if (outcome) |returned| {
        switch (returned) {
            .normal => |held| held.release(a),
            .throw => |thrown| thrown.release(),
        }
        for (entries) |entry| if (!protocol.hasWrapper(entry)) try hand(page, entry);
        std.debug.print("the call ran: it should have failed with OutOfMemory\n", .{});
        return error.CallbackRanWithAnUnwrappedElement;
    } else |err| try testing.expectEqual(error.OutOfMemory, err);
    try page.expect("String(calls)", "0");

    // What was converted before the failure is the wrapper cache's; what was
    // not is still the caller's, unwrapped.
    try testing.expect(protocol.hasWrapper(entries[0]));
    try testing.expect(!protocol.hasWrapper(entries[1]));
    try testing.expect(!protocol.hasWrapper(entries[2]));
    try hand(page, entries[1]);
    try hand(page, entries[2]);

    // With memory, the same sequence converts whole and the callback runs.
    const again = try protocol.invokeCallbackFunctionAs(void, .{}, page.realm, &callback, .undefined, .{sequence}, .rethrow, a);
    switch (again) {
        .normal => |held| held.release(a),
        .throw => |thrown| {
            thrown.release();
            return error.UnexpectedThrow;
        },
    }
    try page.expect("calls + ':' + got", "1:[object Headers],[object Headers],[object Headers]");
}
