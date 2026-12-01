//! Implementation for Attr interface
//!
//! Spec: https://dom.spec.whatwg.org/#interface-attr
//! WHATWG DOM Standard §4.9
//!
//! Attr nodes represent attributes on elements.
//! Attributes have a namespace, namespace prefix, local name, value, and element.
//!
//! Migrated from: webidl/src/dom/Attr.zig

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const Attr = interfaces.Attr;

// Import DOM algorithms
const dom = @import("dom");
const InternalStateAccessor = @import("webidl").utils.InternalStateAccessor;

pub const State = Attr.State;

pub const ImplError = error{
    NotImplemented,
    InvalidStateError,
    OutOfMemory,
};

/// Internal state for Attr implementation
pub const InternalState = struct {
    allocator: std.mem.Allocator,

    /// The attribute's namespace (null or a non-empty string)
    namespace_uri: ?[]const u8,

    /// The attribute's namespace prefix (null or a non-empty string)
    prefix: ?[]const u8,

    /// The attribute's local name (a non-empty string)
    local_name: []const u8,

    /// The attribute's value (a string)
    value: []u8,

    /// The element this attribute belongs to (null or an element). While it
    /// is set, the attribute's value lives in that element's attribute list
    /// and `value` above is unused; the slab generation tells a live element
    /// from a freed slot in a teardown sweep.
    owner_element: ?*runtime.Instance,
    owner_generation: u64 = 0,
    /// Whether `element_slot`'s edge holds `owner_element`.
    element_traced: bool = false,

    pub fn init(allocator: std.mem.Allocator) InternalState {
        return .{
            .allocator = allocator,
            .namespace_uri = null,
            .prefix = null,
            .local_name = "",
            .value = &[_]u8{},
            .owner_element = null,
        };
    }

    /// What the state owns, without its Attr (dom.orphan_states): its
    /// names and its value.
    pub fn deinit(self: *InternalState) void {
        if (self.namespace_uri) |ns| self.allocator.free(ns);
        if (self.prefix) |p| self.allocator.free(p);
        if (self.local_name.len > 0) self.allocator.free(self.local_name);
        if (self.value.len > 0) self.allocator.free(self.value);
        self.namespace_uri = null;
        self.prefix = null;
        self.local_name = "";
        self.value = &[_]u8{};
    }
};

/// The Attr's state: a block of the Browser's arena, registered, so an Attr
/// no deinit reaches still frees its strings at its Browser's end
/// (dom.orphan_states). An Attr is made for script and wrapped at once, so
/// none was seen orphaned (crane/cl-orphan-link-style-details.html: 0 at
/// lane orphanleak's base); this is the exit its strings had none of.
const States = dom.orphan_states.Swept(.attr, InternalState);

/// Get internal state from instance using shared accessor
const Accessor = InternalStateAccessor(InternalState, State, *runtime.Instance);

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return Accessor.get(instance);
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    // The hook elements and Document's factories fill a new node through.
    dom.attr_nodes.install(.{ .name = &nameHook, .attach = &attachHook, .detach = &detachHook });
    // The states no deinit reached, at their Browser's end.
    States.installSweep();
}

/// Attr's own construction steps: the generated chain runs Node's first.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    _ = args;
    // Initialize Attr internal state
    const state = instance.getState(State);
    state.own._internal = try States.create(instance, InternalState.init(allocator));
}

/// The member an attribute keeps its element in (engine.traceChild): an Attr
/// script holds keeps its element, and through it the element's tree and
/// document, for as long as it is the element's. Blink: Attr::Trace visits
/// element_ (core/dom/attr.cc); WebKit's Attr holds a WeakPtr and keeps the
/// element through its wrapper's opaque root. It was a generation-checked
/// pointer, so `attr.ownerElement` read null once script let the element go
/// (lane ownerdoc, crane/od-attr-keeps-element-and-document.html). An Attr is
/// made when script asks for it (Element's ensureAttrNode, which wraps it
/// through the element's own edge to it); until its wrapper is made the edge
/// waits, the element held strongly, and `deinit` lets it go.
const element_slot: engine.TracedSlot = .{ .name = "ownerElement" };

