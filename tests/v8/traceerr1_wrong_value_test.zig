//! A value the binding could not make is an error, never a wrong answer
//! (lane traceerr1, queue 90's wrong-value class).
//!
//! WebIDL 3.9.1 [[GetOwnProperty]] / 3.9.2 [[Get]] on a legacy platform
//! object: a supported index's value is the indexed property getter's
//! result, converted to a JavaScript value (WebIDL 3.2) - a conversion whose
//! failure is the operation's abrupt completion. The binding's indexed
//! getter interceptor answered a failed conversion - a platform object
//! whose wrapper its realm's cache could not record (OutOfMemory) - with
//! "not intercepted", so V8 went on to the ordinary lookup and a supported
//! index read as absent: `rules[0]` was undefined while `rules.length` was 2.
//! Blink converts under the getter's ExceptionState and returns its
//! exception (bindings/scripts/bind_gen/interface.py,
//! make_indexed_property_getter_callback). Engine.sameValue had the same
//! shape: it made a wrapper for each platform object to compare them, and a
//! failed wrap answered false for an object compared with itself.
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

test "a supported index whose value could not be wrapped throws, never reads as absent" {
    const page = try Page.open();
    defer page.close();

    // A sheet of two rules, and its CSSRuleList, which script holds; no
    // rule object is made until an index is read (CSSOM's rules are made
    // on demand: dom/style/objects.zig listRuleObject).
    const setup = try page.string(
        \\const doc = new Document().implementation.createHTMLDocument("");
        \\const style = doc.createElement("style");
        \\style.textContent = "a { color: red } b { color: blue }";
        \\doc.head.appendChild(style);
        \\globalThis.rules = style.sheet.cssRules;
        \\String(rules.length)
    );
    defer testing.allocator.free(setup);
    try testing.expectEqualStrings("2", setup);

    var inserts: FailingInserts = undefined;
    inserts.start(page);
    const read = page.string(
        \\let got;
        \\try { const rule = rules[0]; got = rule === undefined ? "absent" : "returned"; } catch (e) { got = "threw"; }
        \\got
    ) catch |err| {
        inserts.restore();
        return err;
    };
    inserts.restore();
    defer testing.allocator.free(read);
    if (!std.mem.eql(u8, read, "threw"))
        std.debug.print("rules[0], whose rule could not be wrapped, read as {s} with rules.length 2\n", .{read});
    try testing.expectEqualStrings("threw", read);

    // With memory, the index answers its rule.
    const again = try page.string("rules[0] instanceof CSSStyleRule && rules[0] === rules[0] ? 'rule' : 'no rule'");
    defer testing.allocator.free(again);
    try testing.expectEqualStrings("rule", again);
}

test "a supported index's descriptor whose value could not be wrapped throws, never holds undefined" {
    const page = try Page.open();
    defer page.close();
    const setup = try page.string(
        \\const doc = new Document().implementation.createHTMLDocument("");
        \\const style = doc.createElement("style");
        \\style.textContent = "a { color: red } b { color: blue }";
        \\doc.head.appendChild(style);
        \\globalThis.rules = style.sheet.cssRules;
        \\String(rules.length)
    );
    defer testing.allocator.free(setup);
    try testing.expectEqualStrings("2", setup);

    // WebIDL 3.9.1 [[GetOwnProperty]]: the descriptor's value is the
    // getter's result, converted - the same conversion as [[Get]]'s.
    var inserts: FailingInserts = undefined;
    inserts.start(page);
    const read = page.string(
        \\let got;
        \\try {
        \\  const d = Object.getOwnPropertyDescriptor(rules, 1);
        \\  got = d === undefined ? "absent" : d.value === undefined ? "undefined value" : "returned";
        \\} catch (e) { got = "threw"; }
        \\got
    ) catch |err| {
        inserts.restore();
        return err;
    };
    inserts.restore();
    defer testing.allocator.free(read);
    if (!std.mem.eql(u8, read, "threw"))
        std.debug.print("getOwnPropertyDescriptor(rules, 1), whose rule could not be wrapped, read as {s}\n", .{read});
    try testing.expectEqualStrings("threw", read);

    const again = try page.string("Object.getOwnPropertyDescriptor(rules, 1).value === rules[1] && rules[1] instanceof CSSStyleRule ? 'rule' : 'no rule'");
    defer testing.allocator.free(again);
    try testing.expectEqualStrings("rule", again);
}

test "sameValue of a platform object with itself is true when no wrapper can be made" {
    const page = try Page.open();
    defer page.close();
    // Script has never seen it: comparing it must not need a wrapper.
    const headers = try interfaces.Headers.init(std.heap.c_allocator, page.realm);

    var inserts: FailingInserts = undefined;
    inserts.start(page);
    const same = protocol.sameValue(page.realm, .{ .instance = headers }, .{ .instance = headers });
    inserts.restore();
    if (!same) std.debug.print("sameValue(h, h) answered false: the wrap it made to compare could not be cached\n", .{});
    try testing.expect(same);
    runtime.gc.releaseOwned(headers);
}
