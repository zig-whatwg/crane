//! Lane qperf1 (GitHub #553, [ruling qperf1-4] design B): querySelector and
//! querySelectorAll read a document's query index (dom.query_index) - the
//! elements with a class, with an attribute of a name, with a name and an
//! exact value - built on the second query at a tree version and valid only
//! at that version. Every answer must be the general walk's
//! (`querySelectorAllGeneral`: a fresh parse, every descendant walked).
//!
//! Each round queries every selector TWICE at one version (the first walks,
//! the second builds the index and reads it) and checks the index was made;
//! then the tree changes - an insertion, a removal, a move, an attribute set,
//! changed and removed, a class change, an id change - and the next round
//! must see the new tree: a stale index never answers.
const std = @import("std");
const dom = @import("dom");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const testing = std.testing;
const sm = dom.selector_matching;

const html_ns = "http://www.w3.org/1999/xhtml";
const svg_ns = "http://www.w3.org/2000/svg";

fn str(value: []const u8) runtime.DOMString {
    return runtime.DOMString.initInterned(value);
}

const Fixture = struct {
    ctx: runtime.ContextData,
    document: *runtime.Instance,
    body: *runtime.Instance,
    shadow: *runtime.Instance = undefined,
    named: std.StringHashMapUnmanaged(*runtime.Instance) = .empty,

    fn init(self: *Fixture) !void {
        interfaces.process_hooks.startHooksForTest();
        runtime.initializeRuntime(testing.allocator);
        self.ctx = try runtime.ContextData.init(testing.allocator, .{});
        self.named = .empty;
        self.document = try interfaces.Document.init(testing.allocator, &self.ctx);
        try dom.document_internals.setContentType(self.document, "text/html");
        try dom.document_internals.setDocumentType(self.document, .html);
        const html = try self.make(html_ns, "html");
        _ = try interfaces.Node.call_appendChild(self.document, html);
        self.body = try self.make(html_ns, "body");
        _ = try interfaces.Node.call_appendChild(html, self.body);
        try self.build();
    }

    fn deinit(self: *Fixture) void {
        self.named.deinit(testing.allocator);
        interfaces.ShadowRoot.deinit(self.shadow);
        interfaces.Document.deinit(self.document);
        self.ctx.deinit();
        runtime.deinitializeRuntime();
    }

    fn make(self: *Fixture, ns: []const u8, tag: []const u8) !*runtime.Instance {
        return interfaces.Document.call_createElementNS(self.document, str(ns), str(tag), .notPassed());
    }

    fn add(self: *Fixture, parent: *runtime.Instance, name: ?[]const u8, ns: []const u8, tag: []const u8, attributes: []const [2][]const u8) !*runtime.Instance {
        const element = try self.make(ns, tag);
        _ = try interfaces.Node.call_appendChild(parent, element);
        for (attributes) |pair| try set(element, pair[0], pair[1]);
        if (name) |key| try self.named.put(testing.allocator, key, element);
        return element;
    }

    fn get(self: *Fixture, name: []const u8) *runtime.Instance {
        return self.named.get(name).?;
    }

    /// Cards as the query rows make them, a list per card, an SVG element
    /// with cased names, and a shadow tree the document's index never holds.
    fn build(self: *Fixture) !void {
        var buffer: [64]u8 = undefined;
        for (0..12) |i| {
            const class = try std.fmt.bufPrint(&buffer, "card k{d}{s}{s}", .{ i % 4, if (i % 3 == 0) " featured" else "", if (i % 5 == 0) " pinned" else "" });
            const owned_class = try testing.allocator.dupe(u8, class);
            defer testing.allocator.free(owned_class);
            var id_buffer: [16]u8 = undefined;
            var rank_buffer: [8]u8 = undefined;
            var testid_buffer: [16]u8 = undefined;
            const card = try self.add(self.body, null, html_ns, "article", &.{
                .{ "class", owned_class },
                .{ "id", try std.fmt.bufPrint(&id_buffer, "c-{d}", .{i}) },
                .{ "role", "article" },
                .{ "data-rank", try std.fmt.bufPrint(&rank_buffer, "{d}", .{i % 3}) },
                .{ "data-testid", try std.fmt.bufPrint(&testid_buffer, "card-{d}", .{i}) },
            });
            if (i == 4) try self.named.put(testing.allocator, "card4", card);
            if (i == 7) try self.named.put(testing.allocator, "card7", card);
            const ul = try self.add(card, if (i == 4) "list4" else null, html_ns, "ul", &.{.{ "class", "items" }});
            _ = try self.add(ul, null, html_ns, "li", &.{ .{ "class", "item hot" }, .{ "data-x", if (i % 2 == 0) "y" else "Y" } });
            _ = try self.add(ul, null, html_ns, "li", &.{ .{ "class", "item" }, .{ "type", if (i % 2 == 0) "text" else "TEXT" } });
        }
        const svg = try self.add(self.body, "svg", svg_ns, "svg", &.{.{ "class", "card" }});
        try interfaces.Element.call_setAttributeNS(svg, null, str("viewBox"), .{ .domstring = str("0 0 1 1") });
        try interfaces.Element.call_setAttributeNS(svg, null, str("dataCamel"), .{ .domstring = str("v") });
        const host = try self.add(self.body, "host", html_ns, "div", &.{});
        self.shadow = try interfaces.Element.call_attachShadow(host, .{ .mode = ._open_ });
        try dom.node_document.set(self.shadow, self.document);
        _ = try self.add(self.shadow, null, html_ns, "article", &.{ .{ "class", "card k1" }, .{ "role", "article" }, .{ "data-rank", "1" } });
    }

    fn scopes(self: *Fixture) [5]*runtime.Instance {
        return .{ self.document, self.body, self.get("card4"), self.get("list4"), self.shadow };
    }
};

