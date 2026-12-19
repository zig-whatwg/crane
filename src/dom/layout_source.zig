//! Crane's side of the platform's layout input (docs/platform-protocol.md
//! 6.9, LayoutSource; tmp/plans/geo-design.md 2.1 and 2.2; GitHub #511): how
//! whatever renderer the compiled-in platform plugs in reads Crane's flat
//! tree and computed values. Generic, not HTML-renderer code: it answers what
//! the DOM holds and CSS computed - never a size, a position or anything
//! else a renderer decides - so a SwiftUI or Compose renderer reads the same.
//!
//! Node identity (geo-design 2.2). A LayoutNode id is the node's slot in its
//! Browser's heap and the low bits of the slot's slab generation, packed:
//! `resolve` answers the node only while the slot still holds the occupant
//! the id was made for, so an id a renderer keeps past its node's end names
//! nothing - never a node a reissued slot now holds (runtime.SlabAllocator:
//! a generation is never reused within a Browser). A pseudo-element's box
//! is its originating element's id with the pseudo-element's kind in two
//! bits.
//!
//!     bits 63..32  the slot's index in the Browser's heap window (offset >> 5)
//!     bits 31..30  the box: the node itself, ::before, ::after or ::marker
//!     bits 29..0   the slot's generation, its low 30 bits
//!
//! A stale id is mistaken for a live one only when its slot was reissued
//! under a generation equal in its low 30 bits: one in 2^30 per reuse.
//!
//! Every read runs on the Browser's agent thread inside a 6.9 call. It runs
//! no script and changes nothing: a computed style is read held and released
//! inside the call (lint-held-style), and every string a read answers lives
//! in `Source.scratch` (or in the node) until the next read.

const std = @import("std");
const builtin = @import("builtin");
const runtime = @import("runtime");
const platform = @import("platform");
const interfaces = @import("interfaces");
const css = @import("css");
const NodeBase = @import("node_base.zig").NodeBase;
const bridge = @import("instance_bridge.zig");
const a11y = @import("accessibility.zig");
const element_data = @import("element_data.zig");
const shadows = @import("shadow_hosts.zig");
const slots = @import("slot_helpers.zig");
const style_engine = @import("style/engine.zig");
const style_hooks = @import("style/hooks.zig");
const element_style = @import("style/element_style.zig");
const refcount = @import("refcount.zig");
const document_internals = @import("document_internals.zig");
const character_data = @import("character_data.zig");
const image_sources = @import("image_sources.zig");
const html_pseudo_classes = @import("html_pseudo_classes.zig");
const embedded_rendering = @import("embedded_rendering.zig");

const Instance = runtime.Instance;
pub const LayoutNode = platform.LayoutNode;
pub const LayoutNodeKind = platform.LayoutNodeKind;
pub const LayoutStyle = platform.LayoutStyle;
const LayoutLength = platform.LayoutLength;
const ComputedStyle = css.computed_style.ComputedStyle;
const Value = css.style_values.Value;

/// Which box of a node an id names.
pub const Pseudo = enum(u2) { none = 0, before = 1, after = 2, marker = 3 };

const Heap = runtime.BrowserScope.Heap;
const slot_shift = std.math.log2_int(usize, runtime.SlabAllocator.slot_bytes);
const address_mask: u64 = (@as(u64, 1) << 56) - 1;
const generation_bits = 30;
const generation_mask: u64 = (@as(u64, 1) << generation_bits) - 1;

/// The window a Browser heap's slots are in (heap.heapOf's masking); 0 for
/// a pointer32 heap, whose slot index is the address's.
fn windowBase(address: u64) u64 {
    return switch (Heap.profile) {
        .full, .small => (address & address_mask) & ~(Heap.layout.window_bytes - 1),
        .pointer32 => 0,
    };
}

/// The id of `node`'s own box, or of its pseudo-element `pseudo`'s.
pub fn idOf(node: *Instance, pseudo: Pseudo) LayoutNode {
    const address: u64 = @intFromPtr(node) & address_mask;
    const index = (address - windowBase(address)) >> slot_shift;
    const generation = runtime.SlabAllocator.generationOf(node) & generation_mask;
    return .{ .id = (index << 32) | (@as(u64, @backingInt(pseudo)) << generation_bits) | generation };
}

pub const Resolved = struct { node: *Instance, pseudo: Pseudo };

/// What `id` names in the Browser whose heap holds `anchor` (any of its
/// Instances: the document a read is about): the node, while its slot holds
/// the occupant the id was made for; null otherwise.
pub fn resolve(anchor: *const Instance, id: LayoutNode) ?Resolved {
    return resolveIn(windowBase(@intFromPtr(anchor)), id);
}

fn resolveIn(base: u64, id: LayoutNode) ?Resolved {
    if (id.id == 0) return null;
    const offset = (id.id >> 32) << slot_shift;
    // Only a slot of the heap's objects range is read: an id that is no
    // node's (an address handed in by mistake) names nothing.
    if (Heap.profile == .full) {
        if (offset < Heap.layout.objects.offset or offset >= Heap.layout.objects.end()) return null;
    } else if (Heap.profile == .small) {
        if (offset >= Heap.layout.window_bytes) return null;
    }
    const address = base + offset;
    if (address == 0) return null;
    const node: *Instance = @ptrFromInt(@as(usize, @intCast(address)));
    const generation = runtime.SlabAllocator.generationOf(node);
    if (generation == runtime.SlabAllocator.dead_generation) return null;
    if ((generation & generation_mask) != (id.id & generation_mask)) return null;
    const pseudo: Pseudo = @fromBackingInt(@as(u2, @truncate(id.id >> generation_bits)));
    return .{ .node = node, .pseudo = pseudo };
}

/// The id a read about `node` (or null: none) passes the platform.
pub fn nodeId(node: ?*Instance) LayoutNode {
    return if (node) |n| idOf(n, .none) else .none;
}

/// The node a renderer's id names, for a read that answers one (hitTest,
/// offsetParent): a pseudo-element's box answers its element.
pub fn nodeOf(anchor: *const Instance, id: LayoutNode) ?*Instance {
    const resolved = resolve(anchor, id) orelse return null;
    return resolved.node;
}

