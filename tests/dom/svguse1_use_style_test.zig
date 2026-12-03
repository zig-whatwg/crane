//! Lane svguse1: SVG 2 5.5.3, style scoping in use-element shadow trees.
//! "The shadow tree maintains its own list of stylesheets, whose CSS rules are
//! matched against elements in the shadow tree"; for a same-document reference
//! "the same document stylesheets will apply in both the original document and
//! the shadow tree", and a complex selector whose ancestors or siblings were
//! not cloned no longer matches the element instance. Blink (style_resolver.cc
//! ScopedResolverFor: the corresponding element's tree scope, matched on the
//! instance) and Gecko (rule_collector.rs containing_shadow_ignoring_svg_use)
//! do this; WebKit resolves the original element's style (SVGElement::
//! resolveCustomStyle).
//!
//! The use-element shadow tree is built here by hand, as dom.svg_use_shadow
//! builds it in its rebuild task (which needs a Window): a closed user-agent
//! shadow root on the use element holding a deep clone of the referenced
//! element. Expectations transcribe svg/struct/reftests/use-inheritance-001.svg
//! (Chrome and Firefox pass it at wpt.fyi 2358bd4835, Safari fails).
const std = @import("std");
const dom = @import("dom");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const testing = std.testing;
const allocator = testing.allocator;

const svg_ns = "http://www.w3.org/2000/svg";

fn str(text: []const u8) runtime.DOMString {
    return runtime.DOMString.initInterned(text);
}

const Page = struct {
    scope: runtime.BrowserScope,
    context: runtime.ContextData,
    document: *runtime.Instance = undefined,
    root: *runtime.Instance = undefined,
    shadows: [8]*runtime.Instance = undefined,
    shadow_count: usize = 0,

    fn init(self: *Page) !void {
        interfaces.process_hooks.startHooksForTest();
        self.* = .{ .scope = .init(allocator), .context = try runtime.ContextData.init(allocator, .{}) };
        self.context.browser_scope = &self.scope;
        self.document = try interfaces.Document.init(allocator, &self.context);
        try dom.document_internals.setContentType(self.document, "text/html");
        try dom.document_internals.setDocumentType(self.document, .html);
        self.root = try interfaces.Document.call_createElement(self.document, str("html"), .notPassed());
        _ = try interfaces.Node.call_appendChild(self.document, self.root);
    }

    fn deinit(self: *Page) void {
        interfaces.Document.deinit(self.document);
        // Native fixtures have no wrapper collector: the hosts go with the
        // document, then their independently owned shadow trees, innermost
        // last (as in ci1_tree_scope).
        for (self.shadows[0..self.shadow_count]) |shadow| interfaces.ShadowRoot.deinit(shadow);
        dom.teardown_sweeps.runAll(&self.scope);
        self.scope.deinit();
        self.context.deinit();
    }

    fn sheet(self: *Page, parent: *runtime.Instance, text: []const u8) !void {
        const element = try interfaces.Document.call_createElement(self.document, str("style"), .notPassed());
        try interfaces.Node.set_textContent(element, str(text));
        _ = try interfaces.Node.call_appendChild(parent, element);
    }

    /// An SVG element `name` appended to `parent`, with `attributes` as
    /// name/value pairs.
    fn svg(self: *Page, parent: *runtime.Instance, name: []const u8, attributes: []const [2][]const u8) !*runtime.Instance {
        const element = try interfaces.Document.call_createElementNS(self.document, str(svg_ns), str(name), .notPassed());
        for (attributes) |pair| try interfaces.Element.call_setAttribute(element, str(pair[0]), .{ .domstring = str(pair[1]) });
        _ = try interfaces.Node.call_appendChild(parent, element);
        return element;
    }

    fn track(self: *Page, shadow: *runtime.Instance) *runtime.Instance {
        self.shadows[self.shadow_count] = shadow;
        self.shadow_count += 1;
        return shadow;
    }

    /// `use`'s use-element shadow tree, as dom.svg_use_shadow builds it: a
    /// closed user-agent shadow root holding a clone of `referenced` and its
    /// subtree (the instance root).
    fn instantiate(self: *Page, use: *runtime.Instance, referenced: *runtime.Instance) !*runtime.Instance {
        const shadow = self.track(try dom.custom_elements.attachUserAgentShadow(use));
        const clone = try interfaces.Document.call_importNode(self.document, referenced, .{ .was_passed = true, .value = .{ .boolean = true } });
        _ = try interfaces.Node.call_appendChild(shadow, clone);
        return clone;
    }
};

fn first(root: *runtime.Instance, selectors: []const u8) !*runtime.Instance {
    return (try interfaces.Element.call_querySelector(root, str(selectors))) orelse error.NoSuchElement;
}

fn expectComputed(element: *runtime.Instance, property: []const u8, expected: []const u8) !void {
    const held = (try dom.style.computedStyle(element, null)) orelse return error.NoComputedStyle;
    defer held.release();
    const l = switch (dom.style.css.properties.lookup(property) orelse return error.UnknownProperty) {
        .longhand => |x| x,
        .shorthand => return error.Shorthand,
    };
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    try held.style.serializeResolved(l, &out, allocator);
    testing.expectEqualStrings(expected, out.items) catch |err| {
        std.debug.print("{s}: expected {s}, got {s}\n", .{ property, expected, out.items });
        return err;
    };
}

