//! GitHub #624: an <area>'s image - the image whose usemap names the area's
//! map - is asked for by the accessibility tree (each area's hidden checks,
//! dom.accessibility.imageForArea) and by focus (each area's focusability,
//! html.focus.isFocusableArea). Each question walked the whole document,
//! once for the images and once more per image for its map: on a page whose
//! image map comes late, the tree's cost grew with areas times nodes. A
//! document's image maps are now one index at the document's tree version
//! (dom.image_maps), made by one walk. These tests hold:
//! - one accessibility tree of a page with 50 areas walks the document at
//!   most once for its image maps, and asks the index for each area;
//! - the answers: the first image (tree order) whose usemap names the area's
//!   nearest map, by its id or name, the first map with that key winning;
//! - a change between two questions is seen (the index is the version's);
//! - a shadow tree's area finds its image in its own tree;
//! - a removed <img> or <map> is neither kept alive nor read.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const html = @import("html");
const helpers = @import("edges_node_holders_helpers.zig");

fn documentOf(page: helpers.Page) *runtime.Instance {
    return page.browser.current_context.?.document_instance.?;
}

fn byId(page: helpers.Page, id: []const u8) !*runtime.Instance {
    return (try interfaces.Document.call_getElementById(documentOf(page), runtime.DOMString.initInterned(id))) orelse {
        std.debug.print("no element #{s}\n", .{id});
        return error.NoElement;
    };
}

/// innerHTML of the body, set by script.
fn setBody(page: helpers.Page, markup: []const u8) !void {
    const source = try std.fmt.allocPrint(testing.allocator, "document.body.innerHTML = `{s}`", .{markup});
    defer testing.allocator.free(source);
    try page.run(source);
}

/// 2,000 paragraphs, then the image and its map of 50 areas: the image map
/// comes last, where a walk from the root to the image is longest. OWNED by
/// std.testing.allocator.
fn lateMap() ![]u8 {
    var body: std.Io.Writer.Allocating = .init(testing.allocator);
    errdefer body.deinit();
    for (0..2000) |i| try body.writer.print("<p>text {d}</p>", .{i});
    try body.writer.writeAll("<img usemap='#m' alt=m><map name=m>");
    for (0..50) |i| try body.writer.print("<area href='#a{d}' alt='area {d}' shape=rect coords='0,0,1,1'>", .{ i, i });
    try body.writer.writeAll("</map>");
    return body.toOwnedSlice();
}

fn treeWalksOnce() !void {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const page = try helpers.Page.open();
    defer page.close();
    const markup = try lateMap();
    defer testing.allocator.free(markup);
    try setBody(page, markup);
    const document = documentOf(page);
    const before = dom.tree_ordered_map.imageMapCounts(document);
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    var tree = try dom.accessibility_tree.Tree.build(arena_state.allocator(), document, html.accessibility_host.options);
    tree.deinit();
    const after = dom.tree_ordered_map.imageMapCounts(document);
    const walks = after.walks - before.walks;
    const lookups = after.lookups - before.lookups;
    if (walks > 1 or lookups < 50) std.debug.print("one accessibility tree, 50 areas: {d} walks of the document, {d} image-map lookups\n", .{ walks, lookups });
    // The index answered every area (it engaged) ...
    try testing.expect(lookups >= 50);
    // ... from one walk of the document.
    try testing.expect(walks <= 1);
}

test "one accessibility tree of a page with 50 areas walks the document at most once for its image maps" {
    try helpers.onFreshThread(treeWalksOnce);
}

/// imageForArea's answer for area `#area`: the id of the image, or "".
fn imageOf(page: helpers.Page, area: []const u8) ![]const u8 {
    const image = dom.accessibility.imageForArea(try byId(page, area)) orelse return "";
    const id = dom.accessibility.attribute(image, "id") orelse return "?";
    return id;
}

const answers_page =
    \\<img id=i1 usemap='#first' alt=a><img id=i2 usemap='#first' alt=b><img id=i3 usemap='#byid' alt=c>
    \\<img id=i4 usemap='nohash' alt=d><img id=i5 usemap='#' alt=e><img id=i8 usemap='page.html#dup' alt=h>
    \\<map name=first><area id=a1 href='#x' alt=x><map name=inner><area id=a2 href='#y' alt=y></map></map>
    \\<map id=byid><area id=a3 href='#z' alt=z></map>
    \\<map name=lonely><area id=a4 href='#w' alt=w></map>
    \\<map name=dup id=d1><area id=a5 href='#v' alt=v></map><map name=dup id=d2><area id=a6 href='#u' alt=u></map>
    \\<img id=i6 usemap='#inner' alt=f>
