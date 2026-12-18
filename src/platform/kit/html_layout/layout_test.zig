//! html_layout's algorithms pinned per case over in-memory trees
//! (test_tree.zig): no browser, no Crane. Text is set in Ahem, which
//! text_metrics measures exactly (every glyph 1 em; ascent 0.8 em, descent
//! 0.2 em), so each expected number is CSS's, not a font's.

const std = @import("std");
const platform = @import("platform");
const root = @import("root.zig");
const test_tree = @import("test_tree.zig");

const testing = std.testing;
const TestTree = test_tree.TestTree;
const LayoutLength = platform.LayoutLength;
const Rect = platform.Rect;

const Fixture = struct {
    tree: TestTree,
    layout: root.Layout,

    fn init() !Fixture {
        return .{ .tree = try TestTree.init(testing.allocator), .layout = .init(testing.allocator) };
    }

    fn deinit(self: *Fixture) void {
        self.layout.deinit();
        self.tree.deinit();
    }

    fn start(self: *Fixture) void {
        self.layout.setSource(self.tree.source());
    }

    /// The node's border box (its client rects' bounding box).
    fn rect(self: *Fixture, node: u64) !Rect {
        const rects = try self.layout.clientRects(TestTree.document, .{ .id = node }, testing.allocator);
        defer testing.allocator.free(rects);
        if (rects.len == 0) return error.NoBox;
        var x0 = rects[0].x;
        var y0 = rects[0].y;
        var x1 = rects[0].x + rects[0].width;
        var y1 = rects[0].y + rects[0].height;
        for (rects[1..]) |r| {
            x0 = @min(x0, r.x);
            y0 = @min(y0, r.y);
            x1 = @max(x1, r.x + r.width);
            y1 = @max(y1, r.y + r.height);
        }
        return .{ .x = x0, .y = y0, .width = x1 - x0, .height = y1 - y0 };
    }

    fn rectCount(self: *Fixture, node: u64) !usize {
        const rects = try self.layout.clientRects(TestTree.document, .{ .id = node }, testing.allocator);
        defer testing.allocator.free(rects);
        return rects.len;
    }

    fn hit(self: *Fixture, x: f64, y: f64) !?u64 {
        const hits = try self.layout.hitTest(TestTree.document, .{ .x = x, .y = y }, testing.allocator);
        defer testing.allocator.free(hits);
        if (hits.len == 0) return null;
        return hits[0].id;
    }
};

fn expectRect(expected: Rect, actual: Rect) !void {
    try testing.expectApproxEqAbs(expected.x, actual.x, 0.01);
    try testing.expectApproxEqAbs(expected.y, actual.y, 0.01);
    try testing.expectApproxEqAbs(expected.width, actual.width, 0.01);
    try testing.expectApproxEqAbs(expected.height, actual.height, 0.01);
}

fn withMargins(style: platform.LayoutStyle, m: [4]f64) platform.LayoutStyle {
    var s = style;
    for (0..4) |i| s.margin[i] = LayoutLength.fixed(m[i]);
    return s;
}

fn sized(style: platform.LayoutStyle, width: ?f64, height: ?f64) platform.LayoutStyle {
    var s = style;
    if (width) |w| s.width = LayoutLength.fixed(w);
    if (height) |h| s.height = LayoutLength.fixed(h);
    return s;
}

test "a block's auto width fills its containing block; auto margins centre a sized one (CSS 2 10.3.3)" {
    var f = try Fixture.init();
    defer f.deinit();
    const html = try f.tree.element(TestTree.document.id, "html", test_tree.block());
    const body = try f.tree.element(html, "body", withMargins(test_tree.block(), .{ 8, 8, 8, 8 }));
    const fill = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    var centred_style = sized(test_tree.block(), 100, 20);
    centred_style.margin[1] = .{};
    centred_style.margin[3] = .{};
    const centred = try f.tree.element(body, "div", centred_style);
    f.start();
    try expectRect(.{ .x = 0, .y = 0, .width = 800, .height = 46 }, try f.rect(html));
    try expectRect(.{ .x = 8, .y = 8, .width = 784, .height = 30 }, try f.rect(body));
    try expectRect(.{ .x = 8, .y = 8, .width = 784, .height = 10 }, try f.rect(fill));
    try expectRect(.{ .x = 350, .y = 18, .width = 100, .height = 20 }, try f.rect(centred));
}

test "adjoining sibling margins collapse to the larger; a negative one is deducted (CSS 2 8.3.1)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const a = try f.tree.element(body, "div", withMargins(sized(test_tree.block(), null, 10), .{ 0, 0, 20, 0 }));
    const b = try f.tree.element(body, "div", withMargins(sized(test_tree.block(), null, 10), .{ 30, 0, -5, 0 }));
    const c = try f.tree.element(body, "div", withMargins(sized(test_tree.block(), null, 10), .{ 10, 0, 0, 0 }));
    f.start();
    try testing.expectEqual(@as(f64, 0), (try f.rect(a)).y);
    try testing.expectEqual(@as(f64, 40), (try f.rect(b)).y);
    try testing.expectEqual(@as(f64, 55), (try f.rect(c)).y);
}

test "a first child's top margin collapses through its parent's top; the body moves with its h1 (8.3.1)" {
    var f = try Fixture.init();
    defer f.deinit();
    const html = try f.tree.element(TestTree.document.id, "html", test_tree.block());
    const body = try f.tree.element(html, "body", withMargins(test_tree.block(), .{ 8, 8, 8, 8 }));
    const h1 = try f.tree.element(body, "h1", withMargins(sized(test_tree.block(), null, 37), .{ 21.44, 0, 21.44, 0 }));
    f.start();
    try expectRect(.{ .x = 8, .y = 21.44, .width = 784, .height = 37 }, try f.rect(body));
    try expectRect(.{ .x = 8, .y = 21.44, .width = 784, .height = 37 }, try f.rect(h1));
    // The root's margins do not collapse; its height takes the body's
    // collapsed bottom margin.
    try expectRect(.{ .x = 0, .y = 0, .width = 800, .height = 21.44 + 37 + 21.44 }, try f.rect(html));
}

