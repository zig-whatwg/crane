//! A walk of the flat tree (CSS Scoping 1 section 2.2) for the HTML
//! engine's dumps (GitHub #465): a shadow host's children are its shadow
//! root's - open or closed ([ruling md1-1] Q5) - a slot's are its assigned
//! nodes, or its own children when none are assigned, and a template has
//! none. Iterative (an explicit stack), so a deep tree cannot overflow the
//! native stack, and in document order: each element is entered, its
//! children walked, then it is exited. The link dump (links.zig) and fit
//! mode's scoring (fit_scoring.zig) read it; the Markdown walk
//! (markdown.zig) keeps its own frames, built the same way.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const NodeBase = dom.NodeBase;

pub const Event = union(enum) {
    /// An element, before its children.
    enter: *NodeBase,
    /// The element entered last that is still open, after its children
    /// (or at once, when `skip` was called after its enter).
    exit: *NodeBase,
    /// A text node (or CDATA section).
    text: *NodeBase,
};

const Children = union(enum) {
    none,
    siblings: ?*NodeBase,
    assigned: struct { slot: *NodeBase, index: usize },
};

const Level = struct { node: *NodeBase, children: Children };

pub const Walk = struct {
    allocator: Allocator,
    stack: std.ArrayList(Level) = .empty,
    /// The root's own enter is still to come (an element root), or its
    /// children are (a document or fragment root).
    pending_root: ?*NodeBase,

    pub fn init(allocator: Allocator, root: *NodeBase) Walk {
        return .{ .allocator = allocator, .pending_root = root };
    }

    pub fn deinit(self: *Walk) void {
        self.stack.deinit(self.allocator);
    }

    /// Do not walk the children of the element `next` entered last: its
    /// exit comes next.
    pub fn skip(self: *Walk) void {
        if (self.stack.items.len > 0) self.stack.items[self.stack.items.len - 1].children = .none;
    }

    pub fn next(self: *Walk) Allocator.Error!?Event {
        if (self.pending_root) |root| {
            self.pending_root = null;
            if (root.node_type == NodeBase.ELEMENT_NODE) return try self.enter(root);
            // A document or a fragment: its children, with no enter or exit.
            try self.stack.append(self.allocator, .{ .node = root, .children = .{ .siblings = root.firstChild() } });
        }
        while (self.stack.items.len > 0) {
            const top = &self.stack.items[self.stack.items.len - 1];
            const child = nextChild(top) orelse {
                const done = self.stack.pop().?;
                if (done.node.node_type == NodeBase.ELEMENT_NODE) return .{ .exit = done.node };
                continue;
            };
            switch (child.node_type) {
                NodeBase.ELEMENT_NODE => return try self.enter(child),
                NodeBase.TEXT_NODE, NodeBase.CDATA_SECTION_NODE => return .{ .text = child },
                else => {},
            }
        }
        return null;
    }

    fn enter(self: *Walk, node: *NodeBase) Allocator.Error!Event {
        try self.stack.append(self.allocator, .{ .node = node, .children = childrenOf(node) });
        return .{ .enter = node };
    }
};

fn nextChild(level: *Level) ?*NodeBase {
    switch (level.children) {
        .none => return null,
        .siblings => |next_node| {
            const node = next_node orelse return null;
            level.children = .{ .siblings = node.next_sibling };
            return node;
        },
        .assigned => |*assigned| {
            const state = dom.slot_helpers.slotState(assigned.slot) orelse return null;
            while (assigned.index < state.assigned_nodes.items.len) {
                const ref = state.assigned_nodes.items[assigned.index];
                assigned.index += 1;
                if (ref.get()) |node| return node;
            }
            return null;
        },
    }
}

fn instanceOf(node: *NodeBase) ?*runtime.Instance {
    return dom.instance_bridge.getInstanceTyped(runtime.Instance, node);
}

/// `node`'s children in the flat tree.
fn childrenOf(node: *NodeBase) Children {
    if (node.node_type != NodeBase.ELEMENT_NODE) return .{ .siblings = node.firstChild() };
    const element = instanceOf(node) orelse return .none;
    if (dom.node_creation.elementNames(element)) |names| {
        if (std.mem.eql(u8, names.local_name, "template") and std.mem.eql(u8, names.namespace orelse "", "http://www.w3.org/1999/xhtml")) return .none;
    }
    if (node.is_shadow_host) {
        if (dom.shadow_hosts.rootForHost(element)) |shadow| {
            const shadow_node = dom.instance_bridge.getNodeBase(shadow) orelse return .none;
            return .{ .siblings = shadow_node.firstChild() };
        }
    }
    if (dom.slot_helpers.slotState(node)) |state| {
        if (state.hasAssignedNodes()) return .{ .assigned = .{ .slot = node, .index = 0 } };
    }
    return .{ .siblings = node.firstChild() };
}

/// `node`'s parent for landmarks and inheritance: its DOM parent, or for a
/// shadow root's child, the shadow root's host.
pub fn parentElement(node: *NodeBase) ?*NodeBase {
    const parent = node.parent_node orelse return null;
    if (parent.node_type == NodeBase.ELEMENT_NODE) return parent;
    if (parent.node_type != NodeBase.DOCUMENT_FRAGMENT_NODE) return null;
    const fragment = instanceOf(parent) orelse return null;
    if (fragment.vtable != &interfaces.ShadowRoot.vtable) return null;
    const host = interfaces.ShadowRoot.get_host(fragment) catch return null;
    return dom.instance_bridge.getNodeBase(host);
}