;

fn answers() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try setBody(page, answers_page);
    // The first image using the map; the nearest map of a nested area.
    try testing.expectEqualStrings("i1", try imageOf(page, "a1"));
    try testing.expectEqualStrings("i6", try imageOf(page, "a2"));
    // A map named by its id.
    try testing.expectEqualStrings("i3", try imageOf(page, "a3"));
    // No image uses it.
    try testing.expectEqualStrings("", try imageOf(page, "a4"));
    // Two maps with one name: the first in tree order is the image's map.
    try testing.expectEqualStrings("i8", try imageOf(page, "a5"));
    try testing.expectEqualStrings("", try imageOf(page, "a6"));
    // Focus reads the same association: an area of a map with a rendered
    // image is focusable (a nested area through its outer map's image too),
    // one with no image is not.
    try testing.expect(html.focus.isFocusableArea(try byId(page, "a1")));
    try testing.expect(html.focus.isFocusableArea(try byId(page, "a2")));
    try testing.expect(!html.focus.isFocusableArea(try byId(page, "a4")));
    try testing.expect(!html.focus.isFocusableArea(try byId(page, "a6")));

    // A change between two questions is seen.
    try page.run("document.getElementById('i1').setAttribute('usemap', '#byid')");
    try testing.expectEqualStrings("i2", try imageOf(page, "a1"));
    try testing.expectEqualStrings("i1", try imageOf(page, "a3"));
    try page.run("document.getElementById('d1').removeAttribute('name')");
    try testing.expectEqualStrings("", try imageOf(page, "a5"));
    try testing.expectEqualStrings("i8", try imageOf(page, "a6"));
    try page.run("document.getElementById('i2').remove(); document.getElementById('i1').remove()");
    try testing.expectEqualStrings("", try imageOf(page, "a1"));
    try testing.expect(!html.focus.isFocusableArea(try byId(page, "a1")));
}

test "an area's image: the first image whose usemap names its nearest map, by id or name; a change between two questions is seen" {
    try helpers.onFreshThread(answers);
}

fn shadowTree() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try setBody(page, "<div id=host></div><img id=outer usemap='#s' alt=o><map name=s><area id=doc href='#d' alt=d></map>");
    try page.run(
        \\const root = document.getElementById('host').attachShadow({ mode: 'open' });
        \\root.innerHTML = "<img id=inner usemap='#s' alt=i><map name=s><area id=shadowed href='#e' alt=e></map>";
    );
    const shadow_root = (try interfaces.Element.get_shadowRoot(try byId(page, "host"))) orelse return error.NoShadowRoot;
    const area = (try interfaces.DocumentFragment.call_getElementById(shadow_root, runtime.DOMString.initInterned("shadowed"))) orelse return error.NoArea;
    const image = dom.accessibility.imageForArea(area) orelse return error.NoImage;
    try testing.expectEqualStrings("inner", dom.accessibility.attribute(image, "id").?);
    try testing.expectEqualStrings("outer", try imageOf(page, "doc"));
}

test "a shadow tree's area finds its image in its own tree" {
    try helpers.onFreshThread(shadowTree);
}

fn removedNotKept() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try setBody(page, "<img id=gone usemap='#g' alt=g><map id=gonemap name=g><area id=ga href='#g' alt=g></map>" ++
        "<img id=kept usemap='#k' alt=k><map name=k><area id=ka href='#k' alt=k></map>");
    // The index is made, holding the image and the map about to go.
    try testing.expectEqualStrings("gone", try imageOf(page, "ga"));
    try testing.expectEqualStrings("kept", try imageOf(page, "ka"));
    try page.run(
        \\globalThis.refs = [new WeakRef(document.getElementById('gone')), new WeakRef(document.getElementById('gonemap'))];
        \\document.getElementById('gone').remove();
        \\document.getElementById('gonemap').remove();
    );
    // Freed, their slots handed to new nodes of the same types.
    try page.turn();
    const collected = try page.evaluate("collectNow(), refs.map((r) => r.deref() === undefined).join(',')");
    defer testing.allocator.free(collected);
    try testing.expectEqualStrings("true,true", collected);
    // Read at the new version: the kept image, never the freed ones.
    try testing.expectEqualStrings("kept", try imageOf(page, "ka"));
    try testing.expect(html.focus.isFocusableArea(try byId(page, "ka")));
}

test "a removed image or map is neither kept alive nor read: the next question is the new version's" {
    try helpers.onFreshThread(removedNotKept);
}
