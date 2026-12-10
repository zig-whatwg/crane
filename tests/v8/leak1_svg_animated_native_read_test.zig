//! MEASUREMENT (GitHub #151, lane leak1; [ruling leak1-3]): does a native read of an
//! SVGAnimated* child on an element no script world wrapped hold the
//! element's document until the realm ends, as live collections did until
//! GitHub #83?
//!
//! The mechanism to look for (docs/lessons/architecture-an-edge-from-an-
//! unwrapped-owner-to-a-child-that-counts-it-is-a-cycle.md): a generated
//! [SameObject] getter draws the edge from owner to child
//! (dom.same_object_cache.made -> engine.traceChildChecked); for an owner
//! with no wrapper the edge waits in the realm's wrapper cache holding the
//! child's wrapper STRONGLY until the owner is wrapped or its teardown ends
//! it - and every SVGAnimated* child holds its element by a counted
//! reference (dom.node_holds.MemberHold), so that teardown would never come.
//!
//! Measured here, each on a document no script keeps, its element found
//! natively (never wrapped), then the document dropped and collected - the
//! page's live platform objects before and after:
//! - the production native path: HTML's extract-an-origin on an SVG a
//!   element (dom.extract_origin.extract), which Origin.from() and the
//!   hyperlink steps reach;
//! - the generated getters themselves, read natively: SVGAElement.href
//!   (SVGURIReference), SVGAElement.target, SVGElement.className (the
//!   element's rare block), SVGRectElement.x (SVGAnimatedLength) and
//!   SVGGradientElement.gradientUnits (SVGAnimatedEnumeration).

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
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
/// own, which counts its heap blocks at its end (keptchild1's Page).
const Page = struct {
    scope: *runtime.BrowserScope,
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
        return .{ .scope = scope, .agent = agent, .realm = realm };
    }

    fn close(self: Page) void {
        protocol.destroyWindowRealm(self.realm, .global_detached);
        protocol.destroyAgent(self.agent);
        self.scope.deinit();
        std.heap.c_allocator.destroy(self.scope);
    }

    fn live(self: Page) usize {
        return self.scope.slab.stats().currently_allocated;
    }

    fn expect(self: Page, source: []const u8, expected: []const u8) !void {
        var reports: Reports = .{};
        const got = try protocol.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "", null, testing.allocator, reports.reporter());
        defer testing.allocator.free(got);
        try testing.expectEqualStrings(expected, got);
    }

    fn instance(self: Page, source: []const u8) !*runtime.Instance {
        var reports: Reports = .{};
        const held = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        defer held.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
        return protocol.convertToPlatformObject(self.realm, held.value) orelse error.NotAPlatformObject;
    }

    /// A full collection, twice.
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
};

/// A document of its own whose SVG elements script never wraps (only the
/// document and its body are wrapped, by the script that fills it).
const make_unwrapped_svg = "globalThis.d = new Document().implementation.createHTMLDocument('t');" ++
    "d.body.innerHTML = '<svg><a id=e xlink:href=\"https://example.test/x\" target=_blank class=c><text>t</text></a>" ++
    "<rect id=r x=1 width=2 height=2></rect><linearGradient id=g gradientUnits=userSpaceOnUse></linearGradient></svg>'; 'made'";

const Read = enum { origin, href, target, className, rect_x, gradientUnits };

/// The element `read` reads, by id.
fn idOf(comptime read: Read) []const u8 {
    return switch (read) {
        .origin, .href, .target, .className => "e",
        .rect_x => "r",
        .gradientUnits => "g",
    };
}

/// What a script read of the same member is (warms every template first).
fn scriptReadOf(comptime read: Read) []const u8 {
    return switch (read) {
        .origin => "void Origin.from(d.getElementById('e'))",
        .href => "void d.getElementById('e').href",
        .target => "void d.getElementById('e').target",
        .className => "void d.getElementById('e').className",
        .rect_x => "void d.getElementById('r').x",
        .gradientUnits => "void d.getElementById('g').gradientUnits",
    };
}

