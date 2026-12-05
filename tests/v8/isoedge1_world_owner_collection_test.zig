//! A live collection of an owner wrapped only in an isolated world (lane
//! isoedge1, queue 124, GitHub #91; rulings isoedge1-1, -2, -3).
//!
//! A live collection - a node's childNodes, an element's children, a
//! select's options - holds its owner by a counted reference
//! (dom.node_holds.MemberHold), released only by its own destructor. Its
//! owner keeps it by an edge from the owner's wrapper
//! (dom.same_object_cache.keepCollection). Until this lane the edge hung on
//! the owner's wrapper in its RELEVANT realm only: an owner only an isolated
//! world wrapped (a DevTools/CDP or MCP script's world) had none there, so
//! the edge waited STRONGLY in that realm's wrapper cache for a wrapper that
//! never came, and the collection's hold kept the owner's teardown - which
//! ends the wait - from ever coming: the owner, its node document and that
//! document's tree stayed until the realm ended. A native read did it
//! (lane keptchild1's KNOWN GAP test, moved here), and so did the world's
//! own script reading the collection.
//!
//! Blink's model, now Crane's: every world's wrapper keeps its object (the
//! main world's inline in the ScriptWrappable, each other world's in its
//! DOMDataStore's ephemeron map: platform/bindings/dom_data_store.h), and the
//! node keeps its collections as traced Members (NodeListsNodeData's
//! child_node_list_, children_, atomic_name_caches_:
//! core/dom/node_lists_node_data.h) - whichever world's wrapper reaches the
//! node keeps them. engine.traceChildFromWrappers draws the edge from every
//! wrapper the owner has, in any world, and never waits.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const protocol = @import("engine");
const interfaces = @import("interfaces");

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

/// Counts what the realm reports.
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
/// own (keptchild1_native_collection_read_test.zig's): a leak this file looks
/// for stays in that scope, which counts its heap blocks at its end
/// (`heap_leak_count_out`) instead of reporting them, so the process the
/// next test inherits is as this one found it. With an isolated world realm
/// of its main realm (`world`).
const Page = struct {
    scope: *runtime.BrowserScope,
    agent: *protocol.Agent,
    realm: runtime.Context,
    world: runtime.Context,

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
        errdefer protocol.destroyWindowRealm(realm, .global_detached);
        const world = try protocol.createWorldRealm(realm, &.{ .world = 1, .name = "__isoedge1__" });
        return .{ .scope = scope, .agent = agent, .realm = realm, .world = world };
    }

    /// Ends the page (its world realm with it) and its scope.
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

    /// `source` in `realm`, completing with `expected`.
    fn expectIn(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
        var reports: Reports = .{};
        const got = try protocol.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, reports.reporter());
        defer testing.allocator.free(got);
        try testing.expectEqualStrings(expected, got);
    }

    fn expectMain(self: Page, source: []const u8, expected: []const u8) !void {
        try expectIn(self.realm, source, expected);
    }

    fn expectWorld(self: Page, source: []const u8, expected: []const u8) !void {
        try expectIn(self.world, source, expected);
    }

    /// The platform object `source` completes with in the world (BORROWED:
    /// the completion's handle is released here).
    fn worldInstance(self: Page, source: []const u8) !*runtime.Instance {
        var reports: Reports = .{};
        const held = try protocol.evaluateClassicScript(self.world, .{ .utf8 = source }, "", null, reports.reporter());
        defer held.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
        return protocol.convertToPlatformObject(self.world, held.value) orelse error.NotAPlatformObject;
    }

    /// `instance` given to the main realm's script as `globalThis.<name>`:
    /// wrapped there.
    fn giveToMain(self: Page, comptime name: []const u8, instance: *runtime.Instance) !void {
        var reports: Reports = .{};
        const global = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = "globalThis" }, "", null, reports.reporter());
        defer global.release();
        try protocol.setProperty(self.realm, global.value, name, .{ .instance = instance });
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

    /// `which` read natively on `owner`, in the main realm (as
    /// dom/accessibility.zig, CDP's Accessibility domain or the MCP snapshot
    /// read one); the collection read.
    fn nativeRead(self: Page, owner: *runtime.Instance, which: NativeRead.Which) !*runtime.Instance {
        var native: NativeRead = .{ .owner = owner, .which = which };
        try protocol.runInRealm(self.realm, NativeRead.steps, &native);
        if (native.failure) |err| return err;
        return native.result.?;
    }
};

