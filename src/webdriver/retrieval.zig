//! W3C WebDriver 12.3.1, the element location strategies: what "Find" calls
//! to list the elements a selector matches under a start node - a document,
//! an element or a shadow root - in tree order.
//!
//! Read through the DOM's own matcher (dom.selector_matching, as
//! querySelectorAll is) and the generated interfaces; on the Browser's
//! thread, from outside script.

const std = @import("std");
const runtime = @import("runtime");
const dom = @import("dom");
const interfaces = @import("interfaces");

const Instance = runtime.Instance;

/// A location strategy (12.3.1's table).
pub const Strategy = enum {
    css_selector,
    link_text,
    partial_link_text,
    tag_name,
    xpath,

    /// The strategy a keyword names, or null when the table has none.
    pub fn fromKeyword(keyword: []const u8) ?Strategy {
        const table = [_]struct { []const u8, Strategy }{
            .{ "css selector", .css_selector },
            .{ "link text", .link_text },
            .{ "partial link text", .partial_link_text },
            .{ "tag name", .tag_name },
            .{ "xpath", .xpath },
        };
        for (table) |row| if (std.mem.eql(u8, row[0], keyword)) return row[1];
        return null;
    }
};

pub const Error = error{
    /// "Return error with error code invalid selector."
    InvalidSelector,
    /// "Return error with error code unknown error."
    UnknownError,
    OutOfMemory,
};

/// The elements `selector` matches under `start`, by `strategy`, in tree
/// order, appended to `out`.
pub fn locate(allocator: std.mem.Allocator, start: *Instance, strategy: Strategy, selector: []const u8, out: *std.ArrayList(*Instance)) Error!void {
    switch (strategy) {
        .css_selector => try css(allocator, start, selector, out),
        .link_text, .partial_link_text => try linkText(allocator, start, selector, strategy == .partial_link_text, out),
        .tag_name => try tagName(allocator, start, selector, out),
        .xpath => try xpath(allocator, start, selector, out),
    }
}

/// 12.3.1.1: querySelectorAll() with `start` as this; a throw is invalid
/// selector.
fn css(allocator: std.mem.Allocator, start: *Instance, selector: []const u8, out: *std.ArrayList(*Instance)) Error!void {
    var found: std.ArrayList(*dom.NodeBase) = .empty;
    defer found.deinit(allocator);
    dom.selector_matching.querySelectorAll(allocator, start, selector, &found) catch |err| return switch (err) {
        error.SyntaxError => error.InvalidSelector,
        error.OutOfMemory => error.OutOfMemory,
    };
    try out.ensureUnusedCapacity(allocator, found.items.len);
    for (found.items) |node| {
        if (node.registeredInstance()) |element| out.appendAssumeCapacity(element);
    }
}

/// 12.3.1.2-12.3.1.3: the `a` elements under `start` whose rendered text -
/// Get Element Text's - trimmed equals `selector` (link text) or contains
/// it (partial link text, untrimmed).
fn linkText(allocator: std.mem.Allocator, start: *Instance, selector: []const u8, partial: bool, out: *std.ArrayList(*Instance)) Error!void {
    var anchors: std.ArrayList(*Instance) = .empty;
    defer anchors.deinit(allocator);
    css(allocator, start, "a", &anchors) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => error.UnknownError,
    };
    for (anchors.items) |anchor| {
        const text = renderedText(allocator, anchor) catch |err| return switch (err) {
            error.OutOfMemory => error.OutOfMemory,
        };
        defer allocator.free(text);
        const matched = if (partial)
            std.mem.indexOf(u8, text, selector) != null
        else
            std.mem.eql(u8, std.mem.trim(u8, text, &std.ascii.whitespace), selector);
        if (matched) try out.append(allocator, anchor);
    }
}

/// Get Element Text (12.4.5) of `element`: its rendered text - an HTML
/// element's innerText, which without a layout box is its text content with
/// the getter's own steps; another element's text content. OWNED.
fn renderedText(allocator: std.mem.Allocator, element: *Instance) error{OutOfMemory}![]u8 {
    if (element.implements(interfaces.HTMLElement.State)) {
        var text = interfaces.HTMLElement.get_innerText(element) catch return allocator.dupe(u8, "");
        defer text.deinit(element.ctx.allocator);
        return allocator.dupe(u8, text.asSlice());
    }
    var text = (interfaces.Node.get_textContent(element) catch null) orelse return allocator.dupe(u8, "");
    defer text.deinit(element.ctx.allocator);
    return allocator.dupe(u8, text.asSlice());
}

