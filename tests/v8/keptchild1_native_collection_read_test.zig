//! A live collection read natively for a node no script wrapped (lane
//! keptchild1, GitHub #83; [ruling keptchild1-2], [ruling keptchild1-3]).
//!
//! A live collection - a node's childNodes NodeList, an element's children
//! HTMLCollection, a labelable element's labels NodeList - holds its root by
//! a counted reference (dom.node_holds.MemberHold, its `root_hold`), released
//! only by its own destructor. The owner kept its collection by an edge
//! (engine.traceChild); an owner script never wrapped has no wrapper to hang
//! it on, so the edge waited in its realm's wrapper cache holding the
//! collection's wrapper STRONGLY until the owner was wrapped or its teardown
//! ended it - and the collection's hold kept that teardown from ever coming.
//! A native read (dom/accessibility.zig naming a control: its labels, a
//! select's selected options) left the owner, its node document and that
//! document's tree alive until the realm ended, with no failure needed.
//!
//! WebKit's model, now Crane's: the owner's cache of a collection is weak,
//! the collection's own wrapper owns it, and only script's reads tie it to
//! the owner (JSNodeListOwner::isReachableFromOpaqueRoots; NodeListsNodeData's
//! weak caches). dom/accessibility.zig reads what those collections list from
//! the tree instead of acquiring them.
//!
//! Also here: a labels list whose first wrap failed (out of memory, ruling
//! traceerr1-4) is freed, not left holding its input (queue 116).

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
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null });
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

/// An input in a document of its own (the document and its tree are what a
/// live collection of the input keeps).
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

test "class B's edge: an unwrapped live collection keeps its root's whole tree until the collection itself is freed" {
    // What a cached childNodes list no wrapper reaches does, made directly:
    // the list holds its root by a counted reference
    // (dom.node_holds.MemberHold), and only its destructor lets it go.
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        try warmUp(page, "childNodes");
        const before = page.live();
        try page.expect(make_owner, "made");
        const owner = try page.instance("fx");
        const list = try interfaces.NodeList.init(runtime.allocatorOf(owner), owner.ctx);
        try dom.node_lists.childNodes(list, owner);
        try testing.expect(!protocol.hasWrapper(list));
        // Script lets go of the element: its wrapper is collected, and the
        // list's hold keeps the element, its node document and that
        // document's tree.
        try page.expect("globalThis.fx = null; 'dropped'", "dropped");
        try page.collect();
        const kept = page.live();
        std.debug.print("class B's edge: platform objects {d} -> {d} with an unwrapped childNodes list alive after its root's wrapper was collected\n", .{ before, kept });
        // The list, the input, its node document and that document's tree.
        try testing.expect(kept > before + 2);
        // The list's destructor ends the hold: the tree is garbage again.
        runtime.gc.releaseOwned(list);
        try page.collect();
        try testing.expectEqual(before, page.live());
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

// ============================================================================
// A NATIVE read of a collection on a node script never wrapped - no failure
// ============================================================================

/// A collection a node's getter makes, read natively: what Crane's own code
/// does (dom/accessibility.zig reads an input's `labels` to name it).
const NativeRead = struct {
    owner: *runtime.Instance,
    which: Which,
    failure: ?anyerror = null,

    const Which = enum { childNodes, children, labels };

    fn steps(data: ?*anyopaque) void {
        const self: *NativeRead = @ptrCast(@alignCast(data.?));
        self.read() catch |err| {
            self.failure = err;
        };
    }

    fn read(self: *NativeRead) !void {
        switch (self.which) {
            .childNodes => _ = try interfaces.Node.get_childNodes(self.owner),
            .children => _ = try interfaces.Element.get_children(self.owner),
            .labels => _ = try interfaces.HTMLInputElement.get_labels(self.owner),
        }
    }
};

/// A document of its own whose input script never wraps (only the document
/// and its body are wrapped, by the script that fills it).
const make_unwrapped_input = "globalThis.d = new Document().implementation.createHTMLDocument('t'); d.body.innerHTML = '<label for=i>x</label><input id=i>'; 'made'";

/// The input of `make_unwrapped_input`'s document, found natively: no wrapper
/// is made for it.
fn unwrappedInput(page: Page) !*runtime.Instance {
    const document = try page.instance("d");
    const input = (try interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned("i"))) orelse return error.NoInput;
    try testing.expect(!protocol.hasWrapper(input));
    return input;
}

