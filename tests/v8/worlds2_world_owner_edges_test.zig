//! A traced child of an owner wrapped only in an isolated world (lane
//! worlds2, queue 143; isoedge1's follow-up (a)).
//!
//! engine.traceChildChecked hangs its edge on the owner's wrapper in the
//! owner's RELEVANT realm. An owner script there never wrapped - and every
//! object an isolated world's script made or reached is one: its relevant
//! realm is the main realm's (protocol_worlds.wrapperRealm), its wrapper
//! the world's - has none, so the edge WAITS in that realm's wrapper cache,
//! holding the child's wrapper strongly, until the realm wraps the owner or
//! the owner's teardown ends the wait (engine.forgetTracedChild).
//!
//! These tests measure what that wait keeps once the world drops the owner:
//! a world document's tree, made and read by the world's own script, then
//! dropped, then full collections. A wait that ends at the owner's teardown
//! leaves nothing; one whose child keeps the owner - by a counted hold, or by
//! a path through the world's wrappers - is a root nothing ends before the
//! realm does.
//!
//! Blink's model: every world's wrapper keeps its object (DOMDataStore: the
//! main world's inline in the ScriptWrappable, each other world's in an
//! ephemeron map, "V8 wrapper will be kept alive as long as ScriptWrappable
//! is": platform/bindings/dom_data_store.h, chromium 58b238199b93, BSD) and
//! the object keeps its children as traced Members - no wait, no root.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const protocol = @import("engine");
const interfaces = @import("interfaces");
const v8 = @import("v8");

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

    fn expectMain(self: Page, source: []const u8, expected: []const u8) !void {
        try expectIn(self.realm, source, expected);
    }

    fn expectWorld(self: Page, source: []const u8, expected: []const u8) !void {
        try expectIn(self.world, source, expected);
    }

    /// The platform object `source` completes with in `realm` (BORROWED:
    /// the completion's handle is released here).
    fn instanceIn(realm: runtime.Context, source: []const u8) !*runtime.Instance {
        var reports: Reports = .{};
        const held = try protocol.evaluateClassicScript(realm, .{ .utf8 = source }, "", null, reports.reporter());
        defer held.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
        return protocol.convertToPlatformObject(realm, held.value) orelse error.NotAPlatformObject;
    }

    /// `instance` given to the main realm's script as `globalThis.<name>`:
    /// wrapped there.
    fn giveToMain(self: Page, comptime name: []const u8, instance: *runtime.Instance) !void {
        var reports: Reports = .{};
        const global = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = "globalThis" }, "", null, reports.reporter());
        defer global.release();
        try protocol.setProperty(self.realm, global.value, name, .{ .instance = instance });
    }

    /// `instance` given to the world's script as `globalThis.<name>`:
    /// wrapped there.
    fn giveToWorld(self: Page, comptime name: []const u8, instance: *runtime.Instance) !void {
        var reports: Reports = .{};
        const global = try protocol.evaluateClassicScript(self.world, .{ .utf8 = "globalThis" }, "", null, reports.reporter());
        defer global.release();
        try protocol.setProperty(self.world, global.value, name, .{ .instance = instance });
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

    /// The edges waiting in the agent's caches for an owner's wrapper - each
    /// holding its child's wrapper strongly.
    fn waiting(self: Page) !usize {
        const Count = struct {
            count: usize = 0,
            fn steps(data: ?*anyopaque) void {
                const out: *@This() = @ptrCast(@alignCast(data.?));
                out.count = v8.wrapper_cache_mod.liveDeferredEdgeCount();
            }
        };
        var count: Count = .{};
        try protocol.runInRealm(self.realm, Count.steps, &count);
        return count.count;
    }
};

/// One owner the world's script makes in a document of its own, wraps only
/// in the world, and reads a traced child of.
const Case = struct {
    name: []const u8,
    /// The world document's body markup; the owner's tree is `x`, the element
    /// with id "o" `y`.
    markup: []const u8,
    /// The world's script that reads (or makes) the traced child, completing
    /// with "read"; it may keep more in `globalThis.w`.
    read: []const u8,
};

fn makeInWorld(comptime markup: []const u8) []const u8 {
    return "globalThis.x = new Document().implementation.createHTMLDocument('t'); x.body.innerHTML = '" ++ markup ++ "'; globalThis.y = x.getElementById('o'); globalThis.w = null; 'made'";
}

const drop_in_world = "x = null; y = null; w = null; 'dropped'";

/// What a case's read left once the world dropped it: the platform objects
/// in the page's scope after each of three rounds of collections, and the
/// edges the read left waiting.
const Measured = struct {
    /// Before the fixture alone.
    start: usize,
    /// After the fixture alone: the world made its tree and the owner's
    /// wrapper, and dropped them.
    before: usize,
    waiting_added: usize,
    rounds: [3]usize,

    fn differs(self: Measured) bool {
        return self.before != self.start or self.rounds[0] != self.before;
    }
};