test "a border or padding separates a parent's margin from its child's; an empty box collapses through" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var bordered_style = withMargins(test_tree.block(), .{ 10, 0, 0, 0 });
    bordered_style.border = .{ 1, 0, 0, 0 };
    const bordered = try f.tree.element(body, "div", bordered_style);
    const inner = try f.tree.element(bordered, "div", withMargins(sized(test_tree.block(), null, 10), .{ 20, 0, 0, 0 }));
    const empty = try f.tree.element(body, "div", withMargins(test_tree.block(), .{ 15, 0, 15, 0 }));
    const after = try f.tree.element(body, "div", withMargins(sized(test_tree.block(), null, 10), .{ 5, 0, 0, 0 }));
    f.start();
    try expectRect(.{ .x = 0, .y = 10, .width = 800, .height = 31 }, try f.rect(bordered));
    try testing.expectEqual(@as(f64, 31), (try f.rect(inner)).y);
    // The empty box's margins and the next box's collapse into one 15.
    try testing.expectEqual(@as(f64, 0), (try f.rect(empty)).height);
    try testing.expectEqual(@as(f64, 41 + 15), (try f.rect(after)).y);
}

test "box-sizing, min and max width, and a percentage of a definite height (CSS 2 10.4, 10.5; Sizing 3)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var border_box = sized(test_tree.block(), 100, 50);
    border_box.box_sizing = .border_box;
    border_box.padding = .{ LayoutLength.fixed(5), LayoutLength.fixed(5), LayoutLength.fixed(5), LayoutLength.fixed(5) };
    border_box.border = .{ 2, 2, 2, 2 };
    const a = try f.tree.element(body, "div", border_box);
    var clamped = test_tree.block();
    clamped.max_width = LayoutLength.fixed(300);
    clamped.min_width = LayoutLength.fixed(400);
    const b = try f.tree.element(body, "div", clamped);
    const holder = try f.tree.element(body, "div", sized(test_tree.block(), null, 200));
    var half = test_tree.block();
    half.width = LayoutLength.percentage(50);
    half.height = LayoutLength.percentage(25);
    const c = try f.tree.element(holder, "div", half);
    var auto_parent_child = test_tree.block();
    auto_parent_child.height = LayoutLength.percentage(50);
    const d = try f.tree.element(b, "div", auto_parent_child);
    f.start();
    try expectRect(.{ .x = 0, .y = 0, .width = 100, .height = 50 }, try f.rect(a));
    // Min wins over max (10.4).
    try testing.expectEqual(@as(f64, 400), (try f.rect(b)).width);
    try expectRect(.{ .x = 0, .y = 50, .width = 400, .height = 50 }, try f.rect(c));
    // A percentage of an auto height is auto: no content, 0.
    try testing.expectEqual(@as(f64, 0), (try f.rect(d)).height);
}

test "display: none generates nothing; display: contents gives its children to its parent (Display 4 2.5)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const hidden = try f.tree.element(body, "div", test_tree.none());
    const under_hidden = try f.tree.element(hidden, "div", sized(test_tree.block(), null, 10));
    const contents = try f.tree.element(body, "div", test_tree.contents());
    const child = try f.tree.element(contents, "div", sized(test_tree.block(), null, 10));
    f.start();
    try testing.expectError(error.NoBox, f.rect(hidden));
    try testing.expectError(error.NoBox, f.rect(under_hidden));
    try testing.expectError(error.NoBox, f.rect(contents));
    try expectRect(.{ .x = 0, .y = 0, .width = 800, .height = 10 }, try f.rect(child));
    try testing.expect(!f.layout.isRendered(TestTree.document, .{ .id = hidden }));
}

test "text wraps at spaces into line boxes of the font's height; an inline box has a rect per line (CSS 2 10.8, CSS Text 3 5)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "p", sized(test_tree.block(), 100, null));
    _ = try f.tree.text(p, "  XXXX  XXXX XXXX ");
    const span = try f.tree.element(p, "span", test_tree.inlineBox());
    _ = try f.tree.text(span, "XX XXXXXX");
    f.start();
    // Ahem 10px: "XXXX XXXX" is 90px wide; the next word starts a line.
    // Lines: "XXXX XXXX" / "XXXX XX" / "XXXXXX": 3 lines of 10px.
    try expectRect(.{ .x = 0, .y = 0, .width = 100, .height = 30 }, try f.rect(p));
    try testing.expectEqual(@as(usize, 2), try f.rectCount(span));
    const rects = try f.layout.clientRects(TestTree.document, .{ .id = span }, testing.allocator);
    defer testing.allocator.free(rects);
    try expectRect(.{ .x = 50, .y = 10, .width = 20, .height = 10 }, rects[0]);
    try expectRect(.{ .x = 0, .y = 20, .width = 60, .height = 10 }, rects[1]);
}

test "a <br> has a zero-width fragment where its line's content ends, as tall as its font's content area (CSS 2 10.8; Blink's LayoutBR)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "p", sized(test_tree.block(), 100, null));
    _ = try f.tree.text(p, "XXX ");
    const br = try f.tree.element(p, "br", test_tree.inlineBox());
    _ = try f.tree.text(p, "X");
    const empty_br = try f.tree.element(p, "br", test_tree.inlineBox());
    const last_br = try f.tree.element(p, "br", test_tree.inlineBox());
    f.start();
    // "XXX" then the break: the trailing space hangs, so the <br> sits at
    // 30; the second line's <br> after "X" at 10; the third line holds
    // only a <br>, at its start.
    try expectRect(.{ .x = 30, .y = 0, .width = 0, .height = 10 }, try f.rect(br));
    try expectRect(.{ .x = 10, .y = 10, .width = 0, .height = 10 }, try f.rect(empty_br));
    try expectRect(.{ .x = 0, .y = 20, .width = 0, .height = 10 }, try f.rect(last_br));
    try testing.expectEqual(@as(f64, 30), (try f.rect(p)).height);
}

test "a block container with block and inline children wraps the inline runs in anonymous blocks (CSS 2 9.2.1.1)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const div = try f.tree.element(body, "div", test_tree.block());
    _ = try f.tree.text(div, "XX");
    const inner = try f.tree.element(div, "div", sized(test_tree.block(), null, 5));
    _ = try f.tree.text(div, "\n  ");
    const after = try f.tree.element(div, "span", test_tree.inlineBox());
    _ = try f.tree.text(after, "Y");
    f.start();
    try testing.expectEqual(@as(f64, 10), (try f.rect(inner)).y);
    try expectRect(.{ .x = 0, .y = 15, .width = 10, .height = 10 }, try f.rect(after));
    try testing.expectEqual(@as(f64, 25), (try f.rect(div)).height);
}

