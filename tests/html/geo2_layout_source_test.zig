//! What a renderer reads of a page (GitHub #511; protocol 6.9 LayoutSource;
//! tmp/plans/geo-design.md 2.1): the flat tree with its pseudo-elements'
//! boxes, CSS's computed values typed, and a revision that moves with what
//! layout reads. dom.layout_source answers them from a real page's DOM and
//! style engine; these tests call its reads as a renderer does.
//!
//! RED before dom.layout_source (main c850e01ad): there is no
//! `dom.layout_source`.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const platform = @import("platform");
const dom = @import("dom");
const browser_mod = @import("browser");

const layout_source = dom.layout_source;
const LayoutNode = platform.LayoutNode;

const Page = struct {
    browser: *browser_mod.Browser,
    source: *layout_source.Source,

    fn open(html: []const u8) !Page {
        const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
        errdefer browser.deinit();
        try browser.navigate("about:blank", .window);
        const page = browser.current_context orelse return error.NoPage;
        try page.loadHTML(html, .{ .base_url = "about:blank" });
        const source = try testing.allocator.create(layout_source.Source);
        errdefer testing.allocator.destroy(source);
        const document = try instanceIn(browser, "document");
        source.* = .init(testing.allocator, document.ctx.browserScope() orelse return error.NoScope);
        return .{ .browser = browser, .source = source };
    }

    fn close(self: Page) void {
        self.source.deinit();
        testing.allocator.destroy(self.source);
        self.browser.deinit();
    }

    fn reads(self: Page) platform.LayoutSource {
        return self.source.layoutSource();
    }

    fn instance(self: Page, source: []const u8) !*runtime.Instance {
        return instanceIn(self.browser, source);
    }

    fn run(self: Page, source: []const u8) !void {
        const page = self.browser.current_context orelse return error.NoPage;
        try page.runScript(source);
    }

    fn id(self: Page, source: []const u8) !LayoutNode {
        return layout_source.nodeId(try self.instance(source));
    }

    fn children(self: Page, node: LayoutNode, out: []LayoutNode) []LayoutNode {
        const r = self.reads();
        const count = r.children(r.context, node, out.ptr, @intCast(out.len));
        return out[0..@min(count, out.len)];
    }

    fn style(self: Page, node: LayoutNode) !platform.LayoutStyle {
        const r = self.reads();
        var out: platform.LayoutStyle = .{};
        if (!r.style(r.context, node, &out)) return error.NoStyle;
        return out;
    }
};

/// The platform object `source` evaluates to; script keeps it alive.
fn instanceIn(browser: *browser_mod.Browser, source: []const u8) !*runtime.Instance {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.convertToPlatformObject(realm, held.borrow()) orelse error.NotAPlatformObject;
}

test "the flat tree: ::before first and ::after last, a host's shadow root, a slot's assigned nodes" {
    const page = try Page.open(
        \\<!doctype html><style>#p::before { content: "A" } #p::after { content: "B" "C" }</style>
        \\<body><p id=p>text<b>bold</b></p><div id=host><span id=light slot=s>light</span></div></body>
    );
    defer page.close();
    try page.run(
        \\const root = document.getElementById('host').attachShadow({ mode: 'open' });
        \\root.innerHTML = '<em id=inside>in</em><slot name=s></slot>';
        \\globalThis.inside = root.getElementById('inside');
        \\globalThis.slot = root.querySelector('slot');
    );
    const r = page.reads();
    var buffer: [8]LayoutNode = undefined;
    const p = try page.id("document.getElementById('p')");
    _ = try page.style(p);
    const kids = page.children(p, &buffer);
    try testing.expectEqual(@as(usize, 4), kids.len);
    try testing.expectEqual(platform.LayoutNodeKind.before, r.kind(r.context, kids[0]));
    try testing.expectEqual(platform.LayoutNodeKind.text, r.kind(r.context, kids[1]));
    try testing.expectEqual(platform.LayoutNodeKind.element, r.kind(r.context, kids[2]));
    try testing.expectEqual(platform.LayoutNodeKind.after, r.kind(r.context, kids[3]));
    try testing.expectEqualStrings("A", r.text(r.context, kids[0]).slice());
    try testing.expectEqualStrings("text", r.text(r.context, kids[1]).slice());
    try testing.expectEqualStrings("BC", r.text(r.context, kids[3]).slice());
    var ns: platform.LayoutNamespace = .other;
    try testing.expectEqualStrings("b", r.name(r.context, kids[2], &ns).slice());
    try testing.expectEqual(platform.LayoutNamespace.html, ns);
    // The host's flat-tree children are its shadow root's; the slot's, the
    // light child assigned to it.
    const host = try page.id("document.getElementById('host')");
    const host_kids = page.children(host, &buffer);
    try testing.expectEqual(@as(usize, 2), host_kids.len);
    try testing.expectEqual((try page.id("inside")).id, host_kids[0].id);
    try testing.expectEqual((try page.id("slot")).id, host_kids[1].id);
    const slot_kids = page.children(host_kids[1], &buffer);
    try testing.expectEqual(@as(usize, 1), slot_kids.len);
    try testing.expectEqual((try page.id("document.getElementById('light')")).id, slot_kids[0].id);
    // The document's children: its root element among them.
    const document = try page.id("document");
    try testing.expectEqual(platform.LayoutNodeKind.document, r.kind(r.context, document));
    var found_root = false;
    for (page.children(document, &buffer)) |child| {
        if (child.id == (try page.id("document.documentElement")).id) found_root = true;
    }
    try testing.expect(found_root);
}

