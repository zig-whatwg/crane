//! Reading Crane's tree and computed values through the LayoutSource Crane
//! gave the platform (protocol 6.9, tmp/plans/geo-design.md 2.1) - and
//! nothing else: html_layout never sees a DOM node, only LayoutNode ids.
//! Every string a read answers is borrowed until the next read: a caller
//! uses it at once or copies it into the pass's scratch.

const std = @import("std");
const platform = @import("platform");

const LayoutNode = platform.LayoutNode;
const Allocator = std.mem.Allocator;

pub const Reader = struct {
    source: platform.LayoutSource,
    /// Where child lists and copies go: the layout pass's scratch arena,
    /// reset when the pass is done.
    scratch: Allocator,

    /// The flat-tree children of `node` (pseudo-elements' boxes included),
    /// in the scratch.
    pub fn children(self: Reader, node: LayoutNode) Allocator.Error![]const LayoutNode {
        var buffer: [64]LayoutNode = undefined;
        const count = self.source.children(self.source.context, node, &buffer, buffer.len);
        if (count <= buffer.len) return try self.scratch.dupe(LayoutNode, buffer[0..count]);
        const list = try self.scratch.alloc(LayoutNode, count);
        const again = self.source.children(self.source.context, node, list.ptr, count);
        // The tree cannot change during a 6.9 call; a source that answers a
        // different count is read as far as both agree.
        return list[0..@min(again, count)];
    }

    pub fn kind(self: Reader, node: LayoutNode) platform.LayoutNodeKind {
        return self.source.kind(self.source.context, node);
    }

    pub fn parent(self: Reader, node: LayoutNode) LayoutNode {
        return self.source.parent(self.source.context, node);
    }

    /// A Text node's data or a pseudo-element's generated text, borrowed
    /// until the next read.
    pub fn text(self: Reader, node: LayoutNode) []const u8 {
        return self.source.text(self.source.context, node).slice();
    }

    /// An element's local name (borrowed: compare it at once) and namespace.
    pub fn name(self: Reader, node: LayoutNode) struct { []const u8, platform.LayoutNamespace } {
        var namespace: platform.LayoutNamespace = .other;
        const local = self.source.name(self.source.context, node, &namespace);
        return .{ local.slice(), namespace };
    }

    /// An attribute's value, copied into the scratch; null when absent.
    pub fn attribute(self: Reader, node: LayoutNode, attribute_name: []const u8) Allocator.Error!?[]const u8 {
        var present = false;
        const value = self.source.attribute(self.source.context, node, platform.Str.from(attribute_name), &present);
        if (!present) return null;
        return try self.scratch.dupe(u8, value.slice());
    }

    /// The computed style of an element or pseudo-element box, into `out`;
    /// false when it has none. box_tree keeps one copy per distinct value
    /// (StyleStore).
    pub fn style(self: Reader, node: LayoutNode, out: *platform.LayoutStyle) bool {
        out.* = .{};
        return self.source.style(self.source.context, node, out);
    }

    /// Whether a value a layout reads of `node` may have changed since the
    /// source last answered it (LayoutSource.styleChanged; GitHub #637):
    /// true from a source that cannot tell.
    pub fn styleChanged(self: Reader, node: LayoutNode) bool {
        const ask = self.source.styleChanged orelse return true;
        return ask(self.source.context, node);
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
pub fn revision(source: platform.LayoutSource, document: LayoutNode) platform.LayoutRevision {
    var out: platform.LayoutRevision = .{};
    source.revision(source.context, document, &out);
    return out;
}