/// `which` read natively on an input no script wrapped, with memory to
/// spare; then its document is dropped and collected. Everything goes.
fn expectNativeReadFreed(comptime which: NativeRead.Which, comptime script_read: []const u8) !void {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        // Every template the read needs, made by a script read first.
        try page.expect(make_unwrapped_input, "made");
        try page.expect("void d.getElementById('i')." ++ script_read ++ "; globalThis.d = null; 'dropped'", "dropped");
        try page.collect();
        const before = page.live();
        // The fixture alone leaves nothing.
        try page.expect(make_unwrapped_input, "made");
        _ = try unwrappedInput(page);
        try page.expect("globalThis.d = null; 'dropped'", "dropped");
        try page.collect();
        try testing.expectEqual(before, page.live());
        // The native read, then the same drop.
        try page.expect(make_unwrapped_input, "made");
        var native: NativeRead = .{ .owner = try unwrappedInput(page), .which = which };
        try protocol.runInRealm(page.realm, NativeRead.steps, &native);
        try testing.expectEqual(@as(?anyerror, null), native.failure);
        try page.expect("globalThis.d = null; 'dropped'", "dropped");
        try page.collect();
        const after = page.live();
        if (after != before) std.debug.print("native {s} on an unwrapped input: platform objects {d} -> {d} after its document was dropped and collected\n", .{ @tagName(which), before, after });
        try testing.expectEqual(before, after);
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

test "a native read of childNodes on a node no script wrapped is freed with its tree" {
    try expectNativeReadFreed(.childNodes, "childNodes");
}

test "a native read of children on an element no script wrapped is freed with its tree" {
    try expectNativeReadFreed(.children, "children");
}

test "a native read of labels on an input no script wrapped (dom/accessibility.zig's) is freed with its tree" {
    try expectNativeReadFreed(.labels, "labels");
}

// ============================================================================
// Kept children of impls' own caches whose first wrap fails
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

test "an input's labels whose first wrap failed is freed, not left holding its input (form_associated.LabelsCache)" {
    try expectFailedFirstReadFreed(make_owner, "labels");
}

/// `which` read natively on the unwrapped input of a document script keeps,
/// then a full collection, then read natively again: the collection no script
/// saw was freed by its own wrapper's end, and its owner's cache let it go -
/// the second read makes another, never a freed one.
fn expectNativeReadAfterCollection(comptime which: NativeRead.Which) !void {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        try page.expect(make_unwrapped_input, "made");
        const input = try unwrappedInput(page);
        for (0..3) |_| {
            var native: NativeRead = .{ .owner = input, .which = which };
            try protocol.runInRealm(page.realm, NativeRead.steps, &native);
            try testing.expectEqual(@as(?anyerror, null), native.failure);
            try page.collect();
        }
        try testing.expect(!protocol.hasWrapper(input));
        // And script, given the input now, reads the list the element keeps.
        try page.expect("globalThis.e = d.getElementById('i'); e." ++ @tagName(which) ++ ".mark = 1; 'marked'", "marked");
        try page.collect();
        try page.expect("e." ++ @tagName(which) ++ ".mark === 1 && e." ++ @tagName(which) ++ " === e." ++ @tagName(which) ++ " ? 'same' : 'not same'", "same");
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

test "a native read of childNodes made for an unwrapped node and freed by a collection is made again, never read freed; script then keeps its own" {
    try expectNativeReadAfterCollection(.childNodes);
}

test "a native read of children made for an unwrapped element and freed by a collection is made again, never read freed; script then keeps its own" {
    try expectNativeReadAfterCollection(.children);
}

test "a native read of labels made for an unwrapped input and freed by a collection is made again, never read freed; script then keeps its own" {
    try expectNativeReadAfterCollection(.labels);
}

// ============================================================================
// dom/accessibility.zig: a name computed natively reads no collection
// ============================================================================

/// An accessible name computed natively (dom.accessibility.computedName), as
/// the accessibility tree, CDP's Accessibility domain, the MCP snapshot and
/// WebDriver's computed label compute one.
const NativeName = struct {
    node: *runtime.Instance,
    name: ?[]u8 = null,
    failure: ?anyerror = null,

    fn notFocusable(_: *runtime.Instance) bool {
        return false;
    }

    fn steps(data: ?*anyopaque) void {
        const self: *NativeName = @ptrCast(@alignCast(data.?));
        self.name = dom.accessibility.computedName(testing.allocator, self.node, .{ .is_focusable = &notFocusable }) catch |err| {
            self.failure = err;
            return;
        };
    }
};

/// An input named by a label that embeds a select (AccName 2C: an embedded
/// combobox gives its value - the select's selected options), in a document
/// of its own; script wraps neither the select nor the input.
const make_labelled_select = "globalThis.d = new Document().implementation.createHTMLDocument('t'); d.body.innerHTML = '<label for=i>Color <select><option>Red</option><option selected>Blue</option></select></label><input id=i>'; 'made'";

test "a native accessible name through a select no script wrapped (its selected options, its input's labels) leaves no tree behind" {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        // Every template a script read of the same members makes.
        try page.expect(make_labelled_select, "made");
        try page.expect("void d.getElementById('i').labels; void d.querySelector('select').selectedOptions; globalThis.d = null; 'dropped'", "dropped");
        try page.collect();
        const before = page.live();
        try page.expect(make_labelled_select, "made");
        var native: NativeName = .{ .node = try unwrappedInput(page) };
        try protocol.runInRealm(page.realm, NativeName.steps, &native);
        try testing.expectEqual(@as(?anyerror, null), native.failure);
        const name = native.name.?;
        defer testing.allocator.free(name);
        try testing.expectEqualStrings("Color Blue", name);
        try page.expect("globalThis.d = null; 'dropped'", "dropped");
        try page.collect();
        const after = page.live();
        if (after != before) std.debug.print("native accessible name through an unwrapped select: platform objects {d} -> {d} after its document was dropped and collected\n", .{ before, after });
        try testing.expectEqual(before, after);
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

// ============================================================================
// KNOWN GAP: an owner wrapped only in an isolated world
// ============================================================================

/// `source` in `realm`, completing with `expected`.
fn expectIn(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
    var reports: Reports = .{};
    const got = try protocol.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, reports.reporter());
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

test "KNOWN GAP (isolated worlds, [ruling keptchild1-3] (b)): a native read of childNodes on a node wrapped only in an isolated world still keeps its tree" {
    // engine.hasWrapper answers for every world, but the owner's edge hangs on
    // its RELEVANT realm's wrapper: an owner only an isolated world wrapped
    // (a CDP or MCP script in Page.createIsolatedWorld's world) is wrapped
    // for dom.same_object_cache `keepCollection` and unwrapped for
    // engine.traceChild, which then holds the list strongly - the cycle this
    // lane removed for unwrapped owners. Main queued the fix as its own item:
    // a protocol operation that answers whether the owner has a wrapper in
    // the world the edge hangs on. This pins the gap: when it closes, this
    // test fails - turn it into one that expects nothing to stay.
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        const world = try protocol.createWorldRealm(page.realm, &.{ .world = 1, .name = "__keptchild1__" });
        const make = "globalThis.x = new Document().implementation.createHTMLDocument('t'); x.body.innerHTML = '<input id=i>'; globalThis.y = x.getElementById('i'); 'made'";
        // Every template both realms' reads make.
        try warmUp(page, "childNodes");
        try expectIn(world, make, "made");
        try expectIn(world, "void y.childNodes; x = null; y = null; 'dropped'", "dropped");
        try page.collect();
        const before = page.live();
        try expectIn(world, make, "made");
        const input = blk: {
            var reports: Reports = .{};
            const held = try protocol.evaluateClassicScript(world, .{ .utf8 = "y" }, "", null, reports.reporter());
            defer held.release();
            break :blk protocol.convertToPlatformObject(world, held.value) orelse return error.NotAPlatformObject;
        };
        try testing.expect(protocol.hasWrapper(input));
        var native: NativeRead = .{ .owner = input, .which = .childNodes };
        try protocol.runInRealm(page.realm, NativeRead.steps, &native);
        try testing.expectEqual(@as(?anyerror, null), native.failure);
        try expectIn(world, "x = null; y = null; 'dropped'", "dropped");
        try page.collect();
        const after = page.live();
        std.debug.print("known gap: a native childNodes read on a node only an isolated world wrapped: platform objects {d} -> {d} after its document was dropped and collected\n", .{ before, after });
        try testing.expect(after > before);
    }
}

// ============================================================================
// Collections an impl keeps, or the generated cache alone keeps, read natively
// ============================================================================

/// Where a case's owner is, from the element with id "o" in its document.
const Reach = enum {
    /// The element itself.
    element,
    /// Its template contents (a DocumentFragment the parser made).
    template_content,
    /// Its template contents' owner document (an inert Document).
    template_content_document,
};

/// A collection read natively on an owner no script wrapped: an impl's own
/// cache (a select's options, a form's elements, a table's rows) or the
/// generated [SameObject] cache alone (a fragment's children, a document's
/// anchors, a map's areas, a datalist's options).
const Case = struct {
    /// The body markup; its owner element has id "o".
    markup: []const u8,
    reach: Reach = .element,
    /// The same member read by script on the owner (wraps it): for the
    /// templates the measured read needs.
    script_read: []const u8,
    read: *const fn (*runtime.Instance) anyerror!void,
};

const Reads = struct {
    fn selectOptions(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.HTMLSelectElement.get_options(o);
    }
    fn selectedOptions(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.HTMLSelectElement.get_selectedOptions(o);
    }
    fn formElements(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.HTMLFormElement.get_elements(o);
    }
    fn fieldsetElements(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.HTMLFieldSetElement.get_elements(o);
    }
    fn tableRows(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.HTMLTableElement.get_rows(o);
    }
    fn tableBodies(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.HTMLTableElement.get_tBodies(o);
    }
    fn sectionRows(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.HTMLTableSectionElement.get_rows(o);
    }
    fn rowCells(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.HTMLTableRowElement.get_cells(o);
    }
    fn fragmentChildren(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.DocumentFragment.get_children(o);
    }
    fn documentAnchors(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.Document.get_anchors(o);
    }
    fn mapAreas(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.HTMLMapElement.get_areas(o);
    }
    fn datalistOptions(o: *runtime.Instance) anyerror!void {
        _ = try interfaces.HTMLDataListElement.get_options(o);
    }
};

const CaseRead = struct {
    owner: *runtime.Instance,
    read: *const fn (*runtime.Instance) anyerror!void,
    failure: ?anyerror = null,

    fn steps(data: ?*anyopaque) void {
        const self: *CaseRead = @ptrCast(@alignCast(data.?));
        self.read(self.owner) catch |err| {
            self.failure = err;
        };
    }
};

fn makeCase(comptime case: Case) []const u8 {
    return "globalThis.d = new Document().implementation.createHTMLDocument('t'); d.body.innerHTML = '" ++ case.markup ++ "'; 'made'";
}

/// The case's owner, found natively: no wrapper is made for it.
fn caseOwner(page: Page, comptime reach: Reach) !*runtime.Instance {
    const document = try page.instance("d");
    const element = (try interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned("o"))) orelse return error.NoOwner;
    const owner = switch (reach) {
        .element => element,
        .template_content => try interfaces.HTMLTemplateElement.get_content(element),
        .template_content_document => (try interfaces.Node.get_ownerDocument(try interfaces.HTMLTemplateElement.get_content(element))) orelse return error.NoOwner,
    };
    try testing.expect(!protocol.hasWrapper(owner));
    return owner;
}

fn expectCaseFreed(comptime case: Case, comptime label: []const u8) !void {
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        try page.expect(makeCase(case), "made");
        try page.expect("void d.getElementById('o')" ++ case.script_read ++ "; globalThis.d = null; 'dropped'", "dropped");
        try page.collect();
        const before = page.live();
        // The fixture alone leaves nothing.
        try page.expect(makeCase(case), "made");
        _ = try caseOwner(page, case.reach);
        try page.expect("globalThis.d = null; 'dropped'", "dropped");
        try page.collect();
        try testing.expectEqual(before, page.live());
        // The native read, then the same drop.
        try page.expect(makeCase(case), "made");
        var native: CaseRead = .{ .owner = try caseOwner(page, case.reach), .read = case.read };
        try protocol.runInRealm(page.realm, CaseRead.steps, &native);
        try testing.expectEqual(@as(?anyerror, null), native.failure);
        try page.expect("globalThis.d = null; 'dropped'", "dropped");
        try page.collect();
        const after = page.live();
        if (after != before) std.debug.print("native {s} on an unwrapped owner: platform objects {d} -> {d} after its document was dropped and collected\n", .{ label, before, after });
        try testing.expectEqual(before, after);
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

test "a native read of a select's options on a select no script wrapped is freed with its tree (an impl's cache)" {
    try expectCaseFreed(.{ .markup = "<select id=o><option>a</option><option selected>b</option></select>", .script_read = ".options", .read = Reads.selectOptions }, "select.options");
}

test "a native read of a select's selectedOptions on a select no script wrapped is freed with its tree (an impl's cache)" {
    try expectCaseFreed(.{ .markup = "<select id=o><option>a</option><option selected>b</option></select>", .script_read = ".selectedOptions", .read = Reads.selectedOptions }, "select.selectedOptions");
}

test "a native read of a form's elements on a form no script wrapped is freed with its tree (an impl's cache)" {
    try expectCaseFreed(.{ .markup = "<form id=o><input name=a></form>", .script_read = ".elements", .read = Reads.formElements }, "form.elements");
}

test "a native read of a fieldset's elements on a fieldset no script wrapped is freed with its tree (an impl's cache)" {
    try expectCaseFreed(.{ .markup = "<fieldset id=o><input name=a></fieldset>", .script_read = ".elements", .read = Reads.fieldsetElements }, "fieldset.elements");
}

test "a native read of a table's rows and tBodies, a section's rows and a row's cells on owners no script wrapped is freed with its tree (tables.Collection)" {
    try expectCaseFreed(.{ .markup = "<table id=o><tbody><tr><td>x</td></tr></tbody></table>", .script_read = ".rows", .read = Reads.tableRows }, "table.rows");
    try expectCaseFreed(.{ .markup = "<table id=o><tbody><tr><td>x</td></tr></tbody></table>", .script_read = ".tBodies", .read = Reads.tableBodies }, "table.tBodies");
    try expectCaseFreed(.{ .markup = "<table><tbody id=o><tr><td>x</td></tr></tbody></table>", .script_read = ".rows", .read = Reads.sectionRows }, "tbody.rows");
    try expectCaseFreed(.{ .markup = "<table><tbody><tr id=o><td>x</td></tr></tbody></table>", .script_read = ".cells", .read = Reads.rowCells }, "tr.cells");
}

test "a native read of a fragment's children on template contents no script wrapped is freed with its tree (the generated cache alone)" {
    try expectCaseFreed(.{ .markup = "<template id=o><p>x</p></template>", .reach = .template_content, .script_read = ".content.children", .read = Reads.fragmentChildren }, "DocumentFragment.children");
}

test "a native read of a document's anchors on an inert document no script wrapped is freed with its tree (the generated cache alone)" {
    try expectCaseFreed(.{ .markup = "<template id=o><a name=x>x</a></template>", .reach = .template_content_document, .script_read = ".content.ownerDocument.anchors", .read = Reads.documentAnchors }, "Document.anchors");
}

test "a native read of a map's areas and a datalist's options on owners no script wrapped is freed with its tree (the generated cache alone)" {
    try expectCaseFreed(.{ .markup = "<map id=o><area href=x></map>", .script_read = ".areas", .read = Reads.mapAreas }, "map.areas");
    try expectCaseFreed(.{ .markup = "<datalist id=o><option>a</option></datalist>", .script_read = ".options", .read = Reads.datalistOptions }, "datalist.options");
}
