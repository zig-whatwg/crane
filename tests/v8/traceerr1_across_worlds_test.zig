//! A platform object of one world reaching another world's script, whose
//! wrapper in that world could not be recorded, is an error - never a null
//! in its place (lane traceerr1, ruling traceerr1-4).
//!
//! protocol_worlds.acrossWorlds hands script of an isolated world a value of
//! another world as its own (engine section 4.2a; Blink's
//! WorldSafeV8Reference::GetAcrossWorld): a platform object becomes the
//! target world's wrapper of the same instance. When that wrapper could not
//! be recorded in the world realm's wrapper cache (OutOfMemory) it answered
//! null - the answer meant for a value no structured clone can carry - so
//! the world read a platform object as null: an attribute's value (a
//! CustomEvent's detail) and a page promise's value, settled into the
//! world's promise as null. Now the attribute's getter throws, and the
//! world's promise is rejected with an Error of the world's own that names
//! the cause. Blink's world wrapper has no failure path (DOMDataStore::
//! SetWrapper); Crane's bookkeeping reports its OutOfMemory (ruling
//! traceerr1-2).
//!
//! The world realm's cache inserts are made to fail as
//! tests/v8/flakes4_traced_child_wrap_failure_test.zig makes a realm's
//! fail: every allocation of its allocator, its free records set aside. The
//! page's own cache keeps working, so the page makes its objects and their
//! page wrappers as always.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const dom = @import("dom");
const test_process = @import("test_process.zig");
const v8 = @import("v8");

const Host = struct {
    fn window(r: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
        return interfaces.Window.init(testing.allocator, r) catch null;
    }
};

const Reports = struct {
    count: usize = 0,

    fn report(host: ?*anyopaque, info: *const engine.ErrorInfo) void {
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
        std.debug.print("reported: {s}\n", .{info.message});
    }
};

/// `source`'s completion value in `realm`, as a string (the caller frees it).
fn run(realm: runtime.Context, source: []const u8) ![]u8 {
    var reports: Reports = .{};
    const got = try engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = Reports.report, .host = &reports });
    errdefer testing.allocator.free(got);
    try testing.expectEqual(@as(usize, 0), reports.count);
    return got;
}

fn expect(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
    const got = try run(realm, source);
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, expected, got)) std.debug.print("{s}\n  -> {s}\n", .{ source, got });
    try testing.expectEqualStrings(expected, got);
}

/// A page shown by a top-level browsing context of a Browser scope of the
/// test's own, as tests/v8/isolated_worlds_test.zig makes it (its document
/// fully active, so a dispatch reaches every listener).
const Page = struct {
    own_runtime: test_process.OwnRuntime,
    browser: *runtime.BrowserScope,
    agent: *engine.Agent,
    realm: runtime.Context,
    context: *dom.browser_state.BrowsingContext,

    fn make() !Page {
        test_process.start();
        const own_runtime = test_process.OwnRuntime.begin(testing.allocator);
        errdefer own_runtime.end();
        const browser = try testing.allocator.create(runtime.BrowserScope);
        errdefer testing.allocator.destroy(browser);
        browser.* = runtime.BrowserScope.init(testing.allocator);
        errdefer browser.deinit();
        const hooks: *const engine.HostHooks = &.{};
        const agent = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = hooks, .allocator = testing.allocator });
        errdefer engine.destroyAgent(agent);
        const realm = try engine.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = testing.allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .browser_scope = browser,
            .create_global_object = Host.window,
        });
        errdefer engine.destroyWindowRealm(realm, .global_detached);
        const record = realm.getRealm() orelse return error.NoWindow;
        const window: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return error.NoWindow));
        const document = try interfaces.Document.init(testing.allocator, realm);
        try dom.document_internals.setDocumentType(document, .html);
        dom.window_globals.setDocument(window, document);
        dom.document_browsing_context.setWindow(document, window);
        const navigables = dom.browser_state.navigablesOf(realm) orelse return error.NoNavigables;
        const context = try dom.browser_state.BrowsingContext.initTopLevel(testing.allocator, navigables);
        errdefer context.releaseByOwner();
        context.setActiveDocument(document, window);
        try expect(realm, "document.appendChild(document.createElement('html')); document.documentElement.appendChild(document.createElement('body')); String(!!document.body)", "true");
        return .{ .own_runtime = own_runtime, .browser = browser, .agent = agent, .realm = realm, .context = context };
    }

    fn end(self: *Page) void {
        self.context.releaseByOwner();
        engine.destroyWindowRealm(self.realm, .global_detached);
        engine.destroyAgent(self.agent);
        self.browser.deinit();
        testing.allocator.destroy(self.browser);
        self.own_runtime.end();
    }

    fn world(self: *Page, id: engine.WorldId) !runtime.Context {
        return engine.createWorldRealm(self.realm, &.{ .world = id, .name = "__traceerr1_world__" });
    }
};