/// Runs `case`: a warm-up with the owner wrapped in the main world too
/// (every template and interface object the read needs made first), the
/// fixture alone (the world wraps the owner and drops it: it must leave
/// nothing), then the read and the same drop.
fn measure(comptime case: Case) !Measured {
    var leaked_heap_blocks: usize = 0;
    var measured: Measured = undefined;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        const make = comptime makeInWorld(case.markup);
        try page.expectWorld(make, "made");
        try page.giveToMain("held", try Page.instanceIn(page.world, "y"));
        try page.expectWorld(case.read, "read");
        try page.expectWorld(drop_in_world, "dropped");
        try page.expectMain("globalThis.held = null; 'dropped'", "dropped");
        try page.collect();
        try page.collect();
        // The fixture alone.
        measured.start = page.live();
        try page.expectWorld(make, "made");
        _ = try Page.instanceIn(page.world, "y");
        try page.expectWorld(drop_in_world, "dropped");
        try page.collect();
        try page.collect();
        measured.before = page.live();
        // The read, then the same drop.
        try page.expectWorld(make, "made");
        const owner = try Page.instanceIn(page.world, "y");
        try testing.expect(protocol.hasWrapper(owner));
        const waiting_before = try page.waiting();
        try page.expectWorld(case.read, "read");
        const waiting_after = try page.waiting();
        measured.waiting_added = waiting_after -| waiting_before;
        try page.expectWorld(drop_in_world, "dropped");
        for (&measured.rounds) |*round| {
            try page.collect();
            round.* = page.live();
        }
        if (measured.differs()) std.debug.print("worlds2 {s}: platform objects {d} -> {d} after the fixture alone; the read left {d} edge(s) waiting; {d} -> {d}, {d}, {d} after one, two and three rounds of collections once the world dropped its tree\n", .{ case.name, measured.start, measured.before, measured.waiting_added, measured.before, measured.rounds[0], measured.rounds[1], measured.rounds[2] });
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
    return measured;
}

fn expectFreed(comptime case: Case) !void {
    const measured = try measure(case);
    try testing.expectEqual(measured.start, measured.before);
    try testing.expectEqual(measured.before, measured.rounds[measured.rounds.len - 1]);
}

// ============================================================================
// Children an element keeps by a generated [SameObject] cache
// (dom.same_object_cache.made)
// ============================================================================

test "an element's classList read by the world's script on an element only it wrapped is freed with its tree once the world drops it" {
    try expectFreed(.{ .name = "classList", .markup = "<div id=o class=c></div>", .read = "y.classList.length === 1 ? 'read' : 'no'" });
}

test "an element's dataset read by the world's script on an element only it wrapped is freed with its tree once the world drops it" {
    try expectFreed(.{ .name = "dataset", .markup = "<div id=o data-a=1></div>", .read = "y.dataset.a === '1' ? 'read' : 'no'" });
}

test "an HTML element's style read by the world's script on an element only it wrapped is freed with its tree once the world drops it" {
    try expectFreed(.{ .name = "style", .markup = "<div id=o style=\"color: red\"></div>", .read = "y.style.color === 'red' ? 'read' : 'no'" });
}

test "an element's attributes and an Attr read by the world's script on an element only it wrapped are freed with its tree once the world drops it" {
    try expectFreed(.{ .name = "attributes", .markup = "<div id=o a=1></div>", .read = "y.attributes.length === 2 && y.getAttributeNode('a').value === '1' ? 'read' : 'no'" });
}

// An SVGAnimated* object holds its element by a counted hold
// (dom.node_holds.MemberHold): the element cannot be freed while it lives.
test "an SVG element's className (an SVGAnimatedString) read by the world's script on an element only it wrapped is freed with its tree once the world drops it" {
    try expectFreed(.{ .name = "svg className", .markup = "<svg id=o class=c></svg>", .read = "y.className.baseVal === 'c' ? 'read' : 'no'" });
}

test "an SVG element's viewBox (an SVGAnimatedRect) read by the world's script on an element only it wrapped is freed with its tree once the world drops it" {
    try expectFreed(.{ .name = "svg viewBox", .markup = "<svg id=o viewBox=\"0 0 1 1\"></svg>", .read = "y.viewBox.baseVal.width === 1 ? 'read' : 'no'" });
}

// ============================================================================
// Children an impl keeps (engine.traceChildChecked direct)
// ============================================================================

test "an input's validity read by the world's script on an input only it wrapped is freed with its tree once the world drops it" {
    try expectFreed(.{ .name = "validity", .markup = "<input id=o required>", .read = "y.validity.valueMissing ? 'read' : 'no'" });
}