/// The source's context: one per Browser, kept by its platform state.
pub const Source = struct {
    allocator: std.mem.Allocator,
    /// The Browser whose heap issues its nodes: every id of the Browser
    /// names a slot in that heap's window.
    scope: *runtime.BrowserScope,
    /// What `text` answers for a pseudo-element: valid until the next read.
    scratch: std.ArrayList(u8) = .empty,
    /// The Browser's platform, which `revision` reads the environment's
    /// revision from (html.platform_state sets it with the source): a
    /// read's revision asks no supplement lookup for it.
    browser: ?*platform.BrowserPlatform = null,
    /// The layout passes begun and not ended (protocol 6.9
    /// LayoutSource.beginPass; GitHub #586), innermost last: the first
    /// `pass_capacity` each with its slot's style reader, any past them read
    /// unscoped. A pass nests only inside another document's.
    passes: [pass_capacity]Pass = @splat(.{}),
    pass_depth: u32 = 0,
    /// The :read-write tests `elementState` made for an editing host's
    /// line (HTML's isContentEditable, which walks the ancestors), over the
    /// Browser's reads: what a test reads to see that an element that
    /// cannot be an editing host's root asks none (GitHub #637).
    read_write_tests: u64 = 0,

    /// The source of `scope`'s Browser. Its heap may not exist yet - the
    /// platform state is made as the Browser starts, the heap with its first
    /// object (BrowserScope.heapEngine) - so its window is read when an id
    /// is resolved, by which time a node exists to name.
    pub fn init(allocator: std.mem.Allocator, scope: *runtime.BrowserScope) Source {
        return .{ .allocator = allocator, .scope = scope };
    }

    fn resolveId(self: *const Source, id: LayoutNode) ?Resolved {
        const heap = self.scope.heap orelse return null;
        return resolveIn(windowBase(@intFromPtr(heap)), id);
    }

    pub fn deinit(self: *Source) void {
        // A pass left open (a renderer that never ended it) holds a scope.
        while (self.pass_depth > 0) endPassOf(self);
        for (&self.passes) |*pass| if (pass.reader) |*reader| reader.deinit();
        self.scratch.deinit(self.allocator);
    }

    /// The LayoutSource the platform is handed (setLayoutSource). `self`
    /// must outlive every 6.9 call of its Browser.
    pub fn layoutSource(self: *Source) platform.LayoutSource {
        return .{
            .context = self,
            .children = children,
            .kind = kind,
            .text = text,
            .name = name,
            .attribute = attribute,
            .style = style,
            .naturalSize = naturalSize,
            .viewportSize = viewportSize,
            .quirksMode = quirksMode,
            .revision = revision,
            .parent = parentOf,
            .beginPass = beginPass,
            .endPass = endPass,
            .styleChanged = styleChanged,
        };
    }
};

/// The most passes `Source` keeps a reader for at once: a document's, and
/// the few another document's may nest (none does today).
const pass_capacity = 4;

/// One layout pass's style reads (GitHub #586): a TreeStyleReader scope
/// open on the pass's document from its first style read to `endPass`, so
/// every style read the pass makes - `style`, `children`'s pseudo-elements,
/// `text`'s generated content, through style_engine.computedStyle and
/// generatedPseudosForLayout - takes the scope's reader (#597's rule): its
/// inputs prepared once, each read starting at the nearest lineage entry
/// read before it - in a layout's tree-order walk, its parent - instead of
/// preparing again and validating its lineage from the root. A layout pass
/// runs no script and changes nothing (the LayoutSource contract), which is
/// what a scope requires; Blink and Gecko lay out from the computed styles
/// their last style recalc left, read off the layout objects and frames.
/// Before it, about two thirds of a forced read's style reads after an
/// ancestor's class change were the layout's, each with its own setup.
///
/// The scope opens at the pass's first style read (`openPassScope`), not at
/// `beginPass`: a pass that reads no style - an attribute no box reads, a
/// class set to the value it had - pays nothing for it (the first cut opened
/// it at every pass: tests/perf's style.geometry-read-same-class-3000 read
/// 1.044 instructions on Linux). The slot's reader is made at its first
/// scope and kept, reset at each pass's end (`TreeStyleReader.reset`): its
/// lineage's buffer - the deepest lineage a pass read, about 64 bytes an
/// entry - stays with the Browser's source, so a pass grows into it rather
/// than allocating it again.
const Pass = struct {
    /// Made at the slot's first scope; kept, with its lineage's buffer.
    reader: ?style_engine.TreeStyleReader = null,
    /// The pass's document, until its first style read opens the scope.
    document: ?*Instance = null,
    /// The open scope, from the pass's first style read to its end.
    scope: ?style_engine.ReadScope = null,
};

fn beginPass(context: ?*anyopaque, document: LayoutNode) callconv(.c) void {
    const self = sourceOf(context);
    defer self.pass_depth += 1;
    if (self.pass_depth >= pass_capacity) return;
    const pass = &self.passes[self.pass_depth];
    pass.scope = null;
    pass.document = null;
    const resolved = self.resolveId(document) orelse return;
    if (resolved.pseudo != .none) return;
    pass.document = resolved.node;
}

/// A read about to read a style: the innermost pass's scope, opened now if
/// this is the pass's first.
fn openPassScope(self: *Source) void {
    if (self.pass_depth == 0 or self.pass_depth > pass_capacity) return;
    const pass = &self.passes[self.pass_depth - 1];
    if (pass.scope != null) return;
    const document = pass.document orelse return;
    if (pass.reader == null) pass.reader = .init(self.allocator);
    pass.scope = pass.reader.?.open(document);
}

fn endPass(context: ?*anyopaque, document: LayoutNode) callconv(.c) void {
    _ = document;
    endPassOf(sourceOf(context));
}

fn endPassOf(self: *Source) void {
    if (self.pass_depth == 0) return;
    self.pass_depth -= 1;
    if (self.pass_depth >= pass_capacity) return;
    const pass = &self.passes[self.pass_depth];
    pass.document = null;
    const scope = pass.scope orelse return;
    scope.close();
    pass.scope = null;
    if (pass.reader) |*reader| reader.reset();
}

// ---------------------------------------------------------------------------
// Reporting changes (protocol 6.9 invalidateLayout; GitHub #547)
// ---------------------------------------------------------------------------

/// `node`'s change, told to its document's layout when the document is laid
/// out (refcount's layout watch: a geometry read laid it out); nothing
/// otherwise - a page that reads no geometry pays one bit test. The tree
/// version's moves report through here (refcount.bumpTreeVersion), and so
/// do the style changes the style engine narrows to elements
/// (style/invalidation.zig, style/engine.zig): each a node and why, the
/// layout reading what changed again when it next lays out.
pub fn changed(node: *Instance, reason: platform.InvalidationReason) void {
    const base = bridge.getNodeBase(node) orelse return;
    const document_base = if (base.node_type == NodeBase.DOCUMENT_NODE) base else base.getNodeDocument() orelse return;
    const document = document_base.registeredInstance() orelse return;
    if (!refcount.layoutWatched(document)) return;
    const send = style_hooks.layoutChanged() orelse return;
    send(document, node, reason, null);
}