test "text-align and text-indent place a line; line-height sets its height around the baseline" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var centred = sized(test_tree.block(), 100, null);
    centred.text_align = .center;
    centred.line_height = .{ .kind = .length, .value = 30 };
    const p = try f.tree.element(body, "p", centred);
    const span = try f.tree.element(p, "span", test_tree.inlineBox());
    _ = try f.tree.text(span, "XX");
    var indented = sized(test_tree.block(), 100, null);
    indented.text_indent = LayoutLength.fixed(15);
    const q = try f.tree.element(body, "p", indented);
    const span2 = try f.tree.element(q, "span", test_tree.inlineBox());
    _ = try f.tree.text(span2, "X");
    f.start();
    try testing.expectEqual(@as(f64, 30), (try f.rect(p)).height);
    // Half-leading 10 above the 8/2 ascent and descent.
    try expectRect(.{ .x = 40, .y = 10, .width = 20, .height = 10 }, try f.rect(span));
    try testing.expectEqual(@as(f64, 15), (try f.rect(span2)).x);
}

test "an inline-block shrinks to fit and sits on the baseline; an image takes its natural size (CSS 2 10.3.9, 10.8.1)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "p", test_tree.block());
    _ = try f.tree.text(p, "X");
    const ib = try f.tree.element(p, "span", test_tree.inlineBlock());
    _ = try f.tree.text(ib, "XXX XX");
    const img = try f.tree.element(p, "img", test_tree.inlineBox());
    f.tree.setNatural(img, .{ .has_width = true, .has_height = true, .width = 40, .height = 30 });
    f.start();
    // The line: the image's bottom on the baseline makes 30 above it; the
    // strut's descent 2 below.
    try testing.expectEqual(@as(f64, 32), (try f.rect(p)).height);
    try expectRect(.{ .x = 10, .y = 22, .width = 60, .height = 10 }, try f.rect(ib));
    try expectRect(.{ .x = 70, .y = 0, .width = 40, .height = 30 }, try f.rect(img));
}

test "a point hits the topmost box: a child over its parent, a positioned box over the flow, the root elsewhere" {
    var f = try Fixture.init();
    defer f.deinit();
    const html, const body = try test_tree.page(&f.tree);
    const div = try f.tree.element(body, "div", sized(test_tree.block(), null, 50));
    const child = try f.tree.element(div, "div", sized(test_tree.block(), 20, 20));
    var over = sized(test_tree.block(), 30, 30);
    over.position = .absolute;
    over.inset = .{ LayoutLength.fixed(0), .{}, .{}, LayoutLength.fixed(10) };
    const positioned = try f.tree.element(body, "div", over);
    var hidden = sized(test_tree.block(), 10, 10);
    hidden.visibility = .hidden;
    const invisible = try f.tree.element(div, "div", hidden);
    f.start();
    try testing.expectEqual(@as(?u64, positioned), try f.hit(15, 5));
    try testing.expectEqual(@as(?u64, child), try f.hit(5, 5));
    try testing.expectEqual(@as(?u64, div), try f.hit(60, 40));
    try testing.expectEqual(@as(?u64, div), try f.hit(5, 25));
    _ = invisible;
    try testing.expectEqual(@as(?u64, html), try f.hit(5, 300));
    try testing.expectEqual(@as(?u64, null), try f.hit(-1, 5));
    const all = try f.layout.hitTest(TestTree.document, .{ .x = 5, .y = 5 }, testing.allocator);
    defer testing.allocator.free(all);
    try testing.expectEqual(@as(usize, 4), all.len);
    try testing.expectEqual(child, all[0].id);
    try testing.expectEqual(div, all[1].id);
    try testing.expectEqual(body, all[2].id);
    try testing.expectEqual(html, all[3].id);
}

test "offset metrics are relative to the offsetParent's padding edge; a static body's from the root (CSSOM View 7)" {
    var f = try Fixture.init();
    defer f.deinit();
    const html = try f.tree.element(TestTree.document.id, "html", test_tree.block());
    const body = try f.tree.element(html, "body", withMargins(test_tree.block(), .{ 8, 8, 8, 8 }));
    var rel = withMargins(test_tree.block(), .{ 10, 0, 0, 10 });
    rel.position = .relative;
    rel.border = .{ 3, 3, 3, 3 };
    const outer = try f.tree.element(body, "div", rel);
    const inner = try f.tree.element(outer, "div", withMargins(sized(test_tree.block(), 50, 20), .{ 5, 0, 0, 5 }));
    f.start();
    const outer_box = f.layout.layoutBox(TestTree.document, .{ .id = outer }).?;
    try testing.expectEqual(body, outer_box.offset_parent.id);
    // The body's 8 and the div's 10 collapse: both at y 10.
    try testing.expectEqual(@as(f64, 18), outer_box.offset.x);
    try testing.expectEqual(@as(f64, 10), outer_box.offset.y);
    const inner_box = f.layout.layoutBox(TestTree.document, .{ .id = inner }).?;
    try testing.expectEqual(outer, inner_box.offset_parent.id);
    try testing.expectEqual(@as(f64, 5), inner_box.offset.x);
    try testing.expectEqual(@as(f64, 5), inner_box.offset.y);
    try testing.expectEqual(@as(f64, 50), inner_box.client.width);
    const body_box = f.layout.layoutBox(TestTree.document, .{ .id = body }).?;
    try testing.expectEqual(@as(u64, 0), body_box.offset_parent.id);
    try testing.expectEqual(@as(f64, 0), body_box.offset.y);
    // The root's client size is the viewport's (CSSOM View 6, no quirks).
    const html_box = f.layout.layoutBox(TestTree.document, .{ .id = html }).?;
    try testing.expectEqual(@as(f64, 600), html_box.client.height);
}

test "a read lays out again only when the source's revision moved; discardLayout forgets the document" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const div = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    f.start();
    try testing.expectEqual(@as(f64, 10), (try f.rect(div)).height);
    f.tree.at(div).style.height = LayoutLength.fixed(20);
    // Not touched: the old layout answers.
    try testing.expectEqual(@as(f64, 10), (try f.rect(div)).height);
    f.tree.touch();
    try testing.expectEqual(@as(f64, 20), (try f.rect(div)).height);
    // A change no revision sees, reported: laid out again.
    f.tree.at(div).style.height = LayoutLength.fixed(30);
    f.layout.invalidate(TestTree.document, .{ .id = div }, .style, .none);
    try testing.expectEqual(@as(f64, 30), (try f.rect(div)).height);
    f.layout.discard(TestTree.document);
    try testing.expectEqual(@as(u32, 0), f.layout.documents.count());
    try testing.expectEqual(@as(f64, 30), (try f.rect(div)).height);
    // No source: no layout at all.
    var bare: root.Layout = .init(testing.allocator);
    defer bare.deinit();
    try testing.expectEqual(@as(?platform.BoxMetrics, null), bare.layoutBox(TestTree.document, .{ .id = div }));
}

