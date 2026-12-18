//! Implementation for Element interface
//!
//! Spec: https://dom.spec.whatwg.org/#interface-element
//! WHATWG DOM Standard §4.8
//!
//! Element is the most general base class from which all element objects
//! (i.e. objects that represent elements) in a Document inherit. It only
//! has methods and properties common to all kinds of elements.
//!
//! Migrated from: webidl/src/dom/element.zig

const std = @import("std");
const invariant = @import("invariant");
const engine = @import("engine");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const infra = @import("infra");
const dom = @import("dom");
const same_object = @import("dom").same_object;
const Element = interfaces.Element;

// Import related impls

// Import mixins for shared interface methods
const mixins = @import("mixins");

pub const State = Element.State;

pub const ImplError = error{
    NotImplemented,
    InvalidStateError,
    NotFoundError,
    SyntaxError,
    InvalidCharacterError,
    OutOfMemory,
};

/// Custom element state per HTML spec
/// Spec: https://html.spec.whatwg.org/#custom-element-state
pub const CustomElementState = dom.custom_elements.State;

/// The attribute list's types are `dom.element_data`'s, which the tree reads
/// in place (ElementData, below): an entry is a name id and a value id
/// (lane nd2 batch 2), each a reference to its Browser's record - static for
/// a known name (dom.attribute_names) - which a View decodes.
const QualifiedName = dom.element_data.QualifiedName;
const ElementData = dom.element_data.ElementData;
const AttributeTables = dom.element_data.Tables;
const AttributeEntryIds = dom.element_data.Entry;
/// The fields few elements use (lane perf3 D2), in one sparse block made on
/// first use and grown by reallocation (lane rare1).
const rare_data = dom.node_rare_data;
const html_core = @import("html_core");

/// The slot an Attr node is kept in: one per node, named by its address - an
/// element keeps a node for each attribute script asked one for.
fn attrSlot(buffer: []u8, attr: *runtime.Instance) engine.TracedSlot {
    return .{ .name = std.fmt.bufPrint(buffer, "attr:{x}", .{@intFromPtr(attr)}) catch "attr" };
}

/// `element` keeps `attr`, its node for one of its attributes. Fails when
/// the edge could not be drawn (engine.traceChildChecked; lane traceerr1):
/// the caller's step fails and the element does not keep the node.
fn traceAttrNode(element: *runtime.Instance, attr: *runtime.Instance) engine.Error!void {
    var buffer: [48]u8 = undefined;
    try engine.traceChildChecked(element, attr, attrSlot(&buffer, attr));
}

/// `element` no longer keeps `attr`. Not from teardown: there the edge goes
/// with the element's wrapper.
fn forgetAttrNode(element: *runtime.Instance, attr: *runtime.Instance) void {
    var buffer: [48]u8 = undefined;
    engine.forgetTracedChild(element, attrSlot(&buffer, attr));
}

/// Internal state for Element implementation
pub const InternalState = struct {
    /// Kept by value in this interface's own State (runtime.OwnState, the
    /// State's `_embedded`; lane perf2 batch 5, Z7): a node is one block.
    pub const embedded_in_state = true;

    /// An element's State block lives in the heap's node partition with
    /// elements only (runtime.ArenaAllocator.targetOf; allocator-hardening
    /// design 3.2 step 4): a freed element block is never reissued as a
    /// Text's, whose leaf word holds page text.
    pub const heap_kind: runtime.heap.NodeKind = .element;

    /// The attribute list, the ID and classes, and the qualified name: the
    /// part the rest of the tree reads, through `dom.element_data.of`
    /// (installed below). By value: one block, one lifetime. Written only
    /// here, by "handle attribute changes" and "create an element".
    data: ElementData,

    /// The element's style state (dom.style.ElementStyle): its style
    /// attribute's declaration block and its cached computed style. Made on
    /// first use, freed with this state (lane style1). Kept here, not in
    /// rare data, as Blink keeps `computed_style_` in Element itself:
    /// dom.style's readers take the slot's address on every element they
    /// visit (dom.style.hooks.elementStyleSlot).
    style: ?*dom.style.ElementStyle = null,

    // No rare word here (lane nm2; node-memory plan v2 B7): the fields few
    // elements use - Attr nodes, NamedNodeMap, shadow root, definition, is
    // value, element references, a registry that is not its node document's,
    // its slottable state and HTMLElement's (element.style, the nonce,
    // ElementInternals) - are fields of the NODE's one sparse block, whose
    // word is its NodeBase's (`rareHolder`; dom.node_rare_data, lane
    // rare1). This state kept a second word for a block of its own, beside
    // NodeBase's pointer to a fixed NodeRareData: 8 bytes on every element.
    // Blink keeps one (Node::data_; its ElementRareDataVector IS the
    // NodeRareData since 2026-01), WebKit one (ElementRareData extends
    // NodeRareData).

    /// The element's rare data's holder: its NodeBase's `rare` word, in the
    /// same State block as this state (dom.node_base.ofState). The block
    /// MOVES when it grows: read the holder by value (`rareHolder().*`),
    /// write through it, never keep a pointer into the block. Only for the
    /// state of a live element (what `getInternal` returns), and in `end`,
    /// which both exits run before the NodeBase's own teardown.
    pub fn rareHolder(self: *const InternalState) *rare_data.Holder {
        const state: *const State = @alignCast(@fieldParentPtr("_embedded", self));
        return &dom.node_base.ofState(state).rare;
    }

    // No flag bytes here (lane nm1's layout batch; node-memory-plan-v2 I1,
    // the design's N7): the custom element state, whether a reaction was
    // ever enqueued, `appending_clone`, where the registry is and click()'s
    // in-progress flag are bits of ONE byte of the element's NodeBase
    // (dom.NodeBase.ElementBits, read through `bits`). Five bytes here cost
    // 8 with this state's padding; Blink keeps the custom element state in
    // Node::node_flags_, WebKit an element's state flags in Node.

    /// The element's flags, in its NodeBase - which is in the same State
    /// block as this state, at a fixed offset (dom.node_base.ofState). Only
    /// for the state of a live element (what `getInternal` returns).
    pub fn bits(self: *const InternalState) *dom.NodeBase.ElementBits {
        const state: *const State = @alignCast(@fieldParentPtr("_embedded", self));
        return &dom.node_base.ofState(state).element;
    }

    pub fn init() InternalState {
        return .{ .data = ElementData.init() };
    }

    /// Free what the state owns and let its name record go. `scope` is its
    /// element's Browser's (runtime.BrowserScope.ofInstance), whose
    /// allocator made all of it - the state keeps no copy (lane perf3 D2;
    /// Element's init asserts the identity) - and whose table counts its
    /// name (dom.element_name). Both exits run this, and only this: the
    /// element's deinit (`deinitOwn`), and its Browser's teardown sweep
    /// (`sweepRemaining`). `memory` is the DOM memory the rare data was
    /// counted in; null from the sweep, at the Browser's end, where nothing
    /// reads it any more.
    fn end(self: *InternalState, scope: *runtime.BrowserScope, memory: ?*runtime.gc.ExternalMemory) void {
        const allocator = scope.allocator;
        if (self.style) |style_state| style_state.destroy();
        self.style = null;
        // Only when the node's rare block has one of the element's fields:
        // a block that holds the node's own alone (a registered observer,
        // the node name) is none of this state's.
        const rare = self.rareHolder();
        if (rare_data.hasElementFields(rare.*)) {
            if (rare_data.get(rare.*, .custom_element_definition)) |definition| definition.deinit();
            rare_data.clear(rare, .custom_element_definition);

            // The cached NamedNodeMap goes WHOLE with its element: its
            // destructor and its storage (runtime.gc.releaseOwned) - back now
            // when no wrapper can reach it (after the realm teardown under
            // way, if one is), else at its wrapper's end, which returns a
            // completed cleanup's storage. It used to run only the
            // interface's destructor after marking the map's cleanup
            // STARTED: a wrapped map's wrapper end then saw "started, never
            // completed" and returned nothing, and a map no wrapper reached
            // had no other exit - its slab slot and state block stayed until
            // the Browser ended, one per element whose `attributes` was ever
            // read (lane pageretention1: an attribute-map page kept 25 more
            // per page).
            //
            // Only while the slot is still this element's map: the wrapper
            // cache's sweep or a collection can free the map first - state
            // block and slab slot - and the slab may have reissued its
            // address since. The generation recorded when the map was taken
            // tells them apart (a freed map's block reads 0xAA, which sails
            // past a null check: custom-elements/connected-callbacks.html's
            // exit SEGV).
            rare_data.keptReleaseOwned(rare, .named_node_map);

            // The attributes' Attr nodes go before the list with the names.
            const attributes = self.data.view(scope);
            var index: usize = 0;
            while (attributes.nameAt(index)) |name| : (index += 1) detachAttrNode(allocator, null, self, name, attributes.attributeAt(index).?.value);
            // Then what the element's fields still own (the Attr node list,
            // the element references, the slottable state, the registry
            // association, the is value's and nonce's bytes), each cleared.
            // The block is the node's: its NodeBase's teardown frees it,
            // with the node's own fields (NodeBase.deinitRareData).
            rare_data.releaseElementFields(rare_data.contextOfScope(scope, memory), rare);
        }
        self.data.deinit(scope);
    }
};

/// The element's Attr node list (a block of its own in its rare data), if
/// one was made: its address stays good whatever the rare block does.
fn attrNodesOf(internal: *const InternalState) ?*dom.element_data.AttrNodeList {
    return rare_data.get(internal.rareHolder().*, .attr_nodes);
}

/// The element's Attr node list, made now if it has none - only when script
/// asks for a node.
fn ensureAttrNodes(instance: *runtime.Instance, internal: *InternalState) error{OutOfMemory}!*dom.element_data.AttrNodeList {
    return rare_data.ensureOwn(rare_data.contextOf(instance), internal.rareHolder(), .attr_nodes);
}

/// The DOM memory of `instance`'s Browser, where its rare data is counted
/// (with its node's own rare fields: NodeBase.rareContext).
fn domMemoryOf(instance: *runtime.Instance) *runtime.gc.ExternalMemory {
    return &runtime.BrowserScope.ofInstance(instance).dom_memory;
}

/// The element's slot name: DOM 4.2.2.2's slottable name, which its slot
/// attribute's change steps keep equal to the attribute's value in no
/// namespace, or the empty string - so read from the attribute, as Blink
/// does (its Element keeps no slot name: computed_style_, tag_name_,
/// element_data_ and a bloom filter are all its members). It was a 24-byte
/// copy on every element. Borrowed: valid until the slot attribute changes.
fn slotName(instance: *runtime.Instance, internal: *const InternalState) []const u8 {
    const attribute = attrsOf(instance, internal).findAttribute(null, "slot") orelse return "";
    return attribute.value;
}

/// A reader's view of `instance`'s attribute list (dom.element_data.View):
/// its data and its Browser, whose tables decode the ids, found from the
/// element's address (`ofInstance`: the slab header its Instance sits in) -
/// ElementData itself has no route to them (review C2).
fn attrsOf(instance: *runtime.Instance, internal: *const InternalState) dom.element_data.View {
    return internal.data.view(runtime.BrowserScope.ofInstance(instance));
}

// Its internal state, in its own generated State (`own._internal`): runtime.OwnState.
const utils = @import("webidl").utils;
const Registry = runtime.OwnState(State, InternalState);

/// Get the internal state from an instance
/// Made public for use by Document's getElementById, getElementsByTagName, etc.
pub fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return Registry.get(instance);
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    dom.style.engine.resource_loading.installHooks();
    dom.mutation.registerInsertionStepsCallback(&dom.style.engine.resource_loading.insertionSteps) catch @panic("failed to install style resource insertion steps");
    dom.mutation.registerChildrenChangedCallback(&dom.style.engine.resource_loading.childrenChanged) catch @panic("failed to install style resource children changed steps");
    // A moved style sheet owner takes its new place in the sheets' tree order.
    dom.mutation.registerMovingStepsCallback(&dom.style.engine.movingSteps) catch @panic("failed to install style sheet moving steps");
    dom.mutation.registerInsertionStepsCallback(&autofocusInsertionSteps) catch @panic("failed to install autofocus insertion steps");
    // Its states left at its Browser's end (Browser.deinit).
    @import("dom").teardown_sweeps.install(.elements, &sweepRemaining);
    // The attribute list's hook, for its ancestors' use (cloning). Installed
    // before any element can be cloned: this runs for every element.
    dom.element_attributes.install(.{
        .at = &attributeAtHook,
        .count = &attributeCountHook,
        .append = &appendAttributeHook,
        .change = &changeAttributeHook,
        .set = &setAttributeHook,
        .remove = &removeAttributeHook,
        .node_at = &attrNodeAtHook,
        .existing_node_at = &existingAttrNodeAtHook,
        .set_parsed = &setParsedAttributesHook,
        .clone_from = &cloneAttributesHook,
    });
    // The list, the ID and classes and the qualified name, read in place by
    // the tree's own algorithms (the selector matcher, getElementById, the
    // HTML elements' reflection, the CSSOM).
    // And its rare data, which HTMLElement keeps its fields in
    // (dom.node_rare_data), through the same slot.
    dom.element_data.install(.{ .of = &dataOf, .rare_holder = &rareHolderHook });
    // The element's style state, which the style engine keeps in it.
    dom.style.hooks.install(.{ .element_style_slot = &styleSlotOf });
    // The parsers' "create an element" sets names through `dom.node_creation`.
    dom.node_creation.installElement(.{ .set_names = &setNamesHook, .is_value = &isValueHook, .names = &namesHook });
    dom.shadow_hosts.install(.{ .root_for_host = &shadowRootOf });
    // An event handler content attribute's raw uncompiled handler, compiled
    // when its value is first needed (HTML 8.1.8.1).
    dom.event_handlers.installRawCompiler(&compileRawEventHandler);
    // The slot algorithms read an element's slottable state through
    // `dom.slot_helpers`, and write it through its ensure path.
    dom.slot_helpers.install(.{ .element_slottable = &slottableOf, .element_ensure_slottable = &ensureSlottableOf });
    dom.custom_elements.installElement(.{
        .get = &customElementData,
        .initialize = &initializeCustomElement,
        .set_state = &setCustomElementState,
        .set_definition = &setCustomElementDefinition,
        .shadow_root_of = &shadowRootOf,
        .mark_enqueued = &markCustomElementEnqueued,
        .set_registry = &setCustomElementRegistry,
        .attach_shadow = &attachShadow,
        .attach_user_agent_shadow = &attachUserAgentShadow,
    });
}

fn autofocusInsertionSteps(node: *dom.NodeBase) void {
    if (node.node_type != 1) return;
    const element: *runtime.Instance = @ptrCast(@alignCast(dom.instance_bridge.getInstance(node) orelse return));
    const internal = getInternal(element) orelse return;
    // Every insertion visits this callback; allocate and wrap nothing unless
    // the element actually has the autofocus content attribute.
    if (!dom.element_data.hasAttribute(attrsOf(element, internal), "autofocus")) return;
    @import("html").autofocus.inserted(element);
}

fn isValueHook(instance: *runtime.Instance) ?[]const u8 {
    const internal = getInternal(instance) orelse return null;
    return isValueOf(internal);
}

/// The element's is value, borrowed; null for none.
fn isValueOf(internal: *const InternalState) ?[]const u8 {
    return rare_data.getBytes(internal.rareHolder().*, .is_value);
}

/// The element's namespace prefix, borrowed; null for none. Its name
/// record's (lane nd2 N2; rare data's before).
fn prefixOf(internal: *const InternalState) ?[]const u8 {
    return internal.data.name.prefix;
}

/// The name record of (`namespace`, `prefix`, `local_name`): html_core's
/// static one for a known HTML, SVG or MathML name (Blink's html_names /
/// svg_names / mathml_names), else a COUNTED reference to the one `scope`'s
/// Browser interned (dom.element_name: Blink's QualifiedNameCache, Gecko's
/// per-document nsNodeInfoManager), the caller's to keep in an ElementData
/// (`ElementData.rename`) or let go (`dom.element_name.release`). Static
/// first, so a known name never has a second record.
fn elementName(scope: *runtime.BrowserScope, namespace: ?[]const u8, prefix: ?[]const u8, local_name: []const u8) error{OutOfMemory}!*const dom.element_name.ElementName {
    if (html_core.internElementName(namespace, prefix, local_name)) |static| return static;
    return dom.element_name.intern(scope, namespace, prefix, local_name);
}

/// `dom.node_rare_data.access`: the addresses of the element's rare
/// holder and of click()'s flag, both in its NodeBase - in its State block,
/// which never moves - so good for the element's life.
fn rareHolderHook(instance: *runtime.Instance) ?rare_data.Access {
    const internal = getInternal(instance) orelse return null;
    return .{ .holder = internal.rareHolder(), .click_in_progress = &internal.bits().click_in_progress };
}

/// dom.node_creation's names: this element's namespace, prefix and local
/// name, borrowed - fixed for its life once "create an element" set them.
fn namesHook(instance: *runtime.Instance) ?dom.node_creation.ElementNames {
    const internal = getInternal(instance) orelse return null;
    const name = internal.data.name;
    return .{ .namespace = name.namespace_uri, .prefix = name.prefix, .local_name = name.local_name };
}

fn shadowRootOf(instance: *runtime.Instance) ?*runtime.Instance {
    return rare_data.keptGet((getInternal(instance) orelse return null).rareHolder().*, .shadow_root);
}

/// `dom.slot_helpers`' readers' path: the element as a slottable - its state
/// and its name, which is its slot attribute's value (DOM 4.2.2.2). Its state
/// (its assigned slot and manual slot assignment) is rare data (lane perf3
/// E1): an element with none reads the shared `unassigned` state, so the
/// read paths that visit every element (an event's path, innerText, the
/// style engine) make nothing.
fn slottableOf(instance: *runtime.Instance) ?dom.slot_helpers.Slottable {
    const internal = getInternal(instance) orelse return null;
    const state: *const dom.slot_helpers.SlottableState = rare_data.get(internal.rareHolder().*, .slottable) orelse &dom.slot_helpers.unassigned;
    return .{ .state = state, .name = slotName(instance, internal) };
}

/// `dom.slot_helpers`' writers' path: the element's slottable state, its rare
/// data made now if it has none - only for an element a slot assigns.
fn ensureSlottableOf(instance: *runtime.Instance) error{OutOfMemory}!?*dom.slot_helpers.SlottableState {
    const internal = getInternal(instance) orelse return null;
    return try rare_data.ensureOwn(rare_data.contextOf(instance), internal.rareHolder(), .slottable);
}

fn markCustomElementEnqueued(instance: *runtime.Instance) void {
    (getInternal(instance) orelse return).bits().custom_element_ever_enqueued = true;
}

fn setCustomElementRegistry(instance: *runtime.Instance, registry: ?*runtime.Instance) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const document = try interfaces.Node.get_ownerDocument(instance);
    if (registry) |value| if (document) |owner| {
        try dom.custom_elements.associateDocument(value, owner);
    };
    // CE2-S2: the document keeps its own global registry, so the element
    // only names it (`.node_document`); another one is the rare data's
    // association, traced from the element (lane perf3 E1,
    // dom.custom_elements.RegistryPlace).
    const document_registry = if (document) |owner| try interfaces.Document.get_customElementRegistry(owner) else null;
    const place = dom.custom_elements.RegistryPlace.of(registry, document_registry);
    if (place == .rare) {
        // Made before anything changes, so a failure leaves the old value.
        const association = try rare_data.ensureOwn(rare_data.contextOf(instance), internal.rareHolder(), .custom_element_registry);
        try association.set(instance, registry);
    } else if (internal.bits().registry_place == .rare) {
        // Its association let go; its block stays until the element goes.
        if (rare_data.get(internal.rareHolder().*, .custom_element_registry)) |association| try association.set(instance, null);
    }
    internal.bits().registry_place = place;
}

/// DOM: the element's custom element registry, from where it is kept
/// (`registry_place`). The node document's is read as its effective global
/// registry: equal to the document's registry for every element whose place
/// it is, and null - what adopt 3.3.2.4 sets - in the moment between adopt
/// step 3.3.2.1 giving the element a document with a scoped registry and
/// step 3.3.2.4 reading the old association (dom.mutation's adopt runs them
/// in that order). A registry whose keeper went reads null (CE2-M2), here as
/// through the document's own association.
fn customElementRegistryOf(instance: *runtime.Instance, internal: *const InternalState) ?*runtime.Instance {
    return switch (internal.bits().registry_place) {
        .none => null,
        .node_document => {
            const document = (interfaces.Node.get_ownerDocument(instance) catch return null) orelse return null;
            const registry = interfaces.Document.get_customElementRegistry(document) catch return null;
            return dom.custom_elements.effectiveGlobal(registry);
        },
        .rare => if (rare_data.get(internal.rareHolder().*, .custom_element_registry)) |association| association.get() else null,
    };
}

