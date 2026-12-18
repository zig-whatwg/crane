//! GitHub #597: a whole-tree walk opens its TreeStyleReader on its
//! document's style engine for the walk's extent
//! (dom.style.engine.TreeStyleReader.open), and every style read of that
//! document's elements meanwhile goes through it - the walk's own reads, a
//! pseudo-element's, the host's focus and inert answers, AccName's hidden
//! checks. These tests hold the scope's rules:
//! - a walk that starts inside another walk's extent shares the outer
//!   reader, and its end does not close the outer one;
//! - a walk that fails midway leaves no reader open;
//! - a release build's fallback: a read that finds the prepared inputs moved
//!   (never expected: no script runs while a reader is open; Debug asserts
//!   it) prepares again, with its ancestor filter emptied;
//! - WebDriver's Get Computed Role (the whole accessibility tree, built for
//!   one element) and Get Computed Label (AccName, which walks the element's
//!   contents) read through one reader each: one check of the active sheets.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const dom = @import("dom");
const html = @import("html");
const interfaces = @import("interfaces");
const runtime = @import("runtime");

const base_url = "https://treeread.test/page.html";

/// The media query list gives the document's style engine its Rare state,
/// where the debug counters live.
const rare_state = "<script>window.mql = matchMedia('all');</script>";

/// A button whose name comes from 200 spans' text, in 20 nested divs; and
/// `#t`, an item whose `display` turns none when its ancestor `#outer` gets
/// the class `zz`.
const page = blk: {
    @setEvalBranchQuota(100_000);
    var spans: []const u8 = "";
    for (0..200) |_| spans = spans ++ "<span class=item>x</span> ";
    var open: []const u8 = "";
    var close: []const u8 = "";
    for (0..20) |_| {
        open = open ++ "<div>";
        close = close ++ "</div>";
    }
    break :blk "<!doctype html><head><style>.item { color: rgb(1, 2, 3) } .zz .item { display: none }</style>" ++ rare_state ++
        "</head><body>" ++ open ++ "<button id=b>" ++ spans ++ "</button><p id=p>text</p>" ++ close ++
        "<div id=outer><p><span id=t class=item>t</span></p></div></body>";
};

const Page = struct {
    browser: *Browser,

    fn open() !Page {
        const browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
        errdefer browser.deinit();
        try browser.navigateWithOptions(base_url, .window, .{ .skip_load = true });
        const context = browser.current_context orelse return error.NoContext;
        try context.loadHTML(page, .{ .base_url = base_url });
        return .{ .browser = browser };
    }

    fn close(self: *Page) void {
        self.browser.deinit();
    }

    fn document(self: *Page) *runtime.Instance {
        return self.browser.current_context.?.document_instance.?;
    }

    fn engine(self: *Page) !*dom.style.engine.StyleEngine {
        return dom.style.engine.engineOf(self.document()) orelse error.NoStyleEngine;
    }

    fn byId(self: *Page, comptime id: []const u8) !*runtime.Instance {
        return (try interfaces.Document.call_getElementById(self.document(), runtime.DOMString.initInterned(id))) orelse error.NoElement;
    }

    /// The reader the document's open scope reads through, if one is open.
    fn openReader(self: *Page) !?*dom.style.engine.TreeStyleReader {
        const rare = (try self.engine()).rare orelse return null;
        return rare.tree_reader;
    }

    /// How many scopes are open on the document.
    fn openScopes(self: *Page) !u32 {
        const rare = (try self.engine()).rare orelse return 0;
        return rare.tree_reads;
    }

    fn activeChecks(self: *Page) !usize {
        const rare = (try self.engine()).rare orelse return error.NoRareState;
        return rare.active_checks;
    }
};

test "a walk inside another walk's extent shares the outer reader, and its end leaves the outer one open" {
    var p = try Page.open();
    defer p.close();
    var outer = dom.style.engine.TreeStyleReader.init(testing.allocator);
    defer outer.deinit();
    {
        const scope = outer.open(p.document());
        defer scope.close();
        try testing.expect((try p.openReader()) == &outer);
        var inner = dom.style.engine.TreeStyleReader.init(testing.allocator);
        defer inner.deinit();
        {
            const inner_scope = inner.open(p.document());
            defer inner_scope.close();
            // The outer reader stays the one every read goes through.
            try testing.expect((try p.openReader()) == &outer);
        }
        try testing.expect((try p.openReader()) == &outer);
        // A real walk inside the extent: innerText opens and closes its own.
        const para = try p.byId("p");
        var text = try html.inner_text.getText(para);
        text.deinit(para.ctx.allocator);
        try testing.expect((try p.openReader()) == &outer);
    }
    try testing.expect((try p.openReader()) == null);
    try testing.expectEqual(@as(u32, 0), try p.openScopes());
}

test "an accessibility tree whose build fails midway leaves no reader open" {
    var p = try Page.open();
    defer p.close();
    // Every allocation index the build makes before it completes: each
    // fails the build at a different point of its walk.
    var fail_index: usize = 0;
    var failed: usize = 0;
    while (fail_index < 4000) : (fail_index += 37) {
        var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
        defer arena_state.deinit();
        var failing = std.testing.FailingAllocator.init(arena_state.allocator(), .{ .fail_index = fail_index });
        var tree = dom.accessibility_tree.Tree.build(failing.allocator(), p.document(), html.accessibility_host.options) catch |err| {
            try testing.expectEqual(error.OutOfMemory, err);
            try testing.expect((try p.openReader()) == null);
            try testing.expectEqual(@as(u32, 0), try p.openScopes());
            failed += 1;
            continue;
        };
        tree.deinit();
        try testing.expect((try p.openReader()) == null);
        break;
    }
    // The build failed somewhere midway at least once.
    try testing.expect(failed > 1);
}

