//! Custom-element steps with no IDL member, installed by their owners.
//! lint-impls: hook for Element, HTMLElement, Document, ShadowRoot, CustomElementRegistry, ElementInternals, CustomStateSet, ValidityState
const runtime = @import("runtime");
const engine = @import("engine");
const ShadowRootInit = @import("dictionaries").ShadowRootInit;
pub const ValidityFlags = @import("dictionaries").ValidityStateFlags;
pub const ValidationState = enum { inapplicable, valid, invalid };
const core = @import("html_core");
const node_holds = @import("node_holds.zig");
const instance_bridge = @import("instance_bridge.zig");
const Hook = @import("hook.zig").Hook;

pub const State = core.custom_element_reaction.State;
pub const Definition = core.custom_element_definition.Definition(runtime, engine);
pub const Reaction = core.custom_element_reaction.Reaction(runtime, engine);
pub const CallbackType = core.custom_element_reaction.CallbackType;
pub const CallbackArgs = Reaction.CallbackArgs;
fn realmIsLive(realm: runtime.Context) bool {
    return realm.hasEngine();
}
const Returns = core.custom_element_returns.PendingReturns(runtime.Context, engine.Owned);
pub const AgentState = core.custom_element_agent.AgentState(*runtime.Instance, runtime.Context, Reaction, engine.Owned, ElementHold, Returns, realmIsLive);

/// An element a custom element reaction record, or the upgrade constructing
/// it, holds for script: refcount design 2.4's GCReachableRef in shadow mode
/// (lane refcount5, step 5e). A strong root on the element's wrapper - made
/// by engine.retainValue, which wraps an element script never saw: the
/// shadow-mode net, since until counts decide a tree with no wrapper is
/// freed with its collected root - and one counted reference
/// (node_holds.CountedRef). WebKit keeps a queued element with
/// `Vector<Ref<Element>, 4> m_elements` (CustomElementQueue, dom/
/// CustomElementReactionQueue.h) and its wrapper through
/// isInCustomElementReactionQueue, which JSNodeOwner::isReachableFromOpaqueRoots
/// reads for a disconnected node (bindings/js/JSNodeCustom.cpp); an upgrading
/// one with JSCustomElementInterface's `Vector<RefPtr<Element>, 1>
/// m_constructionStack`.
///
/// Chainless and copied by value: every holder lets go before anything can
/// free its element - a record at its agent's quiescence, its cancellation
/// (Element.deinitOwn, before Node.deinit frees the NodeBase), its realm's
/// end (clearRealm runs before the realm's instances are destroyed) or the
/// agent's (releasePending, before its engine goes); an upgrade at its own
/// return - and CountedRef forgets a node whose teardown began.
pub const ElementHold = struct {
    root: engine.Owned,
    counted: node_holds.CountedRef = .{},
    element: *runtime.Instance,

    /// Root `element`'s wrapper and take a counted reference. Runs no
    /// script (AgentState.enqueue's `acquire` contract).
    pub fn take(element: *runtime.Instance) !ElementHold {
        const root = try engine.retainValue(element.ctx, .{ .instance = element });
        var held: ElementHold = .{ .root = root, .element = element };
        held.counted.take(element, instance_bridge.getNodeBase(@ptrCast(element)));
        return held;
    }

    /// Let go, exactly once: the counted reference first, then the root.
    pub fn release(self: ElementHold) void {
        var counted = self.counted;
        counted.release(self.element);
        self.root.release();
    }
};

