//! Holding nodes costs no wrapper per node (lane nodeholds,
//! tmp/plans/lane-nodeholds-handoff.md, "Cost model").
//!
//! Lane edges first kept a static list's and a record's nodes alive by
//! tracing each from the holder's wrapper, which wraps every node at the
//! moment the holder is filled - and tree edges then keep those wrappers for
//! the document's life: querySelectorAll('*').length over 10,000 elements went
//! 8.7x, a parse under a subtree observer 2.55x
//! (docs/lessons/architecture-tracing-a-holders-nodes-makes-a-wrapper-per-node.md).
//! Holds are native; a wrapper is made only for the root of a tree that leaves
//! the document while something holds a node in it.
//!
//! The counts are the engine's own diagnostics read through the protocol,
//! after two collections: every live wrapper on this thread, the wrapper
//! caches' entries (`wrapper_cache_entries`, non-node platform objects) AND
//! the node wrappers (`node_wrappers`). A node's main-world wrapper lives in the node's
//! own slot since the wrapper redesign and never enters a cache
//! (node_wrappers.zig), so on the cache's count alone the wrapper halves of
//! these tests passed whatever the holds wrapped (lane mem1's audit,
//! 2026-11-22). The last test checks that the count sees node wrappers.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");

fn onFreshThread(comptime exercise: fn () anyerror!void) !void {
    const Run = struct {
        fn run(failure: *?anyerror) void {
            exercise() catch |err| {
                failure.* = err;
            };
        }
    };
    var failure: ?anyerror = null;
    const thread = try std.Thread.spawn(.{}, Run.run, .{&failure});
    thread.join();
    if (failure) |err| return err;
}

fn collect(browser: *browser_mod.Browser) !void {
    const Collect = struct {
        fn steps(data: ?*anyopaque) void {
            engine.requestGarbageCollection(@ptrCast(@alignCast(data.?)));
        }
    };
    const realm = browser.getRealm() orelse return error.NoRealm;
    const agent = browser.getAgent() orelse return error.NoAgent;
    try engine.runInRealm(realm, Collect.steps, agent);
    try engine.runInRealm(realm, Collect.steps, agent);
}

/// Every live wrapper on this thread after two collections: the wrapper
/// caches' entries and the node wrappers.
fn liveWrappers(browser: *browser_mod.Browser) !i64 {
    try collect(browser);
    const counters = try engine.diagnosticCounters(testing.allocator);
    defer testing.allocator.free(counters);
    var cache_entries: ?i64 = null;
    var node_wrappers: ?i64 = null;
    for (counters) |counter| {
        if (std.mem.eql(u8, counter.name, "wrapper_cache_entries")) cache_entries = counter.value;
        if (std.mem.eql(u8, counter.name, "node_wrappers")) node_wrappers = counter.value;
    }
    return (cache_entries orelse return error.NoWrapperCounter) + (node_wrappers orelse return error.NoNodeWrapperCounter);
}

const small = 1_000;
const large = 10_000;
/// Fewer wrappers than this between the two sizes: the page's own objects,
/// never one per node.
const wrapper_slack: i64 = 8;

fn openPage(markup: []const u8) !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(markup, .{ .base_url = "about:blank" });
    return browser;
}

fn expectScript(browser: *browser_mod.Browser, script: []const u8, expected: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    const result = try page.evaluateScriptToString(script, testing.allocator);
    defer testing.allocator.free(result);
    try testing.expectEqualStrings(expected, result);
}

/// Wrapper entries after `querySelectorAll('*')` over `count` parsed
/// elements, the list kept by script and its length read.
fn querySample(count: usize) !i64 {
    var markup: std.ArrayListUnmanaged(u8) = .empty;
    defer markup.deinit(testing.allocator);
    try markup.appendSlice(testing.allocator, "<!doctype html><body><div id=root>");
    for (0..count) |_| try markup.appendSlice(testing.allocator, "<p></p>");
    try markup.appendSlice(testing.allocator, "</div></body>");
    const browser = try openPage(markup.items);
    defer browser.deinit();
    var buffer: [64]u8 = undefined;
    const expected = try std.fmt.bufPrint(&buffer, "{d}", .{count});
    try expectScript(browser, "globalThis.kept = document.getElementById('root').querySelectorAll('p'); String(kept.length)", expected);
    return liveWrappers(browser);
}

fn noWrapperPerQueriedNode() !void {
    _ = try querySample(small);
    const before = try querySample(small);
    const after = try querySample(large);
    if (after - before >= wrapper_slack) {
        std.debug.print("querySelectorAll: {d} wrappers after {d} matches, {d} after {d}\n", .{ before, small, after, large });
        return error.WrapperPerQueriedNode;
    }
}

