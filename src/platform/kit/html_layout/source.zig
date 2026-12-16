//! Reading Crane's tree and computed values through the LayoutSource Crane
//! gave the platform (protocol 6.9, tmp/plans/geo-design.md 2.1) - and
//! nothing else: html_layout never sees a DOM node, only LayoutNode ids.
//! Every string a read answers is borrowed until the next read, so what the
//! box tree keeps is copied into the layout's arena here.

const std = @import("std");
const platform = @import("platform");

const LayoutNode = platform.LayoutNode;
const Allocator = std.mem.Allocator;

pub const Reader = struct {
    source: platform.LayoutSource,
    /// Where copies and child lists go: the document layout's arena.
    arena: Allocator,

    /// The flat-tree children of `node` (pseudo-elements' boxes included),
    /// a list the caller frees with `allocator` once it has walked them.
    pub fn children(self: Reader, allocator: Allocator, node: LayoutNode) Allocator.Error![]LayoutNode {
        var buffer: [64]LayoutNode = undefined;
        const count = self.source.children(self.source.context, node, &buffer, buffer.len);
        if (count <= buffer.len) return try allocator.dupe(LayoutNode, buffer[0..count]);
        const list = try allocator.alloc(LayoutNode, count);
        const again = self.source.children(self.source.context, node, list.ptr, count);
        // The tree cannot change during a 6.9 call; a source that answers a
        // different count is read as far as both agree.
        if (again >= count) return list;
        return allocator.realloc(list, again);
    }

    pub fn kind(self: Reader, node: LayoutNode) platform.LayoutNodeKind {
        return self.source.kind(self.source.context, node);
    }

    /// A Text node's data or a pseudo-element's generated text, copied.
    pub fn text(self: Reader, node: LayoutNode) Allocator.Error![]const u8 {
        const str = self.source.text(self.source.context, node);
        return try self.arena.dupe(u8, str.slice());
    }

    /// An element's local name (borrowed: compare it at once) and namespace.
    pub fn name(self: Reader, node: LayoutNode) struct { []const u8, platform.LayoutNamespace } {
        var namespace: platform.LayoutNamespace = .other;
        const local = self.source.name(self.source.context, node, &namespace);
        return .{ local.slice(), namespace };
    }

    /// An attribute's value, copied; null when absent.
    pub fn attribute(self: Reader, node: LayoutNode, attribute_name: []const u8) Allocator.Error!?[]const u8 {
        var present = false;
        const value = self.source.attribute(self.source.context, node, platform.Str.from(attribute_name), &present);
        if (!present) return null;
        return try self.arena.dupe(u8, value.slice());
    }

    /// The computed style of an element or pseudo-element box, into `out`;
    /// false when it has none. box_tree keeps one copy per distinct value
    /// (Builder.styleOf).
    pub fn style(self: Reader, node: LayoutNode, out: *platform.LayoutStyle) bool {
        out.* = .{};
        return self.source.style(self.source.context, node, out);
    }

    pub fn naturalSize(self: Reader, node: LayoutNode) platform.NaturalSize {
        return self.source.naturalSize(self.source.context, node);
    }

    pub fn viewportSize(self: Reader, document: LayoutNode) platform.Size {
        return self.source.viewportSize(self.source.context, document);
    }

    pub fn quirksMode(self: Reader, document: LayoutNode) platform.QuirksMode {
        return self.source.quirksMode(self.source.context, document);
    }
};

/// The source's revision of `document`, read once per 6.9 call.
pub fn revision(source: platform.LayoutSource, document: LayoutNode) u64 {
    return source.revision(source.context, document);
}