/// `realm`'s cache inserts fail until `restore`: its allocator fails every
/// allocation, and its free records are set aside so an insert must
/// allocate a chunk.
const FailingInserts = struct {
    cache: *v8.wrapper_cache_mod.WrapperCache,
    failing: std.testing.FailingAllocator,
    saved: std.mem.Allocator,
    spare: bool,

    fn start(self: *FailingInserts, realm: runtime.Context) void {
        self.cache = @ptrCast(@alignCast(realm.getV8WrapperCacheStorage().?));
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

test "a page's platform object a world could not wrap throws in the world's script, never reads as null" {
    var page = try Page.make();
    defer page.end();
    const world = try page.world(1);
    // The world keeps the event it heard, and reads its detail only on the
    // second dispatch: by then the event's and the body's world wrappers
    // exist, so the detail's is the only one the world must make.
    try expect(world,
        \\globalThis.heard = 0;
        \\globalThis.got = 'none';
        \\document.body.addEventListener('detail', (event) => {
        \\  globalThis.kept = event;
        \\  heard += 1;
        \\  if (heard < 2) return;
        \\  try { const d = event.detail; got = d === null ? 'null' : (d instanceof Headers ? 'headers' : typeof d); } catch (e) { got = 'threw'; }
        \\});
        \\'ok'
    , "ok");
    try expect(page.realm,
        \\globalThis.ev = new CustomEvent('detail', { detail: new Headers() });
        \\document.body.dispatchEvent(ev);
        \\'ok'
    , "ok");

    var inserts: FailingInserts = undefined;
    inserts.start(world);
    const dispatched = run(page.realm, "document.body.dispatchEvent(ev); 'ok'");
    inserts.restore();
    const ok = try dispatched;
    defer testing.allocator.free(ok);
    try testing.expectEqualStrings("ok", ok);

    const got = try run(world, "String(heard) + ':' + got");
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, got, "2:threw")) std.debug.print("the world read the page's Headers, which it could not wrap, as {s}\n", .{got});
    try testing.expectEqualStrings("2:threw", got);

    // With memory, the world reads its own wrapper of the page's Headers.
    try expect(world, "kept.detail instanceof Headers ? 'headers' : 'not headers'", "headers");
}

test "a page promise settled with a platform object a world could not wrap rejects the world's promise, never resolves it with null" {
    var page = try Page.make();
    defer page.end();
    const world = try page.world(1);
    try expect(world,
        \\globalThis.settled = 'pending';
        \\document.body.addEventListener('promise', (event) => {
        \\  event.detail.then(
        \\    (value) => { settled = value === null ? 'null' : (value instanceof Headers ? 'headers' : typeof value); },
        \\    (error) => { settled = 'rejected:' + (error instanceof Error) + ':' + error.message; });
        \\});
        \\'ok'
    , "ok");
    try expect(page.realm,
        \\globalThis.pending = new Promise((resolve) => { globalThis.resolvePending = resolve; });
        \\document.body.dispatchEvent(new CustomEvent('promise', { detail: pending }));
        \\globalThis.made = new Headers();
        \\'ok'
    , "ok");

    // The page's promise settles while the world cannot wrap: its value
    // reaches the world's promise across worlds then.
    var inserts: FailingInserts = undefined;
    inserts.start(world);
    const resolved = run(page.realm, "resolvePending(made); 'ok'");
    const first = engine.performMicrotaskCheckpoint(page.agent);
    const second = engine.performMicrotaskCheckpoint(page.agent);
    inserts.restore();
    const ok = try resolved;
    defer testing.allocator.free(ok);
    try first;
    try second;
    try testing.expectEqualStrings("ok", ok);

    const got = try run(world, "settled");
    defer testing.allocator.free(got);
    if (!std.mem.startsWith(u8, got, "rejected:true:")) std.debug.print("the world's promise for a page promise settled with a Headers it could not wrap read as {s}\n", .{got});
    try testing.expectEqualStrings("rejected:true:Out of memory mirroring the promise's value into this world", got);
}