fn customElementData(instance: *runtime.Instance) ?dom.custom_elements.ElementData {
    const internal = getInternal(instance) orelse return null;
    return .{
        .state = internal.bits().customElementState(),
        .definition = rare_data.get(internal.rareHolder().*, .custom_element_definition),
        .is_value = isValueOf(internal),
    };
}

fn initializeCustomElement(instance: *runtime.Instance, prefix: ?[]const u8, is_value: ?[]const u8, state: CustomElementState) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const scope = runtime.BrowserScope.ofInstance(instance);
    // "Create an element" names the element with its prefix already
    // (`setNames`), so this finds it set. A custom element its constructor
    // made has none yet: DOM create-an-element step 5.1.4.9 "Set result's
    // namespace prefix to prefix" - another record, as Blink's
    // QualifiedName::SetPrefix makes another QualifiedName (the prefix is
    // the name record's, lane nd2 N2). Its reference is counted; the old
    // record's goes when the new one is kept.
    const current = internal.data.name;
    const renamed: ?*const dom.element_name.ElementName = if (optionalEql(current.prefix, prefix)) null else try elementName(scope, current.namespace_uri, prefix, current.local_name);
    errdefer if (renamed) |name| dom.element_name.release(scope, name);
    // The is value lives in rare data: made only when one is set, or
    // cleared where an earlier call set one.
    const rare_ctx = rare_data.contextOfScope(scope, &scope.dom_memory);
    if (is_value) |value| try rare_data.putBytes(rare_ctx, internal.rareHolder(), .is_value, value) else rare_data.clearBytes(rare_ctx, internal.rareHolder(), .is_value);
    if (renamed) |name| internal.data.rename(scope, name);
    internal.bits().setCustomElementState(state);
}

fn setCustomElementState(instance: *runtime.Instance, state: CustomElementState) void {
    const internal = getInternal(instance) orelse return;
    internal.bits().setCustomElementState(state);
}

fn setCustomElementDefinition(instance: *runtime.Instance, definition: ?*dom.custom_elements.Definition) void {
    const internal = getInternal(instance) orelse return;
    // Clearing one that was never set needs no rare data (`put` of null
    // never makes it). The hook cannot fail: an element whose block cannot
    // grow keeps its old definition, the out-of-memory answer.
    const old = rare_data.get(internal.rareHolder().*, .custom_element_definition);
    const new = if (definition) |value| value.retain() else null;
    rare_data.put(rare_data.contextOf(instance), internal.rareHolder(), .custom_element_definition, new) catch {
        if (new) |value| value.deinit();
        return;
    };
    if (old) |value| value.deinit();
}

/// Element's own construction steps: the generated chain runs Node's first.
///
/// Its internal state is a block of its Browser's arena, kept in this level's
/// own State field (`own._internal`, runtime.OwnState).
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    _ = args;

    // Everything the element allocates later, and every free, goes through
    // its Browser's allocator, runtime.allocatorOf, found from its address -
    // its state keeps no copy (lane perf3 D2, 16 bytes per element) - so the
    // allocator it is made with must BE that one: true in a Browser, whose
    // realms are given its scope's allocator, and in every test realm since
    // lane perf2 batch 6 (docs/lessons/architecture-a-nodes-creation-
    // allocator-is-its-browsers-only-inside-a-browser.md). Node's init, which
    // the generated chain runs first, asserts it for the node; this asserts it
    // for what Element frees. Every safe build: the unit tests and the WPT
    // runner.
    if (std.debug.runtime_safety and !runtime.isScopeAllocator(instance, allocator))
        std.debug.panic("an element ({s}) made with an allocator that is not its Browser's (runtime.allocatorOf would free through another)", .{instance.vtable.name});

    // Initialize Element's own internal state in its own State (runtime.OwnState)
    // The block is the arena's, and `Registry.remove` returns it to the
    // arena. With `set` it was dropped from the map and held to process
    // exit - 904 bytes per discarded element, measured.
    const internal = try Registry.create(instance);
    internal.* = InternalState.init();
}

/// Get Element's internal state
pub fn getInternalState(instance: *runtime.Instance) ?*InternalState {
    return Registry.get(instance);
}

/// Element's own teardown: the generated chain runs Node's after it.
pub fn deinitOwn(instance: *runtime.Instance) void {
    // Clean up its internal state
    if (Registry.get(instance)) |internal| {
        if (internal.bits().custom_element_ever_enqueued) dom.custom_elements.cancelElement(instance);
        // Only a rare association draws an edge to forget.
        if (internal.bits().registry_place == .rare) if (rare_data.get(internal.rareHolder().*, .custom_element_registry)) |association| association.release(instance);
        // The host lets its shadow root go: the shadow root forgets its host
        // (dom.shadow_hosts); the host's edge to it goes with the host's
        // wrapper, so the wrapper cache frees it - and its subtree - once
        // script drops it too. Here and not in InternalState.end, which
        // the Browser's exit sweep (`sweepRemaining`) also runs, after the
        // engine is gone.
        //
        // Not torn down: a shadow root keeps its host while script holds it
        // (its edge, drawn in attachShadow), but a host can still go first -
        // a node its tree's teardown frees, or at the realm's end - and the
        // shadow root must go on working as a DocumentFragment. Its `host`
        // then answers InvalidStateError (ShadowRoot.get_host).
        //
        // Every hand-out's owner ends its edge (rare_data.keptEndHandOut,
        // lane mem1). Today this finds nothing: attachShadow's second edge,
        // the shadow root's to its host, wraps a host script never wrapped
        // (a declarative shadow root's), which draws the waiting edge at
        // once (tests/html/mem1_kept_edge_teardown_test.zig pins that the
        // shadow root goes with such a host).
        rare_data.keptEndHandOut(internal.rareHolder().*, .shadow_root, instance);
        rare_data.keptRelease(internal.rareHolder(), .shadow_root, forgetHost);
        if (rare_data.get(internal.rareHolder().*, .references) != null) dom.element_references.State.releaseUnwrapped(instance);
        // The NamedNodeMap's edge (`get_attributes`), here and not in
        // InternalState.end, which the Browser's exit sweep also runs after
        // the engine is gone - as the generated chain ended it while it kept
        // the map's pointer (dom.same_object_cache.end).
        if (rare_data.keptGet(internal.rareHolder().*, .named_node_map) != null) dom.same_object_cache.forget(instance, "attributes");
        internal.end(runtime.BrowserScope.ofInstance(instance), domMemoryOf(instance));
    }
    Registry.remove(instance);
}

/// `shadow`, still the shadow root this element made, loses its host.
fn forgetHost(shadow: *runtime.Instance) void {
    dom.shadow_hosts.hostDestroyed(shadow);
}

/// dom.teardown_sweeps: at its Browser's end, every Element state still in
/// `scope`'s table - an orphan's no teardown reached - frees what it owns
/// and lets its name record go (`InternalState.end`).
fn sweepRemaining(scope: *runtime.BrowserScope) void {
    Registry.sweep(scope, scope, struct {
        fn visit(owner: *runtime.BrowserScope, _: *runtime.Instance, internal: *InternalState) void {
            internal.end(owner, null);
        }
    }.visit);
}

// =============================================================================
// Setters for internal state (used by Document factory methods)
// =============================================================================

/// DOM "create an element" step 4 (create-an-element-internal step 1): "a
/// new element ... with ... namespace set to namespace, namespace prefix set
/// to prefix, local name set to localName" - the three at once, kept as ONE
/// name record (lane nd2 N2; `elementName`), interned once with its prefix
/// (batch 1-fix: batch 1 interned (namespace, null, local name) here and the
/// prefixed record in `initializeCustomElement`, two records per prefixed
/// name - appendix-nd2.md F2). Blink's Element is constructed with its one
/// QualifiedName the same way (Element::Element(const QualifiedName&, ...)).
fn setNames(instance: *runtime.Instance, namespace: ?[]const u8, prefix: ?[]const u8, local_name: []const u8) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // DOM's algorithms make an empty namespace null before they name an
    // element ("validate and extract", the parsers); the record keeps none.
    const ns: ?[]const u8 = if (namespace) |n| (if (n.len == 0) null else n) else null;
    const scope = runtime.BrowserScope.ofInstance(instance);
    internal.data.rename(scope, try elementName(scope, ns, prefix, local_name));
}

/// Getter for namespaceURI
/// DOM §4.8 - Returns the namespace URI of this element
pub fn get_namespaceURI(instance: *runtime.Instance) anyerror!?runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // BORROWED from the element's name record (dom.element_name): valid
    // while the element lives - the record goes with the last element of
    // its name - so no copy; the binding copies it into a script string,
    // and a native caller that keeps it past the element copies it (every
    // native caller reads it within its call: lane nd2 batch 1-fix's audit,
    // 60 calls in 25 files). DOMString?: an element in no namespace answers
    // null, not "".
    const ns = internal.data.name.namespace_uri orelse return null;
    return runtime.DOMString.initInterned(ns);
}

/// Getter for prefix
/// DOM §4.8 - Returns the namespace prefix of this element
pub fn get_prefix(instance: *runtime.Instance) anyerror!?runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Borrowed from the name record (see get_namespaceURI).
    const p = prefixOf(internal) orelse return null;
    return runtime.DOMString.initInterned(p);
}

/// Getter for localName
/// DOM §4.8 - Returns the local name of this element
pub fn get_localName(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Borrowed from the name record (see get_namespaceURI).
    return runtime.DOMString.initInterned(internal.data.name.local_name);
}

/// Getter for tagName
/// DOM §4.8 - Returns the qualified name of this element
/// For HTML elements in HTML documents, this is uppercase
/// Spec: https://dom.spec.whatwg.org/#dom-element-tagname
pub fn get_tagName(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // DOM 4.9 "HTML-uppercased qualified name": "Let qualifiedName be this's
    // qualified name. If this is in the HTML namespace and its node document
    // is an HTML document, then set qualifiedName to qualifiedName in ASCII
    // uppercase." An element in no namespace, or one in an XML document,
    // keeps its name as written (dom/nodes/Element-tagName.html,
    // Document-createElement.html's XML and XHTML documents). Both forms are
    // precomputed in the name record (lane nd2 N2) - Gecko's NodeInfo keeps
    // mNodeName so, Blink its QualifiedName's LocalNameUpper - so this
    // allocates nothing; the node document is asked only for an HTML element.
    const name = internal.data.name;
    const html_document = name.isHtml() and nodeDocumentIsHtml(instance);
    return runtime.DOMString.initInterned(name.tagName(html_document));
}

/// Whether `element`'s node document is an HTML document (DOM 4.5: its type
/// is "html").
fn nodeDocumentIsHtml(element: *runtime.Instance) bool {
    const document = (interfaces.Node.get_ownerDocument(element) catch return true) orelse return true;
    return dom.document_internals.getDocumentType(document) != .xml;
}

/// Getter for id
/// DOM §4.8 - Returns the value of the id attribute
///
/// The id attribute's own bytes, BORROWED (`interned`: nothing to free):
/// valid while the element's attributes are unchanged and the element lives.
/// The binding copies them into a V8 string before anything else runs
/// (v8_FunctionCallbackInfo_SetReturnString: String::NewFromOneByte or
/// NewFromUtf8; the adapter makes no external string of a DOM string), and
/// each native caller reads them before any change (form_associated's tree
/// walk, form_owner's id observers, inspector_values, script_timing - lane
/// gebn1's audit, GitHub #595). The copy this made was most of an `el.id`
/// read: the general allocator's block, ReleaseSafe's fill at the allocation
/// and at the free, and the copy, about 780 of the read's 1,200 instructions
/// (Linux, main e23fab0d3). No browser copies a value to answer the read:
/// Blink's StringCache::V8ExternalString, WebKit's jsStringWithCache and
/// Gecko's XPCStringConvert each make script's string from the attribute's
/// shared buffer. Pinned by tests/html/gebn1_id_borrowed_test.zig.
pub fn get_id(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return runtime.DOMString.initInterned(attrsOf(instance, internal).idValue());
}

/// Getter for className
/// DOM §4.8 - Returns the value of the class attribute
pub fn get_className(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // A copy for the caller (the binding frees it): the attribute's value
    // can change before a native caller is done with it. (`get_id` borrows:
    // its callers are audited; this one's are not yet.)
    return runtime.DOMString.initDupe(instance.ctx.allocator, attrsOf(instance, internal).classValue());
}

/// Getter for classList
/// DOM §4.8 - Returns a DOMTokenList for the class attribute
/// Spec: https://dom.spec.whatwg.org/#dom-element-classlist
///
/// The classList getter steps are to return a DOMTokenList object whose
/// associated element is this and whose associated attribute's local name is class.
pub fn get_classList(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Create a new DOMTokenList
    // Use interface instead of impl (per Golden Rule #13)
    const token_list = interfaces.DOMTokenList.init(runtime.allocatorOf(instance), instance.ctx) catch return error.OutOfMemory;
    errdefer interfaces.DOMTokenList.deinit(token_list);

    // Initialize with current class attribute value
    interfaces.DOMTokenList.set_value(token_list, runtime.DOMString.initInterned(attrsOf(instance, internal).classValue())) catch return error.OutOfMemory;

    // Associate with this element and the "class" attribute (DOMTokenList's
    // step, through dom.token_lists)
    try dom.token_lists.associate(token_list, instance, "class");

    return token_list;
}

/// Getter for slot
/// DOM §4.8 - Returns the value of the slot attribute
pub fn get_slot(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Clone to transfer ownership to caller (interface layer will free)
    return try runtime.DOMString.initDupe(instance.ctx.allocator, slotName(instance, internal));
}

/// Getter for attributes
/// DOM §4.8 - Returns a NamedNodeMap of the element's attributes
/// Spec: https://dom.spec.whatwg.org/#dom-element-attributes
///
/// The attributes getter steps are to return the associated NamedNodeMap.
/// Per WebIDL semantics, returns the same cached object on each access so that
/// own properties added to the attributes object persist across accesses.
pub fn get_attributes(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse {
        return error.InvalidStateError;
    };

    // Return cached NamedNodeMap if it exists
    if (rare_data.keptGet(internal.rareHolder().*, .named_node_map)) |cached| return cached;

    // Its cache is rare data (WebKit's m_attributeMap, Blink's
    // kAttributeMap), its slots reserved first so that nothing can fail
    // after the map is.
    try rare_data.keptReserve(rare_data.contextOf(instance), internal.rareHolder(), .named_node_map);

    // Create a NamedNodeMap whose element is this one (its construction
    // argument)
    const named_node_map = interfaces.NamedNodeMap.initWith(runtime.allocatorOf(instance), instance.ctx, .{ .element = instance }) catch return error.OutOfMemory;

    // The map reads this element's list whenever it is asked - it is live -
    // so there is nothing to copy into it.

    // [SameObject]: the element keeps the map's wrapper too, whoever read it
    // first (dom.same_object_cache.made) - the edge the generated getter drew
    // while it kept a second copy of this pointer in Element's State (lane
    // cg1, N1: that copy is gone; Blink's ElementRareDataVector traces its
    // kAttributeMap). Ended in `deinitOwn`. The edge FIRST, and the element
    // names the map only once it is drawn: a failed one frees the map made
    // here, whole, and fails the read (lane keptchild1, queue 116).
    try dom.same_object_cache.made(instance, named_node_map, "attributes", .per_miss);

    // Cache the NamedNodeMap for future accesses, with the generation that
    // proves it is still this map at deinit: in place, through the holder
    // read now (the map's construction may have grown the block).
    rare_data.keptSet(internal.rareHolder(), .named_node_map, named_node_map);

    return named_node_map;
}

/// Getter for shadowRoot
/// DOM §4.8 - Returns the element's shadow root if attached and mode is "open"
/// Spec: https://dom.spec.whatwg.org/#dom-element-shadowroot
///
/// The shadowRoot getter steps are:
/// 1. Let shadow be this's shadow root.
/// 2. If shadow is null or its mode is "closed", then return null.
/// 3. Return shadow.
pub fn get_shadowRoot(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: Let shadow be this's shadow root
    const shadow = rare_data.keptGet(internal.rareHolder().*, .shadow_root) orelse return null;

    // Step 2: If shadow's mode is "closed", return null
    // Use interface instead of impl (per Golden Rule #13)
    const mode = interfaces.ShadowRoot.get_mode(shadow) catch return null;

    // Check if mode is closed
    if (mode == ._closed_) {
        return null;
    }

    // Step 3: Return shadow
    return shadow;
}

/// Getter for customElementRegistry
/// HTML §4.13.3 - Returns the element's associated custom element registry
/// Spec: https://html.spec.whatwg.org/#dom-element-customelementregistry
///
pub fn get_customElementRegistry(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return customElementRegistryOf(instance, internal);
}

/// Getter for part
/// CSS Shadow Parts - Returns the DOMTokenList for the part attribute
/// Spec: https://drafts.csswg.org/css-shadow-parts/#dom-element-part
///
/// The part getter returns a DOMTokenList reflecting the part attribute.
pub fn get_part(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Create a DOMTokenList for the part attribute
    // Use interface instead of impl (per Golden Rule #13)
    const token_list = interfaces.DOMTokenList.init(runtime.allocatorOf(instance), instance.ctx) catch return error.OutOfMemory;
    errdefer interfaces.DOMTokenList.deinit(token_list);

    // Find current part attribute value
    if (attrsOf(instance, internal).findAttribute(null, "part")) |entry| {
        interfaces.DOMTokenList.set_value(token_list, runtime.DOMString.initInterned(entry.value)) catch return error.OutOfMemory;
    }

    // Associate with this element and the "part" attribute (DOMTokenList's
    // step, through dom.token_lists)
    try dom.token_lists.associate(token_list, instance, "part");

    return token_list;
}

/// Getter for activeViewTransition
/// View Transitions API - Returns the active ViewTransition for this element
/// Spec: https://drafts.csswg.org/css-view-transitions-2/#dom-element-activeviewtransition
///
/// Note: Returns null - View Transitions API requires rendering engine.
pub fn get_activeViewTransition(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = instance;
    // View Transitions require rendering engine - return null
    return null;
}

/// Getter for innerHTML
/// DOM Parsing §3 - Returns the HTML serialization of the element's descendants
/// Spec: https://w3c.github.io/DOM-Parsing/#dom-element-innerhtml
///
pub fn get_innerHTML(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    return @import("html").serialization.fragment(instance, false);
}

/// Getter for outerHTML
/// DOM Parsing §3 - Returns the HTML serialization of the element including itself
/// Spec: https://w3c.github.io/DOM-Parsing/#dom-element-outerhtml
///
pub fn get_outerHTML(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    return @import("html").serialization.outer(instance);
}

/// Getter for scrollTop: CSSOM View 6, "The scrollTop attribute, on
/// getting" - steps 1-7 route the root element, and the body element of a
/// quirks-mode document, to the viewport (window.scrollY); step 8, "If the
/// element does not have any associated box ... return zero": Crane lays
/// nothing out, so every other element answers 0 (a renderer answers the
/// box). Style is updated first, as browsers do.
pub fn get_scrollTop(instance: *runtime.Instance) anyerror!f64 {
    // CSSOM View: update style first, as browsers do (dom.style.engine.updateStyleForRead).
    dom.style.engine.updateStyleForRead(instance);
    const window = viewportWindowOf(instance) orelse return 0.0;
    return interfaces.Window.get_scrollY(window);
}

/// CSSOM View's routing of an element to the viewport (scrollTop/scrollLeft
/// steps 1-7; scroll() steps 3-9): the Window whose viewport the element
/// stands for, or null.
/// 1. "Let document be the element's node document." 2. "If document is not
/// the active document, return" - 3. "Let window be the value of document's
/// defaultView attribute." 4. "If window is null, return" - 5. "If the
/// element is the root element and document is in quirks mode, return" - 6.
/// the root element is the viewport's. 7. "If the element is the body
/// element, document is in quirks mode, and the element is not potentially
/// scrollable" - which needs a box, and Crane lays nothing out: never
/// potentially scrollable - the body is the viewport's too.
fn viewportWindowOf(instance: *runtime.Instance) ?*runtime.Instance {
    const document = (interfaces.Node.get_ownerDocument(instance) catch null) orelse return null;
    // An active document: one whose realm can still run (a removed iframe's
    // document has no default view, or none that can be fully active again).
    if (dom.document_activity.activity(document, runtime.SlabAllocator.generationOf(document)) == .gone) return null;
    const window: *runtime.Instance = @ptrCast(@alignCast((interfaces.Document.get_defaultView(document) catch null) orelse return null));
    var mode = interfaces.Document.get_compatMode(document) catch return null;
    defer mode.deinit(instance.ctx.allocator);
    const quirks = std.mem.eql(u8, mode.asSlice(), "BackCompat");
    const root = interfaces.Document.get_documentElement(document) catch null;
    if (root == instance) return if (quirks) null else window;
    if (quirks) {
        const body = interfaces.Document.get_body(document) catch null;
        if (body == instance) return window;
    }
    return null;
}