fn set(element: *runtime.Instance, name: []const u8, value: []const u8) !void {
    try interfaces.Element.call_setAttribute(element, str(name), .{ .domstring = str(value) });
}

const selectors = [_][]const u8{
    ".card",
    ".k1",
    ".featured",
    ".nothing-has-this",
    ".card.k2",
    "article.card.featured.k3[data-rank=\"0\"][role=\"article\"][data-testid^=\"card-\"]:not(.pinned):not(.hidden)",
    "[data-testid=\"card-7\"]",
    "[data-testid=\"card-77\"]",
    "[data-testid]",
    "[data-rank=\"1\"]",
    "[data-rank=\"1\"].k1",
    "[data-x=y]",
    "[data-x=Y]",
    "[data-x=\"Y\" i]",
    "[type=text]",
    "[type=TEXT s]",
    "[role=article]",
    "[viewBox]",
    "[viewbox]",
    "[dataCamel=v]",
    "[datacamel]",
    "[nothing-has-this]",
    "[data-x=\"\"]",
    "li.item.hot",
    ".items > li.hot",
    "article .item",
    ".card ~ .card",
};

fn nodeListItems(list: *runtime.Instance, out: *std.ArrayList(*runtime.Instance)) !void {
    const n = try interfaces.NodeList.get_length(list);
    for (0..n) |i| try out.append(testing.allocator, (try interfaces.NodeList.call_item(list, @intCast(i))).?);
}

fn queryAll(scope: *runtime.Instance, selector: []const u8, out: *std.ArrayList(*runtime.Instance)) !void {
    const node_type = try interfaces.Node.get_nodeType(scope);
    const list = switch (node_type) {
        9 => try interfaces.Document.call_querySelectorAll(scope, str(selector)),
        11 => try interfaces.DocumentFragment.call_querySelectorAll(scope, str(selector)),
        else => try interfaces.Element.call_querySelectorAll(scope, str(selector)),
    };
    defer runtime.gc.onObjectFreed(list);
    try nodeListItems(list, out);
}