pub const ElementData = struct {
    state: State,
    definition: ?*Definition,
    is_value: ?[]const u8,
};
pub const ElementSteps = struct {
    get: *const fn (*runtime.Instance) ?ElementData,
    initialize: *const fn (*runtime.Instance, ?[]const u8, ?[]const u8, State) anyerror!void,
    set_state: *const fn (*runtime.Instance, State) void,
    set_definition: *const fn (*runtime.Instance, ?*Definition) void,
    shadow_root_of: *const fn (*runtime.Instance) ?*runtime.Instance,
    mark_enqueued: *const fn (*runtime.Instance) void,
    set_registry: *const fn (*runtime.Instance, ?*runtime.Instance) anyerror!void,
    attach_shadow: *const fn (*runtime.Instance, ShadowRootInit, ?*runtime.Instance) anyerror!*runtime.Instance,
    /// A closed user-agent shadow root on any element (DOM "attach a shadow
    /// root" steps 4-14 without script's checks; dom.svg_use_shadow).
    attach_user_agent_shadow: *const fn (*runtime.Instance) anyerror!*runtime.Instance,
};
pub const RegistrySelection = union(enum) { default, explicit: ?*runtime.Instance };
/// A platform object kept by a native pointer that an engine edge keeps
/// alive: its slab generation and its realm beside it, so that a lost edge -
/// a replaced wrapper, a teardown order - reads as gone (`get` answers null)
/// rather than as a freed or reissued object. The shape of
/// CustomElementRegistry's ScopedDocument.isLive; the docs' Instance contract
/// ("keep that realm's Context beside it and check it before every
/// dereference").
pub const KeptInstance = struct {
    instance: *runtime.Instance,
    generation: u64,
    realm: runtime.Context,

    pub fn of(instance: *runtime.Instance) KeptInstance {
        return .{ .instance = instance, .generation = runtime.SlabAllocator.generationOf(instance), .realm = instance.ctx };
    }

    /// The instance while it is the one kept: not freed (its slot's
    /// generation moved on), not torn down, and its realm not ended. A
    /// context that never had an engine (native parsing, engine-free tests)
    /// has no realm to end; a retired realm keeps its agent (Node.zig's
    /// storage rule draws the same line).
    pub fn get(self: KeptInstance) ?*runtime.Instance {
        if (runtime.SlabAllocator.generationOf(self.instance) != self.generation) return null;
        if (runtime.instance_lifecycle.isCleanedUp(self.instance)) return null;
        if (!self.realm.hasEngine() and self.realm.agent != null) return null;
        return self.instance;
    }
};

