//! Lane qperf1 (GitHub #553): a DOM query compares an element's attributes
//! as ids - each attribute selector in no namespace looked up once per query
//! as the Browser's attribute name id and, for an exact value, value id
//! (dom.selector_matching `AttributeOperands`) - and reads an element's data
//! once behind a subject filter. Every answer must be the general walk's,
//! which compares names and values as bytes (`querySelectorAllGeneral`,
//! `matchesGeneral`, `closestGeneral`: a fresh parse, no operands).
//!
//! The inputs are the cases where an id and the bytes could disagree:
//! Selectors 4 6 and HTML 4.16.2's name case (the lowercase name for an HTML
//! element in an HTML document, the name as written for an SVG element, an
//! HTML element's own cased name set with setAttributeNS, an XML document),
//! the value's case (exact by id; `i`, `s`, and HTML's list of
//! case-insensitive values by bytes), the empty value, a name or a value no
//! attribute of the Browser has, one value under two names, an attribute in
//! a namespace, every operator, the long compound of the query rows, a
//! shadow tree, and names and values that come and go between queries (an
//! id looked up by one query must not answer the next).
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
    /// Elements by a name the test gives them.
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

    /// The tree every case runs over (each `name` is the test's handle).
    fn build(self: *Fixture) !void {
        const b = self.body;
        // The query rows' card: the long compound's subject, and one that
        // fails it only on :not(.pinned).
        const card3 = try self.add(b, "card3", html_ns, "article", &.{ .{ "class", "card featured k3 u1" }, .{ "id", "c-3" }, .{ "role", "article" }, .{ "data-rank", "3" }, .{ "data-x", "y" }, .{ "data-testid", "card-3" } });
        _ = try self.add(card3, "head3", html_ns, "header", &.{ .{ "class", "card-head flex" }, .{ "data-x", "z" } });
        _ = try self.add(b, "card33", html_ns, "article", &.{ .{ "class", "card featured k3 pinned" }, .{ "role", "article" }, .{ "data-rank", "3" }, .{ "data-testid", "card-33" } });
        _ = try self.add(b, "card4", html_ns, "article", &.{ .{ "class", "card k4" }, .{ "role", "article" }, .{ "data-rank", "4" }, .{ "data-testid", "card-4" }, .{ "data-x", "Y" } });
        // HTML's case-insensitive values (type), and the empty value.
        _ = try self.add(b, "text", html_ns, "input", &.{ .{ "type", "text" }, .{ "name", "q" }, .{ "data-e", "" } });
        _ = try self.add(b, "TEXT", html_ns, "input", &.{ .{ "type", "TEXT" }, .{ "name", "f3" } });
        // One value under another name only.
        _ = try self.add(b, "other", html_ns, "div", &.{ .{ "data-other", "card-3" }, .{ "lang", "en-US" } });
        // An HTML element whose own name keeps its case (setAttributeNS), and
        // one whose setAttribute lowercased it.
        const camel = try self.add(b, "camel", html_ns, "p", &.{});
        try interfaces.Element.call_setAttributeNS(camel, null, str("dataCamel"), .{ .domstring = str("v") });
        try set(camel, "dataUpper", "v");
        // SVG: names compared as written.
        const svg = try self.add(b, "svg", svg_ns, "svg", &.{ .{ "viewBox", "0 0 1 1" }, .{ "data-x", "y" } });
        const rect = try self.add(svg, "rect", svg_ns, "rect", &.{});
        try interfaces.Element.call_setAttributeNS(rect, null, str("dataCamel"), .{ .domstring = str("w") });
        // An attribute in a namespace, local name data-x.
        const spaced = try self.add(b, "spaced", html_ns, "span", &.{});
        try interfaces.Element.call_setAttributeNS(spaced, str("urn:x"), str("p:data-x"), .{ .domstring = str("y") });
        // A shadow tree with its own attributes.
        const host = try self.add(b, "host", html_ns, "div", &.{.{ "data-x", "host" }});
        self.shadow = try interfaces.Element.call_attachShadow(host, .{ .mode = ._open_ });
        try dom.node_document.set(self.shadow, self.document);
        const inside = try self.add(self.shadow, "inside", html_ns, "div", &.{ .{ "data-x", "y" }, .{ "data-testid", "card-3" } });
        _ = try self.add(inside, "deep", html_ns, "b", &.{.{ "role", "article" }});
    }

    fn scopes(self: *Fixture) [5]*runtime.Instance {
        return .{ self.document, self.body, self.get("card3"), self.get("svg"), self.shadow };
    }
};