test "querySelectorAll's static list holds its nodes without a wrapper per node" {
    try onFreshThread(noWrapperPerQueriedNode);
}

/// Wrapper entries after a parse of `count` paragraphs observed by a
/// subtree MutationObserver from the first script; the records are delivered
/// to a callback that reads nothing.
fn observedParseSample(count: usize) !i64 {
    var markup: std.ArrayListUnmanaged(u8) = .empty;
    defer markup.deinit(testing.allocator);
    try markup.appendSlice(testing.allocator,
        \\<!doctype html><html><head><script>
        \\globalThis.seen = 0;
        \\new MutationObserver(records => { seen += records.length; }).observe(document.documentElement, { childList: true, subtree: true });
        \\</script></head><body>
    );
    for (0..count) |_| try markup.appendSlice(testing.allocator, "<p>a</p>");
    try markup.appendSlice(testing.allocator, "<script>window.parsed = true;</script></body></html>");
    const browser = try openPage(markup.items);
    defer browser.deinit();
    const page = browser.current_context orelse return error.NoPage;
    _ = try browser.runEventLoopBlocking(20);
    const result = try page.evaluateScriptToString("String(seen > 0 && window.parsed)", testing.allocator);
    defer testing.allocator.free(result);
    try testing.expectEqualStrings("true", result);
    return liveWrappers(browser);
}

fn noWrapperPerObservedNode() !void {
    _ = try observedParseSample(small);
    const before = try observedParseSample(small);
    const after = try observedParseSample(large);
    if (after - before >= wrapper_slack) {
        std.debug.print("observed parse: {d} wrappers after {d} paragraphs, {d} after {d}\n", .{ before, small, after, large });
        return error.WrapperPerObservedNode;
    }
}

test "a parse under a subtree MutationObserver makes no wrapper per inserted node" {
    try onFreshThread(noWrapperPerObservedNode);
}

/// Wrapper entries after removing, and letting go of, a subtree whose
/// `count` paragraphs a kept static list holds: the list holds them counted
/// and traces them (the wrapper redesign's P6) - no wrapper per node (and
/// none for the subtree's root since the rescue went).
fn removedHeldSubtreeSample(count: usize) !i64 {
    var markup: std.ArrayListUnmanaged(u8) = .empty;
    defer markup.deinit(testing.allocator);
    try markup.appendSlice(testing.allocator, "<!doctype html><body><div id=root><section>");
    for (0..count) |_| try markup.appendSlice(testing.allocator, "<p></p>");
    try markup.appendSlice(testing.allocator, "</section></div></body>");
    const browser = try openPage(markup.items);
    defer browser.deinit();
    var buffer: [64]u8 = undefined;
    const expected = try std.fmt.bufPrint(&buffer, "{d}", .{count});
    try expectScript(browser,
        \\globalThis.kept = document.getElementById('root').querySelectorAll('p');
        \\document.getElementById('root').innerHTML = '';
        \\String(kept.length)
    , expected);
    return liveWrappers(browser);
}

fn oneWrapperPerRescuedTree() !void {
    _ = try removedHeldSubtreeSample(small);
    const before = try removedHeldSubtreeSample(small);
    const after = try removedHeldSubtreeSample(large);
    if (after - before >= wrapper_slack) {
        std.debug.print("held subtree: {d} wrappers after {d} held nodes, {d} after {d}\n", .{ before, small, after, large });
        return error.WrapperPerRescuedNode;
    }
}

test "removing a subtree a static list holds makes no wrapper per held node" {
    try onFreshThread(oneWrapperPerRescuedTree);
}

fn slabAllocated(browser: *browser_mod.Browser) usize {
    return browser.scope.slab.stats().total_allocated;
}