/// A native association plus, where nothing else keeps the registry, an
/// engine-traced edge - never a persistent root. A document/element can
/// outlive its browsing context; defaultView is not its registry. Blink's
/// Document/ElementRareData/ShadowRoot trace the same edge. Read it with
/// `get`: a registry whose keeper went reads null (CE2-M2).
pub const RegistryAssociation = struct {
    kept: ?KeptInstance = null,
    traced: bool = false,

    /// A shadow root's association (CE2-S2); an element keeps a
    /// `RegistryPlace` instead, and this association, in its rare data, only
    /// for a registry the place cannot name. DOM gives a node
    /// a global registry only as its node document's own (flatten element
    /// creation options 3.2.3, importNode 3, clone a single node 2.3, adopt
    /// 3.3.2.4, attachShadow), and the document's association keeps that
    /// registry: such a node draws no edge of its own - one per created
    /// element was a Global waiting in the wrapper cache for every unwrapped
    /// one, or a private property on every wrapped one. Only a registry the
    /// document does not keep - a scoped one, or a global one that is not
    /// `document_registry` - is traced from the node.
    ///
    /// The global case keeps the pointer with its generation rather than
    /// re-reading the node document's registry on `get`. (Written when a
    /// detached node kept no edge to its document, 2026-10-08; since
    /// 79fa02b520e a node's wrapper keeps its parent or, as a root, its
    /// document - node_document.zig - which is what lets an element read its
    /// node document's registry instead: RegistryPlace.) Deviation, stated:
    /// when the document's registry is collected while the node lives, the
    /// node's association reads null where DOM would still answer the old
    /// registry.
    pub fn setForNode(self: *RegistryAssociation, owner: *runtime.Instance, value: ?*runtime.Instance, document_registry: ?*runtime.Instance) engine.Error!void {
        if (value) |registry| {
            if (registry == document_registry and !isScoped(registry)) {
                self.release(owner);
                self.kept = KeptInstance.of(registry);
                return;
            }
        }
        try self.set(owner, value);
    }

    /// A document's own association, and a node's whose registry its
    /// document does not keep: traced from `owner`. Fails when the edge
    /// could not be drawn (engine.traceChildChecked; lane traceerr1), and
    /// then the association is unchanged: the caller frees a registry it
    /// just made, and never hands out one its owner does not keep - its
    /// wrapper, made with no edge, would be collected under the association.
    pub fn set(self: *RegistryAssociation, owner: *runtime.Instance, value: ?*runtime.Instance) engine.Error!void {
        if (value) |registry| {
            if (owner.ctx.hasEngine()) {
                try engine.traceChildChecked(owner, registry, .{ .name = "customElementRegistry" });
                self.traced = true;
            }
        } else self.release(owner);
        self.kept = if (value) |registry| KeptInstance.of(registry) else null;
    }
    /// The registry, or null: none was set, or the one set is gone.
    pub fn get(self: *const RegistryAssociation) ?*runtime.Instance {
        const kept = self.kept orelse return null;
        return kept.get();
    }
    pub fn release(self: *RegistryAssociation, owner: *runtime.Instance) void {
        if (self.traced) engine.forgetTracedChild(owner, .{ .name = "customElementRegistry" });
        self.traced = false;
    }
};
/// Where an element's custom element registry (DOM 4.9, an element's
/// associated "custom element registry") is kept (lane perf3 E1): one byte
/// in the element instead of a 40-byte RegistryAssociation on every one.
///
/// DOM keeps a GLOBAL association equal to the node document's effective
/// global registry: "create an element" takes the document's registry
/// (flatten element creation options 3.2.3, create-for-token step 6 through
/// the intended parent), importNode and "clone a single node" 2.3 take the
/// document's effective global for a global one, and adopt 3.3.2.4 resets a
/// global one to the new document's - and a document's registry, once set,
/// is never replaced (HTML initialize step 2 sets only a null one;
/// Document.ensureGlobalRegistry only a missing one). So that association
/// is read from the node document, which a live node keeps (node_document
/// .zig: the node's edge to its parent or its document). Over the perf
/// pages' 3,039,618 elements it was 86.6% of them; the rest were null, and
/// none was scoped.
///
/// - `none`: null.
/// - `node_document`: the node document's registry, as its effective global
///   registry - so an element whose node document was just changed by adopt
///   (step 3.3.2.1 runs before 3.3.2.4 reads it) reads null in a document
///   with a scoped registry, which is what step 3.3.2.4 would set.
/// - `rare`: any other registry - a scoped one, or a global one that is not
///   the node document's - in the element's rare data, as a
///   RegistryAssociation (traced from the element: nothing else keeps it).
///
/// Blink infers the registry from the tree scope unless NodeRareData holds
/// one (kCustomElementRegistry = 36, core/dom/node_rare_data.h);
/// Element::SetCustomElementRegistry clears that field when the registry is
/// the tree scope's ("we typically can clear the registry field in rare
/// data and have the registry implicitly inferred to save memory",
/// core/dom/element.cc). WebKit keeps two node flags,
/// UsesNullCustomElementRegistry and UsesScopedCustomElementRegistryMap
/// (dom/Node.h), and CustomElementRegistry::registryForElement reads null,
/// a side map, or the tree scope's registry (dom/CustomElementRegistry.h).
/// Crane infers from the node document rather than the tree scope because
/// that is the association DOM defines: a shadow root's registry is the
/// shadow root's own, and an element inside it keeps its own.
pub const RegistryPlace = enum(u2) {
    none,
    node_document,
    rare,

    /// The place `registry` takes on an element whose node document's
    /// registry is `document_registry`: DOM's global association - the
    /// node document's own, unscoped registry - is not stored at all.
    pub fn of(registry: ?*runtime.Instance, document_registry: ?*runtime.Instance) RegistryPlace {
        const value = registry orelse return .none;
        if (value == document_registry and !isScoped(value)) return .node_document;
        return .rare;
    }
};