fn set(element: *runtime.Instance, name: []const u8, value: []const u8) !void {
    try interfaces.Element.call_setAttribute(element, str(name), .{ .domstring = str(value) });
}

const selectors = [_][]const u8{
    "[data-x]",
    "[data-x=y]",
    "[data-x=Y]",
    "[data-x=\"Y\" i]",
    "[data-x=y s]",
    "[data-x=\"\"]",
    "[data-e]",
    "[data-e=\"\"]",
    "[data-e=x]",
    "[data-testid=\"card-3\"]",
    "[data-testid=\"card-37\"]",
    "[data-other=\"card-3\"]",
    "[data-testid^=card-]",
    "[data-testid^=\"\"]",
    "[data-testid$=\"-3\"]",
    "[data-testid*=ard]",
    "[data-testid~=card-3]",
    "[data-testid|=card]",
    "[lang|=en]",
    "[type=text]",
    "[type=TEXT]",
    "[type=TEXT s]",
    "[type=text i]",
    "input[name=q]",
    "[name=f3]",
    "[datacamel]",
    "[dataCamel]",
    "[dataCamel=w]",
    "[dataupper]",
    "[dataUpper]",
    "[viewBox]",
    "[viewbox]",
    "[viewBox=\"0 0 1 1\"]",
    "[nothing-has-this]",
    "[nothing-has-this=v]",
    "[data-x=no-attribute-has-this-value]",
    "[*|data-x]",
    "[|data-x]",
    "[*|data-x=y]",
    "[id=c-3]",
    "[class=\"card featured k3 u1\"]",
    "[class~=k3]",
    "[role=article]",
    "article.card.featured.k3[data-rank=\"3\"][role=\"article\"][data-testid^=\"card-\"]:not(.pinned):not(.hidden)",
    "article.card.featured.k3[data-rank=\"3\"][role=\"nope\"]:not(.pinned):not(.hidden)",
    "article[data-rank=\"3\"] > header[data-x=z]",
    "article.card:not([data-x])",
    ":is([data-x=y], [role=article])",
    ":where([data-testid]) [data-x]",
    "[role=article] [data-x]",
    "article:has([data-x=z])",
    "div[data-x=y]",
    "header.card-head",
    "*[data-rank]",
    "[data-rank=\"3\"][data-rank=\"3\"]",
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

/// Every scope and selector: querySelectorAll's and querySelector's answers
/// are the general walk's.
fn expectAllAgree(f: *Fixture) !void {
    var fast: std.ArrayList(*runtime.Instance) = .empty;
    defer fast.deinit(testing.allocator);
    var general: std.ArrayList(*runtime.Instance) = .empty;
    defer general.deinit(testing.allocator);
    for (f.scopes()) |scope| {
        for (selectors) |selector| {
            fast.clearRetainingCapacity();
            general.clearRetainingCapacity();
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
    }
}

/// Every element of the tree and selector: matches() and closest() answer
/// as a fresh parse does.
fn expectMatchesAgree(f: *Fixture) !void {
    var it = f.named.valueIterator();
    while (it.next()) |element| {
        for (selectors) |selector| {
            const general = try sm.matchesGeneral(element.*, selector);
            testing.expectEqual(general, try interfaces.Element.call_matches(element.*, str(selector))) catch |err| {
                std.debug.print("matches('{s}') differs from a fresh parse\n", .{selector});
                return err;
            };
            testing.expectEqual(try sm.closestGeneral(element.*, selector), try interfaces.Element.call_closest(element.*, str(selector))) catch |err| {
                std.debug.print("closest('{s}') differs from a fresh parse\n", .{selector});
                return err;
            };
        }
    }
}

fn countAll(scope: *runtime.Instance, selector: []const u8) !usize {
    var found: std.ArrayList(*runtime.Instance) = .empty;
    defer found.deinit(testing.allocator);
    try queryAll(scope, selector, &found);
    return found.items.len;
}

test "attribute selectors compared as ids answer as the bytes do, in every scope" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try expectAllAgree(&f);
    // Twice: the second round reads every selector from the document's cache.
    try expectAllAgree(&f);
    try expectMatchesAgree(&f);
    // The answers themselves, for the cases the ids could get wrong.
    try testing.expectEqual(@as(usize, 1), try countAll(f.document, "[data-testid=\"card-3\"]"));
    try testing.expectEqual(@as(usize, 0), try countAll(f.document, "[data-testid=\"card-37\"]"));
    try testing.expectEqual(@as(usize, 2), try countAll(f.document, "[type=text]"));
    try testing.expectEqual(@as(usize, 1), try countAll(f.document, "[type=TEXT s]"));
    try testing.expectEqual(@as(usize, 3), try countAll(f.document, "[data-x=\"Y\" i]"));
    try testing.expectEqual(@as(usize, 1), try countAll(f.document, "[dataupper]"));
    try testing.expectEqual(@as(usize, 0), try countAll(f.document, "[datacamel]"));
    try testing.expectEqual(@as(usize, 1), try countAll(f.document, "[viewBox]"));
    try testing.expectEqual(@as(usize, 1), try countAll(f.document, "[data-e=\"\"]"));
    try testing.expectEqual(@as(usize, 1), try countAll(f.document, "article.card.featured.k3[data-rank=\"3\"][role=\"article\"][data-testid^=\"card-\"]:not(.pinned):not(.hidden)"));
}

test "in an XML document every attribute name is compared as written" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try dom.document_internals.setDocumentType(f.document, .xml);
    try expectAllAgree(&f);
    try expectMatchesAgree(&f);
}

