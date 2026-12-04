//! SVG 2's transform, point and string lists and the outermost svg
//! element's magnification and pan, as script sees them (lane svgtyped1,
//! batch C, #96):
//! - every SVGAnimatedTransformList, SVGPointList (points, animatedPoints),
//!   SVGStringList (requiredExtensions, systemLanguage) and currentTranslate
//!   is one object per element, and so are an SVGTransform's matrix and an
//!   SVGAnimatedTransformList's baseVal and animVal;
//! - transform, gradientTransform and patternTransform parse with CSS
//!   Transforms 1 6.2's grammar (one error empties the list, as Blink's
//!   SVGTransformList::SetValueAsString and Gecko's
//!   SVGTransformListParser do), and a change reserializes them;
//! - an SVGTransform's matrix object reflects it (coords.html 8.15.1: a
//!   write makes the transform a matrix(...) and reserializes it), read
//!   only in animVal; consolidate and createSVGTransformFromMatrix;
//! - points keeps the complete pairs of an odd count and empties on any
//!   other error (svg/types/scripted/SVGPointList-error-handling.html);
//! - systemLanguage is a set of comma-separated tokens, requiredExtensions
//!   of space-separated ones (svg/struct/systemLanguage-parsing.html);
//! - currentScale and currentTranslate act on an outermost svg element only
//!   (struct.html 5.13.2; a child of foreignObject is outermost, as in the
//!   three browsers);
//! - a matrix or a point script holds alone keeps its element and still
//!   writes it;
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

/// "<element>.<attribute>" for every batch C reflecting attribute.
const members = [_][]const u8{
    "g.transform",             "rect.transform",                   "svg.transform",                    "text.transform",
    "use.transform",           "linearGradient.gradientTransform", "radialGradient.gradientTransform", "pattern.patternTransform",
    "clipPath.transform",      "polygon.points",                   "polygon.animatedPoints",           "polyline.points",
    "polyline.animatedPoints", "g.requiredExtensions",             "g.systemLanguage",                 "rect.requiredExtensions",
    "animate.systemLanguage",  "svg.currentTranslate",
};

/// The baseVal and animVal children of a transform list.
const children = [_][]const u8{ "g.transform.baseVal", "g.transform.animVal", "pattern.patternTransform.animVal" };

fn split(member: []const u8) struct { []const u8, []const u8 } {
    const dot = std.mem.indexOfScalar(u8, member, '.').?;
    return .{ member[0..dot], member[dot + 1 ..] };
}

test "each element keeps one object per list attribute, one baseVal and animVal each, one currentTranslate" {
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
    try page.expect(
        \\(() => { const ns = "http://www.w3.org/2000/svg"; const d = new Document();
        \\  const g = d.createElementNS(ns, "g"), p = d.createElementNS(ns, "polygon");
        \\  const t = d.createElementNS(ns, "svg").createSVGTransform();
        \\  return [g.transform.baseVal !== g.transform.animVal, p.points !== p.animatedPoints,
        \\    t.matrix === t.matrix, t.matrix instanceof SVGMatrix, t instanceof SVGTransform,
        \\    g.transform.baseVal instanceof SVGTransformList, p.points instanceof SVGPointList,
        \\    g.systemLanguage instanceof SVGStringList].join(); })()
    , "true,true,true,true,true,true,true,true");
}

test "a transform list parses CSS Transforms 1 6.2's grammar: each function's type, angle and matrix" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\(() => { const g = new Document().createElementNS("http://www.w3.org/2000/svg", "g");
        \\  g.setAttribute("transform", "translate(10) scale(2, 3) rotate(45 10 20) skewX(30) matrix(1 2 3 4 5 6)");
        \\  const list = g.transform.baseVal; const out = [list.numberOfItems, list.length];
        \\  for (let i = 0; i < list.numberOfItems; i++) { const t = list.getItem(i), m = t.matrix;
        \\    out.push(t.type + ":" + t.angle + ":" + [m.a, m.b, m.c, m.d, m.e, m.f].map(v => +v.toFixed(3)).join(" ")); }
        \\  return out.join(); })()
    , "5,5,2:0:1 0 0 1 10 0,3:0:2 0 0 3 0 0,4:45:0.707 0.707 -0.707 0.707 17.071 -1.213,5:30:1 0 0.577 1 0 0,1:0:1 2 3 4 5 6");
    // Whitespace before "(" and around arguments, comma-wsp between
    // functions; any error, a trailing comma included, empties the list.
    try page.expect(
        \\(() => { const g = new Document().createElementNS("http://www.w3.org/2000/svg", "g"); const list = g.transform.baseVal;
        \\  return ["  translate (5 6) , rotate( 90 )  ", "translate(10,)", "translate(10) ,", "translateX(10)", "scale(1 2 3)",
        \\    "rotate(1 2)", "matrix(1 2 3 4 5)", "", "none", "skewX(1)skewY(2)"].map(v => { g.setAttribute("transform", v);
        \\    return list.numberOfItems; }).join(); })()
    , "2,0,0,0,0,0,0,0,0,2");
}