/// Getter for scrollLeft: as scrollTop, the x axis (window.scrollX).
pub fn get_scrollLeft(instance: *runtime.Instance) anyerror!f64 {
    // CSSOM View: update style first, as browsers do (dom.style.engine.updateStyleForRead).
    dom.style.engine.updateStyleForRead(instance);
    const window = viewportWindowOf(instance) orelse return 0.0;
    return interfaces.Window.get_scrollX(window);
}

/// Getter for scrollWidth (CSSOM View 6): the width of the element's
/// scrolling area - the renderer's (layoutBox's scroll_width: the padding
/// box and the scrollable overflow; the viewport's scrolling area for the
/// root) - 0 with no box.
pub fn get_scrollWidth(instance: *runtime.Instance) anyerror!i32 {
    // CSSOM View: update style first, as browsers do (dom.style.engine.updateStyleForRead).
    dom.style.engine.updateStyleForRead(instance);
    const box = clientBox(instance) orelse return 0;
    return roundedLength(box.scroll_width);
}

/// Getter for scrollHeight (CSSOM View 6): as scrollWidth, for the height.
pub fn get_scrollHeight(instance: *runtime.Instance) anyerror!i32 {
    // CSSOM View: update style first, as browsers do (dom.style.engine.updateStyleForRead).
    dom.style.engine.updateStyleForRead(instance);
    const box = clientBox(instance) orelse return 0;
    return roundedLength(box.scroll_height);
}

/// Getter for clientTop (CSSOM View 6): the top border's width (and a
/// scroll bar's above the padding edge, which none is rendered here) - the
/// renderer's client.y; 0 with no box or an inline box.
pub fn get_clientTop(instance: *runtime.Instance) anyerror!i32 {
    // CSSOM View: update style first, as browsers do (dom.style.engine.updateStyleForRead).
    dom.style.engine.updateStyleForRead(instance);
    const box = clientBox(instance) orelse return 0;
    return roundedLength(box.client.y);
}

/// Getter for clientLeft (CSSOM View 6): as clientTop, for the left border.
pub fn get_clientLeft(instance: *runtime.Instance) anyerror!i32 {
    // CSSOM View: update style first, as browsers do (dom.style.engine.updateStyleForRead).
    dom.style.engine.updateStyleForRead(instance);
    const box = clientBox(instance) orelse return 0;
    return roundedLength(box.client.x);
}

/// Getter for clientWidth
/// CSSOM View §3.1 - Returns inner width of element
/// "1. If the element has no associated CSS layout box ..., return zero." -
/// with no layout capability, nothing has one. With one, the box the
/// platform's renderer gives (layoutBox): Crane never computes a box itself
/// (D3, the user 2026-11-09 22:21 UTC).
/// Not modelled, stated: step 2's root and body elements (the viewport).
pub fn get_clientWidth(instance: *runtime.Instance) anyerror!i32 {
    // CSSOM View: update style first, as browsers do (dom.style.engine.updateStyleForRead).
    dom.style.engine.updateStyleForRead(instance);
    const box = clientBox(instance) orelse return 0;
    return roundedLength(box.client.width);
}

/// Getter for clientHeight
/// CSSOM View §3.1 - Returns inner height of element; as clientWidth.
pub fn get_clientHeight(instance: *runtime.Instance) anyerror!i32 {
    // CSSOM View: update style first, as browsers do (dom.style.engine.updateStyleForRead).
    dom.style.engine.updateStyleForRead(instance);
    const box = clientBox(instance) orelse return 0;
    return roundedLength(box.client.height);
}

/// The element's layout box, if the platform lays out and gives it one: the
/// renderer's read (html.layout_reads), shared with ResizeObserver.
fn clientBox(instance: *runtime.Instance) ?@import("platform").BoxMetrics {
    return @import("html").layout_reads.layoutBox(instance);
}

fn roundedLength(value: f64) i32 {
    if (!std.math.isFinite(value)) return 0;
    return @intFromFloat(std.math.clamp(@round(value), @as(f64, std.math.minInt(i32)), @as(f64, std.math.maxInt(i32))));
}

/// Getter for currentCSSZoom
/// CSSOM View - Returns current CSS zoom level
/// Returns 1.0 (no zoom) for non-rendered elements
pub fn get_currentCSSZoom(instance: *runtime.Instance) anyerror!f64 {
    _ = instance;
    return 1.0;
}

/// Setter for id: `id` reflects "id".
/// Spec: https://dom.spec.whatwg.org/#dom-element-id
pub fn set_id(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try setAttributeValue(instance, "id", value.asSlice(), null, null);
}

/// Setter for className: `className` reflects "class".
/// Spec: https://dom.spec.whatwg.org/#dom-element-classname
pub fn set_className(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try setAttributeValue(instance, "class", value.asSlice(), null, null);
}

/// Setter for slot: `slot` reflects "slot".
/// Spec: https://dom.spec.whatwg.org/#dom-element-slot
pub fn set_slot(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    try setAttributeValue(instance, "slot", value.asSlice(), null, null);
}

// =============================================================================
// The attribute list - DOM §4.9
//
// Every change to an element's attributes goes through the four algorithms
// "change", "append", "remove" and "replace" below, and each of them ends in
// "handle attribute changes": the mutation record, the custom element
// reaction and the attribute change steps. The id, class and slot caches are
// kept in step by those change steps, and by nothing else.
//
// Subclasses (HTMLElement's reflection, the script element's attributes) use
// the public "get / set an attribute value" and "remove an attribute"
// entry points; nothing outside this file touches the list directly.
// =============================================================================

/// "element is in the HTML namespace and its node document is an HTML
/// document": when getAttribute, setAttribute, hasAttribute, removeAttribute
/// and toggleAttribute lowercase the name they are given.
fn isHtmlElementInHtmlDocument(instance: *runtime.Instance, internal: *const InternalState) bool {
    if (!internal.data.name.isHtml()) return false;
    const document = (interfaces.Node.get_ownerDocument(instance) catch null) orelse return false;
    return dom.document_internals.getDocumentType(document) == .html;
}

/// A name as an attribute lookup should see it: `qualifiedName in ASCII
/// lowercase` when the element is an HTML element in an HTML document.
/// Short names are lowercased into the caller's buffer.
const LookupName = struct {
    slice: []const u8,
    owned: ?[]u8 = null,

    fn deinit(self: LookupName, allocator: std.mem.Allocator) void {
        if (self.owned) |owned| allocator.free(owned);
    }
};

fn lookupName(instance: *runtime.Instance, internal: *const InternalState, name: []const u8, buffer: []u8) !LookupName {
    // A name with no ASCII upper alpha is its own lowercase - the case for
    // every name the HTML parser produces - so skip the document check.
    const has_upper = for (name) |c| {
        if (std.ascii.isUpper(c)) break true;
    } else false;
    if (!has_upper or !isHtmlElementInHtmlDocument(instance, internal)) return .{ .slice = name };

    if (name.len <= buffer.len) return .{ .slice = std.ascii.lowerString(buffer[0..name.len], name) };
    const owned = try std.ascii.allocLowerString(runtime.allocatorOf(instance), name);
    return .{ .slice = owned, .owned = owned };
}

/// DOM "handle attribute changes" for an attribute - identified by its
/// namespace and local name - with this element, oldValue and newValue.
///
/// Spec: https://dom.spec.whatwg.org/#handle-attribute-changes
fn handleAttributeChanges(
    instance: *runtime.Instance,
    namespace: ?[]const u8,
    /// The attribute's namespace prefix: only CDP's attribute events read it
    /// (the qualified name Blink reports).
    prefix: ?[]const u8,
    local_name: []const u8,
    old_value: ?[]const u8,
    new_value: ?[]const u8,
) void {
    // Collections filter on any attribute: the node document's DOM tree
    // version moves (Blink's InvalidateNodeListCaches on attribute change).
    dom.refcount.attributeChanged(instance);
    // Used style resources are reconsidered at the next rendering turn.
    // Names are filtered before values; no style resolution occurs here.
    dom.style.engine.resource_loading.attributeChanged(instance, local_name, new_value, namespace);
    // The style invalidation (dom.style invalidation.zig): a class, id,
    // style, data-* or aria-* change invalidates the styles it reaches and
    // leaves the rest cached; any other keeps the tree version's move, which
    // makes every style of the document stale. And CSS Transitions: a style
    // attribute that declares one opens its document's step-16 style update.
    dom.style.engine.attributeChanged(instance, local_name, old_value, new_value, namespace);

    // Step 1: "Queue a mutation record of "attributes" for element with
    // attribute's local name, attribute's namespace, oldValue, « », « »,
    // null, and null." The record copies what it keeps. A failure to queue
    // one must not skip the change steps below - the attribute has already
    // changed, and its caches must follow.
    dom.mutation_observer_algorithms.queueAttributeMutationRecord(instance, local_name, namespace, old_value) catch |err| {
        std.log.scoped(.element).warn("attributes mutation record not queued: {}", .{err});
    };

    // Step 2: "If element is custom, then enqueue a custom element callback
    // reaction with element, callback name "attributeChangedCallback", and
    // « attribute's local name, oldValue, newValue, attribute's namespace »."
    if (getInternal(instance)) |internal| {
        if (internal.bits().customElementState() == .custom) dom.custom_elements.enqueueCallback(instance, .attribute_changed, .{
            .attribute_changed = .{ .local_name = local_name, .old_value = old_value, .new_value = new_value, .namespace = namespace },
        });
    }

    // Step 3: "Run the attribute change steps with element, attribute's local
    // name, oldValue, newValue, and attribute's namespace."
    attributeChangeSteps(instance, local_name, old_value, new_value, namespace);
    // SVG 2 5.5.1: "all mutations to the referenced document subtree are
    // reflected in the shadow tree" (Blink SVGElement::InvalidateInstances);
    // one load of the document's rare data when it has no use tree.
    dom.svg_use_shadow.attributeChanged(instance, local_name, namespace);
    // HTML 4.10.18.3 / 4.10.19.5: form, id and disabled can change a
    // form-associated custom element's owner or disabled state.
    if (namespace == null and (std.mem.eql(u8, local_name, "form") or std.mem.eql(u8, local_name, "id") or std.mem.eql(u8, local_name, "disabled"))) {
        dom.custom_elements.formAttributeChanged(instance, local_name, old_value, new_value);
    }

    // CDP's DOM agents (dom.inspector_probes; one load while none is
    // enabled): Blink's probe::DidModifyDOMAttr / DidRemoveDOMAttr after
    // Element::AttributeChanged, and for a styled element's style attribute
    // its DidInvalidateStyleAttr (StyleAttributeChanged).
    if (dom.inspector_probes.active()) {
        const styled = if (getInternal(instance)) |internal| isStyledNamespace(internal.data.name.namespace_uri) else false;
        const cssom_update = styled and namespace == null and std.mem.eql(u8, local_name, "style") and dom.style.inline_style.updatingStyleAttribute(instance);
        dom.inspector_probes.attributeChanged(instance, namespace, prefix, local_name, old_value, new_value, styled, cssom_update);
    }
}

/// Blink's IsStyledElement: an HTML, SVG or MathML element - the elements
/// whose style attribute is their inline style.
fn isStyledNamespace(namespace: ?[]const u8) bool {
    const ns = namespace orelse return false;
    return std.mem.eql(u8, ns, "http://www.w3.org/1999/xhtml") or
        std.mem.eql(u8, ns, "http://www.w3.org/2000/svg") or
        std.mem.eql(u8, ns, "http://www.w3.org/1998/Math/MathML");
}

/// The attribute change steps this engine defines, in one place.
///
/// Spec: https://dom.spec.whatwg.org/#concept-element-attributes-change-ext
///
/// The image step can run script - it fetches and fires load or error
/// synchronously - so it goes last, after every step that reads the name and
/// value it was handed.
fn attributeChangeSteps(
    instance: *runtime.Instance,
    local_name: []const u8,
    old_value: ?[]const u8,
    value: ?[]const u8,
    namespace: ?[]const u8,
) void {
    const internal = getInternal(instance) orelse return;
    // DOM "handle attribute changes" step 3 runs the attribute change steps
    // with the attribute's namespace, and the element types' own steps that
    // take a namespaced attribute see it: SVG's URL references, href or
    // xlink:href (SVG 2 16.1.2; Blink SVGURIReference::IsKnownAttribute -
    // SVGAnimatedHref's href in either namespace - and WebKit's
    // SVGURIReference::isKnownAttribute; Gecko SVGImageElement::AfterSetAttr
    // takes kNameSpaceID_None or kNameSpaceID_XLink). The steps between here
    // and them are for attributes in no namespace.
    if (namespace != null) return namespacedAttributeChangeSteps(instance, internal, local_name, old_value, value, namespace);

    if (rare_data.get(internal.rareHolder().*, .references)) |refs| refs.attributeChanged(runtime.allocatorOf(instance), local_name);

    // DOM §4.9: "If localName is id, namespace is null, and value is null or
    // the empty string, then unset element's ID. Otherwise, if localName is
    // id, namespace is null, then set element's ID to value." The ID and the
    // classes are READ from the list through the two indices its header
    // keeps (lane nd2 N3: ElementData.idValue / classValue), which the
    // list's own append and remove re-derive - so they already say the new
    // value here, and nothing is left to set. Blink's ElementData keeps
    // `id_for_style_resolution_` and `class_names_` beside its attributes,
    // updated by Element::AttributeChanged.
    if (std.mem.eql(u8, local_name, "id")) {
        // domindex1: the element's tree scope's maps follow its ID - out
        // under the old one, in under the new one (Blink Element::UpdateId,
        // WebKit Element::updateId). The old ID is the attribute's old value
        // (the list already reads the new one). An unchanged value changes
        // nothing (and keeps a known order).
        //
        // From the list write to here - the refcount, resource-loading and
        // style steps, the mutation record, the custom element reaction and
        // the element references above - `idValue()` already reads the new
        // ID while the tree scope's maps still hold the element under the
        // old one. None of those steps reads the maps (appendix-nd2.md F8);
        // a step added there that asks getElementById must be given the old
        // ID, or it finds nothing where the maps expect the element and
        // degrades them.
        if (!sameAttributeValue(old_value, value)) {
            const change = dom.tree_ordered_map.beginChange(instance, attrsOf(instance, internal), .{ .id_was = old_value orelse "" });
            dom.tree_ordered_map.endChange(attrsOf(instance, internal), change);
        }
    } else if (std.mem.eql(u8, local_name, "name")) {
        // domindex1: and its name attribute, which names embed, form,
        // iframe, img and object elements (Blink Element::UpdateName, WebKit
        // Element::updateName) - an img's ID too, while the name is
        // non-empty.
        if (!sameAttributeValue(old_value, value)) {
            dom.tree_ordered_map.endChange(attrsOf(instance, internal), dom.tree_ordered_map.beginChange(instance, attrsOf(instance, internal), .{ .was = old_value orelse "" }));
        }
    } else if (std.mem.eql(u8, local_name, "slot")) {
        // DOM 4.2.2.2: the slottable's name follows its slot attribute - it
        // is read from it (`slotName`) - and a changed name re-assigns it.
        dom.shadow_dom_algorithms.slottableNameChanged(instance, old_value, value);
    }

    // HTML §8.1.8.1: event handler content attributes.
    eventHandlerAttributeChangeSteps(instance, local_name, value);

    // HTML 3.2.6.5: the style attribute.
    if (std.mem.eql(u8, local_name, "style")) styleAttributeChangeSteps(instance, internal, value);

    // The steps the element's own type defines (an iframe's src and srcdoc),
    // which its impl installs (dom.attribute_change_steps) - for an HTML
    // element only, as the hook's contract says: its steps are keyed by HTML
    // local name, and a foreign element named "iframe" or "script" is no
    // HTMLIFrameElement or HTMLScriptElement (createElementNS(other, "iframe")
    // ran the iframe's steps on a plain Element, whose state they read as an
    // iframe's - a wild pointer).
    const own_name = internal.data.name;
    const element_namespace = own_name.namespace_uri orelse return;
    dom.attribute_change_steps.runForAttribute(instance, element_namespace, local_name, old_value, value, namespace);
    if (own_name.namespace == .svg) {
        // An SVG element type's own steps (the animation elements' timing
        // attributes: dom.smil.document_animations).
        dom.attribute_change_steps.runSvg(instance, own_name.local_name, local_name, old_value, value, namespace);
        return;
    }
    if (!own_name.isHtml()) return;
    dom.attribute_change_steps.run(instance, own_name.local_name, local_name, old_value, value, namespace);
}

/// The attribute change steps for an attribute in a namespace: the steps
/// installed per attribute (each checks the namespace it takes:
/// svg_resources' href, SVGScriptElement's href, document_animations' href
/// through runSvg; the nonce, media, id, poster, loading and popover steps
/// return for any namespace) and an SVG element type's own steps
/// (SVGFEImageElement's xlink:href). The HTML element types' steps (`run`)
/// are all "if namespace is null" steps in HTML, keyed by local name alone,
/// so a namespaced attribute does not reach them.
fn namespacedAttributeChangeSteps(
    instance: *runtime.Instance,
    internal: *InternalState,
    local_name: []const u8,
    old_value: ?[]const u8,
    value: ?[]const u8,
    namespace: ?[]const u8,
) void {
    const own_name = internal.data.name;
    const element_namespace = own_name.namespace_uri orelse return;
    dom.attribute_change_steps.runForAttribute(instance, element_namespace, local_name, old_value, value, namespace);
    if (own_name.namespace == .svg) dom.attribute_change_steps.runSvg(instance, own_name.local_name, local_name, old_value, value, namespace);
}

/// Whether an attribute change left its value as it was (both absent, or
/// equal strings).
fn sameAttributeValue(old_value: ?[]const u8, value: ?[]const u8) bool {
    const old = old_value orelse return value == null;
    const new = value orelse return false;
    return std.mem.eql(u8, old, new);
}

/// DOM "change an attribute" - the one at `index` - to `value`.
///
/// Spec: https://dom.spec.whatwg.org/#concept-element-attributes-change
fn changeAttribute(instance: *runtime.Instance, internal: *InternalState, index: usize, value: []const u8) !void {
    if (index >= internal.data.getAttributeCount()) return error.InvalidStateError;
    const scope = runtime.BrowserScope.ofInstance(instance);
    const new_value = try dom.attribute_values.intern(scope, value);
    errdefer dom.attribute_values.release(scope, new_value);

    // Step 1: "Let oldValue be attribute's value." Step 2: "Set attribute's
    // value to value." The list takes the new value's reference and hands
    // back the old one's, which this step keeps until the change steps below
    // have read it - and re-derived the ID and classes from the list. A
    // shared list is copied first (dom.element_data.ElementData.writable).
    const old_value = try internal.data.setValueAt(scope, index, new_value);
    defer dom.attribute_values.release(scope, old_value);
    // The attribute's name and new value are HELD across the change steps,
    // which can run script that changes or removes this attribute (the image
    // step fetches and fires load or error synchronously): their records -
    // the bytes the steps are handed - live until the steps are done. Blink
    // and WebKit pass the steps AtomStrings the call keeps a reference to.
    const held = dom.element_data.Hold.take(scope, .{ .name = internal.data.storedAt(index).?.name, .value = new_value });
    defer held.end();
    const tables = AttributeTables.of(scope);
    const name = tables.name(held.entry.name);

    // Step 3: "Handle attribute changes for attribute with attribute's
    // element, oldValue, and value."
    handleAttributeChanges(instance, name.namespace_uri, name.prefix, name.local_name, tables.value(old_value), tables.value(new_value));
}

fn optionalEql(a: ?[]const u8, b: ?[]const u8) bool {
    const x = a orelse return b == null;
    const y = b orelse return false;
    return std.mem.eql(u8, x, y);
}

