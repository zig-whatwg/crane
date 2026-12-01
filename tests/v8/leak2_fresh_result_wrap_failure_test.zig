//! A fresh platform object an operation or a getter returns, whose wrap
//! fails, is freed by the binding - it is the binding's alone (lane leak2,
//! queue 107; [ruling leak2-5]: freshness is DECLARED, never inferred - an
//! allowlist whose default is keep).
//!
//! traceerr1 made a wrap its realm's cache could not record the member's
//! OutOfMemory (ruling traceerr1-4), never undefined. What the member made
//! for that result was then owned by no one: not wrapped, kept by nothing,
//! freed by nothing - a leak, one instance per failed call, until its
//! Browser ended. It cannot be inferred from the wrap state:
//! engine.provablyUnwrapped is just as true of a child its owner keeps and
//! script has not read yet (a [SameObject] attribute's first read), and
//! freeing that would free it under its owner. The binding frees a result
//! only when the member is declared to return a new object: WebIDL's
//! [NewObject] ("a reference to a newly created object must always be
//! returned"), or an attribute in codegen's fresh-results list (IDL cannot
//! mark an attribute [NewObject]).
//!
//! The cache's inserts are made to fail as traceerr1_unchecked_wrap_test.zig
//! makes them: every allocation of the realm cache's allocator, its free
//! records set aside. The sweep at the end reads every accessor of a set of
//! constructible objects with its wraps failing and names each one that left
//! a platform object owned by nothing: today none is a fresh result, and the
//! kept children it finds are pinned as a known list that only goes down
//! ([ruling leak2-6]).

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

/// Counts what the realm reports. The sweep calls into objects it does not
/// know, so a report there is counted, not failed on.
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