/// 12.3.1.4: getElementsByTagName() with `start` as this - DOM's "list of
/// elements with qualified name" for a root: its descendant elements, every
/// one for "*", else (in an HTML document) an HTML element whose qualified
/// name is the ASCII lowercase of `selector` or another element whose
/// qualified name is `selector` itself, and (in any other document) one
/// whose qualified name is `selector`. Walked here rather than through
/// getElementsByTagName's live HTMLCollection, which its root caches for
/// script; a shadow root, which has no such method, is walked the same way
/// (Selenium's atom and Marionette search a shadow root by its descendants).
fn tagName(allocator: std.mem.Allocator, start: *Instance, selector: []const u8, out: *std.ArrayList(*Instance)) Error!void {
    var descendants: std.ArrayList(*Instance) = .empty;
    defer descendants.deinit(allocator);
    css(allocator, start, "*", &descendants) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => error.UnknownError,
    };
    if (std.mem.eql(u8, selector, "*")) {
        try out.appendSlice(allocator, descendants.items);
        return;
    }
    const lower = try std.ascii.allocLowerString(allocator, selector);
    defer allocator.free(lower);
    const html_document = isHtmlDocument(start);
    for (descendants.items) |element| {
        const html_element = isHtmlNamespace(element);
        const wanted = if (html_document and html_element) lower else selector;
        if (qualifiedNameIs(element, wanted)) try out.append(allocator, element);
    }
}

const html_namespace = "http://www.w3.org/1999/xhtml";

fn isHtmlNamespace(element: *Instance) bool {
    var namespace = (interfaces.Element.get_namespaceURI(element) catch return false) orelse return false;
    defer namespace.deinit(element.ctx.allocator);
    return std.mem.eql(u8, namespace.asSlice(), html_namespace);
}

/// Whether `node`'s node document is an HTML document (DOM "type" "html").
fn isHtmlDocument(node: *Instance) bool {
    const document = if (node.implements(interfaces.Document.State)) node else ((interfaces.Node.get_ownerDocument(node) catch null) orelse return false);
    var content_type = interfaces.Document.get_contentType(document) catch return false;
    defer content_type.deinit(document.ctx.allocator);
    return std.mem.eql(u8, content_type.asSlice(), "text/html");
}

/// Whether `element`'s qualified name (its prefix, a colon, its local name;
/// its local name with no prefix) is `name`.
fn qualifiedNameIs(element: *Instance, name: []const u8) bool {
    var local = interfaces.Element.get_localName(element) catch return false;
    defer local.deinit(element.ctx.allocator);
    var prefix = interfaces.Element.get_prefix(element) catch return false;
    defer if (prefix) |*owned| owned.deinit(element.ctx.allocator);
    const local_name = local.asSlice();
    const prefix_text = if (prefix) |value| value.asSlice() else return std.mem.eql(u8, local_name, name);
    return name.len == prefix_text.len + 1 + local_name.len and std.mem.startsWith(u8, name, prefix_text) and name[prefix_text.len] == ':' and std.mem.endsWith(u8, name, local_name);
}

/// 12.3.1.5: document.evaluate(selector, start, null,
/// ORDERED_NODE_SNAPSHOT_TYPE, null); a throw, or a node that is no
/// element, is invalid selector.
fn xpath(allocator: std.mem.Allocator, start: *Instance, selector: []const u8, out_list: *std.ArrayList(*Instance)) Error!void {
    const document = if (start.implements(interfaces.Document.State)) start else ((interfaces.Node.get_ownerDocument(start) catch null) orelse return error.UnknownError);
    const ordered_node_snapshot_type: u16 = 7;
    const result = interfaces.XPathEvaluatorBase.call_evaluate(document, runtime.DOMString.initInterned(selector), start, .notPassed(), .passed(ordered_node_snapshot_type), .notPassed()) catch return error.InvalidSelector;
    const generation = runtime.SlabAllocator.generationOf(result);
    defer result.releaseIfUnwrapped(generation);
    const length = interfaces.XPathResult.get_snapshotLength(result) catch return error.InvalidSelector;
    var i: u32 = 0;
    while (i < length) : (i += 1) {
        const node = (interfaces.XPathResult.call_snapshotItem(result, i) catch return error.UnknownError) orelse continue;
        if (!node.implements(interfaces.Element.State)) return error.InvalidSelector;
        out_list.append(allocator, node) catch return error.OutOfMemory;
    }
}

test "every keyword of the table of location strategies, and no other" {
    try std.testing.expectEqual(Strategy.css_selector, Strategy.fromKeyword("css selector").?);
    try std.testing.expectEqual(Strategy.link_text, Strategy.fromKeyword("link text").?);
    try std.testing.expectEqual(Strategy.partial_link_text, Strategy.fromKeyword("partial link text").?);
    try std.testing.expectEqual(Strategy.tag_name, Strategy.fromKeyword("tag name").?);
    try std.testing.expectEqual(Strategy.xpath, Strategy.fromKeyword("xpath").?);
    try std.testing.expect(Strategy.fromKeyword("id") == null);
    try std.testing.expect(Strategy.fromKeyword("CSS selector") == null);
}