/// An observed mutation whose record script never reads makes no NodeList:
/// the record holds its nodes itself and makes its lists on first read
/// (Blink's RecordWithEmptyNodeLists, generalized). The carrier lists every
/// tree mutation used to build - two per record batch, never freed unless
/// script read them - are gone, and the held nodes get no wrapper.
fn unreadRecordsMakeNoListAndNoRescue() !void {
    const browser = try openPage("<!doctype html><body><div id=src></div><div id=dst></div><div id=dst2></div></body>");
    defer browser.deinit();
    const page = browser.current_context orelse return error.NoPage;
    try page.runScript(
        \\globalThis.src = document.getElementById('src');
        \\globalThis.dst = document.getElementById('dst');
        \\src.innerHTML = '<i></i>'.repeat(200);
        \\globalThis.nodes = [...src.childNodes];
        \\globalThis.mo = new MutationObserver(() => {});
        \\mo.observe(dst, { childList: true });
        \\mo.observe(document.getElementById('dst2'), { childList: true });
    );
    const before = slabAllocated(browser);
    try page.runScript("for (const node of nodes) dst.appendChild(node); mo.disconnect(); mo.observe(document.getElementById('dst2'), { childList: true });");
    const allocated = slabAllocated(browser) - before;
    // One record per mutation; each used to bring two NodeLists with it.
    if (allocated >= 300) {
        std.debug.print("200 observed mutations allocated {d} instances\n", .{allocated});
        return error.NodeListPerUnreadRecord;
    }
    // A parsed subtree inserted under an observer: its record holds 200 nodes
    // of the document - no wrapper - and is dropped unread.
    const wrappers_before = try liveWrappers(browser);
    try page.runScript("document.getElementById('dst2').innerHTML = '<b></b>'.repeat(200); mo.disconnect();");
    const wrappers_after = try liveWrappers(browser);
    if (wrappers_after - wrappers_before >= wrapper_slack) {
        std.debug.print("an unread record of 200 inserted nodes left {d} wrappers\n", .{wrappers_after - wrappers_before});
        return error.RescueForUnreadRecord;
    }
}

test "an observed mutation whose record script never reads makes no NodeList and no wrapper" {
    try onFreshThread(unreadRecordsMakeNoListAndNoRescue);
}

/// Outstanding bytes of the allocator a Browser is given. Atomic: the
/// Browser's other threads allocate from its memory too (its network
/// thread's favicon fetch from the first settle on), and a plain counter
/// raced (GitHub #524). A resize adds before it subtracts, so the count never
/// dips below what is live.
const CountingAllocator = struct {
    child: std.mem.Allocator,
    outstanding: std.atomic.Value(usize) = .init(0),

    fn allocator(self: *CountingAllocator) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }
    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ra: usize) ?[*]u8 {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        const result = self.child.rawAlloc(len, alignment, ra) orelse return null;
        _ = self.outstanding.fetchAdd(len, .monotonic);
        return result;
    }
    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ra: usize) bool {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        if (!self.child.rawResize(memory, alignment, new_len, ra)) return false;
        _ = self.outstanding.fetchAdd(new_len, .monotonic);
        _ = self.outstanding.fetchSub(memory.len, .monotonic);
        return true;
    }
    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ra: usize) ?[*]u8 {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        const result = self.child.rawRemap(memory, alignment, new_len, ra) orelse return null;
        _ = self.outstanding.fetchAdd(new_len, .monotonic);
        _ = self.outstanding.fetchSub(memory.len, .monotonic);
        return result;
    }
    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ra: usize) void {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        self.child.rawFree(memory, alignment, ra);
        _ = self.outstanding.fetchSub(memory.len, .monotonic);
    }
};

const Retained = struct { instances: usize, wrappers: i64, native: usize, arena: usize };

/// One pass of `retainedAfterDroppedLists`: the rounds, then two collections
/// with a turn between (the deferred teardown queue's slices).
fn droppedListsPass(browser: *browser_mod.Browser, page: anytype, script: []const u8) !void {
    try page.runScript(script);
    _ = try browser.runEventLoopBlocking(20);
    try page.runScript("TestUtils.gc(); TestUtils.gc();");
    _ = try browser.runEventLoopBlocking(20);
    try page.runScript("TestUtils.gc(); TestUtils.gc();");
}