const Page = struct {
    agent: *protocol.Agent,
    realm: runtime.Context,

    /// A page in the standalone runtime's scope.
    fn open() !Page {
        return openIn(null);
    }

    /// A page whose platform objects are `scope`'s (null: the standalone
    /// runtime's).
    fn openIn(scope: ?*runtime.BrowserScope) !Page {
        test_process.start();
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
        return .{ .agent = agent, .realm = realm };
    }

    fn close(self: Page) void {
        protocol.destroyWindowRealm(self.realm, .global_detached);
        protocol.destroyAgent(self.agent);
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

    /// `source` run with the realm cache's inserts failing; what it
    /// completes with, OWNED.
    fn underFailure(self: Page, source: []const u8) ![]u8 {
        var inserts: FailingInserts = undefined;
        inserts.start(self);
        defer inserts.restore();
        return self.string(source);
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

/// The platform objects in the standalone runtime's slab, which the test's
/// realm (no Browser) makes its objects in.
fn liveSlots() usize {
    const scope = runtime.BrowserScope.standalone() orelse return 0;
    return scope.slab.stats().currently_allocated;
}

const rounds = 16;

/// Three [NewObject] operations, each called `rounds` times with every wrap
/// failing: each call makes a new platform object and throws. An instance
/// operation of each kind of owner and a static one: DOMMatrixReadOnly's
/// transformPoint (a DOMPoint), DOMQuad's getBounds (a DOMRect), DOMMatrix's
/// static fromMatrix (a DOMMatrix).
const new_object_calls = std.fmt.comptimePrint(
    \\(() => {{
    \\  let thrown = 0;
    \\  for (let i = 0; i < {d}; i++) {{
    \\    try {{ m.transformPoint({{ x: i }}); }} catch (e) {{ thrown++; }}
    \\    try {{ q.getBounds(); }} catch (e) {{ thrown++; }}
    \\    try {{ DOMMatrix.fromMatrix(m); }} catch (e) {{ thrown++; }}
    \\  }}
    \\  return String(thrown);
    \\}})()
, .{rounds});

test "a [NewObject] operation's result whose wrap failed is freed, not left owned by nothing" {
    const page = try Page.open();
    defer page.close();
    try page.expect("globalThis.m = new DOMMatrix([1, 2, 3, 4, 5, 6]); globalThis.q = new DOMQuad({ x: 1 }, { x: 2 }, { y: 3 }, { y: 4 }); 'made'", "made");
    // Once to warm up (what a first call makes for good), then measured.
    const warm = try page.underFailure(new_object_calls);
    testing.allocator.free(warm);
    try page.collect();
    const before = liveSlots();
    const got = try page.underFailure(new_object_calls);
    defer testing.allocator.free(got);
    // Every call threw: no wrapper could be recorded for its result.
    try testing.expectEqualStrings(std.fmt.comptimePrint("{d}", .{3 * rounds}), got);
    try page.collect();
    const after = liveSlots();
    if (after != before) std.debug.print("{d} failed [NewObject] results: platform objects {d} -> {d}\n", .{ 3 * rounds, before, after });
    try testing.expectEqual(before, after);
    // And the operations work again with memory.
    try page.expect("m.transformPoint({ x: 1 }) instanceof DOMPoint && q.getBounds() instanceof DOMRect && DOMMatrix.fromMatrix(m).a === 1 ? 'ok' : 'no'", "ok");
}

test "a kept child its getter returns unwrapped is not the binding's to free: after a failed read it is still its owner's" {
    const page = try Page.open();
    defer page.close();
    // A rule script holds; its `style` ([SameObject]) is made on its first
    // read and kept by the rule - as unwrapped, when its wrap fails, as a
    // fresh result is.
    try page.expect(
        \\const doc = new Document().implementation.createHTMLDocument("");
        \\const style = doc.createElement("style");
        \\style.textContent = "a { color: red }";
        \\doc.head.appendChild(style);
        \\globalThis.rule = style.sheet.cssRules[0];
        \\rule.constructor.name
    , "CSSStyleRule");
    const read = try page.underFailure("(() => { try { rule.style; return 'read'; } catch (e) { return 'threw'; } })()");
    defer testing.allocator.free(read);
    try testing.expectEqualStrings("threw", read);
    try page.collect();
    // The rule's own object, wrapped now: the same on every read.
    try page.expect("rule.style === rule.style && rule.style.color === 'red' ? 'same' : 'not same'", "same");
}

/// Constructible objects the sweep reads every accessor of.
const fixtures =
    \\[() => new DOMMatrix([1, 2, 3, 4, 5, 6]), () => new DOMPoint(1, 2), () => new DOMRect(1, 2, 3, 4),
    \\ () => new DOMQuad(), () => new Headers({ a: '1' }), () => new URLSearchParams('a=1'),
    \\ () => new URL('https://example.test/p?a=1#h'), () => new AbortController(), () => new TextEncoder(),
    \\ () => new TextDecoder(), () => new Blob(['x']), () => new FormData(), () => new Request('https://example.test/'),
    \\ () => new Response('x'), () => new ReadableStream(), () => new WritableStream(), () => new TransformStream(),
    \\ () => new CompressionStream('gzip'), () => new TextDecoderStream(), () => new Event('x'),
    \\ () => new CustomEvent('x', { detail: 1 }), () => new MessageChannel(), () => new EventTarget(),
    \\ () => new DOMException('m', 'AbortError'), () => new ByteLengthQueuingStrategy({ highWaterMark: 1 }),
    \\ () => new CountQueuingStrategy({ highWaterMark: 1 }), () => AbortSignal.abort(),
    \\ () => new File(['x'], 'f'), () => new ProgressEvent('x'), () => new MessageEvent('x', { data: 1 }),
    \\ () => new ErrorEvent('x'), () => new PromiseRejectionEvent('x', { promise: Promise.resolve() }),
    \\ () => new TextEncoderStream(), () => new DecompressionStream('gzip'),
    \\ () => new Document().implementation.createHTMLDocument('t'),
    \\ () => new Document().implementation.createHTMLDocument('t').createElement('input'),
    \\ () => new Document().implementation.createHTMLDocument('t').createElement('form'),
    \\ () => new Document().implementation.createHTMLDocument('t').createElement('select'),
    \\ () => new Document().implementation.createHTMLDocument('t').createElement('table'),
    \\ () => new Document().implementation.createHTMLDocument('t').createRange(),
    \\ () => new Range(), () => ((d) => new StaticRange({ startContainer: d, startOffset: 0, endContainer: d, endOffset: 0 }))(new Document())]
;

/// What a kept child whose first read's wrap failed leaves behind.
const KeptChildClass = enum {
    /// The child outlives its owner: one object.
    a_child_outlives_owner,
    /// The whole tree stays: the owner and its node document with it.
    b_whole_tree_stays,
};

/// The accessors the sweep finds leaving objects owned by nobody today, none
/// of them a fresh result: each is a [SameObject] or cached child whose FIRST
/// read's wrap failed, which its owner keeps though script never got it, and
/// whose owner's teardown then never frees it ([ruling leak2-6]: the
/// kept-child class is a queue item and an issue of its own; this lane's
/// binding never touches these - the default-keep control above). Keyed
/// `<the fixture's constructor>.<attribute>`. It only goes down: a key no
/// longer leaking fails the sweep until it is removed here.
const known_kept_child_leaks = [_]struct { []const u8, KeptChildClass }{
    .{ "DOMQuad.p1", .a_child_outlives_owner },
    .{ "DOMQuad.p2", .a_child_outlives_owner },
    .{ "DOMQuad.p3", .a_child_outlives_owner },
    .{ "DOMQuad.p4", .a_child_outlives_owner },
    .{ "Document.implementation", .a_child_outlives_owner },
    .{ "Document.applets", .a_child_outlives_owner },
    .{ "Document.anchors", .b_whole_tree_stays },
    .{ "Document.childNodes", .b_whole_tree_stays },
    .{ "Document.children", .b_whole_tree_stays },
    .{ "Document.embeds", .b_whole_tree_stays },
    .{ "Document.forms", .b_whole_tree_stays },
    .{ "Document.images", .b_whole_tree_stays },
    .{ "Document.links", .b_whole_tree_stays },
    .{ "Document.plugins", .b_whole_tree_stays },
    .{ "Document.scripts", .b_whole_tree_stays },
    .{ "HTMLInputElement.attributeStyleMap", .a_child_outlives_owner },
    .{ "HTMLInputElement.classList", .a_child_outlives_owner },
    .{ "HTMLInputElement.dataset", .a_child_outlives_owner },
    .{ "HTMLInputElement.part", .a_child_outlives_owner },
    .{ "HTMLInputElement.childNodes", .b_whole_tree_stays },
    .{ "HTMLInputElement.children", .b_whole_tree_stays },
    .{ "HTMLInputElement.labels", .b_whole_tree_stays },
    .{ "HTMLFormElement.attributeStyleMap", .a_child_outlives_owner },
    .{ "HTMLFormElement.classList", .a_child_outlives_owner },
    .{ "HTMLFormElement.dataset", .a_child_outlives_owner },
    .{ "HTMLFormElement.part", .a_child_outlives_owner },
    .{ "HTMLFormElement.relList", .a_child_outlives_owner },
    .{ "HTMLFormElement.childNodes", .b_whole_tree_stays },
    .{ "HTMLFormElement.children", .b_whole_tree_stays },
    .{ "HTMLSelectElement.attributeStyleMap", .a_child_outlives_owner },
    .{ "HTMLSelectElement.classList", .a_child_outlives_owner },
    .{ "HTMLSelectElement.dataset", .a_child_outlives_owner },
    .{ "HTMLSelectElement.part", .a_child_outlives_owner },
    .{ "HTMLSelectElement.childNodes", .b_whole_tree_stays },
    .{ "HTMLSelectElement.children", .b_whole_tree_stays },
    .{ "HTMLSelectElement.labels", .b_whole_tree_stays },
    .{ "HTMLTableElement.attributeStyleMap", .a_child_outlives_owner },
    .{ "HTMLTableElement.classList", .a_child_outlives_owner },
    .{ "HTMLTableElement.dataset", .a_child_outlives_owner },
    .{ "HTMLTableElement.part", .a_child_outlives_owner },
    .{ "HTMLTableElement.childNodes", .b_whole_tree_stays },
    .{ "HTMLTableElement.children", .b_whole_tree_stays },
};

fn knownKeptChildLeak(key: []const u8) ?usize {
    for (known_kept_child_leaks, 0..) |known, i| {
        if (std.mem.eql(u8, known[0], key)) return i;
    }
    return null;
}

test "the sweep: every accessor of a constructible object, read with its wraps failing, leaves nothing owned by nobody but the known kept children" {
    // The known kept children leave objects behind by definition: in a
    // scope of the test's own, which takes their heap blocks' count at its
    // end instead of reporting them (`heap_leak_count_out`), so the process
    // the next test inherits is as this one found it.
    var leaked_heap_blocks: usize = 0;
    const scope = try std.heap.c_allocator.create(runtime.BrowserScope);
    scope.* = runtime.BrowserScope.init(std.heap.c_allocator);
    scope.heap_leak_count_out = &leaked_heap_blocks;
    defer {
        scope.deinit();
        std.heap.c_allocator.destroy(scope);
    }
    const page = try Page.openIn(scope);
    defer page.close();
    const live = struct {
        fn slots(of: *runtime.BrowserScope) usize {
            return of.slab.stats().currently_allocated;
        }
    }.slots;
    // "<fixture>:<its constructor>.<name>" for every accessor on each
    // fixture's prototype chain.
    const list = try page.string("globalThis.fixtures = " ++ fixtures ++
        \\;
        \\(() => {
        \\  const out = [];
        \\  fixtures.forEach((make, i) => {
        \\    let o;
        \\    try { o = make(); } catch (e) { return; }
        \\    for (let p = o; p && p !== Object.prototype; p = Object.getPrototypeOf(p))
        \\      for (const name of Object.getOwnPropertyNames(p)) {
        \\        const d = Object.getOwnPropertyDescriptor(p, name);
        \\        if (d && d.get && name !== '__proto__') out.push(i + ':' + o.constructor.name + '.' + name);
        \\      }
        \\  });
        \\  return [...new Set(out)].join('\n');
        \\})()
    );
    defer testing.allocator.free(list);
    var unknown: usize = 0;
    var wrong_class: usize = 0;
    var members: usize = 0;
    var seen: [known_kept_child_leaks.len]bool = @splat(false);
    var lines = std.mem.tokenizeScalar(u8, list, '\n');
    while (lines.next()) |entry| {
        const colon = std.mem.indexOfScalar(u8, entry, ':') orelse continue;
        const key = entry[colon + 1 ..];
        const dot = std.mem.lastIndexOfScalar(u8, key, '.') orelse continue;
        members += 1;
        // A fixture of its own, made, read with its wraps failing, dropped
        // and collected: what its owner keeps goes with it, what nobody owns
        // stays. Once to warm up, then measured from before it was made.
        const make = try std.fmt.allocPrint(testing.allocator, "globalThis.fx = fixtures[{s}](); 'made'", .{entry[0..colon]});
        defer testing.allocator.free(make);
        const read = try std.fmt.allocPrint(testing.allocator, "(() => {{ try {{ void fx['{s}']; }} catch (e) {{}} return 'read'; }})()", .{key[dot + 1 ..]});
        defer testing.allocator.free(read);
        var before: usize = 0;
        for (0..2) |pass| {
            if (pass == 1) before = live(scope);
            try page.expect(make, "made");
            const got = try page.underFailure(read);
            testing.allocator.free(got);
            try page.expect("globalThis.fx = null; 'dropped'", "dropped");
            try page.collect();
        }
        const after = live(scope);
        if (after <= before) continue;
        const left = after - before;
        const known = knownKeptChildLeak(key) orelse {
            unknown += 1;
            std.debug.print("sweep: {s} left {d} platform object(s) owned by nothing, and is not a known kept child\n", .{ key, left });
            continue;
        };
        seen[known] = true;
        const class: KeptChildClass = if (left == 1) .a_child_outlives_owner else .b_whole_tree_stays;
        if (class != known_kept_child_leaks[known][1]) {
            wrong_class += 1;
            std.debug.print("sweep: {s} left {d} platform object(s): class {s}, listed as {s}\n", .{ key, left, @tagName(class), @tagName(known_kept_child_leaks[known][1]) });
        }
    }
    var gone: usize = 0;
    for (known_kept_child_leaks, seen) |known, was_seen| {
        if (was_seen) continue;
        gone += 1;
        std.debug.print("sweep: {s} no longer leaks: remove it from known_kept_child_leaks\n", .{known[0]});
    }
    std.debug.print("sweep: {d} accessors read with their wraps failing; {d} known kept children still leak, {d} unknown leaks, {d} known no longer leak\n", .{ members, known_kept_child_leaks.len - gone, unknown, gone });
    try testing.expect(members > 1000);
    try testing.expectEqual(@as(usize, 0), unknown);
    try testing.expectEqual(@as(usize, 0), wrong_class);
    try testing.expectEqual(@as(usize, 0), gone);
}

test "the binding frees a fresh result only when nothing else may own it: a pending-activity keep or a wrapper leaves it" {
    const page = try Page.open();
    defer page.close();
    // DOMMatrix's interface built, so only the instances below move the count.
    try page.expect("new DOMMatrix(); 'ready'", "ready");
    try page.collect();
    const before = liveSlots();

    // Kept for a pending activity before any wrap (an IndexedDB request's
    // keep, AbortSignal.timeout's): its keeper's, not the binding's.
    const kept = try interfaces.DOMMatrix.init(page.realm.allocator, page.realm);
    try protocol.keepPlatformObjectAliveChecked(kept);
    v8.interface_mod.releaseFailedFreshResult(kept);
    try testing.expectEqual(before + 1, liveSlots());
    // The keep ended, nothing else owns it: freed whole.
    protocol.releasePlatformObject(kept);
    v8.interface_mod.releaseFailedFreshResult(kept);
    try testing.expectEqual(before, liveSlots());

    // Wrapped: its wrapper's, freed by its finalizer once script lets go.
    const wrapped = try interfaces.DOMMatrix.init(page.realm.allocator, page.realm);
    const held = try protocol.retainValue(page.realm, .{ .instance = wrapped });
    held.release();
    v8.interface_mod.releaseFailedFreshResult(wrapped);
    try testing.expectEqual(before + 1, liveSlots());
    try page.collect();
    try testing.expectEqual(before, liveSlots());
}
