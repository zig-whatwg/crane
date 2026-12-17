//! Implementation for HTMLObjectElement interface (HTML 4.8.7).
//!
//! An object element fetches its data URL and represents what came back: an
//! image, a child navigable for a document, or its fallback content -
//! "(re)determine what the object element represents", run as a task
//! whenever the parser pops the element, it is inserted or removed, or its
//! data or type attribute changes. The processing is shared with the embed
//! element (src/html/embedded_content.zig); this impl holds the element's
//! record and hears the DOM's steps for it. The reflected attributes (data,
//! type, name, width, height) are the generated interface's.
//!
//! Spec: https://html.spec.whatwg.org/multipage/iframe-embed-object.html#the-object-element

const std = @import("std");
const runtime = @import("runtime");
const forms = @import("html").forms;
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const dom = @import("dom");
const embedded_content = @import("html").embedded_content;
const HTMLObjectElement = interfaces.HTMLObjectElement;

pub const State = HTMLObjectElement.State;

pub const ImplError = error{
    NotImplemented,
};

/// The element's processing record (src/html/embedded_content.zig), made
/// with the element and handed back when it goes, and its custom validity.
/// Kept by value in this interface's own State (runtime.OwnState): an object
/// no deinit reaches - an orphan, removed from its tree while script held no
/// wrapper of it - is reached by its Browser's final sweep, which frees its
/// custom validity message and the ValidityState a native read made, and
/// ends its record (`deinit`). It was a block of
/// a registry (orphan_states.Swept), whose sweep left the record behind
/// (GH #411).
pub const InternalState = struct {
    /// The allocator the custom validity message came from: the context's.
    allocator: std.mem.Allocator,
    content: *embedded_content.Content,
    validation: forms.Validation = .{},

    pub const embedded_in_state = true;

    /// What the state owns, with no element, document or realm: the custom
    /// validity message, the ValidityState a native read made (one script
    /// read is its wrapper's) and the record, ended by the final sweep
    /// (`sweepRemaining`). The validity child was left to the element's own
    /// `deinit`, which an orphan never runs (GH #414).
    pub fn deinit(self: *InternalState) void {
        self.validation.deinit(self.allocator);
        embedded_content.orphaned(self.content);
    }
};

const Own = runtime.OwnState(State, InternalState);

/// `instance`'s state, or null when it is no HTMLObjectElement - the DOM's
/// steps reach this with any element named "object".
/// dom.embedded_rendering: whether the object represents its nested
/// content - its fallback (html.embedded_content's `represents`), not an
/// image or its content navigable.
fn representsNestedContent(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.content.represents == .fallback;
}

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return Own.get(instance);
}

/// `dom.teardown_sweeps`: the state of every object element of `scope` no
/// deinit reached.
fn sweepRemaining(scope: *runtime.BrowserScope) void {
    Own.deinitAllAndClear(scope);
}

fn validationState(instance: *runtime.Instance) !*forms.Validation {
    return &(getInternal(instance) orelse return error.InvalidStateError).validation;
}

fn isValidationControl(instance: *runtime.Instance) bool {
    return instance.stateAs(State) != null;
}

fn constraintFlags(instance: *runtime.Instance) forms.ValidityFlags {
    const internal = getInternal(instance) orelse return .{};
    return .{ .customError = !internal.validation.custom_error.isEmpty() };
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    dom.form_controls.install(.{ .is = &isValidationControl, .validity_flags = &constraintFlags });
    // Its layout box: replaced, or (fallback) an ordinary element (HTML
    // 15.4.1; dom.embedded_rendering).
    dom.embedded_rendering.install(.{ .represents_nested_content = &representsNestedContent });
    embedded_content.installDocumentAbort();
    // "The element is popped off the stack of open elements of an HTML
    // parser": its children - the fallback content - are parsed.
    dom.finish_parsing_children.install("object", .{ .created = &createdByParser, .finished = &finishedParsingChildren });
    // "Inserted into a document or removed from a document".
    dom.mutation.registerPostConnectionStepsCallback(&postConnectionSteps) catch {};
    dom.mutation.registerRemovingStepsCallback(&removingSteps) catch {};
    // "Its data attribute is set, changed, or removed", and its type.
    dom.attribute_change_steps.install("object", &attributeChangeSteps);
    // The states no deinit reached, at their Browser's end.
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
        if (!node_base.hasOwnedNodeName()) try node_base.setStaticNodeName("OBJECT");
    }
    // In the element's own State: an element torn down with its tree may
    // never run its own deinit, and the final sweep ends its record then.
    const internal = try Own.create(instance);
    errdefer Own.remove(instance);
    internal.* = .{ .allocator = ctx.allocator, .content = try embedded_content.create(allocator, instance, .object) };
    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    // A second deinit finds nothing to free: `remove` clears the bit.
    if (Own.get(instance)) |internal| {
        if (internal.validation.validity_traced) @import("engine").forgetTracedChild(instance, .{ .name = "validity" });
        internal.validation.deinit(instance.ctx.allocator);
        embedded_content.elementGone(internal.content);
    }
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

