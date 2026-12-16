//! The DOMSnapshot domain against Chrome (lane cdp2a, GitHub #503; #47's
//! "each domain has commands and events matching Chrome 157 in a raw-CDP
//! differential"): one page with every kind of node a snapshot's node tree
//! describes, DOMSnapshot's four commands, each answer compared with what
//! Chrome for Testing 157.0.8103.78 sent for the same steps
//! (tests/devtools/fixtures/cdp2a-dom-snapshot-chrome157-trace.txt; the
//! harness and how to record: cdp2a_trace.zig).
//!
//! What the canonical form changes, and why:
//! - captureSnapshot's string table is resolved: every index becomes its
//!   string (-1, the empty string, null) and the table itself is left out,
//!   so the order in which each browser added strings does not matter -
//!   Blink adds them in visit order (AddString), which the node rows check;
//! - captureSnapshot's node table becomes one row per node, its rare data
//!   (RareStringData, RareBooleanData, RareIntegerData) folded into the rows
//!   it names;
//! - geometry the layout protocol does not answer yet (GitHub #53) is left
//!   out: captureSnapshot's layout tree (`layout`: bounds, the computed
//!   styles that hang off its entries, layout text, stacking contexts, paint
//!   orders, offset/client/scroll rects, blended background colors, text
//!   color opacities), its `textBoxes`, a document's scrollOffsetX/Y and
//!   contentWidth/Height; getSnapshot's layoutTreeNodes, the computedStyles
//!   that hang off them, each node's layoutNodeIndex and a document's
//!   scrollOffsetX/Y. Crane's platforms have no layout, so every node answers
//!   as Blink's does for a node with no LayoutObject;
//! - getSnapshot's flat list becomes the tree its indexes describe (children,
//!   pseudo-elements, a frame owner's content document), with the nodes of
//!   user-agent shadow trees set apart - Chrome's form controls' insides,
//!   which Crane does not have (main, 12:25 AM ET 2026-11-24, the a11y1 trace
//!   test's ruling: a later devtools-fidelity item) - each such node's
//!   page-DOM descendants given to its nearest page ancestor;
//! - backendNodeIds, frame ids and script ids are renamed by first
//!   appearance (the browsers' own numbers and tokens).

const std = @import("std");
const trace = @import("cdp2a_trace.zig");

test {
    _ = trace;
}

/// Every field of a snapshot's node tree: a doctype with public and system
/// ids, a comment, text, attributes, a text field's value, a checked
/// checkbox and radio button, a textarea, a select with a selected option,
/// an image (currentSrc), an iframe's srcdoc document (its own
/// DocumentSnapshot), an open shadow root with a slot, ::before, ::after and
/// ::marker, a template, an element with a click listener, a link, an
/// editable element and a button; the content-language pragma and the
/// title for the document's own fields.
const html =
    \\<!DOCTYPE html PUBLIC "-//W3C//DTD HTML 4.01//EN" "http://www.w3.org/TR/html4/strict.dtd">
    \\<html lang=en><head><meta charset=utf-8><meta http-equiv=content-language content=fr><title>Snapshot page</title>
    \\<style>.b::before { content: 'B'; } .b::after { content: 'A'; } li { color: green; }</style></head>
    \\<body><!-- a comment --><p class=b id=pseudo>text</p><ul><li>item</li></ul>
    \\<input id=field value=typed><input type=checkbox id=box checked><input type=radio name=r id=r1><input type=radio name=r id=r2 checked>
    \\<textarea id=area>area text</textarea><select id=choice><option>a</option><option selected>b</option></select>
    \\<img id=pic src="data:image/gif;base64,R0lGODlhAQABAIAAAP///wAAACH5BAEAAAAALAAAAAABAAEAAAICRAEAOw==">
    \\<iframe id=frame srcdoc="<!doctype html><title>Inner</title><p id=inner>framed</p>"></iframe>
    \\<div id=host><span slot=s>light</span></div><template id=tpl><b>template</b></template>
    \\<div id=listened>listened</div><a id=link href="#top">link</a><div id=editable contenteditable>editable</div><button id=button>button</button>
    \\<script>
    \\document.getElementById('host').attachShadow({mode: 'open'}).innerHTML = '<slot name=s></slot><i>shadow</i>';
    \\document.getElementById('listened').addEventListener('click', function onClick() {});
    \\</script></body></html>