test "SVGTransform's setters reserialize the attribute; one change rewrites the whole list" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\(() => { const g = new Document().createElementNS("http://www.w3.org/2000/svg", "g");
        \\  g.setAttribute("transform", "translate(1) scale(2)"); const list = g.transform.baseVal; const t = list.getItem(0);
        \\  const out = [g.getAttribute("transform")];
        \\  t.setTranslate(5, 6); out.push(g.getAttribute("transform"), t.type, t.matrix.e, t.matrix.f);
        \\  t.setScale(2, 2); out.push(g.getAttribute("transform"));
        \\  t.setRotate(90, 1, 2); out.push(g.getAttribute("transform"), t.angle);
        \\  t.setSkewY(15); out.push(g.getAttribute("transform"));
        \\  t.setMatrix({ a: 1, b: 0, c: 0, d: 1, e: 7, f: 8 }); out.push(g.getAttribute("transform"), t.type, t.angle);
        \\  t.setRotate(30, 0, 0); out.push(g.getAttribute("transform"));
        \\  return out.join("|"); })()
    , "translate(1) scale(2)|translate(5 6) scale(2 2)|2|5|6|scale(2 2) scale(2 2)|rotate(90 1 2) scale(2 2)|90|skewY(15) scale(2 2)|matrix(1 0 0 1 7 8) scale(2 2)|1|0|rotate(30) scale(2 2)");
}

test "an SVGTransform's matrix object reflects it; animVal's are read only" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\(() => { const ns = "http://www.w3.org/2000/svg"; const d = new Document();
        \\  const svg = d.createElementNS(ns, "svg"), g = d.createElementNS(ns, "g");
        \\  const t = svg.createSVGTransform(); const out = [t.type, t.angle, t.matrix.a, t.matrix.e];
        \\  t.setTranslate(3, 4); out.push(t.matrix.e, t.matrix.f);
        \\  t.setRotate(45, 0, 0); t.matrix.a = 2; out.push(t.type, t.angle, t.matrix.a);
        \\  g.setAttribute("transform", "rotate(30)"); const item = g.transform.baseVal.getItem(0); const m = item.matrix;
        \\  m.e = 5; out.push(item.type, g.getAttribute("transform"));
        \\  const am = g.transform.animVal.getItem(0).matrix; let threw = "none";
        \\  try { am.a = 1; } catch (e) { threw = e.name; } out.push(threw, am.e);
        \\  threw = "none"; try { g.transform.animVal.getItem(0).setTranslate(1, 1); } catch (e) { threw = e.name; } out.push(threw);
        \\  threw = "none"; try { g.transform.animVal.clear(); } catch (e) { threw = e.name; } out.push(threw);
        \\  return out.join("|"); })()
    , "1|0|1|0|3|4|1|0|2|1|matrix(0.866025 0.5 -0.5 0.866025 5 0)|NoModificationAllowedError|5|NoModificationAllowedError|NoModificationAllowedError");
}

