//! GitHub #624: an <area>'s image - the image whose usemap names the area's
//! map - is asked for by the accessibility tree (each area's hidden checks,
//! dom.accessibility.imageForArea) and by focus (each area's focusability,
//! html.focus.isFocusableArea). Each question walked the whole document,
//! once for the images and once more per image for its map: on a page whose
//! image map comes late, the tree's cost grew with areas times nodes. A
//! document's image maps are now one index at the document's tree version
//! (dom.image_maps), made by one walk (counted through the Accessibility
//! domain: tests/devtools/snap2_image_map_walks_test.zig). These tests hold:
//! - the answers: the first image (tree order) whose usemap names the area's
//!   nearest map, by its id or name, the first map with that key winning;
//! - a change between two questions is seen (the index is the version's);
//! - a shadow tree's area finds its image in its own tree;
//! - a removed <img> or <map> is neither kept alive nor read.

const std = @import("std");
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

fn namespacedAttributes() !void {
    const page = try helpers.Page.open();
    defer page.close();
    try setBody(page, "<img id=ni alt=n><map name=ns><area id=na href='#n' alt=n></map>" ++
        "<img id=mi usemap='#nm' alt=m><map id=nmap><area id=ma href='#m' alt=m></map>");
    // A usemap, and a map's name, set in a namespace with no prefix: their
    // qualified names are "usemap" and "name", but the spec's "has a usemap
    // attribute" and "has a name attribute" are the null-namespace ones.
    try page.run(
        \\document.getElementById('ni').setAttributeNS('urn:x', 'usemap', '#ns');
        \\document.getElementById('nmap').setAttributeNS('urn:x', 'name', 'nm');
    );
    try testing.expectEqualStrings("", try imageOf(page, "na"));
    try testing.expectEqualStrings("", try imageOf(page, "ma"));
    // Focus reads the same attributes (it read them by qualified name
    // before the index, and found both images).
    try testing.expect(!html.focus.isFocusableArea(try byId(page, "na")));
    try testing.expect(!html.focus.isFocusableArea(try byId(page, "ma")));
    // The null-namespace ones name them. (setAttribute would change the
    // namespaced attributes: DOM's setAttribute finds an attribute by its
    // qualified name.)
    try page.run(
        \\document.getElementById('ni').setAttributeNS(null, 'usemap', '#ns');
        \\document.getElementById('nmap').setAttributeNS(null, 'name', 'nm');
    );
    try testing.expectEqualStrings("ni", try imageOf(page, "na"));
    try testing.expectEqualStrings("mi", try imageOf(page, "ma"));
    try testing.expect(html.focus.isFocusableArea(try byId(page, "na")));
    try testing.expect(html.focus.isFocusableArea(try byId(page, "ma")));
}

test "a usemap or a map's name set in a namespace names nothing, for the accessibility tree and focus alike" {
    try helpers.onFreshThread(namespacedAttributes);
}

fn usemapRule() !void {
    const page = try helpers.Page.open();
    defer page.close();
    const area = "shape=rect coords='0,0,10,10'";
    try setBody(page, "<img id=i1 usemap='page.html#m1' width=10 height=10 alt=1><map name=m1><area id=a1 href='#a' " ++ area ++ "></map>" ++
        "<img id=i2 usemap='# ' width=10 height=10 alt=2><map name=' '><area id=a2 href='#b' " ++ area ++ "></map>" ++
        "<img id=i3 usemap='#m3 ' width=10 height=10 alt=3><map name=m3><area id=a3 href='#c' " ++ area ++ "></map>" ++
        "<img id=i4 usemap='m4' width=10 height=10 alt=4><map name=m4><area id=a4 href='#d' " ++ area ++ "></map>" ++
        "<img id=i5 usemap=' #m5' width=10 height=10 alt=5><map name=m5><area id=a5 href='#e' " ++ area ++ "></map>" ++
        "<img id=i6 width=10 height=10 alt=6><map name=m6><area id=a6 href='#f' " ++ area ++ "></map>");
    try page.run("document.getElementById('i6').setAttributeNS('urn:x', 'usemap', '#m6')");
    // HTML 2.3.9: what follows the first "#", untrimmed, when not empty.
    const Case = struct { image: []const u8, area: []const u8, uses_map: bool };
    const cases = [_]Case{
        .{ .image = "i1", .area = "a1", .uses_map = true }, // text before the "#"
        .{ .image = "i2", .area = "a2", .uses_map = true }, // a map named " "
        .{ .image = "i3", .area = "a3", .uses_map = false }, // names "m3 ", no such map
        .{ .image = "i4", .area = "a4", .uses_map = false }, // no "#"
        .{ .image = "i5", .area = "a5", .uses_map = true }, // a space before the "#"
        .{ .image = "i6", .area = "a6", .uses_map = false }, // a usemap in a namespace is none
    };
    for (cases) |case| {
        const image = try byId(page, case.image);
        const area_element = try byId(page, case.area);
        // The accessibility tree's image, focus and the hit test agree.
        try testing.expectEqualStrings(if (case.uses_map) case.image else "", try imageOf(page, case.area));
        try testing.expectEqual(case.uses_map, html.focus.isFocusableArea(area_element));
        const hit = html.user_input.hitTest(image, 0, 0);
        if ((hit == area_element) != case.uses_map) std.debug.print("hit test of #{s}: {s}\n", .{ case.image, if (hit == image) "the image" else "another element" });
        try testing.expectEqual(case.uses_map, hit == area_element);
    }
}

test "an image's map by the spec's hash-name rule, for the accessibility tree, focus and the hit test alike" {
    try helpers.onFreshThread(usemapRule);
}