/// DOM "append an attribute" to this element: its name and value interned
/// in the element's Browser (dom.attribute_names: static for a known name,
/// Blink's and WebKit's static QualifiedNames; dom.attribute_values: one
/// counted record per distinct value, their AtomStrings).
///
/// Spec: https://dom.spec.whatwg.org/#concept-element-attributes-append
fn appendAttribute(
    instance: *runtime.Instance,
    internal: *InternalState,
    namespace: ?[]const u8,
    prefix: ?[]const u8,
    local_name: []const u8,
    value: []const u8,
) !void {
    const scope = runtime.BrowserScope.ofInstance(instance);
    const name = try dom.attribute_names.intern(scope, namespace, prefix, local_name);
    errdefer dom.attribute_names.release(scope, name);
    const id = try dom.attribute_values.intern(scope, value);
    errdefer dom.attribute_values.release(scope, id);
    const entry: AttributeEntryIds = .{ .name = name, .value = id };

    // dom.heading_offsets: the node document has seen a headingoffset or
    // headingreset attribute (one static-id compare).
    if (dom.heading_offsets.names(name)) noteHeadingOffset(instance);

    // Step 1: "Append attribute to element's attribute list." The list may
    // move: it holds ids, and a view's bytes are its records'.
    try internal.data.appendAttribute(scope, entry);

    // Steps 2 and 3 set the attribute's element and node document: this list
    // stores the attribute's data, and an Attr node made for it takes both
    // from the element when it is created.

    // HELD across the change steps (they can run script: changeAttribute).
    const held = dom.element_data.Hold.take(scope, entry);
    defer held.end();
    const tables = AttributeTables.of(scope);
    const record = tables.name(name);

    // Step 4: "Handle attribute changes for attribute with element, null, and
    // attribute's value."
    handleAttributeChanges(instance, record.namespace_uri, record.prefix, record.local_name, null, tables.value(id));
}

/// DOM "remove an attribute" - the one at `index`.
///
/// Spec: https://dom.spec.whatwg.org/#concept-element-attributes-remove
fn removeAttributeAt(instance: *runtime.Instance, internal: *InternalState, index: usize) error{OutOfMemory}!void {
    const scope = runtime.BrowserScope.ofInstance(instance);
    // Steps 1 and 2: "Let element be attribute's element. Remove attribute
    // from element's attribute list." The removed entry's references - its
    // name's and its value's - are this step's until the changes below have
    // read them (they can run script). A shared list is copied first, which
    // can fail (out of memory): then nothing is removed.
    const entry = try internal.data.takeAttributeAt(scope, index);
    defer ElementData.releaseEntry(scope, entry);
    const tables = AttributeTables.of(scope);
    const name = tables.name(entry.name);
    const value = tables.value(entry.value);

    // Step 3: "Set attribute's element to null." - its Attr node, if script
    // has one, keeps the value it had here.
    detachAttrNode(runtime.allocatorOf(instance), instance, internal, name, value);

    // Step 4: "Handle attribute changes for attribute with element,
    // attribute's value, and null."
    handleAttributeChanges(instance, name.namespace_uri, name.prefix, name.local_name, value, null);
}

/// DOM "set an attribute value": the setter steps of every reflected string
/// attribute, and of the internal callers that set a content attribute -
/// those outside this file through `dom.element_attributes.set`.
///
/// Spec: https://dom.spec.whatwg.org/#concept-element-attributes-set-value
fn setAttributeValue(
    instance: *runtime.Instance,
    local_name: []const u8,
    value: []const u8,
    prefix: ?[]const u8,
    namespace: ?[]const u8,
) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: "Let attribute be the result of getting an attribute given
    // namespace, localName, and element."
    const index = attrsOf(instance, internal).indexOfAttribute(namespace, local_name) orelse {
        // Step 2: "If attribute is null, create an attribute whose namespace
        // is namespace, namespace prefix is prefix, local name is localName,
        // value is value, and node document is element's node document, then
        // append this attribute to element, and then return."
        return appendAttribute(instance, internal, namespace, prefix, local_name, value);
    };

    // Step 3: "Change attribute to value."
    return changeAttribute(instance, internal, index, value);
}

/// DOM "remove an attribute by namespace and local name" - from outside this
/// file, `dom.element_attributes.remove`.
///
/// Spec: https://dom.spec.whatwg.org/#concept-element-attributes-remove-by-namespace
fn removeAttributeByNamespaceAndLocalName(instance: *runtime.Instance, namespace: ?[]const u8, local_name: []const u8) void {
    const internal = getInternal(instance) orelse return;
    // Step 1: "Let attr be the result of getting an attribute given
    // namespace, localName, and element." (Getting one maps "" to null.)
    const ns: ?[]const u8 = if (namespace) |n| (if (n.len == 0) null else n) else null;
    // Step 2: "If attr is non-null, then remove attr."
    const index = attrsOf(instance, internal).indexOfAttribute(ns, local_name) orelse return;
    // This step has no failure: out of memory copying a shared list, the
    // attribute stays (logged).
    removeAttributeAt(instance, internal, index) catch |err| std.log.scoped(.element).warn("attribute {s} not removed: {}", .{ local_name, err });
}

/// DOM "remove an attribute by name": the first attribute whose qualified
/// name is `qualified_name`, after lowercasing for an HTML element in an HTML
/// document.
///
/// Spec: https://dom.spec.whatwg.org/#concept-element-attributes-remove-by-name
fn removeAttributeByName(instance: *runtime.Instance, qualified_name: []const u8) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    var buffer: [64]u8 = undefined;
    const name = try lookupName(instance, internal, qualified_name, &buffer);
    defer name.deinit(runtime.allocatorOf(instance));
    // Step 1: "Let attr be the result of getting an attribute given
    // qualifiedName and element."
    // Step 2: "If attr is non-null, then remove attr."
    const index = attrsOf(instance, internal).indexOfQualifiedName(name.slice) orelse return;
    try removeAttributeAt(instance, internal, index);
}

/// `dom.node_creation.setElementNames` / `setElementQualifiedNames`: DOM
/// "create an element" setting the element's namespace, namespace prefix and
/// local name, unvalidated.
fn setNamesHook(element: *runtime.Instance, namespace: ?[]const u8, prefix: ?[]const u8, local_name: []const u8) dom.node_creation.Error!void {
    return setNames(element, namespace, prefix, local_name);
}

/// `dom.element_attributes.at`: the list read in place.
fn attributeAtHook(element: *runtime.Instance, index: usize) ?dom.element_attributes.Attribute {
    const internal = getInternal(element) orelse return null;
    const entry = attrsOf(element, internal).attributeAt(index) orelse return null;
    return .{
        .namespace = entry.namespace_uri,
        .prefix = entry.prefix,
        .local_name = entry.local_name,
        .value = entry.value,
    };
}

/// Attribute changes for the attributes just set by the parser or a clone:
/// "handle attribute changes" for each of `entries`, in order, with a null
/// old value. Each entry's records are HELD from before the first step to
/// the end of its own (the steps can run script that changes the list).
fn handleSetAttributes(instance: *runtime.Instance, internal: *InternalState, scope: *runtime.BrowserScope, entries: []const AttributeEntryIds, by_cloning: bool) void {
    for (entries) |entry| ElementData.retainEntry(scope, entry);
    const tables = AttributeTables.of(scope);
    for (entries) |entry| {
        defer ElementData.releaseEntry(scope, entry);
        const record = tables.name(entry.name);
        // A style attribute a clone copies skips its CSP check (see
        // styleAttributeChangeSteps).
        internal.bits().appending_clone = by_cloning and record.namespace_uri == null and std.mem.eql(u8, record.local_name, "style");
        defer internal.bits().appending_clone = false;
        handleAttributeChanges(instance, record.namespace_uri, record.prefix, record.local_name, null, tables.value(entry.value));
    }
}

/// `dom.element_attributes.setParsed`: HTML "create an element for a
/// token"'s "Append each attribute in the given token to element", at once:
/// the ids interned, the list taken from the parser's `cache` (shared with
/// the parse's elements whose set is equal), then "handle attribute changes"
/// for each attribute in order - Blink's Element::ParserSetAttributes and
/// WebKit's Element::parserSetAttributes, whose change steps also see the
/// whole token's list.
fn setParsedAttributesHook(element: *runtime.Instance, attributes: []const dom.element_attributes.Attribute, cache: ?*dom.element_attributes.SharingCache) dom.element_attributes.Error!void {
    const internal = getInternal(element) orelse return error.InvalidStateError;
    if (attributes.len == 0) return;
    // An element that already has attributes takes the token's one by one:
    // "Append each attribute in the given token to element" exactly as
    // written (and as main did). It has them when script ran inside "create
    // an element": a customized built-in is upgraded synchronously there, so
    // its constructor's setAttribute comes before this step (custom-elements/
    // customized-built-in-constructor-exceptions.html, "Make sure customized
    // <input> element that sets attributes doesnt crash"). Blink takes the
    // same two paths, read in source 2026-11-11: HTMLConstructionSite::
    // CreateElement, under `will_execute_script = definition &&
    // !is_parsing_fragment_`, loops `element->setAttribute(attribute.
    // GetName(), attribute.Value())` - "We don't use setAttributes here
    // because the custom element constructor may have manipulated
    // attributes." - and calls SetAttributes(element, token) otherwise. Blink
    // SETS where the spec and this append: they differ only for a name the
    // constructor also set, which is main's behaviour and not this step's to
    // change.
    if (internal.data.getAttributeCount() != 0) {
        for (attributes) |attribute| {
            try appendAttribute(element, internal, attribute.namespace, attribute.prefix, attribute.local_name, attribute.value);
        }
        return;
    }
    const scope = runtime.BrowserScope.ofInstance(element);
    var stack: [16]AttributeEntryIds = undefined;
    const on_heap = attributes.len > stack.len;
    const entries = if (on_heap) try scope.allocator.alloc(AttributeEntryIds, attributes.len) else stack[0..attributes.len];
    defer if (on_heap) scope.allocator.free(entries);
    var made: usize = 0;
    errdefer for (entries[0..made]) |entry| ElementData.releaseEntry(scope, entry);
    var heading_offset = false;
    for (attributes, entries) |attribute, *entry| {
        const name = try dom.attribute_names.intern(scope, attribute.namespace, attribute.prefix, attribute.local_name);
        const value = dom.attribute_values.intern(scope, attribute.value) catch |err| {
            dom.attribute_names.release(scope, name);
            return err;
        };
        entry.* = .{ .name = name, .value = value };
        made += 1;
        heading_offset = heading_offset or dom.heading_offsets.names(name);
    }
    if (heading_offset) noteHeadingOffset(element);
    try internal.data.adoptEntries(scope, entries, cache);
    made = 0;
    handleSetAttributes(element, internal, scope, entries, false);
}

/// `dom.element_attributes.cloneFrom`: DOM "clone a single node" step 3 -
/// `copy`'s list is `node`'s, shared (dom.element_data.ElementData.
/// shareFrom: Blink's Element::CloneAttributesFrom, WebKit's Element::
/// cloneAttributesFromElement), then "handle attribute changes" for each
/// attribute as a copied one.
fn cloneAttributesHook(copy: *runtime.Instance, node: *runtime.Instance) dom.element_attributes.Error!void {
    const internal = getInternal(copy) orelse return error.InvalidStateError;
    const source = getInternal(node) orelse return error.InvalidStateError;
    if (internal.data.getAttributeCount() != 0) return error.InvalidStateError;
    const scope = runtime.BrowserScope.ofInstance(copy);
    try internal.data.shareFrom(scope, &source.data);
    const count = internal.data.getAttributeCount();
    if (count == 0) return;
    var stack: [16]AttributeEntryIds = undefined;
    const on_heap = count > stack.len;
    const entries = if (on_heap) try scope.allocator.alloc(AttributeEntryIds, count) else stack[0..count];
    defer if (on_heap) scope.allocator.free(entries);
    var heading_offset = false;
    for (entries, 0..) |*entry, i| {
        entry.* = internal.data.storedAt(i).?;
        heading_offset = heading_offset or dom.heading_offsets.names(entry.name);
    }
    // dom.heading_offsets: the copy's node document - another document's,
    // for importNode - has seen the attribute now.
    if (heading_offset) noteHeadingOffset(copy);
    handleSetAttributes(copy, internal, scope, entries, true);
}

/// dom.heading_offsets.note for `element`'s node document (its NodeBase): it
/// has an element with a headingoffset or headingreset attribute: a bit set in
/// place, which cannot fail.
fn noteHeadingOffset(element: *runtime.Instance) void {
    const base = dom.instance_bridge.getNodeBase(element) orelse return;
    const document = base.documentBase() orelse return;
    dom.heading_offsets.note(document);
}

/// `dom.element_attributes.count`.
fn attributeCountHook(element: *runtime.Instance) usize {
    const internal = getInternal(element) orelse return 0;
    return internal.data.getAttributeCount();
}

/// `dom.element_attributes.append`: "append an attribute" with exactly the
/// fields given.
fn appendAttributeHook(element: *runtime.Instance, attribute: dom.element_attributes.Attribute) dom.element_attributes.Error!void {
    const internal = getInternal(element) orelse return error.InvalidStateError;
    // A style attribute a clone copies skips its CSP check (see
    // styleAttributeChangeSteps). Cleared however the append ends, so an
    // error or a later change cannot see it.
    internal.bits().appending_clone = attribute.by_cloning and attribute.namespace == null and std.mem.eql(u8, attribute.local_name, "style");
    defer internal.bits().appending_clone = false;
    return appendAttribute(element, internal, attribute.namespace, attribute.prefix, attribute.local_name, attribute.value);
}

/// `dom.element_attributes.change`: an Attr node's "set an existing attribute
/// value" for an attribute that has an element.
fn changeAttributeHook(element: *runtime.Instance, namespace: ?[]const u8, local_name: []const u8, value: []const u8) dom.element_attributes.Error!void {
    const internal = getInternal(element) orelse return error.InvalidStateError;
    const index = attrsOf(element, internal).indexOfAttribute(namespace, local_name) orelse return error.InvalidStateError;
    changeAttribute(element, internal, index, value) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => error.InvalidStateError,
    };
}

/// `dom.element_attributes.set`: "set an attribute value".
fn setAttributeHook(element: *runtime.Instance, local_name: []const u8, value: []const u8, prefix: ?[]const u8, namespace: ?[]const u8) dom.element_attributes.Error!void {
    setAttributeValue(element, local_name, value, prefix, namespace) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => error.InvalidStateError,
    };
}

/// `dom.element_attributes.remove`: "remove an attribute by namespace and
/// local name".
fn removeAttributeHook(element: *runtime.Instance, namespace: ?[]const u8, local_name: []const u8) void {
    removeAttributeByNamespaceAndLocalName(element, namespace, local_name);
}

/// `dom.element_data.of`: this element's attribute list, ID, classes and
/// qualified name, in its own state.
fn dataOf(element: *runtime.Instance) ?*ElementData {
    const internal = getInternal(element) orelse return null;
    return &internal.data;
}

/// `dom.element_attributes.nodeAt`: NamedNodeMap's item(index).
fn attrNodeAtHook(element: *runtime.Instance, index: usize) dom.element_attributes.Error!?*runtime.Instance {
    const internal = getInternal(element) orelse return null;
    if (index >= internal.data.getAttributeCount()) return null;
    return ensureAttrNode(element, internal, index) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => error.InvalidStateError,
    };
}

/// `dom.element_attributes.existingNodeAt`: the Attr node made for the
/// attribute at `index`, if one was and it is still alive; never makes one.
fn existingAttrNodeAtHook(element: *runtime.Instance, index: usize) ?*runtime.Instance {
    const internal = getInternal(element) orelse return null;
    const name = attrsOf(element, internal).nameAt(index) orelse return null;
    const list = attrNodesOf(internal) orelse return null;
    const link = list.get(name) orelse return null;
    return if (link.isLive()) link.instance else null;
}

// Note: matches(), closest(), and webkitMatchesSelector() match through
// dom.selector_matching, which querySelector() shares.

// =============================================================================
// Insert Adjacent Algorithm (DOM §4.10.7)
// =============================================================================

/// DOM insert adjacent, shared by insertAdjacentElement and insertAdjacentText.
/// https://dom.spec.whatwg.org/#insert-adjacent
fn insertAdjacent(element: *runtime.Instance, where: []const u8, node: *runtime.Instance) anyerror!?*runtime.Instance {
    // Each case returns pre-insert's result, including its hierarchy errors.
    if (std.ascii.eqlIgnoreCase(where, "beforebegin")) {
        // Step 1: before element in its parent, or null without a parent.
        const parent = (try interfaces.Node.get_parentNode(element)) orelse return null;
        return try interfaces.Node.call_insertBefore(parent, node, element);
    } else if (std.ascii.eqlIgnoreCase(where, "afterbegin")) {
        // Step 2: before element's first child.
        return try interfaces.Node.call_insertBefore(element, node, try interfaces.Node.get_firstChild(element));
    } else if (std.ascii.eqlIgnoreCase(where, "beforeend")) {
        // Step 3: before null in element.
        return try interfaces.Node.call_insertBefore(element, node, null);
    } else if (std.ascii.eqlIgnoreCase(where, "afterend")) {
        // Step 4: before the next sibling, or null without a parent.
        const parent = (try interfaces.Node.get_parentNode(element)) orelse return null;
        return try interfaces.Node.call_insertBefore(parent, node, try interfaces.Node.get_nextSibling(element));
    }
    // Step 5: any other position is invalid.
    return error.SyntaxError;
}

// =============================================================================
// ARIA Attribute Helpers
// =============================================================================

/// Get an ARIA attribute value. The ARIA attributes reflect as nullable
/// DOMStrings: "If attr is null, then return null."
/// Spec: https://html.spec.whatwg.org/multipage/common-dom-interfaces.html#reflecting-content-attributes-in-idl-attributes
fn getAriaAttribute(instance: *runtime.Instance, aria_name: []const u8) ?runtime.DOMString {
    const internal = getInternal(instance) orelse return null;
    const entry = attrsOf(instance, internal).findAttribute(null, aria_name) orelse return null;
    return runtime.DOMString.initInterned(entry.value);
}

/// Set an ARIA attribute value: a null value removes the attribute, anything
/// else sets it - the setter steps of a reflected nullable DOMString.
fn setAriaAttribute(instance: *runtime.Instance, aria_name: []const u8, value: ?runtime.DOMString) ImplError!void {
    if (value) |v| {
        setAttributeValue(instance, aria_name, v.asSlice(), null, null) catch |err| return switch (err) {
            error.OutOfMemory => error.OutOfMemory,
            else => error.InvalidStateError,
        };
    } else {
        removeAttributeByNamespaceAndLocalName(instance, null, aria_name);
    }
}

/// Setter for innerHTML
/// DOM Parsing §3.2 - Sets the element's inner HTML
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#the-innerhtml-property
///
/// Steps:
/// 1. Parse the string using the HTML fragment parsing algorithm
/// 2. Remove all children from this element
/// 3. Append parsed nodes to this element
///
/// HTML Standard - Sets the innerHTML of this element
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#the-innerhtml-property
///
/// Steps:
/// 1. Let context element be this (the element)
/// 2. Parse the string using the HTML fragment parsing algorithm with context
/// 3. Replace all children of context with the parsed nodes
pub fn set_innerHTML(instance: *runtime.Instance, value: typedefs.TrustedHTMLOrDOMString) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Step 1: "Let compliantString be the result of invoking the get trusted
    // type compliant string algorithm with TrustedHTML, this's relevant
    // global object, the given value, "Element innerHTML", and "script"."
    // HTML 8.5.5: (compliantString, compliantOptions), with a new
    // SetHTMLUnsafeOptions, this's node document's type, and false.
    var compliant = try @import("html").parser_options.legacyCompliantInput(runtime.allocatorOf(instance), instance, dom.trusted_types.inputFrom(value), "Element innerHTML");
    defer compliant.deinit(runtime.allocatorOf(instance));
    const html_string: []const u8 = compliant.html;

    const target = try dom.template_contents.insertionTarget(instance);
    const element_base = dom.instance_bridge.getNodeBase(target) orelse return error.InvalidStateError;

    // HTML fragment parsing steps 18 and 21 still create head/body for an
    // HTML html-element context at EOF. Keep the empty-fragment shortcut
    // only for other contexts (as Blink's SetInnerHTMLInternal does).
    if (html_string.len == 0 and compliant.options == null and
        !(internal.data.name.is(.html, "html") and isHtmlElementInHtmlDocument(instance, internal)))
    {
        try dom.mutation.replaceAll(@as(?*dom.NodeBase, null), element_base);
        return;
    }

    // Step 1: "Let fragment be the result of invoking the fragment parsing
    // algorithm steps with context and compliantString."
    const fragment = @import("html").html_insertion.legacyParse(instance, html_string, if (compliant.options) |*options| options else null) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        // The XML fragment parsing algorithm's step 7.
        error.SyntaxError => return error.SyntaxError,
        else => return error.NotSupportedError,
    };

    // The fragment is empty once its children have moved.
    defer dom.node_creation.destroyUninserted(fragment);
    const fragment_base = dom.instance_bridge.getNodeBase(@ptrCast(fragment)) orelse return error.InvalidStateError;

    // Step 2: "If context is a template element, then set context to the
    // template element's template contents."
    // The target above also handles replacement by an empty fragment.

    // Step 3: "Replace all with fragment within context." One tree mutation
    // record for the whole change; removing each child and moving each
    // parsed node one at a time queued a record apiece.
    try dom.mutation.replaceAll(@as(?*dom.NodeBase, fragment_base), element_base);
}