test "replaced elements and form controls: HTML's defaults where nothing sizes them (HTML 15.4, 15.5)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const iframe = try f.tree.element(body, "iframe", test_tree.inlineBox());
    const canvas = try f.tree.element(body, "canvas", test_tree.inlineBox());
    try f.tree.setAttribute(canvas, "width", "64");
    const checkbox = try f.tree.element(body, "input", test_tree.inlineBox());
    try f.tree.setAttribute(checkbox, "type", "checkbox");
    f.start();
    try expectRect(.{ .x = 0, .y = 0, .width = 300, .height = 150 }, try f.rect(iframe));
    try testing.expectEqual(@as(f64, 64), (try f.rect(canvas)).width);
    try testing.expectEqual(@as(f64, 150), (try f.rect(canvas)).height);
    try testing.expectEqual(@as(f64, 13), (try f.rect(checkbox)).width);
}

test "::before and ::after generate boxes of their content's text" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "p", test_tree.block());
    _ = try f.tree.pseudo(p, .before, "AB", test_tree.inlineBox());
    const span = try f.tree.element(p, "span", test_tree.inlineBox());
    _ = try f.tree.text(span, "C");
    f.start();
    try expectRect(.{ .x = 20, .y = 0, .width = 10, .height = 10 }, try f.rect(span));
}

test "over-constrained margins give way by the containing block's direction, not the box's own (CSS 2 10.3.3)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var rtl_box = sized(test_tree.block(), 100, 10);
    rtl_box.direction = .rtl;
    const own_rtl = try f.tree.element(body, "div", rtl_box);
    var rtl_parent = test_tree.block();
    rtl_parent.direction = .rtl;
    const parent = try f.tree.element(body, "div", rtl_parent);
    const in_rtl = try f.tree.element(parent, "div", sized(test_tree.block(), 100, 10));
    f.start();
    // Its own rtl moves nothing: the body is ltr, so margin-right gives.
    try testing.expectEqual(@as(f64, 0), (try f.rect(own_rtl)).x);
    try testing.expectEqual(@as(f64, 700), (try f.rect(in_rtl)).x);
}

test "aspect-ratio gives an auto width from a definite height, and an auto height from the width (CSS Sizing 4)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var from_height = sized(test_tree.block(), null, 50);
    from_height.aspect_ratio = 2;
    from_height.aspect_ratio_auto = false;
    const a = try f.tree.element(body, "div", from_height);
    var from_width = sized(test_tree.block(), 120, null);
    from_width.aspect_ratio = 3;
    from_width.aspect_ratio_auto = false;
    const b = try f.tree.element(body, "div", from_width);
    f.start();
    try expectRect(.{ .x = 0, .y = 0, .width = 100, .height = 50 }, try f.rect(a));
    try expectRect(.{ .x = 0, .y = 50, .width = 120, .height = 40 }, try f.rect(b));
}

fn floated(style: platform.LayoutStyle, side: platform.LayoutStyle.Float) platform.LayoutStyle {
    var s = style;
    s.float = side;
    return s;
}

test "floats sit side by side, the next below when it does not fit; a formatting context root's height contains them (CSS 2 9.5.1, 10.6.7)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var root_style = sized(test_tree.block(), 100, null);
    root_style.display = .{ .outer = .block, .inner = .flow_root };
    const container = try f.tree.element(body, "div", root_style);
    var half = floated(sized(test_tree.block(), null, 10), .left);
    half.width = LayoutLength.percentage(50);
    const a = try f.tree.element(container, "div", half);
    const b = try f.tree.element(container, "div", half);
    const c = try f.tree.element(container, "div", floated(sized(test_tree.block(), 60, 20), .left));
    const r = try f.tree.element(container, "div", floated(sized(test_tree.block(), 30, 5), .right));
    f.start();
    try expectRect(.{ .x = 0, .y = 0, .width = 50, .height = 10 }, try f.rect(a));
    try expectRect(.{ .x = 50, .y = 0, .width = 50, .height = 10 }, try f.rect(b));
    try expectRect(.{ .x = 0, .y = 10, .width = 60, .height = 20 }, try f.rect(c));
    // The right float is no higher than the float before it.
    try expectRect(.{ .x = 70, .y = 10, .width = 30, .height = 5 }, try f.rect(r));
    try testing.expectEqual(@as(f64, 30), (try f.rect(container)).height);
}

test "lines beside a float are shortened; clear moves a block below it (CSS 2 9.5, 9.5.2)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "p", sized(test_tree.block(), 100, null));
    const fl = try f.tree.element(p, "span", floated(sized(test_tree.block(), 40, 25), .left));
    const span = try f.tree.element(p, "span", test_tree.inlineBox());
    _ = try f.tree.text(span, "XX XX XX");
    var clearing = sized(test_tree.block(), null, 5);
    clearing.clear = .left;
    const after = try f.tree.element(body, "div", clearing);
    f.start();
    try expectRect(.{ .x = 0, .y = 0, .width = 40, .height = 25 }, try f.rect(fl));
    // 60px beside the float: "XX XX" (50) fits, "XX" wraps; three lines of
    // 10 are all beside it.
    const rects = try f.layout.clientRects(TestTree.document, .{ .id = span }, testing.allocator);
    defer testing.allocator.free(rects);
    try testing.expectEqual(@as(usize, 2), rects.len);
    try testing.expectEqual(@as(f64, 40), rects[0].x);
    try testing.expectEqual(@as(f64, 40), rects[1].x);
    try testing.expectEqual(@as(f64, 25), (try f.rect(after)).y);
}

test "quirks mode: an auto-height root fills the viewport and the body fills the root, less their margins (Quirks Mode 3.6, 3.7)" {
    var f = try Fixture.init();
    defer f.deinit();
    f.tree.quirks = .quirks;
    const html, const body = try test_tree.page(&f.tree);
    f.tree.nodes.items[body - 1].style = withMargins(test_tree.block(), .{ 8, 8, 8, 8 });
    const p = try f.tree.element(body, "p", sized(test_tree.block(), null, 20));
    f.start();
    try expectRect(.{ .x = 0, .y = 0, .width = 800, .height = 600 }, try f.rect(html));
    // 600 less the body's 8 + 8.
    try expectRect(.{ .x = 8, .y = 8, .width = 784, .height = 584 }, try f.rect(body));
    try testing.expectEqual(@as(f64, 20), (try f.rect(p)).height);
}

