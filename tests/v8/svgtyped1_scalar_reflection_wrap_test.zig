//! SVG 2's scalar typed reflections as script sees them (lane svgtyped1,
//! batch A, #96):
//! - each reflecting object is ONE object per element per attribute
//!   ([SameObject]; the Filter Effects 1 members restated in
//!   specs/supplementary/svg-typed-same-object.idl, as Chrome, Firefox and
//!   Safari keep them), and so are their baseVal/animVal children;
//! - SVGRect, SVGPoint and SVGMatrix are SVG's own interfaces with float
//!   attributes, not aliases of DOMRect, DOMPoint and DOMMatrix
//!   (w3c/svgwg#1143; all three browsers; ruling svgtyped1-2);
//! - a reflecting object a script holds alone keeps its element, and
//!   reflects it, across a collection;
//! - a child whose first read's wrap fails is freed whole (lane
//!   keptchild1's rule, src/webidl/codegen/same_object_children.zig).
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

/// "<element>.<attribute>" for every batch A reflecting attribute.
const members = [_][]const u8{
    "path.pathLength",                     "rect.pathLength",                      "stop.offset",
    "feFuncA.slope",                       "feFuncA.intercept",                    "feFuncA.amplitude",
    "feFuncA.exponent",                    "feFuncA.offset",                       "feComposite.k1",
    "feComposite.k2",                      "feComposite.k3",                       "feComposite.k4",
    "feConvolveMatrix.divisor",            "feConvolveMatrix.bias",                "feConvolveMatrix.kernelUnitLengthX",
    "feConvolveMatrix.kernelUnitLengthY",  "feConvolveMatrix.orderX",              "feConvolveMatrix.orderY",
    "feConvolveMatrix.targetX",            "feConvolveMatrix.targetY",             "feConvolveMatrix.preserveAlpha",
    "feDiffuseLighting.surfaceScale",      "feDiffuseLighting.diffuseConstant",    "feDiffuseLighting.kernelUnitLengthX",
    "feDiffuseLighting.kernelUnitLengthY", "feDistantLight.azimuth",               "feDistantLight.elevation",
    "fePointLight.x",                      "fePointLight.y",                       "fePointLight.z",
    "feSpotLight.x",                       "feSpotLight.y",                        "feSpotLight.z",
    "feSpotLight.pointsAtX",               "feSpotLight.pointsAtY",                "feSpotLight.pointsAtZ",
    "feSpotLight.specularExponent",        "feSpotLight.limitingConeAngle",        "feDisplacementMap.scale",
    "feDropShadow.dx",                     "feDropShadow.dy",                      "feDropShadow.stdDeviationX",
    "feDropShadow.stdDeviationY",          "feGaussianBlur.stdDeviationX",         "feGaussianBlur.stdDeviationY",
    "feMorphology.radiusX",                "feMorphology.radiusY",                 "feOffset.dx",
    "feOffset.dy",                         "feSpecularLighting.surfaceScale",      "feSpecularLighting.specularConstant",
    "feSpecularLighting.specularExponent", "feSpecularLighting.kernelUnitLengthX", "feSpecularLighting.kernelUnitLengthY",
    "feTurbulence.baseFrequencyX",         "feTurbulence.baseFrequencyY",          "feTurbulence.numOctaves",
    "feTurbulence.seed",                   "marker.orientAngle",                   "svg.viewBox",
    "symbol.viewBox",                      "marker.viewBox",                       "pattern.viewBox",
    "view.viewBox",                        "svg.preserveAspectRatio",              "image.preserveAspectRatio",
    "feImage.preserveAspectRatio",         "feBlend.in1",                          "feBlend.in2",
    "feBlend.result",                      "feTile.in1",                           "feMergeNode.in1",
};