test "consolidate, createSVGTransformFromMatrix and the list mutators" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\(() => { const ns = "http://www.w3.org/2000/svg"; const d = new Document();
        \\  const svg = d.createElementNS(ns, "svg"), g = d.createElementNS(ns, "g"); const list = g.transform.baseVal;
        \\  const out = [String(list.consolidate())];
        \\  g.setAttribute("transform", "translate(10 20) scale(2)"); const first = list.getItem(0);
        \\  const c = list.consolidate(); out.push(list.numberOfItems, c.type, c.matrix.a, c.matrix.e, c.matrix.f, g.getAttribute("transform"));
        \\  out.push(first.matrix.e, first.type, list.getItem(0) === c);
        \\  const f = svg.createSVGTransformFromMatrix({ a: 2, d: 3 }); out.push(f.type, f.matrix.a, f.matrix.d);
        \\  const lf = list.createSVGTransformFromMatrix({ e: 4 }); out.push(lf.matrix.e, list.numberOfItems);
        \\  out.push(list.appendItem(f) === f, g.getAttribute("transform"));
        \\  const removed = list.removeItem(0); out.push(removed.matrix.e, g.getAttribute("transform"));
        \\  removed.setTranslate(1, 1); out.push(g.getAttribute("transform"));
        \\  list.initialize(svg.createSVGTransform()); out.push(g.getAttribute("transform"));
        \\  list.insertItemBefore(lf, 0); list[1] = f; out.push(g.getAttribute("transform"));
        \\  list.clear(); out.push(JSON.stringify(g.getAttribute("transform")), list.numberOfItems);
        \\  return out.join("|"); })()
    , "null|1|1|2|10|20|matrix(2 0 0 2 10 20)|10|2|true|1|2|3|4|1|true|matrix(2 0 0 2 10 20) matrix(2 0 0 3 0 0)|10|matrix(2 0 0 3 0 0)|matrix(2 0 0 3 0 0)|matrix(1 0 0 1 0 0)|matrix(1 0 0 1 4 0) matrix(2 0 0 3 0 0)|\"\"|0");
}

test "points keeps the complete pairs of an odd count, empties on any other error, and reserializes" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\(() => { const ns = "http://www.w3.org/2000/svg"; const d = new Document();
        \\  const svg = d.createElementNS(ns, "svg"), p = d.createElementNS(ns, "polygon"); const list = p.points;
        \\  const out = [list.numberOfItems];
        \\  p.setAttribute("points", "10,10 70,10 40,50 20"); out.push(list.numberOfItems, list.getItem(2).y);
        \\  for (const v of ["bogus 1,1", ",10,10 70,10", "1,1 2,2 x", "  ", "1e1-2"]) { p.setAttribute("points", v); out.push(list.numberOfItems); }
        \\  p.setAttribute("points", "1,2 3,4"); const pt = list.getItem(1); out.push(pt === list.getItem(1), pt instanceof SVGPoint);
        \\  pt.x = 30; out.push(p.getAttribute("points"));
        \\  const np = svg.createSVGPoint(); np.x = 5; np.y = 6; out.push(list.appendItem(np) === np, p.getAttribute("points"));
        \\  const removed = list.removeItem(0); out.push(removed.x, removed.y, p.getAttribute("points"));
        \\  let threw = "none"; try { p.animatedPoints.getItem(0).x = 1; } catch (e) { threw = e.name; } out.push(threw, p.animatedPoints.getItem(0).x);
        \\  p.setAttribute("points", "bogus"); out.push(p.getAttribute("points"), list.numberOfItems);
        \\  return out.join("|"); })()
    , "0|3|50|0|0|0|0|1|true|true|1 2 30 4|true|1 2 30 4 5 6|1|2|30 4 5 6|NoModificationAllowedError|30|bogus|0");
}

test "systemLanguage is comma-separated tokens, requiredExtensions space-separated ones" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\(() => { const g = new Document().createElementNS("http://www.w3.org/2000/svg", "g");
        \\  const lang = g.systemLanguage, ext = g.requiredExtensions; const out = [lang.numberOfItems, ext.numberOfItems];
        \\  const items = l => { const a = []; for (let i = 0; i < l.numberOfItems; i++) a.push(l.getItem(i)); return JSON.stringify(a); };
        \\  for (const v of ["en, fr ,,de", "", ",", " \t\nen-US, zh-Hans\t "]) { g.setAttribute("systemLanguage", v); out.push(items(lang)); }
        \\  for (const v of ["  a  b ", "", "   "]) { g.setAttribute("requiredExtensions", v); out.push(items(ext)); }
        \\  g.setAttribute("systemLanguage", "en,fr"); out.push(lang.appendItem("de"), g.getAttribute("systemLanguage"));
        \\  g.setAttribute("requiredExtensions", "a b"); out.push(ext.appendItem("c"), g.getAttribute("requiredExtensions"), ext[2]);
        \\  out.push(ext.removeItem(0), g.getAttribute("requiredExtensions"), ext.replaceItem("x", 1), g.getAttribute("requiredExtensions"));
        \\  out.push(ext.insertItemBefore("w", 0), ext.initialize("only"), g.getAttribute("requiredExtensions"));
        \\  let threw = "none"; try { ext.getItem(3); } catch (e) { threw = e.name; } out.push(threw);
        \\  ext.clear(); out.push(JSON.stringify(g.getAttribute("requiredExtensions")), ext.numberOfItems);
        \\  return out.join("|"); })()
    , "0|0|[\"en\",\"fr\",\"\",\"de\"]|[\"\"]|[\"\",\"\"]|[\"en-US\",\"zh-Hans\"]|[\"a\",\"b\"]|[\"\"]|[]|de|en, fr, de|c|a b c|c|a|b c|x|b x|w|only|only|IndexSizeError|\"\"|0");
}