/// `child` was inserted into `parent` (`.inserted`) or removed from it
/// (`.removed`; DOM insert and remove, refcount.linkChild / unlinkChild):
/// the change told with both, as Blink's ContainerNode::ChildrenChanged and
/// Gecko's ContentInserted / ContentRemoved name the container and the child
/// (GitHub #584). A child that makes no box (neither an element nor a Text
/// node: a comment, a processing instruction) is told as none, and so is one
/// the source cannot name (no registered instance: the layout never reads
/// it).
pub fn childChanged(parent: *NodeBase, child: *NodeBase, reason: platform.InvalidationReason) void {
    const document_base = if (parent.node_type == NodeBase.DOCUMENT_NODE) parent else parent.getNodeDocument() orelse return;
    const document = document_base.registeredInstance() orelse return;
    if (!refcount.layoutWatched(document)) return;
    const instance = parent.registeredInstance() orelse return;
    const send = style_hooks.layoutChanged() orelse return;
    const boxed = switch (child.node_type) {
        NodeBase.ELEMENT_NODE, NodeBase.TEXT_NODE, NodeBase.CDATA_SECTION_NODE => child.registeredInstance(),
        else => null,
    };
    send(document, instance, reason, boxed);
}

/// `changed` for a node the caller has as a NodeBase.
pub fn changedNode(node: *NodeBase, reason: platform.InvalidationReason) void {
    const document_base = if (node.node_type == NodeBase.DOCUMENT_NODE) node else node.getNodeDocument() orelse return;
    const document = document_base.registeredInstance() orelse return;
    if (!refcount.layoutWatched(document)) return;
    const instance = node.registeredInstance() orelse return;
    const send = style_hooks.layoutChanged() orelse return;
    send(document, instance, reason, null);
}

fn sourceOf(context: ?*anyopaque) *Source {
    return @ptrCast(@alignCast(context.?));
}

// ---------------------------------------------------------------------------
// The reads
// ---------------------------------------------------------------------------

/// The flat tree's children of `id` (DOM 4.2.2.3, CSS Scoping 3) with the
/// boxes of an element's pseudo-elements: ::marker and ::before first,
/// ::after last - Blink's LayoutTreeBuilderTraversal order, as
/// accessibility_tree's flatChildren walks it.
fn children(context: ?*anyopaque, id: LayoutNode, out: [*]LayoutNode, capacity: u32) callconv(.c) u32 {
    const source = sourceOf(context);
    const resolved = source.resolveId(id) orelse return 0;
    if (resolved.pseudo != .none) return 0;
    const node = resolved.node;
    const base = bridge.getNodeBase(node) orelse return 0;
    var list: Collector = .{ .out = out, .capacity = capacity };
    if (base.node_type == NodeBase.ELEMENT_NODE) {
        openPassScope(source);
        const pseudos = style_engine.generatedPseudosForLayout(node);
        // A pseudo-element with no box has nothing more for the layout to
        // read (`styleChanged`): it was told so now.
        if (element_style.existingOf(node)) |state| state.layout.listed(pseudos.before, pseudos.after, pseudos.marker);
        if (pseudos.marker) list.add(idOf(node, .marker));
        if (pseudos.before) list.add(idOf(node, .before));
        if (shadows.rootForHost(node)) |shadow| {
            if (bridge.getNodeBase(shadow)) |shadow_base| list.childNodes(shadow_base);
        } else if (slotted(base)) |slot| {
            for (slot.assigned_nodes.items) |ref| if (ref.get()) |assigned| if (a11y.instance(assigned)) |n| list.add(idOf(n, .none));
        } else {
            list.childNodes(base);
        }
        if (pseudos.after) list.add(idOf(node, .after));
    } else if (base.node_type == NodeBase.DOCUMENT_NODE or base.node_type == NodeBase.DOCUMENT_FRAGMENT_NODE) {
        list.childNodes(base);
    }
    return list.count;
}

/// A slot with assigned nodes: its flat-tree children are those (CSS
/// Scoping 3: an unassigned slot's are its own children).
fn slotted(base: *NodeBase) ?*slots.SlotState {
    const slot = slots.slotState(base) orelse return null;
    return if (slot.hasAssignedNodes()) slot else null;
}

const Collector = struct {
    out: [*]LayoutNode,
    capacity: u32,
    count: u32 = 0,

    fn add(self: *Collector, id: LayoutNode) void {
        if (self.count < self.capacity) self.out[self.count] = id;
        self.count += 1;
    }

    fn childNodes(self: *Collector, base: *NodeBase) void {
        var at = base.firstChild();
        while (at) |current| : (at = current.next_sibling) {
            if (a11y.instance(current)) |n| self.add(idOf(n, .none));
        }
    }
};

fn kind(context: ?*anyopaque, id: LayoutNode) callconv(.c) platform.LayoutNodeKind {
    const resolved = sourceOf(context).resolveId(id) orelse return .none;
    switch (resolved.pseudo) {
        .before => return .before,
        .after => return .after,
        .marker => return .marker,
        .none => {},
    }
    const base = bridge.getNodeBase(resolved.node) orelse return .none;
    return switch (base.node_type) {
        NodeBase.ELEMENT_NODE => .element,
        NodeBase.TEXT_NODE, NodeBase.CDATA_SECTION_NODE => .text,
        NodeBase.DOCUMENT_NODE => .document,
        else => .none,
    };
}

/// A Text node's data; a ::before's or ::after's generated text - the
/// strings of its computed `content` (CSS Content 3: counters, quotes and
/// images are left out: APPROXIMATION).
fn text(context: ?*anyopaque, id: LayoutNode) callconv(.c) platform.Str {
    const source = sourceOf(context);
    const resolved = source.resolveId(id) orelse return .empty;
    switch (resolved.pseudo) {
        .none => return platform.Str.from(character_data.dataOf(resolved.node) orelse ""),
        .marker => return .empty,
        .before, .after => {},
    }
    openPassScope(source);
    const held = (style_engine.computedStyle(resolved.node, pseudoName(resolved.pseudo)) catch return .empty) orelse return .empty;
    defer held.release();
    const value = (Read{ .style = held.style }).get(.content);
    if (value != .content) return .empty;
    source.scratch.clearRetainingCapacity();
    const content = value.content;
    const items = if (content.alternate) |alternate| content.items[0..alternate] else content.items;
    for (items) |item| if (item.kind == .text) {
        source.scratch.appendSlice(source.allocator, item.text) catch return .empty;
    };
    return platform.Str.from(source.scratch.items);
}

fn pseudoName(pseudo: Pseudo) []const u8 {
    return switch (pseudo) {
        .before => "before",
        .after => "after",
        .marker => "marker",
        .none => "",
    };
}

fn name(context: ?*anyopaque, id: LayoutNode, namespace: *platform.LayoutNamespace) callconv(.c) platform.Str {
    namespace.* = .other;
    const resolved = sourceOf(context).resolveId(id) orelse return .empty;
    if (resolved.pseudo != .none) return .empty;
    const data = element_data.of(resolved.node) orelse return .empty;
    const ns = data.namespaceSlice() orelse "";
    namespace.* = if (std.mem.eql(u8, ns, "http://www.w3.org/1999/xhtml")) .html else if (std.mem.eql(u8, ns, "http://www.w3.org/2000/svg")) .svg else if (std.mem.eql(u8, ns, "http://www.w3.org/1998/Math/MathML")) .mathml else .other;
    return platform.Str.from(data.localName());
}