/// 1,000 rounds of a tree replaced by innerHTML; with `lists`, a
/// querySelectorAll list over each tree is kept until every round is done,
/// so each list rescues the tree innerHTML takes from under it. Then every
/// list is dropped and the page collects twice.
fn retainedAfterDroppedLists(lists: bool) !Retained {
    var counting: CountingAllocator = .{ .child = testing.allocator };
    const browser = try browser_mod.Browser.init(counting.allocator(), .{ .snapshot_path = "", .enable_test_utils = true });
    defer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body><div id=host></div></body>", .{ .base_url = "about:blank" });
    try page.runScript("TestUtils.gc(); TestUtils.gc();");
    const slab = &browser.scope.slab;
    const arena: ?*@import("runtime").ArenaAllocator = &browser.scope.arena;
    var buffer: [512]u8 = undefined;
    const script = try std.fmt.bufPrint(&buffer,
        \\globalThis.kept = [];
        \\{{
        \\  const host = document.getElementById('host');
        \\  const markup = '<section><p><b>x</b></p><ul><li>1</li><li>2</li></ul></section>'.repeat(5);
        \\  for (let i = 0; i < 1000; i++) {{
        \\    host.innerHTML = markup;
        \\    if ({s}) kept.push(host.querySelectorAll('*'));
        \\  }}
        \\  host.innerHTML = '';
        \\}}
        \\kept = null;
    , .{if (lists) "true" else "false"});
    // Since refcount step 7 the counts free every tree a round removes, with
    // lists or without, so what a pass leaves in the slab's and the arena's
    // pages is their PEAK - which the lists raise (they keep trees the next
    // rounds stack on) - not what anything retains. A first pass sets that
    // peak; the second, measured, reuses its pages: its growth is what the
    // lists retain.
    try droppedListsPass(browser, page, script);
    const instances_before = slab.stats().currently_allocated;
    const native_before = counting.outstanding.load(.monotonic);
    const arena_before = if (arena) |a| a.stats().bytes_in_use else 0;
    try droppedListsPass(browser, page, script);
    const wrappers = try liveWrappers(browser);
    // What the rounds left behind: the page's own growth over the run.
    return .{
        .instances = slab.stats().currently_allocated -| instances_before,
        .wrappers = wrappers,
        .native = counting.outstanding.load(.monotonic) -| native_before,
        .arena = (if (arena) |a| a.stats().bytes_in_use else 0) -| arena_before,
    };
}

fn droppedListsRetainNothing() !void {
    _ = try retainedAfterDroppedLists(false);
    const without = try retainedAfterDroppedLists(false);
    const with = try retainedAfterDroppedLists(true);
    std.debug.print("dropped lists: instances {d} -> {d}, wrappers {d} -> {d}, native {d} -> {d} B, arena {d} -> {d} B\n", .{ without.instances, with.instances, without.wrappers, with.wrappers, without.native, with.native, without.arena, with.arena });
    // 1,000 lists of 30 elements rescued 5,000 trees: none of it may outlive
    // the lists' collection. Absolutely, not only against the run without
    // lists: that control keeps every tree innerHTML removed - 45 nodes a
    // round, never wrapped, so no collection frees them before the realm
    // ends (45,000 instances when this was written) - and a bound relative to it
    // would pass a list that kept them all.
    if (with.instances > 64) return error.InstancesRetainedByDroppedLists;
    if (with.instances > without.instances + 64) return error.InstancesRetainedByDroppedLists;
    if (with.wrappers > without.wrappers + wrapper_slack) return error.WrappersRetainedByDroppedLists;
    if (with.native > without.native + 64 * 1024) return error.NativeHeapRetainedByDroppedLists;
    if (with.arena > 64 * 1024) return error.ArenaRetainedByDroppedLists;
    if (with.arena > without.arena + 64 * 1024) return error.ArenaRetainedByDroppedLists;
}

test "1,000 dropped querySelectorAll lists that rescued their trees retain nothing past two collections" {
    try onFreshThread(droppedListsRetainNothing);
}

/// The count these tests read sees node wrappers: script that wraps every
/// node a static list holds raises it by one a node. Without this, a count
/// that cannot see a node's wrapper - the cache's alone, since the wrapper
/// redesign - would let their wrapper halves pass whatever the holds wrap.
fn countSeesNodeWrappers() !void {
    var markup: std.ArrayListUnmanaged(u8) = .empty;
    defer markup.deinit(testing.allocator);
    try markup.appendSlice(testing.allocator, "<!doctype html><body><div id=root>");
    for (0..small) |_| try markup.appendSlice(testing.allocator, "<p></p>");
    try markup.appendSlice(testing.allocator, "</div></body>");
    const browser = try openPage(markup.items);
    defer browser.deinit();
    var buffer: [64]u8 = undefined;
    const expected = try std.fmt.bufPrint(&buffer, "{d}", .{small});
    try expectScript(browser, "globalThis.kept = document.getElementById('root').querySelectorAll('p'); String(kept.length)", expected);
    const before = try liveWrappers(browser);
    try expectScript(browser, "globalThis.all = Array.from(kept); String(all.length)", expected);
    const after = try liveWrappers(browser);
    if (after - before < small) {
        std.debug.print("{d} held nodes wrapped by script: the count went {d} -> {d}\n", .{ small, before, after });
        return error.CountMissesNodeWrappers;
    }
}

test "the wrapper count these tests read sees a node's wrapper: wrapping a static list's 1,000 nodes raises it by 1,000" {
    try onFreshThread(countSeesNodeWrappers);
}