;

const steps = [_]trace.Step{
    .{ .label = "disable-before-enable", .method = "DOMSnapshot.disable" },
    .{ .label = "capture", .method = "DOMSnapshot.captureSnapshot", .params = "{\"computedStyles\":[\"display\",\"color\"],\"includePaintOrder\":true,\"includeDOMRects\":true,\"includeBlendedBackgroundColors\":true,\"includeTextColorOpacities\":true}" },
    .{ .label = "capture-unknown-property", .method = "DOMSnapshot.captureSnapshot", .params = "{\"computedStyles\":[\"display\",\"not-a-property\"]}" },
    .{ .label = "capture-custom-property", .method = "DOMSnapshot.captureSnapshot", .params = "{\"computedStyles\":[\"--custom\"]}" },
    .{ .label = "getSnapshot", .method = "DOMSnapshot.getSnapshot", .params = "{\"computedStyleWhitelist\":[\"display\"],\"includeEventListeners\":true,\"includePaintOrder\":true,\"includeUserAgentShadowTree\":true}" },
    .{ .label = "enable", .method = "DOMSnapshot.enable" },
    .{ .label = "enable-again", .method = "DOMSnapshot.enable" },
    // Nodes inserted while the agent is enabled carry the URL of the script
    // that inserted them (Blink's GetOriginUrl): an evaluated script has
    // none, so the document's URL; code with a sourceURL, that URL. A child
    // whose origin equals its parent's is not marked.
    .{ .label = "insert", .method = "script", .params = "const s = document.createElement('section'); s.id = 'added'; s.innerHTML = '<em>new</em>'; document.body.append(s); eval(\"const q = document.createElement('q'); q.textContent = 'quoted'; document.getElementById('added').append(q);\\n//# sourceURL=inserter.js\"); document.getElementById('pseudo').firstChild.data = 'changed';" },
    .{ .label = "capture-enabled", .method = "DOMSnapshot.captureSnapshot", .params = "{\"computedStyles\":[]}" },
    .{ .label = "getSnapshot-enabled", .method = "DOMSnapshot.getSnapshot", .params = "{\"computedStyleWhitelist\":[]}" },
    .{ .label = "disable", .method = "DOMSnapshot.disable" },
    .{ .label = "capture-after-disable", .method = "DOMSnapshot.captureSnapshot", .params = "{\"computedStyles\":[]}" },
};

const Allocator = std.mem.Allocator;
const Value = std.json.Value;

/// String-table index `value` as its string; -1 (the empty string) and an
/// index outside the table as null.
fn stringAt(strings: []const Value, value: Value) Value {
    if (value != .integer or value.integer < 0) return .null;
    const i: usize = @intCast(value.integer);
    if (i >= strings.len) return .null;
    return strings[i];
}

/// The rare fields of a NodeTreeSnapshot and what their values are.
const RareKind = enum { string, boolean, integer };
const rare_fields = [_]struct { name: []const u8, kind: RareKind }{
    .{ .name = "shadowRootType", .kind = .string },
    .{ .name = "textValue", .kind = .string },
    .{ .name = "inputValue", .kind = .string },
    .{ .name = "inputChecked", .kind = .boolean },
    .{ .name = "optionSelected", .kind = .boolean },
    .{ .name = "contentDocumentIndex", .kind = .integer },
    .{ .name = "pseudoType", .kind = .string },
    .{ .name = "pseudoIdentifier", .kind = .string },
    .{ .name = "isClickable", .kind = .boolean },
    .{ .name = "currentSourceURL", .kind = .string },
    .{ .name = "originURL", .kind = .string },
};

/// The fields of a DocumentSnapshot that are string-table indexes.
const document_strings = [_][]const u8{ "documentURL", "title", "baseURL", "contentLanguage", "encodingName", "publicId", "systemId", "frameId" };