const NativeRead = struct {
    element: *runtime.Instance,
    which: Read,
    failure: ?anyerror = null,

    fn steps(data: ?*anyopaque) void {
        const self: *NativeRead = @ptrCast(@alignCast(data.?));
        self.read() catch |err| {
            self.failure = err;
        };
    }

    fn read(self: *NativeRead) !void {
        switch (self.which) {
            .origin => {
                const record = (try dom.extract_origin.extract(self.element)) orelse return error.NoOrigin;
                record.release();
            },
            .href => _ = try interfaces.SVGAElement.get_href(self.element),
            .target => _ = try interfaces.SVGAElement.get_target(self.element),
            .className => _ = try interfaces.SVGElement.get_className(self.element),
            .rect_x => _ = try interfaces.SVGRectElement.get_x(self.element),
            .gradientUnits => _ = try interfaces.SVGGradientElement.get_gradientUnits(self.element),
        }
    }
};

fn unwrappedElement(page: Page, comptime read: Read) !*runtime.Instance {
    const document = try page.instance("d");
    const element = (try interfaces.Document.call_getElementById(document, runtime.DOMString.initInterned(idOf(read)))) orelse return error.NoElement;
    try testing.expect(!protocol.hasWrapper(element));
    return element;
}

/// The live platform objects a native `read` leaves once its document is
/// dropped and collected, beyond what the same page leaves without it.
fn measure(comptime read: Read) !i64 {
    var leaked_heap_blocks: usize = 0;
    var kept: i64 = 0;
    {
        const page = try Page.open(&leaked_heap_blocks);
        defer page.close();
        // Every template the read needs, made by a script read first.
        try page.expect(make_unwrapped_svg, "made");
        try page.expect(comptime scriptReadOf(read) ++ "; globalThis.d = null; 'dropped'", "dropped");
        try page.collect();
        const before = page.live();
        // The fixture alone leaves nothing.
        try page.expect(make_unwrapped_svg, "made");
        _ = try unwrappedElement(page, read);
        try page.expect("globalThis.d = null; 'dropped'", "dropped");
        try page.collect();
        try testing.expectEqual(before, page.live());
        // The native read, then the same drop.
        try page.expect(make_unwrapped_svg, "made");
        var native: NativeRead = .{ .element = try unwrappedElement(page, read), .which = read };
        try protocol.runInRealm(page.realm, NativeRead.steps, &native);
        try testing.expectEqual(@as(?anyerror, null), native.failure);
        try page.expect("globalThis.d = null; 'dropped'", "dropped");
        try page.collect();
        const after = page.live();
        kept = @as(i64, @intCast(after)) - @as(i64, @intCast(before));
        std.debug.print("leak1 #151 MEASURE: native {s} on an unwrapped SVG element: platform objects {d} -> {d} after its document was dropped and collected ({d} kept)\n", .{ @tagName(read), before, after, kept });
    }
    std.debug.print("leak1 #151 MEASURE: native {s}: {d} heap block(s) left at the realm's end\n", .{ @tagName(read), leaked_heap_blocks });
    return kept;
}

test "leak1 MEASURE (#151): extract-an-origin's native read of an unwrapped SVG a element keeps nothing" {
    try testing.expectEqual(@as(i64, 0), try measure(.origin));
}

/// What a direct native read of a generated getter keeps today: the
/// document's whole tree - the document, its html, head and body, the svg
/// and its children, the text, and the animated child - 14 platform objects
/// until the realm ends (measured 2026-12-09, lane leak1).
const latent_getter_hold = 14;

test "leak1 PIN (#151, #282): the generated SVGAnimated* getters read natively on an unwrapped element keep its document - latent, no production caller" {
    // [ruling leak1-3]: #151 closed as measured - the production native path
    // (above) keeps nothing. A DIRECT native read of the generated
    // [SameObject] getter still makes #83's cycle (traceChild's waiting
    // strong edge + the child's MemberHold on its element); no Crane code
    // makes one. GitHub #282 (0.2, the codegen batch) gives these children
    // #83's weak keep; this pin then reads 0 and changes with it.
    inline for (.{ Read.href, Read.target, Read.className, Read.rect_x, Read.gradientUnits }) |read| {
        try testing.expectEqual(@as(i64, latent_getter_hold), try measure(read));
    }
}