/// Setter for outerHTML
/// HTML §8.5.5 - Replaces the element with a parsed fragment.
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#the-outerhtml-property
pub fn set_outerHTML(instance: *runtime.Instance, value: typedefs.TrustedHTMLOrDOMString) anyerror!void {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    // HTML outerHTML setter step 1: "Let compliantString be the result of
    // invoking the get trusted type compliant string algorithm with
    // TrustedHTML, this's relevant global object, the given value, "Element
    // outerHTML", and "script"."
    var compliant = try @import("html").parser_options.legacyCompliantInput(runtime.allocatorOf(instance), instance, dom.trusted_types.inputFrom(value), "Element outerHTML");
    defer compliant.deinit(runtime.allocatorOf(instance));

    // Steps 2–4: only a detached element is a no-op; a Document parent is
    // specifically NoModificationAllowedError, not HierarchyRequestError.
    const parent = (try interfaces.Node.get_parentNode(instance)) orelse return;
    const parent_type = try interfaces.Node.get_nodeType(parent);
    if (parent_type == interfaces.Node.get_DOCUMENT_NODE()) {
        return error.NoModificationAllowedError;
    }

    // Step 5: a fragment is not a parsing context element. Create the
    // specified HTML body in this's node document, then reclaim it when the
    // parse finishes (Gecko Element::SetOuterHTML uses the same context).
    var temporary_body: ?*runtime.Instance = null;
    defer if (temporary_body) |body| dom.node_creation.destroyUninserted(body);
    const context = if (parent_type == interfaces.Node.get_DOCUMENT_FRAGMENT_NODE()) blk: {
        const document = (try interfaces.Node.get_ownerDocument(instance)) orelse return error.InvalidStateError;
        const body = try interfaces.Document.call_createElementNS(
            document,
            runtime.DOMString.initInterned("http://www.w3.org/1999/xhtml"),
            runtime.DOMString.initInterned("body"),
            .notPassed(),
        );
        temporary_body = body;
        break :blk body;
    } else parent;

    // Step 6: parse with the adjusted parent as context.
    const fragment = @import("html").html_insertion.legacyParse(context, compliant.html, if (compliant.options) |*options| options else null) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        // The XML fragment parsing algorithm's step 7.
        error.SyntaxError => return error.SyntaxError,
        else => return error.NotSupportedError,
    };
    defer dom.node_creation.destroyUninserted(fragment);

    // Step 7: one replacement, including its single child-list mutation
    // record. Use this's actual parent after parsing, not the fictional body.
    const actual_parent = (try interfaces.Node.get_parentNode(instance)) orelse return error.NotFoundError;
    _ = try interfaces.Node.call_replaceChild(actual_parent, fragment, instance);
}

/// Setter for scrollTop
/// CSSOM View §3.1 - Sets scroll position from top
/// No-op for non-rendered elements (no layout engine)
pub fn set_scrollTop(instance: *runtime.Instance, value: f64) anyerror!void {
    _ = instance;
    _ = value;
    // No-op - would require layout engine to scroll
}

/// Setter for scrollLeft
/// CSSOM View §3.1 - Sets scroll position from left
/// No-op for non-rendered elements (no layout engine)
pub fn set_scrollLeft(instance: *runtime.Instance, value: f64) anyerror!void {
    _ = instance;
    _ = value;
    // No-op - would require layout engine to scroll
}

/// Operation: getAttributeNS
/// DOM §4.8 - Returns the value of the attribute with the given namespace and local name
/// Spec: https://dom.spec.whatwg.org/#dom-element-getattributens
pub fn call_getAttributeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!?runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Step 1: "Let attr be the result of getting an attribute given
    // namespace, localName, and this." Getting one maps "" to null.
    const ns: ?[]const u8 = if (namespace) |n| (if (n.len() == 0) null else n.asSlice()) else null;
    // Step 2: "If attr is null, return null."
    const value = attrsOf(instance, internal).findValue(ns, localName.asSlice()) orelse return null;
    // Step 3: "Return attr's value."
    return runtime.DOMString.initInterned(value);
}

/// Operation: getAttribute
/// Spec: https://dom.spec.whatwg.org/#dom-element-getattribute
pub fn call_getAttribute(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!?runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Step 1: "Let attr be the result of getting an attribute given
    // qualifiedName and this": the first attribute whose qualified name is
    // qualifiedName, lowercased for an HTML element in an HTML document.
    var buffer: [64]u8 = undefined;
    const name = try lookupName(instance, internal, qualifiedName.asSlice(), &buffer);
    defer name.deinit(runtime.allocatorOf(instance));
    // Step 2: "If attr is null, return null."
    const attributes = attrsOf(instance, internal);
    const index = attributes.indexOfQualifiedName(name.slice) orelse return null;
    // Step 3: "Return attr's value."
    return runtime.DOMString.initInterned(attributes.valueAt(index).?);
}

/// Operation: hasAttribute
/// Spec: https://dom.spec.whatwg.org/#dom-element-hasattribute
pub fn call_hasAttribute(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!bool {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Step 1: lowercase for an HTML element in an HTML document.
    var buffer: [64]u8 = undefined;
    const name = try lookupName(instance, internal, qualifiedName.asSlice(), &buffer);
    defer name.deinit(runtime.allocatorOf(instance));
    // Step 2: "Return true if this has an attribute whose qualified name is
    // qualifiedName; otherwise false."
    return attrsOf(instance, internal).indexOfQualifiedName(name.slice) != null;
}

/// Operation: matches
/// DOM §4.10.4 - Returns true if element matches the given selector
/// Spec: https://dom.spec.whatwg.org/#dom-element-matches
pub fn call_matches(instance: *runtime.Instance, selectors: runtime.DOMString) anyerror!bool {
    // The matching is dom.selector_matching's, shared with ParentNode's
    // querySelector() and querySelectorAll().
    return dom.selector_matching.matches(instance, selectors.asSlice());
}

/// Operation: releasePointerCapture (Pointer Events 4 section 8.3,
/// "Releasing pointer capture").
/// Spec: https://w3c.github.io/pointerevents/#dom-element-releasepointercapture
pub fn call_releasePointerCapture(instance: *runtime.Instance, pointerId: i32) anyerror!void {
    const pointer_capture = dom.pointer_capture;
    const document = interfaces.Node.get_ownerDocument(instance) catch null;
    const pointers = activePointersOf(document) orelse {
        // Step 1, with no traversable: only the mouse is active, and
        // nothing can have captured it (step 2).
        if (pointerId != pointer_capture.mouse_id) return error.NotFoundError;
        return;
    };
    return pointer_capture.releasePointerCapture(pointers, pointerId, instance);
}

/// Operation: computedStyleMap
/// CSS Typed OM §5.3 - Returns the element's computed style as a StylePropertyMapReadOnly
/// Spec: https://drafts.css-houdini.org/css-typed-om-1/#dom-element-computedstylemap
pub fn call_computedStyleMap(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return dom.style.typed_om.computedMap(instance);
}

/// Operation: scroll(options) - CSSOM View 6, "The scroll() method":
/// 1. "If invoked with one argument: Let options be the argument. Normalize
/// non-finite values for left and top ... if present. Let x be the value of
/// the left dictionary member of options, if present, or the element's
/// current scroll position on the x axis otherwise. Let y be [the same for
/// top]." Then `scrollElement`.
pub fn call_scroll(instance: *runtime.Instance, options: webidl.Opt(dictionaries.ScrollToOptions)) anyerror!runtime.JSValue {
    const opts: dictionaries.ScrollToOptions = if (options.wasPassed()) options.getValue() else .{ .base = .{} };
    return scrollElement(instance, normalizedOrNull(opts.left), normalizedOrNull(opts.top));
}

/// Operation: scroll(x, y) - step 2: "If invoked with two arguments: ...
/// Let x and y be the arguments, respectively. Normalize non-finite values
/// for x and y. Let the left dictionary member of options have the value x.
/// Let the top dictionary member of options have the value y."
pub fn call_scroll__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
    return scrollElement(instance, normalizeNonFinite(x), normalizeNonFinite(y));
}

/// CSSOM View "normalize non-finite values": NaN and the infinities become 0.
fn normalizeNonFinite(value: f64) f64 {
    return if (std.math.isFinite(value)) value else 0;
}

fn normalizedOrNull(value: ?f64) ?f64 {
    return if (value) |v| normalizeNonFinite(v) else null;
}

/// The scroll() method, steps 3-12, with `left`/`top` as options has them
/// (null: absent), already normalized. It returns the promise the scroll
/// resolves: Promise<ScrollResult> (w3c/csswg-drafts PR #12355, #14556).
fn scrollElement(instance: *runtime.Instance, left: ?f64, top: ?f64) !runtime.JSValue {
    // Steps 3-7: not active, no window, or the root element of a quirks-mode
    // document: "return a promise resolved with a non-interrupted scroll
    // result" - settled in a DOM manipulation task, as Chrome settles every
    // scroll promise ([ruling codegen1-5], dom.scroll_promises).
    if (viewportWindowOf(instance)) |window| {
        const document = (interfaces.Node.get_ownerDocument(instance) catch null).?;
        const root = interfaces.Document.get_documentElement(document) catch null;
        if (root == instance) {
            // Step 8: "If the element is the root element, return the
            // Promise returned by scroll() on window after the method is
            // invoked with scrollX on window as first argument and y as
            // second argument" - the spec text keeps the viewport's x, but
            // Chrome 157/158, Firefox 161 and Safari 27.0.1 all scroll the
            // viewport to options' left when it is present
            // (documentElement.scrollTo(50, 30) -> scrollX 50, scrollY 30;
            // scrollTo({left: 70}) from (20, 20) -> (70, 20):
            // tmp/probes/codegen1/pages/p5.html), so x is left, else the
            // viewport's: golden rule 2, [ruling codegen1-7].
            const x = left orelse try interfaces.Window.get_scrollX(window);
            const y = top orelse try interfaces.Window.get_scrollY(window);
            return interfaces.Window.call_scroll__1(window, x, y);
        }
        // Step 9: the body element of a quirks-mode document, not
        // potentially scrollable (`viewportWindowOf`): "return the Promise
        // returned by scroll() on window after the method is invoked with
        // options as the only argument".
        return interfaces.Window.call_scroll(window, webidl.Opt(dictionaries.ScrollToOptions).passed(.{ .base = .{}, .left = left, .top = top }));
    }
    // Step 10: "If the element does not have any associated box, the element
    // has no associated scrolling box, or the element has no overflow, return
    // a promise resolved with a non-interrupted scroll result" - Crane lays
    // nothing out, so no element has a box (a renderer answers it).
    return dom.scroll_promises.settled(instance);
}

/// Operation: getClientRects - CSSOM View 6: "1. If the element on which
/// it was invoked does not have an associated box return an empty
/// DOMRectList object and stop this algorithm. 2. If the element has an
/// associated SVG layout box return a scaled DOMRectList object containing a
/// single DOMRect object that describes the bounding box of the element as
/// defined by the SVG specification, applying the transforms that apply to
/// the element and its ancestors. 3. Return a DOMRectList object containing
/// DOMRect objects in content order, one for each box fragment, describing
/// its border area (including those with a height or width of zero)" - the
/// transforms applied, a table's caption box included, anonymous block boxes
/// replaced by their children. The list is not live.
///
/// Every box, SVG layout box and fragment is the renderer's
/// (`clientRectsOf`): steps 2 and 3 are its answer, and with no renderer no
/// element has a box, so the list is step 1's empty one.
/// Spec: https://drafts.csswg.org/cssom-view/#dom-element-getclientrects
pub fn call_getClientRects(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    // CSSOM View: update style first, as browsers do (dom.style.engine.updateStyleForRead).
    dom.style.engine.updateStyleForRead(instance);
    const allocator = instance.ctx.allocator;
    const rects = try clientRectsOf(instance, allocator);
    defer allocator.free(rects);
    // Step 1: no associated box.
    if (rects.len == 0) return interfaces.DOMRectList.init(runtime.allocatorOf(instance), instance.ctx) catch return error.OutOfMemory;
    // Steps 2-3: a DOMRect per rect the renderer gave, in content order,
    // the list keeping each (dom.rect_lists: traced entries, GitHub #309).
    if (@import("platform").capabilities.layout == .unsupported) {
        invariant.fail(@src(), "an element has client rects only with a renderer");
    } else {
        const list = interfaces.DOMRectList.init(runtime.allocatorOf(instance), instance.ctx) catch return error.OutOfMemory;
        for (rects) |r| {
            const rect = interfaces.DOMRect.call_constructor(
                instance.ctx,
                webidl.Opt(f64).passed(r.x),
                webidl.Opt(f64).passed(r.y),
                webidl.Opt(f64).passed(r.width),
                webidl.Opt(f64).passed(r.height),
            ) catch return error.OutOfMemory;
            dom.rect_lists.append(list, rect) catch |err| return switch (err) {
                error.OutOfMemory => error.OutOfMemory,
                else => error.InvalidStateError,
            };
        }
        return list;
    }
}

/// The element's client rects in content order, owned by the caller: a READ
/// on the renderer, never a box Crane computes (html.layout_reads, the one
/// read IntersectionObserver's targetRect takes too). Empty with no box -
/// every element, with no renderer.
fn clientRectsOf(instance: *runtime.Instance, allocator: std.mem.Allocator) ![]const @import("platform").Rect {
    return @import("html").layout_reads.clientRects(instance, allocator);
}

/// Operation: scrollBy(options) - CSSOM View 6, "The scrollBy() method":
/// 1-2. options, normalized; "3. Add the value of scrollLeft to the left
/// dictionary member. 4. Add the value of scrollTop to the top dictionary
/// member. 5. Return the Promise returned by scroll() after the method is
/// invoked with options as the only argument." An absent member is 0 by
/// then, as Window's scrollBy reads it.
pub fn call_scrollBy(instance: *runtime.Instance, options: webidl.Opt(dictionaries.ScrollToOptions)) anyerror!runtime.JSValue {
    const opts: dictionaries.ScrollToOptions = if (options.wasPassed()) options.getValue() else .{ .base = .{} };
    return scrollElementBy(instance, normalizeNonFinite(opts.left orelse 0), normalizeNonFinite(opts.top orelse 0));
}

/// Operation: scrollBy(x, y) - as scrollBy(options) with left x and top y.
pub fn call_scrollBy__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
    return scrollElementBy(instance, normalizeNonFinite(x), normalizeNonFinite(y));
}

fn scrollElementBy(instance: *runtime.Instance, dx: f64, dy: f64) !runtime.JSValue {
    const left = dx + try interfaces.Element.get_scrollLeft(instance);
    const top = dy + try interfaces.Element.get_scrollTop(instance);
    return scrollElement(instance, left, top);
}

/// Operation: setAttributeNodeNS
/// DOM §4.8 - Adds or replaces the Attr node with the given namespace
/// Spec: https://dom.spec.whatwg.org/#dom-element-setattributenodens
///
/// The setAttributeNodeNS(attr) method steps are to return the result of
/// setting an attribute given attr and this.
///
/// Returns the old Attr node if replaced, or null if newly added.
pub fn call_setAttributeNodeNS(instance: *runtime.Instance, attr: *runtime.Instance) anyerror!?*runtime.Instance {
    // setAttributeNodeNS and setAttributeNode have identical behavior per spec
    // They both call the "set an attribute" algorithm
    return call_setAttributeNode(instance, attr);
}

/// Operation: getAttributeNodeNS
/// DOM §4.8 - Returns the Attr node with the given namespace and local name
/// Spec: https://dom.spec.whatwg.org/#dom-element-getattributenodens
pub fn call_getAttributeNodeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // "Getting an attribute given namespace, localName, and this": "" is null.
    const ns: ?[]const u8 = if (namespace) |n| (if (n.len() == 0) null else n.asSlice()) else null;
    const index = attrsOf(instance, internal).indexOfAttribute(ns, localName.asSlice()) orelse return null;
    return try ensureAttrNode(instance, internal, index);
}

/// The Attr node for the attribute at `index`: the one made before, or a new
/// one made now. This list stores attribute data; a node is made only when
/// script asks for one, and the same node is handed out after that - the
/// design of Blink's Element::EnsureAttr and WebKit's Element::ensureAttr.
fn ensureAttrNode(instance: *runtime.Instance, internal: *InternalState, index: usize) !*runtime.Instance {
    const allocator = runtime.allocatorOf(instance);
    // The attribute's name record, not a pointer into the list: static, or
    // counted by the attribute's entry. `Attr.init` and the Attr hooks below
    // change no attribute, so it is still this attribute's after them.
    const name = attrsOf(instance, internal).nameAt(index) orelse return error.InvalidStateError;
    if (attrNodesOf(internal)) |list| if (list.get(name)) |link| {
        if (link.isLive()) return link.instance;
    };

    // The element's Attr nodes are rare data (Blink's kAttrNodeList), a list
    // of its own made before the node so that nothing can fail after it is.
    const list = try ensureAttrNodes(instance, internal);
    const attr = try interfaces.Attr.init(allocator, instance.ctx);
    errdefer interfaces.Attr.deinit(attr);
    try dom.attr_nodes.name(attr, name.namespace_uri, name.prefix, name.local_name);
    // A link left here is a dead node's (a live one returned above).
    const old = try list.put(allocator, name, dom.element_data.AttrNodeLink.to(attr));
    errdefer _ = list.take(allocator, name);
    if (old) |dead| forgetAttrNode(instance, dead.instance);
    try dom.attr_nodes.attach(attr, instance);
    try traceAttrNode(instance, attr);
    return attr;
}

/// The attribute named by `name`, whose value is `value`, is leaving this
/// element: its Attr node, if one was made, keeps the value and loses its
/// element, and this element stops keeping it - `element` null when the
/// element is being torn down, where the edge goes with its wrapper.
fn detachAttrNode(allocator: std.mem.Allocator, element: ?*runtime.Instance, internal: *InternalState, name: *const QualifiedName, value: []const u8) void {
    const list = attrNodesOf(internal) orelse return;
    const link = list.take(allocator, name) orelse return;
    if (element) |e| forgetAttrNode(e, link.instance);
    // A teardown sweep - or the collector, with the element - may have freed
    // the node first.
    if (!link.isLive()) return;
    dom.attr_nodes.detach(link.instance, value) catch {};
}

/// `attr` is now the Attr node for the attribute at `index`.
fn adoptAttrNode(instance: *runtime.Instance, internal: *InternalState, index: usize, attr: *runtime.Instance) !void {
    const name = attrsOf(instance, internal).nameAt(index) orelse return error.InvalidStateError;
    const list = try ensureAttrNodes(instance, internal);
    try dom.attr_nodes.attach(attr, instance);
    const old = try list.put(runtime.allocatorOf(instance), name, dom.element_data.AttrNodeLink.to(attr));
    if (old) |previous| forgetAttrNode(instance, previous.instance);
    try traceAttrNode(instance, attr);
}

/// Operation: setAttributeNS
/// DOM §4.8 - Sets the attribute with the given namespace and qualified name
/// Spec: https://dom.spec.whatwg.org/#dom-element-setattributens
pub fn call_setAttributeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, qualifiedName: runtime.DOMString, value: typedefs.TrustedTypeOrDOMString) anyerror!void {
    // Step 1: "Let (namespace, prefix, localName) be the result of validating
    // and extracting namespace and qualifiedName given "attribute"."
    const extracted = try dom.names.validateAndExtract(
        if (namespace) |ns| ns.asSlice() else null,
        qualifiedName.asSlice(),
        .attribute,
    );

    // Step 2: "Let verifiedValue be the result of calling get trusted type
    // compliant attribute value with localName, namespace, this, and value."
    const allocator = instance.ctx.allocator;
    const verified = try dom.trusted_types.getCompliantAttributeValue(allocator, extracted.local_name, extracted.namespace, instance, dom.trusted_types.inputFrom(value));
    defer allocator.free(verified);

    // Step 3: "Set an attribute value for this using localName,
    // verifiedValue, prefix, and namespace."
    try setAttributeValue(instance, extracted.local_name, verified, extracted.prefix, extracted.namespace);
}

