//! SVG 2's lengths and list interfaces as script sees them (lane svgtyped1,
//! batch B, #96):
//! - every SVGAnimatedLength, SVGAnimatedLengthList and SVGAnimatedNumberList
//!   is one object per element per attribute, and so are their baseVal and
//!   animVal; a list's getItem returns the same object for the same index
//!   while it stays in the list (types.html 4.5.4 "List interfaces",
//!   w3c/svgwg#1183; ruling svgtyped1-3);
//! - percentages resolve against the SVG viewport of the nearest svg
//!   ancestor (types.html 4.5.2 value getter step 3; ruling svgtyped1-4);
//! - a list is synchronized with its attribute (4.5.4): a same-count change
//!   keeps the item objects with the new values, a truncated item is
//!   detached and keeps its value, a detached item is inserted as itself
//!   and an attached one copied, animVal's list is read only;
//! - an item script holds alone keeps its element and still writes it;
//! - a child whose first read's wrap fails is freed whole.
//!
//! The harness is lane svgenum1's (tests/v8/svgenum1_animated_enumeration_wrap_test.zig).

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

/// "<element>.<attribute>" for every batch B reflecting attribute.
const members = [_][]const u8{
    "svg.x",                "svg.y",                "svg.width",            "svg.height",                    "use.x",
    "use.y",                "use.width",            "use.height",           "image.x",                       "image.y",
    "image.width",          "image.height",         "foreignObject.x",      "foreignObject.y",               "foreignObject.width",
    "foreignObject.height", "rect.x",               "rect.y",               "rect.width",                    "rect.height",
    "rect.rx",              "rect.ry",              "circle.cx",            "circle.cy",                     "circle.r",
    "ellipse.cx",           "ellipse.cy",           "ellipse.rx",           "ellipse.ry",                    "line.x1",
    "line.y1",              "line.x2",              "line.y2",              "linearGradient.x1",             "linearGradient.y1",
    "linearGradient.x2",    "linearGradient.y2",    "radialGradient.cx",    "radialGradient.cy",             "radialGradient.r",
    "radialGradient.fx",    "radialGradient.fy",    "radialGradient.fr",    "pattern.x",                     "pattern.y",
    "pattern.width",        "pattern.height",       "marker.refX",          "marker.refY",                   "marker.markerWidth",
    "marker.markerHeight",  "text.textLength",      "textPath.startOffset", "mask.x",                        "mask.y",
    "mask.width",           "mask.height",          "filter.x",             "filter.y",                      "filter.width",
    "filter.height",        "feBlend.x",            "feBlend.y",            "feBlend.width",                 "feBlend.height",
    "text.x",               "text.y",               "text.dx",              "text.dy",                       "tspan.x",
    "text.rotate",          "feColorMatrix.values", "feFuncA.tableValues",  "feConvolveMatrix.kernelMatrix",
};

/// The baseVal and animVal children of one length and each list type.
const children = [_][]const u8{
    "rect.x.baseVal",      "rect.x.animVal",      "text.x.baseVal", "text.x.animVal",
    "text.rotate.baseVal", "text.rotate.animVal",
};

fn split(member: []const u8) struct { []const u8, []const u8 } {
    const dot = std.mem.indexOfScalar(u8, member, '.').?;
    return .{ member[0..dot], member[dot + 1 ..] };
}

test "each element keeps one reflecting object per attribute, and one baseVal and animVal each" {
    const page = try Page.open();
    defer page.close();
    var differing: usize = 0;
    for (members ++ children) |member| {
        const element, const path = split(member);
        const source = try std.fmt.allocPrint(testing.allocator,
            \\(() => {{ const e = new Document().createElementNS("{s}", "{s}"); const a = e.{s};
            \\  return a !== undefined && a !== null && typeof a === "object" && a === e.{s} ? "same" : "not same"; }})()
        , .{ svg_ns, element, path, path });
        defer testing.allocator.free(source);
        const got = try page.string(source);
        defer testing.allocator.free(got);
        if (std.mem.eql(u8, got, "same")) continue;
        differing += 1;
        std.debug.print("identity: {s} is {s}\n", .{ member, got });
    }
    try testing.expectEqual(@as(usize, 0), differing);
}

