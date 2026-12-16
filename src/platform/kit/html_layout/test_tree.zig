//! A LayoutSource over an in-memory tree, for html_layout's own tests: the
//! layout algorithms pinned per case, with no browser and no Crane.

const std = @import("std");
const platform = @import("platform");

const LayoutNode = platform.LayoutNode;
const LayoutStyle = platform.LayoutStyle;
const Allocator = std.mem.Allocator;

pub const Node = struct {
    kind: platform.LayoutNodeKind,
    name: []const u8 = "",
    namespace: platform.LayoutNamespace = .html,
    text: []const u8 = "",
    style: LayoutStyle = .{},
    has_style: bool = true,
    children: std.ArrayList(u64) = .empty,
    attributes: std.ArrayList(struct { []const u8, []const u8 }) = .empty,
    natural: platform.NaturalSize = .{},
};

/// Node 1 is the document; ids are indexes + 1.
pub const TestTree = struct {
    allocator: Allocator,
    nodes: std.ArrayList(Node) = .empty,
    viewport: platform.Size = .{ .width = 800, .height = 600 },
    quirks: platform.QuirksMode = .no_quirks,
    revision_value: u64 = 1,

    pub const document: LayoutNode = .{ .id = 1 };

    pub fn init(allocator: Allocator) !TestTree {
        var tree: TestTree = .{ .allocator = allocator };
        try tree.nodes.append(allocator, .{ .kind = .document, .has_style = false });
        return tree;
    }

    pub fn deinit(self: *TestTree) void {
        for (self.nodes.items) |*node| {
            node.children.deinit(self.allocator);
            node.attributes.deinit(self.allocator);
        }
        self.nodes.deinit(self.allocator);
    }

    fn add(self: *TestTree, parent: u64, node: Node) !u64 {
        try self.nodes.append(self.allocator, node);
        const id: u64 = self.nodes.items.len;
        try self.nodes.items[parent - 1].children.append(self.allocator, id);
        return id;
    }

    /// An HTML element under `parent` with `style`.
    pub fn element(self: *TestTree, parent: u64, name: []const u8, style: LayoutStyle) !u64 {
        return self.add(parent, .{ .kind = .element, .name = name, .style = style });
    }

    pub fn text(self: *TestTree, parent: u64, data: []const u8) !u64 {
        return self.add(parent, .{ .kind = .text, .text = data, .has_style = false });
    }

    pub fn pseudo(self: *TestTree, parent: u64, kind: platform.LayoutNodeKind, content: []const u8, style: LayoutStyle) !u64 {
        return self.add(parent, .{ .kind = kind, .text = content, .style = style });
    }

    pub fn setAttribute(self: *TestTree, node: u64, name: []const u8, value: []const u8) !void {
        try self.nodes.items[node - 1].attributes.append(self.allocator, .{ name, value });
    }

    pub fn setNatural(self: *TestTree, node: u64, natural: platform.NaturalSize) void {
        self.nodes.items[node - 1].natural = natural;
    }

    /// The node itself, to change it between layouts (then `touch`).
    pub fn at(self: *TestTree, node: u64) *Node {
        return &self.nodes.items[node - 1];
    }

    /// Move the revision: the next 6.9 call lays out again.
    pub fn touch(self: *TestTree) void {
        self.revision_value += 1;
    }

    pub fn source(self: *TestTree) platform.LayoutSource {
        return .{
            .context = self,
            .children = childrenOf,
            .kind = kindOf,
            .text = textOf,
            .name = nameOf,
            .attribute = attributeOf,
            .style = styleOf,
            .naturalSize = naturalOf,
            .viewportSize = viewportOf,
            .quirksMode = quirksOf,
            .revision = revisionOf,
        };
    }

    fn of(context: ?*anyopaque) *TestTree {
        return @ptrCast(@alignCast(context.?));
    }

    fn nodeOf(self: *TestTree, node: LayoutNode) ?*Node {
        if (node.id == 0 or node.id > self.nodes.items.len) return null;
        return &self.nodes.items[node.id - 1];
    }

    fn childrenOf(context: ?*anyopaque, node: LayoutNode, out: [*]LayoutNode, capacity: u32) callconv(.c) u32 {
        const self = of(context);
        const n = self.nodeOf(node) orelse return 0;
        for (n.children.items, 0..) |child, i| {
            if (i < capacity) out[i] = .{ .id = child };
        }
        return @intCast(n.children.items.len);
    }

    fn kindOf(context: ?*anyopaque, node: LayoutNode) callconv(.c) platform.LayoutNodeKind {
        const n = of(context).nodeOf(node) orelse return .none;
        return n.kind;
    }

    fn textOf(context: ?*anyopaque, node: LayoutNode) callconv(.c) platform.Str {
        const n = of(context).nodeOf(node) orelse return .empty;
        return platform.Str.from(n.text);
    }

    fn nameOf(context: ?*anyopaque, node: LayoutNode, namespace: *platform.LayoutNamespace) callconv(.c) platform.Str {
        const n = of(context).nodeOf(node) orelse return .empty;
        namespace.* = n.namespace;
        return platform.Str.from(n.name);
    }

    fn attributeOf(context: ?*anyopaque, node: LayoutNode, name: platform.Str, present: *bool) callconv(.c) platform.Str {
        present.* = false;
        const n = of(context).nodeOf(node) orelse return .empty;
        for (n.attributes.items) |attribute| {
            if (std.mem.eql(u8, attribute[0], name.slice())) {
                present.* = true;
                return platform.Str.from(attribute[1]);
            }
        }
        return .empty;
    }

    fn styleOf(context: ?*anyopaque, node: LayoutNode, out: *LayoutStyle) callconv(.c) bool {
        const n = of(context).nodeOf(node) orelse return false;
        if (!n.has_style) return false;
        out.* = n.style;
        return true;
    }

    fn naturalOf(context: ?*anyopaque, node: LayoutNode) callconv(.c) platform.NaturalSize {
        const n = of(context).nodeOf(node) orelse return .{};
        return n.natural;
    }

    fn viewportOf(context: ?*anyopaque, document_node: LayoutNode) callconv(.c) platform.Size {
        _ = document_node;
        return of(context).viewport;
    }

    fn quirksOf(context: ?*anyopaque, document_node: LayoutNode) callconv(.c) platform.QuirksMode {
        _ = document_node;
        return of(context).quirks;
    }

    fn revisionOf(context: ?*anyopaque, document_node: LayoutNode) callconv(.c) u64 {
        _ = document_node;
        return of(context).revision_value;
    }
};

/// Styles the tests build trees from: UA-like defaults in Ahem, so text
/// measures exactly (every glyph 1 em).
pub fn block() LayoutStyle {
    var style: LayoutStyle = .{};
    style.display = .{ .outer = .block };
    style.font_family_len = 4;
    @memcpy(style.font_family[0..4], "ahem");
    style.font_size = 10;
    return style;
}

pub fn inlineBox() LayoutStyle {
    var style = block();
    style.display = .{ .outer = .inline_ };
    return style;
}

pub fn inlineBlock() LayoutStyle {
    var style = block();
    style.display = .{ .outer = .inline_, .inner = .flow_root };
    return style;
}

pub fn none() LayoutStyle {
    var style = block();
    style.display = .{ .box = .none };
    return style;
}

pub fn contents() LayoutStyle {
    var style = block();
    style.display = .{ .box = .contents };
    return style;
}

/// A root element and a body (each display block, no margins) under the
/// test tree's document: the ids of html and body.
pub fn page(tree: *TestTree) !struct { u64, u64 } {
    const html = try tree.element(TestTree.document.id, "html", block());
    const body = try tree.element(html, "body", block());
    return .{ html, body };
}