/// The reflecting objects whose baseVal and animVal are objects.
const children = [_][]const u8{
    "marker.orientAngle.baseVal", "marker.orientAngle.animVal",      "svg.viewBox.baseVal",
    "svg.viewBox.animVal",        "svg.preserveAspectRatio.baseVal", "svg.preserveAspectRatio.animVal",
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

test "SVGRect, SVGPoint and SVGMatrix are SVG's own interfaces, with float attributes" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\[SVGRect !== DOMRect, SVGPoint !== DOMPoint, SVGMatrix !== DOMMatrix,
        \\ Object.getOwnPropertyDescriptor(SVGRect.prototype, "x").get !== undefined].join()
    , "true,true,true,true");
    try page.expect(
        \\(() => { const svg = new Document().createElementNS("http://www.w3.org/2000/svg", "svg");
        \\  const r = svg.createSVGRect(); const p = svg.createSVGPoint(); const m = svg.createSVGMatrix();
        \\  const thrown = [];
        \\  for (const f of [() => { r.height = NaN; }, () => { p.x = Infinity; }, () => { m.a = NaN; }])
        \\    try { f(); thrown.push("none"); } catch (e) { thrown.push(e.name); }
        \\  return [r instanceof SVGRect, p instanceof SVGPoint, m instanceof SVGMatrix,
        \\    r.x, r.width, p.y, m.a, m.d, ...thrown].join(); })()
    , "true,true,true,0,0,0,1,1,TypeError,TypeError,TypeError");
    try page.expect(
        \\(() => { const svg = new Document().createElementNS("http://www.w3.org/2000/svg", "svg");
        \\  const m = svg.createSVGMatrix(); m.a = 2; m.f = 200;
        \\  const n = m.multiply({ a: 3, d: 2 }); const t = m.translate(10, 20);
        \\  const p = svg.createSVGPoint(); p.x = 1; p.y = 2; const q = p.matrixTransform(m);
        \\  let conflict = "none"; try { m.multiply({ a: 1, m11: 5 }); } catch (e) { conflict = e.name; }
        \\  let singular = "none"; try { svg.createSVGMatrix().scale(0).inverse(); } catch (e) { singular = e.name; }
        \\  return [n.a, n.d, n.f, n instanceof SVGMatrix, t.e, t.f, q.x, q.y, q instanceof SVGPoint, conflict, singular].join(); })()
    , "6,2,200,true,20,220,2,202,true,TypeError,InvalidStateError");
}

test "viewBox: an SVGRect reflecting the attribute, animVal read only" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\(() => { const svg = new Document().createElementNS("http://www.w3.org/2000/svg", "svg");
        \\  const base = svg.viewBox.baseVal, anim = svg.viewBox.animVal;
        \\  const out = [base instanceof SVGRect, anim instanceof SVGRect, base.x, base.width];
        \\  svg.setAttribute("viewBox", "1, 2 3,4"); out.push(base.x, base.y, base.width, base.height, anim.height);
        \\  base.x = 100; out.push(svg.getAttribute("viewBox"));
        \\  svg.setAttribute("viewBox", "0 0 -100 50"); out.push(base.x, base.width, base.height);
        \\  svg.removeAttribute("viewBox"); out.push(base.y);
        \\  try { anim.x = 1; out.push("none"); } catch (e) { out.push(e.name); }
        \\  return out.join(); })()
    , "true,true,0,0,1,2,3,4,4,100 2 3 4,0,0,0,0,NoModificationAllowedError");
}

test "a reflecting object script holds alone keeps its element and reflects it across a collection" {
    const page = try Page.open();
    defer page.close();
    try page.expect(
        \\globalThis.held = (() => { const m = new Document().createElementNS("http://www.w3.org/2000/svg", "marker");
        \\  m.setAttribute("orient", "30deg"); return [m.orientAngle.baseVal, new WeakRef(m)]; })(); 'held'
    , "held");
    try page.collect();
    try page.expect("[held[0].value, held[0].valueAsString, held[1].deref() !== undefined].join()", "30,30deg,true");
    try page.expect("held[0].value = 45; held[1].deref().getAttribute('orient')", "45deg");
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
        const make = try std.fmt.allocPrint(testing.allocator, "globalThis.fx = new Document().createElementNS(\"{s}\", \"{s}\"); 'made'", .{ svg_ns, element });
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