test "percentages resolve against the nearest svg viewport, by direction" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\(() => { const d = new Document(); const ns = "http://www.w3.org/2000/svg";
        \\  const svg = d.createElementNS(ns, "svg"); svg.setAttribute("width", "400"); svg.setAttribute("height", "300");
        \\  const rect = d.createElementNS(ns, "rect"), circle = d.createElementNS(ns, "circle");
        \\  svg.append(rect, circle); d.appendChild(svg);
        \\  rect.setAttribute("width", "30%"); rect.setAttribute("height", "30%"); circle.setAttribute("r", "10%");
        \\  const out = [rect.width.baseVal.value, rect.height.baseVal.value, circle.r.baseVal.value.toFixed(3)];
        \\  rect.setAttribute("width", "120"); rect.width.baseVal.convertToSpecifiedUnits(SVGLength.SVG_LENGTHTYPE_PERCENTAGE);
        \\  out.push(rect.width.baseVal.valueInSpecifiedUnits, rect.getAttribute("width"));
        \\  return out.join(); })()
    , "120,90,35.355,30,30%");
}

test "a list follows its attribute: same-count changes keep the items, truncated items are detached" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\(() => { const ns = "http://www.w3.org/2000/svg"; const t = new Document().createElementNS(ns, "text");
        \\  t.setAttribute("x", "1 2 3"); const list = t.x.baseVal;
        \\  const a = list.getItem(0), b = list.getItem(1), c = list.getItem(2);
        \\  const out = [list.length, list.numberOfItems, a === list.getItem(0), a === list[0], a.value, c.value];
        \\  t.setAttribute("x", "10 20 30"); out.push(list.getItem(0) === a, a.value, c.value);
        \\  t.setAttribute("x", "40 50"); out.push(list.length, list.getItem(0) === a, a.value, c.value);
        \\  c.value = 9; out.push(t.getAttribute("x"));
        \\  let threw = "none"; try { list.getItem(5); } catch (e) { threw = e.name; } out.push(threw);
        \\  return out.join(); })()
    , "3,3,true,true,1,3,true,10,30,2,true,40,30,40 50,IndexSizeError");
}

test "list mutators: a detached item goes in as itself, an attached one is copied; animVal is read only" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\(() => { const ns = "http://www.w3.org/2000/svg"; const d = new Document();
        \\  const svg = d.createElementNS(ns, "svg"), t = d.createElementNS(ns, "text"), u = d.createElementNS(ns, "text");
        \\  t.setAttribute("x", "1 2"); u.setAttribute("x", "7");
        \\  const list = t.x.baseVal; const fresh = svg.createSVGLength(); fresh.value = 3;
        \\  const out = [list.appendItem(fresh) === fresh, t.getAttribute("x")];
        \\  const other = u.x.baseVal.getItem(0); const copy = list.appendItem(other);
        \\  out.push(copy === other, copy.value, u.x.baseVal.numberOfItems, t.getAttribute("x"));
        \\  const removed = list.removeItem(0); out.push(removed.value, t.getAttribute("x"));
        \\  removed.value = 100; out.push(t.getAttribute("x"));
        \\  list[0] = svg.createSVGLength(); out.push(t.getAttribute("x"));
        \\  list.clear(); out.push(list.length, JSON.stringify(t.getAttribute("x")));
        \\  let threw = "none"; try { t.x.animVal.appendItem(svg.createSVGLength()); } catch (e) { threw = e.name; } out.push(threw);
        \\  t.setAttribute("rotate", "5 6"); const r = t.rotate.baseVal;
        \\  r.getItem(1).value = 7; out.push(t.getAttribute("rotate"), r.getItem(1) instanceof SVGNumber);
        \\  return out.join(); })()
    , "true,1 2 3,false,7,1,1 2 3 7,1,2 3 7,2 3 7,0 3 7,0,\"\",NoModificationAllowedError,5 7,true");
}

test "an item script holds alone keeps its element and still writes it" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\globalThis.held = (() => { const t = new Document().createElementNS("http://www.w3.org/2000/svg", "text");
        \\  t.setAttribute("x", "1 2"); return [t.x.baseVal.getItem(1), new WeakRef(t)]; })(); 'held'
    , "held");
    try page.collect();
    try page.expect("[held[0].value, held[1].deref() !== undefined].join()", "2,true");
    try page.expect("held[0].value = 5; held[1].deref().getAttribute('x')", "1 5");
}

test "a reflecting object whose first read's wrap fails is freed whole, never left to nobody" {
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
    for (members ++ children) |member| {
        const element, const path = split(member);
        const make = try std.fmt.allocPrint(testing.allocator, "globalThis.fx = new Document().createElementNS(\"{s}\", \"{s}\"); fx.setAttribute('x', '1 2'); 'made'", .{ svg_ns, element });
        defer testing.allocator.free(make);
        const read = try std.fmt.allocPrint(testing.allocator, "(() => {{ try {{ void fx.{s}; }} catch (e) {{}} return 'read'; }})()", .{path});
        defer testing.allocator.free(read);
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