fn queryFirst(scope: *runtime.Instance, selector: []const u8) !?*runtime.Instance {
    const node_type = try interfaces.Node.get_nodeType(scope);
    return switch (node_type) {
        9 => try interfaces.Document.call_querySelector(scope, str(selector)),
        11 => try interfaces.DocumentFragment.call_querySelector(scope, str(selector)),
        else => try interfaces.Element.call_querySelector(scope, str(selector)),
    };
}

fn generalAll(scope: *runtime.Instance, selector: []const u8, out: *std.ArrayList(*runtime.Instance)) !void {
    var bases: std.ArrayList(*dom.NodeBase) = .empty;
    defer bases.deinit(testing.allocator);
    try sm.querySelectorAllGeneral(testing.allocator, scope, selector, &bases);
    for (bases.items) |base| try out.append(testing.allocator, base.instance());
}

/// One selector in one scope: querySelectorAll's and querySelector's
/// answers are the general walk's.
fn expectAgree(scope: *runtime.Instance, selector: []const u8) !void {
    var fast: std.ArrayList(*runtime.Instance) = .empty;
    defer fast.deinit(testing.allocator);
    var general: std.ArrayList(*runtime.Instance) = .empty;
    defer general.deinit(testing.allocator);
    try queryAll(scope, selector, &fast);
    try generalAll(scope, selector, &general);
    testing.expectEqualSlices(*runtime.Instance, general.items, fast.items) catch |err| {
        std.debug.print("querySelectorAll('{s}') differs from the general walk\n", .{selector});
        return err;
    };
    const first = try queryFirst(scope, selector);
    const expected: ?*runtime.Instance = if (general.items.len > 0) general.items[0] else null;
    testing.expectEqual(expected, first) catch |err| {
        std.debug.print("querySelector('{s}') differs from the general walk\n", .{selector});
        return err;
    };
}

/// A round at one tree version: every scope and selector twice - the first
/// query at the version walks, the second builds the index - and the index
/// is there after.
fn round(f: *Fixture) !void {
    for (0..2) |_| {
        for (f.scopes()) |scope| {
            for (selectors) |selector| try expectAgree(scope, selector);
        }
    }
    try testing.expect(dom.tree_ordered_map.hasQueryIndex(f.document));
}

test "the index path answers as the general walk, in every scope, and is built at the second query of a version" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try testing.expect(!dom.tree_ordered_map.hasQueryIndex(f.document));
    try round(&f);
}

test "after each kind of change a query sees the new tree: a stale index never answers" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try round(&f);
    // An insertion: a new card with a class and attributes nothing had.
    const fresh = try f.add(f.body, null, html_ns, "article", &.{ .{ "class", "card k1 brand-new" }, .{ "data-testid", "card-77" }, .{ "data-rank", "1" } });
    try round(&f);
    try testing.expectEqual(fresh, (try queryFirst(f.document, "[data-testid=\"card-77\"]")).?);
    try testing.expectEqual(fresh, (try queryFirst(f.document, ".brand-new")).?);
    // A removal.
    _ = try interfaces.Node.call_removeChild(f.body, fresh);
    try round(&f);
    try testing.expectEqual(@as(?*runtime.Instance, null), try queryFirst(f.document, ".brand-new"));
    dom.node_creation.destroyUninserted(fresh);
    // A move: the same elements in another order.
    _ = try interfaces.Node.call_insertBefore(f.body, f.get("card7"), f.get("card4"));
    try round(&f);
    // An attribute set, changed and removed.
    try set(f.get("card4"), "data-testid", "card-77");
    try round(&f);
    try testing.expectEqual(f.get("card4"), (try queryFirst(f.document, "[data-testid=\"card-77\"]")).?);
    try set(f.get("card4"), "data-extra", "x");
    try round(&f);
    try interfaces.Element.call_removeAttribute(f.get("card4"), str("data-testid"));
    try round(&f);
    try testing.expectEqual(@as(?*runtime.Instance, null), try queryFirst(f.document, "[data-testid=\"card-77\"]"));
    // A class change, and a class list made empty.
    try interfaces.Element.set_className(f.get("card7"), str("k1 brand-new"));
    try round(&f);
    try testing.expectEqual(f.get("card7"), (try queryFirst(f.document, ".brand-new")).?);
    try interfaces.Element.set_className(f.get("card7"), str(""));
    try round(&f);
    // An id change.
    try set(f.get("card4"), "id", "renamed");
    try round(&f);
    // A tree made in a shadow root after the index: still never the
    // document's.
    _ = try f.add(f.shadow, null, html_ns, "b", &.{.{ "class", "brand-new" }});
    try round(&f);
    try testing.expectEqual(@as(?*runtime.Instance, null), try queryFirst(f.document, ".brand-new"));
}