/// Operation: setAttributeNode
/// DOM §4.8 - Adds or replaces the Attr node
/// Spec: https://dom.spec.whatwg.org/#dom-element-setattributenode
///
/// The setAttributeNode(attr) method steps are to return the result of
/// setting an attribute given attr and this.
pub fn call_setAttributeNode(instance: *runtime.Instance, attr: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // The getters clone into the Attr's context allocator; this frame owns
    // the copies. An Attr with no namespace or prefix reports "".
    const attr_allocator = attr.ctx.allocator;
    var namespace_string = (interfaces.Attr.get_namespaceURI(attr) catch return error.InvalidStateError) orelse runtime.DOMString.initEmpty();
    defer namespace_string.deinit(attr_allocator);
    var prefix_string = (interfaces.Attr.get_prefix(attr) catch return error.InvalidStateError) orelse runtime.DOMString.initEmpty();
    defer prefix_string.deinit(attr_allocator);
    var local_name = interfaces.Attr.get_localName(attr) catch return error.InvalidStateError;
    defer local_name.deinit(attr_allocator);
    var value = interfaces.Attr.get_value(attr) catch return error.InvalidStateError;
    defer value.deinit(attr_allocator);
    const namespace: ?[]const u8 = if (namespace_string.len() == 0) null else namespace_string.asSlice();
    const prefix: ?[]const u8 = if (prefix_string.len() == 0) null else prefix_string.asSlice();

    // Step 1: "Let verifiedValue be the result of calling get trusted type
    // compliant attribute value with attr's local name, attr's namespace,
    // element, and attr's value." A default policy runs script: everything
    // below reads the attribute and the element again, after it.
    const verified = try dom.trusted_types.getCompliantAttributeValue(runtime.allocatorOf(instance), local_name.asSlice(), namespace, instance, .{ .string = value.asSlice() });
    defer runtime.allocatorOf(instance).free(verified);

    // Step 2: "If attr's element is neither null nor element, throw an
    // "InUseAttributeError" DOMException."
    const attr_element = interfaces.Attr.get_ownerElement(attr) catch null;
    if (attr_element) |element| {
        if (element != instance) return error.InUseAttributeError;
    }

    // Step 3: "Let oldAttr be the result of getting an attribute given attr's
    // namespace, attr's local name, and element."
    const old_index = attrsOf(instance, internal).indexOfAttribute(namespace, local_name.asSlice()) orelse {
        // Step 5: "Set attr's value to verifiedValue." Step 7: "Otherwise,
        // append attr to element." attr becomes the node for the new
        // attribute before the attribute change steps run.
        try appendAttribute(instance, internal, namespace, prefix, local_name.asSlice(), verified);
        // Found again by name: the change steps can run script.
        const new_index = attrsOf(instance, internal).indexOfAttribute(namespace, local_name.asSlice()) orelse return null;
        try adoptAttrNode(instance, internal, new_index, attr);
        // Step 8: "Return oldAttr." - null.
        return null;
    };

    // Step 4: "If oldAttr is attr, return attr."
    if (attrNodesOf(internal)) |list| if (list.get(attrsOf(instance, internal).nameAt(old_index).?)) |link| {
        if (link.isLive() and link.instance == attr) return attr;
    };

    // Step 5: "Set attr's value to verifiedValue" - the value the replacing
    // attribute takes below.

    // Step 6: "If oldAttr is non-null, then replace oldAttr with attr."
    // "Set oldAttribute's element to null": oldAttr - the node script may
    // already hold, or one made now to hand back - keeps its last value.
    const old_attr = try ensureAttrNode(instance, internal, old_index);
    const old_attribute = attrsOf(instance, internal);
    detachAttrNode(runtime.allocatorOf(instance), instance, internal, old_attribute.nameAt(old_index).?, old_attribute.attributeAt(old_index).?.value);
    try replaceAttributeAt(instance, internal, old_index, prefix, verified);
    // Found again by name: the change steps can run script.
    if (attrsOf(instance, internal).indexOfAttribute(namespace, local_name.asSlice())) |index| {
        try adoptAttrNode(instance, internal, index, attr);
    }

    // Step 8: "Return oldAttr."
    return old_attr;
}

/// DOM "replace an attribute": the one at `index` by an attribute with the
/// same namespace and local name, and the given prefix and value.
///
/// Spec: https://dom.spec.whatwg.org/#concept-element-attributes-replace
fn replaceAttributeAt(instance: *runtime.Instance, internal: *InternalState, index: usize, prefix: ?[]const u8, value: []const u8) !void {
    const scope = runtime.BrowserScope.ofInstance(instance);
    const old_entry = internal.data.storedAt(index) orelse return error.InvalidStateError;
    const old_name = AttributeTables.of(scope).name(old_entry.name);
    // newAttribute has oldAttribute's namespace and local name: its name id
    // is the same one unless the prefix differs.
    const new_name = if (optionalEql(old_name.prefix, prefix))
        old_entry.name
    else
        try dom.attribute_names.intern(scope, old_name.namespace_uri, prefix, old_name.local_name);
    errdefer if (new_name != old_entry.name) dom.attribute_names.release(scope, new_name);
    const new_value = try dom.attribute_values.intern(scope, value);
    errdefer dom.attribute_values.release(scope, new_value);

    // Step 2: "Replace oldAttribute by newAttribute in element's attribute
    // list." Steps 3 to 5 move the element from one Attr node to the other.
    // The list takes the new ids' references and hands back the old ones',
    // which this step keeps until the change steps below have read them. A
    // shared list is copied by the first write; the second writes the
    // element's own list, which cannot fail.
    const old_value = try internal.data.setValueAt(scope, index, new_value);
    const replaced_name: ?dom.element_data.NameId = if (new_name != old_entry.name) (internal.data.setNameAt(scope, index, new_name) catch |err| invariant.unexpected(err, @src())) else null;
    defer {
        dom.attribute_values.release(scope, old_value);
        if (replaced_name) |name| dom.attribute_names.release(scope, name);
    }
    const tables = AttributeTables.of(scope);
    // An Attr node kept for the attribute follows it to its new name record.
    if (replaced_name) |old| if (attrNodesOf(internal)) |list| list.rename(tables.name(old), tables.name(new_name));
    // HELD across the change steps (they can run script: changeAttribute).
    const held = dom.element_data.Hold.take(scope, .{ .name = new_name, .value = new_value });
    defer held.end();
    const record = tables.name(new_name);

    // Step 6: "Handle attribute changes for oldAttribute with element,
    // oldAttribute's value, and newAttribute's value."
    handleAttributeChanges(instance, record.namespace_uri, record.prefix, record.local_name, tables.value(old_value), tables.value(new_value));
}

/// Operation: scrollTo(options) - "When the scrollTo() method is invoked,
/// the user agent must act as if the scroll() method was invoked with the
/// same arguments."
pub fn call_scrollTo(instance: *runtime.Instance, options: webidl.Opt(dictionaries.ScrollToOptions)) anyerror!runtime.JSValue {
    return call_scroll(instance, options);
}

/// Operation: scrollTo(x, y) - as scroll(x, y).
pub fn call_scrollTo__1(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
    return call_scroll__1(instance, x, y);
}

/// Operation: getElementsByTagNameNS
/// DOM §4.10.5 - Returns HTMLCollection of descendants with matching namespace and local name
/// Spec: https://dom.spec.whatwg.org/#dom-element-getelementsbytagnamens
pub fn call_getElementsByTagNameNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;

    // DOM: "return the list of elements with namespace namespace and local
    // name localName for this" - a LIVE collection, the same one for the
    // same arguments while it lives (dom.live_collections.collectionFor).
    return dom.live_collections.collectionFor(instance, .{ .namespace_local_name = .{ .namespace = if (namespace) |ns| ns.asSlice() else null, .local_name = localName.asSlice() } });
}

/// Operation: focusableAreas
/// CSS Spatial Navigation §5 - Returns focusable areas in specified direction
/// Spec: https://drafts.csswg.org/css-nav-1/#dom-element-focusableareas
///
/// Note: Returns undefined (empty array) - spatial navigation not implemented
pub fn call_focusableAreas(instance: *runtime.Instance, option: webidl.Opt(dictionaries.FocusableAreasOption)) anyerror!runtime.JSValue {
    _ = instance;
    _ = option;
    // Spatial navigation not implemented - return undefined (empty array)
    return runtime.JSValue.jsUndefined;
}

/// Operation: getElementsByClassName
/// DOM §4.10.5 - Returns HTMLCollection of descendants with all given class names
/// Spec: https://dom.spec.whatwg.org/#dom-element-getelementsbyclassname
pub fn call_getElementsByClassName(instance: *runtime.Instance, classNames: runtime.DOMString) anyerror!*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    const names_slice = classNames.asSlice();

    // DOM "list of elements with class names", steps 1–3: an empty
    // ordered set gives an empty list; otherwise the live list of this
    // element's descendants, the same one for the same argument while it
    // lives (dom.live_collections.collectionFor).
    var classes = std.mem.tokenizeAny(u8, names_slice, "\t\n\x0c\r ");
    if (classes.next() == null) return interfaces.HTMLCollection.init(runtime.allocatorOf(instance), instance.ctx) catch return error.OutOfMemory;
    return dom.live_collections.collectionFor(instance, .{ .class_names = names_slice });
}

/// Operation: insertAdjacentElement
/// DOM §4.10.7 - Insert element at specified position relative to this element
/// Spec: https://dom.spec.whatwg.org/#dom-element-insertadjacentelement
///
/// The insertAdjacentElement(where, element) method steps are to return the result of
/// running insert adjacent, given this, where, and element.
///
/// Position values (case-insensitive):
/// - "beforebegin": Before this element (as a sibling)
/// - "afterbegin": Inside this element, before first child
/// - "beforeend": Inside this element, after last child
/// - "afterend": After this element (as a sibling)
pub fn call_insertAdjacentElement(instance: *runtime.Instance, where: runtime.DOMString, element: *runtime.Instance) anyerror!?*runtime.Instance {
    // insertAdjacent returns null if parent is null for beforebegin/afterend positions
    return insertAdjacent(instance, where.asSlice(), element);
}

/// Operation: webkitMatchesSelector
/// Legacy alias for matches() - Returns true if element matches the given selector
/// Spec: https://dom.spec.whatwg.org/#dom-element-webkitmatchesselector
pub fn call_webkitMatchesSelector(instance: *runtime.Instance, selectors: runtime.DOMString) anyerror!bool {
    // webkitMatchesSelector is an alias for matches()
    return call_matches(instance, selectors);
}

/// Operation: spatialNavigationSearch
/// CSS Spatial Navigation §5 - Searches for next focusable element in direction
/// Spec: https://drafts.csswg.org/css-nav-1/#dom-element-spatialnavigationsearch
///
/// Note: Returns null - spatial navigation not implemented without layout engine
pub fn call_spatialNavigationSearch(instance: *runtime.Instance, dir: enums.SpatialNavigationDirection, options: webidl.Opt(dictionaries.SpatialNavigationSearchOptions)) anyerror!?*runtime.Instance {
    _ = instance;
    _ = dir;
    _ = options;
    // Spatial navigation not implemented without layout engine - return null
    return null;
}

/// Operation: getElementsByTagName
/// Spec: https://dom.spec.whatwg.org/#dom-element-getelementsbytagname
///
/// "The getElementsByTagName(qualifiedName) method steps are to return the
/// list of elements with qualified name qualifiedName for this" - a LIVE
/// collection (dom.live_collections), which holds this element (refcount
/// design 5h). It was a snapshot, which neither saw later mutations nor
/// kept its root (crane/hd-retention-tagname.html).
pub fn call_getElementsByTagName(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    // The same collection for the same argument while it lives and this
    // element's node document's type is unchanged (collectionFor).
    return dom.live_collections.collectionFor(instance, .{ .qualified_name = qualifiedName.asSlice() });
}

/// Operation: closest
/// DOM §4.10.4 - Returns closest ancestor (or self) matching selector
/// Spec: https://dom.spec.whatwg.org/#dom-element-closest
pub fn call_closest(instance: *runtime.Instance, selectors: runtime.DOMString) anyerror!?*runtime.Instance {
    return dom.selector_matching.closest(instance, selectors.asSlice());
}

/// Operation: getSpatialNavigationContainer
/// CSS Spatial Navigation §5 - Returns spatial navigation container
/// Spec: https://drafts.csswg.org/css-nav-1/#dom-element-getspatialnavigationcontainer
///
/// Note: Returns null - spatial navigation not implemented
pub fn call_getSpatialNavigationContainer(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    // Spatial navigation not implemented - return null
    return error.NotImplemented;
}

/// Operation: removeAttribute
/// DOM §4.8 - Removes the named attribute
pub fn call_removeAttribute(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!void {
    // "Remove an attribute given qualifiedName and this, and then return
    // undefined."
    try removeAttributeByName(instance, qualifiedName.asSlice());
}

/// Operation: removeAttributeNode
/// DOM §4.8 - Removes the given Attr node from this element
/// Spec: https://dom.spec.whatwg.org/#dom-element-removeattributenode
///
/// The removeAttributeNode(attr) method steps are:
/// 1. If this's attribute list does not contain attr, then throw a "NotFoundError" DOMException.
/// 2. Remove attr.
/// 3. Return attr.
pub fn call_removeAttributeNode(instance: *runtime.Instance, attr: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: "If this's attribute list does not contain attr, then throw a
    // "NotFoundError" DOMException." The list contains attr when attr is the
    // node made for one of its attributes.
    var index: usize = 0;
    const list = attrNodesOf(internal) orelse return error.NotFoundError;
    const attributes = attrsOf(instance, internal);
    const found = while (attributes.nameAt(index)) |name| : (index += 1) {
        const link = list.get(name) orelse continue;
        if (link.isLive() and link.instance == attr) break true;
    } else false;
    if (!found) return error.NotFoundError;

    // Step 2: "Remove attr." - which sets attr's element to null.
    try removeAttributeAt(instance, internal, index);

    // Step 3: "Return attr."
    return attr;
}

/// Operation: removeAttributeNS
/// DOM §4.8 - Removes the attribute with the given namespace and local name
/// Spec: https://dom.spec.whatwg.org/#dom-element-removeattributens
pub fn call_removeAttributeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!void {
    // "Remove an attribute given namespace, localName, and this, and then
    // return undefined."
    removeAttributeByNamespaceAndLocalName(instance, if (namespace) |ns| ns.asSlice() else null, localName.asSlice());
}

/// Operation: insertAdjacentText
/// DOM §4.10.7 - Creates a Text node and inserts it at specified position
/// Spec: https://dom.spec.whatwg.org/#dom-element-insertadjacenttext
///
/// The insertAdjacentText(where, data) method steps are:
/// 1. Let text be a new Text node whose data is data and node document is this's node document.
/// 2. Run the insert adjacent algorithm given this, where, and text.
pub fn call_insertAdjacentText(instance: *runtime.Instance, where: runtime.DOMString, data: runtime.DOMString) anyerror!void {
    _ = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: create Text with the given data and this's node document.
    const text_node = interfaces.Text.initWith(instance.ctx.allocator, instance.ctx, .{ .data = data.asSlice() }) catch return error.OutOfMemory;
    errdefer interfaces.Text.deinit(text_node);
    const owner = (try interfaces.Node.get_ownerDocument(instance)) orelse return error.InvalidStateError;
    try dom.node_document.set(text_node, owner);

    // Step 2: Run insert adjacent algorithm
    _ = try insertAdjacent(instance, where.asSlice(), text_node);
}

/// Operation: requestFullscreen (Fullscreen 3, "the requestFullscreen(options)
/// method steps"): html.fullscreen's, which keeps the state functional -
/// the fullscreen flag, the top layer, the events - with nothing drawn.
/// Spec: https://fullscreen.spec.whatwg.org/#dom-element-requestfullscreen
pub fn call_requestFullscreen(instance: *runtime.Instance, options: webidl.Opt(dictionaries.FullscreenOptions)) anyerror!runtime.JSValue {
    return @import("html").fullscreen.requestFullscreen(instance, options.getOrDefault(.{}));
}

/// Operation: getHTML
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#dom-element-gethtml
///
/// "Return the result of HTML fragment serialization algorithm with this,
/// options["serializableShadowRoots"], and options["shadowRoots"]."
pub fn call_getHTML(instance: *runtime.Instance, options: webidl.Opt(dictionaries.GetHTMLOptions)) anyerror!runtime.DOMString {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    const given = options.getOrDefault(.{});
    return @import("html").serialization.fragmentWithShadowRoots(instance, given.serializableShadowRoots orelse false, given.shadowRoots orelse &.{});
}

/// Operation: getAttributeNode
/// DOM §4.8 - Returns the Attr node with the given qualified name
/// Spec: https://dom.spec.whatwg.org/#dom-element-getattributenode
///
/// The getAttributeNode(qualifiedName) method steps are to return the result of
/// getting an attribute given qualifiedName and this.
pub fn call_getAttributeNode(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // "Return the result of getting an attribute given qualifiedName and
    // this."
    var buffer: [64]u8 = undefined;
    const name = try lookupName(instance, internal, qualifiedName.asSlice(), &buffer);
    defer name.deinit(runtime.allocatorOf(instance));
    const index = attrsOf(instance, internal).indexOfQualifiedName(name.slice) orelse return null;
    return try ensureAttrNode(instance, internal, index);
}

/// Operation: startViewTransition
/// View Transitions API - Starts a view transition
/// Spec: https://drafts.csswg.org/css-view-transitions-1/#dom-document-startviewtransition
///
/// Note: Returns null - View Transitions require rendering engine
pub fn call_startViewTransition(instance: *runtime.Instance, callbackOptions: webidl.Opt(typedefs.ViewTransitionUpdateCallbackOrStartViewTransitionOptions)) anyerror!*runtime.Instance {
    _ = instance;
    _ = callbackOptions;
    // View Transitions require rendering engine - return null
    return error.NotImplemented;
}

/// HTML 8.5.2 Element's setHTML(html, options): the target for HTML
/// insertion given this, then filter and set HTML in Safe mode.
pub fn call_setHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(dictionaries.SetHTMLOptions)) anyerror!void {
    const insertion = @import("html").html_insertion;
    var parsed = try insertion.ParserOptions.fromDictionary(instance.ctx, options.getOrDefault(.{}).sanitizer, null);
    defer parsed.deinit();
    try insertion.containerSafe(instance, .set, html.asSlice(), &parsed);
}

/// HTML 8.5.2 Element's appendHTML(html, options): the target for HTML
/// insertion given this, then filter and pre-insert HTML before null.
pub fn call_appendHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(dictionaries.SetHTMLOptions)) anyerror!void {
    const insertion = @import("html").html_insertion;
    var parsed = try insertion.ParserOptions.fromDictionary(instance.ctx, options.getOrDefault(.{}).sanitizer, null);
    defer parsed.deinit();
    try insertion.containerSafe(instance, .append, html.asSlice(), &parsed);
}

/// HTML 8.5.2 Element's prependHTML(html, options): the target for HTML
/// insertion given this, then filter and pre-insert HTML before its first
/// child.
pub fn call_prependHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(dictionaries.SetHTMLOptions)) anyerror!void {
    const insertion = @import("html").html_insertion;
    var parsed = try insertion.ParserOptions.fromDictionary(instance.ctx, options.getOrDefault(.{}).sanitizer, null);
    defer parsed.deinit();
    try insertion.containerSafe(instance, .prepend, html.asSlice(), &parsed);
}