fn attribute(context: ?*anyopaque, id: LayoutNode, attribute_name: platform.Str, present: *bool) callconv(.c) platform.Str {
    present.* = false;
    const resolved = sourceOf(context).resolveId(id) orelse return .empty;
    if (resolved.pseudo != .none) return .empty;
    const value = a11y.attribute(resolved.node, attribute_name.slice()) orelse return .empty;
    present.* = true;
    return platform.Str.from(value);
}

fn style(context: ?*anyopaque, id: LayoutNode, out: *LayoutStyle) callconv(.c) bool {
    const source = sourceOf(context);
    const resolved = source.resolveId(id) orelse return false;
    openPassScope(source);
    const pseudo: ?[]const u8 = if (resolved.pseudo == .none) null else pseudoName(resolved.pseudo);
    const held = (style_engine.computedStyle(resolved.node, pseudo) catch return false) orelse return false;
    defer held.release();
    fill(held.style, out);
    const state = element_style.existingOf(resolved.node);
    if (resolved.pseudo == .none) {
        const now = elementState(source, resolved.node, held.style);
        out.line_if_empty = now.line_if_empty;
        out.base_select = now.base_select;
        out.picker_open = now.picker_open;
        // What was answered is the layout's now (`styleChanged`).
        if (state) |s| s.layout.answered(now.bits());
    } else if (state) |s| s.layout.answeredPseudo(@tagName(resolved.pseudo));
    return true;
}

/// Whether any value a layout reads of `id` may differ from what `style`
/// last answered for it (protocol 6.9 LayoutSource.styleChanged; GitHub
/// #637): its style, which of its pseudo-elements have boxes, theirs and
/// their generated text. The style engine records it where a style is
/// resolved, comparing the values the layout reads (`layoutValuesDiffer`;
/// ElementStyle.layout) - the decision Blink's LayoutObject::SetStyle makes
/// with ComputedStyle::VisualInvalidationDiff, Gecko's RestyleManager with
/// ComputedStyle::CalcStyleDifference and WebKit's RenderElement::setStyle
/// with Style::difference, once, when the style is computed. Its style and
/// its pseudo-elements' that were resolved before are brought up to date
/// first (resolving what is stale, as a read would); HTML's state that
/// `style` adds (`elementState`) is compared with what was answered. Every
/// unknown answers yes: no style state, no style, a state the engine made
/// or dropped since.
fn styleChanged(context: ?*anyopaque, id: LayoutNode) callconv(.c) bool {
    const source = sourceOf(context);
    const resolved = source.resolveId(id) orelse return true;
    openPassScope(source);
    const element = resolved.node;
    const held = (style_engine.computedStyle(element, null) catch return true) orelse return true;
    defer held.release();
    const state = element_style.existingOf(element) orelse return true;
    switch (resolved.pseudo) {
        .none => {
            inline for (.{ "before", "after", "marker" }) |pseudo_name| if (state.pseudoCached(pseudo_name) != null) {
                const pseudo = (style_engine.computedStyle(element, pseudo_name) catch return true) orelse return true;
                defer pseudo.release();
            };
            if (state.layout.anyChanged()) return true;
            return elementState(source, element, held.style).bits() != state.layout.state;
        },
        else => |pseudo| {
            const pseudo_name = @tagName(pseudo);
            if (state.pseudoCached(pseudo_name) == null) return true;
            const pseudo_held = (style_engine.computedStyle(element, pseudo_name) catch return true) orelse return true;
            defer pseudo_held.release();
            return state.layout.pseudoChanged(pseudo_name);
        },
    }
}

/// What an element's box takes from HTML's state rather than its style
/// (`elementState`).
const ElementState = struct {
    line_if_empty: bool = false,
    base_select: bool = false,
    picker_open: bool = false,

    fn bits(self: ElementState) element_style.ElementStyle.LayoutRead.State {
        return .{ .line_if_empty = self.line_if_empty, .base_select = self.base_select, .picker_open = self.picker_open };
    }
};

/// What an element's box takes from HTML's state rather than its style: an
/// editing host's line (`lineIfEmpty`); a customizable select (appearance:
/// base-select) lays out its children, its picker's while it matches :open.
fn elementState(source: *Source, element: *runtime.Instance, computed: *const ComputedStyle) ElementState {
    var out: ElementState = .{ .line_if_empty = lineIfEmpty(source, element) };
    const data = element_data.of(element) orelse return out;
    if (std.mem.eql(u8, data.localName(), "select") and (Read{ .style = computed }).keyword(.appearance) == .base_select) {
        out.base_select = true;
        out.picker_open = html_pseudo_classes.matches(element, .open);
    }
    return out;
}

/// Whether `element`'s box keeps a line when it has none: an empty editing
/// host keeps the strut's (Blink's LayoutBlock::HasLineIfEmpty, asked of
/// the root editable element; Gecko and WebKit give an empty editable block
/// a line too, for the caret). HTML 6.8.4: "An editing host is either an
/// HTML element with its contenteditable attribute in the true state or
/// plaintext-only state, or a child HTML element of a Document whose design
/// mode enabled is true" - here, as the engines ask it, the root of an
/// editable region: an element that matches :read-write (HTML's
/// isContentEditable, or a text control's own rule) whose flat-tree parent
/// does not.
///
/// Without the ancestor walk where the answer is no ([ruling relay1-b]): an
/// element with no contenteditable attribute is an editing host only as a
/// child of a Document in design mode; otherwise it is editable only through
/// its parent element (HTML 6.8.1: the attribute missing is the inherit
/// state), so where that parent is also its flat-tree parent the two
/// :read-write answers are one and it is no root. A text control on either
/// side (input and textarea have a :read-write rule of their own), a parent
/// that is a Document or a shadow root, and a slotted element (its flat-tree
/// parent is its slot) take the full test. Debug builds take it anyway where
/// the shortcut answered, and panic if the two differ.
fn lineIfEmpty(source: *Source, element: *runtime.Instance) bool {
    if (cannotBeEditingRoot(element)) {
        if (builtin.mode == .debug and editingRoot(element)) std.debug.panic("layout_source: an element with no contenteditable attribute is the root of an editable region", .{});
        return false;
    }
    source.read_write_tests += 1;
    return editingRoot(element);
}