test "quirks mode: a body taller than the viewport keeps its height; a sized or floated body does not fill (Quirks Mode 3.7)" {
    var f = try Fixture.init();
    defer f.deinit();
    f.tree.quirks = .quirks;
    _, const body = try test_tree.page(&f.tree);
    _ = try f.tree.element(body, "div", sized(test_tree.block(), null, 900));
    f.start();
    try testing.expectEqual(@as(f64, 900), (try f.rect(body)).height);

    var g = try Fixture.init();
    defer g.deinit();
    g.tree.quirks = .quirks;
    _, const sized_body = try test_tree.page(&g.tree);
    g.tree.nodes.items[sized_body - 1].style = sized(test_tree.block(), null, 50);
    g.start();
    try testing.expectEqual(@as(f64, 50), (try g.rect(sized_body)).height);
}

test "no-quirks mode: the root and the body are as tall as their content" {
    var f = try Fixture.init();
    defer f.deinit();
    const html, const body = try test_tree.page(&f.tree);
    _ = try f.tree.element(body, "div", sized(test_tree.block(), null, 30));
    f.start();
    try testing.expectEqual(@as(f64, 30), (try f.rect(html)).height);
    try testing.expectEqual(@as(f64, 30), (try f.rect(body)).height);
}

test "margin-trim: block truncates the first child's block-start and the last child's block-end margins, with the margins collapsed into them, not the container's own (CSS Box 4 3.3.1)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var trimming = withMargins(test_tree.block(), .{ 7, 0, 7, 0 });
    trimming.margin_trim_block_start = true;
    trimming.margin_trim_block_end = true;
    const container = try f.tree.element(body, "div", trimming);
    const first = try f.tree.element(container, "div", withMargins(test_tree.block(), .{ 50, 0, 10, 0 }));
    // A grandchild's top margin collapses into the first child's: trimmed too.
    _ = try f.tree.element(first, "div", sized(withMargins(test_tree.block(), .{ 30, 0, 0, 0 }), null, 20));
    const last = try f.tree.element(container, "div", sized(withMargins(test_tree.block(), .{ 5, 0, 40, 0 }), null, 20));
    const after = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    f.start();
    // The container's own 7px top margin stays (it collapses through the
    // body's top to the root's content edge).
    try testing.expectEqual(@as(f64, 7), (try f.rect(container)).y);
    try testing.expectEqual(@as(f64, 7), (try f.rect(first)).y);
    // first: 20 tall; its 10px bottom collapses with last's 5px top.
    try testing.expectEqual(@as(f64, 37), (try f.rect(last)).y);
    // The container ends at last's bottom (57): its 40px margin is gone.
    try testing.expectEqual(@as(f64, 50), (try f.rect(container)).height);
    // after: below the container's own 7px bottom margin.
    try testing.expectEqual(@as(f64, 64), (try f.rect(after)).y);
}

test "margin-trim: block-start alone leaves the last child's block-end margin; none trims nothing" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var trimming = test_tree.block();
    trimming.border = .{ 1, 0, 1, 0 };
    trimming.margin_trim_block_start = true;
    const container = try f.tree.element(body, "div", trimming);
    const only = try f.tree.element(container, "div", sized(withMargins(test_tree.block(), .{ 30, 0, 30, 0 }), null, 10));
    var untrimmed = trimming;
    untrimmed.margin_trim_block_start = false;
    const plain = try f.tree.element(body, "div", untrimmed);
    const plain_child = try f.tree.element(plain, "div", sized(withMargins(test_tree.block(), .{ 30, 0, 30, 0 }), null, 10));
    f.start();
    // Inside the 1px top border, no 30px top margin.
    try testing.expectEqual(@as(f64, 1), (try f.rect(only)).y);
    // 1 + 10 + 30 kept + 1.
    try testing.expectEqual(@as(f64, 42), (try f.rect(container)).height);
    try testing.expectEqual(@as(f64, 42 + 1 + 30), (try f.rect(plain_child)).y);
}

test "vertical-align text-top and text-bottom align an inline box's line-height box with its parent's content area (CSS 2 10.8.1)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var container = test_tree.block();
    container.font_size = 30;
    container.line_height = .{ .kind = .length, .value = 10 };
    const div = try f.tree.element(body, "div", container);
    var top_style = test_tree.inlineBox();
    top_style.font_size = 30;
    top_style.line_height = .{ .kind = .length, .value = 10 };
    top_style.vertical_align = .{ .kind = .text_top };
    var plain_style = top_style;
    plain_style.vertical_align = .{};
    var bottom_style = top_style;
    bottom_style.vertical_align = .{ .kind = .text_bottom };
    const raised = try f.tree.element(div, "span", top_style);
    _ = try f.tree.text(raised, "XX");
    const plain = try f.tree.element(div, "span", plain_style);
    _ = try f.tree.text(plain, "XX");
    const lowered = try f.tree.element(div, "span", bottom_style);
    _ = try f.tree.text(lowered, "XX");
    f.start();
    // Ahem 30px: ascent 24, descent 6; line-height 10: half-leading -10,
    // so each line-height box is 14 above and -4 below its baseline.
    // text-top raises by 10 (its top meets the parent's 24 ascent),
    // text-bottom lowers by 10: the line is 24 + 6 = 30 tall (Chrome's
    // vertical-align-negative-leading-001).
    try testing.expectEqual(@as(f64, 30), (try f.rect(div)).height);
    try testing.expectEqual(@as(f64, -10), (try f.rect(raised)).y);
    try testing.expectEqual(@as(f64, 0), (try f.rect(plain)).y);
    try testing.expectEqual(@as(f64, 10), (try f.rect(lowered)).y);
}

test "quirks mode: a percentage height resolves against the nearest ancestor whose height is not auto (Quirks Mode 3.5); no-quirks: it is auto" {
    for ([_]platform.QuirksMode{ .quirks, .no_quirks }) |mode| {
        var f = try Fixture.init();
        defer f.deinit();
        f.tree.quirks = mode;
        _, const body = try test_tree.page(&f.tree);
        const outer = try f.tree.element(body, "div", sized(test_tree.block(), null, 100));
        const middle = try f.tree.element(outer, "div", test_tree.block());
        var half = test_tree.block();
        half.height = LayoutLength.percentage(50);
        const inner = try f.tree.element(middle, "div", half);
        // A percentage of the viewport when no ancestor has a height.
        const top_level = try f.tree.element(body, "div", half);
        f.start();
        const expected: f64 = if (mode == .quirks) 50 else 0;
        try testing.expectEqual(expected, (try f.rect(inner)).height);
        try testing.expectEqual(@as(f64, if (mode == .quirks) 300 else 0), (try f.rect(top_level)).height);
    }
}