test "in quirks mode classes match ASCII case-insensitively, which the index's class ids cannot answer" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try dom.document_internals.setMode(f.document, .quirks);
    for (0..2) |_| {
        for (f.scopes()) |scope| {
            for (selectors) |selector| try expectAgree(scope, selector);
            try expectAgree(scope, ".CARD");
            try expectAgree(scope, ".K1[data-rank=\"1\"]");
        }
    }
}

test "an XML document compares every attribute name as written" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try dom.document_internals.setDocumentType(f.document, .xml);
    try round(&f);
}

/// What the document's index holds now (dom.query_index.Stats).
fn stats(f: *Fixture) dom.query_index.Stats {
    return dom.tree_ordered_map.queryIndexStats(f.document);
}

/// One querySelectorAll from the document: a requirement's first ask.
fn firstAsk(f: *Fixture, selector: []const u8) !void {
    var items: std.ArrayList(*runtime.Instance) = .empty;
    defer items.deinit(testing.allocator);
    try queryAll(f.document, selector, &items);
}

fn twice(f: *Fixture, selector: []const u8) !void {
    for (0..2) |_| try expectAgree(f.document, selector);
}

test "the index holds only the lists queries asked for: a token's or a name's elements, and a name's values only for an exact value" {
    // [ruling qperf1-13]: an index of every class and every attribute of the
    // document held about 39 bytes per element on a 53,000-element page and
    // one 16-slot list per distinct value; it holds only what queries read.
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try testing.expectEqual(dom.query_index.Stats{}, stats(&f));
    // The first query of a requirement at a version walks and makes
    // nothing; the second makes its list: the three light-tree cards with
    // k1 (the shadow tree's is never the document's). (expectAgree is two
    // queries, querySelectorAll's and querySelector's.)
    try firstAsk(&f, ".k1");
    try testing.expectEqual(@as(usize, 0), stats(&f).lists);
    try expectAgree(f.document, ".k1");
    try testing.expectEqual(dom.query_index.Stats{ .lists = 1, .nodes = 3 }, stats(&f));
    // An exact value reads the name's list (the twelve cards with a
    // data-testid) and one value entry per element of it.
    try twice(&f, "[data-testid=\"card-7\"]");
    try testing.expectEqual(dom.query_index.Stats{ .lists = 2, .nodes = 15, .values = 12 }, stats(&f));
    // Another value of the same name reads what is there.
    try expectAgree(f.document, "[data-testid=\"card-3\"]");
    try testing.expectEqual(dom.query_index.Stats{ .lists = 2, .nodes = 15, .values = 12 }, stats(&f));
    // A compound's requirements are built together, in one walk, on their
    // second query: .card (12 cards and the svg) and [role] (12 cards).
    try twice(&f, "article.card[role]");
    try testing.expectEqual(dom.query_index.Stats{ .lists = 4, .nodes = 15 + 13 + 12, .values = 12 }, stats(&f));
    // A change to the tree drops it all: the first query at the new
    // version finds nothing made.
    try set(f.get("card4"), "data-extra", "x");
    try firstAsk(&f, ".k1");
    try testing.expectEqual(dom.query_index.Stats{}, stats(&f));
}