/// A collection an owner's getter makes, read natively.
const NativeRead = struct {
    owner: *runtime.Instance,
    which: Which,
    result: ?*runtime.Instance = null,
    failure: ?anyerror = null,

    /// childNodes and children: generated rare-data caches; options: the
    /// select's own (an impl-kept collection, `keepCollection` direct).
    const Which = enum { childNodes, children, options };

    fn steps(data: ?*anyopaque) void {
        const self: *NativeRead = @ptrCast(@alignCast(data.?));
        self.result = self.read() catch |err| {
            self.failure = err;
            return;
        };
    }

    fn read(self: *NativeRead) !*runtime.Instance {
        return switch (self.which) {
            .childNodes => try interfaces.Node.get_childNodes(self.owner),
            .children => try interfaces.Element.get_children(self.owner),
            .options => try interfaces.HTMLSelectElement.get_options(self.owner),
        };
    }
};

/// A document of the world's own, its owner element `y` (id "o") wrapped only
/// in the world: the main world's script never sees it.
fn makeInWorld(comptime markup: []const u8) []const u8 {
    return "globalThis.x = new Document().implementation.createHTMLDocument('t'); x.body.innerHTML = '" ++ markup ++ "'; globalThis.y = x.getElementById('o'); 'made'";
}

const drop_in_world = "x = null; y = null; 'dropped'";

/// The world's owner `y`, found natively, wrapped in the world alone.
fn worldOwner(page: Page) !*runtime.Instance {
    const owner = try page.worldInstance("y");
    try testing.expect(protocol.hasWrapper(owner));
    return owner;
}

const markup_for = struct {
    fn of(comptime which: NativeRead.Which) []const u8 {
        return switch (which) {
            .childNodes, .children => "<div id=o><input><input></div>",
            .options => "<select id=o><option>a</option><option selected>b</option></select>",
        };
    }
};

// ============================================================================
// Red: the tree an owner only a world wrapped is freed once the world drops it
// ============================================================================