test "size containment sizes a box as if empty, then by contain-intrinsic-size (CSS Contain 2 3.2; CSS Sizing 4 5.1)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var contained = test_tree.block();
    contained.size_containment = .size;
    contained.contain_intrinsic_width = 70;
    contained.contain_intrinsic_height = 80;
    contained.width = .{ .kind = .max_content };
    contained.border = .{ 3, 3, 3, 3 };
    const grid = try f.tree.element(body, "div", contained);
    _ = try f.tree.element(grid, "div", sized(test_tree.block(), 500, 500));
    var empty = test_tree.block();
    empty.size_containment = .size;
    const bare = try f.tree.element(body, "div", empty);
    _ = try f.tree.element(bare, "div", sized(test_tree.block(), null, 40));
    var inline_only = test_tree.inlineBlock();
    inline_only.size_containment = .inline_size;
    const narrow = try f.tree.element(body, "div", inline_only);
    _ = try f.tree.element(narrow, "div", sized(test_tree.block(), 200, 30));
    f.start();
    try expectRect(.{ .x = 0, .y = 0, .width = 76, .height = 86 }, try f.rect(grid));
    // No intrinsic size: an auto height of 0, whatever the contents.
    try expectRect(.{ .x = 0, .y = 86, .width = 800, .height = 0 }, try f.rect(bare));
    // inline-size: the width as if empty (0), the height from the contents.
    const r = try f.rect(narrow);
    try testing.expectEqual(@as(f64, 0), r.width);
    try testing.expectEqual(@as(f64, 30), r.height);
}

test "a box with height: 0, no border, padding or content collapses through: the margins around it are one (CSS 2 8.3.1)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    _ = try f.tree.element(body, "div", sized(withMargins(test_tree.block(), .{ 0, 0, 20, 0 }), null, 10));
    const zero = try f.tree.element(body, "div", sized(withMargins(test_tree.block(), .{ 30, 0, 5, 0 }), null, 0));
    const after = try f.tree.element(body, "div", sized(withMargins(test_tree.block(), .{ 10, 0, 0, 0 }), null, 10));
    f.start();
    // 10, then one collapsed margin of max(20, 30, 5, 10).
    try testing.expectEqual(@as(f64, 40), (try f.rect(after)).y);
    try testing.expectEqual(@as(f64, 0), (try f.rect(zero)).height);
}

test "margin-trim with self-collapsing children: a self-collapsing first child's margins and the next one's start margin collapsed with them are trimmed; trailing self-collapsing children sit at the last content edge (CSS Box 4 3.3.1)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var start_trim = withMargins(test_tree.block(), .{ 10, 0, 0, 0 });
    start_trim.margin_trim_block_start = true;
    start_trim.margin_trim_block_end = true;
    const first_container = try f.tree.element(body, "div", start_trim);
    const empty_first = try f.tree.element(first_container, "div", sized(test_tree.block(), 50, 0));
    const second = try f.tree.element(first_container, "div", sized(withMargins(test_tree.block(), .{ 40, 0, 0, 0 }), 50, 50));
    var end_trim = test_tree.block();
    end_trim.margin_trim_block_end = true;
    end_trim.border = .{ 3, 0, 3, 0 };
    const last_container = try f.tree.element(body, "div", end_trim);
    _ = try f.tree.element(last_container, "div", sized(test_tree.block(), null, 94));
    const trailing_a = try f.tree.element(last_container, "div", withMargins(test_tree.block(), .{ 222, 0, 0, 0 }));
    const trailing_b = try f.tree.element(last_container, "div", withMargins(test_tree.block(), .{ 222, 0, 0, 0 }));
    f.start();
    // The container's own 10px top margin stays; nothing of its children's.
    try testing.expectEqual(@as(f64, 10), (try f.rect(first_container)).y);
    try testing.expectEqual(@as(f64, 10), (try f.rect(empty_first)).y);
    try testing.expectEqual(@as(f64, 10), (try f.rect(second)).y);
    try testing.expectEqual(@as(f64, 50), (try f.rect(first_container)).height);
    // 60: the second container; 3 border, 94 content, 3 border.
    try testing.expectEqual(@as(f64, 100), (try f.rect(last_container)).height);
    try testing.expectEqual(@as(f64, 60 + 3 + 94), (try f.rect(trailing_a)).y);
    try testing.expectEqual(@as(f64, 60 + 3 + 94), (try f.rect(trailing_b)).y);
}

test "vertical-align on atomic inlines: middle centres on the parent's x-height, top and bottom meet the line box's edges and grow it (CSS 2 10.8.1)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const p = try f.tree.element(body, "p", test_tree.block());
    _ = try f.tree.text(p, "X");
    var middle = sized(test_tree.inlineBlock(), 10, 20);
    middle.vertical_align = .{ .kind = .middle };
    const centred = try f.tree.element(p, "span", middle);
    var top_style = sized(test_tree.inlineBlock(), 10, 40);
    top_style.vertical_align = .{ .kind = .top };
    const raised = try f.tree.element(p, "span", top_style);
    var bottom_style = sized(test_tree.inlineBlock(), 10, 5);
    bottom_style.vertical_align = .{ .kind = .bottom };
    const lowered = try f.tree.element(p, "span", bottom_style);
    f.start();
    // Ahem 10px: the strut is 8 above and 2 below the baseline; x-height 8.
    // middle: its midpoint 4 above the baseline - 14 above, 6 below. So
    // without top/bottom the line is 14 + 6 = 20; the 40px top-aligned box
    // grows it to 40 below its top: baseline at 14.
    try testing.expectEqual(@as(f64, 40), (try f.rect(p)).height);
    try testing.expectEqual(@as(f64, 0), (try f.rect(centred)).y);
    try testing.expectEqual(@as(f64, 0), (try f.rect(raised)).y);
    try testing.expectEqual(@as(f64, 35), (try f.rect(lowered)).y);
}