fn arrayOf(value: ?Value) []const Value {
    const v = value orelse return &.{};
    if (v != .array) return &.{};
    return v.array.items;
}

/// A NodeTreeSnapshot as one row per node, strings resolved.
fn nodeRows(arena: Allocator, strings: []const Value, nodes: Value) !Value {
    if (nodes != .object) return nodes;
    const names = arrayOf(nodes.object.get("nodeName"));
    var rows: std.json.Array = .init(arena);
    for (0..names.len) |i| {
        var row: std.json.ObjectMap = .empty;
        if (arrayOf(nodes.object.get("parentIndex")).len > i) try row.put(arena, "parentIndex", arrayOf(nodes.object.get("parentIndex"))[i]);
        if (arrayOf(nodes.object.get("nodeType")).len > i) try row.put(arena, "nodeType", arrayOf(nodes.object.get("nodeType"))[i]);
        try row.put(arena, "nodeName", stringAt(strings, names[i]));
        if (arrayOf(nodes.object.get("nodeValue")).len > i) try row.put(arena, "nodeValue", stringAt(strings, arrayOf(nodes.object.get("nodeValue"))[i]));
        if (arrayOf(nodes.object.get("backendNodeId")).len > i) try row.put(arena, "backendNodeId", arrayOf(nodes.object.get("backendNodeId"))[i]);
        if (arrayOf(nodes.object.get("attributes")).len > i) {
            var attributes: std.json.Array = .init(arena);
            for (arrayOf(arrayOf(nodes.object.get("attributes"))[i])) |a| try attributes.append(stringAt(strings, a));
            try row.put(arena, "attributes", .{ .array = attributes });
        }
        try rows.append(.{ .object = row });
    }
    for (rare_fields) |field| {
        const data = nodes.object.get(field.name) orelse continue;
        if (data != .object) continue;
        const indexes = arrayOf(data.object.get("index"));
        const values = arrayOf(data.object.get("value"));
        for (indexes, 0..) |index, k| {
            if (index != .integer or index.integer < 0 or index.integer >= rows.items.len) continue;
            const row = &rows.items[@intCast(index.integer)].object;
            const value: Value = switch (field.kind) {
                .boolean => .{ .bool = true },
                .integer => if (k < values.len) values[k] else .null,
                .string => if (k < values.len) stringAt(strings, values[k]) else .null,
            };
            try row.put(arena, field.name, value);
        }
    }
    return .{ .array = rows };
}

/// captureSnapshot's answer with its strings resolved and its node tables
/// as rows; the table itself goes.
fn canonicalCapture(arena: Allocator, value: *Value) !void {
    const strings = arrayOf(value.object.get("strings"));
    _ = value.object.orderedRemove("strings");
    const documents = value.object.getPtr("documents") orelse return;
    if (documents.* != .array) return;
    for (documents.array.items) |*document| {
        if (document.* != .object) continue;
        for (document_strings) |name| {
            const ptr = document.object.getPtr(name) orelse continue;
            ptr.* = stringAt(strings, ptr.*);
        }
        if (document.object.getPtr("nodes")) |nodes| nodes.* = try nodeRows(arena, strings, nodes.*);
    }
}

/// The getSnapshot fields that index domNodes: replaced by the nodes
/// themselves.
const index_fields = [_][]const u8{ "childNodeIndexes", "pseudoElementIndexes", "contentDocumentIndex" };

fn isUserAgentNode(node: Value) bool {
    if (node != .object) return false;
    const kind = node.object.get("shadowRootType") orelse return false;
    return kind == .string and std.mem.eql(u8, kind.string, "user-agent");
}