pub const DocumentSteps = struct {
    set_registry: *const fn (*runtime.Instance, ?*runtime.Instance) anyerror!void,
    ensure_global_registry: *const fn (*runtime.Instance) anyerror!*runtime.Instance,
};
pub const ShadowSteps = struct {
    set_registry: *const fn (*runtime.Instance, ?*runtime.Instance) anyerror!void,
    create: *const fn (*runtime.Instance, ShadowRootInit, ?*runtime.Instance) anyerror!*runtime.Instance,
    clone_flags: *const fn (*runtime.Instance, *runtime.Instance) void,
    available_to_internals: *const fn (*runtime.Instance) bool,
    keeps_registry_null: *const fn (*runtime.Instance) bool,
};
pub const HTMLElementSteps = struct {
    internals: *const fn (*runtime.Instance) ?*runtime.Instance,
    ensure_internals: *const fn (*runtime.Instance) anyerror!*runtime.Instance,
};
pub const InternalsSteps = struct {
    set_target: *const fn (*runtime.Instance, *runtime.Instance) anyerror!void,
    states: *const fn (*runtime.Instance) ?*runtime.Instance,
    validity_flags: *const fn (*runtime.Instance) ValidityFlags,
    refresh_form: *const fn (*runtime.Instance) void,
    append_form_entries: *const fn (*runtime.Instance, *runtime.Instance) anyerror!void,
    validation_state: *const fn (*runtime.Instance) ValidationState,
    disabled_state: *const fn (*runtime.Instance) ?bool,
};
pub const ValiditySteps = struct {
    set_internals: *const fn (*runtime.Instance, *runtime.Instance) anyerror!void,
    set_control: *const fn (*runtime.Instance, *runtime.Instance) anyerror!void,
};
pub const CustomStateSteps = struct {
    set_target: *const fn (*runtime.Instance, *runtime.Instance) anyerror!void,
    has: *const fn (*runtime.Instance, []const u8) bool,
};
pub const Creation = struct {
    document: *runtime.Instance,
    local_name: []const u8,
    namespace: ?[]const u8,
    prefix: ?[]const u8 = null,
    is_value: ?[]const u8 = null,
    synchronous: bool = false,
    registry: RegistrySelection = .default,
};
pub const OwnerSteps = struct {
    has_definitions: *const fn (runtime.Context) bool,
    lookup: *const fn (?*runtime.Instance, ?[]const u8, []const u8, ?[]const u8) ?*Definition,
    definition_for_constructor: *const fn (*runtime.Instance, runtime.Context, runtime.JSValue) ?*Definition,
    create: *const fn (Creation) anyerror!*runtime.Instance,
    try_upgrade: *const fn (*runtime.Instance) void,
    enqueue_callback: *const fn (*runtime.Instance, CallbackType, CallbackArgs) void,
    cancel_element: *const fn (*runtime.Instance) void,
    is_scoped: *const fn (*runtime.Instance) bool,
    associate_document: *const fn (*runtime.Instance, *runtime.Instance) anyerror!void,
};
/// HTML 4.10.18.3 "reset the form owner" and the disabled state of
/// form-associated custom elements, where a mutation can change them
/// (html/custom_elements/form_owner.zig; CE2-S1).
pub const FormSteps = struct {
    subtree_moved: *const fn (node: *runtime.Instance, old_parent: ?*runtime.Instance, new_parent: ?*runtime.Instance) void,
    attribute_changed: *const fn (element: *runtime.Instance, local_name: []const u8, old_value: ?[]const u8, new_value: ?[]const u8) void,
};
const Implementation = struct { form: ?FormSteps = null, element: ?ElementSteps = null, owner: ?OwnerSteps = null, document: ?DocumentSteps = null, shadow: ?ShadowSteps = null, html_element: ?HTMLElementSteps = null, internals: ?InternalsSteps = null, custom_states: ?CustomStateSteps = null, validity: ?ValiditySteps = null };
// process-wide: immutable function pointers installed at process start; all mutable data belongs to elements or agents, so many Browsers and threads share no reaction state
var implementation: Hook(Implementation) = .init(.{});