/// HTML 8.5.2 Element's setHTMLUnsafe(html, options): get trusted type
/// compliant input ("Element setHTMLUnsafe"), the target for HTML
/// insertion, then filter and set HTML in Unsafe mode.
pub fn call_setHTMLUnsafe(instance: *runtime.Instance, html: typedefs.TrustedHTMLOrDOMString, options: webidl.Opt(typedefs.SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
    const insertion = @import("html").html_insertion;
    const parsed = try insertion.ParserOptions.fromUnion(instance.ctx, if (options.wasPassed()) options.getValue() else null);
    try insertion.containerUnsafe(instance, .set, dom.trusted_types.inputFrom(html), parsed, "Element setHTMLUnsafe");
}

/// HTML 8.5.2 Element's appendHTMLUnsafe(html, options).
pub fn call_appendHTMLUnsafe(instance: *runtime.Instance, html: typedefs.TrustedHTMLOrDOMString, options: webidl.Opt(typedefs.SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
    const insertion = @import("html").html_insertion;
    const parsed = try insertion.ParserOptions.fromUnion(instance.ctx, if (options.wasPassed()) options.getValue() else null);
    try insertion.containerUnsafe(instance, .append, dom.trusted_types.inputFrom(html), parsed, "Element appendHTMLUnsafe");
}

/// HTML 8.5.2 Element's prependHTMLUnsafe(html, options).
pub fn call_prependHTMLUnsafe(instance: *runtime.Instance, html: typedefs.TrustedHTMLOrDOMString, options: webidl.Opt(typedefs.SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!void {
    const insertion = @import("html").html_insertion;
    const parsed = try insertion.ParserOptions.fromUnion(instance.ctx, if (options.wasPassed()) options.getValue() else null);
    try insertion.containerUnsafe(instance, .prepend, dom.trusted_types.inputFrom(html), parsed, "Element prependHTMLUnsafe");
}

/// HTML 8.5.3 Element's streamHTML(options).
pub fn call_streamHTML(instance: *runtime.Instance, options: webidl.Opt(dictionaries.SetHTMLOptions)) anyerror!*runtime.Instance {
    return @import("html").stream_html.containerSafe(instance, .set, options.getOrDefault(.{}).sanitizer);
}

/// HTML 8.5.3 Element's streamAppendHTML(options).
pub fn call_streamAppendHTML(instance: *runtime.Instance, options: webidl.Opt(dictionaries.SetHTMLOptions)) anyerror!*runtime.Instance {
    return @import("html").stream_html.containerSafe(instance, .append, options.getOrDefault(.{}).sanitizer);
}

/// HTML 8.5.3 Element's streamPrependHTML(options).
pub fn call_streamPrependHTML(instance: *runtime.Instance, options: webidl.Opt(dictionaries.SetHTMLOptions)) anyerror!*runtime.Instance {
    return @import("html").stream_html.containerSafe(instance, .prepend, options.getOrDefault(.{}).sanitizer);
}

/// HTML 8.5.3 Element's streamHTMLUnsafe(options).
pub fn call_streamHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(typedefs.SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
    const parsed = try @import("html").html_insertion.ParserOptions.fromUnion(instance.ctx, if (options.wasPassed()) options.getValue() else null);
    return @import("html").stream_html.containerUnsafe(instance, .set, parsed, "Element streamHTMLUnsafe");
}

/// HTML 8.5.3 Element's streamAppendHTMLUnsafe(options).
pub fn call_streamAppendHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(typedefs.SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
    const parsed = try @import("html").html_insertion.ParserOptions.fromUnion(instance.ctx, if (options.wasPassed()) options.getValue() else null);
    return @import("html").stream_html.containerUnsafe(instance, .append, parsed, "Element streamAppendHTMLUnsafe");
}

/// HTML 8.5.3 Element's streamPrependHTMLUnsafe(options).
pub fn call_streamPrependHTMLUnsafe(instance: *runtime.Instance, options: webidl.Opt(typedefs.SetHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
    const parsed = try @import("html").html_insertion.ParserOptions.fromUnion(instance.ctx, if (options.wasPassed()) options.getValue() else null);
    return @import("html").stream_html.containerUnsafe(instance, .prepend, parsed, "Element streamPrependHTMLUnsafe");
}

/// Operation: scrollIntoView
/// CSSOM View §5.1 - Scrolls this element into view
/// Spec: https://drafts.csswg.org/cssom-view/#dom-element-scrollintoview
///
/// Step 4, "If the element does not have any associated box ... return",
/// reads the element's box: the browsers update style and layout first
/// (Blink Element::scrollIntoViewWithOptions calls
/// UpdateStyleAndLayoutForNode; Gecko flushes layout; WebKit
/// Element::scrollIntoView updates layout ignoring pending stylesheets).
/// Crane lays nothing out: the style half, as its other CSSOM View
/// geometry reads do (dom.style.engine.updateStyleForRead), then nothing
/// to scroll - a renderer answers the box - and the promise
/// (Promise<ScrollResult>, w3c/csswg-drafts PR #12355, #14556).
pub fn call_scrollIntoView(instance: *runtime.Instance, arg: webidl.Opt(typedefs.BooleanOrScrollIntoViewOptions)) anyerror!runtime.JSValue {
    _ = arg;
    dom.style.engine.updateStyleForRead(instance);
    // "If the element does not have any associated box ... return a promise
    // resolved with a non-interrupted scroll result" - settled in a DOM
    // manipulation task ([ruling codegen1-5], dom.scroll_promises).
    return dom.scroll_promises.settled(instance);
}

/// Operation: hasAttributes
/// DOM §4.8 - Returns true if the element has any attributes
/// Spec: https://dom.spec.whatwg.org/#dom-element-hasattributes
pub fn call_hasAttributes(instance: *runtime.Instance) anyerror!bool {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.data.getAttributeCount() > 0;
}

/// Operation: hasPointerCapture (Pointer Events 4 section 4.1): whether
/// the pending pointer capture target override for pointerId is this
/// element.
/// Spec: https://w3c.github.io/pointerevents/#dom-element-haspointercapture
pub fn call_hasPointerCapture(instance: *runtime.Instance, pointerId: i32) anyerror!bool {
    const document = interfaces.Node.get_ownerDocument(instance) catch null;
    const pointers = activePointersOf(document) orelse return false;
    return dom.pointer_capture.hasPointerCapture(pointers, pointerId, instance);
}

/// Operation: toggleAttribute
/// DOM §4.8 - Toggles the named attribute: removes it if present, adds it if not
/// Spec: https://dom.spec.whatwg.org/#dom-element-toggleattribute
///
/// Steps:
/// 1. If qualifiedName is invalid, throw InvalidCharacterError
/// 2. If HTML element in HTML document, lowercase qualifiedName
/// 3. If attribute exists and force is not true, remove it and return false
/// 4. If attribute doesn't exist and force is not false, add it with empty value and return true
/// 5. Return whether attribute now exists
pub fn call_toggleAttribute(instance: *runtime.Instance, qualifiedName: runtime.DOMString, force: webidl.Opt(bool)) anyerror!bool {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: "If qualifiedName is not a valid attribute local name, then
    // throw an "InvalidCharacterError" DOMException."
    if (!dom.names.isValidAttributeLocalName(qualifiedName.asSlice())) return error.InvalidCharacterError;

    // Step 2: lowercase for an HTML element in an HTML document.
    var buffer: [64]u8 = undefined;
    const name = try lookupName(instance, internal, qualifiedName.asSlice(), &buffer);
    defer name.deinit(runtime.allocatorOf(instance));

    // Step 3: "Let attribute be the first attribute in this's attribute list
    // whose qualified name is qualifiedName, and null otherwise."
    const index = attrsOf(instance, internal).indexOfQualifiedName(name.slice) orelse {
        // Step 4.1: "If force is not given or is true, create an attribute
        // whose local name is qualifiedName, value is the empty string, and
        // node document is this's node document, then append this attribute
        // to this, and then return true."
        if (!force.was_passed or force.value) {
            try appendAttribute(instance, internal, null, null, name.slice, "");
            return true;
        }
        // Step 4.2: "Return false."
        return false;
    };

    // Step 5: "Otherwise, if force is not given or is false, remove an
    // attribute given qualifiedName and this, and then return false." The
    // attribute that removes is the one step 3 found.
    if (!force.was_passed or !force.value) {
        try removeAttributeAt(instance, internal, index);
        return false;
    }

    // Step 6: "Return true."
    return true;
}

/// Operation: pseudo
/// CSSOM §6.1 - Returns a CSSPseudoElement for the given pseudo-element type
/// Spec: https://drafts.csswg.org/cssom-view/#dom-element-pseudo
///
/// Note: Returns null - requires CSSOM and pseudo-element support
pub fn call_pseudo(instance: *runtime.Instance, @"type": typedefs.CSSOMString) anyerror!?*runtime.Instance {
    _ = instance;
    _ = @"type";
    // Requires CSSOM and pseudo-element support - return null
    return error.NotImplemented;
}

/// Operation: setAttribute
/// Spec: https://dom.spec.whatwg.org/#dom-element-setattribute
pub fn call_setAttribute(instance: *runtime.Instance, qualifiedName: runtime.DOMString, value: typedefs.TrustedTypeOrDOMString) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: "If qualifiedName is not a valid attribute local name, then
    // throw an "InvalidCharacterError" DOMException." It is only used as a
    // qualified name to find an attribute that already has it; a new one
    // takes it as its local name.
    if (!dom.names.isValidAttributeLocalName(qualifiedName.asSlice())) return error.InvalidCharacterError;

    // Step 2: lowercase for an HTML element in an HTML document.
    var buffer: [64]u8 = undefined;
    const name = try lookupName(instance, internal, qualifiedName.asSlice(), &buffer);
    defer name.deinit(runtime.allocatorOf(instance));

    // Step 3: "Let verifiedValue be the result of calling get trusted type
    // compliant attribute value with qualifiedName, null, this, and value."
    // A default policy runs script: step 4 looks the attribute up after it.
    const verified = try dom.trusted_types.getCompliantAttributeValue(runtime.allocatorOf(instance), name.slice, null, instance, dom.trusted_types.inputFrom(value));
    defer runtime.allocatorOf(instance).free(verified);

    // Step 4: "Let attribute be the first attribute in this's attribute list
    // whose qualified name is qualifiedName, and null otherwise."
    // Step 5: "If attribute is non-null, then change attribute to
    // verifiedValue and return."
    if (attrsOf(instance, internal).indexOfQualifiedName(name.slice)) |index| {
        return changeAttribute(instance, internal, index, verified);
    }

    // Steps 6 and 7: "Set attribute to a new attribute whose local name is
    // qualifiedName, value is verifiedValue, and node document is this's node
    // document. Append attribute to this."
    try appendAttribute(instance, internal, null, null, name.slice, verified);
}

// =============================================================================
// Event handler content attributes (HTML §8.1.8.1)
// =============================================================================

/// HTML 8.1.8.1 content attribute change steps: retain raw source until first
/// use. WebKit's JSLazyEventListener likewise keeps source and location
/// separately from the attribute until initializeJSFunction.
fn eventHandlerAttributeChangeSteps(instance: *runtime.Instance, local_name: []const u8, value: ?[]const u8) void {
    // Step 1: the caller has checked the null attribute namespace.
    if (!std.mem.startsWith(u8, local_name, "on") or local_name.len <= 2) return;
    const internal = getInternal(instance) orelse return;
    // Step 1, "the name of an event handler content attribute on element":
    // HTML elements have them (HTML 8.1.8.2), and so do MathML elements
    // (MathML Core 2.1.4: "All MathML elements support event handler content
    // attributes, as described in [...] HTML") and SVG elements (SVG 2 15.8,
    // event attributes, "the same requirements as for event handler content
    // attributes"). Chrome, Firefox and Safari compile them on all three
    // (wpt.fyi 2358bd4835: mathml/relations/html5-tree/
    // math-global-event-handlers.html passes in all three). An element of any
    // other namespace has none.
    if (!eventHandlerContentAttributeNamespace(internal.data.name.namespace)) return;
    const window_reflecting = (instance.stateAs(interfaces.HTMLBodyElement.State) != null or
        instance.stateAs(interfaces.HTMLFrameSetElement.State) != null) and
        dom.event_handlers.isWindowReflecting(local_name);
    if (!global_event_handler_names.has(local_name) and !window_reflecting) return;

    // Steps 2-3: determine the target; an inactive body's reflecting
    // handler has none. Removing an attribute deactivates its listener.
    const target = dom.event_handlers.determineTarget(instance, local_name) orelse return;
    const event_type = dom.event_handlers.eventTypeOf(local_name);
    const body = value orelse {
        // The main world's handler, the one the attribute set
        // (dom.event_handlers.deactivateForContentAttribute).
        dom.event_handlers.deactivateForContentAttribute(target, event_type);
        return;
    };
    // Step 5.1: a CSP-blocked replacement leaves the OLD handler value.
    if (dom.csp_violations.shouldBlockInline(instance, .script_attribute, body, .{})) return;
    const document = (interfaces.Node.get_ownerDocument(instance) catch null) orelse return;
    const url = interfaces.Document.get_URL(document) catch return;
    defer document.ctx.allocator.free(url);
    // Steps 5.2-5.6: the map copies body/location and activates the listener.
    dom.event_handlers.setRaw(target, event_type, .{ .body = body, .url = url }) catch {};
}

fn isSvgElement(target: *runtime.Instance) bool {
    const internal = getInternal(target) orelse return false;
    return internal.data.name.namespace == .svg;
}

/// Whether an element of `namespace` has event handler content attributes:
/// its interface includes GlobalEventHandlers (HTMLElement, SVGElement,
/// MathMLElement).
fn eventHandlerContentAttributeNamespace(namespace: dom.element_name.Namespace) bool {
    return switch (namespace) {
        .html, .svg, .mathml => true,
        else => false,
    };
}

/// Check content-attribute names natively, without wrapping the element or
/// consulting a script property.
const global_event_handler_names = blk: {
    @setEvalBranchQuota(20_000);
    const decls = zig017DeclsOf(@typeInfo(mixins.GlobalEventHandlers).@"struct".decl_names);
    var names: [decls.len]struct { []const u8 } = undefined;
    var count: usize = 0;
    for (decls) |decl| {
        if (!std.mem.startsWith(u8, decl.name, "get_on")) continue;
        names[count] = .{decl.name["get_".len..]};
        count += 1;
    }
    break :blk std.StaticStringMap(void).initComptime(names[0..count]);
};

/// Getting the current value, step 3. EventTarget owns `raw` during this
/// call, with its value already null to make a syntax-error reporter's
/// reentrant getter safe. Failure never deactivates the listener.
fn compileRawEventHandler(target: *runtime.Instance, event_type: []const u8, raw: dom.event_handlers.RawSource) dom.event_handlers.RawCompile {
    // Step 3.1: a Window handler has no element, even when a body/frameset
    // supplied its source. Use the Window's current associated document.
    const is_window = target.stateAs(interfaces.Window.State) != null;
    const document = (if (is_window)
        interfaces.Window.get_document(target) catch null
    else
        interfaces.Node.get_ownerDocument(target) catch null) orelse return .scripting_disabled;
    // Step 3.2: retain raw source while scripting is disabled.
    if (!dom.document_scripts.scriptingEnabled(document)) return .scripting_disabled;

    var name_buffer: [64]u8 = undefined;
    if (event_type.len + 2 > name_buffer.len) return .settled;
    @memcpy(name_buffer[0..2], "on");
    const local_name = name_buffer[0 .. event_type.len + 2];
    _ = std.ascii.lowerString(local_name[2..], event_type);

    // Browser deviation retained: Blink's AllowInlineEventHandler checks
    // the receiving window's policy for an inert/template document's
    // element. Re-check that policy on first use after adoption.
    if (!is_window and dom.csp_violations.shouldBlockInline(target, .script_attribute, raw.body, .{})) return .settled;

    // Steps 3.3-3.6: source/location are stored; form owner and settings
    // belong to the target NOW, not at attribute assignment.
    const realm = document.ctx;
    const source: engine.EventHandlerSource = .{
        .body = raw.body,
        .name = local_name,
        .url = raw.url,
        .lineno = raw.lineno,
        // Step 3.6's parameter list. An SVG element's handler names its one
        // parameter `evt` (SVG 2 15.8, "evt as an alias to event"): Blink's
        // EventParameterName, Gecko's nsContentUtils::GetEventArgNames and
        // WebKit's JSLazyEventListener all take `evt` for an SVG element.
        .parameters = if (is_window and std.mem.eql(u8, local_name, "onerror"))
            .onerror
        else if (!is_window and isSvgElement(target))
            .evt
        else
            .event,
        .document = if (is_window) null else document,
        .form_owner = if (!is_window and
            (@import("html").form_associated.isListed(target) or target.stateAs(interfaces.HTMLImageElement.State) != null))
            @import("html").form_associated.formOwner(target)
        else
            null,
        .element = if (is_window) null else target,
    };
    // Step 3.7: the adapter reports parse errors in the document's realm.
    // Do not call the null IDL setter: it removes the listener's position.
    const compiled = engine.compileEventHandler(realm, &source, .{ .report = reportException, .host = realm }) catch return .settled;
    const function = compiled orelse return .settled;
    // Steps 3.12-3.13: the callback context is the document's settings,
    // even when another realm's script caused this getter to compile it.
    return .{ .compiled = .{ .function = function, .context = realm } };
}

/// HTML 3.2.6.5, the style attribute, when it "is added or has its value
/// changed" - by the parser, setAttribute, an Attr node, cloning: every
/// write reaches here, as the attribute change steps of an attribute in no
/// namespace named "style" on an element with ElementCSSInlineStyle (HTML,
/// SVG and MathML elements). "However, if the Should element's inline
/// behavior be blocked by Content Security Policy? algorithm returns
/// "Blocked" when executed upon the attribute's element, "style attribute",
/// and the attribute's value, then the style rules defined in the
/// attribute's value must not be applied to the element." Removing the
/// attribute is not checked: there is nothing to apply.
///
/// CSSOM's own writes (element.style) set the attribute with the
/// declaration block's updating flag set ("update style attribute for",
/// dom.style.inline_style), and its attribute change steps then do nothing.
///
/// An allowed value is parsed into the element's inline declaration block
/// (CSSOM 6.7's attribute change steps) when the style engine or
/// element.style next reads it: the block is marked to be parsed again.
/// A blocked one leaves the block empty and flagged, so its rules do not
/// apply (dom.style.ElementStyle.inline_state). CSSOM's own writes come with
/// the block's updating flag set and change nothing here.
///
/// Golden rule 2: a style attribute copied by cloning ("clone a single
/// node" step 3) skips the CSP check - no block, no violation report - as
/// all three browsers do and HTML does not say: Blink's
/// Element::StyleAttributeChanged lets AttributeModificationReason::kByCloning
/// through before AllowInline, WebKit's StyledElement::styleAttributeChanged
/// does the same for AttributeModificationReason::ByCloning, and on wpt.fyi
/// (df642c4142) Chrome, Firefox and Safari all pass
/// content-security-policy/style-src/inline-style-allowed-while-cloning-objects
/// subtests 1, 3, 5, 7 and 8 (the clones' declarations) and all fail 19 and 20.
/// A parsed or set value is still checked (crane/style3-clone-style-csp.html).
fn styleAttributeChangeSteps(instance: *runtime.Instance, internal: *InternalState, value: ?[]const u8) void {
    switch (internal.data.name.namespace) {
        .html, .svg, .mathml => {},
        else => return,
    }
    // CSSOM "update style attribute for" sets the attribute with the
    // block's updating flag set: the block already holds the value.
    if (internal.style) |style_state| if (style_state.updating) return;
    const v = value orelse {
        if (internal.style) |style_state| style_state.inline_state = .unparsed;
        return;
    };
    const by_cloning = internal.bits().appending_clone;
    internal.bits().appending_clone = false;
    if (!by_cloning and dom.csp_violations.shouldBlockInline(instance, .style_attribute, v, .{})) {
        const style_state = dom.style.element_style.of(instance) orelse return;
        if (style_state.inline_block) |*block| block.clear();
        style_state.inline_state = .blocked;
        return;
    }
    if (internal.style) |style_state| style_state.inline_state = .unparsed;
}

/// dom.style's `element_style_slot`: where this element keeps its style
/// state.
fn styleSlotOf(instance: *runtime.Instance) ?*?*dom.style.ElementStyle {
    const internal = getInternal(instance) orelse return null;
    return &internal.style;
}

/// HTML "report an exception" for the global of the realm the engine names -
/// an event handler's settings object's - or else `host`'s.
fn reportException(host: ?*anyopaque, info: *const engine.ErrorInfo) void {
    const fallback: runtime.Context = @ptrCast(@alignCast(host orelse return));
    const realm = info.realm orelse fallback;
    const record = realm.getRealm() orelse return;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return));
    const extracted: runtime.ErrorInfo = .{
        .message = info.message,
        .filename = info.filename,
        .lineno = info.lineno,
        .colno = info.colno,
        .error_value = if (info.error_value == .undefined) null else info.error_value,
    };
    _ = @import("html").report_exception.reportErrorInfo(global, &extracted, .{});
}

/// Operation: insertAdjacentHTML
/// DOM Parsing §3.4 - Parses HTML and inserts it at the specified position
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#dom-element-insertadjacenthtml
///
/// Position values:
/// - "beforebegin": Before the element itself
/// - "afterbegin": Just inside the element, before its first child
/// - "beforeend": Just inside the element, after its last child
/// - "afterend": After the element itself
///
pub fn call_insertAdjacentHTML(instance: *runtime.Instance, position: runtime.DOMString, string: typedefs.TrustedHTMLOrDOMString) anyerror!void {
    // Step 1: "Let compliantString be the result of invoking the get trusted
    // type compliant string algorithm with TrustedHTML, this's relevant
    // global object, string, "Element insertAdjacentHTML", and "script"."
    const allocator = instance.ctx.allocator;
    var compliant = try @import("html").parser_options.legacyCompliantInput(allocator, instance, dom.trusted_types.inputFrom(string), "Element insertAdjacentHTML");
    defer compliant.deinit(allocator);
    // HTML 8.5.6 steps 2–3: choose a context or throw before parsing.
    const Position = enum { beforebegin, afterbegin, beforeend, afterend };
    const where: Position = blk: {
        inline for (comptime std.meta.fieldNames(Position), @typeInfo(Position).@"enum".field_values) |field_name, field_value| {
            if (std.ascii.eqlIgnoreCase(position.asSlice(), field_name)) break :blk @fromBackingInt(@intCast(field_value));
        }
        return error.SyntaxError;
    };
    var context = switch (where) {
        .beforebegin, .afterend => (try interfaces.Node.get_parentNode(instance)) orelse return error.NoModificationAllowedError,
        .afterbegin, .beforeend => instance,
    };
    const context_type = try interfaces.Node.get_nodeType(context);
    if (context_type == interfaces.Node.get_DOCUMENT_NODE()) return error.NoModificationAllowedError;

    // Step 4: a fragment/shadow parent, or an HTML document's html element,
    // uses a fresh HTML body only as the parsing context, never as the target.
    var temporary_body: ?*runtime.Instance = null;
    defer if (temporary_body) |body| dom.node_creation.destroyUninserted(body);
    const use_body = if (context_type != interfaces.Node.get_ELEMENT_NODE()) true else blk: {
        const state = getInternal(context) orelse return error.InvalidStateError;
        if (!state.data.name.is(.html, "html")) break :blk false;
        const document = (try interfaces.Node.get_ownerDocument(context)) orelse return error.InvalidStateError;
        break :blk dom.document_internals.getDocumentType(document) == .html;
    };
    if (use_body) {
        const document = (try interfaces.Node.get_ownerDocument(instance)) orelse return error.InvalidStateError;
        context = try interfaces.Document.call_createElementNS(document, runtime.DOMString.initInterned(infra.namespaces.HTML_NAMESPACE), runtime.DOMString.initInterned("body"), .notPassed());
        temporary_body = context;
    }

    // Step 5: the existing fragment parser owns parsing and upgrades.
    const fragment = try @import("html").html_insertion.legacyParse(context, compliant.html, if (compliant.options) |*options| options else null);
    defer dom.node_creation.destroyUninserted(fragment);
    const fragment_base = dom.instance_bridge.getNodeBase(@ptrCast(fragment)) orelse return error.InvalidStateError;

    // Step 6: insert the whole fragment within the calling IDL member's
    // reaction scope. Unlike innerHTML, template gets ordinary child nodes.
    const parent = switch (where) {
        .beforebegin, .afterend => (try interfaces.Node.get_parentNode(instance)) orelse return error.NotFoundError,
        .afterbegin, .beforeend => instance,
    };
    const parent_base = dom.instance_bridge.getNodeBase(@ptrCast(parent)) orelse return error.InvalidStateError;
    const reference = switch (where) {
        .beforebegin => instance,
        .afterbegin => try interfaces.Node.get_firstChild(instance),
        .afterend => try interfaces.Node.get_nextSibling(instance),
        .beforeend => null,
    };
    const reference_base: ?*dom.NodeBase = if (reference) |node| dom.instance_bridge.getNodeBase(@ptrCast(node)) orelse return error.InvalidStateError else null;
    if (where == .beforeend) {
        _ = try dom.mutation.append(fragment_base, parent_base);
    } else {
        try dom.mutation.insert(fragment_base, parent_base, reference_base, false);
    }
}

/// Operation: checkVisibility (CSSOM View 6): step 1 asks the renderer
/// whether the element has a box (GitHub #511); steps 2-5 read computed
/// style of it and its flat-tree ancestors.
/// Spec: https://drafts.csswg.org/cssom-view/#dom-element-checkvisibility
pub fn call_checkVisibility(instance: *runtime.Instance, options: webidl.Opt(dictionaries.CheckVisibilityOptions)) anyerror!bool {
    const opts: dictionaries.CheckVisibilityOptions = if (options.wasPassed()) options.getValue() else .{};
    dom.style.engine.updateStyleForRead(instance);
    // Step 1: "If this does not have an associated box, return false" - the
    // renderer's box (layoutBox); with none compiled in, HTML's being
    // rendered stands in for having one.
    const has_box = if (@import("platform").capabilities.layout == .unsupported)
        dom.style.engine.isBeingRendered(instance) catch false
    else
        clientBox(instance) != null;
    if (!has_box) return false;
    const check_opacity = (opts.opacityProperty orelse false) or (opts.checkOpacity orelse false);
    const check_visibility = (opts.visibilityProperty orelse false) or (opts.checkVisibilityCSS orelse false);
    // Steps 3-4 on this: opacity 0, and "invisible" (visibility not visible).
    {
        const held = (try dom.style.engine.computedStyle(instance, null)) orelse return false;
        defer held.release();
        const visibility = held.style.keyword(.visibility);
        if (check_visibility and (visibility == .hidden or visibility == .collapse)) return false;
        if (check_opacity and opacityOf(held.style) == 0) return false;
    }
    // Steps 2, 3 and 5 on its flat-tree ancestors: content-visibility:
    // hidden; opacity 0. Step 5's "skips its contents due to
    // content-visibility: auto" depends on relevance to the user, which
    // needs the viewport's intersection (phase 4): no ancestor is taken to
    // skip (APPROXIMATION).
    var at = dom.style.engine.flatTreeParentElement(instance);
    while (at) |ancestor| : (at = dom.style.engine.flatTreeParentElement(ancestor)) {
        const held = (try dom.style.engine.computedStyle(ancestor, null)) orelse break;
        defer held.release();
        if (held.style.keyword(.content_visibility) == .hidden) return false;
        if (check_opacity and opacityOf(held.style) == 0) return false;
    }
    // Step 6.
    return true;
}

/// A computed style's `opacity` (1 when it holds no number).
fn opacityOf(style: *const dom.style.css.computed_style.ComputedStyle) f64 {
    const value = style.get(.opacity);
    return if (value == .number) value.number else 1;
}

/// Operation: getAttributeNames
/// DOM §4.8 - Returns the qualified names of all attributes in order
/// Spec: https://dom.spec.whatwg.org/#dom-element-getattributenames
///
/// Returns a sequence of DOMStrings (the qualified names of attributes).
/// Note: These are not guaranteed to be unique.
pub fn call_getAttributeNames(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // "Return the qualified names of the attributes in this's attribute list,
    // in order; otherwise a new list." A sequence<DOMString> is a new Array
    // of the current realm: an impl's return value is the JavaScript value,
    // as in URLSearchParams.getAll.
    const allocator = runtime.allocatorOf(instance);
    const values = try allocator.alloc(runtime.JSValue, internal.data.getAttributeCount());
    defer allocator.free(values);
    // The qualified names made here ("prefix:localName"); a local name alone
    // is BORROWED from the attribute list for the call.
    var made: std.ArrayListUnmanaged([]u8) = .empty;
    defer {
        for (made.items) |name| allocator.free(name);
        made.deinit(allocator);
    }

    var iter = attrsOf(instance, internal).attributeIterator();
    var index: usize = 0;
    while (iter.next()) |entry| : (index += 1) {
        const qualified_name: []const u8 = if (entry.prefix) |prefix| name: {
            try made.ensureUnusedCapacity(allocator, 1);
            const joined = try std.fmt.allocPrint(allocator, "{s}:{s}", .{ prefix, entry.local_name });
            made.appendAssumeCapacity(joined);
            break :name joined;
        } else entry.local_name;
        values[index] = runtime.JSValue.fromStringRef(qualified_name);
    }

    // OWNED, handed to the binding.
    const array = try engine.createSequenceOfValues(engine.currentRealm() orelse instance.ctx, values[0..index]);
    return array.take();
}

/// Operation: attachShadow
/// DOM §4.9 - Attaches a shadow root to this element
/// Spec: https://dom.spec.whatwg.org/#dom-element-attachshadow
///
/// DOM attachShadow steps 1–5.
pub fn call_attachShadow(instance: *runtime.Instance, init_data: dictionaries.ShadowRootInit) anyerror!*runtime.Instance {
    const document = (try interfaces.Node.get_ownerDocument(instance)) orelse return error.InvalidStateError;
    const document_registry = try interfaces.Document.get_customElementRegistry(document);
    // Steps 1–2: an omitted member uses the document's registry; null stays null.
    const registry = init_data.customElementRegistry.getOrDefault(document_registry);
    if (registry) |value| {
        // The member is a `CustomElementRegistry?`: WebIDL converts a value
        // to an interface type only if it implements that interface (3.2.21),
        // else TypeError. The binding hands interface-typed dictionary
        // members over as any platform object, so the check is here; read
        // as a registry, another object's state was a garbage cast (CE2-M1).
        if (value.stateAs(interfaces.CustomElementRegistry.State) == null) return error.TypeError;
        if (!dom.custom_elements.isScoped(value) and value != document_registry) return error.NotSupportedError;
    }
    return attachShadow(instance, init_data, registry);
}

/// DOM attach-a-shadow-root, also used by cloning with an explicit registry.
fn attachShadow(instance: *runtime.Instance, init_data: dictionaries.ShadowRootInit, registry: ?*runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // "attach a shadow root", given element, mode, clonable, serializable,
    // delegatesFocus and slotAssignment:

    // Step 1: "If element's namespace is not the HTML namespace, then throw a
    // NotSupportedError DOMException."
    if (!internal.data.name.isHtml()) return error.NotSupportedError;
    const namespace = internal.data.name.namespace_uri.?;

    // Step 2: "If element's local name is not a valid shadow host name, then
    // throw a NotSupportedError DOMException." Only these hosts are ever
    // given a shadow root - and every one of them tears down through
    // Element.deinit, which is what releases it.
    const local_name = internal.data.name.local_name;
    if (!isValidShadowHostName(local_name)) return error.NotSupportedError;

    // Step 3: "If element's local name is a valid custom element name, or
    // element's is value is non-null": if its definition's disable shadow is
    // true, throw a NotSupportedError DOMException.
    if (dom.custom_elements.lookup(customElementRegistryOf(instance, internal), namespace, local_name, isValueOf(internal))) |definition| {
        if (definition.disable_shadow) return error.NotSupportedError;
    }

    return attachShadowRootSteps(instance, internal, init_data, registry);
}

/// DOM "attach a shadow root" steps 4-14, after the checks that guard only
/// script's attachShadow (steps 1-3): shared by attachShadow and
/// attachUserAgentShadow.
fn attachShadowRootSteps(instance: *runtime.Instance, internal: *InternalState, init_data: dictionaries.ShadowRootInit, registry: ?*runtime.Instance) anyerror!*runtime.Instance {
    // Step 4: "If element is a shadow host":
    if (rare_data.keptGet(internal.rareHolder().*, .shadow_root)) |current| {
        // 4.1-4.2: "If currentShadowRoot's declarative is false, or its mode
        // is not mode, then throw a NotSupportedError DOMException."
        if (!dom.declarative_shadow.isDeclarative(current)) return error.NotSupportedError;
        if (try interfaces.ShadowRoot.get_mode(current) != init_data.mode) return error.NotSupportedError;
        // 4.3: "Remove all of currentShadowRoot's children, in tree order."
        while (try interfaces.Node.get_firstChild(current)) |child| _ = try interfaces.Node.call_removeChild(current, child);
        // 4.4: "Set currentShadowRoot's declarative to false."
        dom.declarative_shadow.setDeclarative(current, false);
        // 4.5: "Return." attachShadow then returns this's shadow root.
        return current;
    }

    // The element's shadow root is rare data (Blink's kShadowRoot), its
    // slots reserved before the shadow root is made so that nothing can fail
    // after it is.
    try rare_data.keptReserve(rare_data.contextOf(instance), internal.rareHolder(), .shadow_root);

    // Steps 5–14: create and initialize through the shadow root's owner.
    const shadow_root = try dom.custom_elements.createShadow(instance, init_data, registry);

    // Step 13: "Set element's shadow root to shadow." The element keeps it
    // for its whole life - nothing else does - by an edge from its wrapper,
    // which script holds: it is calling this. In place, through the holder
    // read now (making the shadow root may have grown the block).
    rare_data.keptSet(internal.rareHolder(), .shadow_root, shadow_root);
    // The node's shadow host bit, the slot steps' fast-path guard
    // (NodeBase.is_shadow_host).
    if (dom.instance_bridge.getNodeBase(instance)) |base| base.is_shadow_host = true;
    // The shadow root's holds count in its host's chain (refcount, step 3).
    // Here, in the step itself, so every attach - scripted and declarative -
    // runs it.
    dom.shadow_hosts.attached(instance, shadow_root);
    // Fails with the attach done (lane traceerr1): the shadow root is the
    // element's, and the walk keeps its wrapper with its host's tree.
    try rare_data.keptHandOut(internal.rareHolder(), .shadow_root, instance, shadow_root);
    // And the shadow root keeps its host, whose `host` it answers for its
    // whole life: script routinely holds only the shadow root
    // (`document.createElement("div").attachShadow(...)`). Blink traces it
    // (Node::Trace visits parent_or_shadow_host_node_), WebKit's shadow root
    // keeps its host. An edge each way, so the pair keep each other while
    // script holds either and go together once it holds neither. Drawn
    // second: until the host's edge above, nothing kept the shadow root's
    // new wrapper.
    try engine.traceChildChecked(shadow_root, instance, .{ .name = "host" });

    return shadow_root;
}

/// A user-agent shadow root for `host`, whatever its name (Blink
/// Element::CreateUserAgentShadowRoot; WebKit Element::
/// ensureUserAgentShadowRoot): DOM "attach a shadow root" steps 4-14 with
/// mode closed - not clonable, not serializable, no focus delegation, named
/// slot assignment - and none of steps 1-3, which only script's attachShadow
/// is held to. SVG 2 5.5.1's use-element shadow tree is the one user
/// (dom.svg_use_shadow); `host`'s existing shadow root is returned as it is.
fn attachUserAgentShadow(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (rare_data.keptGet(internal.rareHolder().*, .shadow_root)) |current| return current;
    return attachShadowRootSteps(instance, internal, .{ .mode = ._closed_, .delegatesFocus = false, .serializable = false, .slotAssignment = ._named_, .clonable = false }, null);
}

/// DOM: "A valid shadow host name is: a valid custom element name; "article",
/// "aside", "blockquote", "body", "div", "footer", "h1", "h2", "h3", "h4",
/// "h5", "h6", "header", "main", "nav", "p", "section", or "span"."
fn isValidShadowHostName(local_name: []const u8) bool {
    if (dom.names.isValidCustomElementName(local_name)) return true;
    const names = [_][]const u8{
        "article", "aside", "blockquote", "body",   "div",  "footer", "h1", "h2",      "h3",
        "h4",      "h5",    "h6",         "header", "main", "nav",    "p",  "section", "span",
    };
    for (names) |name| {
        if (std.mem.eql(u8, local_name, name)) return true;
    }
    return false;
}

/// Operation: requestPointerLock
/// Pointer Lock API §4.1 - Requests pointer lock on this element
/// Spec: https://w3c.github.io/pointerlock/#dom-element-requestpointerlock
///
/// Note: Returns sentinel - pointer lock requires browser integration
pub fn call_requestPointerLock(instance: *runtime.Instance, options: webidl.Opt(dictionaries.PointerLockOptions)) anyerror!runtime.JSValue {
    _ = instance;
    _ = options;
    // Pointer lock requires browser integration - return undefined
    // TODO: Should return a rejected Promise with SecurityError
    return runtime.JSValue.jsUndefined;
}

/// Operation: hasAttributeNS
/// DOM §4.8 - Returns true if the element has an attribute with the given namespace and local name
/// Spec: https://dom.spec.whatwg.org/#dom-element-hasattributens
pub fn call_hasAttributeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!bool {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Step 1: "If namespace is the empty string, then set it to null."
    const ns: ?[]const u8 = if (namespace) |n| (if (n.len() == 0) null else n.asSlice()) else null;
    // Step 2: "Return true if this has an attribute whose namespace is
    // namespace and local name is localName; otherwise false."
    return attrsOf(instance, internal).findAttribute(ns, localName.asSlice()) != null;
}

/// Operation: getBoundingClientRect - CSSOM View 6: "The
/// getBoundingClientRect() method, when invoked on an element element, must
/// return the result of getting the bounding box for element." "To get the
/// bounding box for element, run the following steps: 1. Let list be the
/// result of invoking getClientRects() on element. 2. If the list is empty
/// return a DOMRect object whose x, y, width and height members are zero.
/// 3. If all rectangles in list have zero width or height, return the first
/// rectangle in list. 4. Otherwise, return a DOMRect object describing the
/// smallest rectangle that includes all of the rectangles in list of which
/// the height or width is not zero." The DOMRect is not live: a new one per
/// call.
///
/// Step 1 reads the rects getClientRects() lists (`clientRectsOf`), as
/// Blink's Element::GetBoundingClientRectNoLifecycleUpdate reads the
/// ClientQuads its getClientRects() lists; steps 2-4 are
/// dom.client_rects.boundingRect, Range's too. With no renderer no element
/// has a box, so every element answers the zero rect - what Chrome 157,
/// Firefox 161 and Safari 27.0 answer for an element with no box, whatever
/// its inline width and height say (probed 2026-12-10; GitHub #281; Crane
/// test crane/survey1-281-element-rects.html).
/// Spec: https://drafts.csswg.org/cssom-view/#dom-element-getboundingclientrect
pub fn call_getBoundingClientRect(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    // CSSOM View: update style first, as browsers do (dom.style.engine.updateStyleForRead).
    dom.style.engine.updateStyleForRead(instance);
    // Step 1: the list's rects, the DOMRectList object itself never made.
    const allocator = instance.ctx.allocator;
    const list = try clientRectsOf(instance, allocator);
    defer allocator.free(list);
    // Steps 2-4.
    const rect = dom.client_rects.boundingRect(list);
    return interfaces.DOMRect.call_constructor(
        instance.ctx,
        webidl.Opt(f64).passed(rect.x),
        webidl.Opt(f64).passed(rect.y),
        webidl.Opt(f64).passed(rect.width),
        webidl.Opt(f64).passed(rect.height),
    ) catch return error.OutOfMemory;
}

/// Operation: setPointerCapture (Pointer Events 4 section 8.2, "Setting
/// pointer capture"), on the active pointers of the top-level traversable
/// this element's node document is in (dom.pointer_capture).
/// Spec: https://w3c.github.io/pointerevents/#dom-element-setpointercapture
pub fn call_setPointerCapture(instance: *runtime.Instance, pointerId: i32) anyerror!void {
    const pointer_capture = dom.pointer_capture;
    const document = interfaces.Node.get_ownerDocument(instance) catch null;
    const connected = interfaces.Node.get_isConnected(instance) catch false;
    const pointers = activePointersOf(document) orelse {
        // No traversable: the mouse is still an active pointer (steps 1-2)
        // that is in no active buttons state (step 5); any other pointerId
        // matches none.
        if (pointerId != pointer_capture.mouse_id) return error.NotFoundError;
        if (!connected) return error.InvalidStateError;
        return;
    };
    // Step 4: "the element's node document has a locked element".
    const locked = if (document) |d| dom.designated_elements.of(d, .pointer_lock) != null else false;
    return pointer_capture.setPointerCapture(pointers, pointerId, instance, connected, document, locked);
}

/// The active pointers of the top-level traversable `document` is in, or
/// null for a document with no browsing context.
fn activePointersOf(document: ?*runtime.Instance) ?*dom.pointer_capture.ActivePointers {
    const doc = document orelse return null;
    const window = (interfaces.Document.get_defaultView(doc) catch null) orelse return null;
    const context = dom.browser_state.browsingContextOf(window) orelse return null;
    return &context.getTop().active_pointers;
}

// Zig 0.17 compat: Zig 0.17's @typeInfo is struct-of-arrays. These rebuild 0.16's lists
// (comptime-only element types, so every call is evaluated at comptime).
const Zig017Param = struct { type: ?type, is_generic: bool, is_noalias: bool };
fn zig017ParamsOf(comptime info: @import("std").builtin.Type.Fn) [info.param_types.len]Zig017Param {
    var out: [info.param_types.len]Zig017Param = undefined;
    for (info.param_types, info.param_attrs, 0..) |t, a, i| out[i] = .{ .type = t, .is_generic = t == null, .is_noalias = a.@"noalias" };
    return out;
}
const Zig017Decl = struct { name: [:0]const u8, comptime_only: type = void };
fn zig017DeclsOf(comptime names: []const [:0]const u8) [names.len]Zig017Decl {
    var out: [names.len]Zig017Decl = undefined;
    for (names, 0..) |n, i| out[i] = .{ .name = n };
    return out;
}