/// Append domNodes[index] to `out` as a tree - or, for a node of a
/// user-agent shadow tree, its page-DOM descendants in its place.
fn treeOf(arena: Allocator, nodes: []const Value, index: Value, depth: usize, out: *std.json.Array) !void {
    if (index != .integer or index.integer < 0 or index.integer >= nodes.len) return;
    if (depth > 4096) return error.TooDeep;
    const node = nodes[@intCast(index.integer)];
    if (node != .object) return;
    if (isUserAgentNode(node)) {
        for (arrayOf(node.object.get("childNodeIndexes"))) |child| try treeOf(arena, nodes, child, depth + 1, out);
        return;
    }
    var copy: std.json.ObjectMap = .empty;
    var it = node.object.iterator();
    while (it.next()) |entry| {
        const key = entry.key_ptr.*;
        const is_index = for (index_fields) |f| {
            if (std.mem.eql(u8, f, key)) break true;
        } else false;
        if (!is_index) try copy.put(arena, key, entry.value_ptr.*);
    }
    var children: std.json.Array = .init(arena);
    for (arrayOf(node.object.get("childNodeIndexes"))) |child| try treeOf(arena, nodes, child, depth + 1, &children);
    if (children.items.len != 0) try copy.put(arena, "children", .{ .array = children });
    var pseudos: std.json.Array = .init(arena);
    for (arrayOf(node.object.get("pseudoElementIndexes"))) |p| try treeOf(arena, nodes, p, depth + 1, &pseudos);
    if (pseudos.items.len != 0) try copy.put(arena, "pseudoElements", .{ .array = pseudos });
    if (node.object.get("contentDocumentIndex")) |content| {
        var document: std.json.Array = .init(arena);
        try treeOf(arena, nodes, content, depth + 1, &document);
        if (document.items.len == 1) try copy.put(arena, "contentDocument", document.items[0]);
    }
    try out.append(.{ .object = copy });
}

/// getSnapshot's answer with its node list as a tree from the document.
fn canonicalGetSnapshot(arena: Allocator, value: *Value) !void {
    const list = value.object.getPtr("domNodes") orelse return;
    const nodes = arrayOf(list.*);
    var root: std.json.Array = .init(arena);
    if (nodes.len != 0) try treeOf(arena, nodes, .{ .integer = 0 }, 0, &root);
    list.* = .{ .array = root };
}

fn rewrite(arena: Allocator, method: []const u8, value: *Value) anyerror!void {
    if (value.* != .object) return;
    if (std.mem.eql(u8, method, "DOMSnapshot.captureSnapshot")) {
        try canonicalCapture(arena, value);
    } else if (std.mem.eql(u8, method, "DOMSnapshot.getSnapshot")) {
        try canonicalGetSnapshot(arena, value);
    }
}

test "the DOMSnapshot domain's answers for one page and one list of commands equal Chrome 157's, step by step" {
    try trace.run(.{
        .name = "dom-snapshot",
        .html = html,
        .steps = &steps,
        .events = &.{"DOMSnapshot."},
        .fixture = "cdp2a-dom-snapshot-chrome157-trace.txt",
        .canon = .{
            .renames = &.{
                .{ .key = "backendNodeId", .kind = "backend" },
                .{ .key = "frameId", .kind = "frame" },
                .{ .key = "scriptId", .kind = "script" },
            },
            // Geometry the layout protocol does not answer yet (GitHub #53):
            // see the file's comment.
            .dropped = &.{ "layout", "textBoxes", "scrollOffsetX", "scrollOffsetY", "contentWidth", "contentHeight", "layoutTreeNodes", "computedStyles", "layoutNodeIndex" },
            .rewrite = rewrite,
        },
        .deviations = &deviations,
    });
}