/// Keep `element` as `instance`'s element (`element_slot`), or let the one it
/// kept go.
fn keepElement(instance: *runtime.Instance, internal: *InternalState, element: ?*runtime.Instance) void {
    if (element) |el| {
        // traced-edges: leak-shape: the element is read only through liveElement, which checks its slab generation, so a lost edge reads as no element, never a freed one
        engine.traceChild(instance, el, element_slot);
        internal.element_traced = true;
    } else if (internal.element_traced) {
        internal.element_traced = false;
        engine.forgetTracedChild(instance, element_slot);
    }
}

/// This attribute's element, if it has one that is still alive.
fn liveElement(internal: *const InternalState) ?*runtime.Instance {
    const element = internal.owner_element orelse return null;
    if (runtime.SlabAllocator.generationOf(element) != internal.owner_generation) return null;
    return element;
}

/// `dom.attr_nodes.name`.
fn nameHook(instance: *runtime.Instance, namespace: ?[]const u8, prefix: ?[]const u8, local_name: []const u8) dom.attr_nodes.Error!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const allocator = internal.allocator;
    const namespace_copy: ?[]const u8 = if (namespace) |ns| try allocator.dupe(u8, ns) else null;
    errdefer if (namespace_copy) |ns| allocator.free(ns);
    const prefix_copy: ?[]const u8 = if (prefix) |p| try allocator.dupe(u8, p) else null;
    errdefer if (prefix_copy) |p| allocator.free(p);
    const local_copy = try allocator.dupe(u8, local_name);

    if (internal.namespace_uri) |old| allocator.free(old);
    if (internal.prefix) |old| allocator.free(old);
    if (internal.local_name.len > 0) allocator.free(internal.local_name);
    internal.namespace_uri = namespace_copy;
    internal.prefix = prefix_copy;
    internal.local_name = local_copy;
}

/// `dom.attr_nodes.attach`: "set attribute's element to element" and "set
/// attribute's node document to element's node document".
fn attachHook(instance: *runtime.Instance, element: *runtime.Instance) dom.attr_nodes.Error!void {
    setOwnerElement(instance, element) catch return error.InvalidStateError;
}

/// `dom.attr_nodes.detach`: "set attribute's element to null", keeping the
/// value the element's list held for it.
fn detachHook(instance: *runtime.Instance, value: []const u8) dom.attr_nodes.Error!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const copy = try internal.allocator.dupe(u8, value);
    if (internal.value.len > 0) internal.allocator.free(internal.value);
    internal.value = copy;
    internal.owner_element = null;
    internal.owner_generation = 0;
    keepElement(instance, internal, null);
}

/// Attr's own teardown: the generated chain runs Node's after it.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        // An Attr its wrapper's collection frees has no edge left to end; one
        // freed unwrapped lets go of the element waiting for its wrapper.
        if (internal.element_traced) engine.forgetTracedChild(instance, element_slot);
        // What the state owns, then the block itself, back to the arena -
        // not just what it points to: without the block the state struct
        // stayed allocated for the life of the process (208 bytes per
        // discarded element, measured, across the impls doing it that way).
        state.own._internal = null;
        States.destroy(instance);
    }
}

// =============================================================================
// Getters - DOM §4.9
// =============================================================================

/// Getter for namespaceURI
/// DOM §4.9 - Returns this's namespace.
pub fn get_namespaceURI(instance: *runtime.Instance) anyerror!?runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // `DOMString?`: no namespace is null, not "".
    const ns = internal.namespace_uri orelse return null;
    // Clone to transfer ownership to caller (interface layer will free)
    return try runtime.DOMString.initDupe(instance.ctx.allocator, ns);
}

/// Getter for prefix
/// DOM §4.9 - Returns this's namespace prefix.
pub fn get_prefix(instance: *runtime.Instance) anyerror!?runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // `DOMString?`: no prefix is null, not "".
    const p = internal.prefix orelse return null;
    // Clone to transfer ownership to caller (interface layer will free)
    return try runtime.DOMString.initDupe(instance.ctx.allocator, p);
}

/// Getter for localName
/// DOM §4.9 - Returns this's local name.
pub fn get_localName(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Clone to transfer ownership to caller (interface layer will free)
    return try runtime.DOMString.initDupe(instance.ctx.allocator, internal.local_name);
}