test "names and values that come and go between queries: each query looks its ids up again" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try testing.expectEqual(@as(usize, 0), try countAll(f.document, "[data-new=fresh]"));
    // A name and a value no attribute had: made by the change, found by the
    // next query.
    try set(f.get("card4"), "data-new", "fresh");
    try testing.expectEqual(@as(usize, 1), try countAll(f.document, "[data-new=fresh]"));
    try expectAllAgree(&f);
    // The last attribute with that name and value goes: their records are
    // freed, and a new name may take the freed slot.
    try interfaces.Element.call_removeAttribute(f.get("card4"), str("data-new"));
    try testing.expectEqual(@as(usize, 0), try countAll(f.document, "[data-new=fresh]"));
    try set(f.get("text"), "data-newer", "fresh2");
    try testing.expectEqual(@as(usize, 0), try countAll(f.document, "[data-new=fresh]"));
    try testing.expectEqual(@as(usize, 0), try countAll(f.document, "[data-new]"));
    try testing.expectEqual(@as(usize, 1), try countAll(f.document, "[data-newer=fresh2]"));
    try expectAllAgree(&f);
    // A value changed in place: the old value's id answers nothing.
    try set(f.get("card3"), "data-testid", "card-37");
    try testing.expectEqual(@as(usize, 1), try countAll(f.document, "[data-testid=\"card-37\"]"));
    try testing.expectEqual(@as(usize, 0), try countAll(f.document, "[data-testid=\"card-3\"]"));
    try expectAllAgree(&f);
    try expectMatchesAgree(&f);
}

test "a selector with more attribute selectors than a query keeps ids for still answers" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    const many = "[data-x][role][data-rank][data-testid][class][id][data-x=y][role=article][data-rank=\"3\"][data-testid=\"card-3\"]" ++
        "[class~=k3][id=c-3][data-x^=y][role$=cle][data-rank*=\"3\"][data-testid|=card][data-x=\"Y\" i][role=article s]";
    var fast: std.ArrayList(*runtime.Instance) = .empty;
    defer fast.deinit(testing.allocator);
    var general: std.ArrayList(*runtime.Instance) = .empty;
    defer general.deinit(testing.allocator);
    try queryAll(f.document, many, &fast);
    try generalAll(f.document, many, &general);
    try testing.expectEqualSlices(*runtime.Instance, general.items, fast.items);
    try testing.expectEqual(@as(usize, 1), fast.items.len);
    try testing.expect(try interfaces.Element.call_matches(f.get("card3"), str(many)));
    try testing.expect(!try interfaces.Element.call_matches(f.get("card33"), str(many)));
}
