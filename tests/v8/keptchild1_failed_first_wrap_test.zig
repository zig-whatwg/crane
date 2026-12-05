//! A [SameObject] or cached child whose FIRST read's wrap fails (lane
//! keptchild1, queue 116, GitHub #77).
//!
//! The generated [SameObject] getter makes the child on its first read,
//! names it in the owner's cache, and only then draws the owner's edge to it
//! (dom.same_object_cache.made: engine.traceChild, the void form, which
//! wraps the child to draw the edge). When the child's wrap fails - its
//! realm's wrapper cache cannot record it: out of memory (ruling
//! traceerr1-4) - that failure was dropped: the owner keeps a child no
//! wrapper reaches, the binding's own conversion of it fails too, and the
//! getter throws. In Crane a non-node child is freed by its WRAPPER's end,
//! so nothing ever frees this one (lane leak2's sweep,
//! tests/v8/leak2_fresh_result_wrap_failure_test.zig, its
//! known_kept_child_leaks). Two classes:
//!
//! (A) the child outlives its owner: one object (an element's classList);
//! (B) the whole tree stays: a live collection (a node's childNodes) holds
//!     its root by a counted reference (dom.node_holds.MemberHold), released
//!     only by the collection's own destructor - which, for an unwrapped
//!     collection, nothing runs - so the root, its tree and its node
//!     document stay with it.
//!
//! The cache's inserts are made to fail as traceerr1's tests make them:
//! every allocation of the realm cache's allocator, its free records set
//! aside, so the very next insert fails.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const protocol = @import("engine");
const interfaces = @import("interfaces");
const dom = @import("dom");

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

/// Counts what the realm reports; a read whose wrap fails throws, which is
/// expected here.
const Reports = struct {
    count: usize = 0,

    fn report(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
        _ = info;
    }

    fn reporter(self: *Reports) protocol.Reporter {
        return .{ .report = report, .host = self };
    }
};

/// A page whose platform objects are made in a BrowserScope of the test's
/// own: a leak this file looks for stays in that scope, which counts its
/// heap blocks at its end (`heap_leak_count_out`) instead of reporting them,
/// so the process the next test inherits is as this one found it.
const Page = struct {
    scope: *runtime.BrowserScope,
    leaked_heap_blocks: *usize,
    agent: *protocol.Agent,
    realm: runtime.Context,

    fn open(leaked_heap_blocks: *usize) !Page {
        test_process.start();
        const scope = try std.heap.c_allocator.create(runtime.BrowserScope);
        errdefer std.heap.c_allocator.destroy(scope);
        scope.* = runtime.BrowserScope.init(std.heap.c_allocator);
        scope.heap_leak_count_out = leaked_heap_blocks;
        errdefer scope.deinit();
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
            .browser_scope = scope,
            .create_global_object = WindowHost.createGlobalObject,
        });
        return .{ .scope = scope, .leaked_heap_blocks = leaked_heap_blocks, .agent = agent, .realm = realm };
    }

    /// Ends the page and its scope: `leaked_heap_blocks` then holds what the
    /// scope's heap still had.
    fn close(self: Page) void {
        protocol.destroyWindowRealm(self.realm, .global_detached);
        protocol.destroyAgent(self.agent);
        self.scope.deinit();
        std.heap.c_allocator.destroy(self.scope);
    }

    /// The platform objects in the page's scope.
    fn live(self: Page) usize {
        return self.scope.slab.stats().currently_allocated;
    }

    /// The string `source` completes with, OWNED by testing.allocator.
    fn string(self: Page, source: []const u8) ![]u8 {
        var reports: Reports = .{};
        return protocol.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "", null, testing.allocator, reports.reporter());
    }

    fn expect(self: Page, source: []const u8, expected: []const u8) !void {
        const got = try self.string(source);
        defer testing.allocator.free(got);
        try testing.expectEqualStrings(expected, got);
    }

    /// `source` run with the realm cache's inserts failing; it must
    /// complete with `expected`.
    fn expectUnderFailure(self: Page, source: []const u8, expected: []const u8) !void {
        var inserts: FailingInserts = undefined;
        inserts.start(self);
        const got = self.string(source);
        inserts.restore();
        const text = try got;
        defer testing.allocator.free(text);
        try testing.expectEqualStrings(expected, text);
    }

    /// The platform object `source` completes with (BORROWED: the
    /// completion's handle is released here).
    fn instance(self: Page, source: []const u8) !*runtime.Instance {
        var reports: Reports = .{};
        const held = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        defer held.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
        return protocol.convertToPlatformObject(self.realm, held.value) orelse error.NotAPlatformObject;
    }

    /// A full collection, twice: every wrapper script dropped is finalized,
    /// and with it what only its object held.
    fn collect(self: Page) !void {
        try protocol.performMicrotaskCheckpoint(self.agent);
        const Collect = struct {
            fn steps(data: ?*anyopaque) void {
                protocol.requestGarbageCollection(@ptrCast(@alignCast(data.?)));
            }
        };
        try protocol.runInRealm(self.realm, Collect.steps, self.agent);
        try protocol.runInRealm(self.realm, Collect.steps, self.agent);
    }

    fn cache(self: Page) *v8.wrapper_cache_mod.WrapperCache {
        return @ptrCast(@alignCast(self.realm.getV8WrapperCacheStorage().?));
    }
};

/// The realm cache's inserts fail until `restore` (traceerr1's method): its
/// allocator fails every allocation, and its free records are set aside so
/// an insert must allocate a chunk.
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

/// The element both classes are read from: an input in a document of its
/// own (the document and its tree are what class B keeps).
const make_owner = "globalThis.fx = new Document().implementation.createHTMLDocument('t').createElement('input'); 'made'";