test "an empty editing host keeps one line, its out-of-flow children being no content; a host with a line is as tall (Blink LayoutBlock::HasLineIfEmpty)" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var host = test_tree.block();
    host.line_if_empty = true;
    host.line_height = .{ .kind = .length, .value = 18 };
    const empty = try f.tree.element(body, "div", host);
    const with_absolute = try f.tree.element(body, "div", host);
    var absolute = sized(test_tree.block(), 50, 50);
    absolute.position = .absolute;
    _ = try f.tree.element(with_absolute, "div", absolute);
    const with_text = try f.tree.element(body, "div", host);
    _ = try f.tree.text(with_text, "X");
    var plain = test_tree.block();
    plain.line_height = .{ .kind = .length, .value = 18 };
    const not_editable = try f.tree.element(body, "div", plain);
    f.start();
    try testing.expectEqual(@as(f64, 18), (try f.rect(empty)).height);
    try testing.expectEqual(@as(f64, 18), (try f.rect(with_absolute)).height);
    try testing.expectEqual(@as(f64, 18), (try f.rect(with_text)).height);
    try testing.expectEqual(@as(f64, 0), (try f.rect(not_editable)).height);
}

test "a customizable select lays out its button; its picker's content only while open, out of flow below it (HTML 15.5.16)" {
    for ([_]bool{ false, true }) |open| {
        var f = try Fixture.init();
        defer f.deinit();
        _, const body = try test_tree.page(&f.tree);
        var select_style = test_tree.inlineBlock();
        select_style.base_select = true;
        select_style.picker_open = open;
        const select = try f.tree.element(body, "select", select_style);
        _ = try f.tree.element(select, "button", sized(test_tree.block(), 40, 20));
        const first = try f.tree.element(select, "option", sized(test_tree.block(), null, 10));
        _ = try f.tree.element(select, "option", sized(test_tree.block(), null, 10));
        f.start();
        // The picker never sizes the select: 40 x 20 either way.
        const r = try f.rect(select);
        try testing.expectEqual(@as(f64, 40), r.width);
        try testing.expectEqual(@as(f64, 20), r.height);
        if (open) {
            try testing.expectEqual(@as(f64, 20), (try f.rect(first)).y);
        } else {
            try testing.expectError(error.NoBox, f.rect(first));
        }
    }
}

// ---------------------------------------------------------------------------
// Memory: what a laid-out document holds ([rulings geo2-20, geo2-21]). The
// release console measured 3.8 KB per element on a 3,000-element page
// (tmp/geo2/split): every working list of the pass, every outgrown buffer of
// the box tree's lists and one LayoutStyle copy per element stayed in the
// document's arena until the next layout.
// ---------------------------------------------------------------------------

/// std.testing.allocator, counting the bytes live through it and their
/// peak; freed memory reads back as 0xAA, so a list freed while the layout
/// still reads it shows as garbage.
const CountingAllocator = struct {
    child: std.mem.Allocator = testing.allocator,
    live: usize = 0,
    peak: usize = 0,

    fn allocator(self: *CountingAllocator) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn grew(self: *CountingAllocator, old_len: usize, new_len: usize) void {
        self.live = self.live - old_len + new_len;
        self.peak = @max(self.peak, self.live);
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret_addr: usize) ?[*]u8 {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        const out = self.child.rawAlloc(len, alignment, ret_addr) orelse return null;
        self.grew(0, len);
        return out;
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) bool {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        if (!self.child.rawResize(memory, alignment, new_len, ret_addr)) return false;
        self.grew(memory.len, new_len);
        return true;
    }

    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) ?[*]u8 {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        const out = self.child.rawRemap(memory, alignment, new_len, ret_addr) orelse return null;
        self.grew(memory.len, new_len);
        return out;
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret_addr: usize) void {
        const self: *CountingAllocator = @ptrCast(@alignCast(ctx));
        @memset(memory, 0xAA);
        self.child.rawFree(memory, alignment, ret_addr);
        self.live -= memory.len;
    }
};

/// A Fixture whose Layout allocates through a CountingAllocator (the test
/// tree keeps testing.allocator, so `counting.live` is the layout's alone).
const CountedFixture = struct {
    counting: *CountingAllocator,
    tree: TestTree,
    layout: root.Layout,

    fn init(counting: *CountingAllocator) !CountedFixture {
        return .{ .counting = counting, .tree = try TestTree.init(testing.allocator), .layout = .init(counting.allocator()) };
    }

    fn deinit(self: *CountedFixture) void {
        self.layout.deinit();
        self.tree.deinit();
    }

    /// Lays the document out (a read of `node`'s box) and answers the
    /// document's layout.
    fn layOut(self: *CountedFixture, node: u64) !*root.DocumentLayout {
        self.layout.setSource(self.tree.source());
        _ = self.layout.layoutBox(TestTree.document, .{ .id = node });
        return self.layout.documents.get(TestTree.document.id) orelse error.NoLayout;
    }

    fn boxOf(doc: *root.DocumentLayout, node: u64) !*const root.box_tree.Box {
        const index = doc.tree.of(.{ .id = node }) orelse return error.NoBox;
        return doc.tree.get(index);
    }
};

test "a Box is at most 224 bytes: its element is found up the tree, a replaced box's natural size beside it" {
    try testing.expect(@sizeOf(root.box_tree.Box) <= 224);
}

test "elements whose computed values are equal share one LayoutStyle; a different value gets its own" {
    var counting: CountingAllocator = .{};
    var f = try CountedFixture.init(&counting);
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const a = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    const b = try f.tree.element(body, "div", sized(test_tree.block(), null, 10));
    const c = try f.tree.element(body, "div", sized(test_tree.block(), null, 11));
    const doc = try f.layOut(body);
    const box_a = try CountedFixture.boxOf(doc, a);
    const box_b = try CountedFixture.boxOf(doc, b);
    const box_c = try CountedFixture.boxOf(doc, c);
    try testing.expectEqual(box_a.style, box_b.style);
    try testing.expect(box_a.style != box_c.style);
    try testing.expectEqual(@as(f64, 10), box_b.height);
    try testing.expectEqual(@as(f64, 11), box_c.height);
}

test "the root's blockification changes its own copy: an element whose computed values equal the root's keeps its display" {
    var counting: CountingAllocator = .{};
    var f = try CountedFixture.init(&counting);
    defer f.deinit();
    // The root and its child compute the same values, display inline: the
    // root is blockified (Display 4 2.7), the child stays an inline box.
    const html = try f.tree.element(TestTree.document.id, "html", test_tree.inlineBox());
    const span = try f.tree.element(html, "span", test_tree.inlineBox());
    _ = try f.tree.text(span, "AB");
    const doc = try f.layOut(span);
    const root_box = try CountedFixture.boxOf(doc, html);
    const span_box = try CountedFixture.boxOf(doc, span);
    try testing.expectEqual(root.box_tree.Kind.block, root_box.kind);
    try testing.expectEqual(platform.LayoutDisplay.Outer.block, root_box.style.display.outer);
    try testing.expectEqual(root.box_tree.Kind.inline_box, span_box.kind);
    try testing.expectEqual(platform.LayoutDisplay.Outer.inline_, span_box.style.display.outer);
    try testing.expect(root_box.style != span_box.style);
}