test "the document's rules match a same-document instance in its shadow tree, not through the use element (use-inheritance-001)" {
    var page: Page = undefined;
    try page.init();
    defer page.deinit();
    try page.sheet(page.root,
        \\use .c1 { stroke: red }
        \\.container .c1 { fill: red; stroke: red }
        \\.c1 { stroke-width: 40px; stroke: green }
        \\.c1:root { opacity: 0 }
    );
    const svg = try page.svg(page.root, "svg", &.{});
    const defs = try page.svg(svg, "defs", &.{});
    const container = try page.svg(defs, "g", &.{.{ "class", "container" }});
    const referenced = try page.svg(container, "g", &.{.{ "id", "ref1" }});
    _ = try page.svg(referenced, "rect", &.{ .{ "class", "c1" }, .{ "style", "fill-opacity: 1" } });
    const use = try page.svg(svg, "use", &.{ .{ "href", "#ref1" }, .{ "style", "fill: green; fill-opacity: 0" } });
    const rect = try first(try page.instantiate(use, referenced), ".c1");

    // The original, in the document, matches every rule its tree satisfies.
    const original = try first(referenced, ".c1");
    try expectComputed(original, "stroke", "rgb(255, 0, 0)");
    // The instance: `.c1` matches; `use .c1` does not (the host is
    // featureless in its shadow tree), nor `.container .c1` (not cloned),
    // nor `:root`.
    try expectComputed(rect, "stroke-width", "40px");
    try expectComputed(rect, "stroke", "rgb(0, 128, 0)");
    try expectComputed(rect, "fill", "rgb(0, 128, 0)");
    try expectComputed(rect, "fill-opacity", "1");
    try expectComputed(rect, "opacity", "1");
}

test "the document's rules enter the cascade in the instance's tree context, beside its style attribute" {
    var page: Page = undefined;
    try page.init();
    defer page.deinit();
    try page.sheet(page.root, ".c7 { stroke: red; fill: green !important } #ref7 > .c7 { stroke-width: 3px }");
    const svg = try page.svg(page.root, "svg", &.{});
    const defs = try page.svg(svg, "defs", &.{});
    const referenced = try page.svg(defs, "g", &.{.{ "id", "ref7" }});
    _ = try page.svg(referenced, "rect", &.{ .{ "class", "c7" }, .{ "style", "stroke: green; fill: red" } });
    const use = try page.svg(svg, "use", &.{.{ "href", "#ref7" }});
    const rect = try first(try page.instantiate(use, referenced), ".c7");
    // Cascade 5 6.1: the same context, so the style attribute wins a normal
    // rule and an important rule wins the attribute.
    try expectComputed(rect, "stroke", "rgb(0, 128, 0)");
    try expectComputed(rect, "fill", "rgb(0, 128, 0)");
    // The instance root is cloned with its id: a child combinator inside the
    // shadow tree still matches.
    try expectComputed(rect, "stroke-width", "3px");
}

test "a use element in a shadow tree: that tree's rules match its instances, the document's do not" {
    var page: Page = undefined;
    try page.init();
    defer page.deinit();
    try page.sheet(page.root, ".c5 { stroke: red }");
    const host = try interfaces.Document.call_createElement(page.document, str("div"), .notPassed());
    _ = try interfaces.Node.call_appendChild(page.root, host);
    const shadow = page.track(try interfaces.Element.call_attachShadow(host, .{ .mode = ._open_ }));
    try page.sheet(shadow, ".c5 { fill: green }");
    const svg = try page.svg(shadow, "svg", &.{});
    const defs = try page.svg(svg, "defs", &.{});
    const referenced = try page.svg(defs, "g", &.{.{ "id", "ref5" }});
    _ = try page.svg(referenced, "rect", &.{.{ "class", "c5" }});
    const use = try page.svg(svg, "use", &.{.{ "href", "#ref5" }});
    const rect = try first(try page.instantiate(use, referenced), ".c5");
    try expectComputed(rect, "fill", "rgb(0, 128, 0)");
    try expectComputed(rect, "stroke", "none");
}

test "an instance in a nested use tree takes the rules of the tree the outermost use is in" {
    var page: Page = undefined;
    try page.init();
    defer page.deinit();
    try page.sheet(page.root, ".c6 { fill: green }");
    const svg = try page.svg(page.root, "svg", &.{});
    const defs = try page.svg(svg, "defs", &.{});
    const inner = try page.svg(defs, "g", &.{.{ "id", "ref6a" }});
    _ = try page.svg(inner, "rect", &.{.{ "class", "c6" }});
    const outer = try page.svg(defs, "g", &.{.{ "id", "ref6b" }});
    _ = try page.svg(outer, "use", &.{.{ "href", "#ref6a" }});
    const use = try page.svg(svg, "use", &.{.{ "href", "#ref6b" }});
    const outer_instance = try page.instantiate(use, outer);
    const inner_use = try first(outer_instance, "use");
    const rect = try first(try page.instantiate(inner_use, inner), ".c6");
    try expectComputed(rect, "fill", "rgb(0, 128, 0)");
}

test "the document's rules still do not reach a shadow tree whose host is not a use element" {
    var page: Page = undefined;
    try page.init();
    defer page.deinit();
    try page.sheet(page.root, ".c8 { fill: green }");
    const svg = try page.svg(page.root, "svg", &.{});
    const g = try page.svg(svg, "g", &.{});
    const shadow = page.track(try dom.custom_elements.attachUserAgentShadow(g));
    const rect = try interfaces.Document.call_createElementNS(page.document, str(svg_ns), str("rect"), .notPassed());
    try interfaces.Element.call_setAttribute(rect, str("class"), .{ .domstring = str("c8") });
    _ = try interfaces.Node.call_appendChild(shadow, rect);
    try expectComputed(rect, "fill", "rgb(0, 0, 0)");
}
