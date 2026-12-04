//! A world's own wrapper of a collection its owner keeps (lane worlds2,
//! queue 144; isoedge1's follow-up (b)).
//!
//! An owner keeps a live collection by an edge from each of its wrappers
//! (dom.same_object_cache.keepCollection, engine.traceChildFromWrappers) to
//! the collection's wrapper in its RELEVANT realm. An isolated world's script
//! that reads the collection gets the world's own wrapper of it, a second
//! object: for a [SameObject] attribute the binding ties it to the owner's
//! wrapper in that world (binding_plumbing.recordSameObjectEdge); for one
//! with no [SameObject] - every `labels` (HTML 4.10.18) - nothing keeps it
//! but script, so a property the world's script set on it is lost at the
//! next full collection, while the main world's survives.
//!
//! Blink keeps every world's wrapper as long as its object lives
//! (DOMDataStore's ephemeron map: "V8 wrapper will be kept alive as long as
//! ScriptWrappable is", platform/bindings/dom_data_store.h, chromium
//! 58b238199b93, BSD) and the node keeps its LabelsNodeList as a traced
//! Member (NodeListsNodeData's atomic_name_caches_,
//! core/dom/node_lists_node_data.h). WebKit keeps a node list's wrapper
//! with properties of its own, in any world, while its owner's opaque root
//! is reachable (JSNodeListOwner::isReachableFromOpaqueRoots,
//! bindings/js/JSNodeListCustom.cpp, WebKit b3f518c36dd2, BSD). Gecko keeps
//! an Xray's expandos on its target's expando chain and preserves the
//! target's wrapper (XrayTraits::attachExpandoObject,
//! js/xpconnect/wrappers/XrayWrapper.cpp, read for its design only: MPL).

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
/// own (isoedge1_world_owner_collection_test.zig's): a leak this file looks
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
        const world = try protocol.createWorldRealm(realm, &.{ .world = 1, .name = "__worlds2__" });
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
};

/// A document's tree, made and held by the script of the realm it runs in:
/// `x`, and `y` the element with id "o".
fn makeTree(comptime markup: []const u8) []const u8 {
    return "globalThis.x = new Document().implementation.createHTMLDocument('t'); x.body.innerHTML = '" ++ markup ++ "'; globalThis.y = x.getElementById('o'); 'made'";
}

const Where = enum { world, main };

/// `collection` of `y` given a property by `where`'s script, which keeps
/// the owner and drops the collection; full collections; the property is
/// still there, on the same object.
fn expectPropertyKept(comptime where: Where, comptime markup: []const u8, comptime collection: []const u8) !void {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        const realm = switch (where) {
            .world => page.world,
            .main => page.realm,
        };
        try Page.expectIn(realm, comptime makeTree(markup), "made");
        try Page.expectIn(realm, "y." ++ collection ++ ".mark = 1; 'marked'", "marked");
        try page.collect();
        try page.collect();
        try Page.expectIn(realm, "y." ++ collection ++ ".mark === 1 ? 'kept' : 'lost'", "kept");
        try Page.expectIn(realm, "x = null; y = null; 'dropped'", "dropped");
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

const labels_markup = "<label>a <input id=o></label>";

// ============================================================================
// Red: a collection with no [SameObject] - nothing but script kept the
// world's wrapper
// ============================================================================

test "an input's labels read by an isolated world's script keeps a property that script set on it across full collections" {
    try expectPropertyKept(.world, labels_markup, "labels");
}

// ============================================================================
// Guards: the main world's wrapper, and the [SameObject] ones the binding
// keeps in each world
// ============================================================================

test "an input's labels read by the main world's script keeps a property that script set on it across full collections" {
    try expectPropertyKept(.main, labels_markup, "labels");
}

test "a select's options read by an isolated world's script keeps a property that script set on it across full collections" {
    try expectPropertyKept(.world, "<select id=o><option>a</option></select>", "options");
}

test "a form's elements read by an isolated world's script keeps a property that script set on it across full collections" {
    try expectPropertyKept(.world, "<form id=o><input></form>", "elements");
}

test "a table's rows read by an isolated world's script keeps a property that script set on it across full collections" {
    try expectPropertyKept(.world, "<table id=o><tr><td></td></tr></table>", "rows");
}

// The same class outside keepCollection: an object its owner keeps by
// engine.traceChildChecked and hands out with no [SameObject].
test "an input's files read by an isolated world's script keeps a property that script set on it across full collections" {
    try expectPropertyKept(.world, "<input id=o type=file>", "files");
}