test "the box tree's lists are the general allocator's, and a whole-document relayout reuses them" {
    var counting: CountingAllocator = .{};
    var f = try CountedFixture.init(&counting);
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const count = 5_000;
    for (0..count) |_| _ = try f.tree.element(body, "div", sized(test_tree.block(), null, 1));
    const doc = try f.layOut(body);
    try testing.expect(doc.tree.boxes.items.len >= count);
    // What a pass reads into is its scratch, reset when it is done: never
    // the lists' size.
    const in_scratch = doc.scratch.queryCapacity();
    if (in_scratch >= count * @sizeOf(root.box_tree.Box)) {
        std.debug.print("the document's scratch holds {d} bytes for {d} boxes of {d} bytes\n", .{ in_scratch, count, @sizeOf(root.box_tree.Box) });
        return error.TestUnexpectedResult;
    }
    const capacity = doc.tree.boxes.capacity;
    const held = counting.live;
    // Nothing reported: the next read lays the whole document out again.
    f.tree.touch();
    const again = try f.layOut(body);
    try testing.expectEqual(capacity, again.tree.boxes.capacity);
    try testing.expect(counting.live <= held + 4096);
}

test "a layout's working lists are freed when its formatting context is done" {
    var counting: CountingAllocator = .{};
    var f = try CountedFixture.init(&counting);
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    // One paragraph of 4,000 words: 8,000 pieces, about 150 lines.
    const words = 4_000;
    var text: std.ArrayList(u8) = .empty;
    defer text.deinit(testing.allocator);
    for (0..words) |_| try text.appendSlice(testing.allocator, "ab ");
    const p = try f.tree.element(body, "p", test_tree.block());
    _ = try f.tree.text(p, text.items);
    _ = try f.layOut(p);
    // What stays: a handful of boxes, a fragment per line and two styles
    // (the text is read from the source when laid out, never copied). The
    // pieces alone were over 250 KB.
    const limit = 100 * 1024;
    if (counting.live >= limit) {
        std.debug.print("the layout holds {d} bytes after laying out {d} words (limit {d})\n", .{ counting.live, words, limit });
        return error.TestUnexpectedResult;
    }
}

/// style-recalc.html's card (tests/perf/workloads/style-recalc.html), as the
/// release console's probe laid it out: a heading with a link and a
/// ::before, a byline with a ::after, and a list of three inline-block
/// buttons each with an inline-block ::before - 13 elements.
fn addCard(tree: *TestTree, section: u64) !void {
    var card_style = test_tree.block();
    for (0..4) |side| {
        card_style.margin[side] = LayoutLength.fixed(4);
        card_style.padding[side] = LayoutLength.fixed(2);
        card_style.border[side] = 1;
    }
    var title_style = test_tree.block();
    title_style.font_weight = 700;
    const card = try tree.element(section, "div", card_style);
    const h3 = try tree.element(card, "h3", title_style);
    _ = try tree.pseudo(h3, .before, "> ", test_tree.inlineBox());
    const link = try tree.element(h3, "a", test_tree.inlineBox());
    // The test tree keeps the slice: a literal outlives it.
    _ = try tree.text(link, "Headline 123");
    const meta = try tree.element(card, "p", test_tree.block());
    const by = try tree.element(meta, "span", test_tree.inlineBox());
    _ = try tree.text(by, "by someone");
    _ = try tree.text(meta, " ");
    const time = try tree.element(meta, "time", test_tree.inlineBox());
    _ = try tree.text(time, "today");
    _ = try tree.pseudo(meta, .after, " *", test_tree.inlineBox());
    const list = try tree.element(card, "ul", test_tree.block());
    var marker_style = test_tree.inlineBlock();
    marker_style.width = LayoutLength.fixed(4);
    for ([_][]const u8{ "a", "b", "c" }) |label| {
        const item = try tree.element(list, "li", test_tree.block());
        const button = try tree.element(item, "a", test_tree.inlineBlock());
        _ = try tree.pseudo(button, .before, "", marker_style);
        _ = try tree.text(button, label);
    }
}

test "a laid-out document holds under 1 KB per element (style-recalc.html's 3,000-element page)" {
    var counting: CountingAllocator = .{};
    var f = try CountedFixture.init(&counting);
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    const section = try f.tree.element(body, "div", test_tree.block());
    const cards = 250;
    for (0..cards) |_| try addCard(&f.tree, section);
    const elements = 3 + 13 * cards;
    _ = try f.layOut(body);
    const per_element = counting.live / elements;
    if (per_element >= 1024) {
        std.debug.print("the layout holds {d} bytes for {d} elements: {d} per element (peak {d})\n", .{ counting.live, elements, per_element, counting.peak });
        return error.TestUnexpectedResult;
    }
}

test "each nesting depth has a scratch arena of its own: a hundred deeper ones arriving never move a shallower one's lists" {
    var scratch: root.block.Scratch = .init(testing.allocator);
    defer scratch.deinit();
    const outer = try scratch.enter();
    var kept: std.ArrayList(u32) = .empty;
    for (0..1000) |i| try kept.append(outer.allocator(), @intCast(i));
    var levels: [100]root.block.Scratch.Level = undefined;
    for (&levels) |*level| {
        level.* = try scratch.enter();
        _ = try level.allocator().alloc(u8, 4096);
    }
    var at = levels.len;
    while (at > 0) {
        at -= 1;
        levels[at].leave();
    }
    try testing.expectEqual(@as(usize, 1), scratch.depth);
    for (kept.items, 0..) |value, i| try testing.expectEqual(@as(u32, @intCast(i)), value);
    outer.leave();
    try testing.expectEqual(@as(usize, 0), scratch.depth);
}

test "an inline formatting context forty inline-blocks deep lays out, each depth's lines in its own arena" {
    var f = try Fixture.init();
    defer f.deinit();
    _, const body = try test_tree.page(&f.tree);
    var parent = body;
    var outermost: u64 = 0;
    for (0..40) |i| {
        parent = try f.tree.element(parent, "span", test_tree.inlineBlock());
        if (i == 0) outermost = parent;
    }
    _ = try f.tree.text(parent, "AB");
    f.start();
    // Ahem at 10px: "AB" is 20px wide, and every inline-block shrinks to it.
    try testing.expectEqual(@as(f64, 20), (try f.rect(parent)).width);
    try testing.expectEqual(@as(f64, 20), (try f.rect(outermost)).width);
}