pub fn installElement(steps: ElementSteps) void {
    implementation.installField("element", steps);
}
pub fn installOwner(steps: OwnerSteps) void {
    implementation.installField("owner", steps);
}
pub fn installForm(steps: FormSteps) void {
    implementation.installField("form", steps);
}
pub fn installDocument(steps: DocumentSteps) void {
    implementation.installField("document", steps);
}
pub fn installShadow(steps: ShadowSteps) void {
    implementation.installField("shadow", steps);
}
pub fn installHTMLElement(steps: HTMLElementSteps) void {
    implementation.installField("html_element", steps);
}
pub fn installInternals(steps: InternalsSteps) void {
    implementation.installField("internals", steps);
}
pub fn installCustomStates(steps: CustomStateSteps) void {
    implementation.installField("custom_states", steps);
}
pub fn installValidity(steps: ValiditySteps) void {
    implementation.installField("validity", steps);
}
pub fn setValidityInternals(validity: *runtime.Instance, internals: *runtime.Instance) !void {
    return (implementation.read().validity orelse return error.InvalidStateError).set_internals(validity, internals);
}
pub fn setValidityControl(validity: *runtime.Instance, control: *runtime.Instance) !void {
    return (implementation.read().validity orelse return error.InvalidStateError).set_control(validity, control);
}
pub fn validityFlags(internals: *runtime.Instance) ValidityFlags {
    return (implementation.read().internals orelse return .{}).validity_flags(internals);
}
pub fn validationState(element: *runtime.Instance) ValidationState {
    return (implementation.read().internals orelse return .inapplicable).validation_state(element);
}
pub fn disabledState(element: *runtime.Instance) ?bool {
    return (implementation.read().internals orelse return null).disabled_state(element);
}
pub fn setCustomStatesTarget(states: *runtime.Instance, target: *runtime.Instance) !void {
    return (implementation.read().custom_states orelse return error.InvalidStateError).set_target(states, target);
}
/// DOM's defined-element definition and HTML 4.16.3: registry association
/// does not affect whether an uncustomized or custom element is defined.
pub fn isDefined(element: *runtime.Instance) bool {
    const data = get(element) orelse return false;
    return data.state == .uncustomized or data.state == .custom;
}
/// HTML :state() reads the target's states without materializing internals.
pub fn matchesState(element: *runtime.Instance, name: []const u8) bool {
    const internals = attachedInternals(element) orelse return false;
    const states = (implementation.read().internals orelse return false).states(internals) orelse return false;
    return (implementation.read().custom_states orelse return false).has(states, name);
}
pub fn attachedInternals(element: *runtime.Instance) ?*runtime.Instance {
    return (implementation.read().html_element orelse return null).internals(element);
}
pub fn ensureInternals(element: *runtime.Instance) !*runtime.Instance {
    return (implementation.read().html_element orelse return error.InvalidStateError).ensure_internals(element);
}
pub fn isFormAssociated(element: *runtime.Instance) bool {
    const data = get(element) orelse return false;
    const definition = data.definition orelse return false;
    return definition.form_associated and data.state == .custom;
}
pub fn refreshForm(element: *runtime.Instance) void {
    if (!isFormAssociated(element)) return;
    refreshFormAfterUpgrade(element);
}
/// HTML upgrade step 11 runs just before step 12 makes the element custom.
/// Ordinary mutations must not expose precustomized elements as form controls.
pub fn refreshFormAfterUpgrade(element: *runtime.Instance) void {
    const internals = ensureInternals(element) catch return;
    (implementation.read().internals orelse return).refresh_form(internals);
}
pub fn appendFormEntries(element: *runtime.Instance, form_data: *runtime.Instance) !void {
    const internals = attachedInternals(element) orelse return;
    return (implementation.read().internals orelse return error.InvalidStateError).append_form_entries(internals, form_data);
}
pub fn setInternalsTarget(internals: *runtime.Instance, target: *runtime.Instance) !void {
    return (implementation.read().internals orelse return error.InvalidStateError).set_target(internals, target);
}
pub fn setElementRegistry(element: *runtime.Instance, registry: ?*runtime.Instance) !void {
    return (implementation.read().element orelse return error.InvalidStateError).set_registry(element, registry);
}
pub fn setDocumentRegistry(document: *runtime.Instance, registry: ?*runtime.Instance) !void {
    return (implementation.read().document orelse return error.InvalidStateError).set_registry(document, registry);
}
pub fn ensureGlobalRegistry(document: *runtime.Instance) !*runtime.Instance {
    return (implementation.read().document orelse return error.InvalidStateError).ensure_global_registry(document);
}
pub fn setShadowRegistry(shadow: *runtime.Instance, registry: ?*runtime.Instance) !void {
    return (implementation.read().shadow orelse return error.InvalidStateError).set_registry(shadow, registry);
}
pub fn attachShadow(host: *runtime.Instance, options: ShadowRootInit, registry: ?*runtime.Instance) !*runtime.Instance {
    return (implementation.read().element orelse return error.InvalidStateError).attach_shadow(host, options, registry);
}
/// `host`'s user-agent shadow root, attached now if it has none (closed;
/// Blink's Element::CreateUserAgentShadowRoot). SVG 2 5.5.1's use-element
/// shadow tree (dom.svg_use_shadow).
pub fn attachUserAgentShadow(host: *runtime.Instance) !*runtime.Instance {
    return (implementation.read().element orelse return error.InvalidStateError).attach_user_agent_shadow(host);
}
pub fn createShadow(host: *runtime.Instance, options: ShadowRootInit, registry: ?*runtime.Instance) !*runtime.Instance {
    return (implementation.read().shadow orelse return error.InvalidStateError).create(host, options, registry);
}
pub fn cloneShadowFlags(source: *runtime.Instance, copy: *runtime.Instance) void {
    (implementation.read().shadow orelse return).clone_flags(source, copy);
}
pub fn shadowAvailableToInternals(shadow: *runtime.Instance) bool {
    return (implementation.read().shadow orelse return false).available_to_internals(shadow);
}
pub fn shadowKeepsRegistryNull(shadow: *runtime.Instance) bool {
    return (implementation.read().shadow orelse return false).keeps_registry_null(shadow);
}
/// `node` was inserted (`old_parent` null), removed (`new_parent` null) or
/// moved; the tree is in its new shape.
pub fn formSubtreeMoved(node: *runtime.Instance, old_parent: ?*runtime.Instance, new_parent: ?*runtime.Instance) void {
    (implementation.read().form orelse return).subtree_moved(node, old_parent, new_parent);
}
/// An attribute in no namespace changed on `element`.
pub fn formAttributeChanged(element: *runtime.Instance, local_name: []const u8, old_value: ?[]const u8, new_value: ?[]const u8) void {
    (implementation.read().form orelse return).attribute_changed(element, local_name, old_value, new_value);
}
/// DOM's effective global custom element registry: a scoped registry yields null.
pub fn effectiveGlobal(registry: ?*runtime.Instance) ?*runtime.Instance {
    const value = registry orelse return null;
    return if (isScoped(value)) null else value;
}
pub fn isScoped(registry: *runtime.Instance) bool {
    return (implementation.read().owner orelse return false).is_scoped(registry);
}
pub fn associateDocument(registry: *runtime.Instance, document: *runtime.Instance) !void {
    return (implementation.read().owner orelse return error.InvalidStateError).associate_document(registry, document);
}
pub fn get(element: *runtime.Instance) ?ElementData {
    return (implementation.read().element orelse return null).get(element);
}
/// DOM create-an-element's prefix, is value and custom-element state.
pub fn initialize(element: *runtime.Instance, prefix: ?[]const u8, is_value: ?[]const u8, state: State) !void {
    return (implementation.read().element orelse return error.InvalidStateError).initialize(element, prefix, is_value, state);
}
pub fn setState(element: *runtime.Instance, state: State) void {
    (implementation.read().element orelse return).set_state(element, state);
    @import("style/engine.zig").dynamicStateChanged(element);
}
pub fn setDefinition(element: *runtime.Instance, definition: ?*Definition) void {
    (implementation.read().element orelse return).set_definition(element, definition);
}
/// DOM's shadow root concept, including closed roots. The IDL shadowRoot
/// getter deliberately hides closed roots and cannot serve tree algorithms.
pub fn shadowRootOf(element: *runtime.Instance) ?*runtime.Instance {
    return (implementation.read().element orelse return null).shadow_root_of(element);
}
pub fn markEnqueued(element: *runtime.Instance) void {
    (implementation.read().element orelse return).mark_enqueued(element);
}
pub fn cancelElement(element: *runtime.Instance) void {
    (implementation.read().owner orelse return).cancel_element(element);
}
/// The registry is explicit: lookup never substitutes an entered realm.
pub fn lookup(registry: ?*runtime.Instance, namespace: ?[]const u8, local_name: []const u8, is_value: ?[]const u8) ?*Definition {
    return (implementation.read().owner orelse return null).lookup(registry, namespace, local_name, is_value);
}
/// HTMLConstructor's registry lookup uses SameValue on the constructor.
pub fn definitionForConstructor(registry: *runtime.Instance, realm: runtime.Context, constructor: runtime.JSValue) ?*Definition {
    return (implementation.read().owner orelse return null).definition_for_constructor(registry, realm, constructor);
}
pub fn create(options: Creation) !*runtime.Instance {
    return (implementation.read().owner orelse return error.InvalidStateError).create(options);
}
pub fn tryUpgrade(element: *runtime.Instance) void {
    (implementation.read().owner orelse return).try_upgrade(element);
}
pub fn hasDefinitions(realm: runtime.Context) bool {
    return (implementation.read().owner orelse return false).has_definitions(realm);
}
pub fn enqueueCallback(element: *runtime.Instance, kind: CallbackType, args: CallbackArgs) void {
    (implementation.read().owner orelse return).enqueue_callback(element, kind, args);
}