/// The shortcut's conditions (`lineIfEmpty`).
fn cannotBeEditingRoot(element: *runtime.Instance) bool {
    if (a11y.attribute(element, "contenteditable") != null) return false;
    if (isTextControl(element)) return false;
    const base = bridge.getNodeBase(element) orelse return false;
    const parent = base.parent_node orelse return false;
    if (parent.node_type != NodeBase.ELEMENT_NODE) return false;
    const parent_element = parent.registeredInstance() orelse return false;
    if (a11y.parent(element) != parent_element) return false;
    return !isTextControl(parent_element);
}

fn isTextControl(element: *runtime.Instance) bool {
    const data = element_data.of(element) orelse return false;
    const local = data.localName();
    return std.mem.eql(u8, local, "input") or std.mem.eql(u8, local, "textarea");
}

/// The full test: `element` matches :read-write and its flat-tree parent
/// does not.
fn editingRoot(element: *runtime.Instance) bool {
    if (!html_pseudo_classes.matches(element, .read_write)) return false;
    const parent = a11y.parent(element) orelse return true;
    return !html_pseudo_classes.matches(parent, .read_write);
}

/// An image's decoded size (HTML "check the usability of the image
/// argument": a good image is fully decoded); none otherwise.
fn naturalSize(context: ?*anyopaque, id: LayoutNode) callconv(.c) platform.NaturalSize {
    const resolved = sourceOf(context).resolveId(id) orelse return .{};
    if (resolved.pseudo != .none) return .{};
    const data = element_data.of(resolved.node) orelse return .{};
    if (std.mem.eql(u8, data.localName(), "object")) return .{ .nested_content = embedded_rendering.representsNestedContent(resolved.node) };
    if (!std.mem.eql(u8, data.localName(), "img")) return .{};
    return switch (image_sources.imageUsability(resolved.node)) {
        .good => |source| .{ .has_width = true, .has_height = true, .width = @floatFromInt(source.width), .height = @floatFromInt(source.height) },
        else => .{},
    };
}

/// innerWidth and innerHeight as the document's media queries see them
/// (the style engine's media values: the viewport Crane holds, a host's
/// emulation override included).
fn viewportSize(context: ?*anyopaque, id: LayoutNode) callconv(.c) platform.Size {
    const resolved = sourceOf(context).resolveId(id) orelse return .{};
    const media = style_hooks.mediaValues(resolved.node);
    return .{ .width = media.width, .height = media.height };
}

fn quirksMode(context: ?*anyopaque, id: LayoutNode) callconv(.c) platform.QuirksMode {
    const resolved = sourceOf(context).resolveId(id) orelse return .no_quirks;
    return switch (document_internals.getMode(resolved.node) orelse .no_quirks) {
        .no_quirks => .no_quirks,
        .quirks => .quirks,
        .limited_quirks => .limited_quirks,
    };
}

/// The document's layout input revision (geo-design 3; GitHub #547), in two
/// parts. `tree`: its DOM tree version, which every mutation moves - and
/// while the document is laid out each mutation is reported as it happens
/// (`changed`). `document`: what may change any box and is reported by no
/// node - its style engine's generation and sheets version (a style sheet,
/// a media query, a font), its slot version (an assignment the style
/// invalidation could not narrow), its style tree version (a mutation the
/// style invalidation left to the whole document: StyleEngine.
/// styleTreeVersion, the tree version less the changes it handled), its
/// environment revision, and the viewport. A style change the invalidation
/// narrowed moves neither: each element it reaches is reported (`changed`).
fn revision(context: ?*anyopaque, id: LayoutNode, out: *platform.LayoutRevision) callconv(.c) void {
    out.* = .{};
    const resolved = sourceOf(context).resolveId(id) orelse return;
    const document = resolved.node;
    out.tree = refcount.treeVersion(document) orelse 0;
    var mix: u64 = 0x6c61796f7574;
    if (style_hooks.engineOf(document)) |engine| {
        mix = combine(mix, engine.styleTreeVersionFrom(out.tree));
        mix = combine(mix, engine.generation);
        mix = combine(mix, engine.sheets_version);
        mix = combine(mix, engine.slotVersion());
    } else {
        // No style engine: no change is narrowed.
        mix = combine(mix, out.tree);
    }
    const source = sourceOf(context);
    const environment = if (source.browser) |browser| platform.cssEnvironmentRevision(browser, tabOf(document)) else style_hooks.environmentRevision(document);
    mix = combine(mix, environment);
    // The viewport: innerWidth and innerHeight, what the media values'
    // width and height are (viewportSize) - read alone, not through the
    // whole media environment (preferences, the screen, the host's
    // overrides), which no box reads and every read would pay for.
    const width, const height = innerSize(document);
    mix = combine(mix, @as(u32, @bitCast(width)));
    mix = combine(mix, @as(u32, @bitCast(height)));
    out.document = mix;
}

/// The tab `document`'s realm is of (0: none), as html.platform_state.tabOf.
fn tabOf(document: *runtime.Instance) platform.TabId {
    const tab = runtime.TabScope.ofRealm(document.ctx) orelse return 0;
    return tab.id;
}

/// The viewport of `document`'s Window, in CSS px; 0 x 0 with none.
fn innerSize(document: *runtime.Instance) struct { i32, i32 } {
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return .{ 0, 0 };
    return .{ interfaces.Window.get_innerWidth(window) catch 0, interfaces.Window.get_innerHeight(window) catch 0 };
}

/// One more number into a revision: a multiply-xorshift step, so a move of
/// any one number moves the result.
fn combine(hash: u64, value: u64) u64 {
    var h = (hash ^ value) *% 0x9E3779B97F4A7C15;
    h ^= h >> 29;
    return h;
}

/// The flat-tree parent of `id` (DOM 4.2.2.3, CSS Scoping 3), as `children`
/// lists the children: a slotted node's slot, a shadow root's top nodes'
/// host, a pseudo-element box's element, the root element's document; none
/// for a light child of a shadow host that no slot takes, for a slot's
/// fallback while it has assigned nodes, and for a detached tree's root.
fn parentOf(context: ?*anyopaque, id: LayoutNode) callconv(.c) LayoutNode {
    const resolved = sourceOf(context).resolveId(id) orelse return .none;
    if (resolved.pseudo != .none) return idOf(resolved.node, .none);
    const base = bridge.getNodeBase(resolved.node) orelse return .none;
    // A shadow root stands for its host's flat-tree children: what changes
    // its children changes the host's.
    if (base.node_type == NodeBase.DOCUMENT_FRAGMENT_NODE) {
        if (resolved.node.stateAs(interfaces.ShadowRoot.State) == null) return .none;
        const host = interfaces.ShadowRoot.get_host(resolved.node) catch return .none;
        return idOf(host, .none);
    }
    if (slots.slottable(base)) |slottable| if (slottable.state.assignedSlot()) |slot| return nodeId(a11y.instance(slot));
    const up = base.parent_node orelse return .none;
    switch (up.node_type) {
        NodeBase.DOCUMENT_NODE => return nodeId(a11y.instance(up)),
        NodeBase.ELEMENT_NODE => {
            if (up.is_shadow_host) return .none;
            if (slotted(up) != null) return .none;
            return nodeId(a11y.instance(up));
        },
        NodeBase.DOCUMENT_FRAGMENT_NODE => {
            const root = a11y.instance(up) orelse return .none;
            if (root.stateAs(interfaces.ShadowRoot.State) == null) return .none;
            const host = interfaces.ShadowRoot.get_host(root) catch return .none;
            return idOf(host, .none);
        },
        else => return .none,
    }
}