/// Getter for name
/// DOM §4.9 - Returns this's qualified name.
/// The qualified name is local name if namespace prefix is null,
/// otherwise it's prefix + ":" + local name.
pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    if (internal.prefix) |p| {
        // Qualified name: prefix + ":" + localName
        // Use instance.ctx.allocator for returned strings (interface layer will free)
        const qualified = try std.fmt.allocPrint(
            instance.ctx.allocator,
            "{s}:{s}",
            .{ p, internal.local_name },
        );
        return runtime.DOMString.initOwned(qualified);
    }
    // No prefix, clone local name to transfer ownership to caller
    return try runtime.DOMString.initDupe(instance.ctx.allocator, internal.local_name);
}

/// Getter for value
/// DOM §4.9 - Returns this's value.
pub fn get_value(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // An attribute with an element has its value in that element's list: read
    // it there, so a change made through setAttribute shows here.
    if (liveElement(internal)) |element| {
        const namespace: ?runtime.DOMString = if (internal.namespace_uri) |ns| runtime.DOMString.initInterned(ns) else null;
        const found = interfaces.Element.call_getAttributeNS(element, namespace, runtime.DOMString.initInterned(internal.local_name)) catch null;
        if (found) |value| return try runtime.DOMString.initDupe(instance.ctx.allocator, value.asSlice());
    }
    // Clone to transfer ownership to caller (interface layer will free)
    return try runtime.DOMString.initDupe(instance.ctx.allocator, internal.value);
}

/// Getter for ownerElement
/// DOM §4.9 - Returns this's element.
pub fn get_ownerElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return liveElement(internal);
}

/// Getter for specified
/// DOM §4.9 - Always returns true (this is a legacy attribute).
pub fn get_specified(instance: *runtime.Instance) anyerror!bool {
    _ = instance;
    return true;
}

// =============================================================================
// Setters - DOM §4.9
// =============================================================================

/// Setter for value
/// DOM §4.9 - Sets this's value.
/// Steps: Set an existing attribute value with this and the given value.
pub fn set_value(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const new_value = value.asSlice();

    // "Set an existing attribute value":
    // Step 1: "If attribute's element is null, then set attribute's value to
    // value and return."
    const element = liveElement(internal) orelse return setDetachedValue(internal, new_value);

    // Step 2: "Let element be attribute's element."
    // Step 3: "Let verifiedValue be the result of calling get trusted type
    // compliant attribute value with attribute's local name, attribute's
    // namespace, element, and value." A default policy runs script, which
    // can move this attribute to another element or remove it.
    const verified = try dom.trusted_types.getCompliantAttributeValue(internal.allocator, internal.local_name, internal.namespace_uri, element, .{ .string = new_value });
    defer internal.allocator.free(verified);

    // Step 4: "If attribute's element is null, then set attribute's value to
    // verifiedValue and return."
    const current = liveElement(internal) orelse return setDetachedValue(internal, verified);

    // Step 5: "Change attribute to verifiedValue" - in its element's list,
    // which queues the record and runs the attribute change steps.
    try dom.element_attributes.change(current, internal.namespace_uri, internal.local_name, verified);
}

/// A detached attribute's value is its own.
fn setDetachedValue(internal: *InternalState, value: []const u8) !void {
    const copy = try internal.allocator.dupe(u8, value);
    if (internal.value.len > 0) internal.allocator.free(internal.value);
    internal.value = copy;
}

// =============================================================================
// Helper Functions
// =============================================================================

/// Set the owner element
///
/// An attribute's node document is its element's (DOM "attribute" concept):
/// taken here, because every path that hands an element's attribute to script
/// creates the Attr and then sets its element. Without it `attr.baseURI`
/// threw InvalidStateError, having no document to ask.
pub fn setOwnerElement(instance: *runtime.Instance, element: ?*runtime.Instance) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    internal.owner_element = element;
    internal.owner_generation = if (element) |el| runtime.SlabAllocator.generationOf(el) else 0;
    keepElement(instance, internal, element);
    if (element) |el| {
        if (interfaces.Node.get_ownerDocument(el) catch null) |document| {
            try dom.node_document.set(instance, document);
        }
    }
}