/// `which` of an owner only the world wrapped, read natively (`script` false)
/// or by the world's own script (`script` true); then the world drops the
/// owner's document and a full collection runs: nothing of it stays.
fn expectWorldOwnerTreeFreed(comptime which: NativeRead.Which, comptime script: bool) !void {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        const make = comptime makeInWorld(markup_for.of(which));
        // Every template and interface object the measured steps need, made
        // first by the same steps with the owner wrapped in the main world
        // too (handed to main's script, then dropped by both): only the
        // measured run is about an owner the world alone wrapped.
        try page.expectWorld(make, "made");
        try page.giveToMain("held", try worldOwner(page));
        if (script) {
            try page.expectWorld("void y." ++ @tagName(which) ++ "; 'read'", "read");
        } else {
            _ = try page.nativeRead(try worldOwner(page), which);
        }
        try page.expectWorld(drop_in_world, "dropped");
        try page.expectMain("globalThis.held = null; 'dropped'", "dropped");
        try page.collect();
        const before = page.live();
        // The fixture alone leaves nothing.
        try page.expectWorld(make, "made");
        _ = try worldOwner(page);
        try page.expectWorld(drop_in_world, "dropped");
        try page.collect();
        try testing.expectEqual(before, page.live());
        // The read, then the same drop.
        try page.expectWorld(make, "made");
        if (script) {
            try page.expectWorld("y." ++ @tagName(which) ++ ".length > 0 ? 'read' : 'empty'", "read");
        } else {
            _ = try page.nativeRead(try worldOwner(page), which);
        }
        try page.expectWorld(drop_in_world, "dropped");
        try page.collect();
        const after = page.live();
        if (after != before) std.debug.print("{s} {s} on an owner only an isolated world wrapped: platform objects {d} -> {d} after the world dropped its document and a collection ran\n", .{ if (script) "the world's script read of" else "a native read of", @tagName(which), before, after });
        try testing.expectEqual(before, after);
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

test "a native read of childNodes on a node only an isolated world wrapped is freed with its tree once the world drops it (keptchild1's KNOWN GAP, closed)" {
    try expectWorldOwnerTreeFreed(.childNodes, false);
}

test "the world's own script read of childNodes on a node only it wrapped is freed with its tree once the world drops it" {
    try expectWorldOwnerTreeFreed(.childNodes, true);
}

test "a native read of children on an element only an isolated world wrapped is freed with its tree once the world drops it" {
    try expectWorldOwnerTreeFreed(.children, false);
}

test "a native read of a select's options (the impl's own cache) on a select only an isolated world wrapped is freed with its tree once the world drops it" {
    try expectWorldOwnerTreeFreed(.options, false);
}

test "the world's own script read of a select's options on a select only it wrapped is freed with its tree once the world drops it" {
    try expectWorldOwnerTreeFreed(.options, true);
}

// ============================================================================
// Guards: the edge exists while a world's wrapper keeps the owner
// ============================================================================

/// `which` of an owner only the world wrapped, read natively, a full
/// collection, read natively again: while the world holds the owner, its
/// wrapper's edge keeps the collection - the same one, never made again
/// (and never read freed: its slot's generation is the same).
fn expectKeptWhileWorldHolds(comptime which: NativeRead.Which) !void {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        try page.expectWorld(comptime makeInWorld(markup_for.of(which)), "made");
        const owner = try worldOwner(page);
        const first = try page.nativeRead(owner, which);
        const generation = runtime.SlabAllocator.generationOf(first);
        try page.collect();
        try page.collect();
        const second = try page.nativeRead(owner, which);
        try testing.expectEqual(first, second);
        try testing.expectEqual(generation, runtime.SlabAllocator.generationOf(second));
        try page.expectWorld(drop_in_world, "dropped");
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

test "a native read of childNodes on a node only an isolated world wrapped is kept, the same list, while the world holds the node" {
    try expectKeptWhileWorldHolds(.childNodes);
}

test "a native read of a select's options on a select only an isolated world wrapped is kept, the same collection, while the world holds the select" {
    try expectKeptWhileWorldHolds(.options);
}

// [ruling isoedge1-2]: an impl-kept collection whose edge hung only on a
// world's wrapper is kept by the main world's wrapper once script there has
// the owner - the next read draws the edge on it - so the main world's
// [SameObject] identity holds after the world lets go.
//
// A BEHAVIOUR GUARD, not a discriminating test: no owner Crane has today can
// lose its world's wrapper while its relevant realm's lives. A node's
// wrapper in a world is always a traced reference (WrapperCache.set) that
// the walk keeps from the node's main-world anchor (node_wrappers
// traceAnchor -> protocol_worlds.traceWorldWrappers), and world realms end
// only with their main realm; the one owner that is no node,
// ElementInternals (labels), always has its relevant realm's wrapper while
// its element lives - attachInternals traces it from the element
// (HTMLElement ensureInternals: engine.traceChildChecked wraps it there).
// So `.other_worlds -> true` would pass here too; the mapping is for an
// owner that breaks either fact.
test "a select's options first read natively while only a world wrapped the select keeps its identity for the main world's script after the world drops it" {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        try page.expectWorld(comptime makeInWorld(markup_for.of(.options)), "made");
        const select = try worldOwner(page);
        _ = try page.nativeRead(select, .options);
        try page.giveToMain("s", select);
        try page.expectMain("globalThis.o = s.options; o.mark = 1; o = null; 'marked'", "marked");
        try page.expectWorld(drop_in_world, "dropped");
        try page.collect();
        try page.collect();
        try page.expectMain("s.options.mark === 1 && s.options === s.options ? 'same' : 'not same'", "same");
        try page.expectMain("globalThis.s = null; 'dropped'", "dropped");
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}