// ---------------------------------------------------------------------------
// Computed values to LayoutStyle
// ---------------------------------------------------------------------------

/// The longhands a layout reads (GitHub #637): what `fill` turns into a
/// LayoutStyle, what `elementState` reads beside it and what `text` reads
/// of a pseudo-element - ONE table. They read a computed style only through
/// `Read`, which rejects at compile time a longhand this table lacks, so the
/// comparison a resolution makes for the layout (`layoutValuesDiffer`, the
/// answer of `styleChanged`) covers every value a layout reads by
/// construction; a test holds that it compares each one.
pub const layout_longhands = [_]Longhand{
    .display,                  .position,            .float,              .clear,
    .box_sizing,               .width,               .height,             .min_width,
    .min_height,               .max_width,           .max_height,         .margin_top,
    .margin_right,             .margin_bottom,       .margin_left,        .padding_top,
    .padding_right,            .padding_bottom,      .padding_left,       .top,
    .right,                    .bottom,              .left,               .border_top_width,
    .border_right_width,       .border_bottom_width, .border_left_width,  .border_top_style,
    .border_right_style,       .border_bottom_style, .border_left_style,  .overflow_x,
    .overflow_y,               .visibility,          .pointer_events,     .z_index,
    .opacity,                  .font_size,           .line_height,        .font_family,
    .font_weight,              .font_style,          .letter_spacing,     .word_spacing,
    .text_indent,              .text_align,          .text_transform,     .white_space_collapse,
    .text_wrap_mode,           .word_break,          .overflow_wrap,      .direction,
    .writing_mode,             .baseline_shift,      .alignment_baseline, .list_style_position,
    .aspect_ratio,             .content_visibility,  .contain,            .contain_intrinsic_width,
    .contain_intrinsic_height, .margin_trim,         .appearance,         .content,
};

const Longhand = css.properties.Longhand;

fn readsLonghand(comptime l: Longhand) bool {
    inline for (layout_longhands) |known| if (known == l) return true;
    return false;
}

fn checkRead(comptime l: Longhand) void {
    if (!readsLonghand(l)) @compileError("dom.layout_source reads " ++ @tagName(l) ++ ", which layout_longhands lacks: add it there (GitHub #637), or a change of it never reaches the layout");
}

/// A computed style as a layout reads it: only `layout_longhands`.
const Read = struct {
    style: *const ComputedStyle,

    fn get(self: Read, comptime l: Longhand) Value {
        comptime checkRead(l);
        return self.style.get(l);
    }

    fn keyword(self: Read, comptime l: Longhand) css.style_values.Keyword {
        comptime checkRead(l);
        return self.style.keyword(l);
    }

    fn display(self: Read) css.style_values.Display {
        comptime checkRead(.display);
        return self.style.display();
    }

    fn textTransform(self: Read) css.style_values.TextTransform {
        comptime checkRead(.text_transform);
        return self.style.textTransform();
    }

    /// Backgrounds 3 3.3: a none or hidden side has a used width of 0 - its
    /// style read too.
    fn undrawnBorderWidth(self: Read, comptime l: Longhand) bool {
        comptime checkRead(l);
        comptime checkRead(switch (l) {
            .border_top_width => .border_top_style,
            .border_right_width => .border_right_style,
            .border_bottom_width => .border_bottom_style,
            .border_left_width => .border_left_style,
            else => @compileError("no side: " ++ @tagName(l)),
        });
        return self.style.undrawnBorderWidth(l);
    }
};

/// `layout_longhands`' places in a computed style's value groups
/// (css.computed_style.groups): for each group, the indexes the layout
/// reads.
const LayoutGroup = struct { group: u8, indexes: []const u8 };

const layout_groups: []const LayoutGroup = blk: {
    @setEvalBranchQuota(100_000);
    const groups = css.computed_style.groups;
    var out: []const LayoutGroup = &.{};
    for (0..groups.count) |g| {
        var indexes: []const u8 = &.{};
        for (layout_longhands) |l| {
            const loc = groups.location[@backingInt(l)];
            if (loc.group == g) indexes = indexes ++ [_]u8{loc.index};
        }
        if (indexes.len > 0) out = out ++ [_]LayoutGroup{.{ .group = g, .indexes = indexes }};
    }
    break :blk out;
};

/// Whether a value a layout reads differs between two computed styles of
/// one element (GitHub #637): the style engine's question at each
/// resolution of a laid-out document's element, whose answer the layout
/// asks first (`styleChanged`). A group the two share is skipped whole -
/// Blink's DataRef groups and Gecko's style structs compare by pointer the
/// same way - and the rest compare the layout's values one by one.
pub fn layoutValuesDiffer(old: *const ComputedStyle, new: *const ComputedStyle) bool {
    if (old == new) return false;
    inline for (layout_groups) |g| {
        const a = old.slots[g.group];
        const b = new.slots[g.group];
        if (a != b) inline for (g.indexes) |i| {
            if (!css.computed_style.identical(a[i], b[i]) and !a[i].eql(b[i])) return true;
        };
    }
    return false;
}