/// Where Crane's answer differs from Chrome's, and why.
const deviations = [_]trace.Deviation{
    // getSnapshot with includeUserAgentShadowTree: Chrome's flat tree under
    // a textarea is its user-agent shadow tree (the inner editor, set apart
    // by the canonical form), and the textarea's own text child is no part
    // of it (FlatTreeTraversal: a host's light children are only where a
    // slot takes them, and the inner editor has none). Crane's form controls
    // have no user-agent shadow trees (main, 12:25 AM ET 2026-11-24, the
    // a11y1 trace test's ruling: a later devtools-fidelity item), so its
    // textarea's flat-tree child is its text, as Chrome's is without
    // includeUserAgentShadowTree (getSnapshot-enabled).
    .{
        .chrome = "{attributes:[{name:\"id\",value:\"area\"}],backendNodeId:backend29,nodeName:\"TEXTAREA\",nodeType:1,nodeValue:\"\",textValue:\"area text\"}",
        .crane = "{attributes:[{name:\"id\",value:\"area\"}],backendNodeId:backend29,children:[{backendNodeId:backend30,nodeName:\"#text\",nodeType:3,nodeValue:\"area text\"}],nodeName:\"TEXTAREA\",nodeType:1,nodeValue:\"\",textValue:\"area text\"}",
    },
};

test "the canonical form resolves captureSnapshot's strings into one row per node, rare data folded in" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var capture = try std.json.parseFromSliceLeaky(Value, arena,
        \\{"documents":[{"documentURL":0,"title":-1,"frameId":1,"nodes":{"parentIndex":[-1,0],"nodeType":[9,1],"nodeName":[2,3],"nodeValue":[-1,-1],"backendNodeId":[5,6],"attributes":[[],[4,0]],"inputValue":{"index":[1],"value":[-1]},"isClickable":{"index":[1],"value":[]},"contentDocumentIndex":{"index":[1],"value":[1]}},"layout":{"nodeIndex":[]}}],"strings":["u","F","#document","INPUT","value"]}
    , .{});
    try rewrite(arena, "DOMSnapshot.captureSnapshot", &capture);
    try std.testing.expect(capture.object.get("strings") == null);
    const document = capture.object.get("documents").?.array.items[0];
    try std.testing.expectEqualStrings("u", document.object.get("documentURL").?.string);
    try std.testing.expect(document.object.get("title").? == .null);
    const rows = document.object.get("nodes").?.array.items;
    try std.testing.expectEqual(@as(usize, 2), rows.len);
    try std.testing.expectEqualStrings("#document", rows[0].object.get("nodeName").?.string);
    const input = rows[1].object;
    try std.testing.expectEqualStrings("INPUT", input.get("nodeName").?.string);
    try std.testing.expectEqualStrings("value", input.get("attributes").?.array.items[0].string);
    try std.testing.expectEqualStrings("u", input.get("attributes").?.array.items[1].string);
    try std.testing.expect(input.get("inputValue").? == .null);
    try std.testing.expect(input.get("isClickable").?.bool);
    try std.testing.expectEqual(@as(i64, 1), input.get("contentDocumentIndex").?.integer);
}

test "the canonical form makes getSnapshot's list a tree and sets user-agent shadow nodes apart, their page descendants kept" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    // A document whose select has a user-agent shadow tree holding a slot
    // its option is assigned to, and a text of its own.
    var answer = try std.json.parseFromSliceLeaky(Value, arena,
        \\{"domNodes":[{"nodeName":"#document","childNodeIndexes":[1]},{"nodeName":"SELECT","childNodeIndexes":[2],"layoutNodeIndex":0},{"nodeName":"SLOT","shadowRootType":"user-agent","childNodeIndexes":[3,4]},{"nodeName":"#text","shadowRootType":"user-agent"},{"nodeName":"OPTION","pseudoElementIndexes":[5]},{"nodeName":"::before"}]}
    , .{});
    try rewrite(arena, "DOMSnapshot.getSnapshot", &answer);
    const root = answer.object.get("domNodes").?.array.items;
    try std.testing.expectEqual(@as(usize, 1), root.len);
    const select = root[0].object.get("children").?.array.items[0].object;
    try std.testing.expectEqualStrings("SELECT", select.get("nodeName").?.string);
    try std.testing.expect(select.get("childNodeIndexes") == null);
    const options = select.get("children").?.array.items;
    try std.testing.expectEqual(@as(usize, 1), options.len);
    try std.testing.expectEqualStrings("OPTION", options[0].object.get("nodeName").?.string);
    try std.testing.expectEqualStrings("::before", options[0].object.get("pseudoElements").?.array.items[0].object.get("nodeName").?.string);
}
