//! A LayoutSource over an in-memory tree, for html_layout's own tests: the
//! layout algorithms pinned per case, with no browser and no Crane.

const std = @import("std");
const platform = @import("platform");
const style_mod = @import("style.zig");

const LayoutNode = platform.LayoutNode;
const LayoutStyle = platform.LayoutStyle;
const Allocator = std.mem.Allocator;

pub const Node = struct {
    kind: platform.LayoutNodeKind,
    /// The flat-tree parent's id; 0 for the document and a removed node.
    parent: u64 = 0,
    name: []const u8 = "",
    namespace: platform.LayoutNamespace = .html,
    text: []const u8 = "",
    style: LayoutStyle = .{},
    has_style: bool = true,
    children: std.ArrayList(u64) = .empty,
    attributes: std.ArrayList(struct { []const u8, []const u8 }) = .empty,
    natural: platform.NaturalSize = .{},
    /// Freed (`free`): its id names nothing, as a LayoutNode kept past its
    /// node's end does in Crane.
    freed: bool = false,
    /// What `style` last answered of it - its style, and an element's
    /// pseudo-element children's styles and text - as a fingerprint
    /// (`fingerprint`): what `styleChanged` compares (GitHub #637); null
    /// before the first answer.
    answered: ?u64 = null,
};

/// Node 1 is the document; ids are indexes + 1.
pub const TestTree = struct {
    allocator: Allocator,
    nodes: std.ArrayList(Node) = .empty,
    viewport: platform.Size = .{ .width = 800, .height = 600 },
    quirks: platform.QuirksMode = .no_quirks,
    revision_value: u64 = 1,
    /// LayoutRevision.document: what lays the whole document out.
    document_revision: u64 = 1,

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
        var added = node;
        added.parent = parent;
        try self.nodes.append(self.allocator, added);
        const id: u64 = self.nodes.items.len;
        try self.nodes.items[parent - 1].children.append(self.allocator, id);
        return id;
    }

    /// Move `node` (not in a tree) under `parent`, before `before` (a child
    /// of `parent`; 0: last).
    pub fn insertBefore(self: *TestTree, parent: u64, node: u64, before: u64) !void {
        const list = &self.nodes.items[parent - 1].children;
        const position = if (before == 0) list.items.len else std.mem.indexOfScalar(u64, list.items, before).?;
        try list.insert(self.allocator, position, node);
        self.nodes.items[node - 1].parent = parent;
    }

    /// Take `node` out of its parent's children (its subtree goes with it).
    pub fn remove(self: *TestTree, node: u64) void {
        const parent = self.nodes.items[node - 1].parent;
        if (parent == 0) return;
        const list = &self.nodes.items[parent - 1].children;
        const position = std.mem.indexOfScalar(u64, list.items, node).?;
        _ = list.orderedRemove(position);
        self.nodes.items[node - 1].parent = 0;
    }

    /// Free `node` and its subtree (out of every tree: `remove` first): their
    /// ids name nothing from here on - a report read lazily may name a node
    /// freed since (protocol 6.9 `.removed`).
    pub fn free(self: *TestTree, node: u64) void {
        const n = &self.nodes.items[node - 1];
        n.freed = true;
        for (n.children.items) |child| self.free(child);
    }

    /// A node made out of any tree, to insert later (insertBefore).
    pub fn create(self: *TestTree, node: Node) !u64 {
        try self.nodes.append(self.allocator, node);
        return self.nodes.items.len;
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

    /// Move the revision's tree part, as a DOM mutation does: the next 6.9
    /// call lays out again - what the reports since name, or the whole
    /// document when nothing was reported.
    pub fn touch(self: *TestTree) void {
        self.revision_value += 1;
    }

    /// Move the revision's document part, as a style sheet or the viewport
    /// does: the next 6.9 call lays out the whole document.
    pub fn touchDocument(self: *TestTree) void {
        self.document_revision += 1;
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
            .parent = parentOf,
            .styleChanged = styleChangedOf,
        };
    }

    fn of(context: ?*anyopaque) *TestTree {
        return @ptrCast(@alignCast(context.?));
    }

    fn nodeOf(self: *TestTree, node: LayoutNode) ?*Node {
        if (node.id == 0 or node.id > self.nodes.items.len) return null;
        const n = &self.nodes.items[node.id - 1];
        if (n.freed) return null;
        return n;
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
        const self = of(context);
        const n = self.nodeOf(node) orelse return false;
        if (!n.has_style) return false;
        out.* = n.style;
        n.answered = self.fingerprint(n);
        return true;
    }

    /// Exactly what Crane's answer approximates from above: whether the node
    /// differs from what `style` last answered of it (GitHub #637).
    fn styleChangedOf(context: ?*anyopaque, node: LayoutNode) callconv(.c) bool {
        const self = of(context);
        const n = self.nodeOf(node) orelse return true;
        const answered = n.answered orelse return true;
        return self.fingerprint(n) != answered;
    }

    /// A node's style - and an element's pseudo-element children's, with
    /// their text - as a number that moves when any moves.
    fn fingerprint(self: *TestTree, n: *const Node) u64 {
        var hasher = std.hash.Wyhash.init(0);
        mix(&hasher, n);
        if (n.kind == .element) for (n.children.items) |child| {
            const c = self.nodeOf(.{ .id = child }) orelse continue;
            switch (c.kind) {
                .before, .after, .marker => {
                    hasher.update(std.mem.asBytes(&child));
                    mix(&hasher, c);
                },
                else => {},
            }
        };
        return hasher.final();
    }

    fn mix(hasher: *std.hash.Wyhash, n: *const Node) void {
        const has_style: u8 = @intFromBool(n.has_style);
        hasher.update(std.mem.asBytes(&has_style));
        const style_hash = style_mod.hashStyle(&n.style);
        hasher.update(std.mem.asBytes(&style_hash));
        hasher.update(n.text);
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

    fn revisionOf(context: ?*anyopaque, document_node: LayoutNode, out: *platform.LayoutRevision) callconv(.c) void {
        _ = document_node;
        const self = of(context);
        out.* = .{ .tree = self.revision_value, .document = self.document_revision };
    }

    fn parentOf(context: ?*anyopaque, node: LayoutNode) callconv(.c) LayoutNode {
        const n = of(context).nodeOf(node) orelse return .none;
        return .{ .id = n.parent };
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