/// `computed`'s values as a layout reads them (platform.LayoutStyle): CSS's
/// computed values typed, nothing resolved against a box.
pub fn fill(style_values: *const ComputedStyle, out: *LayoutStyle) void {
    const computed: Read = .{ .style = style_values };
    const display = computed.display();
    out.display = .{
        .box = switch (display.box) {
            .normal => .normal,
            .none => .none,
            .contents => .contents,
            .internal => .internal,
        },
        .outer = switch (display.outer) {
            .block => .block,
            .inline_ => .inline_,
            .run_in => .run_in,
        },
        .inner = switch (display.inner) {
            .flow => .flow,
            .flow_root => .flow_root,
            .table => .table,
            .flex => .flex,
            .grid => .grid,
            .ruby => .ruby,
            .math => .math,
        },
        .list_item = display.list_item,
        .internal = @fromBackingInt(@as(u8, @backingInt(display.internal))),
    };
    out.position = switch (computed.keyword(.position)) {
        .relative => .relative,
        .absolute => .absolute,
        .fixed => .fixed,
        .sticky => .sticky,
        else => .static,
    };
    out.float = switch (computed.keyword(.float)) {
        .left, .inline_start => .left,
        .right, .inline_end => .right,
        else => .none,
    };
    out.clear = switch (computed.keyword(.clear)) {
        .left, .inline_start => .left,
        .right, .inline_end => .right,
        .both => .both,
        else => .none,
    };
    out.box_sizing = if (computed.keyword(.box_sizing) == .border_box) .border_box else .content_box;
    out.width = size(computed.get(.width));
    out.height = size(computed.get(.height));
    out.min_width = size(computed.get(.min_width));
    out.min_height = size(computed.get(.min_height));
    out.max_width = size(computed.get(.max_width));
    out.max_height = size(computed.get(.max_height));
    // `auto` min sizes are 0 for a block (CSS Sizing 3 4.5; a flex or grid
    // item's automatic minimum is phase 3's).
    if (out.min_width.kind == .auto) out.min_width = LayoutLength.fixed(0);
    if (out.min_height.kind == .auto) out.min_height = LayoutLength.fixed(0);
    const sides = [4]struct { Longhand, Longhand, Longhand, Longhand }{
        .{ .margin_top, .padding_top, .top, .border_top_width },
        .{ .margin_right, .padding_right, .right, .border_right_width },
        .{ .margin_bottom, .padding_bottom, .bottom, .border_bottom_width },
        .{ .margin_left, .padding_left, .left, .border_left_width },
    };
    inline for (sides, 0..) |side, i| {
        out.margin[i] = size(computed.get(side[0]));
        out.padding[i] = size(computed.get(side[1]));
        out.inset[i] = size(computed.get(side[2]));
        // Backgrounds 3 3.3: a none or hidden side has a used width of 0.
        out.border[i] = if (computed.undrawnBorderWidth(side[3])) 0 else px(computed.get(side[3]));
    }
    out.overflow_x = overflow(computed.keyword(.overflow_x));
    out.overflow_y = overflow(computed.keyword(.overflow_y));
    out.visibility = switch (computed.keyword(.visibility)) {
        .hidden => .hidden,
        .collapse => .collapse,
        else => .visible,
    };
    out.pointer_events_none = computed.keyword(.pointer_events) == .none;
    const z = computed.get(.z_index);
    out.z_index_auto = z != .integer;
    out.z_index = if (z == .integer) z.integer else 0;
    const opacity = computed.get(.opacity);
    out.opacity = if (opacity == .number) @floatCast(opacity.number) else 1;
    out.font_size = px(computed.get(.font_size));
    const line_height = computed.get(.line_height);
    out.line_height = switch (line_height) {
        .number => |n| .{ .kind = .number, .value = n },
        .length => |l| .{ .kind = .length, .value = l.value },
        else => .{},
    };
    fontFamilies(computed.get(.font_family), out);
    const weight = computed.get(.font_weight);
    out.font_weight = if (weight == .number) @floatCast(weight.number) else 400;
    out.font_italic = switch (computed.keyword(.font_style)) {
        .italic, .oblique => true,
        else => computed.get(.font_style) == .font_oblique,
    };
    out.letter_spacing = px(computed.get(.letter_spacing));
    out.word_spacing = px(computed.get(.word_spacing));
    const indent = computed.get(.text_indent);
    out.text_indent = if (indent == .indent) size(indent.indent.offset) else size(indent);
    out.text_align = switch (computed.keyword(.text_align)) {
        .end => .end,
        .left, ._webkit_left => .left,
        .right, ._webkit_right => .right,
        .center, ._webkit_center, ._internal_th_center => .center,
        .justify => .justify,
        .match_parent => .match_parent,
        else => .start,
    };
    const transform = computed.textTransform();
    out.text_transform = switch (transform.case) {
        .uppercase => .uppercase,
        .lowercase => .lowercase,
        .capitalize => .capitalize,
        else => .none,
    };
    out.white_space_collapse = switch (computed.keyword(.white_space_collapse)) {
        .preserve => .preserve,
        .preserve_breaks => .preserve_breaks,
        .preserve_spaces => .preserve_spaces,
        .break_spaces => .break_spaces,
        .discard => .discard,
        else => .collapse,
    };
    out.text_wrap_mode = if (computed.keyword(.text_wrap_mode) == .nowrap) .nowrap else .wrap;
    out.word_break = switch (computed.keyword(.word_break)) {
        .break_all => .break_all,
        .keep_all => .keep_all,
        .break_word => .break_word,
        else => .normal,
    };
    out.overflow_wrap = switch (computed.keyword(.overflow_wrap)) {
        .break_word => .break_word,
        .anywhere => .anywhere,
        else => .normal,
    };
    out.direction = if (computed.keyword(.direction) == .rtl) .rtl else .ltr;
    out.writing_mode = switch (computed.keyword(.writing_mode)) {
        .vertical_rl => .vertical_rl,
        .vertical_lr => .vertical_lr,
        .sideways_rl => .sideways_rl,
        .sideways_lr => .sideways_lr,
        else => .horizontal_tb,
    };
    // vertical-align is a shorthand (CSS Inline 3 4.2): alignment-baseline
    // names the baseline, baseline-shift raises or lowers it (sub, super,
    // top, center, bottom, or a length).
    const shift = computed.get(.baseline_shift);
    out.vertical_align = switch (shift) {
        .keyword => |k| .{ .kind = switch (k) {
            .sub => .sub,
            .super => .super,
            .top => .top,
            .bottom => .bottom,
            .center => .middle,
            else => .baseline,
        } },
        else => blk: {
            const length = size(shift);
            if (length.kind == .length and (length.px != 0 or length.percent != 0)) break :blk .{ .kind = .length, .length = length };
            break :blk .{ .kind = switch (computed.keyword(.alignment_baseline)) {
                .text_top => .text_top,
                .text_bottom => .text_bottom,
                .middle, .central => .middle,
                else => .baseline,
            } };
        },
    };
    out.list_style_position = if (computed.keyword(.list_style_position) == .inside) .inside else .outside;
    aspectRatio(computed.get(.aspect_ratio), out);
    out.content_visibility_hidden = computed.keyword(.content_visibility) == .hidden;
    // Size containment: contain's size or inline-size, and
    // content-visibility: hidden, which turns size containment on (CSS
    // Contain 2 3.2, 3.3, 4).
    out.size_containment = switch (computed.get(.contain).containment.size) {
        .size => .size,
        .inline_size => .inline_size,
        .none => .none,
    };
    if (out.content_visibility_hidden) out.size_containment = .size;
    out.contain_intrinsic_width = containIntrinsic(computed.get(.contain_intrinsic_width));
    out.contain_intrinsic_height = containIntrinsic(computed.get(.contain_intrinsic_height));
    // margin-trim computes to none, block (both sides), block-start or
    // block-end (CSS Box 4 3.3).
    switch (computed.keyword(.margin_trim)) {
        .block => {
            out.margin_trim_block_start = true;
            out.margin_trim_block_end = true;
        },
        .block_start => out.margin_trim_block_start = true,
        .block_end => out.margin_trim_block_end = true,
        else => {},
    }
}