test "a template's content read by the world's script on a template only it wrapped is freed with its tree once the world drops it" {
    try expectFreed(.{ .name = "template content", .markup = "<template id=o><b></b></template>", .read = "y.content.firstChild.localName === 'b' ? 'read' : 'no'" });
}

test "a shadow root the world's script attached to an element only it wrapped is freed with its tree once the world drops it" {
    try expectFreed(.{ .name = "attachShadow", .markup = "<div id=o></div>", .read = "y.attachShadow({mode: 'open'}).host === y ? 'read' : 'no'" });
}

test "a TreeWalker the world's script made over a node only it wrapped is freed with the tree once the world drops both" {
    try expectFreed(.{ .name = "TreeWalker", .markup = "<div id=o><b></b></div>", .read = "w = x.createTreeWalker(y); w.firstChild() ? 'read' : 'no'" });
}

test "a NodeIterator the world's script made over a node only it wrapped is freed with the tree once the world drops both" {
    try expectFreed(.{ .name = "NodeIterator", .markup = "<div id=o><b></b></div>", .read = "w = x.createNodeIterator(y); w.nextNode() ? 'read' : 'no'" });
}

test "an event the world's script dispatched at a node only it wrapped is freed with the tree once the world drops both" {
    try expectFreed(.{ .name = "Event target", .markup = "<div id=o></div>", .read = "w = new Event('t'); y.dispatchEvent(w); w.target === y ? 'read' : 'no'" });
}

test "a ToggleEvent the world's script made with a source only it wrapped is freed with the tree once the world drops both" {
    try expectFreed(.{ .name = "ToggleEvent source", .markup = "<div id=o></div>", .read = "w = new ToggleEvent('t', {source: y}); w.source === y ? 'read' : 'no'" });
}

test "a Range the world's script set in a node only it wrapped is freed with the tree once the world drops both" {
    try expectFreed(.{ .name = "Range", .markup = "<div id=o></div>", .read = "w = x.createRange(); w.setStart(y, 0); w.startContainer === y ? 'read' : 'no'" });
}

// ============================================================================
// The world's script closes a cycle through its own wrappers
// ============================================================================

test "a TreeWalker the world's script keeps on its own root (an expando) is freed with the tree once the world drops it" {
    try expectFreed(.{ .name = "TreeWalker on its root", .markup = "<div id=o><b></b></div>", .read = "y.walker = x.createTreeWalker(y); y.walker.firstChild() ? 'read' : 'no'" });
}

test "an event the world's script keeps on its own target (an expando) is freed with the tree once the world drops it" {
    try expectFreed(.{ .name = "Event on its target", .markup = "<div id=o></div>", .read = "y.ev = new Event('t'); y.dispatchEvent(y.ev); y.ev.target === y ? 'read' : 'no'" });
}

test "an event the world's script keeps in a listener on its own target is freed with the tree once the world drops it" {
    try expectFreed(.{ .name = "Event in a listener", .markup = "<div id=o></div>", .read = "(function () { const e = new Event('t'); y.addEventListener('u', () => e); y.dispatchEvent(e); return e.target === y ? 'read' : 'no'; })()" });
}

test "a ToggleEvent the world's script made with its source and keeps on that source (an expando) is freed with the tree once the world drops it" {
    try expectFreed(.{ .name = "ToggleEvent on its source", .markup = "<div id=o></div>", .read = "y.ev = new ToggleEvent('t', {source: y}); y.ev.source === y ? 'read' : 'no'" });
}

test "a CustomEvent whose detail is the node the world's script keeps it on is freed with the tree once the world drops it" {
    try expectFreed(.{ .name = "CustomEvent detail on its node", .markup = "<div id=o></div>", .read = "y.ev = new CustomEvent('t', {detail: y}); y.ev.detail === y ? 'read' : 'no'" });
}

// ============================================================================
// The main world first, a world later: an owner the main world wrapped and
// traced a child from, kept by a world's wrapper once the main world drops
// it - the edge hangs on the main world's wrapper alone
// ============================================================================

test "an event the main world dispatched still has its clipboardData for an isolated world's listener that kept it once the main world drops it" {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        try page.expectMain("globalThis.t = new Document().createElement('div'); 'made'", "made");
        try page.giveToWorld("t", try Page.instanceIn(page.realm, "t"));
        try page.expectWorld("t.addEventListener('probe', (e) => { globalThis.saved = e; }); 'listening'", "listening");
        try page.expectMain("t.dispatchEvent(new ClipboardEvent('probe', {clipboardData: new DataTransfer()})); 'dispatched'", "dispatched");
        try page.expectWorld("saved.type", "probe");
        try page.collect();
        try page.collect();
        try page.expectWorld("saved.clipboardData !== null && saved.clipboardData === saved.clipboardData ? 'kept' : 'lost'", "kept");
        try page.expectWorld("saved = null; t = null; 'dropped'", "dropped");
        try page.expectMain("t = null; 'dropped'", "dropped");
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}