test "currentScale and currentTranslate act on an outermost svg element only" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\(() => { const ns = "http://www.w3.org/2000/svg"; const d = new Document();
        \\  const outer = d.createElementNS(ns, "svg"), inner = d.createElementNS(ns, "svg");
        \\  const fo = d.createElementNS(ns, "foreignObject"), foSvg = d.createElementNS(ns, "svg"), lone = d.createElementNS(ns, "svg");
        \\  outer.append(inner, fo); fo.append(foSvg); d.appendChild(outer);
        \\  const out = [outer.currentScale]; outer.currentScale = 2; inner.currentScale = 5; foSvg.currentScale = 3; lone.currentScale = 4;
        \\  out.push(outer.currentScale, inner.currentScale, foSvg.currentScale, lone.currentScale);
        \\  const ct = outer.currentTranslate; out.push(ct instanceof SVGPoint, ct.x, ct.y);
        \\  ct.x = 10; ct.y = 20; out.push(outer.currentTranslate === ct, outer.currentTranslate.x, outer.currentTranslate.y);
        \\  const it = inner.currentTranslate; let threw = "none"; try { it.x = 1; } catch (e) { threw = e.name; }
        \\  out.push(threw, it.x, it.y, inner.currentTranslate === it);
        \\  return out.join(); })()
    , "1,2,1,3,4,true,0,0,true,10,20,NoModificationAllowedError,0,0,true");
}

test "a matrix or a point script holds alone keeps its element and still writes it" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\globalThis.held = (() => { const ns = "http://www.w3.org/2000/svg"; const d = new Document();
        \\  const g = d.createElementNS(ns, "g"), p = d.createElementNS(ns, "polyline");
        \\  g.setAttribute("transform", "translate(1 2)"); p.setAttribute("points", "1 2 3 4");
        \\  return [g.transform.baseVal.getItem(0).matrix, new WeakRef(g), p.points.getItem(1), new WeakRef(p)]; })(); 'held'
    , "held");
    try page.collect();
    try page.expect("[held[0].e, held[1].deref() !== undefined, held[2].x, held[3].deref() !== undefined].join()", "1,true,3,true");
    try page.expect("held[0].e = 7; held[2].y = 9; [held[1].deref().getAttribute('transform'), held[3].deref().getAttribute('points')].join('|')", "matrix(1 0 0 1 7 2)|1 2 3 9");
}

test "a list object whose first read's wrap fails is freed whole, never left to nobody" {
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
        const make = try std.fmt.allocPrint(testing.allocator, "globalThis.fx = new Document().createElementNS(\"{s}\", \"{s}\"); fx.setAttribute('transform', 'scale(2)'); 'made'", .{ svg_ns, element });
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
    // An SVGTransform's matrix, read with its first wrap failing.
    const make_matrix = "globalThis.fx = new Document().createElementNS(\"http://www.w3.org/2000/svg\", \"svg\").createSVGTransform(); 'made'";
    var before: usize = 0;
    for (0..2) |pass| {
        if (pass == 1) before = scope.slab.stats().currently_allocated;
        try page.expect(make_matrix, "made");
        const got = try page.underFailure("(() => { try { void fx.matrix; } catch (e) {} return 'read'; })()");
        testing.allocator.free(got);
        try page.expect("globalThis.fx = null; 'dropped'", "dropped");
        try page.collect();
    }
    if (scope.slab.stats().currently_allocated > before) {
        leaking += 1;
        std.debug.print("failed first wrap: SVGTransform.matrix left platform objects owned by nothing\n", .{});
    }
    try testing.expectEqual(@as(usize, 0), leaking);
}