/// `attribute` of a fresh owner read once with memory, then dropped and
/// collected: every template and interface object the measured read needs
/// is made before the count is taken.
fn warmUp(page: Page, comptime attribute: []const u8) !void {
    try page.expect(make_owner, "made");
    try page.expect("void fx." ++ attribute ++ "; globalThis.fx = null; 'dropped'", "dropped");
    try page.collect();
}

/// A read of `attribute` that throws: the wrap of its child failed.
fn failedRead(comptime attribute: []const u8) []const u8 {
    return "(() => { try { void fx." ++ attribute ++ "; return 'read'; } catch (e) { return 'threw'; } })()";
}

test "class A: an element's classList whose first wrap failed is freed with its element, not left owned by nothing" {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        try warmUp(page, "classList");
        const before = page.live();
        try page.expect(make_owner, "made");
        const owner = try page.instance("fx");
        try page.expectUnderFailure(failedRead("classList"), "threw");
        // The owner keeps no child that no wrapper reaches: a child its
        // getter could not hand to script is not the owner's to keep.
        if (dom.same_object_cache.elementGet(owner, .class_list)) |kept| {
            if (!protocol.hasWrapper(kept)) std.debug.print("classList: the element keeps a DOMTokenList no wrapper reaches after its first read's wrap failed\n", .{});
            try testing.expect(protocol.hasWrapper(kept));
        }
        try page.expect("globalThis.fx = null; 'dropped'", "dropped");
        try page.collect();
        const after = page.live();
        if (after != before) std.debug.print("classList: platform objects {d} -> {d} after a failed first read, its element dropped and collected\n", .{ before, after });
        try testing.expectEqual(before, after);
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

test "class B: a node's childNodes whose first wrap failed does not keep its root, and the tree goes with its wrappers" {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        try warmUp(page, "childNodes");
        const before = page.live();
        try page.expect(make_owner, "made");
        const owner = try page.instance("fx");
        try page.expectUnderFailure(failedRead("childNodes"), "threw");
        if (dom.same_object_cache.nodeGet(owner, .child_nodes)) |kept| {
            if (!protocol.hasWrapper(kept)) std.debug.print("childNodes: the input keeps a NodeList no wrapper reaches after its first read's wrap failed\n", .{});
            try testing.expect(protocol.hasWrapper(kept));
        }
        try page.expect("globalThis.fx = null; 'dropped'", "dropped");
        try page.collect();
        const after = page.live();
        if (after != before) std.debug.print("childNodes: platform objects {d} -> {d} after a failed first read, its element dropped and collected\n", .{ before, after });
        try testing.expectEqual(before, after);
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

// ============================================================================
// Generated caches whose child is made per miss, by a shared helper
// ============================================================================

/// `make` (which sets `fx`) made, its `attribute` read once with every wrap
/// failing, then dropped and collected: nothing of it stays.
fn expectFailedFirstReadFreed(comptime make: []const u8, comptime attribute: []const u8) !void {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        try page.expect(make, "made");
        try page.expect("void fx." ++ attribute ++ "; globalThis.fx = null; 'dropped'", "dropped");
        try page.collect();
        const before = page.live();
        try page.expect(make, "made");
        try page.expectUnderFailure(failedRead(attribute), "threw");
        try page.expect("globalThis.fx = null; 'dropped'", "dropped");
        try page.collect();
        const after = page.live();
        if (after != before) std.debug.print("{s}: platform objects {d} -> {d} after a failed first read, its owner dropped and collected\n", .{ attribute, before, after });
        try testing.expectEqual(before, after);
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

test "a document's implementation whose first wrap failed is freed with its document (one copy: the generated cache)" {
    try expectFailedFirstReadFreed("globalThis.fx = new Document(); 'made'", "implementation");
}

// ============================================================================
// Owners that cannot be made and dropped: their realm's end
// ============================================================================

/// A failed read of `member` - "(() => { try { void <member>; } catch {} })"
/// - with the realm cache's inserts failing.
fn failedMemberRead(comptime member: []const u8) []const u8 {
    return "(() => { try { void " ++ member ++ "; } catch (e) {} return 'done'; })()";
}

test "a Window's, its navigator's, performance's and screen's [SameObject] children whose first wrap failed leave nothing at their realm's end" {
    // The sweep makes each fixture fresh and drops it; a Window, its
    // navigator, performance and screen live as long as their realm. Each
    // child is read FIRST with its wrap failing - a child its impl kept a
    // second copy of (Window.screen, Window.cookieStore) or made per call and
    // the generated cache could not keep (the rest) - and the realm's end
    // must leave none of them behind (lane keptchild1, queue 116; [ruling
    // keptchild1-9]).
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        inline for (.{ "window.screen", "window.cookieStore", "window.external" }) |member| {
            try page.expectUnderFailure(failedMemberRead(member), "done");
        }
        // Their owners, with memory: the next reads are their children's.
        try page.expect("void navigator; void performance; void screen; 'owners'", "owners");
        inline for (.{
            "navigator.geolocation",   "navigator.credentials",  "navigator.permissions",    "navigator.plugins",
            "navigator.mimeTypes",     "navigator.storage",      "navigator.userActivation", "navigator.keyboard",
            "navigator.serviceWorker", "performance.navigation", "performance.timing",       "screen.orientation",
        }) |member| {
            try page.expectUnderFailure(failedMemberRead(member), "done");
        }
    }
    if (leaked_heap_blocks != 0) std.debug.print("realm end: {d} heap blocks left by children whose first wrap failed\n", .{leaked_heap_blocks});
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}
