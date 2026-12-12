//! Implementation for HTMLEmbedElement interface (HTML 4.8.6).
//!
//! An embed element fetches its src URL - "the embed element setup steps",
//! queued whenever it becomes potentially active or its src or type
//! attribute changes while it is - and shows a document or an image in a
//! child navigable, or nothing (Crane has no plugins: "display no plugin").
//! The processing is shared with the object element
//! (src/html/embedded_content.zig); this impl holds the element's record and
//! hears the DOM's steps for it. The reflected attributes (src, type, width,
//! height) are the generated interface's.
//!
//! Spec: https://html.spec.whatwg.org/multipage/iframe-embed-object.html#the-embed-element

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const embedded_content = @import("html").embedded_content;
const HTMLEmbedElement = interfaces.HTMLEmbedElement;

pub const State = HTMLEmbedElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// The element's processing record (src/html/embedded_content.zig), made
/// with the element and handed back when it goes. Kept by value in this
/// interface's own State (runtime.OwnState): an element torn down with its
/// tree may never run its own deinit, and its Browser's final sweep ends the
/// record then (`deinit`). A block of the arena, and the record, once
/// stayed behind for such an orphan (GH #411).
pub const InternalState = struct {
    content: *embedded_content.Content,

    pub const embedded_in_state = true;

    /// What the state owns, with no element, document or realm: its record,
    /// ended by the final sweep (`sweepRemaining`).
    pub fn deinit(self: *InternalState) void {
        embedded_content.orphaned(self.content);
    }
};

const Own = runtime.OwnState(State, InternalState);

/// `instance`'s state, or null when it is no HTMLEmbedElement - the DOM's
/// steps reach this with any element named "embed".
fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return Own.get(instance);
}

/// `dom.teardown_sweeps`: the record of every embed element of `scope` no
/// deinit reached.
fn sweepRemaining(scope: *runtime.BrowserScope) void {
    Own.deinitAllAndClear(scope);
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    // Becoming potentially active - inserted into a document - and leaving
    // it.
    dom.mutation.registerPostConnectionStepsCallback(&postConnectionSteps) catch {};
    dom.mutation.registerRemovingStepsCallback(&removingSteps) catch {};
    // "Has its src attribute set, changed, or removed or its type attribute
    // set, changed, or removed".
    dom.attribute_change_steps.install("embed", &attributeChangeSteps);
    dom.teardown_sweeps.install(.element_types, &sweepRemaining);
}

/// Initialize instance (creates the instance)
/// Chains to parent class: HTMLElement -> Element -> Node -> EventTarget
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    const instance = try interfaces.HTMLElement.initWithState(allocator, StateType, vtable, ctx);
    errdefer interfaces.HTMLElement.deinit(instance);
    // The DOM's insertion, removing and post-connection steps hand their
    // callbacks a NodeBase, found to be this type's by its node name - which
    // an element's naming leaves empty. Named here, as the iframe and script
    // elements are.
    if (dom.instance_bridge.getNodeBase(instance)) |node_base| {
        if (!node_base.hasOwnedNodeName()) try node_base.setStaticNodeName("EMBED");
    }
    // In the element's own State: an element torn down with its tree may
    // never run its own deinit, and the final sweep ends its record then.
    const internal = try Own.create(instance);
    errdefer Own.remove(instance);
    internal.* = .{
        .content = try embedded_content.create(allocator, instance, .embed),
    };
    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    // A second deinit finds nothing to free: `remove` clears the bit.
    if (Own.get(instance)) |internal| embedded_content.elementGone(internal.content);
    Own.remove(instance);
    interfaces.HTMLElement.deinit(instance);
}

/// Constructor implementation
/// This is called when the interface is constructed from JavaScript
pub fn call_constructor(instance: *runtime.Instance) !void {
    _ = instance;
}

// ============================================================================
// The DOM's steps for the element
// ============================================================================

/// The instance of `node` when it is an embed element.
fn embedOf(node: *dom.NodeBase) ?*InternalState {
    if (node.node_type != 1 or !std.ascii.eqlIgnoreCase(node.nodeName(), "embed")) return null;
    const ptr = dom.instance_bridge.getInstance(node) orelse return null;
    return getInternal(@ptrCast(@alignCast(ptr)));
}

fn postConnectionSteps(node: *dom.NodeBase) void {
    const internal = embedOf(node) orelse return;
    if (!(interfaces.Node.get_isConnected(internal.content.element) catch false)) return;
    embedded_content.inserted(internal.content);
}

fn removingSteps(node: *dom.NodeBase, old_parent: ?*dom.NodeBase) void {
    _ = old_parent;
    const internal = embedOf(node) orelse return;
    embedded_content.removed(internal.content);
}

fn attributeChangeSteps(
    element: *runtime.Instance,
    local_name: []const u8,
    old_value: ?[]const u8,
    value: ?[]const u8,
    namespace: ?[]const u8,
) void {
    _ = old_value;
    _ = value;
    if (namespace != null) return;
    const internal = getInternal(element) orelse return;
    embedded_content.attributeChanged(internal.content, local_name);
}

// ============================================================================
// IDL members
// ============================================================================

/// Operation: getSVGDocument - this's content document, if it was made for
/// an image/svg+xml resource; otherwise null.
pub fn call_getSVGDocument(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    return embedded_content.svgDocument(internal.content);
}