fn overflow(keyword: css.style_values.Keyword) LayoutStyle.Overflow {
    return switch (keyword) {
        .hidden => .hidden,
        .clip => .clip,
        .scroll => .scroll,
        .auto => .auto,
        else => .visible,
    };
}

/// A computed length's px (0 for anything else).
fn px(value: Value) f64 {
    return switch (value) {
        .length => |l| if (l.unit == .px) l.value else 0,
        .number => |n| n,
        else => 0,
    };
}

/// A computed size, margin, padding, inset or other <length-percentage>
/// (CSS Values 4 10.10: a computed calc() is a sum of a length and a
/// percentage, which LayoutLength carries; one that is not - min(), max()
/// and clamp() of a percentage - is taken as its first argument's
/// (APPROXIMATION)).
/// A computed `contain-intrinsic-width` or `-height` (CSS Sizing 4 5.1):
/// none, a length, or `auto` and a length (or none): the length in px, -1
/// for none.
fn containIntrinsic(value: Value) f64 {
    const length = switch (value) {
        .text_values => |list| if (list.items.len == 2) list.items[1] else return -1,
        else => value,
    };
    return switch (length) {
        .length => |l| if (l.unit == .px) l.value else -1,
        .number => |n| n,
        else => -1,
    };
}

fn size(value: Value) LayoutLength {
    return switch (value) {
        .length => |l| switch (l.unit) {
            .px => LayoutLength.fixed(l.value),
            .percent => LayoutLength.percentage(l.value),
            else => .{},
        },
        .number => |n| LayoutLength.fixed(n),
        .keyword => |k| switch (k) {
            .none => .{ .kind = .none },
            .min_content => .{ .kind = .min_content },
            .max_content => .{ .kind = .max_content },
            .fit_content => .{ .kind = .fit_content },
            .stretch => .{ .kind = .stretch },
            else => .{},
        },
        .calculation => |expression| calc(expression.root),
        else => .{},
    };
}

fn calc(root: *const css.math_values.Node) LayoutLength {
    var out: LayoutLength = .{ .kind = .length };
    if (!linear(root, 1, &out)) {
        out = .{ .kind = .length };
        var first = root;
        while (first.children.len > 0 and (first.tag == .min or first.tag == .max or first.tag == .clamp)) first = first.children[if (first.tag == .clamp) 1 else 0];
        if (!linear(first, 1, &out)) return .{};
    }
    return out;
}

/// Accumulate `node` times `scale` into `out` when it is linear in px and
/// percentages.
fn linear(node: *const css.math_values.Node, scale: f64, out: *LayoutLength) bool {
    switch (node.tag) {
        .numeric => switch (node.numeric.unit) {
            .px => out.px += scale * node.numeric.value,
            .percent => {
                out.percent += scale * node.numeric.value;
                out.has_percent = true;
            },
            .number => return node.numeric.value == 0,
            else => return false,
        },
        .sum => for (node.children) |child| {
            if (!linear(child, scale, out)) return false;
        },
        .negate => return node.children.len == 1 and linear(node.children[0], -scale, out),
        .product => {
            var factor: f64 = scale;
            var term: ?*const css.math_values.Node = null;
            for (node.children) |child| {
                if (child.tag == .numeric and child.numeric.unit == .number) {
                    factor *= child.numeric.value;
                } else if (term == null) {
                    term = child;
                } else return false;
            }
            return if (term) |t| linear(t, factor, out) else false;
        },
        else => return false,
    }
    return true;
}

/// The family list's named families before its first generic one, and that
/// generic (LayoutStyle.font_family, font_generic).
fn fontFamilies(value: Value, out: *LayoutStyle) void {
    out.font_family_len = 0;
    out.font_generic = .none;
    if (value != .font_family) return;
    var len: usize = 0;
    for (value.font_family.items) |item| switch (item) {
        .generic => |g| {
            out.font_generic = switch (g) {
                .serif => .serif,
                .sans_serif => .sans_serif,
                .cursive => .cursive,
                .fantasy => .fantasy,
                .monospace => .monospace,
                .system_ui => .system_ui,
                .math => .math,
                .ui_serif => .ui_serif,
                .ui_sans_serif => .ui_sans_serif,
                .ui_monospace => .ui_monospace,
                .ui_rounded => .ui_rounded,
            };
            break;
        },
        .named => |n| {
            if (len > 0 and len < out.font_family.len) {
                out.font_family[len] = ',';
                len += 1;
            }
            for (n.name) |c| {
                if (len >= out.font_family.len) break;
                out.font_family[len] = std.ascii.toLower(c);
                len += 1;
            }
        },
    };
    out.font_family_len = @intCast(len);
}

/// CSS Sizing 4 aspect-ratio: `auto`, a ratio, or both.
fn aspectRatio(value: Value, out: *LayoutStyle) void {
    out.aspect_ratio_auto = true;
    out.aspect_ratio = 0;
    if (value != .text_values) return;
    var numbers: [2]f64 = .{ 0, 0 };
    var count: usize = 0;
    var auto = false;
    for (value.text_values.items) |item| switch (item) {
        .keyword => |k| if (k == .auto) {
            auto = true;
        },
        .number => |n| if (count < 2) {
            numbers[count] = n;
            count += 1;
        },
        else => {},
    };
    out.aspect_ratio_auto = auto;
    if (count == 2 and numbers[1] > 0) out.aspect_ratio = numbers[0] / numbers[1];
    if (count == 1) out.aspect_ratio = numbers[0];
}

/// A value unlike `v`: what the comparison must tell apart (it compares
/// values, never parses them).
fn otherValue(v: Value) Value {
    if (v == .keyword and v.keyword == .auto) return .{ .keyword = .none };
    return .{ .keyword = .auto };
}

test "every longhand the layout reads is compared at a resolution: a change of any one is a difference, a colour's none ([ruling relay1-a] 1)" {
    const base = try ComputedStyle.initial(std.testing.allocator);
    defer base.release();
    try std.testing.expect(!layoutValuesDiffer(base, base));
    inline for (layout_longhands) |l| {
        const other = try base.clone(std.testing.allocator);
        defer other.release();
        try other.set(l, otherValue(base.get(l)));
        if (!layoutValuesDiffer(base, other)) {
            std.debug.print("layoutValuesDiffer misses {t}\n", .{l});
            return error.TestUnexpectedResult;
        }
    }
    inline for (.{ .color, .background_color, .border_top_color, .outline_color, .text_decoration_line }) |l| {
        const other = try base.clone(std.testing.allocator);
        defer other.release();
        try other.set(l, otherValue(base.get(l)));
        try std.testing.expect(!layoutValuesDiffer(base, other));
    }
}
