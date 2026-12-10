//! HTMLAllCollection's "all"-named lookups (HTML 2.6.4.1) through
//! dom.tree_ordered_map's walk-only NamedKind.all: the answers follow HTML's
//! rule - an "all"-named element (a, button, embed, form, frame, frameset,
//! iframe, img, input, map, meta, object, select, textarea) by its name
//! attribute, any element by its ID - and the kind costs the maps nothing:
//! no map keeps it, so inserting and removing elements with such names
//! allocates nothing there (GH #308; the cost condition of its review).
const std = @import("std");
const dom = @import("dom");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const testing = std.testing;
const map = dom.tree_ordered_map;

const html_ns = "http://www.w3.org/1999/xhtml";

fn str(value: []const u8) runtime.DOMString {
    return runtime.DOMString.initInterned(value);
}

fn element(document: *runtime.Instance, local_name: []const u8) !*runtime.Instance {
    return interfaces.Document.call_createElementNS(document, str(html_ns), str(local_name), .notPassed());
}

fn setAttribute(target: *runtime.Instance, name: []const u8, value: []const u8) !void {
    try interfaces.Element.call_setAttribute(target, str(name), .{ .domstring = str(value) });
}

fn append(parent: *runtime.Instance, child: *runtime.Instance) !void {
    _ = try interfaces.Node.call_appendChild(parent, child);
}

const Fixture = struct {
    ctx: runtime.ContextData,
    document: *runtime.Instance,
    body: *runtime.Instance,

    fn init(self: *Fixture, allocator: std.mem.Allocator) !void {
        interfaces.process_hooks.startHooksForTest();
        runtime.initializeRuntime(testing.allocator);
        self.ctx = try runtime.ContextData.init(allocator, .{});
        const document = try interfaces.Document.init(allocator, &self.ctx);
        errdefer interfaces.Document.deinit(document);
        try dom.document_internals.setContentType(document, "text/html");
        try dom.document_internals.setDocumentType(document, .html);
        const html = try element(document, "html");
        try append(document, html);
        const body = try element(document, "body");
        try append(html, body);
        self.document = document;
        self.body = body;
    }

    fn deinit(self: *Fixture) void {
        interfaces.Document.deinit(self.document);
        self.ctx.deinit();
        runtime.deinitializeRuntime();
    }
};

test "an \"all\"-named element's name costs the maps nothing: inserting and removing one allocates nothing there, as an img's name does" {
    var f: Fixture = undefined;
    try f.init(testing.allocator);
    defer f.deinit();
    // The maps' own allocations, counted apart from the tree's.
    var counting = std.testing.FailingAllocator.init(testing.allocator, .{});
    map.useAllocatorForTest(f.document, counting.allocator());

    // "All"-named elements that are no document named element and no Window
    // named object, each with a name attribute and no ID.
    const only_all_named = [_][]const u8{ "a", "button", "frame", "frameset", "input", "map", "meta", "select", "textarea" };
    var made: [only_all_named.len]*runtime.Instance = undefined;
    var buf: [16]u8 = undefined;
    for (only_all_named, 0..) |local_name, i| {
        made[i] = try element(f.document, local_name);
        try setAttribute(made[i], "name", try std.fmt.bufPrint(&buf, "n{d}", .{i}));
        try append(f.body, made[i]);
    }
    try testing.expectEqual(@as(usize, 0), counting.allocations);
    try testing.expectEqual(@as(usize, 0), map.inspectTable(f.document).?.slots.live);
    // The walk still finds each of them.
    for (made, 0..) |one, i| {
        const answer = map.named(f.document, .all, try std.fmt.bufPrint(&buf, "n{d}", .{i}));
        try testing.expectEqual(@as(u32, 1), answer.count);
        try testing.expectEqual(one, answer.first.?);
    }
    for (made) |one| {
        _ = try interfaces.Node.call_removeChild(f.body, one);
        dom.node_creation.destroyUninserted(one);
    }
    try testing.expectEqual(@as(usize, 0), counting.allocations);
    try testing.expectEqual(@as(usize, 0), map.inspectTable(f.document).?.slots.live);

    // The control: an img's name makes it a document named element, which
    // the maps keep - so this test sees an allocation when one happens.
    const img = try element(f.document, "img");
    try setAttribute(img, "name", "pictured");
    try append(f.body, img);
    try testing.expect(counting.allocations > 0);
    _ = try interfaces.Node.call_removeChild(f.body, img);
    dom.node_creation.destroyUninserted(img);
}

test "NamedKind.all answers HTML 2.6.4.1: an \"all\"-named element by its name, any element by its ID, in tree order" {
    var f: Fixture = undefined;
    try f.init(testing.allocator);
    defer f.deinit();

    // <input name=a id=b> <div id=a> <div name=c> <form name=a> <span id=c2 name=c2>
    const input = try element(f.document, "input");
    try setAttribute(input, "name", "a");
    try setAttribute(input, "id", "b");
    try append(f.body, input);
    const div = try element(f.document, "div");
    try setAttribute(div, "id", "a");
    try append(f.body, div);
    const named_div = try element(f.document, "div");
    try setAttribute(named_div, "name", "c");
    try append(f.body, named_div);
    const form = try element(f.document, "form");
    try setAttribute(form, "name", "a");
    try append(f.body, form);

    // "a": the input's name, the div's ID, the form's name - two or more.
    try testing.expectEqual(@as(u32, 2), map.named(f.document, .all, "a").count);
    try testing.expect(map.isNamed(f.document, .all, "a"));
    // "b": the input's ID, the one element.
    const by_id = map.named(f.document, .all, "b");
    try testing.expectEqual(@as(u32, 1), by_id.count);
    try testing.expectEqual(input, by_id.first.?);
    // "c": a div's name attribute names nothing - a div is no "all"-named
    // element.
    try testing.expectEqual(@as(u32, 0), map.named(f.document, .all, "c").count);
    try testing.expect(!map.isNamed(f.document, .all, "c"));
    // The empty name names nothing.
    try testing.expectEqual(@as(u32, 0), map.named(f.document, .all, "").count);

    // The collection's contents: in tree order.
    var found: std.ArrayList(*runtime.Instance) = .empty;
    defer found.deinit(testing.allocator);
    const Add = struct {
        fn add(list: *std.ArrayList(*runtime.Instance), one: *runtime.Instance) !void {
            try list.append(testing.allocator, one);
        }
    };
    try map.collectNamed(f.document, .all, "a", &found, Add.add);
    try testing.expectEqualSlices(*runtime.Instance, &.{ input, div, form }, found.items);

    // Supported property names: IDs and "all"-named names, tree order, an
    // element's ID before its name, later duplicates ignored.
    const names = try map.supportedNames(f.document, .all, testing.allocator);
    defer {
        for (names) |*name| name.deinit(testing.allocator);
        testing.allocator.free(names);
    }
    try testing.expectEqual(@as(usize, 2), names.len);
    try testing.expectEqualStrings("b", names[0].asSlice());
    try testing.expectEqualStrings("a", names[1].asSlice());
}
