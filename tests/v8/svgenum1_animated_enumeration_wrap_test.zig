//! The 26 SVGAnimatedEnumeration attributes (SVG 2 4.6.2; lane svgenum1,
//! #88): each element keeps ONE reflecting object per attribute, as Chrome,
//! Firefox and Safari do - the 10 SVG.idl members by their IDL's
//! [SameObject], the 16 of Filter Effects 1 and CSS Masking 1 through
//! specs/supplementary/svg-animated-enumeration-same-object.idl (rulings
//! svgenum1-1, -2) - and a child whose first read's wrap fails is freed
//! whole: each getter makes its child per miss and keeps no copy, declared
//! in src/webidl/codegen/same_object_children.zig (lane keptchild1's rule).
//!
//! The harness is lane leak2's (tests/v8/leak2_fresh_result_wrap_failure_test.zig):
//! the realm cache's inserts fail, so a child's wrap fails.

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

const svg_ns = "http://www.w3.org/2000/svg";

/// "<element>.<attribute>" for every SVGAnimatedEnumeration attribute.
const members = [_][]const u8{
    "textPath.method",                    "textPath.spacing",                   "textPath.side",
    "text.lengthAdjust",                  "marker.markerUnits",                 "marker.orientType",
    "linearGradient.gradientUnits",       "linearGradient.spreadMethod",        "radialGradient.spreadMethod",
    "pattern.patternUnits",               "pattern.patternContentUnits",        "clipPath.clipPathUnits",
    "mask.maskUnits",                     "mask.maskContentUnits",              "filter.filterUnits",
    "filter.primitiveUnits",              "feBlend.mode",                       "feColorMatrix.type",
    "feFuncA.type",                       "feComposite.operator",               "feConvolveMatrix.edgeMode",
    "feDisplacementMap.xChannelSelector", "feDisplacementMap.yChannelSelector", "feGaussianBlur.edgeMode",
    "feMorphology.operator",              "feTurbulence.stitchTiles",           "feTurbulence.type",
};

fn split(member: []const u8) struct { []const u8, []const u8 } {
    const dot = std.mem.indexOfScalar(u8, member, '.').?;
    return .{ member[0..dot], member[dot + 1 ..] };
}

test "each element keeps one SVGAnimatedEnumeration per attribute, as all three browsers do" {
    const page = try Page.open();
    defer page.close();
    var differing: usize = 0;
    for (members) |member| {
        const element, const attribute = split(member);
        const source = try std.fmt.allocPrint(testing.allocator,
            \\(() => {{ const e = new Document().createElementNS("{s}", "{s}"); const a = e.{s};
            \\  return a instanceof SVGAnimatedEnumeration && a === e.{s} ? "same" : "not same"; }})()
        , .{ svg_ns, element, attribute, attribute });
        defer testing.allocator.free(source);
        const got = try page.string(source);
        defer testing.allocator.free(got);
        if (std.mem.eql(u8, got, "same")) continue;
        differing += 1;
        std.debug.print("identity: {s} is {s}\n", .{ member, got });
    }
    try testing.expectEqual(@as(usize, 0), differing);
}

test "a reflecting object whose first read's wrap fails is freed whole, never left to nobody" {
    // A scope of the test's own (lane leak2's sweep): what nobody owns stays
    // in its slab and is counted, and its heap blocks are taken at its end.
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
    var leaking: usize = 0;
    for (members) |member| {
        const element, const attribute = split(member);
        const make = try std.fmt.allocPrint(testing.allocator, "globalThis.fx = new Document().createElementNS(\"{s}\", \"{s}\"); 'made'", .{ svg_ns, element });
        defer testing.allocator.free(make);
        const read = try std.fmt.allocPrint(testing.allocator, "(() => {{ try {{ void fx.{s}; }} catch (e) {{}} return 'read'; }})()", .{attribute});
        defer testing.allocator.free(read);
        // Once to warm up, then measured from before the element was made.
        var before: usize = 0;
        for (0..2) |pass| {
            if (pass == 1) before = scope.slab.stats().currently_allocated;
            try page.expect(make, "made");
            const got = try page.underFailure(read);
            testing.allocator.free(got);
            try page.expect("globalThis.fx = null; 'dropped'", "dropped");
            try page.collect();
        }
        const after = scope.slab.stats().currently_allocated;
        if (after <= before) continue;
        leaking += 1;
        std.debug.print("failed first wrap: {s} left {d} platform object(s) owned by nothing\n", .{ member, after - before });
    }
    try testing.expectEqual(@as(usize, 0), leaking);
}