test "computed values, typed: display, sizes and percentages, calc(), margins, borders, the family list" {
    const page = try Page.open(
        \\<!doctype html><body><div id=t style="display:inline-block; width:50%; height:calc(10px + 20%);
        \\ margin:auto 3px 4px 5px; padding:1px 2%; border:2px solid; border-left-style:none;
        \\ box-sizing:border-box; max-width:none; min-height:1em; position:relative; top:7px;
        \\ font: italic bold 20px/1.5 'Helvetica Neue', Arial, sans-serif; text-align:center;
        \\ white-space:pre-wrap; overflow:hidden; visibility:hidden; z-index:3"></div>
        \\<span id=none style="display:none"></span></body>
    );
    defer page.close();
    const s = try page.style(try page.id("document.getElementById('t')"));
    try testing.expectEqual(platform.LayoutDisplay.Outer.inline_, s.display.outer);
    try testing.expectEqual(platform.LayoutDisplay.Inner.flow_root, s.display.inner);
    try testing.expectEqual(platform.LayoutLength.percentage(50), s.width);
    try testing.expectEqual(platform.LayoutLength{ .kind = .length, .has_percent = true, .px = 10, .percent = 20 }, s.height);
    try testing.expectEqual(platform.LayoutLength.Kind.auto, s.margin[0].kind);
    try testing.expectEqual(platform.LayoutLength.fixed(3), s.margin[1]);
    try testing.expectEqual(platform.LayoutLength.fixed(5), s.margin[3]);
    try testing.expectEqual(platform.LayoutLength.fixed(1), s.padding[0]);
    try testing.expectEqual(platform.LayoutLength.percentage(2), s.padding[1]);
    try testing.expectEqual([4]f64{ 2, 2, 2, 0 }, s.border);
    try testing.expectEqual(platform.LayoutStyle.BoxSizing.border_box, s.box_sizing);
    try testing.expectEqual(platform.LayoutLength.Kind.none, s.max_width.kind);
    try testing.expectEqual(platform.LayoutLength.fixed(20), s.min_height);
    try testing.expectEqual(platform.LayoutStyle.Position.relative, s.position);
    try testing.expectEqual(platform.LayoutLength.fixed(7), s.inset[0]);
    try testing.expectEqual(@as(f64, 20), s.font_size);
    try testing.expectEqual(platform.LayoutLineHeight{ .kind = .number, .value = 1.5 }, s.line_height);
    try testing.expectEqualStrings("helvetica neue,arial", s.family());
    try testing.expectEqual(platform.LayoutGenericFamily.sans_serif, s.font_generic);
    try testing.expect(s.font_italic);
    try testing.expectEqual(@as(f32, 700), s.font_weight);
    try testing.expectEqual(platform.LayoutStyle.TextAlign.center, s.text_align);
    try testing.expectEqual(platform.LayoutStyle.WhiteSpaceCollapse.preserve, s.white_space_collapse);
    try testing.expectEqual(platform.LayoutStyle.TextWrapMode.wrap, s.text_wrap_mode);
    try testing.expectEqual(platform.LayoutStyle.Overflow.hidden, s.overflow_x);
    try testing.expectEqual(platform.LayoutStyle.BoxVisibility.hidden, s.visibility);
    try testing.expect(!s.z_index_auto);
    try testing.expectEqual(@as(i32, 3), s.z_index);
    const none = try page.style(try page.id("document.getElementById('none')"));
    try testing.expectEqual(platform.LayoutDisplay.Box.none, none.display.box);
}

test "the revision's tree part moves with a mutation, its document part with a style sheet, neither with a read" {
    const page = try Page.open("<!doctype html><body><div id=t>x</div></body>");
    defer page.close();
    const r = page.reads();
    const document = try page.id("document");
    // The first style read builds the style engine's sheets, which moves
    // its generation once; from then on a read moves nothing.
    _ = try page.style(try page.id("document.getElementById('t')"));
    var first: platform.LayoutRevision = .{};
    r.revision(r.context, document, &first);
    try testing.expect(first.tree != 0 and first.document != 0);
    _ = try page.style(try page.id("document.getElementById('t')"));
    var again: platform.LayoutRevision = .{};
    r.revision(r.context, document, &again);
    try testing.expectEqual(first, again);
    // A mutation the style invalidation narrows: the tree part alone (each
    // mutation is reported per node while the document is laid out).
    try page.run("document.getElementById('t').textContent = 'y'");
    var second: platform.LayoutRevision = .{};
    r.revision(r.context, document, &second);
    try testing.expect(second.tree != first.tree);
    // A style sheet: the document part (the whole document lays out).
    try page.run("document.head.appendChild(document.createElement('style')).textContent = 'div { width: 10px }'");
    _ = try page.style(try page.id("document.getElementById('t')"));
    var third: platform.LayoutRevision = .{};
    r.revision(r.context, document, &third);
    try testing.expect(third.document != second.document);
}

test "a document's mode and viewport: the media values Crane holds" {
    const page = try Page.open("<p>quirks</p>");
    defer page.close();
    const r = page.reads();
    const document = try page.id("document");
    try testing.expectEqual(platform.QuirksMode.quirks, r.quirksMode(r.context, document));
    const size = r.viewportSize(r.context, document);
    try testing.expect(size.width > 0 and size.height > 0);
}