fn createdByParser(element: *runtime.Instance) void {
    const internal = getInternal(element) orelse return;
    embedded_content.createdByParser(internal.content);
}

fn finishedParsingChildren(element: *runtime.Instance) void {
    const internal = getInternal(element) orelse return;
    embedded_content.finishedParsingChildren(internal.content);
}

/// The instance of `node` when it is an object element.
fn objectOf(node: *dom.NodeBase) ?*InternalState {
    if (node.node_type != 1 or !std.ascii.eqlIgnoreCase(node.nodeName(), "object")) return null;
    const ptr = dom.instance_bridge.getInstance(node) orelse return null;
    return getInternal(@ptrCast(@alignCast(ptr)));
}

fn postConnectionSteps(node: *dom.NodeBase) void {
    const internal = objectOf(node) orelse return;
    if (!(interfaces.Node.get_isConnected(internal.content.element) catch false)) return;
    embedded_content.inserted(internal.content);
}

fn removingSteps(node: *dom.NodeBase, old_parent: ?*dom.NodeBase) void {
    _ = old_parent;
    const internal = objectOf(node) orelse return;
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

/// Getter for form
pub fn get_form(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    return @import("html").form_associated.formOwner(instance);
}

/// The contentDocument getter steps: "return this's content document".
pub fn get_contentDocument(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    return embedded_content.contentDocument(internal.content);
}

/// The contentWindow getter steps: "return this's content window".
pub fn get_contentWindow(instance: *runtime.Instance) anyerror!?typedefs.WindowProxy {
    const internal = getInternal(instance) orelse return null;
    return embedded_content.contentWindow(internal.content);
}

/// Getter for willValidate
pub fn get_willValidate(instance: *runtime.Instance) anyerror!bool {
    _ = instance;
    // HTML 4.10.18 and 4.10.21.1: this is not a submittable element.
    return false;
}

/// Getter for validity
pub fn get_validity(instance: *runtime.Instance) anyerror!*runtime.Instance {
    // HTML 4.10.21.3: the same live ValidityState on every access.
    const internal = try validationState(instance);
    if (forms.liveChild(internal.validity, internal.validity_generation)) |validity| return validity;
    const validity = try interfaces.ValidityState.init(instance.ctx.allocator, instance.ctx);
    errdefer runtime.Instance.deinit(validity);
    try @import("dom").custom_elements.setValidityControl(validity, instance);
    if (instance.ctx.hasEngine()) {
        try @import("engine").traceChildChecked(instance, validity, .{ .name = "validity" });
        internal.validity_traced = true;
    }
    internal.validity = validity;
    internal.validity_generation = runtime.SlabAllocator.generationOf(validity);
    return validity;
}

/// Getter for validationMessage
pub fn get_validationMessage(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return forms.validationMessage(instance.ctx.allocator, try get_willValidate(instance), constraintFlags(instance), (try validationState(instance)).custom_error);
}

/// Operation: setCustomValidity
pub fn call_setCustomValidity(instance: *runtime.Instance, @"error": runtime.DOMString) anyerror!void {
    // HTML setCustomValidity steps 1–2: normalize newlines, then replace.
    try (try validationState(instance)).setCustomError(instance.ctx.allocator, @"error".asSlice());
    @import("dom").style.dynamicStateChanged(instance);
}

/// Operation: checkValidity
pub fn call_checkValidity(instance: *runtime.Instance) anyerror!bool {
    return forms.checkValidity(instance, try get_willValidate(instance), constraintFlags(instance));
}

/// Operation: getSVGDocument - this's content document, if it was made for
/// an image/svg+xml resource; otherwise null.
pub fn call_getSVGDocument(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;
    return embedded_content.svgDocument(internal.content);
}

/// Operation: reportValidity
pub fn call_reportValidity(instance: *runtime.Instance) anyerror!bool {
    // HTML reportValidity steps 1–2; a headless host has no validation UI.
    return forms.checkValidity(instance, try get_willValidate(instance), constraintFlags(instance));
}