/// Whether `element`'s computed display is none, read plainly (through
/// the open scope, if one is).
fn displayNone(element: *runtime.Instance) !bool {
    const held = (try dom.style.computedStyle(element, null)) orelse return error.NoStyle;
    defer held.release();
    return held.style.display().box == .none;
}

test "a release build's fallback: inputs that moved under an open reader are prepared again, its ancestor filter emptied" {
    var p = try Page.open();
    defer p.close();
    const target = try p.byId("t");
    var reader = dom.style.engine.TreeStyleReader.init(testing.allocator);
    defer reader.deinit();
    // The release build's path: Debug builds assert instead that the
    // inputs never move under an open reader.
    reader.assert_stable = false;
    const scope = reader.open(p.document());
    defer scope.close();
    try testing.expect(!try displayNone(target));
    try testing.expectEqual(@as(u32, 0), reader.reprepares);
    // A change no walk makes: `.zz .item` now matches. The filter's stack
    // holds #outer as it was, with no class - kept, it would reject the rule
    // (and a Debug build's filter check panics on a rejection of a matching
    // rule).
    try interfaces.Element.call_setAttribute(try p.byId("outer"), runtime.DOMString.initInterned("class"), .{ .domstring = runtime.DOMString.initInterned("zz") });
    try testing.expect(try displayNone(target));
    try testing.expectEqual(@as(u32, 1), reader.reprepares);
}

test "WebDriver's Get Computed Role builds the tree through one reader: one check of the active sheets" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    var p = try Page.open();
    defer p.close();
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const before = try p.activeChecks();
    const role = try dom.accessibility_tree.webdriverRole(arena_state.allocator(), try p.byId("b"), html.accessibility_host.options);
    const checks = (try p.activeChecks()) - before;
    try testing.expectEqualStrings("button", role);
    if (checks > 2) std.debug.print("Get Computed Role: {d} checks of the active sheets\n", .{checks});
    try testing.expect(checks <= 2);
    try testing.expect((try p.openReader()) == null);
}

test "WebDriver's Get Computed Label reads the contents' styles through one reader: one check of the active sheets" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    var p = try Page.open();
    defer p.close();
    const before = try p.activeChecks();
    const label = try dom.accessibility_tree.webdriverLabel(testing.allocator, try p.byId("b"), html.accessibility_host.options);
    defer testing.allocator.free(label);
    const checks = (try p.activeChecks()) - before;
    try testing.expectEqual(@as(usize, 200), std.mem.count(u8, label, "x"));
    if (checks > 2) std.debug.print("Get Computed Label: {d} checks of the active sheets\n", .{checks});
    try testing.expect(checks <= 2);
    try testing.expect((try p.openReader()) == null);
}

/// A standalone scope made with `allocator` while it lives (af2's): a node
/// is made with the allocator its scope frees with, and this document is
/// made with a failing allocator of its own.
const OwnScope = struct {
    scope: *runtime.BrowserScope,
    previous: ?*runtime.BrowserScope,

    fn begin(allocator: std.mem.Allocator) !OwnScope {
        const scope = try testing.allocator.create(runtime.BrowserScope);
        scope.* = runtime.BrowserScope.init(allocator);
        const previous = runtime.BrowserScope.standalone();
        runtime.BrowserScope.setStandalone(scope);
        return .{ .scope = scope, .previous = previous };
    }

    fn end(self: OwnScope) void {
        runtime.BrowserScope.setStandalone(self.previous);
        self.scope.deinit();
        testing.allocator.destroy(self.scope);
    }
};

/// The one allocation an open makes, the engine's Rare state, failed: the
/// scope is inert, the reads plain.
fn openWithoutRareState() !void {
    interfaces.process_hooks.startHooksForTest();
    runtime.initializeRuntime(testing.allocator);
    defer runtime.deinitializeRuntime();
    var context = try runtime.createNullContext(testing.allocator);
    defer context.deinit();
    var failing = std.testing.FailingAllocator.init(testing.allocator, .{});
    const own_scope = try OwnScope.begin(failing.allocator());
    defer own_scope.end();
    const document = try interfaces.Document.init(failing.allocator(), &context);
    defer dom.node_creation.destroyUninserted(document);
    const engine = dom.style.engine.engineOf(document) orelse return error.NoStyleEngine;
    // A new document has no Rare state: the open must make it.
    try testing.expect(engine.rare == null);
    var reader = dom.style.engine.TreeStyleReader.init(testing.allocator);
    defer reader.deinit();
    failing.fail_index = failing.alloc_index;
    const scope = reader.open(document);
    failing.fail_index = std.math.maxInt(usize);
    defer scope.close();
    try testing.expect(failing.has_induced_failure);
    try testing.expect(engine.rare == null);
    try testing.expectEqual(@as(u32, 1), reader.unscoped_opens);
}

test "an open that finds no room for the engine's Rare state leaves the reads plain, and counts it" {
    try @import("edges_node_holders_helpers.zig").onFreshThread(openWithoutRareState);
}
