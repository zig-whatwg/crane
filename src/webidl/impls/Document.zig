//! Implementation for Document interface
//!
//! Spec: https://dom.spec.whatwg.org/#interface-document
//! WHATWG DOM Standard §4.6
//!
//! Document represents the entire HTML or XML document. Conceptually, it is
//! the root of the tree, and provides the primary access to the
//! document's data.
//!
//! Migrated from: webidl/src/dom/Document.zig
//!
//! ## Architecture Note (Golden Rule #13)
//!
//! Per Golden Rule #13, impls should call interfaces, not other impls.
//! This file uses interfaces for factory method calls (call_constructor, etc.);
//! a node's type is its interface's, set by the generated construction chain.

const std = @import("std");
const log = std.log.scoped(.document_impl);
const refcount_log = std.log.scoped(.refcount);
const runtime = @import("runtime");
const engine = @import("engine");
const dom_creation = @import("dom").node_creation;
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const url_mod = @import("url");
const Document = interfaces.Document;

// Use shared InstanceRegistry utility for internal state management
const utils = webidl.utils;
const Registry = document_state.Registry;

// A node's node document, set through Node's step (dom.node_document).
const node_document = @import("dom").node_document;
const dom_lifecycle = @import("dom").document_lifecycle;
const same_object = @import("dom").same_object;

// Import ParentNode mixin for shared ParentNode interface methods
const mixins = @import("mixins");

// Content Security Policy
const csp = @import("csp");
const fetch = @import("fetch");

// HTML module for stylesheet blocking and editing
const html_core = @import("html_core");
const range_boundaries = @import("dom").range_boundaries;
const names = @import("dom").names;
const attr_nodes = @import("dom").attr_nodes;
const traversal = @import("dom").traversal;
const live_collections = @import("dom").live_collections;
const OriginRecord = @import("dom").origin_record.OriginRecord;
const SandboxingFlagSet = @import("dom").sandboxing.SandboxingFlagSet;
const editing = html_core.editing;

pub const State = Document.State;

pub const ImplError = error{
    NotImplemented,
    InvalidStateError,
    NotSupportedError,
    HierarchyRequestError,
    NotFoundError,
    OutOfMemory,
};

/// Document's state TYPES are dom.document_state's (impls batch 7: the type
/// moves, the state stays this impl's). The names stay here as aliases.
const document_state = @import("dom").document_state;

/// Document format type enumeration
pub const DocType = document_state.DocType;

/// A document's mode.
///
/// Spec: https://dom.spec.whatwg.org/#concept-document-mode
pub const Mode = document_state.Mode;

/// Speculation rule eagerness levels - defined with the hook html's script
/// processing model hands prefetch hints through.
/// Spec: https://html.spec.whatwg.org/multipage/speculative-loading.html#speculation-rule-eagerness
pub const SpeculationEagerness = @import("dom").document_scripts.SpeculationEagerness;

/// Independently owned state behind one Document-owned pointer
/// (dom.document_state.InteractionState).
const InteractionState = document_state.InteractionState;

/// Internal state for Document implementation
/// Spec: https://dom.spec.whatwg.org/#concept-document
pub const InternalState = document_state.InternalState;

fn topLayerState(instance: *runtime.Instance, create: bool) !?*@import("dom").top_layer.State {
    const internal = getInternal(instance) orelse return null;
    if (internal.interaction_state) |shared| if (shared.top_layer) |layer| return layer;
    if (!create) return null;
    const existed = internal.interaction_state != null;
    const shared = try internal.ensureInteractionState();
    errdefer if (!existed) internal.discardEmptyInteractionState(shared);
    const layer = try internal.allocator.create(@import("dom").top_layer.State);
    layer.* = @import("dom").top_layer.State.init(internal.allocator, instance);
    shared.top_layer = layer;
    return layer;
}

fn autofocusState(document: *runtime.Instance, create: bool) ?*@import("dom").document_autofocus.State {
    const internal = getInternal(document) orelse return null;
    if (internal.interaction_state) |shared| if (shared.autofocus) |state| return state;
    if (!create) return null;
    const existed = internal.interaction_state != null;
    const shared = internal.ensureInteractionState() catch return null;
    return @import("dom").document_autofocus.State.ensure(&shared.autofocus, internal.allocator) catch {
        if (!existed) internal.discardEmptyInteractionState(shared);
        return null;
    };
}

/// dom.style's `engine_of`: this document's style engine.
fn styleEngineOf(instance: *runtime.Instance) ?*@import("dom").style.StyleEngine {
    const internal = getInternal(instance) orelse return null;
    return &internal.style_engine;
}

/// dom.style's `media_values`: the environment Media Queries 5 evaluates
/// against for this document. The viewport is what the document's window
/// reports as innerWidth/innerHeight (ruling Q5: the headless default,
/// consistent with them); the screen and the user preferences are the
/// platform's (protocol 6.10.4); scripting follows the document's
/// browsing context and sandbox. A document with no window has no
/// viewport of its own and evaluates against the defaults, scripting none.
fn styleMediaValues(instance: *runtime.Instance) @import("css").media_queries.MediaValues {
    const platform = @import("platform");
    var values: @import("css").media_queries.MediaValues = .{};
    const window = (get_defaultView(instance) catch null) orelse {
        values.scripting = .none;
        return values;
    };
    values.width = @floatFromInt(interfaces.Window.get_innerWidth(window) catch 1024);
    values.height = @floatFromInt(interfaces.Window.get_innerHeight(window) catch 768);
    values.scripting = if (@import("dom").document_scripts.scriptingEnabled(instance)) .enabled else .none;
    // The tab's screen - an emulated device's first (html.screen_info).
    const screen = @import("html").screen_info.ofWindow(window);
    values.device_width = @floatFromInt(screen.width);
    values.device_height = @floatFromInt(screen.height);
    values.resolution = screen.device_pixel_ratio;
    values.color_bits = screen.color_depth / 3;
    if (@import("html").platform_state.of(instance.ctx)) |browser| {
        const preferences = platform.userPreferences(browser);
        values.prefers_color_scheme = if (preferences.color_scheme == .dark) .dark else .light;
        values.prefers_reduced_motion = if (preferences.reduced_motion == .reduce) .reduce else .no_preference;
        values.prefers_contrast = switch (preferences.contrast) {
            .no_preference => .no_preference,
            .more => .more,
            .less => .less,
            .custom => .custom,
        };
        values.forced_colors = preferences.forced_colors;
        values.prefers_reduced_transparency = if (preferences.reduced_transparency == .reduce) .reduce else .no_preference;
    }
    // A host's overrides for the tab win over the platform's answers
    // (html.window.host_overrides: CDP Emulation.setEmulatedMedia, as
    // Blink's InspectorEmulationAgent overrides the page's media type and
    // features).
    if (@import("dom").browser_state.browsingContextOf(window)) |bc| if (bc.getTop().host_overrides.media) |media| {
        if (media.media_type) |media_type| values.media_type = switch (media_type) {
            .screen => .screen,
            .print => .print,
        };
        if (media.color_scheme) |scheme| values.prefers_color_scheme = switch (scheme) {
            .light => .light,
            .dark => .dark,
        };
        if (media.reduced_motion) |motion| values.prefers_reduced_motion = switch (motion) {
            .no_preference => .no_preference,
            .reduce => .reduce,
        };
        if (media.contrast) |contrast| values.prefers_contrast = switch (contrast) {
            .no_preference => .no_preference,
            .more => .more,
            .less => .less,
            .custom => .custom,
        };
        if (media.forced_colors) |forced| values.forced_colors = forced;
        if (media.reduced_transparency) |rt| values.prefers_reduced_transparency = switch (rt) {
            .no_preference => .no_preference,
            .reduce => .reduce,
        };
        if (media.inverted_colors) |inv| values.inverted_colors = switch (inv) {
            .none => .none,
            .inverted => .inverted,
        };
        if (media.color_gamut) |gamut| values.color_gamut = switch (gamut) {
            .srgb => .srgb,
            .p3 => .p3,
            .rec2020 => .rec2020,
        };
        if (media.dynamic_range) |dr| values.dynamic_range = switch (dr) {
            .standard => .standard,
            .high => .high,
        };
        if (media.reduced_data) |rd| values.prefers_reduced_data = switch (rd) {
            .no_preference => .no_preference,
            .reduce => .reduce,
        };
    };
    // CSS Color Adjustment 1 section 5.1 "get emulated forced colors theme
    // data": the document's node navigable's top-level traversable's. Not
    // "none": forced colors mode is active with that theme's section 5.2
    // palette, and prefers-color-scheme matches the palette (Media Queries 5
    // section 12.4: "if the forced color palette chosen by the user fits
    // within one of the color schemes ..., the corresponding value must also
    // match"; Chrome 158 answers both so under CDP's emulation, lane icon2's
    // probe).
    if (@import("dom").browser_state.browsingContextOf(window)) |bc| switch (bc.getTop().host_overrides.emulatedForcedColorsTheme()) {
        .none => {},
        .light => {
            values.forced_colors = true;
            values.prefers_color_scheme = .light;
        },
        .dark => {
            values.forced_colors = true;
            values.prefers_color_scheme = .dark;
        },
    };
    return values;
}

/// An object the document makes once, keeps in its own state and hands out as
/// the same object for its whole life - getSelection()'s Selection,
/// document.all, document.fonts, document.styleSheets - kept alive from the
/// first hand-out until the document goes. One mechanism with Element's
/// shadow root: see `same_object.KeptChild`.
const KeptChild = same_object.KeptChild;

/// Get the internal state from an instance
/// Made public for use by HTMLParser, DOMParser, and other modules that need
/// access to document internals for DOM construction.
pub fn getInternal(instance: *runtime.Instance) ?*InternalState {
    return Registry.get(instance);
}

/// dom.refcount: `document`'s two counts, or null for an instance that is no
/// live Document.
fn countsOf(document: *runtime.Instance) ?*@import("dom").refcount.DocumentCounts {
    const internal = getInternal(document) orelse return null;
    return &internal.refcounts;
}

/// dom.tree_ordered_map (domindex1): `document`'s maps, or null for an
/// instance that is no live Document.
fn treeIndexOf(document: *runtime.Instance) ?*@import("dom").tree_ordered_map.Maps {
    const internal = getInternal(document) orelse return null;
    return &internal.tree_index;
}

/// dom.policy_containers: `document`'s policy container.
fn policyContainerOf(document: *runtime.Instance) ?*fetch.internal.PolicyContainer {
    const internal = getInternal(document) orelse return null;
    return &internal.policy_container;
}

/// dom.policy_containers: both policies, owned by this Document.
fn permissionsPolicyOf(document: *runtime.Instance) ?*html_core.permissions_policy.Policies {
    const internal = getInternal(document) orelse return null;
    const shared = internal.interaction_state orelse return null;
    return shared.permissions_policy;
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    @import("dom").shadow_hosts.install(.{ .next_scope_serial = &nextTreeScopeSerial });
    @import("dom").top_layer.install(.{ .get = &topLayerState });
    // The editing commands' per-document state is freed with the document
    // (dom.editor_states): the editing subsystem installs its step.
    editing.executor.installHooks();
    // Its states left at its Browser's end (Browser.deinit).
    @import("dom").teardown_sweeps.install(.documents, &sweepRemaining);
    // The style engine this document keeps, and the media environment its
    // elements are styled in (lane style1).
    @import("dom").style.hooks.install(.{ .engine_of = &styleEngineOf, .media_values = &styleMediaValues, .document_adopted_sheets = &adoptedSheetsOf, .environment_revision = &@import("dom").style.environment_variables.revision });
    @import("dom").template_contents.install(.{ .owner_document = &templateOwnerDocument, .existing_owner_document = &existingTemplateOwnerDocument });
    @import("dom").refcount.install(.{ .document_counts = &countsOf });
    // domindex1: its tree scope's ID and named-property maps.
    @import("dom").tree_ordered_map.installDocument(&treeIndexOf);
    @import("dom").custom_elements.installDocument(.{
        .set_registry = &setCustomElementRegistry,
        .ensure_global_registry = &ensureGlobalRegistry,
    });
    @import("dom").document_lifecycle.install(.{
        .autofocus = &autofocusState,
        .rendering = .{
            .of = &renderBlockingElements,
            .allows_adding = &allowsAddingRenderBlockers,
            .current_time_ms = &renderBlockingTime,
            .on_parser_stack = &renderingOnParserStack,
        },
        .associate_parser = &lifecycleAssociateParser,
        .discard_parser = &lifecycleDiscardParser,
        .drop_unobserved_lifecycle_tasks = &lifecycleDropUnobservedTasks,
        .release_own_references = &lifecycleReleaseOwnReferences,
        .parser_finished = &lifecycleParserFinished,
        .finish_without_parser = &lifecycleFinishWithoutParser,
        .parsing_stopped = &lifecycleParsingStopped,
        .finish_loading = &lifecycleFinishLoading,
        .load_delay_may_have_ended = &lifecycleLoadDelayMayHaveEnded,
        .script_load_delay_may_have_ended = &lifecycleScriptLoadDelayMayHaveEnded,
        .script_delivery_discarded = &lifecycleScriptDeliveryDiscarded,
        .delays_load_event = &lifecycleDelaysLoadEvent,
        .load_under_way = &lifecycleLoadUnderWay,
        .is_ready_for_post_load_tasks = &lifecycleIsReadyForPostLoadTasks,
        .set_print_when_loaded = &lifecycleSetPrintWhenLoaded,
        .mark_ready_for_post_load_tasks = &lifecycleMarkReadyForPostLoadTasks,
        .is_completely_loaded = &lifecycleIsCompletelyLoaded,
        .is_initial_about_blank = &lifecycleIsInitialAboutBlank,
        .mark_initial_about_blank = &lifecycleMarkInitialAboutBlank,
        .set_is_initial_about_blank = &lifecycleSetIsInitialAboutBlank,
        .clear_initial_about_blank = &lifecycleClearInitialAboutBlank,
        .is_unloading = &lifecycleIsUnloading,
        .fire_beforeunload = &lifecycleFireBeforeUnload,
        .unload = &lifecycleUnload,
        .abort = &lifecycleAbort,
        .abort_for_navigation = &lifecycleAbortForNavigation,
        .end_load = &lifecycleEndLoad,
        .stop_load = &lifecycleStopLoad,
        .propagate_abort = &lifecyclePropagateAbort,
        .destroy = &lifecycleDestroy,
        .is_destroyed = &lifecycleIsDestroyed,
        .set_about_base_url = &lifecycleSetAboutBaseUrl,
        .about_fallback_base_url = &lifecycleAboutFallbackBaseUrl,
        .declarative_refresh = &lifecycleDeclarativeRefresh,
        .set_iframe_load_in_progress = &lifecycleSetIframeLoadInProgress,
        .is_iframe_load_muted = &lifecycleIsIframeLoadMuted,
        .show_initial_about_blank = &lifecycleShowInitialAboutBlank,
        .delay_load_event = &lifecycleDelayLoadEvent,
        .undelay_load_event = &lifecycleUndelayLoadEvent,
    });
    @import("dom").document_origin.install(.{
        .domain = &originDomain,
        .record = &originRecord,
        .shareable = &shareableOrigin,
    });
    @import("dom").document_language.install(.{
        .get = &pragmaLanguage,
        .set = &setPragmaLanguage,
    });
    // Its policy container, for whatever sets or reads one without naming
    // this impl (navigation, meta referrer, a Window's settings object).
    @import("dom").policy_containers.install(.{ .of = &policyContainerOf, .permissions = &permissionsPolicyOf });
    // A clone of a Document keeps its mode. Installed here, before any
    // Document exists to be cloned.
    @import("dom").cloning_steps.install(&cloningSteps);
    // The target element :target matches and "scroll to the fragment" sets.
    @import("dom").target_element.install(.{ .get = &targetElement, .set = &setTargetElement });
    // The elements :hover and :active rest on (user input sets them), and
    // the removing steps that pass them on when their element leaves.
    @import("dom").pointer_states.install(.{ .get = &pointerState, .set = &setPointerState, .get_all = &pointerStates });
    @import("dom").mutation.registerRemovingStepsCallback(&@import("dom").pointer_states.removingSteps) catch @panic("pointer state removing steps allocation");
    // A moved element under the pointer loses :hover as the browsers' next
    // hit test makes it (dom.pointer_states.movingSteps).
    @import("dom").mutation.registerMovingStepsCallback(&@import("dom").pointer_states.movingSteps) catch @panic("pointer state moving steps allocation");
    // User input (testdriver lane): the focusing steps designate a document's
    // focused area (src/html/focus.zig), and a top-level traversable's system
    // visibility state updates its documents' visibility state, through these
    // hooks.
    @import("dom").focused_area.install(.{ .get = &focusedArea, .set = &setFocusedArea, .start_range = &sequentialStartRange, .select_start = &selectSequentialStart, .clear_start = &clearSequentialStart });
    // HTML removing steps step 2: a removed focused area becomes the
    // viewport at the removal (html.focus.removingSteps).
    @import("dom").mutation.registerRemovingStepsCallback(&@import("html").focus.removingSteps) catch @panic("focus removing steps allocation");
    // HTML "update the rendering" step 6: reveal (dom.update_the_rendering).
    @import("dom").update_the_rendering.installStep(.reveal, &revealStep);
    // Step 12: Fullscreen "run the fullscreen steps"; the fullscreen
    // removing steps and its unloading document cleanup step ("fully exit
    // fullscreen") - html.fullscreen's. A document's alone: a worker's end
    // never runs it (dom.unloading_cleanup, lane crash1).
    @import("dom").update_the_rendering.installStep(.fullscreen, &fullscreenStep);
    @import("dom").mutation.registerRemovingStepsCallback(&@import("html").fullscreen.removingSteps) catch @panic("fullscreen removing steps allocation");
    @import("dom").unloading_cleanup.installDocumentOnly(&@import("html").fullscreen.unloadingCleanup);
    // The platform's layout of a document ends with it (protocol 6.9
    // discardLayout; html.platform_state).
    @import("dom").unloading_cleanup.installDocumentOnly(&@import("html").platform_state.unloadingCleanup);
    @import("dom").visibility_state.install(.{ .update = &updateVisibilityStateFromHook, .set_initial = &setInitialVisibilityStateFromHook });
    // The selector matchers ask whether an element matches :focus,
    // :focus-within and :focus-visible through this one (html.focus, which
    // applies the focus fixup rule as activeElement does).
    const focus = @import("html").focus;
    @import("dom").focus_matching.install(.{
        .matches_focus = &focus.matchesFocus,
        .matches_focus_within = &focus.matchesFocusWithin,
        .matches_focus_visible = &focus.matchesFocusVisible,
        .focus_visible_revision = &focus.focusVisibleRevision,
    });
    // html's script processing model reaches a document's script state.
    installScriptHooks();
    // The event loop runs a task only while its document is fully active,
    // keeps it while the document may be again, and drops it once it cannot.
    @import("dom").document_activity.install(.{ .activity = &documentActivity });
    // "Make document unsalvageable", from the steps that end what a cached
    // document could not keep (WebSocket, LockManager, the navigation code).
    @import("dom").bfcache.install(.{
        .make_unsalvageable = &makeUnsalvageable,
        .blocking_details = &bfcacheBlockingDetails,
        .may_keep = &bfcacheMayKeep,
        .intend_to_keep = &bfcacheIntendToKeep,
        .is_kept = &bfcacheIsKept,
        .reactivate = &bfcacheReactivate,
    });
}

/// The template contents owner document `internal`'s document made, while
/// it is still that object (its slab generation), or null.
fn madeTemplateOwner(internal: *InternalState) ?*runtime.Instance {
    const rare = internal.rareData() orelse return null;
    const owner = rare.template_owner_document orelse return null;
    return if (runtime.SlabAllocator.generationOf(owner) == rare.template_owner_generation) owner else null;
}

fn existingTemplateOwnerDocument(document: *runtime.Instance) ?*runtime.Instance {
    const internal = getInternal(document) orelse return null;
    // HTML 4.12.3: this is the existing relation, never its creating algorithm.
    if (internal.is_template_owner_document) return document;
    return madeTemplateOwner(internal);
}

fn templateOwnerDocument(document: *runtime.Instance) !*runtime.Instance {
    const internal = getInternal(document) orelse return error.InvalidStateError;
    // Appropriate template contents owner document, step 1.
    if (internal.is_template_owner_document) return document;
    if (internal.rareData()) |rare| if (rare.template_owner_document) |owner| return owner;
    // The rare data that keeps it first: nothing to undo if it fails.
    const rare = try internal.ensureRareData(document);
    // Steps 1.1.1–1.1.3: create in the same realm, with no browsing context.
    // WebKit Document::ensureTemplateDocument keeps this state per document.
    const owner = try call_constructor(document.ctx);
    errdefer Document.deinit(owner);
    const owner_internal = getInternal(owner) orelse return error.InvalidStateError;
    owner_internal.is_template_owner_document = true;
    owner_internal.doc_type = internal.doc_type;
    owner_internal.scripting_enabled = false;
    // The document keeps it from its wrapper - the edge first (lane
    // traceerr1): a failed one is undone by the errdefer above, before the
    // document names it.
    try engine.traceChildChecked(document, owner, .{ .name = "template owner document" });
    rare.template_owner_document = owner;
    rare.template_owner_generation = runtime.SlabAllocator.generationOf(owner);
    // The document holds its template contents owner document counted
    // (refcount step 5i, H-RC8-DOC-TEMPLATE; WebKit's Document keeps
    // m_templateDocument as a RefPtr<Document>), taking its born reference
    // over, until its own teardown (deinitOwn).
    if (@import("dom").instance_bridge.getNodeBase(@ptrCast(owner))) |base| {
        @import("dom").refcount.holderRef(base);
        @import("dom").refcount.takeOverCreatorReference(base);
    }
    return owner;
}

fn renderBlockingElements(document: *runtime.Instance) ?*@import("dom").document_rendering.ElementSet {
    const internal = getInternal(document) orelse return null;
    return &internal.render_blocking_elements;
}

/// HTML 4.6.8.6 step 5: "on a stack of open elements of an HTML parser
/// whose associated Document is doc" - this document's active parser.
fn renderingOnParserStack(document: *runtime.Instance, element: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    const parser = internal.active_parser orelse return false;
    return parser.isOnStackOfOpenElements(element);
}

/// HTML 3.1.6: content type text/html, with no body or frameset child of
/// the HTML document element. Read the current tree, not parser readiness.
fn allowsAddingRenderBlockers(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    return @import("dom").document_rendering.allowsAdding(internal.content_type.asSlice(), renderingBodyElement(document) != null);
}

fn renderingBodyElement(document: *runtime.Instance) ?*runtime.Instance {
    const html = documentElementOf(document) orelse return null;
    if (!isElementNamed(html, "http://www.w3.org/1999/xhtml", "html")) return null;
    var child = interfaces.Node.get_firstChild(html) catch return null;
    while (child) |node| : (child = interfaces.Node.get_nextSibling(node) catch null) {
        if (isElementNamed(node, "http://www.w3.org/1999/xhtml", "body") or
            isElementNamed(node, "http://www.w3.org/1999/xhtml", "frameset")) return node;
    }
    return null;
}

/// HR-Time current high resolution time in the relevant global. With no
/// Window (native DOM tests), its empty origin is zero.
fn renderBlockingTime(document: *runtime.Instance) f64 {
    const internal = getInternal(document) orelse return 0;
    const window = internal.default_view orelse return 0;
    const settings = @import("dom").global_settings.of(window) orelse return 0;
    const origin_fn = settings.time_origin orelse return 0;
    const origin = origin_fn(window) orelse return 0;
    const hr_time = @import("hr_time");
    const now = hr_time.coarsenTime(hr_time.MonotonicClock.unsafeCurrentTime(), settings.cross_origin_isolated(window));
    const coarsened_origin = hr_time.coarsenTime(@as(i128, origin), settings.cross_origin_isolated(window));
    return hr_time.clock.toMilliseconds(@max(0, now - coarsened_origin));
}

/// dom.document_activity: a task's document classified - fully active ("the
/// active document of a navigable navigable, and either navigable is a
/// top-level traversable or navigable's container document is fully
/// active"), inactive (not fully active, and it may be again: its tasks
/// wait), or gone (it never can be again: its tasks are dropped).
///
/// The container chain is implied, not walked: every way a container
/// document stops being fully active also ends or keeps its frames - a
/// navigation away destroys the leaving document's descendants before the
/// new document becomes active, removal discards them, and the
/// back/forward cache keeps them with their page and is asked first
/// (tests/html/shadowframe1_container_activity_test.zig pins it, lane
/// shadowframe1 [ruling shadowframe1-2]).
///
/// Gone: a destroyed document (HTML "destroy" step 5 removes its tasks); one
/// with no window (createHTMLDocument, DOMParser - never given a browsing
/// context); one whose window is no navigable's active window any more, or
/// whose navigable has closed. Removing a frame discards its navigable and
/// every one inside it (BrowsingContext.discard closes them all), so the
/// container documents need no walk; a frame of a page the back/forward cache
/// keeps (phase C) is inactive, which the cache answers first.
///
/// Inactive: a live, undestroyed document whose navigable is open but shows
/// another document - a document the back/forward cache keeps (phase B), or
/// its Window: a cached page's Window is no navigable's active window
/// (Navigables.ofWindow misses it), so the cache is asked (dom.bfcache.holds)
/// before a Window or Document with no navigable is called gone.
///
/// A global task on a Window names the Window: its associated Document when
/// the task runs is the one asked about (see runtime.EventLoopTask.document).
/// A Window whose navigable moved to another Window and that no cache holds
/// is no navigable's, so gone.
///
/// The navigable's own record, not `Window.document`: the event loop asks
/// with no script running, and the getter's cross-origin check would answer
/// for whichever realm happens to be current - a message to a cross-origin
/// or sandboxed frame was dropped that way (the lesson "A frame's load event
/// has exactly one owner": engine code must not use script's getters).
fn documentActivity(object: *runtime.Instance) @import("dom").document_activity.Activity {
    // A frame of a page the back/forward cache keeps (phase C): its navigable
    // still shows it - only its page is not shown - so the navigable's record
    // below would call it fully active (the document) or gone (the Window,
    // whose container document is no navigable's any more). Inactive: its
    // tasks wait with the page. (No page is cached: the cache answers at once.)
    if (@import("dom").bfcache.holds(object)) return .inactive;
    if (object.stateAs(interfaces.Window.State) != null) {
        const navigable = @import("dom").browser_state.browsingContextOf(object) orelse return cachedOrGone(object);
        if (navigable.is_closed) return .gone;
        const active = navigable.active_document orelse return .fully_active;
        return if (isActiveDocumentFullyActive(@ptrCast(@alignCast(active)))) .fully_active else .gone;
    }
    const internal = getInternal(object) orelse return .gone;
    if (internal.destroyed) return .gone;
    const window = internal.default_view orelse return .gone;
    const navigable = @import("dom").browser_state.browsingContextOf(window) orelse return cachedOrGone(object);
    if (navigable.is_closed) return .gone;
    const active = navigable.active_document orelse return .fully_active;
    if (active == @as(*anyopaque, @ptrCast(object))) return .fully_active;
    return .inactive;
}

/// A Window or Document no navigable shows: inactive when the back/forward
/// cache keeps it (its page may be restored), else gone.
fn cachedOrGone(object: *runtime.Instance) @import("dom").document_activity.Activity {
    return if (@import("dom").bfcache.holds(object)) .inactive else .gone;
}

/// Whether `object` is fully active (`documentActivity`).
fn isFullyActive(object: *runtime.Instance) bool {
    return documentActivity(object) == .fully_active;
}

/// A navigable's active document, as its own state says: neither unloaded nor
/// destroyed.
fn isActiveDocumentFullyActive(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    return !internal.destroyed;
}

/// Document's own construction steps: the generated chain runs Node's first.
///
/// IMPORTANT: Due to state hierarchy complexity, internal state is stored
/// in a global registry rather than in the State struct.
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;

    // The document's origin, a construction fact (DOM: "origin ... an
    // opaque origin" unless its creator says otherwise): the `origin`
    // construction argument is the record of the document whose origin this
    // one's IS - shared, so document.domain set through either changes both
    // - and with none, an origin of its own, which a browsing-context
    // document still derives from its URL and window.
    const given: ?*OriginRecord = if (@hasField(@TypeOf(args), "origin")) args.origin else null;
    const origin = if (given) |record| record.retain() else try OriginRecord.createOwn(allocator);
    errdefer origin.release();

    // Keep the policy pair outside Document's pinned 2048-byte state class.
    // Until registry construction succeeds, this block is uninitialized and
    // the caller still owns any supplied pair (liaison Q30).
    const permissions = try allocator.create(html_core.permissions_policy.Policies);
    errdefer allocator.destroy(permissions);
    // Prepare the existing extension block before the registry too, so
    // either allocation failure leaves the caller's policy pair untouched.
    const shared = try allocator.create(InteractionState);
    errdefer allocator.destroy(shared);

    // Initialize Document's own internal state in registry
    // The registry owns this block, so `Registry.remove` returns it to the
    // arena. With `set` it was dropped from the map and held to process
    // exit - 904 bytes per discarded element, measured.
    const internal = try Registry.createIn(instance, runtime.arenaOf(instance));
    internal.* = InternalState.init(allocator);
    internal.origin = origin;
    // HTML create-and-initialize step 9. The generated chain transfers
    // the pair ONLY once construction succeeds; no fallible work follows.
    permissions.* = if (@hasField(@TypeOf(args), "permissions_policy"))
        args.permissions_policy
    else
        html_core.permissions_policy.Policies.init(allocator, origin);
    shared.* = .{ .permissions_policy = permissions };
    internal.interaction_state = shared;
    // HTML "create and initialize a Document object" step 9, and "create a
    // new browsing context and document" step 15: the active sandboxing flag
    // set the navigation (or the creation flags) gave it - empty otherwise.
    if (@hasField(@TypeOf(args), "sandboxing_flags")) internal.active_sandboxing_flags = args.sandboxing_flags;
    // HTML 3.1.5: a non-navigation document starts complete; navigation's
    // "create and initialize a Document" step 9 starts it loading.
    if (@hasField(@TypeOf(args), "ready_state")) internal.ready_state = args.ready_state;
    if (@hasField(@TypeOf(args), "last_modified")) {
        const last_modified: ?@import("platform").WallTime = args.last_modified;
        if (last_modified) |time| {
            internal.last_modified = time;
            internal.last_modified_known = true;
        }
    }
}

/// What a Document is given at construction (`initWith`): `origin`, the
/// record of the document whose origin it takes (BORROWED - the document
/// retains it), or null for an origin of its own; `sandboxing_flags`, its
/// active sandboxing flag set (a `dom.sandboxing.SandboxingFlagSet`), empty
/// when not given; `ready_state`, its initial HTML readiness; and
/// `last_modified`, the source's optional platform.WallTime (null: unknown);
/// and `permissions_policy`, the owned pair TAKEN only on success.
pub const construction_args = .{ "origin", "sandboxing_flags", "ready_state", "last_modified", "permissions_policy" };

/// dom.target_element: `document`'s target element, or null once the
/// element it names has been freed. A weak link (refcount step 5i: the
/// document's target element never counts): once weak references see
/// garbage, an element of a garbage tree reads as none too.
fn targetElement(document: *runtime.Instance) ?*runtime.Instance {
    const internal = getInternal(document) orelse return null;
    const rare = internal.rareData() orelse return null;
    const link = rare.target_element orelse return null;
    return if (@import("dom").refcount.weakLinkLive(link.instance, link.generation)) link.instance else null;
}

/// dom.target_element: "set document's target element to" `element`.
fn setTargetElement(document: *runtime.Instance, element: ?*runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    // Setting none where none was set needs no rare data. Out of memory
    // the element is not designated, as for a document with no state.
    if (element == null and internal.rareData() == null) return;
    const rare = internal.ensureRareData(document) catch return;
    rare.target_element = if (element) |e| @import("dom").same_object.Link.to(e) else null;
}

/// dom.pointer_states: `document`'s element for `state`, or null once the
/// element it names has been freed.
fn pointerState(document: *runtime.Instance, state: @import("dom").pointer_states.State) ?*runtime.Instance {
    const internal = getInternal(document) orelse return null;
    const rare = internal.rareData() orelse return null;
    const link = switch (state) {
        .hovered => rare.hovered_element,
        .pointed => rare.pointed_element,
        .activated => rare.activated_element,
    } orelse return null;
    return if (link.isLive()) link.instance else null;
}

/// dom.pointer_states: the three states, in State order, in one read.
fn pointerStates(document: *runtime.Instance) [3]?*runtime.Instance {
    const internal = getInternal(document) orelse return .{ null, null, null };
    const rare = internal.rareData() orelse return .{ null, null, null };
    const links = [3]?@import("dom").same_object.Link{ rare.hovered_element, rare.pointed_element, rare.activated_element };
    var out: [3]?*runtime.Instance = .{ null, null, null };
    for (links, 0..) |maybe, i| {
        if (maybe) |link| if (link.isLive()) {
            out[i] = link.instance;
        };
    }
    return out;
}

/// dom.pointer_states: designate `element` (null: nothing) for `state`.
fn setPointerState(document: *runtime.Instance, state: @import("dom").pointer_states.State, element: ?*runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    // Designating nothing where nothing was designated needs no rare data.
    // Out of memory the element is not designated, as for a document with
    // no state.
    if (element == null and internal.rareData() == null) return;
    const rare = internal.ensureRareData(document) catch return;
    const link: ?@import("dom").same_object.Link = if (element) |e| @import("dom").same_object.Link.to(e) else null;
    switch (state) {
        .hovered => rare.hovered_element = link,
        .pointed => rare.pointed_element = link,
        .activated => rare.activated_element = link,
    }
}

/// dom.focused_area: `document`'s focused area, or null for its viewport.
fn focusedArea(document: *runtime.Instance) ?@import("dom").focused_area.Designation {
    const internal = getInternal(document) orelse return null;
    const element = internal.active_element orelse return null;
    return .{ .element = element, .generation = internal.active_element_generation };
}

/// dom.focused_area: designate an element (null: the viewport) as
/// `document`'s focused area.
fn setFocusedArea(document: *runtime.Instance, designation: ?@import("dom").focused_area.Designation) void {
    const internal = getInternal(document) orelse return;
    internal.active_element = if (designation) |d| d.element else null;
    internal.active_element_generation = if (designation) |d| d.generation else 0;
}

/// dom.focused_area: `document`'s sequential focus navigation starting point
/// (HTML 6.6.5) - the live Range `selectSequentialStart` keeps - or null.
fn sequentialStartRange(document: *runtime.Instance) ?*runtime.Instance {
    const internal = getInternal(document) orelse return null;
    const rare = internal.rareData() orelse return null;
    if (rare.sequential_start_unset) return null;
    return rare.sequential_start.get();
}

/// dom.focused_area: unset `document`'s sequential focus navigation
/// starting point (HTML 6.6.5 "sequential navigation" step 7). The range
/// stays the document's; it reads as no point until the next select.
fn clearSequentialStart(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    const rare = internal.rareData() orelse return;
    rare.sequential_start_unset = true;
}

/// dom.focused_area: `element` was focused (or an algorithm moved the point
/// to it), and is `document`'s sequential focus navigation starting point
/// from now on: the document's one live Range for it, made on first use,
/// selects the element's contents -
/// so the DOM's removal steps move it to where the element was when the
/// element, or an ancestor, is removed (Blink: Document::
/// SetSequentialFocusNavigationStartingPoint, which keeps a Range and calls
/// selectNodeContents). Rare data: only a document something was focused
/// in keeps one. It is the document's for its whole life (`KeptChild`): its
/// wrapper keeps the range's, and the document's teardown releases it.
fn selectSequentialStart(document: *runtime.Instance, element: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    // Only a document with a browsing context navigates sequentially.
    if (internal.destroyed or internal.default_view == null) return;
    // An element of another document is no point in this one (Blink: the
    // starting point is cleared for it).
    if ((interfaces.Node.get_ownerDocument(element) catch null) != document) return;
    // Out of memory no starting point is kept, as for a document with none.
    const rare = internal.ensureRareData(document) catch return;
    const range = rare.sequential_start.get() orelse blk: {
        const made = interfaces.Document.call_createRange(document) catch return;
        rare.sequential_start.made(made);
        break :blk made;
    };
    // Out of memory for its edge, likewise (lane traceerr1): the range stays
    // the document's, unwrapped, and the next start draws the edge again.
    rare.sequential_start.handOut(document, range, .{ .name = "sequentialFocusStart" }) catch return;
    interfaces.Range.call_selectNodeContents(range, element) catch {};
    rare.sequential_start_unset = false;
}

/// dom.visibility_state: "update the visibility state" of `document`.
fn updateVisibilityStateFromHook(document: *runtime.Instance, state: @import("dom").visibility_state.State) void {
    if (getInternal(document) == null) return;
    updateVisibilityState(document, switch (state) {
        .visible => ._visible_,
        .hidden => ._hidden_,
    });
}

/// dom.visibility_state: HTML 6.2 "set the initial visibility state" of
/// `document`: "Set document's visibility state to visibilityState" - no
/// event. Step 2's VisibilityStateEntry (timestamp 0) is not queued: Crane
/// has no visibility-state performance entries yet (Chrome alone ships the
/// interface), and "update the visibility state" queues none either.
fn setInitialVisibilityStateFromHook(document: *runtime.Instance, state: @import("dom").visibility_state.State) void {
    const internal = getInternal(document) orelse return;
    internal.visibility_state = switch (state) {
        .visible => ._visible_,
        .hidden => ._hidden_,
    };
    internal.hidden = state == .hidden;
}

/// DOM "clone a single node" step 3.1, for a Document: "set copy's encoding,
/// content type, URL, origin, type, and mode to those of node" - and its
/// allow declarative shadow roots. (Installed through dom.cloning_steps, as
/// Node's clone algorithm may not reach Document's state; a no-op for any
/// other node.)
fn cloningSteps(node: *runtime.Instance, copy: *runtime.Instance, subtree: bool) anyerror!void {
    _ = subtree;
    const source = getInternal(node) orelse return;
    const target = getInternal(copy) orelse return;
    const encoding = try source.encoding.clone(target.allocator);
    target.encoding.deinit(target.allocator);
    target.encoding = encoding;
    const content_type = try source.content_type.clone(target.allocator);
    target.content_type.deinit(target.allocator);
    target.content_type = content_type;
    const url = try target.allocator.dupe(u8, source.url);
    if (target.url.len > 0) target.allocator.free(target.url);
    target.url = url;
    // The copy's origin IS the original's: shared, resolved first so the
    // copy - which has no window - can serialize it.
    try shareOriginInto(target, node);
    target.doc_type = source.doc_type;
    target.mode = source.mode;
    // HTML 3.1.5: cloning creates a non-navigation document. Readiness and
    // a source modification time are not among DOM clone step 3.1's copies.
    target.ready_state = ._complete_;
    // DOM clone step 3.1 also copies "allow declarative shadow roots"
    // (dom/nodes/Node-cloneNode-document-allow-declarative-shadow-roots).
    target.allow_declarative_shadow_roots = source.allow_declarative_shadow_roots or source.default_view != null;
    // Step 2: "Set copy's base URL override to the result of running node's
    // get the base URL" - HTML's document base URL (Node.baseURI's).
    const base = try interfaces.Node.get_baseURI(node);
    defer node.ctx.allocator.free(base);
    try @import("dom").document_internals.setBaseURLOverride(copy, base);
}

/// Get Document's internal state from the registry
/// Alias for getInternal for backward compatibility
pub fn getInternalState(instance: *runtime.Instance) ?*InternalState {
    return Registry.get(instance);
}

/// Set the engine's wrapper for this Document (created in the Document's
/// owning realm). This should be called immediately after creating the
/// Document, before returning it to any other realm. The wrapper ensures
/// cross-realm access works correctly.
pub fn setBoundV8Wrapper(instance: *runtime.Instance, wrapper: *anyopaque) void {
    if (getInternalState(instance)) |internal| {
        internal.bound_v8_wrapper = wrapper;
    }
}

/// Get the V8 wrapper for this Document if one was pre-created.
/// Returns null if no wrapper was set (Document will be wrapped on demand).
pub fn getBoundV8Wrapper(instance: *runtime.Instance) ?*anyopaque {
    const internal = getInternalState(instance) orelse return null;
    return internal.bound_v8_wrapper;
}

/// Document's own teardown: the generated chain runs Node's after it.
pub fn deinitOwn(instance: *runtime.Instance) void {
    if (autofocusState(instance, false)) |state| state.clear();
    if (getInternal(instance)) |internal| internal.clearTopLayer();
    if (getInternal(instance)) |internal| internal.script_delivery_continuation_suppressed = true;
    @import("html").script_execution.discardDocumentScripts(instance);
    // Clean up internal state from registry
    if (Registry.get(instance)) |internal| {
        // Shadow mode (refcount step 3): what the counts would have said.
        // Nodes outside this document's own tree that still name it are
        // the ones step 7 makes its storage wait for.
        if (@import("dom").refcount.diagnosticsOn()) {
            const document_base = @import("dom").instance_bridge.getNodeBase(instance);
            // refcount7: of the nodes in its tree, those whose born reference
            // is still their creator's, and those it alone holds.
            const census = if (document_base) |base| @import("dom").refcount.creatorCensus(base) else @import("dom").refcount.CreatorCensus{};
            refcount_log.warn("document freed: {d} referencing nodes, {d} holds in its tree, {d} foreign holds, {d} creator references in its tree ({d} alone)", .{
                internal.refcounts.referencing_nodes,
                if (document_base) |base| base.subtree_holds -| 1 else 0,
                internal.refcounts.foreign_holds,
                census.holding,
                census.alone,
            });
        }
        engine.forgetTracedChild(instance, .{ .name = "template owner document" });
        // The template contents owner document outlives this document's
        // counted reference on it only as long as something else holds it
        // or a node of it: the counts free it (refcount step 7). Its nodes
        // are this document's templates' contents - freed by this teardown,
        // after this step (Node's part frees the tree) - and the nodes script
        // or a holder took out of them (detached trees of it, which keep it:
        // decision D6). Freed here, before the contents, it was freed under
        // every content node whose teardown reads its node document (an
        // HTMLScriptElement's or HTMLLinkElement's: dom.document_rendering.
        // unblock; lane docfree1). WebKit's Document keeps m_templateDocument
        // as a RefPtr (Document.cpp, Document::ensureTemplateDocument), and
        // the template document is deleted only once no node references it
        // (Document.h, Document::decrementReferencingNodeCount).
        //
        // Where the counts cannot free it - no deferred teardown queue (an
        // engine-less realm), or a closed one - it goes with this document as
        // before: now when nothing else can reach it - no engine realm, no
        // wrapper (the cache is never asked during a coordinated teardown),
        // or, there, no wrapper any more ([wrap_tracking]: its last one
        // finalized, so the realm's sweep has no entry left to free it; lane
        // pageretention1). Else its wrapper frees it.
        if (madeTemplateOwner(internal)) |owner| {
            // This document's counted reference on it ends first
            // (refcount step 5i), unless its teardown began.
            var counts_free = false;
            if (!runtime.instance_lifecycle.isCleanupStarted(owner)) {
                if (@import("dom").instance_bridge.getNodeBase(@ptrCast(owner))) |base| {
                    @import("dom").refcount.holderDeref(base);
                    counts_free = @import("dom").refcount.countsFreeDocument(base);
                }
            }
            if (counts_free) {
                // The counts free it: queued, or held.
            } else if (!instance.ctx.hasEngine() or
                (!runtime.cleanup_coordinator.isContextTearingDown() and !engine.hasWrapper(owner)))
            {
                runtime.Instance.deinit(owner);
            } else if (runtime.cleanup_coordinator.isContextTearingDown() and
                runtime.instance_lifecycle.provablyUnwrapped(engine.capabilities.wrap_tracking != .unsupported, owner))
            {
                @import("dom").node_creation.destroyRoot(owner);
            }
        }
        releaseNativeGlobalRegistry(internal);
        internal.custom_element_registry.release(instance);
        if (internal.editor_state) |editor_state| {
            internal.editor_state = null;
            @import("dom").editor_states.free(editor_state, internal.allocator);
        }
        internal.deinit();
    }
    Registry.remove(instance);
}

/// Constructor implementation
/// DOM §4.6 - new Document()
///
/// "The new Document() constructor steps are to set this's origin to the
/// origin of current global object's associated Document." - shared: the
/// settings object of a Window answers with its associated Document's
/// origin record (dom.global_settings), so a domain set on that document
/// later is this one's too, as in browsers (WebKit's Document constructor
/// takes the context document's SecurityOriginPolicy).
/// Spec: https://dom.spec.whatwg.org/#dom-document-document
pub fn call_constructor(ctx: runtime.Context) !*runtime.Instance {
    const origin: ?*OriginRecord = if (globalOfRealm(ctx)) |global| try @import("dom").global_settings.shareableOriginOf(global) else null;
    const instance = try Document.initWith(ctx.allocator, ctx, .{ .origin = origin, .ready_state = ._complete_ });
    // Until it is returned, the construction holds the node's creator's
    // reference: a failed step frees it - uninserted, unwrapped - through
    // Node's own teardown (dom.node_creation.releaseIfUnwrapped). Its deinit
    // alone was a destructor, not a free: the slot and State stayed until
    // the Browser ended (lane ctor1).
    const generation = runtime.SlabAllocator.generationOf(instance);
    errdefer @import("dom").node_creation.releaseIfUnwrapped(instance, generation);

    // Set default values
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    internal.content_type = try runtime.DOMString.initDupe(ctx.allocator, "application/xml");
    internal.url = try ctx.allocator.dupe(u8, "about:blank");
    internal.encoding = try runtime.DOMString.initDupe(ctx.allocator, "UTF-8");

    // The binding wraps it: its wrapper takes its born reference (refcount7).
    @import("dom").refcount.offerDocument(instance);
    return instance;
}

/// Getter for implementation
/// DOM 4.5: "The implementation getter steps are to return the
/// DOMImplementation object that is associated with this" - made on first
/// need, as Blink's Document::implementation() makes `implementation_`: the
/// object has no state but its document, so when it is made is not
/// observable (4.5.1 makes one "whenever a document is created").
///
/// [SameObject]: the generated interface caches what this makes - the one
/// copy (dom.same_object_cache) - and calls here only while it holds none,
/// so this makes the object and keeps nothing. A second copy here outlived
/// a first read whose wrap failed: the generated cache's object is given
/// back when its edge cannot be drawn, and this copy then named a freed
/// object or kept one nothing freed (lane keptchild1, queue 116).
pub fn get_implementation(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // A DOMImplementation whose associated document is this one (its
    // construction argument).
    return interfaces.DOMImplementation.initWith(internal.allocator, instance.ctx, .{ .document = instance }) catch return error.OutOfMemory;
}

/// Getter for URL
/// DOM §4.6 - Returns document's URL, serialized: dom.document_internals
/// .documentURL (a navigated window document's URL is its realm's, read
/// live), copied for the binding to free.
pub fn get_URL(instance: *runtime.Instance) anyerror!runtime.USVString {
    const url = @import("dom").document_internals.documentURL(instance) orelse return error.InvalidStateError;
    return try instance.ctx.allocator.dupe(u8, url);
}

/// Getter for documentURI
/// DOM §4.6 - Returns document's URL (alias for URL)
pub fn get_documentURI(instance: *runtime.Instance) anyerror!runtime.USVString {
    return get_URL(instance);
}

/// Getter for compatMode
/// DOM §4.6 - Returns "BackCompat" if quirks mode, "CSS1Compat" otherwise
/// For now, always return "CSS1Compat" (standards mode)
pub fn get_compatMode(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // HTML: "1. If this is in quirks mode, then return "BackCompat".
    // 2. Return "CSS1Compat"." (Limited-quirks is "CSS1Compat".)
    return runtime.DOMString.initInterned(if (internal.mode == .quirks) "BackCompat" else "CSS1Compat");
}

/// Getter for characterSet
/// DOM §4.6 - Returns document's encoding
pub fn get_characterSet(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Clone to transfer ownership to caller (interface layer will free)
    return try internal.encoding.clone(instance.ctx.allocator);
}

/// Getter for charset
/// DOM §4.6 - Historical alias for characterSet
pub fn get_charset(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return get_characterSet(instance);
}

/// Getter for inputEncoding
/// DOM §4.6 - Historical alias for characterSet
pub fn get_inputEncoding(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return get_characterSet(instance);
}

/// Getter for contentType
/// DOM §4.6 - Returns document's content type
pub fn get_contentType(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Clone to transfer ownership to caller (interface layer will free)
    return try internal.content_type.clone(instance.ctx.allocator);
}

/// Getter for doctype
/// DOM §4.6 - Returns the DocumentType node or null
pub fn get_doctype(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    // DOM's getter returns the document's doctype CHILD, or null. A parser
    // cache can still name a removed child and must not supply a fallback.
    var child = try interfaces.Node.get_firstChild(instance);
    while (child) |node| : (child = try interfaces.Node.get_nextSibling(node)) {
        if (try interfaces.Node.get_nodeType(node) == interfaces.Node.get_DOCUMENT_TYPE_NODE()) return node;
    }
    return null;
}

/// DOM's document element is its element child, or null. Every construction
/// path links that child before caching it (hd-document-root-writers.html).
/// Reading the tree also sees removal and replacement immediately, whereas
/// the parser's remembered pointer can name a detached element.
/// Spec: https://dom.spec.whatwg.org/#document-element
fn documentElementOf(instance: *runtime.Instance) ?*runtime.Instance {
    var child = interfaces.Node.get_firstChild(instance) catch return null;
    while (child) |node| : (child = interfaces.Node.get_nextSibling(node) catch return null) {
        if ((interfaces.Node.get_nodeType(node) catch 0) == interfaces.Node.get_ELEMENT_NODE()) return node;
    }
    return null;
}

pub fn get_documentElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    return documentElementOf(instance);
}

/// Getter for fragmentDirective
pub fn get_fragmentDirective(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for prerendering
/// Returns whether this document is currently in prerendering mode.
/// In a server-side/headless context, this is always false.
pub fn get_prerendering(instance: *runtime.Instance) anyerror!bool {
    _ = instance;
    return false;
}

/// Getter for fullscreenEnabled (Fullscreen 3): "true if this is allowed to
/// use the "fullscreen" feature and fullscreen is supported, and false
/// otherwise" (html.fullscreen). iframe-allowfullscreen.html and
/// iframe-allow.html read it through the frames' permissions policies.
/// Spec: https://fullscreen.spec.whatwg.org/#dom-document-fullscreenenabled
pub fn get_fullscreenEnabled(instance: *runtime.Instance) anyerror!bool {
    return @import("html").fullscreen.fullscreenEnabled(instance);
}

/// Getter for fullscreen (Fullscreen 3, historical): "false if this's
/// fullscreen element is null, and true otherwise".
/// Spec: https://fullscreen.spec.whatwg.org/#dom-document-fullscreen
pub fn get_fullscreen(instance: *runtime.Instance) anyerror!bool {
    return @import("html").fullscreen.fullscreenElementOf(instance) != null;
}

/// Getter for timeline (Web Animations 1 6.9): the default document
/// timeline, the same object for the document's life.
pub fn get_timeline(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return @import("dom").animations.defaultTimeline(instance);
}

/// Getter for pictureInPictureEnabled
/// Returns whether Picture-in-Picture mode is enabled for this document.
/// In a server-side/headless context, this is always false.
pub fn get_pictureInPictureEnabled(instance: *runtime.Instance) anyerror!bool {
    _ = instance;
    return false;
}

/// Getter for wasDiscarded
/// Returns whether this document was discarded.
/// In a server-side/headless context, this is always false.
pub fn get_wasDiscarded(instance: *runtime.Instance) anyerror!bool {
    _ = instance;
    return false;
}

/// Getter for namedFlows
pub fn get_namedFlows(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Getter for rootElement
/// SVG §5.1.2 - Returns the root svg element for SVG documents, null otherwise
pub fn get_rootElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    // SVG 2 "Document interface extensions": rootElement is the document
    // element when that is an svg element, else null (Blink's
    // Document::rootElement is DynamicTo<SVGSVGElement>(documentElement())).
    const root = documentElementOf(instance) orelse return null;
    const root_names = @import("dom").node_creation.elementNames(root) orelse return null;
    const ns = root_names.namespace orelse return null;
    if (!std.mem.eql(u8, ns, "http://www.w3.org/2000/svg") or !std.mem.eql(u8, root_names.local_name, "svg")) return null;
    return root;
}

/// Getter for activeViewTransition
/// View Transitions API - Returns the active ViewTransition or null
/// Spec: https://drafts.csswg.org/css-view-transitions/#dom-document-activeviewtransition
pub fn get_activeViewTransition(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    return @import("dom").view_transitions.activeOf(instance);
}

/// Getter for location
/// HTML §7.7.2 - Returns the Location object for the document
/// Spec: https://html.spec.whatwg.org/multipage/history.html#dom-document-location
/// Returns null if the document is not associated with a browsing context
/// Spec: https://html.spec.whatwg.org/multipage/nav-history-apis.html#dom-document-location
/// "The Document object's location getter steps are to return this's relevant
/// global object's Location object, if this is fully active, and null
/// otherwise."
///
/// Fully active: the document its window still shows, in a browsing context
/// that has not been discarded - removing an iframe discards its context and
/// every one below it, which is what `closed` reports. A document with no
/// window (createHTMLDocument, DOMParser) is not fully active either.
pub fn get_location(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const window = (try get_defaultView(instance)) orelse return null;
    if (interfaces.Window.get_closed(window) catch true) return null;
    const shown = interfaces.Window.get_document(window) catch return null;
    if (shown != instance) return null;
    return interfaces.Window.get_location(window) catch null;
}

/// HTML document.domain's getter.
/// Spec: https://html.spec.whatwg.org/multipage/browsers.html#dom-document-domain
pub fn get_domain(instance: *runtime.Instance) anyerror!runtime.USVString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const allocator = instance.ctx.allocator;
    // 1. "Let effectiveDomain be this's origin's effective domain."
    // 2. "If effectiveDomain is null, then return the empty string."
    // 3. "Return effectiveDomain, serialized." (The binding frees it.)
    return (try effectiveDomain(instance, internal, allocator)) orelse try allocator.dupe(u8, "");
}

/// HTML "effective domain" of `document`'s origin, serialized: its domain
/// when the document.domain setter set one, else its host; null for an
/// opaque origin. OWNED by `allocator`.
fn effectiveDomain(document: *runtime.Instance, internal: *InternalState, allocator: std.mem.Allocator) !?[]u8 {
    if (originDomain(document)) |domain| return try allocator.dupe(u8, domain);
    const serialized = (try serializedOrigin(document, internal, allocator)) orelse return null;
    defer allocator.free(serialized);
    const host = hostOfSerializedOrigin(serialized) orelse return null;
    return try allocator.dupe(u8, host);
}

/// `document`'s origin, serialized: its origin record's - which every
/// document a navigation, a browsing context's creation or another document
/// made was given ("determining the origin", decided once) - else, for a
/// record made unresolved, its URL's; null for an opaque origin. OWNED by
/// `allocator`. Never its window's: the window's origin is this document's
/// (Window.effectiveOrigin reads it here), and asking it back read the copy
/// the window kept of the origin it was created with (lane loadpath1).
fn serializedOrigin(document: *runtime.Instance, internal: *InternalState, allocator: std.mem.Allocator) !?[]u8 {
    if (internal.origin) |record| {
        if (record.serialized) |serialized| {
            if (std.mem.eql(u8, serialized, "null")) return null;
            return try allocator.dupe(u8, serialized);
        }
    }
    const url = try get_URL(document);
    defer document.ctx.allocator.free(url);
    const parsed = (interfaces.URL.call_static_parse(document, url, webidl.Opt(runtime.USVString).notPassed()) catch null) orelse
        return null;
    defer runtime.Instance.deinit(parsed);
    const serialized = try interfaces.URL.get_origin(parsed);
    defer parsed.ctx.allocator.free(serialized);
    if (std.mem.eql(u8, serialized, "null")) return null;
    return try allocator.dupe(u8, serialized);
}

/// The host of a tuple origin's serialization ("scheme://host[:port]"): an
/// IPv6 address keeps its brackets. Null when it has no host.
fn hostOfSerializedOrigin(serialized: []const u8) ?[]const u8 {
    const start = (std.mem.indexOf(u8, serialized, "://") orelse return null) + 3;
    const rest = serialized[start..];
    if (rest.len == 0) return null;
    if (rest[0] == '[') return rest[0 .. (std.mem.indexOfScalar(u8, rest, ']') orelse return null) + 1];
    return rest[0 .. std.mem.indexOfScalar(u8, rest, ':') orelse rest.len];
}

/// HTML "is a registrable domain suffix of or is equal to":
/// `host_suffix_string` against `original_host` (a host, serialized).
fn isRegistrableDomainSuffixOfOrEqualTo(allocator: std.mem.Allocator, host_suffix_string: []const u8, original_host: []const u8) !bool {
    // 1. "If hostSuffixString is the empty string, then return false."
    if (host_suffix_string.len == 0) return false;
    // 2-3. "Let hostSuffix be the result of parsing hostSuffixString. If
    // hostSuffix is failure, then return false."
    const host_suffix = url_mod.host_parser.parseHost(allocator, host_suffix_string, false, null) catch return false;
    defer host_suffix.deinit(allocator);
    const original = url_mod.host_parser.parseHost(allocator, original_host, false, null) catch return false;
    defer original.deinit(allocator);
    const suffix_serialized = try url_mod.host_serializer.serializeHost(allocator, host_suffix);
    defer allocator.free(suffix_serialized);
    const original_serialized = try url_mod.host_serializer.serializeHost(allocator, original);
    defer allocator.free(original_serialized);

    // 4. "If hostSuffix does not equal originalHost, then:"
    if (!std.mem.eql(u8, suffix_serialized, original_serialized)) {
        // 4.1. "If hostSuffix or originalHost is not a domain, then return
        // false." (IP addresses.)
        if (host_suffix != .domain or original != .domain) return false;
        // 4.2. "If hostSuffix, prefixed by U+002E (.), does not match the end
        // of originalHost, then return false."
        if (!endsWithDotted(original_serialized, suffix_serialized)) return false;
        // 4.3. "If hostSuffix equals hostSuffix's public suffix; or
        // hostSuffix, prefixed by U+002E (.), matches the end of
        // originalHost's public suffix, then return false."
        const suffix_public = try url_mod.public_suffix.getPublicSuffix(allocator, host_suffix);
        defer if (suffix_public) |p| allocator.free(p);
        if (suffix_public) |p| {
            if (std.mem.eql(u8, p, suffix_serialized)) return false;
        }
        const original_public = try url_mod.public_suffix.getPublicSuffix(allocator, original);
        defer if (original_public) |p| allocator.free(p);
        if (original_public) |p| {
            if (endsWithDotted(p, suffix_serialized)) return false;
        }
    }
    // 5. "Return true."
    return true;
}

/// Whether `suffix`, prefixed by ".", matches the end of `host`.
fn endsWithDotted(host: []const u8, suffix: []const u8) bool {
    return host.len > suffix.len and std.mem.endsWith(u8, host, suffix) and host[host.len - suffix.len - 1] == '.';
}

/// dom.document_language: the Document-owned pragma default, or null.
fn pragmaLanguage(document: *runtime.Instance) ?[]const u8 {
    const internal = getInternal(document) orelse return null;
    const rare = internal.rareData() orelse return null;
    return rare.pragma_language;
}

fn setPragmaLanguage(document: *runtime.Instance, language: []const u8) @import("dom").document_language.Error!void {
    const internal = getInternal(document) orelse return error.InvalidStateError;
    const rare = try internal.ensureRareData(document);
    const owned = try internal.allocator.dupe(u8, language);
    if (rare.pragma_language) |old| internal.allocator.free(old);
    rare.pragma_language = owned;
}

/// dom.document_origin: `document`'s origin's domain, or null.
fn originDomain(document: *runtime.Instance) ?[]const u8 {
    const record = originRecord(document) orelse return null;
    return record.domain;
}

/// dom.document_origin: `document`'s origin record (borrowed).
fn originRecord(document: *runtime.Instance) ?*OriginRecord {
    const internal = getInternal(document) orelse return null;
    return internal.origin;
}

/// dom.document_origin: `document`'s origin record, its serialization
/// resolved (borrowed) - what a document made with this one's origin is
/// given.
fn shareableOrigin(document: *runtime.Instance) error{OutOfMemory}!?*OriginRecord {
    const internal = getInternal(document) orelse return null;
    const record = internal.origin orelse return null;
    if (record.serialized == null) {
        const serialized = serializedOrigin(document, internal, internal.allocator) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            // An origin no getter can answer is not known yet: the record
            // stays unresolved, and a document made with it reads its URL.
            else => return record,
        };
        defer if (serialized) |s| internal.allocator.free(s);
        try record.resolve(serialized orelse "null");
    }
    return record;
}

/// Make `target`'s origin `source_document`'s: its own reference goes, and
/// it holds the source's resolved record.
fn shareOriginInto(target: *InternalState, source_document: *runtime.Instance) error{OutOfMemory}!void {
    const record = (try shareableOrigin(source_document)) orelse return;
    const previous = target.origin;
    target.origin = record.retain();
    if (previous) |old| old.release();
}

/// Getter for referrer
/// HTML §7.5.2 - Returns the document's referrer
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-referrer
pub fn get_referrer(instance: *runtime.Instance) anyerror!runtime.USVString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Clone to transfer ownership to caller (interface layer will free)
    return try instance.ctx.allocator.dupe(u8, internal.referrer);
}

/// HTML document.cookie's getter: "" for a cookie-averse Document, a
/// SecurityError for an opaque origin, and otherwise the cookie-string for
/// the document's URL for a "non-HTTP" API - no HttpOnly cookie - UTF-8
/// decoded.
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-cookie
pub fn get_cookie(instance: *runtime.Instance) anyerror!runtime.USVString {
    const allocator = instance.ctx.allocator;
    var target = (try cookieTarget(instance)) orelse return allocator.dupe(u8, "");
    defer target.deinit();
    const cookie_string = try @import("cookiestore").http_integration.generateCookieHeader(allocator, target.jar, .{
        .host = target.parts.host,
        .path = target.parts.path,
        .is_http = false,
        .is_secure = target.parts.secure,
        // RFC 6265bis 5.8.2: the retrieval's same-site status is "same-site"
        // if the document's "site for cookies" is same-site with the
        // top-level origin, otherwise "cross-site" - and 5.8.3 step 3 then
        // returns only cookies whose same-site-flag is "None" (no Strict,
        // Lax or Default one). Chrome: net/cookies/cookie_util.cc
        // ComputeSameSiteContextForScriptGet (GH #464).
        .same_site = if (target.same_site) .strict_or_less else .none,
        // A Profile's jar: the copies in this Browser's cache of its heap,
        // lock-free here (GH #413).
        .memory = @import("dom").browser_state.profileMemoryOf(instance.ctx),
    });
    if (std.unicode.utf8ValidateSlice(cookie_string)) return cookie_string;
    defer allocator.free(cookie_string);
    return utf8DecodeLossy(allocator, cookie_string);
}

/// What document.cookie reads and writes: the user agent's cookie jar and
/// the document's URL (`url` OWNED; `parts` point into it), and whether the
/// document's "site for cookies" is same-site with the top-level origin
/// (`siteForCookiesIsSameSite`).
const CookieTarget = struct {
    jar: *@import("cookiestore").CookieJar,
    url: []const u8,
    parts: @import("cookiestore").RequestUrl,
    same_site: bool,
    allocator: std.mem.Allocator,

    fn deinit(self: *CookieTarget) void {
        self.allocator.free(self.url);
    }
};

/// document.cookie's target for `document`, or null for a cookie-averse
/// Document - one whose browsing context is null, or whose cookie URL's
/// scheme is not an HTTP(S) scheme - or one no user agent jar reaches. An
/// opaque origin is a SecurityError.
///
/// The URL is the cookie URL (dom.global_settings.cookieUrlOf), not the
/// document's current URL: the one it was made with, which pushState and
/// fragment navigations leave, and an about:blank or srcdoc document's
/// creator's. Blink's Document::cookie and WebKit's read their documents'
/// cookie URL, fixed at creation and inherited from the owner document for
/// about:blank (DocumentInit::GetCookieUrl, Document::initSecurityContext);
/// HTML's text says the document's URL, which makes such a frame
/// cookie-averse.
fn cookieTarget(document: *runtime.Instance) !?CookieTarget {
    const internal = getInternal(document) orelse return null;
    if (internal.destroyed) return null;
    const window = internal.default_view orelse return null;
    const allocator = document.ctx.allocator;
    const cookie_url = @import("dom").global_settings.cookieUrlOf(window) orelse return null;
    const url = try allocator.dupe(u8, cookie_url);
    errdefer allocator.free(url);
    if (!std.ascii.startsWithIgnoreCase(url, "http:") and !std.ascii.startsWithIgnoreCase(url, "https:")) {
        allocator.free(url);
        return null;
    }
    const origin = (try serializedOrigin(document, internal, allocator)) orelse return error.SecurityError;
    allocator.free(origin);
    const jar = @import("dom").global_settings.cookieJarOf(window) orelse {
        allocator.free(url);
        return null;
    };
    const parts = @import("cookiestore").RequestUrl.of(url) orelse {
        allocator.free(url);
        return null;
    };
    const same_site = try siteForCookiesIsSameSite(window);
    return .{ .jar = jar, .url = url, .parts = parts, .same_site = same_site, .allocator = allocator };
}

/// RFC 6265bis 5.2.1, as its "non-HTTP" API steps use it (5.7 step 18.1,
/// 5.8.2): whether the "site for cookies" of `window`'s document is same-site
/// with the top-level origin. Steps 3-5 walk the active documents of the
/// document's inclusive ancestor navigables and answer an opaque origin -
/// cross-site - at the first whose origin is not same-site with the
/// top-level origin. "Same site" is an equivalence, so that is exactly HTML's
/// "has cross-site ancestor" of the document's window being false (7.2.2.6:
/// true when any document from this one up to the top is not same site with
/// its parent document), which the window's storage key for non-storage
/// purposes records (Window computes it from its navigable's parents). The
/// one place 5.2.1 differs - an ancestor with the sandboxed origin browsing
/// context flag counts by its URL's origin (steps 2 and 4.1) - cannot reach
/// here: a nested document inherits that flag, and a document whose origin
/// is opaque is a SecurityError before the jar (`cookieTarget`). Chrome
/// computes the frame's SiteForCookies the same way
/// (content/browser/renderer_host/render_frame_host_impl.cc
/// ComputeSiteForCookies). A window with no key is answered cross-site: the
/// answer that shares less.
fn siteForCookiesIsSameSite(window: *runtime.Instance) error{OutOfMemory}!bool {
    const key = (try @import("dom").global_settings.storageKeyForNonStoragePurposesOf(window)) orelse return false;
    return !key.has_cross_site_ancestor;
}

/// Encoding "UTF-8 decode without BOM" of `bytes`, as UTF-8: each invalid
/// sequence becomes U+FFFD. OWNED.
fn utf8DecodeLossy(allocator: std.mem.Allocator, bytes: []const u8) ![]u8 {
    var output: std.ArrayListUnmanaged(u8) = .empty;
    errdefer output.deinit(allocator);
    var i: usize = 0;
    while (i < bytes.len) {
        const length: usize = std.unicode.utf8ByteSequenceLength(bytes[i]) catch 0;
        const valid = length > 0 and i + length <= bytes.len and
            if (std.unicode.utf8Decode(bytes[i .. i + length])) |_| true else |_| false;
        if (valid) {
            try output.appendSlice(allocator, bytes[i .. i + length]);
            i += length;
        } else {
            try output.appendSlice(allocator, "\u{FFFD}");
            i += 1;
        }
    }
    return output.toOwnedSlice(allocator);
}

/// Getter for lastModified
/// HTML - Returns the date and time the document was last modified
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-lastmodified
///
/// Format: "MM/DD/YYYY hh:mm:ss" (local time)
/// Note: Returns current time as default when actual modification time is unavailable
pub fn get_lastModified(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const platform = @import("platform");
    // HTML lastModified: when the source's modification time is not known,
    // use the current time on each read. Blink Document::lastModified follows
    // this same source-or-now, local-calendar, numeric-format sequence:
    // https://github.com/chromium/chromium/blob/main/third_party/blink/renderer/core/dom/document.cc
    const time = if (internal.last_modified_known) internal.last_modified else platform.wallNow();
    return runtime.DOMString.initOwned(try @import("dom").document_last_modified.format(
        instance.ctx.allocator,
        platform.localDateTime(time),
    ));
}

/// Getter for readyState
/// DOM §4.6 - Returns the document's ready state
pub fn get_readyState(instance: *runtime.Instance) anyerror!enums.DocumentReadyState {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.ready_state;
}

/// HTML `document.title`'s getter.
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#document.title
pub fn get_title(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    const allocator = instance.ctx.allocator;

    // Step 1: "If the document element is an SVG svg element, then let value
    // be the child text content of the first SVG title element that is a
    // child of the document element."
    // Step 2: "Otherwise, let value be the child text content of the title
    // element, or the empty string if the title element is null."
    const source: ?*runtime.Instance = if (svgDocumentElement(instance)) |svg|
        firstChildNamed(svg, svg_namespace, "title")
    else
        titleElementOf(instance);
    const value = if (source) |element| try childTextContent(allocator, element) else try allocator.dupe(u8, "");
    defer allocator.free(value);

    // Steps 3-4: "Strip and collapse ASCII whitespace in value. Return value."
    return runtime.DOMString.initOwned(try stripAndCollapseWhitespace(allocator, value));
}

const svg_namespace = "http://www.w3.org/2000/svg";

/// Whether `node` is an element in `namespace` whose local name is
/// `local_name`.
fn isElementNamed(node: *runtime.Instance, namespace: []const u8, local_name: []const u8) bool {
    if ((interfaces.Node.get_nodeType(node) catch 0) != interfaces.Node.get_ELEMENT_NODE()) return false;
    const allocator = node.ctx.allocator;
    var name = interfaces.Element.get_localName(node) catch return false;
    defer name.deinit(allocator);
    if (!std.mem.eql(u8, name.asSlice(), local_name)) return false;
    var element_namespace = (interfaces.Element.get_namespaceURI(node) catch return false) orelse return false;
    defer element_namespace.deinit(allocator);
    return std.mem.eql(u8, element_namespace.asSlice(), namespace);
}

/// The first child of `parent` that is an element in `namespace` named
/// `local_name`, or null.
fn firstChildNamed(parent: *runtime.Instance, namespace: []const u8, local_name: []const u8) ?*runtime.Instance {
    var child = interfaces.Node.get_firstChild(parent) catch null;
    while (child) |c| : (child = interfaces.Node.get_nextSibling(c) catch null) {
        if (isElementNamed(c, namespace, local_name)) return c;
    }
    return null;
}

/// The document element, if it is an SVG `svg` element.
fn svgDocumentElement(document: *runtime.Instance) ?*runtime.Instance {
    const element = documentElementOf(document) orelse return null;
    return if (isElementNamed(element, svg_namespace, "svg")) element else null;
}

/// HTML "the html element": the document element, if it is an html
/// element.
fn htmlElementOf(document: *runtime.Instance) ?*runtime.Instance {
    const element = documentElementOf(document) orelse return null;
    return if (isElementNamed(element, html_namespace, "html")) element else null;
}

/// HTML "the head element": the first head element that is a child of the
/// html element, if there is one, or null otherwise.
fn headElementOf(document: *runtime.Instance) ?*runtime.Instance {
    return firstChildNamed(htmlElementOf(document) orelse return null, html_namespace, "head");
}

/// HTML "the title element": the first title element in the document, in
/// tree order, if there is one, or null otherwise.
fn titleElementOf(document: *runtime.Instance) ?*runtime.Instance {
    return firstDescendantNamed(document, html_namespace, "title");
}

/// The first inclusive descendant of `root`'s children, in tree order, that
/// is an element in `namespace` named `local_name`.
fn firstDescendantNamed(root: *runtime.Instance, namespace: []const u8, local_name: []const u8) ?*runtime.Instance {
    var child = interfaces.Node.get_firstChild(root) catch null;
    while (child) |c| : (child = interfaces.Node.get_nextSibling(c) catch null) {
        if (isElementNamed(c, namespace, local_name)) return c;
        if (firstDescendantNamed(c, namespace, local_name)) |found| return found;
    }
    return null;
}

/// DOM "child text content": the concatenation of the data of all the Text
/// node children of `node`, in tree order. OWNED by `allocator`.
fn childTextContent(allocator: std.mem.Allocator, node: *runtime.Instance) ![]u8 {
    var text: std.ArrayListUnmanaged(u8) = .empty;
    errdefer text.deinit(allocator);
    var child = interfaces.Node.get_firstChild(node) catch null;
    while (child) |c| : (child = interfaces.Node.get_nextSibling(c) catch null) {
        const node_type = interfaces.Node.get_nodeType(c) catch 0;
        // A CDATASection is a Text node too.
        if (node_type != interfaces.Node.get_TEXT_NODE() and node_type != interfaces.Node.get_CDATA_SECTION_NODE()) continue;
        var data = try interfaces.CharacterData.get_data(c);
        defer data.deinit(c.ctx.allocator);
        try text.appendSlice(allocator, data.asSlice());
    }
    return text.toOwnedSlice(allocator);
}

/// Strip leading/trailing whitespace and collapse internal whitespace to single spaces
/// Per HTML spec: https://html.spec.whatwg.org/multipage/dom.html#document.title
fn stripAndCollapseWhitespace(allocator: std.mem.Allocator, input: []const u8) ![]u8 {
    if (input.len == 0) {
        return try allocator.dupe(u8, "");
    }

    var result = std.ArrayListUnmanaged(u8).empty;
    errdefer result.deinit(allocator);

    var in_whitespace = true; // Skip leading whitespace
    for (input) |c| {
        const is_ws = (c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == '\x0C');
        if (is_ws) {
            if (!in_whitespace) {
                // First whitespace after non-whitespace: add single space
                try result.append(allocator, ' ');
                in_whitespace = true;
            }
            // Otherwise skip additional whitespace
        } else {
            try result.append(allocator, c);
            in_whitespace = false;
        }
    }

    // Remove trailing whitespace (if result ends with space)
    if (result.items.len > 0 and result.items[result.items.len - 1] == ' ') {
        _ = result.pop();
    }

    return result.toOwnedSlice(allocator);
}

/// Getter for dir
/// HTML §3.2.6 - Returns the document's text direction
pub fn get_dir(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    const element = htmlElementOf(instance) orelse return runtime.DOMString.initEmpty();
    return interfaces.HTMLElement.get_dir(element);
}

/// Getter for body
/// HTML §3.1.3 - Returns the body element (the first body or frameset child of html element)
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-body
pub fn get_body(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    // HTML 3.1.7: the first body or frameset CHILD of the html element.
    // Both the root and candidate must be HTML elements, with exact names.
    const root = htmlElementOf(instance) orelse return null;
    var child = try interfaces.Node.get_firstChild(root);
    while (child) |element| : (child = try interfaces.Node.get_nextSibling(element)) {
        if (isElementNamed(element, html_namespace, "body") or
            isElementNamed(element, html_namespace, "frameset")) return element;
    }
    return null;
}

/// HTML `document.head`: the head element - the first head element that is
/// a child of the html element, if there is one, or null otherwise.
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-head
pub fn get_head(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    return headElementOf(instance);
}

/// HTML's document collections are live views with namespace-aware filters.
fn documentCollection(instance: *runtime.Instance, filter: live_collections.DocumentFilter) !*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const collection = try interfaces.HTMLCollection.init(internal.allocator, instance.ctx);
    errdefer interfaces.HTMLCollection.deinit(collection);
    try live_collections.documentElements(collection, instance, filter);
    return collection;
}

/// Getter for images
/// HTML §4.8.4 - Returns an HTMLCollection of all img elements
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-images
pub fn get_images(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return documentCollection(instance, .images);
}

/// Getter for embeds
/// HTML §4.8.6 - Returns an HTMLCollection of all embed elements
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-embeds
pub fn get_embeds(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return documentCollection(instance, .embeds);
}

/// Getter for plugins
/// HTML §4.8.6 - Returns the same as embeds (alias)
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-plugins
pub fn get_plugins(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return interfaces.Document.get_embeds(instance);
}

/// Getter for links
/// HTML §4.8.2 - Returns an HTMLCollection of all a and area elements with href attribute
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-links
pub fn get_links(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return documentCollection(instance, .links);
}

/// Getter for forms
/// HTML §4.10.3 - Returns an HTMLCollection of all form elements
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-forms
pub fn get_forms(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return documentCollection(instance, .forms);
}

/// Getter for scripts
/// HTML §4.12.1 - Returns an HTMLCollection of all script elements
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-scripts
pub fn get_scripts(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return documentCollection(instance, .scripts);
}

/// Getter for currentScript
/// HTML §4.12.1 - Returns the script element currently executing, or null
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-currentscript
///
/// "The currentScript attribute, on getting, must return the value to which it
/// was most recently set." Execute the script element sets it around a classic
/// script's run (and leaves it null for a module script) through
/// dom.document_scripts; this getter used to ignore that and return null always.
pub fn get_currentScript(instance: *runtime.Instance) anyerror!?typedefs.HTMLOrSVGScriptElement {
    const internal = getInternal(instance) orelse return null;
    const script = internal.scripts.current_script orelse return null;
    return .{ .htmlscript_element = script };
}

/// Getter for defaultView
/// HTML §7.3.1 - Returns the Window object associated with the document, or null
/// Spec: https://html.spec.whatwg.org/multipage/window-object.html#dom-document-defaultview
///
/// "1. If this's browsing context is null, then return null. 2. Return this's
/// browsing context's WindowProxy object." A document made without one
/// (createHTMLDocument, DOMParser) has no view; a document that has been
/// destroyed - unloaded by a navigation that replaced it, or its frame
/// removed - has had its browsing context set to null ("destroy" step 7),
/// though its Window, which it still names, may live on.
pub fn get_defaultView(instance: *runtime.Instance) anyerror!?typedefs.WindowProxy {
    const internal = getInternal(instance) orelse return null;
    if (internal.destroyed) return null;
    const window = internal.default_view orelse return null;
    return @ptrCast(window);
}

/// Set the default view (window) associated with this document.
/// Called when the document is associated with a window (e.g., during iframe setup).
/// This establishes the bidirectional Document <-> Window relationship.
///
/// The window keeps this document's wrapper from then on - WebKit's
/// `document` is a strong reference, Blink traces document_ from
/// LocalDOMWindow - by an edge from its global object, its member
/// `document`: the wrapper lives as long as the window's realm, and the
/// children the document keeps (`KeptChild`) with it. A document whose
/// wrapper was collected under its window died on the next `document` access
/// (custom-elements/connected-callbacks.html, SIGTRAP). Every caller has made
/// this document the window's (Window.setDocument), which keeps a document it
/// replaces.
pub fn setDefaultView(instance: *runtime.Instance, window: *runtime.Instance) void {
    const internal = getInternal(instance) orelse return;
    internal.default_view = window;
    // traced-edges: leak-shape: a document with a default view is never freed by its wrapper (wrapper_cache engineHoldsWrapper, document_internals.hasDefaultView), and the default-view rule holds the wrapper, so a lost edge frees nothing
    engine.traceChild(window, instance, .{ .name = "document" });
    // The window keeps the document's wrapper for as long as it is the
    // document's view (refcount step 5i: one counted keep, `window_kept`) -
    // on the wrapper the edge above made, whose cache entry counts the keep
    // and cannot fail to: a keep the engine could not record (no wrapper
    // under memory pressure, no engine realm) is not taken, so its release
    // ends nothing it did not take. The default-view rule holds the
    // wrapper meanwhile, until step 9(d) makes this keep the only reason.
    // A node's keep is its agent's keep table, which can fail to take it
    // (lane traceerr1): then none is taken, and the default-view rule alone
    // holds the wrapper.
    if (!internal.window_kept and engine.hasWrapper(instance)) {
        if (engine.keepPlatformObjectAliveChecked(instance)) |_| {
            internal.window_kept = true;
        } else |_| {}
    }
}

/// dom.document_browsing_context: this document was destroyed. HTML
/// "destroy a document" step 8: "Set document's browsing context to null" -
/// its defaultView answers null from now on, and its window no longer keeps
/// it (the window's `document` edge is its successor's). Script that holds
/// it still has a working node tree; once script drops it, the collector
/// takes it - its wrapper no longer reads as the window's (a document with a
/// default view is never freed by its wrapper), which the pending-activity
/// hold and release below makes the wrapper cache read again.
fn clearDefaultView(instance: *runtime.Instance) void {
    const internal = getInternal(instance) orelse return;
    // HTML 3.1.6: the tree becomes browsing-context disconnected.
    internal.render_blocking_elements.clear();
    internal.default_view = null;
    // The window's keep ends here (refcount step 5i), and the release makes
    // the wrapper cache read the wrapper's strength again; a document that
    // never had the keep re-reads it with a keep and its release.
    if (internal.window_kept) {
        internal.window_kept = false;
        engine.releasePlatformObject(instance);
    } else if (engine.keepPlatformObjectAliveChecked(instance)) |_| {
        engine.releasePlatformObject(instance);
    } else |_| {
        // No keep to end (lane traceerr1): the release would end another
        // owner's. The wrapper's strength is read again at its next keep.
    }
}

/// Getter for designMode
/// HTML §6.5.1 - Returns "on" or "off" depending on design mode state
/// Spec: https://html.spec.whatwg.org/multipage/interaction.html#dom-document-designmode
pub fn get_designMode(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Clone to transfer ownership to caller (interface layer will free)
    return try internal.design_mode.clone(instance.ctx.allocator);
}

/// Getter for hidden
/// Page Visibility - Returns true if document is hidden
/// Spec: https://www.w3.org/TR/page-visibility/#dom-document-hidden
pub fn get_hidden(instance: *runtime.Instance) anyerror!bool {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.hidden;
}

/// Getter for visibilityState
/// Page Visibility - Returns current visibility state
/// Spec: https://www.w3.org/TR/page-visibility/#dom-document-visibilitystate
pub fn get_visibilityState(instance: *runtime.Instance) anyerror!enums.DocumentVisibilityState {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return internal.visibility_state;
}

/// Getter for fgColor
/// HTML §14.3.11 (obsolete) - Returns document's text color
pub fn get_fgColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const dom = @import("dom");
    // HTML's obsolete Document colors: only the current HTML body reflects;
    // no body or a frameset returns "". Then DOMString getter steps 1-6.
    const body = (try interfaces.Document.get_body(instance)) orelse return runtime.DOMString.initEmpty();
    const data = dom.element_data.of(body) orelse return error.InvalidStateError;
    if (!std.mem.eql(u8, data.localName(), "body")) return runtime.DOMString.initEmpty();
    var value = try dom.reflection.get(runtime.DOMString, body, .{ .name = "text" });
    defer value.deinit(body.ctx.allocator);
    // An adopted body's realm can differ; this getter's caller frees with
    // the Document's allocator, not the body's.
    return value.clone(instance.ctx.allocator);
}

/// Getter for linkColor
/// HTML §14.3.11 (obsolete) - Returns document's link color
pub fn get_linkColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const dom = @import("dom");
    const body = (try interfaces.Document.get_body(instance)) orelse return runtime.DOMString.initEmpty();
    const data = dom.element_data.of(body) orelse return error.InvalidStateError;
    if (!std.mem.eql(u8, data.localName(), "body")) return runtime.DOMString.initEmpty();
    var value = try dom.reflection.get(runtime.DOMString, body, .{ .name = "link" });
    defer value.deinit(body.ctx.allocator);
    return value.clone(instance.ctx.allocator);
}

/// Getter for vlinkColor
/// HTML §14.3.11 (obsolete) - Returns document's visited link color
pub fn get_vlinkColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const dom = @import("dom");
    const body = (try interfaces.Document.get_body(instance)) orelse return runtime.DOMString.initEmpty();
    const data = dom.element_data.of(body) orelse return error.InvalidStateError;
    if (!std.mem.eql(u8, data.localName(), "body")) return runtime.DOMString.initEmpty();
    var value = try dom.reflection.get(runtime.DOMString, body, .{ .name = "vlink" });
    defer value.deinit(body.ctx.allocator);
    return value.clone(instance.ctx.allocator);
}

/// Getter for alinkColor
/// HTML §14.3.11 (obsolete) - Returns document's active link color
pub fn get_alinkColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const dom = @import("dom");
    const body = (try interfaces.Document.get_body(instance)) orelse return runtime.DOMString.initEmpty();
    const data = dom.element_data.of(body) orelse return error.InvalidStateError;
    if (!std.mem.eql(u8, data.localName(), "body")) return runtime.DOMString.initEmpty();
    var value = try dom.reflection.get(runtime.DOMString, body, .{ .name = "alink" });
    defer value.deinit(body.ctx.allocator);
    return value.clone(instance.ctx.allocator);
}

/// Getter for bgColor
/// HTML §14.3.11 (obsolete) - Returns document's background color
pub fn get_bgColor(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const dom = @import("dom");
    const body = (try interfaces.Document.get_body(instance)) orelse return runtime.DOMString.initEmpty();
    const data = dom.element_data.of(body) orelse return error.InvalidStateError;
    if (!std.mem.eql(u8, data.localName(), "body")) return runtime.DOMString.initEmpty();
    var value = try dom.reflection.get(runtime.DOMString, body, .{ .name = "bgcolor" });
    defer value.deinit(body.ctx.allocator);
    return value.clone(instance.ctx.allocator);
}

/// Getter for anchors
/// HTML (obsolete) - Returns an HTMLCollection of all a elements with name attribute
/// Spec: https://html.spec.whatwg.org/multipage/obsolete.html#dom-document-anchors
pub fn get_anchors(instance: *runtime.Instance) anyerror!*runtime.Instance {
    return documentCollection(instance, .anchors);
}

/// Getter for applets
/// HTML (obsolete) - Returns an empty HTMLCollection (applet element is obsolete)
/// Spec: https://html.spec.whatwg.org/multipage/obsolete.html#dom-document-applets
pub fn get_applets(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Return empty collection since applet is obsolete
    // Use interface instead of impl (per Golden Rule #13)
    return try interfaces.HTMLCollection.init(internal.allocator, instance.ctx);
}

/// Getter for all
/// Returns the document's HTMLAllCollection, which is a legacy "undetectable" object.
/// Per HTML spec, document.all has [[IsHTMLDDA]] internal slot making it:
/// - typeof returns "undefined"
/// - == null and == undefined return true
/// - ToBoolean returns false
/// This is essential for WPT test: webidl/ecmascript-binding/global-object-implicit-this-value.any.js
pub fn get_all(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // One HTMLAllCollection for the document's whole life ([SameObject]),
    // made on first use: "an HTMLAllCollection rooted at the Document node,
    // whose filter matches all elements" (HTML 16.3.3). The HTMLAllCollection
    // template is marked undetectable by the V8Interface binding code (see
    // interface.zig HTMLAllCollection handling).
    const all = internal.all_collection_kept.get() orelse blk: {
        const made = try interfaces.HTMLAllCollection.initWith(internal.allocator, instance.ctx, .{ .all_root = instance });
        internal.all_collection_kept.made(made);
        break :blk made;
    };
    try internal.all_collection_kept.handOut(instance, all, .{ .name = "all" });
    return all;
}

/// CSSOM View 4.1: the scrollingElement attribute's getter steps.
/// Spec: https://drafts.csswg.org/cssom-view/#dom-document-scrollingelement
pub fn get_scrollingElement(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // 1. "If the Document is in quirks mode":
    if (internal.mode == .quirks) {
        // 1.1. "If the body element exists, and it is not potentially
        // scrollable, return the body element and abort these steps."
        if (scrollingBodyOf(instance)) |body| {
            if (!try bodyIsPotentiallyScrollable(body)) return body;
        }
        // 1.2. "Return null and abort these steps."
        return null;
    }
    // 2. "If there is a root element, return the root element and abort
    // these steps." 3. "Return null."
    return documentElementOf(instance);
}

/// CSSOM View's "the body element" for scrollingElement: the first HTML
/// `body` child of the html element. CSSOM View's note sets it apart from
/// document.body, which can be a frameset; Blink (Document::
/// ScrollingElementNoLayout reads FirstBodyElement, an HTMLBodyElement
/// child of the root) and Gecko (Document::GetScrollingElement reads
/// GetBodyElement, the html element's first HTML body child) both skip a
/// frameset, as the note says.
fn scrollingBodyOf(document: *runtime.Instance) ?*runtime.Instance {
    return firstChildNamed(htmlElementOf(document) orelse return null, html_namespace, "body");
}

/// CSSOM View 2: `body` is "potentially scrollable" in an axis when it has
/// an associated box, its parent element's computed overflow in that axis is
/// neither visible nor clip (scrollingElement step 1.1 reads the parent's
/// clip as hidden), and its own is neither visible nor clip. True when it is
/// in either axis. "Has a box" is Crane's layout-less "being rendered"
/// (dom.style.isBeingRendered: connected, in the flat tree, no display:
/// none or contents on the way up), as Gecko's IsPotentiallyScrollable asks
/// for a primary frame.
fn bodyIsPotentiallyScrollable(body: *runtime.Instance) !bool {
    const dom = @import("dom");
    if (!try dom.style.isBeingRendered(body)) return false;
    const parent = (try interfaces.Node.get_parentElement(body)) orelse return false;
    const parent_hold = (try dom.style.computedStyle(parent, null)) orelse return false;
    defer parent_hold.release();
    const body_hold = (try dom.style.computedStyle(body, null)) orelse return false;
    defer body_hold.release();
    inline for (.{ .overflow_x, .overflow_y }) |axis| {
        // The parent: anything but visible (its clip counts as hidden).
        const parent_scrolls = parent_hold.style.keyword(axis) != .visible;
        const own = body_hold.style.keyword(axis);
        if (parent_scrolls and own != .visible and own != .clip) return true;
    }
    return false;
}

/// Getter for permissionsPolicy
pub fn get_permissionsPolicy(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

fn setCustomElementRegistry(instance: *runtime.Instance, registry: ?*runtime.Instance) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // The new association first (lane traceerr1): a failed edge leaves the
    // old one, and the native registry it may own, as they were.
    const previous = internal.custom_element_registry.get();
    const native = if (previous != registry and internal.owns_native_global_registry and !internal.custom_element_registry.traced) previous else null;
    try internal.custom_element_registry.set(instance, registry);
    if (previous != registry) {
        if (native) |old| runtime.Instance.deinit(old);
        internal.owns_native_global_registry = false;
    }
}

fn releaseNativeGlobalRegistry(internal: *InternalState) void {
    if (internal.owns_native_global_registry and !internal.custom_element_registry.traced) {
        if (internal.custom_element_registry.get()) |registry| runtime.Instance.deinit(registry);
    }
    internal.owns_native_global_registry = false;
}

/// HTML create-and-initialize-a-Document: the global registry belongs to the
/// document. Window replacement must not change the previous document's edge.
fn ensureGlobalRegistry(instance: *runtime.Instance) !*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (internal.custom_element_registry.get()) |registry| {
        if (!internal.custom_element_registry.traced) try internal.custom_element_registry.set(instance, registry);
        return registry;
    }
    const registry = try interfaces.CustomElementRegistry.init(instance.ctx.allocator, instance.ctx);
    // Kept only once the edge is drawn (lane traceerr1): the eager registry
    // of a new window's document (Window.setDocument) was otherwise left
    // alive with nothing to free it.
    internal.custom_element_registry.set(instance, registry) catch |err| {
        runtime.gc.releaseOwned(registry);
        return err;
    };
    internal.owns_native_global_registry = !instance.ctx.hasEngine();
    return registry;
}

/// dom.style's `document_adopted_sheets`.
fn adoptedSheetsOf(instance: *runtime.Instance) ?*@import("dom").style.adopted.AdoptedSheets {
    // The registry answers only for a Document (its subclasses included).
    const internal = getInternal(instance) orelse return null;
    return &internal.adopted_style_sheets;
}

/// Set the active element (focused element) for this document.
/// Called by HTMLElement.focus() to update document.activeElement.
/// Spec: https://html.spec.whatwg.org/multipage/interaction.html#focus-processing-model
pub fn setActiveElement(instance: *runtime.Instance, element: ?*runtime.Instance) void {
    const internal = getInternalState(instance) orelse return;
    internal.active_element = element;
}

// Document's own event handler IDL attributes (onreadystatechange,
// onvisibilitychange, ...) are the generated interface's: HTML's getter and
// setter, through dom.event_handlers (HTML 8.1.8.1).

/// HTML document.domain's setter.
/// Spec: https://html.spec.whatwg.org/multipage/browsers.html#dom-document-domain
pub fn set_domain(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const allocator = instance.ctx.allocator;

    // 1. "If this's browsing context is null, then throw a SecurityError." A
    // document has one here exactly when it has a window.
    if (internal.default_view == null) return error.SecurityError;

    // 2. "If this's active sandboxing flag set has its sandboxed
    // document.domain browsing context flag set, then throw a
    // SecurityError." Every sandbox sets it - no keyword lifts it - and it
    // is the set the document was created with, whatever its iframe's
    // sandbox attribute says now.
    if (internal.active_sandboxing_flags.document_domain) return error.SecurityError;

    // 3-4. "Let effectiveDomain be this's origin's effective domain. If
    // effectiveDomain is null, then throw a SecurityError."
    const effective = (try effectiveDomain(instance, internal, allocator)) orelse return error.SecurityError;
    defer allocator.free(effective);

    // 5. "If the given value is not a registrable domain suffix of and is not
    // equal to effectiveDomain, then throw a SecurityError."
    if (!try isRegistrableDomainSuffixOfOrEqualTo(allocator, value, effective)) return error.SecurityError;

    // 6. "If the surrounding agent's agent cluster's is origin-keyed is true,
    // then return." This document's window's agent cluster: script that
    // reaches this document is same origin-domain with it, so in its cluster
    // (Window.originAgentCluster answers for it).
    if (internal.default_view) |window| {
        if (try interfaces.Window.get_originAgentCluster(window)) return;
    }

    // 7. "Set this's origin's domain to the result of parsing the given
    // value."
    const host = url_mod.host_parser.parseHost(allocator, value, false, null) catch return error.SecurityError;
    defer host.deinit(allocator);
    const domain = try url_mod.host_serializer.serializeHost(allocator, host);
    defer allocator.free(domain);
    // The record every document of this origin shares (an about:blank or
    // srcdoc child, the document that made this one): they all see it.
    const record = internal.origin orelse return error.InvalidStateError;
    try record.setDomain(domain);
}

/// HTML document.cookie's setter: nothing for a cookie-averse Document, a
/// SecurityError for an opaque origin, and otherwise the storage model's
/// "receives a set-cookie-string" for the document's URL via a "non-HTTP"
/// API - which cannot set or replace an HttpOnly cookie.
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-cookie
pub fn set_cookie(instance: *runtime.Instance, value: runtime.USVString) anyerror!void {
    var target = (try cookieTarget(instance)) orelse return;
    defer target.deinit();
    _ = try @import("cookiestore").http_integration.parseAndStoreCookie(instance.ctx.allocator, target.jar, value, target.parts.path, .{
        .is_secure = target.parts.secure,
        .host = target.parts.host,
        .http_only_allowed = false,
        // RFC 6265bis 5.7 step 18.1: a cookie whose same-site-flag is not
        // "None", received from a "non-HTTP" API called from a document
        // whose "site for cookies" is not same-site with the top-level
        // origin, is ignored entirely - Strict, Lax, and Default (no
        // SameSite attribute: step 17), which Crane treats as Lax for HTTP
        // too (the user's ruling of 2026-10-20, 387ac80b403). Golden rule 2:
        // Strict and Lax are the spec, Chrome and Firefox (wpt.fyi
        // cookies/partitioned-cookies/partitioned-cookies-samesite-attribute
        // .https.html, 2026-12-14: Chrome PASS; Firefox "expected 0 but got
        // 1" - its unset cookie only; Safari "expected 0 but got 3"); Default
        // is the newer spec, which Chrome ships (cookie_util.cc
        // ComputeSameSiteContextForScriptSet, with Lax-by-default) - GH #464,
        // [ruling ck464-1].
        .same_site_strict_or_lax_allowed = target.same_site,
        // Its source scheme and port: the document's URL, as a script's
        // cookie records them (cookiestore.CookieSource `script`).
        .source = target.parts.source(.script),
        // A Profile's jar: the stored cookie in this Browser's cache of its
        // heap, lock-free here (GH #413).
        .memory = @import("dom").browser_state.profileMemoryOf(instance.ctx),
    });
}

/// HTML `document.title`'s setter: the steps of the first matching
/// condition.
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#document.title
pub fn set_title(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    _ = getInternal(instance) orelse return error.InvalidStateError;

    const element: *runtime.Instance = if (svgDocumentElement(instance)) |svg| blk: {
        // "If the document element is an SVG svg element":
        // 1. "If there is an SVG title element that is a child of the
        //    document element, let element be the first such element."
        if (firstChildNamed(svg, svg_namespace, "title")) |title| break :blk title;
        // 2. "Otherwise: let element be the result of creating an element
        //    given the document element's node document, "title", and the
        //    SVG namespace. Insert element as the first child of the
        //    document element."
        const title = try createTitle(instance, svg_namespace);
        errdefer dom_creation.destroyUninserted(title);
        _ = try interfaces.Node.call_insertBefore(svg, title, interfaces.Node.get_firstChild(svg) catch null);
        break :blk title;
    } else if (documentElementInHtmlNamespace(instance)) blk: {
        // "If the document element is in the HTML namespace":
        // 2. "If the title element is non-null, let element be the title
        //    element."
        if (titleElementOf(instance)) |title| break :blk title;
        // 1. "If the title element is null and the head element is null,
        //    then return."
        const head = headElementOf(instance) orelse return;
        // 3. "Otherwise: let element be the result of creating an element
        //    given the document element's node document, "title", and the
        //    HTML namespace. Append element to the head element."
        const title = try createTitle(instance, html_namespace);
        errdefer dom_creation.destroyUninserted(title);
        _ = try interfaces.Node.call_appendChild(head, title);
        break :blk title;
    } else {
        // "Otherwise: do nothing."
        return;
    };

    // "String replace all with the given value within element" - the
    // textContent setter's steps for an element.
    try interfaces.Node.set_textContent(element, value);
}

/// Whether the document element is in the HTML namespace.
fn documentElementInHtmlNamespace(document: *runtime.Instance) bool {
    const element = documentElementOf(document) orelse return false;
    if ((interfaces.Node.get_nodeType(element) catch 0) != interfaces.Node.get_ELEMENT_NODE()) return false;
    const allocator = element.ctx.allocator;
    var namespace = (interfaces.Element.get_namespaceURI(element) catch return false) orelse return false;
    defer namespace.deinit(allocator);
    return std.mem.eql(u8, namespace.asSlice(), html_namespace);
}

/// "Create an element" given `document` (the document element's node
/// document), "title" and `namespace`.
fn createTitle(document: *runtime.Instance, namespace: []const u8) !*runtime.Instance {
    return createAnElement(document, "title", namespace, null);
}

/// Setter for dir
/// HTML §3.2.6 - Sets the document's text direction ("ltr", "rtl", or "")
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-dir
pub fn set_dir(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    // HTML 3.2.6.4: without an html element, setting document.dir does nothing.
    const element = htmlElementOf(instance) orelse return;
    try interfaces.HTMLElement.set_dir(element, value);
}

/// Setter for body
/// HTML §3.1.3 - Sets the body element
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-body
///
/// Steps:
/// 1. If the new value is not a body or frameset element, throw HierarchyRequestError
/// 2. If the new value is the same as the old value, return
/// 3. If the old body element exists, replace it with the new value
/// 4. Otherwise, append the new value to the html element
///
/// Note: Per WebIDL spec, this attribute is HTMLElement? (nullable), so it accepts
/// null/undefined from JavaScript. However per HTML spec, null is not a valid body
/// element, so we throw HierarchyRequestError for null values.
pub fn set_body(instance: *runtime.Instance, value: ?*runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: Validate new value is body or frameset
    // Per WebIDL, undefined is converted to null for nullable types.
    // Per HTML spec, null is not a valid body element, so throw HierarchyRequestError.
    const actual_value = value orelse return error.HierarchyRequestError;
    const value_node_type = interfaces.Node.get_nodeType(actual_value) catch 0;
    if (value_node_type != interfaces.Node.get_ELEMENT_NODE()) {
        return error.HierarchyRequestError;
    }

    const value_data = @import("dom").element_data.of(actual_value) orelse return error.HierarchyRequestError;
    const tag_name = value_data.localName();

    const is_body = if (internal.doc_type == .html)
        std.ascii.eqlIgnoreCase(tag_name, "body")
    else
        std.mem.eql(u8, tag_name, "body");

    const is_frameset = if (internal.doc_type == .html)
        std.ascii.eqlIgnoreCase(tag_name, "frameset")
    else
        std.mem.eql(u8, tag_name, "frameset");

    if (!is_body and !is_frameset) {
        return error.HierarchyRequestError;
    }

    // Step 2: If new value is same as old value, return
    const old_body = get_body(instance) catch null;
    if (old_body) |ob| {
        if (ob == actual_value) return;
    }

    // Get document element (html)
    const doc_element = documentElementOf(instance) orelse return error.HierarchyRequestError;

    // Step 3: If old body exists, replace it
    if (old_body) |ob| {
        // Remove old body and insert new in its place
        // Use interface instead of impl (per Golden Rule #13)
        _ = try interfaces.Node.call_replaceChild(doc_element, actual_value, ob);
    } else {
        // Step 4: Append to html element
        // Use interface instead of impl (per Golden Rule #13)
        _ = try interfaces.Node.call_appendChild(doc_element, actual_value);
    }

    // Set owner document
    try node_document.set(actual_value, instance);
}

/// Setter for designMode
/// HTML §6.5.1 - Sets design mode ("on" or "off")
/// Spec: https://html.spec.whatwg.org/multipage/interaction.html#dom-document-designmode
pub fn set_designMode(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const val_slice = value.asSlice();

    const was_on = std.mem.eql(u8, internal.design_mode.asSlice(), "on");
    // Only "on" and "off" are valid values (case-insensitive)
    if (std.ascii.eqlIgnoreCase(val_slice, "on")) {
        internal.design_mode.deinit(internal.allocator);
        internal.design_mode = runtime.DOMString.initInterned("on");
    } else if (std.ascii.eqlIgnoreCase(val_slice, "off")) {
        internal.design_mode.deinit(internal.allocator);
        internal.design_mode = runtime.DOMString.initInterned("off");
    }
    // Invalid values are ignored per spec
    const is_on = std.mem.eql(u8, internal.design_mode.asSlice(), "on");
    // A switch makes the document an editing host or not, which
    // :focus-visible (a focused element that takes text input) and
    // :read-write read with no tree mutation: cached styles are stale.
    if (was_on != is_on) @import("html").focus.focusVisibleInputsChanged(instance);
    if (!was_on and is_on) placeInitialCaret(instance);
}

/// The caret a document made editable by designMode gets when its selection
/// has no range. No spec defines one. Integrator rulings (lane blk9,
/// 2026-11-28 6:44 AM and 7:04 AM ET): Gecko's, a shipping browser's whole
/// behaviour. When designMode turns on, HTMLEditor::InitEditorContentAndSelection
/// (editor/libeditor/HTMLEditSubActionHandler.cpp) sets up a selection with
/// no range, and the caret goes where HTMLEditor::
/// MaybeCollapseSelectionAtFirstEditableNode (editor/libeditor/HTMLEditor.cpp)
/// puts it (Firefox 161 headless probe, lane blk9). Chrome reaches the same
/// result in WPT only through when its renderer learns of frame focus
/// (FrameSelection::FocusedOrActiveStateChanged -> SetSelectionFromNone),
/// which no page can order. Collapsing schedules selectionchange
/// (editing/crashtests/designMode-caret-change.html waits for it).
fn placeInitialCaret(document: *runtime.Instance) void {
    const selection = (interfaces.Document.call_getSelection(document) catch return) orelse return;
    if ((interfaces.Selection.get_rangeCount(selection) catch return) != 0) return;
    const root = documentElementOf(document) orelse return;
    // The editing host of a document in design mode: its body.
    const body = firstChildNamed(root, html_namespace, "body") orelse return;
    const point = firstEditablePoint(document.ctx.allocator, body) catch |err| {
        log.debug("designMode caret: {}", .{err});
        return;
    };
    // The editor's own collapse, as Gecko's HTMLEditor makes it: the
    // selection's range set (selectionchange scheduled) with none of
    // Selection.collapse()'s editable-focus step - placing the caret focuses
    // nothing (editing/crashtests/designMode-document-will-be-blurred-by-
    // focus-event-listener.html waits for the frame window's focus event
    // after designMode turns on: Chrome, Firefox and Safari pass it).
    // addRange() sets the range without that step.
    // The selection keeps an added range (Selection's traced edge, as
    // collapse() keeps the one it makes); one it did not take is ours to let
    // go of.
    const range = interfaces.Document.call_createRange(document) catch return;
    const generation = runtime.SlabAllocator.generationOf(range);
    var kept = false;
    defer if (!kept) range.releaseIfUnwrapped(generation);
    interfaces.Range.call_setStart(range, point.node, point.offset) catch |err| {
        log.debug("designMode caret: {}", .{err});
        return;
    };
    interfaces.Range.call_collapse(range, webidl.Opt(bool).passed(true)) catch {};
    interfaces.Selection.call_addRange(selection, range) catch |err| {
        log.debug("designMode caret: {}", .{err});
        return;
    };
    if ((interfaces.Selection.get_rangeCount(selection) catch 0) != 0) {
        kept = (interfaces.Selection.call_getRangeAt(selection, 0) catch null) == range;
    }
}

const CaretPoint = struct { node: *runtime.Instance, offset: u32 };

/// Gecko's MaybeCollapseSelectionAtFirstEditableNode over `host`'s leaves,
/// with non-editable elements and child blocks as leaves
/// (TreatNonEditableNodeAsLeafNode, TreatChildBlockAsLeafNode) and blocks as
/// computed display decides (UseComputedDisplayStyle): the first visible
/// character of an editable text node; before a void element (one that
/// cannot contain text, or whose contents are never editable); the start of
/// the closest block (or the host) holding a non-editable element that comes
/// first; empty inline elements, empty blocks, white-space-only text and
/// comments passed over; else the host's start ("XXX This may not make
/// sense, but Chromium behaves so").
fn firstEditablePoint(allocator: std.mem.Allocator, host: *runtime.Instance) !CaretPoint {
    const Frame = struct { container: *runtime.Instance, next: ?*runtime.Instance, index: u32 };
    var stack: std.ArrayListUnmanaged(Frame) = .empty;
    defer stack.deinit(allocator);
    try stack.append(allocator, .{ .container = host, .next = try interfaces.Node.get_firstChild(host), .index = 0 });
    while (stack.items.len != 0) {
        const frame = &stack.items[stack.items.len - 1];
        const child = frame.next orelse {
            _ = stack.pop();
            continue;
        };
        const index = frame.index;
        frame.next = try interfaces.Node.get_nextSibling(child);
        frame.index += 1;
        const node_type = try interfaces.Node.get_nodeType(child);
        if (node_type == interfaces.Node.get_TEXT_NODE()) {
            if (try firstVisibleOffset(child, frame.container)) |offset| return .{ .node = child, .offset = offset };
            continue;
        }
        if (node_type != interfaces.Node.get_ELEMENT_NODE()) continue;
        if (!isEditableInDesignMode(child)) {
            // "If we meet a non-editable node first, we should move caret to
            // start of the container block or editing host."
            var block = frame.container;
            for (0..stack.items.len) |back| {
                const candidate = stack.items[stack.items.len - 1 - back].container;
                if (candidate == host or try isBlockElement(candidate)) {
                    block = candidate;
                    break;
                }
            }
            return .{ .node = block, .offset = 0 };
        }
        // "If there is editable <br> or something void element like <img>,
        // <input>, <hr> etc, move caret before it."
        if (cannotContainText(child)) return .{ .node = frame.container, .offset = index };
        // A block or an inline container: its own leaves are next (an empty
        // one yields nothing and is passed over).
        try stack.append(allocator, .{ .container = child, .next = try interfaces.Node.get_firstChild(child), .index = 0 });
    }
    return .{ .node = host, .offset = 0 };
}

/// The UTF-16 offset of `text`'s first visible character, as Gecko's
/// WSRunScanner::ScanInclusiveNextVisibleNodeOrBlockBoundary finds it from
/// the text's start: collapsible white space (per the parent's computed
/// white-space-collapse) is invisible; null when the whole text is.
fn firstVisibleOffset(text: *runtime.Instance, parent: *runtime.Instance) !?u32 {
    const dom = @import("dom");
    const data = dom.character_data.dataOf(text) orelse return null;
    if (data.len == 0) return null;
    const mode = blk: {
        const hold = (try dom.style.computedStyle(parent, null)) orelse break :blk .collapse;
        defer hold.release();
        break :blk hold.style.keyword(.white_space_collapse);
    };
    const collapses_spaces = mode == .collapse or mode == .preserve_breaks or mode == .discard;
    const collapses_breaks = mode == .collapse or mode == .discard;
    if (!collapses_spaces and !collapses_breaks) return 0;
    var unit: u32 = 0;
    const view = std.unicode.Wtf8View.init(data) catch return 0;
    var iterator = view.iterator();
    while (iterator.nextCodepoint()) |cp| {
        const invisible = switch (cp) {
            ' ', '\t', '\r', 0x0C => collapses_spaces,
            '\n' => collapses_breaks,
            else => false,
        };
        if (!invisible) return unit;
        unit += if (cp >= 0x10000) 2 else 1;
    }
    return null;
}

/// In a document in design mode every element is editable but a
/// contenteditable="false" one (and what it holds).
fn isEditableInDesignMode(element: *runtime.Instance) bool {
    const data = @import("dom").element_data.of(element) orelse return true;
    const value = data.findAttribute(null, "contenteditable") orelse return true;
    return !std.ascii.eqlIgnoreCase(value.value, "false");
}

/// Gecko's !HTMLEditUtils::CanNodeContain(leaf, #text) ||
/// IsNeverElementContentsEditableByUser(leaf): the void elements, the
/// replaced and form-control elements whose contents the user never edits,
/// and every element outside HTML (no HTML content model holds text there).
fn cannotContainText(element: *runtime.Instance) bool {
    const element_names = @import("dom").node_creation.elementNames(element) orelse return true;
    if (!std.mem.eql(u8, element_names.namespace orelse "", html_namespace)) return true;
    const never = [_][]const u8{
        "area",   "base",   "br",     "col",      "embed", "hr",     "img",      "input",  "keygen", "link",
        "meta",   "param",  "source", "track",    "wbr",   "select", "textarea", "iframe", "video",  "audio",
        "object", "canvas", "meter",  "progress",
    };
    for (never) |name| {
        if (std.mem.eql(u8, element_names.local_name, name)) return true;
    }
    return false;
}

/// Whether `element` is a block by its computed display (Gecko's
/// HTMLEditUtils::IsBlockElement with UseComputedDisplayStyle: block-outside
/// boxes and table parts).
fn isBlockElement(element: *runtime.Instance) !bool {
    const dom = @import("dom");
    const hold = (try dom.style.computedStyle(element, null)) orelse return false;
    defer hold.release();
    const display = hold.style.display();
    return switch (display.box) {
        .normal => display.outer == .block,
        .internal => true,
        else => false,
    };
}

/// Setter for fgColor
/// HTML §14.3.11 (obsolete) - Sets document's text color
pub fn set_fgColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const dom = @import("dom");
    // No body or a frameset is a no-op. Otherwise run the DOMString
    // reflection setter: set the corresponding content attribute on body.
    const body = (try interfaces.Document.get_body(instance)) orelse return;
    const data = dom.element_data.of(body) orelse return error.InvalidStateError;
    if (!std.mem.eql(u8, data.localName(), "body")) return;
    try dom.reflection.set(runtime.DOMString, body, .{ .name = "text" }, value);
}

/// Setter for linkColor
/// HTML §14.3.11 (obsolete) - Sets document's link color
pub fn set_linkColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const dom = @import("dom");
    const body = (try interfaces.Document.get_body(instance)) orelse return;
    const data = dom.element_data.of(body) orelse return error.InvalidStateError;
    if (!std.mem.eql(u8, data.localName(), "body")) return;
    try dom.reflection.set(runtime.DOMString, body, .{ .name = "link" }, value);
}

/// Setter for vlinkColor
/// HTML §14.3.11 (obsolete) - Sets document's visited link color
pub fn set_vlinkColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const dom = @import("dom");
    const body = (try interfaces.Document.get_body(instance)) orelse return;
    const data = dom.element_data.of(body) orelse return error.InvalidStateError;
    if (!std.mem.eql(u8, data.localName(), "body")) return;
    try dom.reflection.set(runtime.DOMString, body, .{ .name = "vlink" }, value);
}

/// Setter for alinkColor
/// HTML §14.3.11 (obsolete) - Sets document's active link color
pub fn set_alinkColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const dom = @import("dom");
    const body = (try interfaces.Document.get_body(instance)) orelse return;
    const data = dom.element_data.of(body) orelse return error.InvalidStateError;
    if (!std.mem.eql(u8, data.localName(), "body")) return;
    try dom.reflection.set(runtime.DOMString, body, .{ .name = "alink" }, value);
}

/// Setter for bgColor
/// HTML §14.3.11 (obsolete) - Sets document's background color
pub fn set_bgColor(instance: *runtime.Instance, value: runtime.DOMString) anyerror!void {
    const dom = @import("dom");
    const body = (try interfaces.Document.get_body(instance)) orelse return;
    const data = dom.element_data.of(body) orelse return error.InvalidStateError;
    if (!std.mem.eql(u8, data.localName(), "body")) return;
    try dom.reflection.set(runtime.DOMString, body, .{ .name = "bgcolor" }, value);
}

/// Operation: exitPointerLock
/// Exits pointer lock mode. No-op without pointer lock support.
pub fn call_exitPointerLock(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Clear pointer lock element if set
    if (internal.rareData()) |rare| rare.pointer_lock_element = null;
}

/// The editing methods' document check (execCommand and the five
/// queryCommand* methods): InvalidStateError unless this is an HTML document
/// or its content type is application/xhtml+xml. No spec text (the Editing
/// draft's methods have none); golden rule 2 - Chrome 157, Firefox 159 and
/// Safari 27.2 all throw on an XML document (editing/other/
/// non-html-document.html, 1/1 in each at wpt.fyi stable). Blink
/// Document::execCommand and the queryCommand* methods ("... is only
/// supported on HTML documents", core/dom/document.cc), Gecko
/// Document::ExecCommand / QueryCommand* (!IsHTMLOrXHTML() ->
/// NS_ERROR_DOM_INVALID_STATE_ERR, dom/base/Document.cpp), WebKit
/// Document::execCommand (InvalidStateError when !isHTMLDocument() &&
/// !isXHTMLDocument()).
fn requireHtmlOrXhtmlForEditing(instance: *runtime.Instance) error{InvalidStateError}!void {
    const internal = getInternal(instance) orelse return;
    if (internal.doc_type == .html) return;
    if (std.mem.eql(u8, internal.content_type.asSlice(), "application/xhtml+xml")) return;
    return error.InvalidStateError;
}

/// Operation: queryCommandState
/// Returns the state of a toggle command (e.g., bold, italic).
/// Spec: https://html.spec.whatwg.org/multipage/interaction.html#dom-document-querycommandstate
pub fn call_queryCommandState(instance: *runtime.Instance, commandId: runtime.DOMString) anyerror!bool {
    try requireHtmlOrXhtmlForEditing(instance);
    const internal = getInternal(instance) orelse return false;
    const command_name = commandId.asSlice();

    // The Editing spec's commands in the html module (src/html/execcommand/):
    // null is "has no state" (step 1: false).
    if (@import("html").execcommand.Command.fromName(command_name)) |command| {
        return @import("html").execcommand.queryState(instance, command) orelse false;
    }

    return editing.queryCommandState(
        internal.allocator,
        @ptrCast(instance),
        command_name,
    ) catch false;
}

/// HTML 8.5.2 parseHTML, steps 1–6: an inactive HTML document, with the
/// relevant origin and declarative shadow roots, parsed by a parser that
/// sanitizes with the safe configuration as it parses.
pub fn call_static_parseHTML(instance: *runtime.Instance, html: runtime.DOMString, options: webidl.Opt(dictionaries.SetHTMLOptions)) anyerror!*runtime.Instance {
    const sanitizer = @import("html").sanitizer;
    var converted = try sanitizer.convertOptions(instance.ctx, options.getOrDefault(.{}).sanitizer, true);
    defer converted.deinit();
    const allocator = instance.ctx.allocator;
    const realm = engine.currentRealm() orelse instance.ctx;
    // Steps 3-4: "Let sanitizerConfig be the result of getting a sanitizer
    // config from options given options and true" - remove unsafe applied.
    var config = try sanitizer.documentConfig(instance.ctx, &converted, true);
    defer config.deinit();
    const filter: sanitizer.ParseFilter = .{ .data = &config.data, .allocator = allocator };
    const origin: ?*OriginRecord = if (globalOfRealm(realm)) |global| try @import("dom").global_settings.shareableOriginOf(global) else null;
    // Step 5: "Parse HTML from a string given document, html, and
    // sanitizerConfig".
    const document = @import("html").dom_parser.parseHTML(allocator, realm, html.asSlice(), .{ .allow_declarative_shadow_roots = true, .origin = origin, .parser_sanitizer = filter.parserSanitizer() }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.NotSupportedError,
    };
    errdefer @import("dom").node_creation.destroyUninserted(document);
    try @import("dom").document_internals.setContentType(document, "text/html");
    // What the parser could not decide (an allocation failure in an
    // attribute's URL check keeps it) is filtered after the parse.
    try sanitizer.sanitize(document, &config, false);
    // To script: its first wrapper takes its born reference (refcount7).
    @import("dom").refcount.offerDocument(document);
    return document;
}

/// HTML 8.5.2 parseHTMLUnsafe, steps 1–6.
pub fn call_static_parseHTMLUnsafe(instance: *runtime.Instance, html: typedefs.TrustedHTMLOrDOMString, options: webidl.Opt(typedefs.ParseHTMLUnsafeOptionsOrTrustedHTMLParserOptions)) anyerror!*runtime.Instance {
    const parser_options = @import("html").parser_options;
    const allocator = instance.ctx.allocator;
    const realm = engine.currentRealm() orelse instance.ctx;
    // WebIDL conversion of the options' sanitizer member precedes the steps.
    const given = try parser_options.ParserOptions.fromUnion(realm, if (options.wasPassed()) options.getValue() else null);
    // Step 1: "Let (compliantHTML, compliantOptions) be the result of
    // invoking the get trusted type compliant input algorithm with the
    // current global object, html, options, and "Document parseHTMLUnsafe"."
    const compliant = try parser_options.compliantInput(allocator, globalOfRealm(realm), @import("dom").trusted_types.inputFrom(html), given, "Document parseHTMLUnsafe", .html, true);
    defer allocator.free(compliant.html);
    var compliant_options = compliant.options;
    defer compliant_options.deinit();
    // Steps 2-3: "Let document be a new Document, whose content type is
    // "text/html" and origin is this's relevant global object's associated
    // Document's origin" (no browsing context: scripting is disabled); "set
    // document's allow declarative shadow roots to true".
    // Step 4: "Let sanitizerConfig be the result of getting a sanitizer
    // config from options given compliantOptions and false."
    var config = try compliant_options.sanitizerConfig(realm, false);
    defer if (config) |*held| held.deinit();
    // Step 5: "Parse HTML from a string given document, compliantHTML, and
    // sanitizerConfig" - whose parser takes the document's allow
    // declarative shadow roots and sanitizes with the configuration as it
    // parses (row 41 review M2/S2: none filters nothing).
    const origin: ?*OriginRecord = if (globalOfRealm(realm)) |global| try @import("dom").global_settings.shareableOriginOf(global) else null;
    const filter: ?@import("html").sanitizer.ParseFilter = if (config) |*held| .{ .data = &held.data, .allocator = allocator } else null;
    const document = @import("html").dom_parser.parseHTML(allocator, realm, compliant.html, .{
        .allow_declarative_shadow_roots = true,
        .origin = origin,
        .parser_sanitizer = if (filter) |*parse_filter| parse_filter.parserSanitizer() else null,
    }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return error.NotSupportedError,
    };
    const document_internals = @import("dom").document_internals;
    errdefer @import("dom").node_creation.destroyUninserted(document);
    try document_internals.setContentType(document, "text/html");
    // What the parser could not decide (an allocation failure in an
    // attribute's URL check keeps it) is filtered after the parse.
    if (config) |*held| try @import("html").sanitizer.sanitize(document, held, false);
    // Step 6. To script: its first wrapper takes its born reference
    // (refcount7).
    @import("dom").refcount.offerDocument(document);
    return document;
}

/// `realm`'s global object, if it has one.
fn globalOfRealm(realm: runtime.Context) ?*runtime.Instance {
    const engine_realm = realm.realm orelse return null;
    return @ptrCast(@alignCast(engine_realm.global_object orelse return null));
}

/// Operation: exitPictureInPicture
pub fn call_exitPictureInPicture(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: elementFromPoint (CSSOM View 5): "1. If either argument is
/// negative, x is greater than the viewport width ..., or y is greater than
/// the viewport height ..., or there is no viewport associated with the
/// document, return null. 2. If there is a box in the viewport that would be
/// a target for hit testing at coordinates x,y ..., return the associated
/// element. 3. If the document has a root element, return the root element.
/// 4. Return null." Steps 1-3 are the renderer's hit test (html.layout_reads
/// .hitTest: its answers end with the root element), retargeted against
/// this document, as Blink's TreeScope::HitTestPoint retargets: a hit in a
/// shadow tree answers its host. With no renderer there is no viewport to
/// hit test in, and every point answers null.
/// Spec: https://drafts.csswg.org/cssom-view/#dom-document-elementfrompoint
pub fn call_elementFromPoint(instance: *runtime.Instance, x: f64, y: f64) anyerror!?*runtime.Instance {
    const allocator = instance.ctx.allocator;
    const hits = try @import("html").layout_reads.hitTest(instance, x, y, allocator);
    defer allocator.free(hits);
    if (hits.len == 0) return null;
    return @import("dom").retarget.retargetAgainst(hits[0], instance);
}

/// Operation: createElement
/// DOM §4.6 - Creates an element with the given local name
/// Spec: https://dom.spec.whatwg.org/#dom-document-createelement
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#elements-in-the-dom
///
/// Creates an element with the correct interface based on tag name.
/// HTML tag names dispatch to their corresponding interfaces (e.g., "iframe" → HTMLIFrameElement).
/// Unknown tag names create HTMLUnknownElement.
pub fn call_createElement(instance: *runtime.Instance, localName: runtime.DOMString, options: webidl.Opt(typedefs.DOMStringOrElementCreationOptions)) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // The binding converted the arguments before these steps, and that can
    // run script (a getter on `options`, a toString). A realm whose engine
    // went meanwhile - the collector took a detached frame's realm - takes
    // no further step: `engineGone()` is true from that moment
    // (engine.Context). The guard this replaces compared `hasEngine()`
    // around the impl's own conversion of `options`.
    //
    // UNREACHABLE TODAY, and not covered by a test: the receiver's wrapper
    // keeps its creation context alive for the whole call, and a realm ends
    // only in a queued task, so script run by the conversion cannot make
    // this realm's engine go. Measured (lane bind1 batch B, B5, 2026-11-24,
    // server1): tests/wpt/crane/bind1-conversion-removes-frame.html on two
    // bug-finding runners, one with these guards removed - 6 of 6 cases
    // passed on both and the six calls did the same on both (createElement,
    // createElementNS and importNode returned their node after the getter
    // removed the frame and collected). Kept as a defence against a future
    // synchronous realm end: do not remove it as dead code, and do not count
    // it as tested. The same guard, for the same reason: createElementNS and
    // importNode below, ElementInternals.setFormValue.
    if (instance.ctx.engineGone()) return error.InvalidStateError;
    const realm = instance.ctx;
    const allocator = realm.allocator;

    // DOM 4.5 createElement step 1: "If localName is not a valid element local
    // name, then throw an "InvalidCharacterError" DOMException."
    if (!names.isValidElementLocalName(localName.asSlice())) return error.InvalidCharacterError;

    // Step 2: "If this is an HTML document, then set localName to localName in
    // ASCII lowercase."
    const lowered: ?[]u8 = if (internal.doc_type == .html) try std.ascii.allocLowerString(allocator, localName.asSlice()) else null;
    defer if (lowered) |l| allocator.free(l);
    const local_name_slice: []const u8 = lowered orelse localName.asSlice();

    // Step 3: flatten element creation options; the legacy string is ignored.
    // The binding converted `options` before these steps (WebIDL: every
    // argument converts before the operation's steps run).
    const flattened = try @import("html").custom_element_creation.flatten(instance, elementCreationOptions(options));
    defer flattened.deinit(allocator);

    // Step 4: "Let namespace be the HTML namespace, if this is an HTML document
    // or this's content type is "application/xhtml+xml"; otherwise null."
    //
    // Leaving this null made a script-created <div> and a parser-created <div>
    // differ: the parser already puts elements in the HTML namespace, so
    // getElementsByTagNameNS, matches() and cloning disagreed depending on how
    // the element happened to be made.
    const in_html_namespace = internal.doc_type == .html or
        std.mem.eql(u8, internal.content_type.asSlice(), "application/xhtml+xml");

    // Step 5: create an element given this, localName, namespace.
    return @import("html").custom_element_creation.create(.{
        .document = instance,
        .local_name = local_name_slice,
        .namespace = if (in_html_namespace) html_namespace else null,
        .is_value = flattened.is_value,
        .registry = .{ .explicit = flattened.registry },
        .synchronous = true,
    });
}

const html_namespace = "http://www.w3.org/1999/xhtml";

/// DOM create-an-element with the default options, used by Document's other
/// algorithms. The factory operations explicitly set synchronous creation.
fn createAnElement(instance: *runtime.Instance, local_name: []const u8, namespace: ?[]const u8, prefix: ?[]const u8) !*runtime.Instance {
    return @import("html").custom_element_creation.create(.{
        .document = instance,
        .local_name = local_name,
        .namespace = namespace,
        .prefix = prefix,
    });
}

/// Create an element in the HTML namespace: it implements the interface HTML's
/// "element interface" algorithm names for `local_name`, matched exactly.
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#htmlelement
pub fn createHTMLElement(
    allocator: std.mem.Allocator,
    ctx: runtime.Context,
    local_name: []const u8,
) !*runtime.Instance {
    return switch (html_core.element_interface.forLocalName(local_name)) {
        inline else => |which| @field(interfaces, @tagName(which)).init(allocator, ctx),
    };
}

/// Operation: releaseEvents
/// Legacy no-op method for event capture.
pub fn call_releaseEvents(instance: *runtime.Instance) anyerror!void {
    _ = instance;
    // No-op - legacy method
}

/// Operation: queryCommandSupported
/// Returns whether an editing command is supported by this implementation.
/// Spec: https://html.spec.whatwg.org/multipage/interaction.html#dom-document-querycommandsupported
pub fn call_queryCommandSupported(instance: *runtime.Instance, commandId: runtime.DOMString) anyerror!bool {
    try requireHtmlOrXhtmlForEditing(instance);
    const command_name = commandId.asSlice();
    return editing.queryCommandSupported(command_name);
}

/// Operation: hasPrivateToken
pub fn call_hasPrivateToken(instance: *runtime.Instance, issuer: runtime.USVString) anyerror!runtime.JSValue {
    _ = instance;
    _ = issuer;
    return error.NotImplemented;
}

/// Operation: open
/// HTML §8.4.1 - Opens the document for writing
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#dom-document-open
///
pub fn call_open(instance: *runtime.Instance, unused1: webidl.Opt(runtime.DOMString), unused2: webidl.Opt(runtime.DOMString)) anyerror!*runtime.Instance {
    _ = unused1;
    _ = unused2;

    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: If this is an XML document, throw InvalidStateError
    if (internal.doc_type == .xml) {
        return error.InvalidStateError;
    }

    // Step 2: If throw-on-dynamic-markup-insertion counter > 0, throw InvalidStateError
    if (internal.throw_on_dynamic_markup_insertion_counter > 0) {
        return error.InvalidStateError;
    }

    // Step 3: "Let entryDocument be the entry global object's associated
    // Document."
    const entry_document = documentOfRealm(engine.entryRealm()) orelse instance;
    // Step 4: "If document's origin is not same origin to entryDocument's
    // origin, then throw a SecurityError" - before the parser/unload early
    // returns. Same origin, not same origin-domain: document.domain does not
    // change it; and the same opaque origin is same origin
    // (`sameOriginForOpen`).
    if (!try sameOriginForOpen(instance, entry_document)) return error.SecurityError;
    const entry_pin = if (entry_document.ctx.hasEngine())
        try engine.retainValue(entry_document.ctx, .{ .instance = entry_document })
    else
        null;
    defer if (entry_pin) |held| held.release();

    // Step 5: "If document has an active parser whose script nesting level
    // is greater than 0, then return document." - an inline script of the
    // page being parsed calls document.open(), which is ignored. The parser
    // nesting level comes from tree construction, since a script-created
    // parser also has an insertion point while no script is running.
    if (internal.input_stream_manager) |stream| {
        if (stream.isExecutingScript()) return instance;
    }

    // Step 6: Check unload counter
    if (internal.unload_counter > 0) {
        return instance; // Return document unchanged
    }

    // Step 7: Check if active parser was aborted
    if (internal.active_parser_was_aborted) {
        return instance; // Return document unchanged
    }

    // Step 8: "If document's node navigable is non-null and document's node
    // navigable's ongoing navigation is a navigation ID, then stop loading
    // document's node navigable."
    //
    // Deviation, stated (golden rule 2, no newer spec involved: the browsers
    // differ from the spec text, and Chrome and Safari are the majority). The
    // spec checks only for an ongoing navigation ID, and a declarative
    // refresh that is set up but has not come due is none, so open() stops
    // nothing. Chrome and Safari stop: a refresh of time 0 that has not
    // navigated yet is an attempt to navigate too. Stopping loading aborts
    // the document ("abort a document" step 2 cancels every fetch in its
    // context, whatever its progress), and the refresh, the navigation
    // stopped, ends with it.
    // - Blink, third_party/blink/renderer/core/dom/document.cc
    //   Document::open(): StopAllLoaders when HasProvisionalNavigation() or
    //   IsHttpRefreshScheduledWithin(base::TimeDelta()) ("we want to treat
    //   ongoing navigation and queued navigation the same way", whatwg/html
    //   #3975). core/loader/frame_loader.cc FrameLoader::StopAllLoaders
    //   calls Document::CancelParsing, which cancels the refresh
    //   (http_refresh_scheduler_->Cancel()).
    // - WebKit, Source/WebCore/dom/Document.cpp Document::open: stopAllLoaders
    //   when loader/NavigationScheduler.cpp hasQueuedNavigation() (a
    //   scheduled redirect whose delay is 0). loader/FrameLoader.cpp
    //   FrameLoader::didExplicitOpen cancels the scheduler.
    // - Gecko follows the spec text: dom/base/Document.cpp Document::Open
    //   stops only when docshell/base/nsDocShell.cpp
    //   nsDocShell::GetIsAttemptingToNavigate() ("the document.open spec says
    //   to abort even if there's just a queued navigation task, sort of ...
    //   for now let's not do that").
    // When a refresh waits is an open spec issue (whatwg/html#4003, "meta
    // refresh waiting is broken").
    // wpt.fyi (WPT 792c7512e3: Chrome 157, Firefox 159, Safari 27.2),
    // html/webappapis/dynamic-markup-insertion/opening-the-input-stream/
    // abort-refresh-immediate.window.js:
    // - Chrome 6/6.
    // - Firefox 4/6: never stops, so its XMLHttpRequest cases TIMEOUT.
    // - Safari 4/6: it stops, but its XMLHttpRequest cases TIMEOUT because
    //   XMLHttpRequest::didFail fires error, not abort, for a cancellation
    //   the client did not ask for.
    // Without this, the fetch was aborted only by the refresh's own
    // navigation, from its timer: the lifecycle task queued behind the load
    // event arms the timer, and the timer fires a turn later. A response
    // that arrived while the load task still ran had its task queued first
    // and resolved the promise (the file's third flake: 12 of 80 fetches
    // under load, every one this way).
    if (zeroTimeRefreshAwaitingNavigation(instance, internal)) |refresh| {
        internal.declarative_refresh = null;
        refresh.cancel();
        @import("dom").content_navigables.stopLoading(instance);
    } else {
        @import("dom").content_navigables.stopLoadingIfNavigating(instance);
    }

    // Detach the previous parser before replacing its DOM.
    // A parser pump currently on the stack keeps its own reference until
    // that invocation has restored its input stream's insertion limits.
    internal.script_delivery_continuation_suppressed = true;
    @import("html").script_execution.discardParserScripts(instance);
    discardDocumentParser(internal);
    internal.parsing_end_waiting_on_scripts = false;
    // Step 16 replaces the parser. An old "the end" suspended at steps
    // 7-8 no longer completes this stream; only its explicit EOF can do so.
    // Post-load readiness and completely-loaded time remain unchanged.
    internal.load_waiting_on_delay = false;

    // Step 9: "For each shadow-including inclusive descendant node of
    // document, erase all event listeners and handlers given node."
    eraseListenersOfTree(instance);

    // Step 10: "If document is the associated Document of document's
    // relevant global object, then erase all event listeners and handlers
    // given document's relevant global object."
    if (internal.default_view) |window| {
        if ((interfaces.Window.get_document(window) catch null) == instance) {
            @import("dom").event_handlers.eraseAll(window);
        }
    }

    // Step 11: "Replace all with null within document."
    // Keep removals in open's outer reaction scope. An inner removeChild
    // scope would invoke disconnected callbacks before step 16's parser.
    const dom = @import("dom");
    const document_base = dom.instance_bridge.getNodeBase(instance) orelse return error.InvalidStateError;
    try dom.mutation.replaceAll(@as(?*dom.NodeBase, null), document_base);

    // Reset document element and doctype references
    internal.document_element = null;
    internal.doctype = null;

    // Step 12: update the current history entry in place. The default
    // serializedData preserves history.state. Only a different entry
    // document loses its fragment; a detached document keeps its own URL.
    if (isFullyActive(instance)) {
        const entry_url = try interfaces.Document.get_URL(entry_document);
        defer entry_document.ctx.allocator.free(entry_url);
        const end = if (entry_document == instance) entry_url.len else std.mem.indexOfScalar(u8, entry_url, '#') orelse entry_url.len;
        if (internal.default_view) |window| {
            @import("dom").history_traversal.urlAndHistoryUpdate(window, entry_url[0..end], null, .replace);
            // Associated documents read the context's live URL. Drop a
            // prior explicit URL so later pushState updates stay visible.
            if (internal.url.len > 0) internal.allocator.free(internal.url);
            internal.url = "";
            // The cookie URL becomes the entry document's (its cookie URL,
            // not its current URL) - two of three browsers: Blink's
            // Document::open sets cookie_url_ to the entered window's
            // document's CookieURL() (document.cc, whose own comment weighs
            // removing it and keeps it for web compatibility), WebKit's does
            // setCookieURL(entryDocument->cookieURL()) (Document.cpp). The
            // URL update above is a same-document change, which leaves it.
            if (entry_document != instance) {
                if (getInternal(entry_document)) |entry_internal| if (entry_internal.default_view) |entry_window| {
                    if (dom.global_settings.cookieUrlOf(entry_window)) |cookie_url| window.ctx.setCreationUrl(cookie_url) catch {};
                };
            }
        }
    }

    // Step 13: "Set document's is initial about:blank to false."
    internal.is_initial_about_blank = false;

    // Step 14: "If document's iframe load in progress flag is set, then set
    // document's mute iframe load flag." A load handler that writes to its
    // frame's document does not make the frame fire load again.
    //
    // Stated deviation, golden rule 2 [ruling docclose1-1]: no newer spec
    // (whatwg/html#4292, open since 2019: the flag "doesn't seem to
    // accurately capture what UAs do"), and Chrome, Firefox and Safari agree
    // on two things the flag does not say (lane docclose1's probe, 2026-12-03:
    // Chrome 157/158, Firefox 161, Safari 27.0.1; tmp/probes/docclose1/).
    // (A) A document opened while its own load event is being dispatched -
    //   in its window's load listeners, in its container's (the iframe's load
    //   is dispatched inside the window's), in its first pageshow listeners,
    //   in a microtask any of them queues, or in the load listeners of an
    //   initial about:blank's iframe as it is inserted - fires no load at its
    //   window and none at its container when the parser made here ends:
    //   `load_aborted` below, which completeLoading reads. HTML's "the end"
    //   step 11.5 fires load whatever the moment. The span is Blink's and
    //   WebKit's, which include pageshow (Chrome and Safari fire no load for
    //   an open in a pageshow listener; Firefox, whose span ends before
    //   pageshow, does).
    // (B) The mute lasts until the next open: opened again in a later task,
    //   the document fires load at its window and then at its iframe in all
    //   three browsers, so this step ASSIGNS the flag rather than only setting
    //   it.
    // And an open() that is never closed mutes nothing of the load under way:
    // opened (no close()) in the frame window's load listener, the iframe's
    // load and the first pageshow still fire in all three (the probe's p166c
    // row), so `load_aborted` - read only as a parser's "the end" completes -
    // rather than the iframe load event steps' step 3 carries (A).
    // The engines: Blink document.cc (f91a7dfac24e) Document::ImplicitOpen
    // resets load_event_progress_ to kLoadEventNotRun unless it is
    // kLoadEventInProgress, which Document::DispatchLoadEventAndFinalize holds
    // around LocalDOMWindow::DispatchLoadAndPageshowEvents (the window's load,
    // the owner's load from DispatchLoadEvent, pageshow), and ShouldComplete is
    // false while it does. Gecko Document::Open (04739ed73236) sets
    // mSkipLoadEventAfterClose to mLoadEventFiring, which
    // nsDocumentViewer::LoadComplete holds around the window's load, and
    // nsDocLoader::DocLoaderIsEmpty fires a document.open load only when it
    // is clear. WebKit Document::implicitClose (7c6264d687e6) fires no load
    // while m_processingLoadEvent, which spans dispatchWindowLoadEvent and
    // dispatchPageshowEvent, and FrameLoader::didExplicitOpen clears
    // m_didCallImplicitClose so that a later open loads again.
    internal.mute_iframe_load = internal.iframe_load_in_progress;
    internal.load_aborted = internal.in_load_event or internal.iframe_load_in_progress;

    // Step 15: "Set document to no-quirks mode."
    internal.mode = .no_quirks;

    // Steps 16-17: create a parser that waits for document.close()'s EOF,
    // with its insertion point just before its empty stream's end.
    // Steps 11-12 can run unload/currententrychange handlers that open this
    // document again. Association replaces that parser too: release its
    // scripts and the document's reference before installing our parser.
    internal.script_delivery_continuation_suppressed = true;
    @import("html").script_execution.discardParserScripts(instance);
    discardDocumentParser(internal);
    internal.parsing_end_waiting_on_scripts = false;
    internal.load_waiting_on_delay = false;
    const parser = try @import("html").scripted_parser.DocumentParser.create(
        internal.allocator,
        instance.ctx,
        instance,
        // HTML 8.1.3.4: scripting is disabled for a node whose document's
        // browsing context is null, including a retained destroyed document.
        internal.default_view != null and !internal.destroyed and isScriptingEnabled(instance),
        &activeParserFinished,
    );
    internal.parser_epoch +%= 1;
    parser.document_epoch = internal.parser_epoch;
    internal.script_delivery_continuation_suppressed = false;
    internal.active_parser = parser;
    internal.input_stream_manager = &parser.input_stream;
    internal.is_script_created_parser = true;
    internal.insertion_point = 0;

    // Step 18: update readiness after erasing the old listeners.
    updateReadiness(instance, ._loading_);

    // A host hears the document was opened (html_core.navigation.observer
    // document_opened: CDP Page.documentOpened), once its steps are done -
    // Blink's Document::open ends in FrameLoader::DidExplicitOpen ->
    // probe::DidOpenDocument. A document no navigable shows tells no one.
    if (internal.default_view) |window| if (@import("dom").browser_state.browsingContextOf(window)) |bc| {
        if (interfaces.Document.get_URL(instance)) |url| {
            defer instance.ctx.allocator.free(url);
            const observer = html_core.navigation.observer;
            observer.notify(bc.navigables, .{ .navigable_id = bc.id, .event = .{ .document_opened = .{
                .url = url,
                .document = .{ .document = instance, .generation = runtime.SlabAllocator.generationOf(instance) },
            } } });
        } else |_| {}
    };

    // Return the document
    return instance;
}

/// The document open steps' step 8, its stated deviation: `document`'s
/// declarative refresh, when its time is 0 and it has not navigated yet, in
/// a document its node navigable shows (the step's "node navigable is
/// non-null"; Blink's GetFrame(), WebKit's frame()).
fn zeroTimeRefreshAwaitingNavigation(document: *runtime.Instance, internal: *InternalState) ?*DeclarativeRefresh {
    const refresh = internal.declarative_refresh orelse return null;
    if (refresh.delay_ms != 0) return null;
    if (internal.default_view == null or !isShownByItsWindow(document)) return null;
    return refresh;
}

fn documentOfRealm(realm: ?runtime.Context) ?*runtime.Instance {
    const record = (realm orelse return null).getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    if (global.stateAs(interfaces.Window.State) == null) return null;
    return interfaces.Window.get_document(global) catch null;
}

/// "The document open steps" step 4's test: whether `document`'s origin is
/// same origin with `entry_document`'s (HTML "same origin" - not "same
/// origin-domain": document.domain does not change it).
///
/// Step 1 of "same origin" is "If A and B are the same opaque origin, then
/// return true": an opaque origin is the same as itself. HTML shares one
/// origin between documents - an initial about:blank document and its
/// creator ("create a new browsing context and document" steps 5.1 and 7),
/// an about:blank iframe and the data: or sandboxed page that made it, the
/// about:blank popup of a frame sandboxed with allow-popups-to-escape-sandbox
/// - and Crane's documents share it as one OriginRecord. Comparing the two
/// serializations here, as Crane did, called every such pair cross-origin
/// ("null" is every opaque origin's serialization), and the creator's write
/// into its own popup threw SecurityError (GitHub #628, [ruling opq1-1]).
/// All three engines compare by identity at this step: Blink
/// Document::open (SecurityOrigin::IsSameOriginWith, an opaque origin's
/// nonce), WebKit Document::open (SecurityOrigin::isSameOriginAs, its
/// opaqueOriginIdentifier) and Gecko Document::Open (BasePrincipal::
/// FastEquals, a null principal's unique origin string); Chrome 159,
/// Firefox 161 and Safari 27.3 let such a frame write into its popup
/// (wpt-results/lanes/opq1/probes).
fn sameOriginForOpen(document: *runtime.Instance, entry_document: *runtime.Instance) !bool {
    // A detached document created in this realm inherits its creator's
    // origin, including an opaque origin's identity.
    if (document.ctx == entry_document.ctx) return true;
    const own_document = if ((getInternal(document) orelse return false).default_view == null)
        documentOfRealm(document.ctx) orelse document
    else
        document;
    const own_internal = getInternal(own_document) orelse return false;
    const entry_internal = getInternal(entry_document) orelse return false;
    // "Same origin" step 1: one origin record is one origin, opaque or not -
    // decided before anything is serialized.
    if (own_internal.origin != null and own_internal.origin == entry_internal.origin) return true;
    const own = try serializedOrigin(own_document, own_internal, document.ctx.allocator);
    defer if (own) |value| document.ctx.allocator.free(value);
    const entry = try serializedOrigin(entry_document, entry_internal, document.ctx.allocator);
    defer if (entry) |value| document.ctx.allocator.free(value);
    // Step 1 for two records of one opaque origin (its identity, carried as
    // a nonce: dom.origin_record), then step 2: two tuple origins with the
    // same scheme, host and port. A serialization alone ("null") names no
    // opaque origin.
    return @import("dom").origin_record.sameOrigin(
        .{ .serialized = own orelse "null", .record = own_internal.origin },
        .{ .serialized = entry orelse "null", .record = entry_internal.origin },
    );
}

/// open(url, name, features): "1. If this is not fully active, then throw an
/// "InvalidAccessError" DOMException. 2. Return the result of running the
/// window open steps with url, name, and features." - on this's relevant
/// global object, whose open() runs them.
pub fn call_open__1(instance: *runtime.Instance, url: runtime.USVString, name: runtime.DOMString, features: runtime.DOMString) anyerror!?typedefs.WindowProxy {
    const internal = getInternal(instance) orelse return error.InvalidAccessError;
    // Step 1: fully active - the active document of a browsing context that
    // still has it.
    if (internal.destroyed) return error.InvalidAccessError;
    const window = internal.default_view orelse return error.InvalidAccessError;
    if ((interfaces.Window.get_document(window) catch null) != instance) return error.InvalidAccessError;
    // Step 2.
    return interfaces.Window.call_open(
        window,
        webidl.Opt(runtime.USVString).passed(url),
        webidl.Opt(runtime.DOMString).passed(name),
        webidl.Opt(runtime.DOMString).passed(features),
    );
}

/// document.open() step 9: "erase all event listeners and handlers" of
/// `document` and each of its descendants, in tree order.
fn eraseListenersOfTree(document: *runtime.Instance) void {
    var node: ?*runtime.Instance = document;
    while (node) |current| {
        @import("dom").event_handlers.eraseAll(current);
        if (@import("dom").shadow_hosts.rootForHost(current)) |shadow| {
            eraseListenersOfTree(shadow);
        }
        if (interfaces.Node.get_firstChild(current) catch null) |first| {
            node = first;
            continue;
        }
        var cursor = current;
        node = while (true) {
            if (cursor == document) break null;
            if (interfaces.Node.get_nextSibling(cursor) catch null) |next| break next;
            cursor = (interfaces.Node.get_parentNode(cursor) catch null) orelse break null;
        };
    }
}

/// Operation: hasUnpartitionedCookieAccess
pub fn call_hasUnpartitionedCookieAccess(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: hasRedemptionRecord
pub fn call_hasRedemptionRecord(instance: *runtime.Instance, issuer: runtime.USVString) anyerror!runtime.JSValue {
    _ = instance;
    _ = issuer;
    return error.NotImplemented;
}

/// Operation: execCommand
/// Executes an editing command.
/// Spec: https://html.spec.whatwg.org/multipage/interaction.html#dom-document-execcommand
///
/// This implementation performs actual DOM manipulation for formatting commands.
/// The editing module (html_core) provides command parsing and validation,
/// but DOM manipulation happens here since impls has access to interfaces.
pub fn call_execCommand(instance: *runtime.Instance, commandId: runtime.DOMString, showUI: webidl.Opt(bool), value: webidl.Opt(typedefs.TrustedHTMLOrDOMString)) anyerror!bool {
    try requireHtmlOrXhtmlForEditing(instance);
    const internal = getInternal(instance) orelse return false;

    // Get command name (case-insensitive per spec)
    const command_name = commandId.asSlice();
    _ = showUI; // Ignored by modern browsers

    // The editing spec declares value as (TrustedHTML or DOMString), default
    // "" (https://w3c.github.io/editing/docs/execCommand/#execcommand()). Its
    // steps name no Trusted Types check; the engines run one for the
    // insertHTML command only, once the command is known (Gecko,
    // dom/base/Document.cpp ConvertToInternalCommand: sink "Document
    // execCommand", the 'script' sink group): value becomes the result of
    // the get trusted type compliant string algorithm with TrustedHTML,
    // this's relevant global object, value, "Document execCommand" and
    // "script" - the IDL default "" included, a string. Every other command
    // takes the string, or the TrustedHTML's data.
    var compliant: ?[]u8 = null;
    defer if (compliant) |text| internal.allocator.free(text);
    const value_slice: ?[]const u8 = if (std.ascii.eqlIgnoreCase(command_name, "insertHTML")) checked: {
        const given: typedefs.TrustedHTMLOrDOMString = if (value.wasPassed()) value.value else .{ .domstring = runtime.DOMString.initInterned("") };
        compliant = try @import("dom").trusted_types.compliantStringFor(internal.allocator, .html, instance, given, "Document execCommand");
        break :checked compliant.?;
    } else if (value.wasPassed())
        @import("dom").trusted_types.inputFrom(value.value).stringified()
    else
        null;

    // The Editing spec's commands in the html module
    // (src/html/execcommand/), which runs the method's enabled check and
    // input event itself; value is "" when not passed (step 2).
    if (@import("html").execcommand.Command.fromName(command_name)) |command| {
        return @import("html").execcommand.execCommand(instance, command, value_slice orelse "");
    }

    // For unsupported commands, delegate to the editing module for stub handling
    return editing.execCommand(
        internal.allocator,
        @ptrCast(instance),
        command_name,
        false,
        value_slice,
    ) catch |err| {
        if (@import("builtin").mode == .debug) {
            log.err("execCommand error: {any}", .{err});
        }
        return false;
    };
}

/// Operation: measureElement
pub fn call_measureElement(instance: *runtime.Instance, element: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    _ = element;
    return error.NotImplemented;
}

/// Operation: write
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#dom-document-write
/// "The document.write(...text) method steps are to run the document write
/// steps with this, text, false, and "Document write"."
pub fn call_write(instance: *runtime.Instance, text: []const typedefs.TrustedHTMLOrDOMString) anyerror!void {
    return documentWriteSteps(instance, text, false, "Document write");
}

/// A host's discouragedAPIUse violation for a write that reaches a parser
/// (dom.performance_monitor; Blink's Document::write reports it there, before
/// parser_->insert).
fn reportDocumentWrite(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    const view = internal.default_view orelse return;
    @import("dom").performance_monitor.reportUntimed(view.ctx, .discouraged_api_use, "Avoid using document.write(). https://developers.google.com/web/updates/2016/08/removing-document-write");
}

/// The document write steps, given `instance`, `text`, `line_feed` and
/// `sink`.
///
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#document-write-steps
fn documentWriteSteps(instance: *runtime.Instance, text: []const typedefs.TrustedHTMLOrDOMString, line_feed: bool, sink: []const u8) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const trusted_types = @import("dom").trusted_types;

    // Step 1: "Let string be the empty string."
    var string: std.ArrayList(u8) = .empty;
    defer string.deinit(internal.allocator);
    // Step 2: "Let isTrusted be false if text contains a string; otherwise
    // true."
    var is_trusted = true;
    // Step 3: "For each value of text: if value is a TrustedHTML object,
    // then append value's associated data to string; otherwise, append
    // value to string."
    for (text) |value| {
        const input = trusted_types.inputFrom(value);
        if (input == .string) is_trusted = false;
        try string.appendSlice(internal.allocator, input.stringified());
    }
    // Step 4: "If isTrusted is false, set string to the result of invoking
    // the get trusted type compliant string algorithm with TrustedHTML,
    // this's relevant global object, string, sink, and "script"."
    if (!is_trusted) {
        const compliant = try trusted_types.compliantStringFor(internal.allocator, .html, instance, typedefs.TrustedHTMLOrDOMString{ .domstring = runtime.DOMString.initInterned(string.items) }, sink);
        defer internal.allocator.free(compliant);
        string.clearRetainingCapacity();
        try string.appendSlice(internal.allocator, compliant);
    }
    // Step 5: "If lineFeed is true, append U+000A LINE FEED to string."
    if (line_feed) try string.append(internal.allocator, '\n');

    // Step 6: "If document is an XML document, then throw an
    // "InvalidStateError" DOMException."
    if (internal.doc_type == .xml) return error.InvalidStateError;

    // Step 7: "If document's throw-on-dynamic-markup-insertion counter is
    // greater than 0, then throw an "InvalidStateError" DOMException."
    if (internal.throw_on_dynamic_markup_insertion_counter > 0) return error.InvalidStateError;

    // Step 8: "If document's active parser was aborted is true, then return."
    if (internal.active_parser_was_aborted) return;

    // In document.write() (Blink's IsInDocumentWrite) while it inserts and
    // parses: a parser-blocking script prepared meanwhile was written.
    const write_lists = @import("dom").document_scripts.of(instance);
    if (write_lists) |lists| lists.document_write_depth += 1;
    defer if (write_lists) |lists| {
        lists.document_write_depth -|= 1;
    };

    // Keep document.open()'s parser alive through nested script and through
    // processInserted restoring the stream's limits. Reentrant open/close
    // can detach it before the outer write has returned.
    var kept_parser = internal.active_parser;
    var parser_call: ?@import("html").scripted_parser.DocumentParser.ActiveCall = if (kept_parser) |parser|
        try parser.protect()
    else
        null;
    defer if (parser_call) |held| held.deinit();

    // A parser is running (the document's own, a frame's, or a script-created)
    // and has an insertion point - it runs the script calling us, or a script
    // that script's write() inserted.
    if (internal.input_stream_manager) |stream| {
        if (stream.hasInsertionPoint()) {
            reportDocumentWrite(instance);
            // Step 10: "Insert string into the input stream just before the
            // insertion point."
            try stream.insert(string.items);
            // Step 11: "If document's pending parsing-blocking script is
            // null, then have the HTML parser process string, one code point
            // at a time, processing resulting tokens as they are emitted, and
            // stopping when the tokenizer reaches the insertion point or when
            // the processing of the tokenizer is aborted by the tree
            // construction stage."
            if (internal.scripts.pending_parsing_blocking_script == null) stream.processInserted();
            if (kept_parser) |parser| try parser.finishIfPossible();
            return;
        }
    }

    // Step 9: the insertion point is undefined.
    if (internal.insertion_point == null) {
        // Step 9.1: "If document's unload counter is greater than 0 or
        // document's ignore-destructive-writes counter is greater than 0, then
        // return."
        if (internal.scripts.ignore_destructive_writes_counter > 0 or internal.unload_counter > 0) {
            return;
        }
        // Step 9.2: "Run the document open steps with document": its
        // listeners are erased, its children replaced with nothing, and a
        // script-created parser is its parser, with an insertion point.
        _ = try call_open(instance, webidl.Opt(runtime.DOMString).notPassed(), webidl.Opt(runtime.DOMString).notPassed());
        // The open steps return early - an active parser running a script,
        // an unload in progress, an aborted parser - without a
        // script-created parser; then nothing is written.
        if (!internal.is_script_created_parser) return;
        if (parser_call) |held| held.deinit();
        parser_call = null;
        kept_parser = internal.active_parser;
        if (kept_parser) |parser| parser_call = try parser.protect();
    }
    const stream = internal.input_stream_manager orelse return;
    reportDocumentWrite(instance);
    // Steps 10-11 apply to the newly created parser as to an existing one.
    try stream.insert(string.items);
    if (internal.scripts.pending_parsing_blocking_script == null) stream.processInserted();
    if (kept_parser) |parser| try parser.finishIfPossible();
}

/// Operation: createAttribute
/// DOM §4.6 - Creates an Attr node with the given local name
/// Spec: https://dom.spec.whatwg.org/#dom-document-createattribute
///
/// Steps:
/// 1. If localName does not match the Name production, throw InvalidCharacterError
/// 2. If this is an HTML document, set localName to ASCII lowercase
/// 3. Return a new Attr with localName as local name
pub fn call_createAttribute(instance: *runtime.Instance, localName: runtime.DOMString) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: "If localName is not a valid attribute local name, then throw
    // an "InvalidCharacterError" DOMException."
    if (!names.isValidAttributeLocalName(localName.asSlice())) return error.InvalidCharacterError;

    // Step 2: "If this is an HTML document, then set localName to localName
    // in ASCII lowercase."
    const lowered: ?[]u8 = if (internal.doc_type == .html)
        try std.ascii.allocLowerString(internal.allocator, localName.asSlice())
    else
        null;
    defer if (lowered) |l| internal.allocator.free(l);
    const local_name = lowered orelse localName.asSlice();

    // Step 3: "Return a new attribute whose local name is localName and node
    // document is this."
    const attr = try interfaces.Attr.init(internal.allocator, instance.ctx);
    errdefer interfaces.Attr.deinit(attr);
    try node_document.set(attr, instance);
    try attr_nodes.name(attr, null, null, local_name);
    return attr;
}

/// Operation: clear
/// Legacy method - does nothing.
pub fn call_clear(instance: *runtime.Instance) anyerror!void {
    _ = instance;
    // No-op - legacy method
}

/// Operation: queryCommandIndeterm
/// Returns whether an editing command is in an indeterminate state (mixed).
/// Spec: https://html.spec.whatwg.org/multipage/interaction.html#dom-document-querycommandindeterm
pub fn call_queryCommandIndeterm(instance: *runtime.Instance, commandId: runtime.DOMString) anyerror!bool {
    try requireHtmlOrXhtmlForEditing(instance);
    const internal = getInternal(instance) orelse return false;
    const command_name = commandId.asSlice();

    // The Editing spec's commands in the html module: null is "has no
    // indeterminacy" (step 1: false).
    if (@import("html").execcommand.Command.fromName(command_name)) |command| {
        return @import("html").execcommand.queryIndeterm(instance, command) orelse false;
    }

    return editing.queryCommandIndeterm(
        internal.allocator,
        @ptrCast(instance),
        command_name,
    ) catch false;
}

/// Operation: getElementsByTagNameNS
pub fn call_getElementsByTagNameNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, localName: runtime.DOMString) anyerror!*runtime.Instance {
    // DOM: "return the list of elements with namespace namespace and local
    // name localName for this" - a LIVE collection, the same one for the
    // same arguments while it lives (dom.live_collections.collectionFor).
    _ = getInternal(instance) orelse return error.InvalidStateError;
    return live_collections.collectionFor(instance, .{ .namespace_local_name = .{ .namespace = if (namespace) |ns| ns.asSlice() else null, .local_name = localName.asSlice() } });
}

/// Operation: elementsFromPoint (CSSOM View 5): "1. Let sequence be a new
/// empty sequence. 2. If either argument is negative, ... or there is no
/// viewport associated with the document, return sequence. 3. For each box
/// in the viewport, in paint order, starting with the topmost box, that
/// would be a target for hit testing at coordinates x,y even if nothing
/// would be overlapping it, when applying the transforms ..., append the
/// associated element to sequence. 4. If the document has a root element,
/// and the last item in sequence is not the root element, append the root
/// element to sequence. 5. Return sequence." Steps 2-4 are the renderer's
/// (html.layout_reads.hitTest), each element retargeted against this
/// document and kept once. Empty with no renderer.
/// Spec: https://drafts.csswg.org/cssom-view/#dom-document-elementsfrompoint
pub fn call_elementsFromPoint(instance: *runtime.Instance, x: f64, y: f64) anyerror!runtime.JSValue {
    const allocator = instance.ctx.allocator;
    const hits = try @import("html").layout_reads.hitTest(instance, x, y, allocator);
    defer allocator.free(hits);
    var count: usize = 0;
    for (hits) |hit| {
        const element = @import("dom").retarget.retargetAgainst(hit, instance) orelse continue;
        if (std.mem.indexOfScalar(*runtime.Instance, hits[0..count], element) != null) continue;
        hits[count] = element;
        count += 1;
    }
    // OWNED, handed to the binding.
    const sequence = try engine.createSequenceOfPlatformObjects(engine.currentRealm() orelse instance.ctx, hits[0..count]);
    return sequence.take();
}

/// Operation: createProcessingInstruction
/// DOM §4.6 - Creates a ProcessingInstruction node
/// Spec: https://dom.spec.whatwg.org/#dom-document-createprocessinginstruction
pub fn call_createProcessingInstruction(instance: *runtime.Instance, target: runtime.DOMString, data: runtime.DOMString) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Create/initialize a processing instruction, steps 1-2: validate XML
    // Name and forbid ?> in data (the constructor shares these conditions).
    if (!@import("dom").pi_attributes.isXmlName(target.asSlice()) or std.mem.indexOf(u8, data.asSlice(), "?>") != null)
        return error.InvalidCharacterError;
    const pi = try interfaces.ProcessingInstruction.initWith(internal.allocator, instance.ctx, .{
        .target = target.asSlice(),
        .data = data.asSlice(),
    });
    errdefer interfaces.ProcessingInstruction.deinit(pi);
    try @import("dom").node_document.set(pi, instance);

    return pi;
}

/// DOM `createEvent(interface)` (legacy).
/// Spec: https://dom.spec.whatwg.org/#dom-document-createevent
pub fn call_createEvent(instance: *runtime.Instance, interface: runtime.DOMString) anyerror!*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;

    // Steps 1-2: "Let constructor be null. If interface is an ASCII
    // case-insensitive match for any of the strings in the first column in
    // the following table, then set constructor to the interface in the
    // second column on the same row as the matching string."
    // Step 3: "If constructor is null, then throw a NotSupportedError."
    const constructor = legacyEventInterface(interface.asSlice()) orelse return error.NotSupportedError;

    // Step 4: "If the interface indicated by constructor is not exposed on the
    // relevant global object of this, then throw a NotSupportedError." Every
    // interface in the table is exposed on Window here - TouchEvent too, since
    // this engine exposes the legacy touch event APIs (`ontouchstart` is in
    // document) - and a document's relevant global is a Window.

    // Step 5: "Let event be the result of creating an event given
    // constructor": its constructor with the dictionary undefined converts
    // to - where it has one - and otherwise a new object of the interface.
    // Steps 6-8 fall out of that: type is "", timeStamp is the current high
    // resolution time, isTrusted is false.
    const event = try createLegacyEvent(instance.ctx, constructor);

    // Step 9: "Unset event's initialized flag." Creating it SETS it, so
    // without this the event is indistinguishable from `new Event("")` and
    // dispatchEvent never throws - which is exactly what "If the event's
    // initialized flag is not set, an InvalidStateError must be thrown"
    // checks. initEvent() sets it again.
    if (@import("dom").event_dispatch.of(event)) |state| state.initialized_flag = false;

    // Step 10.
    return event;
}

/// The interfaces createEvent() can create.
const LegacyEventInterface = enum {
    BeforeUnloadEvent,
    CompositionEvent,
    CustomEvent,
    DeviceMotionEvent,
    DeviceOrientationEvent,
    DragEvent,
    Event,
    FocusEvent,
    HashChangeEvent,
    KeyboardEvent,
    MessageEvent,
    MouseEvent,
    StorageEvent,
    TextEvent,
    TouchEvent,
    UIEvent,
};

/// createEvent() step 2's table: each string, and the interface it names.
const legacy_event_table = [_]struct { []const u8, LegacyEventInterface }{
    .{ "beforeunloadevent", .BeforeUnloadEvent },
    .{ "compositionevent", .CompositionEvent },
    .{ "customevent", .CustomEvent },
    .{ "devicemotionevent", .DeviceMotionEvent },
    .{ "deviceorientationevent", .DeviceOrientationEvent },
    .{ "dragevent", .DragEvent },
    .{ "event", .Event },
    .{ "events", .Event },
    .{ "focusevent", .FocusEvent },
    .{ "hashchangeevent", .HashChangeEvent },
    .{ "htmlevents", .Event },
    .{ "keyboardevent", .KeyboardEvent },
    .{ "messageevent", .MessageEvent },
    .{ "mouseevent", .MouseEvent },
    .{ "mouseevents", .MouseEvent },
    .{ "storageevent", .StorageEvent },
    .{ "svgevents", .Event },
    .{ "textevent", .TextEvent },
    .{ "touchevent", .TouchEvent },
    .{ "uievent", .UIEvent },
    .{ "uievents", .UIEvent },
};

/// The interface `name` names in createEvent()'s table - an ASCII
/// case-insensitive match - or null.
fn legacyEventInterface(name: []const u8) ?LegacyEventInterface {
    for (legacy_event_table) |row| {
        if (std.ascii.eqlIgnoreCase(name, row[0])) return row[1];
    }
    return null;
}

/// DOM "create an event" given `interface`, in `realm`, less its step 4
/// (isTrusted stays false, as createEvent() wants it).
fn createLegacyEvent(realm: runtime.Context, interface: LegacyEventInterface) anyerror!*runtime.Instance {
    switch (interface) {
        inline else => |tag| {
            const Interface = @field(interfaces, @tagName(tag));
            if (comptime @hasDecl(Interface, "call_constructor")) {
                // Step 2: the dictionary the JavaScript value undefined
                // converts to - the constructor's, not passed.
                const Dictionary = @typeInfo(@TypeOf(Interface.call_constructor)).@"fn".param_types[2].?;
                return Interface.call_constructor(realm, runtime.DOMString.initEmpty(), Dictionary.notPassed());
            } else {
                // No constructor (BeforeUnloadEvent, TextEvent): a new object
                // of the interface, with the Event defaults.
                return Interface.init(realm.allocator, realm);
            }
        },
    }
}

/// Operation: getElementsByClassName
///
/// Spec: https://dom.spec.whatwg.org/#dom-document-getelementsbyclassname
/// "The getElementsByClassName(classNames) method steps are to return the
///  list of elements with class names classNames for this."
///
/// Spec: https://dom.spec.whatwg.org/#concept-getelementsbyclassname
/// "1. Let classes be the result of running the ordered set parser on
///  classNames. 2. If classes is the empty set, return an empty
///  HTMLCollection. 3. Return an HTMLCollection rooted at root, whose filter
///  matches descendant elements that have all their classes in classes."
///
/// Step 3's collection is LIVE, which HTMLCollection keeps
/// (dom.live_collections): a snapshot missed every class that changed after
/// the call (dom/nodes/getElementsByClassName-03, -05).
pub fn call_getElementsByClassName(instance: *runtime.Instance, classNames: runtime.DOMString) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const class_names = classNames.asSlice();

    // Steps 1-2: the ordered set parser's tokens are the pieces between ASCII
    // whitespace; none means the empty set, and the empty collection.
    var tokens = std.mem.tokenizeAny(u8, class_names, "\t\n\x0C\r ");
    if (tokens.next() == null) return interfaces.HTMLCollection.init(internal.allocator, instance.ctx);

    // Step 3, the same collection for the same argument while it lives
    // (dom.live_collections.collectionFor: "the same HTMLCollection object
    // may be returned as returned by an earlier call").
    return live_collections.collectionFor(instance, .{ .class_names = class_names });
}

/// Operation: getElementsByTagName
/// Spec: https://dom.spec.whatwg.org/#dom-document-getelementsbytagname
///
/// "The getElementsByTagName(qualifiedName) method steps are to return the
/// list of elements with qualified name qualifiedName for this" - a LIVE
/// collection (dom.live_collections), which holds this document (refcount
/// design 5h). It was a snapshot that compared local names ignoring case for
/// every element of an HTML document.
pub fn call_getElementsByTagName(instance: *runtime.Instance, qualifiedName: runtime.DOMString) anyerror!*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    // The same collection for the same argument while it lives and this
    // document's type is unchanged (dom.live_collections.collectionFor).
    return live_collections.collectionFor(instance, .{ .qualified_name = qualifiedName.asSlice() });
}

/// Operation: hasStorageAccess
pub fn call_hasStorageAccess(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

/// createElement's and createElementNS's `optional (DOMString or
/// ElementCreationOptions) options = {}` as "flatten element creation
/// options" reads it: the dictionary's members, borrowed; the legacy string
/// member, and an absent argument, name nothing.
fn elementCreationOptions(options: webidl.Opt(typedefs.DOMStringOrElementCreationOptions)) @import("html").custom_element_creation.CreationOptions {
    if (!options.was_passed) return .{};
    return switch (options.value) {
        .domstring => .{},
        .element_creation_options => |dictionary| .{
            .registry = dictionary.customElementRegistry,
            .is_value = if (dictionary.is) |is_value| is_value.asSlice() else null,
        },
    };
}

/// Operation: importNode
/// DOM §4.6 - Returns a copy of node imported into this document.
/// Spec: https://dom.spec.whatwg.org/#dom-document-importnode
///
/// Steps:
/// 1. If node is a document or shadow root, throw "NotSupportedError"
/// 2. Return clone a node with document=this, subtree=deep
pub fn call_importNode(instance: *runtime.Instance, node: *runtime.Instance, options: webidl.Opt(typedefs.BooleanOrImportNodeOptions)) anyerror!*runtime.Instance {
    // A realm whose engine went during the binding's argument conversion
    // takes no further step. Unreachable today and untested: see
    // call_createElement's guard.
    if (instance.ctx.engineGone()) return error.InvalidStateError;
    // Step 1: neither documents nor shadow roots can be imported.
    if (try interfaces.Node.get_nodeType(node) == interfaces.Node.get_DOCUMENT_NODE() or
        node.stateAs(interfaces.ShadowRoot.State) != null) return error.NotSupportedError;

    // Steps 2–5.1: `optional (boolean or ImportNodeOptions) options = false`,
    // converted by the binding (WebIDL 3.2.25: null and any Object are the
    // dictionary - customElementRegistry, then selfOnly, each read once, a
    // registry that is no CustomElementRegistry a TypeError; anything else
    // ToBoolean). Omitted options default to false.
    var fallback_registry: ?*runtime.Instance = null;
    const subtree = if (!options.was_passed) false else switch (options.value) {
        .boolean => |deep| deep,
        .import_node_options => |dictionary| blk: {
            fallback_registry = dictionary.customElementRegistry;
            break :blk !(dictionary.selfOnly orelse false);
        },
    };
    if (fallback_registry) |registry| {
        if (!@import("dom").custom_elements.isScoped(registry) and registry != try interfaces.Document.get_customElementRegistry(instance)) return error.NotSupportedError;
    }
    // Steps 6–7: the fallback applies only to null source associations.
    if (fallback_registry == null) fallback_registry = try interfaces.Document.get_customElementRegistry(instance);
    return dom_creation.cloneWithRegistry(node, instance, subtree, null, fallback_registry);
}

/// Operation: createCDATASection
/// DOM §4.6 - Creates a CDATASection node
/// Spec: https://dom.spec.whatwg.org/#dom-document-createcdatasection
/// Note: Only valid for XML documents
pub fn call_createCDATASection(instance: *runtime.Instance, data: runtime.DOMString) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Per spec: If this is an HTML document, throw NotSupportedError
    if (internal.doc_type == .html) {
        return error.NotSupportedError;
    }

    // DOM createCDATASection step 2 follows the HTML-document check.
    if (std.mem.indexOf(u8, data.asSlice(), "]]>") != null) return error.InvalidCharacterError;

    // Step 3: create the node with this as its node document.
    const cdata = try interfaces.CDATASection.init(internal.allocator, instance.ctx);
    errdefer interfaces.CDATASection.deinit(cdata);

    // DOM 4.5: the new CDATASection node's data is `data`.
    try interfaces.CharacterData.set_data(cdata, data);

    // Set owner document
    try @import("dom").node_document.set(cdata, instance);

    return cdata;
}

/// Operation: queryCommandEnabled
/// Returns whether an editing command is currently enabled.
/// Spec: https://html.spec.whatwg.org/multipage/interaction.html#dom-document-querycommandenabled
pub fn call_queryCommandEnabled(instance: *runtime.Instance, commandId: runtime.DOMString) anyerror!bool {
    try requireHtmlOrXhtmlForEditing(instance);
    const internal = getInternal(instance) orelse return false;
    const command_name = commandId.asSlice();

    // delete and forwardDelete: the Editing spec's "enabled" (the active
    // range lies in one editing host).
    if (@import("html").execcommand.Command.fromName(command_name)) |command| {
        return @import("html").execcommand.isEnabled(instance, command);
    }

    return editing.queryCommandEnabled(
        internal.allocator,
        @ptrCast(instance),
        command_name,
    ) catch false;
}

/// Operation: createRange
/// DOM §5 - Creates a new live Range
/// Spec: https://dom.spec.whatwg.org/#dom-document-createrange
///
/// Steps:
/// 1. Let range be a new live range
/// 2. Set range's start and end to (this, 0)
/// 3. Return range
pub fn call_createRange(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: Create a new Range
    // Use interface instead of impl (per Golden Rule #13)
    const range = try interfaces.Range.init(internal.allocator, instance.ctx);
    errdefer interfaces.Range.deinit(range);

    // Step 2: Set range's start and end to (this, 0), as a live range of this
    // document - the Range's own step, reached through dom.range_boundaries.
    try range_boundaries.collapseLive(range, instance, 0);

    // Step 3: Return range
    return range;
}

/// Operation: createAttributeNS
/// DOM §4.6 - Creates an Attr node in the given namespace
/// Spec: https://dom.spec.whatwg.org/#dom-document-createattributens
///
/// Steps:
/// 1. Let namespace, prefix, and localName be the result of passing namespace and qualifiedName
/// 2. Return a new Attr with namespace, prefix, localName, and empty value
pub fn call_createAttributeNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, qualifiedName: runtime.DOMString) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: "Let (namespace, prefix, localName) be the result of
    // validating and extracting namespace and qualifiedName given
    // "attribute"."
    const extracted = try names.validateAndExtract(
        if (namespace) |ns| ns.asSlice() else null,
        qualifiedName.asSlice(),
        .attribute,
    );

    // Step 2: "Return a new attribute whose namespace is namespace, namespace
    // prefix is prefix, local name is localName, and node document is this."
    const attr = try interfaces.Attr.init(internal.allocator, instance.ctx);
    errdefer interfaces.Attr.deinit(attr);
    try node_document.set(attr, instance);
    try attr_nodes.name(attr, extracted.namespace, extracted.prefix, extracted.local_name);
    return attr;
}

/// Operation: hasFocus
/// HTML §6.6.6 - Whether this document is in the focused document chain.
/// Spec: https://html.spec.whatwg.org/multipage/interaction.html#dom-document-hasfocus
pub fn call_hasFocus(instance: *runtime.Instance) anyerror!bool {
    // Has-focus steps 1-2 start from the node navigable's active document.
    // A windowless, destroyed or inactive document cannot be on that chain.
    if (!isFullyActive(instance)) return false;
    // The method's step is to run the existing has-focus steps. Their
    // system-focus policy and descent through child navigables are shared
    // with the focusing implementation.
    return @import("html").focus.hasFocus(instance);
}

/// Operation: exitFullscreen (Fullscreen 3): "return the result of running
/// exit fullscreen on this" (html.fullscreen).
pub fn call_exitFullscreen(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return @import("html").fullscreen.exitFullscreen(instance);
}

/// Operation: adoptNode
/// DOM §4.6 - Moves node from another document to this document.
/// Spec: https://dom.spec.whatwg.org/#dom-document-adoptnode
///
/// Steps:
/// 1. If node is a document, throw "NotSupportedError"
/// 2. If node is a shadow root, throw "HierarchyRequestError"
/// 3. Adopt node into this document (including hosted template fragments).
/// 4. Return node
pub fn call_adoptNode(instance: *runtime.Instance, node: *runtime.Instance) anyerror!*runtime.Instance {
    // Step 1: Document nodes cannot be adopted
    if (try interfaces.Node.get_nodeType(node) == interfaces.Node.get_DOCUMENT_NODE()) {
        return error.NotSupportedError;
    }

    // Step 2: Shadow roots cannot be adopted
    if (node.stateAs(interfaces.ShadowRoot.State) != null) return error.HierarchyRequestError;

    // Step 3: the shared adoption algorithm removes the old parent, updates
    // shadow-including descendants and live ranges, and enqueues reactions.
    const dom = @import("dom");
    const node_base = dom.instance_bridge.getNodeBase(node) orelse return error.InvalidStateError;
    const document_base = dom.instance_bridge.getNodeBase(instance) orelse return error.InvalidStateError;
    const document = document_base.getNodeDocument() orelse return error.InvalidStateError;
    try dom.mutation.adopt(node_base, document);

    // Step 4: Return node
    return node;
}

/// Operation: createTextNode
/// DOM §4.6 - Creates a Text node with the given data
/// Spec: https://dom.spec.whatwg.org/#dom-document-createtextnode
pub fn call_createTextNode(instance: *runtime.Instance, data: runtime.DOMString) anyerror!*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;

    // Create-text-node steps: copy data without the script constructor's
    // current-global requirement, then assign this node document.
    const text = try interfaces.Text.initWith(instance.ctx.allocator, instance.ctx, .{ .data = data.asSlice() });
    errdefer interfaces.Text.deinit(text);

    // Set owner document
    try @import("dom").node_document.set(text, instance);

    return text;
}

/// Operation: createTreeWalker
/// DOM §6.3 - Creates a TreeWalker object
/// Spec: https://dom.spec.whatwg.org/#dom-document-createtreewalker
///
/// Steps:
/// 1. Create a TreeWalker object
/// 2. Set walker's root to root
/// 3. Set walker's currentNode to root
/// 4. Set walker's whatToShow to whatToShow
/// 5. Set walker's filter to filter
/// 6. Return walker
pub fn call_createTreeWalker(instance: *runtime.Instance, root: *runtime.Instance, whatToShow: webidl.Opt(u32), filter: webidl.Opt(?runtime.BorrowedCallbackInterface)) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // The filter argument, BORROWED for the call: the walker keeps its own.
    const filter_value: ?runtime.BorrowedCallbackInterface = if (filter.was_passed) filter.value else null;

    // Step 1: Create TreeWalker
    // Use interface instead of impl (per Golden Rule #13)
    const walker = try interfaces.TreeWalker.init(internal.allocator, instance.ctx);
    errdefer interfaces.TreeWalker.deinit(walker);

    // Steps 2-5: the walker's own state, set through dom.traversal.
    const what_to_show: u32 = if (whatToShow.was_passed) whatToShow.value else 0xFFFFFFFF;
    try traversal.setUpTreeWalker(walker, root, what_to_show, filter_value);

    // Step 6: Return walker
    return walker;
}

/// Operation: getElementsByName
/// HTML §3.1.3 - Returns a NodeList of elements with matching name attribute
/// Spec: https://html.spec.whatwg.org/multipage/dom.html#dom-document-getelementsbyname
///
/// HTML's live NodeList contains HTML elements with an identical name.
/// A fresh list owns the query string; root retention is a refcount follow-up.
/// The same list for the same argument while it lives (node_lists
/// elementsByNameFor: "the user agent may return the same as the object
/// returned by the earlier call").
pub fn call_getElementsByName(instance: *runtime.Instance, elementName: runtime.DOMString) anyerror!*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;
    return @import("dom").node_lists.elementsByNameFor(instance, elementName.asSlice());
}

/// Operation: writeln
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#dom-document-writeln
/// "The document.writeln(...text) method steps are to run the document write
/// steps with this, text, true, and "Document writeln"."
pub fn call_writeln(instance: *runtime.Instance, text: []const typedefs.TrustedHTMLOrDOMString) anyerror!void {
    return documentWriteSteps(instance, text, true, "Document writeln");
}

/// Operation: queryCommandValue
/// Returns the current value for a valued command (e.g., fontName, fontSize).
/// Spec: https://html.spec.whatwg.org/multipage/interaction.html#dom-document-querycommandvalue
pub fn call_queryCommandValue(instance: *runtime.Instance, commandId: runtime.DOMString) anyerror!runtime.DOMString {
    try requireHtmlOrXhtmlForEditing(instance);
    const internal = getInternal(instance) orelse return runtime.DOMString.initEmpty();
    const command_name = commandId.asSlice();

    // The Editing spec's commands in the html module: null is "has no
    // value" (step 1: the empty string).
    if (@import("html").execcommand.Command.fromName(command_name)) |command| {
        const value = (@import("html").execcommand.queryValue(instance, command, instance.ctx.allocator) catch null) orelse return runtime.DOMString.initEmpty();
        if (value.len == 0) {
            instance.ctx.allocator.free(value);
            return runtime.DOMString.initEmpty();
        }
        return runtime.DOMString.initOwned(value);
    }

    const result = editing.queryCommandValue(
        internal.allocator,
        @ptrCast(instance),
        command_name,
    ) catch {
        return runtime.DOMString.initEmpty();
    };

    if (result) |value| {
        return runtime.DOMString.initInterned(value);
    }
    return runtime.DOMString.initEmpty();
}

/// Operation: caretPositionFromPoint
/// Returns the caret position at the specified coordinates, or null.
/// Without a layout engine, this always returns null.
pub fn call_caretPositionFromPoint(instance: *runtime.Instance, x: f64, y: f64, options: webidl.Opt(dictionaries.CaretPositionFromPointOptions)) anyerror!?*runtime.Instance {
    _ = instance;
    _ = x;
    _ = y;
    _ = options;
    // Without a layout engine, we cannot determine caret positions
    return null;
}

/// CSS View Transitions 1 §6.1.1 (Level 2's argument:
/// `(ViewTransitionUpdateCallback or StartViewTransitionOptions)`, default
/// `{}`): the steps are dom.view_transitions.start's; step 1, the new
/// ViewTransition "in this's relevant Realm", is made here.
pub fn call_startViewTransition(instance: *runtime.Instance, callbackOptions: webidl.Opt(typedefs.ViewTransitionUpdateCallbackOrStartViewTransitionOptions)) anyerror!*runtime.Instance {
    const view_transitions = @import("dom").view_transitions;
    const realm = instance.ctx;
    var options: view_transitions.Start = .{};
    errdefer for (options.types) |name| realm.allocator.free(name);
    errdefer if (options.types.len != 0) realm.allocator.free(options.types);
    // `optional (ViewTransitionUpdateCallback or StartViewTransitionOptions)
    // callbackOptions = {}`, converted by the binding (WebIDL 3.2.25: a
    // callable is the callback; undefined, null and any other Object the
    // dictionary - types, then update; anything else a TypeError). The
    // callback is BORROWED for the call (`start` takes its own hold); the
    // types are copied.
    if (callbackOptions.was_passed) switch (callbackOptions.value) {
        .view_transition_update_callback => |callback| options.update = callback.function,
        .start_view_transition_options => |dictionary| {
            if (dictionary.types) |names_given| {
                const copies = try realm.allocator.alloc([]u8, names_given.len);
                var made: usize = 0;
                errdefer {
                    for (copies[0..made]) |copy| realm.allocator.free(copy);
                    realm.allocator.free(copies);
                }
                for (names_given) |name| {
                    copies[made] = try realm.allocator.dupe(u8, name.asSlice());
                    made += 1;
                }
                options.types = copies;
            }
            if (dictionary.update) |callback| options.update = callback.function;
        },
    };
    // 1. "Let transition be a new ViewTransition object in this's relevant
    // Realm."
    const transition = try interfaces.ViewTransition.init(realm.allocator, realm);
    const generation = runtime.SlabAllocator.generationOf(transition);
    errdefer transition.releaseIfUnwrapped(generation);
    // 3. "Let document be this's relevant global object's associated
    // Document" - this document, whose window's realm made it.
    // The transition takes the types (start owns them from here, failing or
    // not).
    const taken: view_transitions.Start = .{ .update = options.update, .types = options.types };
    options.types = &.{};
    try view_transitions.start(instance, transition, taken);
    return transition;
}

/// Operation: createComment
/// DOM §4.6 - Creates a Comment node with the given data
/// Spec: https://dom.spec.whatwg.org/#dom-document-createcomment
pub fn call_createComment(instance: *runtime.Instance, data: runtime.DOMString) anyerror!*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidStateError;

    // Create-comment-node steps: data and node document come from this call.
    const comment = try interfaces.Comment.initWith(instance.ctx.allocator, instance.ctx, .{ .data = data.asSlice() });
    errdefer interfaces.Comment.deinit(comment);

    // Set owner document
    try @import("dom").node_document.set(comment, instance);

    return comment;
}

/// Operation: createDocumentFragment
/// DOM §4.6 - Creates a DocumentFragment node
/// Spec: https://dom.spec.whatwg.org/#dom-document-createdocumentfragment
pub fn call_createDocumentFragment(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Create DocumentFragment node via impl
    // Use interface instead of impl (per Golden Rule #13)
    const fragment = try interfaces.DocumentFragment.init(internal.allocator, instance.ctx);
    errdefer interfaces.DocumentFragment.deinit(fragment);

    // Set owner document
    try node_document.set(fragment, instance);

    return fragment;
}

/// Operation: getSelection
/// Returns the Selection object for the document.
/// Spec: https://w3c.github.io/selection-api/#dom-document-getselection
///
/// The Selection object is lazily created and cached per document ([SameObject]).
/// Returns the Selection associated with this document.
pub fn call_getSelection(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = getInternal(instance) orelse return null;

    // Selection API: a document without a browsing context has no selection.
    if (internal.destroyed or internal.default_view == null) return null;

    // The document's one selection, made on first use.
    const selection = internal.selection_kept.get() orelse blk: {
        const made = interfaces.Selection.init(internal.allocator, instance.ctx) catch |err| {
            if (@import("builtin").mode == .debug) {
                log.err("Failed to create Selection: {any}", .{err});
            }
            return null;
        };
        internal.selection_kept.made(made);
        break :blk made;
    };
    // It is this document's for the document's whole life, whatever script
    // keeps of it (`KeptChild`).
    try internal.selection_kept.handOut(instance, selection, .{ .name = "selection" });
    @import("dom").selection.bindDocument(selection, instance);
    return selection;
}

/// Operation: close
/// HTML §8.4.4 - Closes the document output stream
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#dom-document-close
///
/// Algorithm:
/// 1. If throw-on-dynamic-markup-insertion counter > 0, throw InvalidStateError
/// 2. If no script-created parser, return
/// 3. Return if there is no script-created parser
/// 4-6. Insert explicit EOF and resume the existing tokenizer
pub fn call_close(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // Step 1: "If this is an XML document, then throw an "InvalidStateError"
    // DOMException."
    if (internal.doc_type == .xml) return error.InvalidStateError;

    // Step 2: If throw-on-dynamic-markup-insertion counter > 0, throw InvalidStateError
    if (internal.throw_on_dynamic_markup_insertion_counter > 0) {
        return error.InvalidStateError;
    }

    // Step 3: "If there is no script-created parser associated with this,
    // then return."
    if (!internal.is_script_created_parser) {
        return;
    }

    const parser = internal.active_parser orelse return;
    const parser_call = try parser.protect();
    defer parser_call.deinit();
    try parser.close();
}

fn discardDocumentParser(internal: *InternalState) void {
    const parser = internal.active_parser orelse return;
    internal.active_parser = null;
    if (internal.input_stream_manager == &parser.input_stream) internal.input_stream_manager = null;
    internal.is_script_created_parser = false;
    internal.insertion_point = null;
    parser.detach();
    parser.release();
}

fn lifecycleAssociateParser(document: *runtime.Instance, opaque_parser: *anyopaque) bool {
    const internal = getInternal(document) orelse return false;
    const parser: *@import("html").scripted_parser.DocumentParser = @ptrCast(@alignCast(opaque_parser));
    internal.script_delivery_continuation_suppressed = true;
    @import("html").script_execution.discardParserScripts(document);
    discardDocumentParser(internal);
    internal.parser_epoch +%= 1;
    parser.document_epoch = internal.parser_epoch;
    internal.script_delivery_continuation_suppressed = false;
    parser.retain();
    internal.active_parser = parser;
    internal.input_stream_manager = &parser.input_stream;
    internal.insertion_point = null;
    internal.is_script_created_parser = false;
    internal.active_parser_was_aborted = false;
    internal.parsing_end_waiting_on_scripts = false;
    internal.load_waiting_on_delay = false;
    internal.scripting_enabled = parser.script_context.scripting_enabled;
    updateReadiness(document, ._loading_);
    return true;
}

fn lifecycleDiscardParser(document: *runtime.Instance, expected: ?*anyopaque) void {
    const internal = getInternal(document) orelse return;
    if (expected) |parser| if (internal.active_parser != @as(*@import("html").scripted_parser.DocumentParser, @ptrCast(@alignCast(parser)))) return;
    internal.script_delivery_continuation_suppressed = true;
    @import("html").script_execution.discardParserScripts(document);
    discardDocumentParser(internal);
}

fn lifecycleParserFinished(document: *runtime.Instance, parser: *anyopaque) void {
    activeParserFinished(document, @ptrCast(@alignCast(parser)));
}

fn activeParserFinished(instance: *runtime.Instance, parser: *@import("html").scripted_parser.DocumentParser) void {
    const internal = getInternal(instance) orelse return;
    if (internal.active_parser != parser) return;
    // End the parser association before the readiness events can run script.
    discardDocumentParser(internal);
    theEnd(instance);
}

// =============================================================================
// "The end" (HTML §13.2.7) for any document parser
// =============================================================================

/// "Update the current document readiness": if `readiness` is new, set it
/// and fire readystatechange at the document.
fn updateReadiness(instance: *runtime.Instance, readiness: enums.DocumentReadyState) void {
    const internal = getInternal(instance) orelse return;
    // Steps 1-2.
    if (internal.ready_state == readiness) return;
    internal.ready_state = readiness;
    // Font Loading 3 §3.1: schedule an existing set's environment check.
    // Readiness changes never create a font set or run its author reactions.
    if (internal.fonts_kept.get()) |fonts| if (@import("dom").style.hooks.fontSetOf(fonts)) |set| set.environmentChanged();
    // Step 3: the load timing info's DOM complete or DOM interactive time,
    // the first time each comes - for the document its window shows (the
    // timeline keeps that document's load timing info; another document of
    // the realm - a DOMParser's - has none to record into).
    if (isShownByItsWindow(instance) and (get_defaultView(instance) catch null) != null) switch (readiness) {
        ._complete_ => @import("dom").performance_timeline.recordLoadTiming(instance.ctx, .dom_complete),
        ._interactive_ => @import("dom").performance_timeline.recordLoadTiming(instance.ctx, .dom_interactive),
        else => {},
    };
    // Step 4.
    fireEvent(instance, instance, "readystatechange", false);
}

/// "The end" from step 3, once the active parser reaches EOF: step 5
/// runs the scripts that will execute when the document has finished
/// parsing - a defer script document.write() put in the stream - as the
/// navigation and written parsers both use these guarded lifecycle steps.
fn theEnd(instance: *runtime.Instance) void {
    const realm = instance.ctx;
    const had_engine = realm.hasEngine();
    const generation = runtime.SlabAllocator.generationOf(instance);
    const epoch = (getInternal(instance) orelse return).parser_epoch;
    lifecycleParsingStopped(instance);
    // HTML "the end" belongs to the parser that stopped. WebKit's
    // HTMLDocumentParser::prepareToStopParsing checks isDetached after the
    // interactive event; document.open may have installed another parser.
    if ((had_engine and !realm.hasEngine()) or runtime.SlabAllocator.generationOf(instance) != generation) return;
    const internal = getInternal(instance) orelse return;
    if (internal.parser_epoch != epoch) return;
    const scripting = (get_defaultView(instance) catch null) != null;
    if (scripting) {
        @import("html").script_execution.executeScriptsWhenParsingFinished(internal.allocator, instance);
    }
    if ((had_engine and !realm.hasEngine()) or runtime.SlabAllocator.generationOf(instance) != generation) return;
    if ((getInternal(instance) orelse return).parser_epoch != epoch) return;
    lifecycleFinishLoading(instance);
}

/// dom.document_lifecycle: "the end" step 3, "Update the current document
/// readiness to "interactive"."
fn lifecycleParsingStopped(document: *runtime.Instance) void {
    // A parser that runs outside script - the top-level one, loading a page -
    // is in no realm, and readystatechange's listeners run in the document's.
    engine.runInRealm(document.ctx, becomeInteractive, document) catch |err| {
        log.debug("readystatechange (interactive) not fired: {}", .{err});
    };
}

/// HTML XML parsing uses the same end steps (§14.2, §13.2.7). Until the
/// navigation XML parser exists, its received empty document still needs
/// readiness, queued lifecycle events, and ready-for-post-load state.
fn lifecycleFinishWithoutParser(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    if (internal.active_parser != null or internal.ready_state != ._loading_) return;
    theEnd(document);
}

fn becomeInteractive(data: ?*anyopaque) void {
    const document: *runtime.Instance = @ptrCast(@alignCast(data.?));
    const generation = runtime.SlabAllocator.generationOf(document);
    updateReadiness(document, ._interactive_);
    // "The end" step 4 and "abort a parser" step 4 pop every node off the
    // stack of open elements after step 3's readiness change, and each pop
    // processes the expect links (HTML 13.2.4.3), which a readiness other
    // than "loading" unblocks. Deviation, stated: Crane's tree builder pops
    // them all as it stops at the end of the input, BEFORE this readiness
    // change (TreeBuilder.popAllOpenElements), so the links are processed
    // once more here - the listeners of readystatechange may have destroyed
    // the document.
    if (runtime.SlabAllocator.generationOf(document) != generation) return;
    @import("dom").document_rendering.processInternalResourceLinks(document, null);
}

fn becomeComplete(data: ?*anyopaque) void {
    updateReadiness(@ptrCast(@alignCast(data.?)), ._complete_);
}

/// HTML "abort a document", steps 2 and 4. Fetch cancellation can run XHR
/// listeners synchronously; keep the document through those callbacks and
/// read its parser association again afterwards. Unsalvageable is a bfcache
/// property, independent of whether the document is still fully active.
fn lifecycleAbort(document: *runtime.Instance) void {
    abortDocument(document, false);
}

fn lifecycleAbortForNavigation(document: *runtime.Instance) void {
    abortDocument(document, true);
}

/// dom.document_lifecycle: a navigation that `document`'s own page started
/// (not the browser's: its UI navigation leaves the old page loading until
/// the new one commits, as Chrome's browser-initiated NavigationRequest does
/// - HTMLIFrameElement.runBeforeUnload) aborted it before its load event
/// fired (its readiness is not "complete" yet): its load ends - it never
/// fires load or pageshow, nor its container's load (completeLoading).
/// Stated deviation from HTML, whose "the end" step 9 task fires load whatever
/// aborted the document after its parser stopped - golden rule 2, the
/// majority: Firefox and Safari pass replace-before-load/a-user-click.html and
/// location-assign-user-click.html (a navigation while an image delays the
/// load event; the frame's first load event is the new document's), Chrome
/// fails both (wpt.fyi 94f58d592d); no newer spec. Gecko's mechanism:
/// nsDocumentViewer::LoadComplete(aStatus) fires load and pageshow only for a
/// successful status, and the new load's Stop() completes the old one as
/// NS_BINDING_ABORTED. With the parse of a fully received body ending in its
/// own task (as Firefox's parser flushes it), a planned form navigation
/// queued by the parse's script runs after "interactive" and before the load
/// task - replace-before-load/form-submit.html and the other two pass by this
/// rule - while an unhandledrejection queued by the same script still follows
/// "interactive" (promise-rejection-event-during-parse.html).
/// Every WPT file behind this rule is a navigation the page itself started (a
/// form submission, a click, location.assign). A browser-UI navigation keeps
/// Crane's stated Chrome model instead; WPT cannot drive one, so no file
/// decides it (an open golden-rule-2 item, lane nav2's handoff).
fn lifecycleEndLoad(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    if (internal.ready_state != ._complete_) internal.load_aborted = true;
}

/// dom.document_lifecycle: window.stop() aborted `document` (HTML "stop
/// loading" step 3) before its load event: its load ends now. Its readiness
/// becomes "complete", it fires no load, pageshow or container load
/// (completeLoading's load_aborted branch), and it is ready for post-load
/// tasks, so its container stops delaying the container's document.
///
/// Stated deviation, golden rule 2 mechanism by mechanism (no newer spec;
/// the three browsers differ, html/browsers/browsing-the-web/
/// navigating-across-documents/abort-document-load.html at wpt.fyi
/// 24ddf405a0: Chrome 157 passes, Firefox 160 and Safari 27.2 fail):
/// - readiness "complete": the spec ("abort a parser" step 5; "the end" step
///   9.1 once the cancelled fetches stop delaying) and Chrome - Blink's
///   FrameLoader::StopAllLoaders calls Document::CancelParsing, which sets
///   the ready state to complete. Safari leaves an aborted parse
///   "interactive".
/// - no load event: Chrome (CancelParsing sets load_event_progress_ to
///   kLoadEventCompleted) and Firefox (the stop ends the load as
///   NS_BINDING_ABORTED, and nsDocumentViewer::LoadComplete fires load only
///   for a successful status), against "the end" step 9.5.
/// - the container's document is not held: all three (each harness
///   finishes; Blink's DocumentLoader::StopLoading -> LoadFailed ->
///   DidFinishNavigation runs the parent's CheckCompleted), against HTML
///   4.8.5's first delay predicate - an aborted parser's document never
///   reaches "the end" step 11, ready for post-load tasks.
/// Each majority is Chrome's behaviour, so Crane does what Chrome does.
fn lifecycleStopLoad(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    // Its load already ran, or ended: nothing is left to stop.
    if (internal.ready_for_post_load_tasks) return;
    internal.load_aborted = true;
    internal.ready_for_post_load_tasks = true;
    // - and it counts as completely loaded from now on, as Chrome's stopped
    //   load does: Blink's CancelParsing sets load_event_progress_ to
    //   kLoadEventCompleted, and the checks HTML words as "not completely
    //   loaded" read Document::LoadEventFinished, so a location navigation
    //   the stopped page makes later is no longer made a replace (HTML
    //   "Location-object navigate" step 3) and its unload events fire. Chrome
    //   157 passes performance-timeline/not-restored-reasons/
    //   abort-block-bfcache.window.js this way (wpt.fyi 4786307730243584):
    //   its window.stop() page navigates away with a push, and history.back()
    //   returns to it; Firefox 160 and Safari 27.2 ship no notRestoredReasons.
    internal.completely_loaded = true;
    if (@import("dom").document_resources.of(document)) |resources| resources.pruneLoaded();
    const generation = runtime.SlabAllocator.generationOf(document);
    // readystatechange listeners run here, and may take the frame away.
    engine.runInRealm(document.ctx, becomeComplete, document) catch {};
    if (runtime.SlabAllocator.generationOf(document) != generation) return;
    // Its navigable stops delaying the container's document, which may have
    // been waiting on this one alone (the container's load event steps,
    // which would have released it, never run for a stopped load).
    @import("dom").content_navigables.loadStopped(document);
    if (runtime.SlabAllocator.generationOf(document) != generation) return;
    @import("dom").content_navigables.loadDelayMayHaveEnded(document);
}

/// Only fetch-owner policy distinguishes provisional navigation here;
/// parser cancellation and all other lifecycle steps remain shared.
fn abortDocument(document: *runtime.Instance, for_navigation: bool) void {
    // Fetch cancellation can synchronously drop delivery tasks. Normal load
    // continuation is already forbidden before any cancellation callback.
    if (getInternal(document)) |internal| internal.script_delivery_continuation_suppressed = true;
    const realm = document.ctx;
    const had_engine = realm.hasEngine();
    const pin: ?engine.Owned = if (had_engine)
        engine.retainValue(realm, .{ .instance = document }) catch return
    else
        null;
    defer if (pin) |held| held.release();
    const generation = runtime.SlabAllocator.generationOf(document);
    // "Abort a document" cancels its fetches, clearing script/resource
    // delays. An already-ready child's written stream may hold the parent's
    // last delay with no navigation in progress (iframe delay predicate 3).
    // Wake only the parent: this parser must not resume or fire load.
    defer {
        if ((!had_engine or realm.hasEngine()) and runtime.SlabAllocator.generationOf(document) == generation) {
            @import("dom").content_navigables.loadDelayMayHaveEnded(document);
        }
    }
    const document_fetches = @import("dom").document_fetches;
    const canceled = if (for_navigation) document_fetches.abortForNavigation(document) else document_fetches.abort(document);
    if (had_engine and !realm.hasEngine()) return;
    if (runtime.SlabAllocator.generationOf(document) != generation) return;
    const internal = getInternal(document) orelse return;
    // Step 2: "If this resulted in any instances of the fetch algorithm
    // being canceled ..., then make document unsalvageable given document
    // and "fetch"."
    if (canceled) makeUnsalvageable(document, .fetch);
    internal.parsing_end_waiting_on_scripts = false;
    if (internal.input_stream_manager == null and internal.active_parser == null) return;
    if (internal.active_parser) |failed| if (failed.trace_failure != null) {
        // A failed trace append already discarded input. It must still be
        // cancellable, without resuming parsing or running cleanup callbacks.
        // If the root cannot be reacquired, preserve the Document association
        // for later destruction rather than clear its sole collector edge.
        const cleanup_call = failed.protectForCleanup() catch return;
        defer cleanup_call.deinit();
        internal.active_parser_was_aborted = true;
        // Step 4.3: "Make document unsalvageable given document and
        // "parser-aborted"."
        makeUnsalvageable(document, .parser_aborted);
        @import("html").script_execution.discardParserScripts(document);
        if (had_engine and !realm.hasEngine()) return;
        if (runtime.SlabAllocator.generationOf(document) != generation) return;
        const current = getInternal(document) orelse return;
        if (current.active_parser == failed) discardDocumentParser(current);
        return;
    };
    const stream = internal.input_stream_manager;
    if (stream) |input| if (input.aborted) return;
    const parser = internal.active_parser;
    const parser_call: ?@import("html").scripted_parser.DocumentParser.ActiveCall = if (parser) |active|
        active.protect() catch return
    else
        null;
    defer if (parser_call) |held| held.deinit();
    internal.active_parser_was_aborted = true;
    // Step 4.3: "Make document unsalvageable given document and
    // "parser-aborted"."
    makeUnsalvageable(document, .parser_aborted);
    @import("html").script_execution.discardParserScripts(document);
    // "Abort a parser", steps 1-2 discard the input, step 3 announces
    // interactive, step 4 pops the open elements, then step 5 is complete.
    // Keep the original parser through readiness listeners and do not clear
    // another parser's association if a callback replaced this one.
    if (stream) |input| input.discardInput();
    engine.runInRealm(realm, becomeInteractive, document) catch {};
    if (had_engine and !realm.hasEngine()) return;
    if (runtime.SlabAllocator.generationOf(document) != generation) return;
    if (stream) |input| input.abort();
    if (had_engine and !realm.hasEngine()) return;
    if (runtime.SlabAllocator.generationOf(document) != generation) return;
    const current = getInternal(document) orelse return;
    if (current.active_parser == parser) discardDocumentParser(current);
    if (current.input_stream_manager == stream) {
        current.input_stream_manager = null;
        current.insertion_point = null;
    }
    engine.runInRealm(realm, becomeComplete, document) catch {};
}

/// dom.bfcache: HTML "make document unsalvageable" given `document` and
/// `reason`: "1. Let details be a new not restored reason details whose
/// reason is reason. 2. Append details to document's bfcache blocking
/// details. 3. Set document's salvageable state to false."
fn makeUnsalvageable(document: *runtime.Instance, reason: @import("dom").bfcache.Reason) void {
    const internal = getInternal(document) orelse return;
    internal.bfcache_blocking_details.append(reason);
    internal.salvageable = false;
}

/// dom.bfcache: `document`'s bfcache blocking details, BORROWED.
fn bfcacheBlockingDetails(document: *runtime.Instance) []const @import("dom").bfcache.Reason {
    const internal = getInternal(document) orelse return &.{};
    return internal.bfcache_blocking_details.items();
}

/// dom.bfcache: the document's own part of unload step 5's
/// intendToKeepInBfcache - "This must be false if oldDocument is not
/// salvageable" - and its current document readiness "complete": Blink keeps
/// only a page whose load has finished (back_forward_cache_impl.cc,
/// kLoading), and the WPT helpers navigate away only after load.
fn bfcacheMayKeep(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    if (internal.destroyed or !internal.salvageable) return false;
    return internal.ready_state == ._complete_;
}

/// dom.bfcache: the user agent intends to keep `document` (unload step 5).
fn bfcacheIntendToKeep(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    internal.intend_to_keep = true;
}

/// dom.bfcache: whether `document`'s last unload kept it.
fn bfcacheIsKept(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    return internal.kept_in_bfcache and !internal.destroyed;
}

/// dom.bfcache: HTML "reactivate" `document`, its navigable's active
/// document again, in its realm (the restore runs from a task).
fn bfcacheReactivate(document: *runtime.Instance) void {
    engine.runInRealm(document.ctx, reactivateSteps, document) catch |err| {
        log.debug("reactivate not run: {}", .{err});
    };
}

/// HTML "reactivate" (7.4.6.4) for a document out of the back/forward cache.
///
/// Step 1 (the form controls whose autofill field name is "off" are reset)
/// is not run, stated: Crane fills no form control in, so none holds a value
/// the user agent restored. Step 2 - the suspended timers moved by the
/// suspension's length - is the cache's, before this (dom.bfcache.reactivate:
/// each timer waits what it had left). Step 3, "update the navigation API
/// entries for reactivation", and pagereveal are phase C's.
fn reactivateSteps(data: ?*anyopaque) void {
    const document: *runtime.Instance = @ptrCast(@alignCast(data.?));
    const internal = getInternal(document) orelse return;
    internal.kept_in_bfcache = false;
    const window = (get_defaultView(document) catch null) orelse return;
    // Step 4: "If document's current document readiness is "complete", and
    // document's page showing is false":
    if (internal.ready_state != ._complete_ or internal.page_showing) return;
    // 4.1. "Set document's page showing to true."
    internal.page_showing = true;
    // 4.2. "Set document's has been revealed to false." Its next rendering
    // opportunity reveals it (pagereveal), so it asks for one.
    internal.has_been_revealed = false;
    @import("dom").update_the_rendering.requestFrame(document);
    // 4.3. "Update the visibility state of document to "visible"."
    updateVisibilityState(document, ._visible_);
    // 4.4. "Fire a page transition event named pageshow at document's
    // relevant global object with true."
    firePageTransition(document, window, "pageshow", true);
}

/// "Abort a document and its descendants", step 3.2.
fn lifecyclePropagateAbort(parent: *runtime.Instance, child: *runtime.Instance) void {
    const child_state = getInternal(child) orelse return;
    if (child_state.salvageable) return;
    const parent_state = getInternal(parent) orelse return;
    parent_state.salvageable = false;
}

/// dom.document_lifecycle: step 6's task fires DOMContentLoaded; step 9's
/// completes the load, once step 8 finds nothing delaying it.
fn lifecycleFinishLoading(document: *runtime.Instance) void {
    // A parser a navigation aborted (lifecycleAbort) stops without "the
    // end": HTML "abort a parser" step 5, "Update the current document
    // readiness to "complete"" - and no DOMContentLoaded, load, pageshow or
    // load at the container.
    if (getInternal(document)) |internal| if (internal.active_parser_was_aborted) {
        engine.runInRealm(document.ctx, becomeComplete, document) catch {};
        return;
    };
    // "The end", step 5: await each deferred script in order, including
    // its fetch and any style sheet that blocks scripts, before step 6.
    const internal = getInternal(document) orelse return;
    if (@import("html").script_execution.parsingFinishedScriptsPending(document)) {
        internal.parsing_end_waiting_on_scripts = true;
        return;
    }
    internal.parsing_end_waiting_on_scripts = false;
    // HTML "try to scroll to the fragment" queues its scroll while the parser
    // runs and gives up once it has stopped; Crane parses a document in one
    // run, so that task would always give up. Scroll once parsing is done,
    // before DOMContentLoaded, as WebKit (FrameLoader::finishedParsing ->
    // scrollToFragment) and Blink (FragmentAnchor, from
    // Document::FinishedParsing) do - :target then holds in load listeners.
    @import("dom").fragment_scroll.scrollToTheFragment(document);
    // Step 6, synchronously: DOMContentLoaded fires now, in the task in which
    // the parser stopped, and not in a task of its own.
    //
    // Stated deviation from HTML "the end" step 6, which queues it - golden
    // rule 2, no newer spec involved, so the browsers decide (the user's
    // ruling, 2026-11-12): all three fire it synchronously when the parser
    // stops. Blink Document::FinishedParsing dispatches it ("FIXME:
    // DOMContentLoaded is dispatched synchronously, but this should be
    // dispatched in a queued task, see https://crbug.com/961428"), WebKit
    // Document::finishedParsing too ("FIXME: Schedule a task to fire
    // DOMContentLoaded event instead. See webkit.org/b/82931"), and Gecko
    // Document::UnblockDOMContentLoaded through a script runner
    // (dom.document.domcontentloaded_synchronous.enabled). The FIXMEs date
    // from 2019 and 2012, with no spec change since. The trade, accepted by
    // the user: html/syntax/parsing/DOMContentLoaded-defer.html (a timer a
    // defer script queued must run before DOMContentLoaded) goes 1 -> 0 and
    // fails as it does in Chrome 157, Firefox 160 and Safari 27.2, whose
    // tentative twin DOMContentLoaded-defer-task-order.tentative.html all
    // three pass.
    const generation = runtime.SlabAllocator.generationOf(document);
    const had_engine = document.ctx.hasEngine();
    const epoch = internal.parser_epoch;
    // A microtask checkpoint before DOMContentLoaded: the microtasks the parse
    // queued - a MutationObserver's records of the last nodes the parser
    // inserted - run before its listeners, and so before the load's, as
    // HTML's order gives them (the parser's task ends with a checkpoint, and
    // DOMContentLoaded is a later task). Golden rule 2, the engines split by
    // mechanism and the majority is the spec's: WebKit's
    // Document::finishedParsing performs a checkpoint before it dispatches
    // DOMContentLoaded, and Firefox queues DOMContentLoaded; Blink checkpoints
    // only after it (FinishedParsing, crbug.com/425790), before CheckCompleted
    // fires load. Lane nav2's probe, 2026-11-14 (a MutationObserver's records
    // read in a DOMContentLoaded listener; network and srcdoc frames, x3):
    // Safari 27 and Firefox 159 see both records, Chrome 157 none; all three
    // see both at load (custom-elements/perform-microtask-checkpoint-before-
    // construction.html, which reads them in onload: all three pass). The
    // listeners' own microtasks run at their cleanup, so nothing waits
    // between DOMContentLoaded and the load: one point, not Blink's second.
    endOfParseMicrotaskCheckpoint(document);
    if ((had_engine and !document.ctx.hasEngine()) or runtime.SlabAllocator.generationOf(document) != generation) return;
    if ((getInternal(document) orelse return).parser_epoch != epoch) return;
    fireDOMContentLoaded(document);
    // Its listeners may have taken the document away, or document.open()ed
    // it: that ends this parser's "the end".
    if ((had_engine and !document.ctx.hasEngine()) or runtime.SlabAllocator.generationOf(document) != generation) return;
    if ((getInternal(document) orelse return).parser_epoch != epoch) return;
    // HTML 7.4.6.5 "restore persisted state" step 2 for a document a
    // back/forward traversal made: its controls are restored in a task now
    // that its parser has finished (Blink Document::SetParsingState ->
    // FormController::ScheduleRestore, after DOMContentLoaded's dispatch).
    @import("html").forms.form_state.scheduleRestore(document);
    // Step 7 - the scripts that execute as soon as possible, or in order as
    // soon as possible - run as their results arrive (script_execution); a
    // script-inserted script still fetching keeps them non-empty, which
    // completeLoadUnlessDelayed waits on.
    completeLoadUnlessDelayed(document);
}

/// lifecycleFinishLoading's microtask checkpoint before DOMContentLoaded:
/// none while script is running - a parse script started (document.write's)
/// ends in that script's own checkpoint.
fn endOfParseMicrotaskCheckpoint(document: *runtime.Instance) void {
    const agent = document.ctx.agent orelse return;
    if (engine.hasRunningScript(agent)) return;
    engine.performMicrotaskCheckpoint(agent) catch |err| log.debug("end-of-parse microtask checkpoint: {}", .{err});
}

/// "The end" step 6's DOMContentLoaded, fired now (lifecycleFinishLoading
/// says why it is not queued) in `document`'s realm - the top-level parser
/// runs in none.
fn fireDOMContentLoaded(document: *runtime.Instance) void {
    // A navigation that replaced the document before its parser stopped
    // leaves nothing to fire.
    if (!isShownByItsWindow(document)) return;
    engine.runInRealm(document.ctx, domContentLoadedSteps, document) catch |err| {
        log.debug("DOMContentLoaded not fired: {}", .{err});
    };
}

fn domContentLoadedSteps(data: ?*anyopaque) void {
    const document: *runtime.Instance = @ptrCast(@alignCast(data.?));
    // Step 6.1-6.3: the DOM content loaded event start time; "Fire an event
    // named DOMContentLoaded at the Document object, with its bubbles
    // attribute initialized to true"; its end time. (The timeline keeps the
    // load timing info of the document a window shows; a windowless
    // document's is not recorded.)
    const has_window = (get_defaultView(document) catch null) != null;
    if (has_window) @import("dom").performance_timeline.recordLoadTiming(document.ctx, .dom_content_loaded_event_start);
    fireEvent(document, document, "DOMContentLoaded", true);
    if (has_window) @import("dom").performance_timeline.recordLoadTiming(document.ctx, .dom_content_loaded_event_end);
    if (get_defaultView(document) catch null) |window| reportLifecycle(document, window, .dom_content_loaded);
    // Step 6.4: enable the client message queue of the
    // ServiceWorkerContainer whose client is the document's relevant
    // settings object.
    if (has_window) @import("dom").client_message_queues.domContentLoaded(document.ctx);
}

/// "The end" steps 7-9 as the parser stops, right after DOMContentLoaded:
/// with nothing delaying the load event, step 9's steps - readiness
/// "complete", load at the window, the container's load, pageshow - run now,
/// in this task (completeLoading); otherwise the load waits, and whatever
/// delays it queues step 9's task when it ends (queueLoadUnlessDelayed).
///
/// Stated deviation from HTML, whose step 9 is a queued task - golden rule
/// 2, no newer spec involved, the Chrome + Safari majority (the user's
/// ruling, 2026-11-12): Blink Document::FinishedParsing calls
/// FrameLoader::FinishedParsing, which calls Document::CheckCompleted; with
/// no blocking request and nothing delaying the load (ShouldComplete) it
/// sets the readiness to complete and fires the window's load
/// (DispatchLoadEventAndFinalize -> LocalDOMWindow::DispatchLoadEvent, then
/// `owner->DispatchLoad()`), all inside the task in which parsing ended;
/// WebKit Document::finishedParsing -> FrameLoader::finishedParsing ->
/// checkCompleted -> checkCallImplicitClose -> Document::implicitClose ->
/// LocalDOMWindow::dispatchLoadEvent -> dispatchLoadEventToParent, the same.
/// Gecko unblocks onload from a posted runnable (Document::
/// PostUnblockOnloadEvent). So a task the parse queued - a message the frame
/// posted to its parent, a zero-delay timer - runs after the frame's load and
/// its container's: service-workers/service-worker/client-url-creation-url.
/// https.html, which listens for the frame's parse-time message only after
/// with_iframe's load (wpt.fyi 24ddf405a0: Chrome 157 10/10, Safari 27.2
/// 10/10, Firefox 160 TIMEOUT).
///
/// So too an unhandledrejection a parse-time script's rejected promise
/// queues (rejected_promises' notification task): it fires after load, and
/// unhandled-promise-rejections/promise-rejection-event-during-parse.html's
/// expected [readystatechange:interactive, unhandledrejection,
/// readystatechange:complete] becomes [interactive, complete] with the event
/// after - stated, the user's ruling 2026-11-14 12:17 UTC (option b): Safari
/// 27.2's exact order. Chrome 157 logs the event first (its parse ends in a
/// later task than the script, Blink's body-finished task, and its own
/// rejection notification is a posted task too), Firefox 160 passes (its
/// load is posted); by mechanism, the load at the end of the parse is Chrome
/// + Safari's and the notification as a task Firefox + Safari's (and
/// Blink's), together Safari's behaviour.
fn completeLoadUnlessDelayed(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    const scripts_pending = internal.scripts.scripts_to_execute_asap.items.len > 0 or internal.scripts.scripts_to_execute_in_order_asap.items.len > 0;
    if (scripts_pending or lifecycleDelaysLoadEvent(document)) {
        internal.load_waiting_on_delay = true;
        traceLoadDelay(document, "the end waits at the parse's end (step 8)");
        return;
    }
    internal.load_waiting_on_delay = false;
    traceLoadDelay(document, "the end completes at the parse's end");
    // A navigation of the document's navigable is planned and has not
    // started - a form submission's task, a javascript: URL's: the load
    // stays the queued task of "the end" step 9, which that navigation's
    // task, queued first, overtakes and aborts (dom.navigables.
    // navigationPlanned states the browsers: Blink's ShouldComplete, WebKit's
    // implicitClose). Completed now, the load came before the navigation,
    // and replace-before-load/form-submit.html's iframe fired load at its
    // first document.
    if (@import("dom").navigables.navigationPlanned(document)) return queueLoadUnlessDelayed(document, .recheck);
    // Step 12, the printing steps when print() asked before the load; step
    // 13, "ready for post-load tasks", as queueLoadUnlessDelayed sets it
    // before step 9's task runs.
    printWhenLoaded(internal, document);
    internal.ready_for_post_load_tasks = true;
    if (!isShownByItsWindow(document)) return;
    engine.runInRealm(document.ctx, completeLoadingSteps, document) catch |err| {
        log.debug("the load at the end of the parse did not complete: {}", .{err});
    };
}

fn completeLoadingSteps(data: ?*anyopaque) void {
    completeLoading(@ptrCast(@alignCast(data.?)));
}

/// "The end" step 8: "Spin the event loop until there is nothing that delays
/// the load event in the Document." Then step 9: queue the task that
/// completes the load. Spinning is waiting here: a document something still
/// delays is marked, and whatever delayed it calls `loadDelayMayHaveEnded`
/// when it stops (dom.content_navigables: a frame that finished loading, or
/// went away).
///
fn queueLoadUnlessDelayed(document: *runtime.Instance, queued: QueuedLoad) void {
    const internal = getInternal(document) orelse return;
    // Step 7: "Spin the event loop until the set of scripts that will
    // execute as soon as possible and the list of scripts that will execute
    // in order as soon as possible are empty" - script_execution says when a
    // script leaves them (loadDelayMayHaveEnded). Then step 8.
    const scripts_pending = internal.scripts.scripts_to_execute_asap.items.len > 0 or internal.scripts.scripts_to_execute_in_order_asap.items.len > 0;
    if (scripts_pending or lifecycleDelaysLoadEvent(document)) {
        internal.load_waiting_on_delay = true;
        traceLoadDelay(document, "the end waits (step 8)");
        return;
    }
    internal.load_waiting_on_delay = false;
    traceLoadDelay(document, "the end queues load (step 9)");
    // "The end" steps 12 (the printing steps print() asked for) and 13
    // follow queueing step 9, without waiting for that task to fire load.
    // Set this before the native no-loop fallback can synchronously run the
    // queued task and its callbacks.
    printWhenLoaded(internal, document);
    internal.ready_for_post_load_tasks = true;
    const token = nextSerial(internal);
    internal.pending_load_token = token;
    queueLoadTask(document, token, queued);
}

/// What a load task "the end" queued does when it runs, by what stopped
/// delaying the load event when it was queued.
///
/// HTML 13.2.7 "the end" step 11 queues a task that fires load with no
/// condition: once steps 9-10 found nothing delaying the load event, a
/// script or image inserted before that task runs does not hold it. The
/// browsers split by what ended the delay - golden rule 2, no newer spec
/// involved, the majority mechanism by mechanism (lane nyt1, [ruling
/// nyt1-2]; GitHub #119):
/// - An image's or a style sheet's load ended it: Chrome 157 and Firefox
///   161 fire load before a 0 ms timer that the element's load handler arms
///   can insert a script that delays it - Blink checks inside the resource's
///   end and fires load in that call (ResourceLoadObserverForFrame::
///   DidFinishLoading -> Document::CheckCompleted; an image's delay through
///   IncrementLoadEventDelayCount::ClearAndCheckLoadEvent ->
///   Document::DecrementLoadEventDelayCountAndCheckLoadEvent; CheckCompleted
///   -> CheckCompletedInternal -> DispatchLoadEventAndFinalize, chromium
///   e8725e4acfe1, core/dom/document.cc), Gecko when its load group empties
///   (nsDocLoader::DocLoaderIsEmpty, uriloader/base/nsDocLoader.cpp,
///   firefox 6db35b8f6d30). With the spec: `fire`, the task fires load.
/// - A script's delay ended it (its execution, or its fetch settling):
///   Chrome 157 waits for a script such a timer inserts, Firefox 161 fires
///   load first. Blink posts its check (ScriptRunner ->
///   Document::DecrementLoadEventDelayCount -> CheckLoadEventSoon ->
///   load_event_delay_timer_ -> CheckCompleted, which looks again), and so
///   does WebKit (Document::decrementLoadEventDelayCount starts
///   m_loadEventDelayTimer, 0 s -> checkCompleted; ScriptRunner.cpp, WebKit
///   ca61f93b88be). Chrome + Safari by source: `recheck`, the task looks at
///   the delay again and waits when something delays the load.
/// Probe (nyt1 probe F, 2026-12-12, 2 runs per engine; a page whose last
/// delayer's load handler arms setTimeout(0) inserting a 1 s script):
/// image - Chrome load 328/312 ms, Firefox 428/402, both before the timer;
/// style sheet - Chrome 312/318, Firefox 721/737, both before the timer;
/// async script - Chrome after the late script (1320/1344), Firefox before
/// (406/414); iframe - all three before. Crane tests:
/// crane/nyt1-queued-load-fires.html, crane/nyt1-queued-load-fires-sheet.html
/// and crane/nyt1-script-end-load-recheck.html. On nytimes.com the delay
/// last ended with a style sheet, and an ad timer that ran before the load
/// task inserted scripts and images: the re-check dropped the load, and a
/// page that keeps inserting them never fired it.
const QueuedLoad = enum {
    /// An image's, a style sheet's, a frame's or any other delay ended: the
    /// task fires load whatever was inserted since it was queued.
    fire,
    /// A script's delay ended (or the parse ended with a navigation
    /// planned): the task checks "the end" steps 9-10 again first.
    recheck,
};

/// Queue "the end" step 11's task, `token` its load token.
fn queueLoadTask(document: *runtime.Instance, token: u64, queued: QueuedLoad) void {
    queueLifecycleTaskWith(document, .load, token, queued == .recheck);
}

/// One line of the load-delay trace (dom.document_lifecycle.load_delay_log)
/// for `document`: `what` happened, and each term of "the end" steps 7-8
/// that holds its load now - the delay count, the ASAP script lists, script
/// elements, child navigables, style sheets, media - with its readiness and
/// URL. Compiled out unless a build enables the trace's scope.
fn traceLoadDelay(document: *runtime.Instance, what: []const u8) void {
    if (!dom_lifecycle.load_delay_traced) return;
    const internal = getInternal(document) orelse return;
    const dom = @import("dom");
    const url = dom.document_internals.documentURL(document) orelse "";
    dom_lifecycle.load_delay_log.debug("{d} ms doc {x} {s}: count={d} asap={d}/{d} scripts={} frames={} sheets={} media={} waiting={} ready={s} url={s}", .{
        dom_lifecycle.loadDelayTraceMs(),
        @intFromPtr(document),
        what,
        internal.load_event_delay_count,
        internal.scripts.scripts_to_execute_asap.items.len,
        internal.scripts.scripts_to_execute_in_order_asap.items.len,
        dom.script_elements.delaysLoadEvent(document),
        dom.content_navigables.delaysLoadEvent(document),
        dom.style_sheet_owners.delaysLoadEvent(document),
        dom.media_elements.mediaDelaysLoadEvent(document),
        internal.load_waiting_on_delay,
        @tagName(internal.ready_state),
        url[0..@min(url.len, 160)],
    });
}

/// The resource conditions of "the end" step 8, also read by an iframe
/// about its active document (HTML §4.8.5's third delay predicate).
fn lifecycleDelaysLoadEvent(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    const dom = @import("dom");
    return internal.load_event_delay_count > 0 or
        dom.script_elements.delaysLoadEvent(document) or
        dom.content_navigables.delaysLoadEvent(document) or
        dom.style_sheet_owners.delaysLoadEvent(document) or
        dom.media_elements.mediaDelaysLoadEvent(document);
}

/// dom.document_lifecycle.loadUnderWay: `document`'s own load is under
/// way - its first load until its load event's task runs ("the end" steps
/// 1-13 and the queued step 9), or the load of a parser document.open() made
/// (an active parser, or its "the end" waiting at steps 5-8). Blink's
/// Frame::IsLoading: set as a navigation starts and by
/// FrameLoader::DidExplicitOpen (a document.open() while the parent still
/// needs its load event, ProgressTracker::ProgressStarted), cleared once the
/// frame finished loading (FrameLoader::DidFinishNavigation ->
/// ProgressCompleted, after the load event); WebKit's FrameLoader
/// m_isComplete, false from started() until checkCompleted.
fn lifecycleLoadUnderWay(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    return !internal.ready_for_post_load_tasks or internal.pending_load_token != 0 or
        internal.active_parser != null or internal.parsing_end_waiting_on_scripts or
        internal.load_waiting_on_delay;
}

fn lifecycleIsReadyForPostLoadTasks(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return true;
    return internal.ready_for_post_load_tasks;
}

fn lifecycleSetPrintWhenLoaded(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    internal.print_when_loaded = true;
}

/// "The end" step 12: "If the Document's print when loaded flag is set, then
/// run the printing steps" - just before step 13 makes it ready for
/// post-load tasks (html.simple_dialogs.printingSteps).
fn printWhenLoaded(internal: *InternalState, document: *runtime.Instance) void {
    if (!internal.print_when_loaded) return;
    internal.print_when_loaded = false;
    @import("html").simple_dialogs.printingSteps(document);
}

fn lifecycleMarkReadyForPostLoadTasks(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    internal.ready_for_post_load_tasks = true;
}

/// dom.document_lifecycle: something that delayed `document`'s load event
/// may have stopped. If "the end" waits at step 8, look again.
fn lifecycleLoadDelayMayHaveEnded(document: *runtime.Instance) void {
    loadDelayMayHaveEndedBy(document, .fire);
}

/// A script's delay of the load event may have ended (script_execution:
/// the as-soon-as-possible scripts drained, a script's fetch settled): a
/// load this queues checks the delay again when its task runs
/// (`QueuedLoad.recheck`).
fn lifecycleScriptLoadDelayMayHaveEnded(document: *runtime.Instance) void {
    loadDelayMayHaveEndedBy(document, .recheck);
}

fn loadDelayMayHaveEndedBy(document: *runtime.Instance, queued: QueuedLoad) void {
    const internal = getInternal(document) orelse return;
    // "The end" steps 5 and 7 wait by spinning the event loop. A DOM
    // removal or resource undelay must not enter parser/deferred script on
    // its caller's stack; the epoch-checked document task resumes it.
    if (internal.parsing_end_waiting_on_scripts or
        @import("html").script_execution.pendingParserBlockingScriptReady(document))
    {
        queueScriptDeliveryContinuation(document, false);
    } else if (internal.load_waiting_on_delay) {
        // Rechecking step 8 only queues the load task; it executes no script.
        queueLoadUnlessDelayed(document, queued);
    }
    @import("dom").content_navigables.loadDelayMayHaveEnded(document);
}

/// Task-only parser and deferred-script continuation after a load delay ends.
fn resumeAfterLoadDelay(document: *runtime.Instance) void {
    // An inline parser script can wait on a style sheet without a script
    // fetch of its own. Resume its parser when the last blocking sheet
    // finishes, using the same readiness test as fetched parser scripts.
    const realm = document.ctx;
    const had_engine = realm.hasEngine();
    const generation = runtime.SlabAllocator.generationOf(document);
    // An already-ready child's written stream can remain open after its
    // resource delay ends. Its parent still needs to recheck its own delay.
    // Parent callbacks may remove this child; do not access it afterward.
    defer {
        if ((!had_engine or realm.hasEngine()) and runtime.SlabAllocator.generationOf(document) == generation) {
            @import("dom").content_navigables.loadDelayMayHaveEnded(document);
        }
    }
    const epoch = (getInternal(document) orelse return).parser_epoch;
    if (@import("html").script_execution.pendingParserBlockingScriptReady(document)) {
        if ((getInternal(document) orelse return).input_stream_manager) |stream| {
            if (!stream.aborted and !stream.isExecutingScript()) stream.processInserted();
        }
    }
    // Resumed script may remove its frame or replace its parser.
    if ((had_engine and !realm.hasEngine()) or runtime.SlabAllocator.generationOf(document) != generation) return;
    const internal = getInternal(document) orelse return;
    if (internal.parser_epoch != epoch) return;
    if (internal.parsing_end_waiting_on_scripts) {
        @import("html").script_execution.executeScriptsWhenParsingFinished(internal.allocator, document);
        // A script can document.open(), ending this parser's "the end".
        if ((had_engine and !realm.hasEngine()) or runtime.SlabAllocator.generationOf(document) != generation) return;
        const current = getInternal(document) orelse return;
        if (current.parser_epoch != epoch or !current.parsing_end_waiting_on_scripts) return;
        if (@import("html").script_execution.parsingFinishedScriptsPending(document)) return;
        lifecycleFinishLoading(document);
        return;
    }
    if (!internal.load_waiting_on_delay) return;
    // Parser and deferred scripts may have run in this continuation: a
    // script's end, as Blink's and WebKit's posted checks see it.
    queueLoadUnlessDelayed(document, .recheck);
}

/// A task drop only relinquishes delivery ownership. Continuing the parser,
/// running an already-ready ordered successor, or completing "the end" can
/// run script, so each belongs to a later document task.
fn lifecycleScriptDeliveryDiscarded(document: *runtime.Instance, removed_parser_blocker: bool) void {
    const internal = getInternal(document) orelse return;
    if (internal.script_delivery_continuation_suppressed or internal.active_parser_was_aborted or internal.destroyed) return;
    // Initial preparation can be dropped before it joins an execution queue.
    // With no parser or suspended lifecycle to wake, nothing is owed yet.
    if (!internal.load_waiting_on_delay and !internal.parsing_end_waiting_on_scripts and
        !(removed_parser_blocker and internal.active_parser != null) and
        internal.scripts.scripts_to_execute_asap.items.len == 0 and
        internal.scripts.scripts_to_execute_in_order_asap.items.len == 0) return;
    queueScriptDeliveryContinuation(document, removed_parser_blocker);
}

fn queueScriptDeliveryContinuation(document: *runtime.Instance, removed_parser_blocker: bool) void {
    const internal = getInternal(document) orelse return;
    const task = LifecycleTask{
        .allocator = document.ctx.allocator,
        .target = document,
        .generation = runtime.SlabAllocator.generationOf(document),
        .step = .resume_script_delivery,
        .parser_epoch = internal.parser_epoch,
        .had_engine = document.ctx.hasEngine(),
        .removed_parser_blocker = removed_parser_blocker,
    };
    if (!canResumeScriptDelivery(&task)) return;
    // No synchronous fallback: this hook can be running inside queueTask's
    // allocation-failure drop. Losing this task to OOM never retries it from
    // drop, nor turns an asynchronous completion into script on that stack.
    const loop = document.ctx.getOptionalEventLoop() orelse return;
    const queued = task.allocator.create(LifecycleTask) catch return;
    queued.* = task;
    queued.ref.take(document, @import("dom").instance_bridge.getNodeBase(@ptrCast(document)));
    linkLifecycleTask(queued);
    loop.queueTask(.{
        .callback = &runLifecycleTask,
        .context = queued,
        .drop = &dropLifecycleTask,
        .document = document,
        .document_generation = task.generation,
        .source = .internal,
    });
}

fn canResumeScriptDelivery(task: *const LifecycleTask) bool {
    if (runtime.SlabAllocator.generationOf(task.target) != task.generation) return false;
    const internal = getInternal(task.target) orelse return false;
    if (internal.parser_epoch != task.parser_epoch or internal.script_delivery_continuation_suppressed or
        internal.active_parser_was_aborted or internal.destroyed) return false;
    if (task.had_engine and !task.target.ctx.hasEngine()) return false;
    // Windowless native documents have no replacement navigable. A document
    // with a Window must still be that navigable's fully active document.
    return internal.default_view == null or isFullyActive(task.target);
}

fn resumeScriptDelivery(task: *LifecycleTask) void {
    if (!canResumeScriptDelivery(task)) return;
    const document = task.target;
    const internal = getInternal(document).?;
    if (task.removed_parser_blocker and internal.scripts.pending_parsing_blocking_script == null) {
        if (internal.active_parser) |parser| {
            // The removed script was the obstacle only while this parser's
            // script-end-tag loop awaited it. A replacement blocker keeps its
            // own pause, and abort/replacement never consumes this resume.
            if (!parser.detached and !parser.input_stream.aborted and !parser.input_stream.isExecutingScript() and
                parser.tree_builder.waiting_for_parser_blocking_script)
            {
                const parser_call = parser.protect() catch return;
                defer parser_call.deinit();
                parser.tree_builder.waiting_for_parser_blocking_script = false;
                parser.tree_builder.parser_pause_flag = false;
                parser.input_stream.processInserted();
            }
        }
    }
    // Resuming input and draining ready scripts can remove the document or
    // call document.open(). Never complete another parser's suspended end.
    if (!canResumeScriptDelivery(task)) return;
    @import("html").script_execution.executeScriptsAsap(document.ctx.allocator, document);
    if (!canResumeScriptDelivery(task)) return;
    resumeAfterLoadDelay(document);
}

/// dom.document_lifecycle: HTML "delay the load event" - one more thing
/// the load event waits on (Blink's IncrementLoadEventDelayCount).
fn lifecycleDelayLoadEvent(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    internal.load_event_delay_count += 1;
    traceLoadDelay(document, "delay");
}

/// dom.document_lifecycle: one delay ended (Blink's
/// DecrementLoadEventDelayCount); "the end" goes on if it was the last.
fn lifecycleUndelayLoadEvent(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    internal.load_event_delay_count -|= 1;
    traceLoadDelay(document, "undelay");
    if (internal.load_event_delay_count == 0) lifecycleLoadDelayMayHaveEnded(document);
}

fn lifecycleIsCompletelyLoaded(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return true;
    return internal.completely_loaded;
}

fn lifecycleIsInitialAboutBlank(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    return internal.is_initial_about_blank;
}

fn lifecycleSetIframeLoadInProgress(document: *runtime.Instance, in_progress: bool) void {
    const internal = getInternal(document) orelse return;
    internal.iframe_load_in_progress = in_progress;
}

fn lifecycleIsIframeLoadMuted(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    return internal.mute_iframe_load;
}

/// HTML "create a new browsing context and document": step 15 makes the
/// document with "is initial about:blank" true, and step 21 completely
/// finishes loading it - with no container yet, so no load event.
/// document_lifecycle.setIsInitialAboutBlank: "is initial about:blank",
/// alone, for the document a navigable's synchronously committed first
/// navigation to about:blank makes ([ruling blank1-1] M6). Its readiness,
/// "completely loaded" and page showing come from its own load.
fn lifecycleSetIsInitialAboutBlank(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    internal.is_initial_about_blank = true;
}

/// document_lifecycle.clearInitialAboutBlank: a revived tab's placeholder
/// document is not "initial about:blank" (GH #420, [ruling crash420-8]).
fn lifecycleClearInitialAboutBlank(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    internal.is_initial_about_blank = false;
}

fn lifecycleMarkInitialAboutBlank(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    internal.is_initial_about_blank = true;
    // "Create a new browsing context and document" step 15: the document's
    // mode is "quirks".
    internal.mode = .quirks;
    internal.completely_loaded = true;
    // "Create a new browsing context and document" marks its initial
    // about:blank document ready for post-load tasks before populating it.
    internal.ready_for_post_load_tasks = true;
    // "Current document readiness" is initially "complete" (HTML §3.1.1);
    // only "create and initialize a Document object" - navigation - makes
    // it "loading". This document never went through that.
    internal.ready_state = ._complete_;
    // Deviation, stated, matching every browser: the initial about:blank
    // document is showing. HTML sets "page showing" only where it fires
    // pageshow ("the end", reactivation), which this document never
    // reaches - so, as written, closing a never-navigated window.open()
    // popup fires no pagehide. Every engine fires it (close-method,
    // self-et-al and open-close/close_pagehide assume it), and the review of
    // whatwg/html PR #6869 agreed the initial about:blank "should also fire
    // pageshow" (Firefox does). Its unload event is not gated on this: that
    // follows salvageable (unload step 12).
    internal.page_showing = true;
}

/// dom.document_lifecycle: an iframe's or frame's initial about:blank
/// `document`, which "process the iframe attributes" step 2.3 (or "process
/// the frame attributes" step 3) kept on insertion and whose container load
/// event steps have just run, fires pageshow with persisted false at its
/// window - unless the container's load listeners took it out of its window
/// (they removed the frame: it was destroyed, and had its pagehide).
///
/// Stated deviation, golden rule 2 [ruling small8-1]. No newer spec is
/// involved: whatwg/html#12778 (open since 2026-08-12) lists the initial
/// about:blank's differences between the spec and browsers and proposes no
/// change. As written, that document's load is completely finished at its
/// creation, with no container yet ("create a new browsing context and
/// document" step 24, and the note at "completely finish loading" step 3):
/// only the iframe's load event fires, synchronously, and the window hears
/// neither load nor pageshow. Chrome 157, Firefox 161 and Safari 27.0.1
/// complete it as they complete any document: the frame window's load
/// (performance.timing.loadEventStart is set by the iframe's load
/// listeners), the container's load, then pageshow - all before the
/// insertion returns (lane small8's probe p182, 2026-12-04,
/// tmp/probes/small8/): every case alike - no src, src '', 'about:blank',
/// 'about:blank?foo' and 'about:blank#foo' (Firefox and Safari; Chrome fires
/// no load at all for '#foo'), a parser-inserted iframe (pageshow before the
/// next script), an iframe inserted with a script in one fragment (pageshow
/// before the script runs), two load listeners (pageshow after both), a
/// frame element in a frameset, and a frame its load listener removes
/// (pagehide, no pageshow). The engines (designs read, not copied): Blink
/// LocalDOMWindow::DispatchLoadAndPageshowEvents - the window's load, whose
/// DispatchLoadEvent fires the owner's load, then
/// EnqueueNonPersistedPageshowEvent, synchronous outside a ScopedEventQueue
/// (core/frame/local_dom_window.cc at bdd44109cd51; LGPL); Gecko
/// nsDocumentViewer::LoadComplete, whose InitialAboutBlankLoadCompleting()
/// branch fires load and then doc->OnPageShow (layout/base/nsDocumentViewer.cpp
/// at bc037a90304e; MPL); WebKit Document::implicitClose,
/// dispatchWindowLoadEvent then dispatchPageshowEvent(NotPersisted)
/// (dom/Document.cpp at 46655398e9da; LGPL). Its page showing is already true
/// (lifecycleMarkInitialAboutBlank's deviation), so a later document.open()
/// and close() fires no second pageshow, as in Firefox and Safari
/// ([ruling docclose1-1]). The window's load before the container's, and its
/// timing marks, are queue 192.
///
/// The load event is under way while pageshow is dispatched, as in "the
/// end" (completeLoading's `in_load_event`): a document.open() in one of its
/// listeners mutes the load of the parser it makes (the document open steps,
/// step 14's stated deviation, [ruling docclose1-1]). Like the rest of its
/// load, the event is made and dispatched in the document's own realm: the
/// container's insertion called here from its node document's.
fn lifecycleShowInitialAboutBlank(document: *runtime.Instance) void {
    engine.runInRealm(document.ctx, showInitialAboutBlankSteps, document) catch |err| {
        log.debug("an initial about:blank's pageshow did not run: {}", .{err});
    };
}

fn showInitialAboutBlankSteps(data: ?*anyopaque) void {
    const document: *runtime.Instance = @ptrCast(@alignCast(data.?));
    const internal = getInternal(document) orelse return;
    if (!isShownByItsWindow(document)) return;
    const window = (get_defaultView(document) catch null) orelse return;
    const realm = document.ctx;
    const had_engine = realm.hasEngine();
    const generation = runtime.SlabAllocator.generationOf(document);
    internal.in_load_event = true;
    firePageShow(document, window);
    endLoadEvent(document, realm, had_engine, generation);
}

fn lifecycleIsUnloading(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    return internal.unload_counter > 0;
}

/// dom.document_lifecycle: the "steps to fire beforeunload" given
/// `document` (HTML §7.4.2.4), from a task on the navigation and traversal
/// task source - so it opens the scope an event needs.
///
/// Step 6's prompt - for a document with sticky activation whose handler
/// asked for it - is html.simple_dialogs' beforeunload prompt: WebDriver
/// BiDi's user prompt opened and closed, the pause until the user (a host
/// that claimed it, or the platform) answers.
fn lifecycleFireBeforeUnload(document: *runtime.Instance, unload_prompt_shown: bool) BeforeUnloadResult {
    var call: BeforeUnloadCall = .{ .document = document, .unload_prompt_shown = unload_prompt_shown };
    engine.runInRealm(document.ctx, BeforeUnloadCall.steps, &call) catch return .{};
    return call.result;
}

const BeforeUnloadResult = @import("dom").document_lifecycle.BeforeUnloadResult;

/// The steps to fire beforeunload, run in the document's realm.
const BeforeUnloadCall = struct {
    document: *runtime.Instance,
    unload_prompt_shown: bool = false,
    result: BeforeUnloadResult = .{},

    fn steps(data: ?*anyopaque) void {
        const call: *BeforeUnloadCall = @ptrCast(@alignCast(data.?));
        call.result = fireBeforeUnload(call.document, call.unload_prompt_shown);
    }
};

fn fireBeforeUnload(document: *runtime.Instance, unload_prompt_shown: bool) BeforeUnloadResult {
    const internal = getInternal(document) orelse return .{};
    const window = (get_defaultView(document) catch null) orelse return .{};

    // Step 2: "Increase the document's unload counter by 1." Step 7 lowers
    // it again, however the event handlers leave.
    internal.unload_counter += 1;
    defer internal.unload_counter -= 1;
    // Steps 3 and 5: the event loop's termination nesting level, around the
    // event - window.open() returns null inside it. The event loop is the
    // document's relevant agent's: the level is on its host.
    const termination_nesting = @import("html_core").navigation.termination_nesting;
    const event_loop = @import("dom").agent_hosts.of(document.ctx);
    termination_nesting.enter(event_loop);
    var terminating = true;
    defer if (terminating) termination_nesting.leave(event_loop);

    // Step 4: "Let eventFiringResult be the result of firing an event named
    // beforeunload at document's relevant global object, using
    // BeforeUnloadEvent, with the cancelable attribute initialized to true."
    const event = interfaces.BeforeUnloadEvent.init(document.ctx.allocator, document.ctx) catch return .{};
    const generation = runtime.SlabAllocator.generationOf(event);
    defer event.releaseIfUnwrapped(generation);
    interfaces.Event.call_initEvent(event, runtime.DOMString.initInterned("beforeunload"), webidl.Opt(bool).passed(false), webidl.Opt(bool).passed(true)) catch return .{};
    const not_canceled = @import("dom").fire_event.dispatchTrusted(window, event) catch true;
    // Step 5: the termination nesting level goes down before the prompt.
    termination_nesting.leave(event_loop);
    terminating = false;
    // Step 6's handler condition: "eventFiringResult is false, or the
    // returnValue attribute of event is not the empty string".
    const return_value = interfaces.BeforeUnloadEvent.get_returnValue(event) catch runtime.DOMString.initEmpty();
    const prompt_requested = !not_canceled or return_value.asSlice().len > 0;
    var result: BeforeUnloadResult = .{ .prompt_requested = prompt_requested, .prompt_shown = unload_prompt_shown };
    // Step 6: no prompt shown yet in this check, no sandboxed modals flag,
    // sticky activation, the handler asked - and the prompt not annoying,
    // deceptive or pointless (Crane shows every one these allow).
    if (prompt_requested and !unload_prompt_shown and
        !@import("dom").document_scripts.activeSandboxingFlags(document).modals and
        @import("html").user_activation.hasStickyActivation(window))
    {
        // 6.1-6.5: shown; WebDriver BiDi user prompt opened with
        // "beforeunload", the pause for the user's answer, user prompt
        // closed (html.simple_dialogs).
        result.prompt_shown = true;
        result.canceled = @import("html").simple_dialogs.promptToUnload(window);
    }
    // Step 7 (the unload counter, deferred above) and step 8.
    return result;
}

/// dom.document_lifecycle: "unload" `document` (HTML §7.5.9) with no new
/// document given - the unload timing info is not modelled - from a task.
///
/// Step 5: intendToKeepInBfcache is the navigable's answer, given before
/// the unload (dom.bfcache.intendToKeep), and the document's own: it is
/// still salvageable and loaded. Kept, the document stays salvageable:
/// pagehide reports persisted true, no unload event fires, and it is not
/// destroyed (steps 10, 12, 20). Steps 15-16 (suspension time, suspended
/// timer handles) run here, and so does 20 (destroy) unless `destroy` leaves
/// it to the caller (dom.document_lifecycle.unloadLeavingDestroy: a document
/// whose descendants unload after it); steps 18-19 (cleanup steps, not
/// restored reasons) are the navigable's: navigation clears the window's
/// timers once this returns - or, for a kept document, suspends them.
fn lifecycleUnload(document: *runtime.Instance, destroy: @import("dom").document_lifecycle.UnloadDestroy, timing: ?*@import("dom").document_lifecycle.UnloadTimingInfo) void {
    var call: UnloadCall = .{ .document = document, .destroy = destroy, .timing = timing };
    engine.runInRealm(document.ctx, unloadSteps, &call) catch |err| {
        log.debug("unload not run: {}", .{err});
    };
}

/// `lifecycleUnload`'s arguments, for the steps run in the document's realm.
const UnloadCall = struct {
    document: *runtime.Instance,
    destroy: @import("dom").document_lifecycle.UnloadDestroy,
    /// HTML's unloadTimingInfo, or null.
    timing: ?*@import("dom").document_lifecycle.UnloadTimingInfo = null,
};

fn unloadSteps(data: ?*anyopaque) void {
    const call: *const UnloadCall = @ptrCast(@alignCast(data.?));
    const document = call.document;
    const internal = getInternal(document) orelse return;
    const window = (get_defaultView(document) catch null) orelse return;

    // Before step 7: a dismissal handler can remove this document's frame
    // (including through document.open on its parent), reentering unload.
    // The original invocation still owns the event dispatch and cleanup.
    // WebKit FrameLoader::dispatchUnloadEvents likewise returns while a
    // dismissal event is being dispatched (FrameLoader.cpp); the existing
    // unload counter covers beforeunload, pagehide, visibilitychange and
    // unload without adding a second state flag.
    // https://github.com/WebKit/WebKit/blob/main/Source/WebCore/loader/FrameLoader.cpp
    if (internal.unload_counter > 0) return;

    // Step 7: "Increase eventLoop's termination nesting level by 1"; step 14
    // lowers it after the unload event. eventLoop is oldDocument's relevant
    // agent's event loop: the level is on its host.
    const termination_nesting = @import("html_core").navigation.termination_nesting;
    const event_loop = @import("dom").agent_hosts.of(document.ctx);
    termination_nesting.enter(event_loop);
    var terminating = true;
    defer if (terminating) termination_nesting.leave(event_loop);
    // Step 8: "Increase oldDocument's unload counter by 1." Step 21 lowers
    // it - document.open() is ignored in between (§8.4.1 step 5).
    internal.unload_counter += 1;
    defer internal.unload_counter -= 1;
    // Step 5: "Let intendToKeepInBfcache be true if the user agent intends
    // to keep oldDocument alive in a session history entry ... This must be
    // false if oldDocument is not salvageable": the navigable's intent
    // (dom.bfcache.intendToKeep, consumed here) and the document's own part.
    const intend_to_keep = internal.intend_to_keep and bfcacheMayKeep(document);
    internal.intend_to_keep = false;
    // Step 9: "If intendToKeepInBfcache is false, then set oldDocument's
    // salvageable state to false."
    if (!intend_to_keep) internal.salvageable = false;
    // Step 10: pagehide and hidden, if the page was showing - or, golden
    // rule 2, if its window's load event is under way (pageshow has not
    // fired yet: page showing becomes true after the load listeners, "the
    // end" step 9.10). HTML gates on page showing alone, so a document its
    // own load listeners unload (they remove its frame) would hear neither;
    // all three browsers fire them: page-visibility/onvisibilitychange.html
    // and iframe-unload.html, which remove the frame from inside its load
    // event, pass in Chrome 158, Firefox 160 and Safari 27.2 (wpt.fyi
    // a3830cd8f7). Blink's Document::DispatchUnloadEvents
    // (core/dom/document.cc; algorithm reproduced, not copied) skips them
    // only while load_event_progress_ is kLoadEventNotRun, then fires
    // pagehide and, if the page was visible, visibilitychange; WebKit's
    // FrameLoader::dispatchUnloadEvents gates on m_didCallImplicitClose, set
    // just before the load event.
    if (internal.page_showing or internal.in_load_event) {
        internal.page_showing = false;
        internal.in_load_event = false;
        firePageTransition(document, window, "pagehide", internal.salvageable);
        updateVisibilityState(document, ._hidden_);
    }
    // Step 11: "If unloadTimingInfo is not null, then set unloadTimingInfo's
    // unload event start time to the current high resolution time given
    // newDocument's relevant global object" - the caller's clock, made
    // relative to the new document's time origin when its navigation timing
    // entry is.
    if (call.timing) |info| info.unload_event_start = info.now();
    // Step 12: "If oldDocument's salvageable state is false, then fire an
    // event named unload at oldDocument's relevant global object, with legacy
    // target override flag set."
    if (!internal.salvageable) fireAtWindow(document, window, "unload");
    // Step 13: "If unloadTimingInfo is not null, then set unloadTimingInfo's
    // unload event end time" likewise.
    if (call.timing) |info| info.unload_event_end = info.now();
    // Step 14.
    termination_nesting.leave(event_loop);
    terminating = false;
    // Steps 15-16: "Set oldDocument's suspension time to the current high
    // resolution time given document's relevant global object", and its
    // "suspended timer handles to the result of getting the keys for the map
    // of active timers". Read by reactivation (the back/forward cache's
    // phase B); a document destroyed below never is.
    recordSuspension(document, internal);
    // Step 20: "If oldDocument's salvageable state is false, then destroy
    // oldDocument." Its handlers above still saw it fully active. One still
    // salvageable is kept for the back/forward cache: the navigation code
    // reads it (dom.bfcache.isKept) and stores the page. (Steps 18-19 run
    // after this returns - see the doc comment - so a store step's reason
    // recorded there can still make it unsalvageable; the navigation code
    // destroys it then.) Left to the caller (`call.destroy`), a document not
    // salvageable is destroyed once its descendants have unloaded.
    if (internal.salvageable) {
        internal.kept_in_bfcache = true;
    } else if (call.destroy == .now) lifecycleDestroy(document);
}

/// "Unload a document" steps 15-16 for `document`. Out of memory, the handles
/// are left empty: a reactivation then shifts no timer, as if none were set.
fn recordSuspension(document: *runtime.Instance, internal: *InternalState) void {
    internal.suspension_time = renderBlockingTime(document);
    const handles: []runtime.TimerId = @import("dom").window_documents.activeTimerHandles(document.ctx, internal.allocator) catch &.{};
    internal.allocator.free(internal.suspended_timer_handles);
    internal.suspended_timer_handles = handles;
}

/// dom.document_lifecycle: HTML "destroy" `document` (§7.5.10), the steps
/// that are the document's own. Step 3: "Set document's salvageable state to
/// false." Step 5: "Remove any tasks whose document is document from any
/// task queue (without running those tasks)" - now, so what they hold (a
/// counted reference on an element) goes with the document and not at the
/// event loop's next turn (refcount step 7b: a realm's end lets go of its
/// own references before the counts decide). Step 6: "Set document's
/// browsing context to null" (the window's end, or the navigation that
/// replaces the document, clears its default view). Not modelled here,
/// stated: steps 1-2, 4 and 7-9 - its descendants' documents are the
/// navigable's to destroy (they are destroyed first), and its message ports,
/// fetches and worker owner sets are not tracked per document. The global
/// tasks queued given its window (a task that names the Window) are the
/// window's, which a navigation may reuse for the next document: they go
/// with the window (Window's end).
fn lifecycleDestroy(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    internal.script_delivery_continuation_suppressed = true;
    internal.render_blocking_elements.clear();
    // Its resources serve no later fetch (the entries live on while a fetch
    // fills or waits on one).
    if (@import("dom").document_resources.of(document)) |resources| resources.clear();
    internal.salvageable = false;
    internal.destroyed = true;
    internal.kept_in_bfcache = false;
    @import("html").script_execution.discardDocumentScripts(document);
    discardDocumentParser(internal);
    // Step 5.
    if (document.ctx.getOptionalEventLoop()) |loop| loop.discardDocumentTasks(document, runtime.SlabAllocator.generationOf(document));
}

/// dom.document_lifecycle: a destroyed document nothing outside its own work
/// holds lets go of its own state's references on its nodes (refcount step
/// 7b): its autofocus candidates, its editing undo history and its top
/// layer, as its own teardown
/// (`deinitOwn`) lets them go - a destroyed document runs no script, so no
/// event fires. Nothing for a document that was not destroyed.
fn lifecycleReleaseOwnReferences(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    if (!internal.destroyed) return;
    if (autofocusState(document, false)) |state| state.clear();
    // Its editing undo history lets go of the nodes its steps hold
    // (dom.editor_states): a destroyed document is never edited again.
    if (internal.editor_state) |editor_state| @import("dom").editor_states.releaseNodes(editor_state);
    // Its dialogs still open or modal let go of the nodes their own state
    // keeps (dom.dialog.releaseSavedNodes) before the top layer that lists
    // them empties.
    if (internal.interaction_state) |shared| if (shared.top_layer) |layer| {
        for (layer.open_dialogs.items) |entry| if (entry.element.get()) |dialog| @import("dom").dialog.releaseSavedNodes(dialog);
        for (layer.entries.items) |entry| if (entry.modal) if (entry.node()) |dialog| @import("dom").dialog.releaseSavedNodes(dialog);
    };
    internal.clearTopLayer();
}

/// dom.document_lifecycle: whether "destroy a document" has run on
/// `document` (its `destroyed` flag, set by lifecycleDestroy).
fn lifecycleIsDestroyed(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    return internal.destroyed;
}

/// dom.document_lifecycle: set `document`'s about base URL (a copy).
fn lifecycleSetAboutBaseUrl(document: *runtime.Instance, url: ?[]const u8) void {
    const internal = getInternal(document) orelse return;
    const copy: ?[]u8 = if (url) |u| internal.allocator.dupe(u8, u) catch return else null;
    if (internal.about_base_url) |old| internal.allocator.free(old);
    internal.about_base_url = copy;
}

/// dom.document_lifecycle: "fallback base URL" steps 1-2. "1. If document is
/// an iframe srcdoc document, then: assert document's about base URL is
/// non-null; return document's about base URL. 2. If document's URL matches
/// about:blank and document's about base URL is non-null, then return
/// document's about base URL." Crane has no separate srcdoc flag: a document
/// at about:srcdoc is one.
fn lifecycleAboutFallbackBaseUrl(document: *runtime.Instance) ?[]const u8 {
    const internal = getInternal(document) orelse return null;
    const about = internal.about_base_url orelse return null;
    const url = @import("dom").document_internals.documentURL(document) orelse return null;
    const navigate_steps = @import("html_core").navigation.navigate_steps;
    if (navigate_steps.matchesAboutSrcdoc(url) or navigate_steps.matchesAboutBlank(url)) return about;
    return null;
}

// ============================================================================
// Declarative refresh (HTML §4.2.5.3)
// ============================================================================

/// A refresh the shared declarative refresh steps set up for a document
/// (dom.document_state.DeclarativeRefresh): the document owns it until it
/// fires; the document's end cancels it.
///
/// Who frees it, on every path:
/// - never armed (a document that does not completely load): the document's
///   state's end (`cancel`, which clears no timer);
/// - the timer fires: `fireDeclarativeRefresh`;
/// - the document goes first, or document.open() cancels a zero-time
///   refresh: `cancel`, which clears the timer;
/// - the timer manager ends with the refresh waiting - its event loop is
///   gone, the timer never fires: `dropDeclarativeRefresh`, which the manager
///   runs for a timer armed with the owned form. A Document is a node, and a
///   node script still holds outlives its realm AND its event loop
///   (Browser.deinit frees the trees only wrappers held after the loop's
///   end): with the plain form that document's end then cleared a timer on a
///   manager already freed (lane tl1,
///   tests/html/tl1_declarative_refresh_owner_test.zig;
///   docs/lessons/architecture-a-task-queued-on-a-loop-that-never-runs-again-leaks-its-data.md).
const DeclarativeRefresh = document_state.DeclarativeRefresh;

/// The timer manager ended with the refresh still waiting: it never comes
/// due. A document still there gives it up first - its later end must
/// neither `cancel` a record already freed nor clear a timer whose manager
/// is gone. Frees memory and nothing else, as every drop does.
fn dropDeclarativeRefresh(data: ?*anyopaque) void {
    const self: *DeclarativeRefresh = @ptrCast(@alignCast(data orelse return));
    defer self.destroy();
    if (runtime.SlabAllocator.generationOf(self.document) != self.generation) return;
    const internal = getInternal(self.document) orelse return;
    if (internal.declarative_refresh == self) internal.declarative_refresh = null;
}

/// The refresh has come due. The document gives it up, and its step
/// runs as a task of the document's realm, entered from the event loop.
fn fireDeclarativeRefresh(data: ?*anyopaque) void {
    const self: *DeclarativeRefresh = @ptrCast(@alignCast(data orelse return));
    defer self.destroy();
    if (runtime.SlabAllocator.generationOf(self.document) != self.generation) return;
    const internal = getInternal(self.document) orelse return;
    if (internal.declarative_refresh == self) internal.declarative_refresh = null;
    engine.runTaskInRealm(self.document.ctx, refreshComesDue, self) catch |err| {
        log.debug("declarative refresh not run: {}", .{err});
    };
}

/// dom.document_lifecycle: HTML "shared declarative refresh steps" given
/// `document`, `input` and, for a meta element's Refresh pragma, `meta`.
/// Steps 2-11.10 are html_core's `declarative_refresh.parse`.
///
/// Step 13 takes its first option: navigate once the refresh has come due.
/// "The later of" `time` seconds after the completely loaded time and after
/// the meta element's insertion is `time` seconds from now for a document
/// that has completely loaded - the element was inserted just now - and
/// `time` seconds from the completely loaded time otherwise.
fn lifecycleDeclarativeRefresh(document: *runtime.Instance, input: []const u8, meta: ?*runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    // Step 1: "If document's will declaratively refresh is true, then
    // return."
    if (internal.will_declaratively_refresh) return;
    // Steps 2-11.10.
    const parsed = html_core.navigation.declarative_refresh.parse(input) orelse return;
    // Step 9: "Let urlRecord be document's URL." Steps 11.11-11.12: "Set
    // urlRecord to the result of encoding-parsing a URL given urlString,
    // relative to document. If urlRecord is failure, then return."
    const url: []u8 = if (parsed.url) |url_string|
        parseRelativeToDocument(document, url_string, internal.allocator) orelse return
    else blk: {
        const own = get_URL(document) catch return;
        defer document.ctx.allocator.free(own);
        break :blk internal.allocator.dupe(u8, own) catch return;
    };
    // Step 11.13: "If urlRecord's scheme is "javascript", then return."
    if (html_core.navigation.navigate_steps.isJavascript(url)) {
        internal.allocator.free(url);
        return;
    }
    // Step 12: "Set document's will declaratively refresh to true."
    internal.will_declaratively_refresh = true;
    // Step 13: "if meta is given, document's active sandboxing flag set does
    // not have the sandboxed automatic features browsing context flag set" -
    // a refresh that may never navigate is not set up.
    if (meta != null and automaticFeaturesSandboxed(document)) {
        internal.allocator.free(url);
        return;
    }
    const refresh = internal.allocator.create(DeclarativeRefresh) catch {
        internal.allocator.free(url);
        return;
    };
    refresh.* = .{
        .allocator = internal.allocator,
        .document = document,
        .generation = runtime.SlabAllocator.generationOf(document),
        .url = url,
        .delay_ms = std.math.mul(u64, parsed.time, std.time.ms_per_s) catch std.math.maxInt(u64),
    };
    internal.declarative_refresh = refresh;
    // A document still loading starts the wait from "completely finish
    // loading" (completeLoading).
    if (internal.completely_loaded) armDeclarativeRefresh(document);
}

/// Start `document`'s declarative refresh waiting: `time` seconds from now.
fn armDeclarativeRefresh(document: *runtime.Instance) void {
    const internal = getInternal(document) orelse return;
    const refresh = internal.declarative_refresh orelse return;
    if (refresh.timer != null) return;
    const timer = document.ctx.getOptionalTimer() orelse return;
    // Owned by the timer; 0 also when the timer cannot promise the drop, and
    // then the refresh never comes due, as with no timer at all.
    const id = timer.setTimeoutOwned(refresh.delay_ms, &fireDeclarativeRefresh, refresh, &dropDeclarativeRefresh);
    if (id == 0) return;
    refresh.timer = timer;
    refresh.timer_id = id;
}

/// Step 13's navigation, once the refresh has come due: "navigate document's
/// node navigable to urlRecord using document, with historyHandling set to
/// "replace"" - for a document that is still fully active.
fn refreshComesDue(data: ?*anyopaque) void {
    const refresh: *DeclarativeRefresh = @ptrCast(@alignCast(data.?));
    const document = refresh.document;
    if (!isShownByItsWindow(document)) return;
    const window = (get_defaultView(document) catch null) orelse return;
    const internal = getInternal(document) orelse return;
    const own_url = get_URL(document) catch return;
    defer document.ctx.allocator.free(own_url);
    const navigate_steps = html_core.navigation.navigate_steps;
    // Deviation, stated: a refresh to the document's own URL - fragments
    // excluded, with no fragment of its own - is a reload, not a replace
    // navigation. All three browsers report navigationType "reload" for it
    // (navigation-api/navigate-event/navigate-meta-refresh.html passes in
    // Chrome, Firefox and Safari); the spec navigates with "replace". This
    // is Blink's HttpRefreshScheduler::NavigateTask (EqualIgnoringFragmentIdentifier
    // and no fragment: WebFrameLoadType::kReload), and Gecko's
    // nsDocShell::ForceRefreshURI (the same URI: LOAD_REFRESH, not
    // LOAD_REFRESH_REPLACE). Blink also refuses the reload for a frame
    // that has shown only initial empty documents.
    const reload = navigate_steps.equalsExcludingFragments(refresh.url, own_url) and
        std.mem.indexOfScalar(u8, refresh.url, '#') == null and
        !internal.is_initial_about_blank;
    const dom = @import("dom");
    if (reload) {
        // Location.reload()'s path: History installs the hook when it is
        // made. Its "apply the reload history step" keeps one step of the
        // navigate it stands in for: step 24.3, the document aborted once
        // beforeunload lets the reload go on (Firefox and Safari stop the
        // old document's loads when the refresh's reload begins: History
        // reloadWindowForDeclarativeRefresh).
        if (!dom.history_traversal.isInstalled()) _ = interfaces.Window.get_history(window) catch {};
        dom.history_traversal.reloadForDeclarativeRefresh(window);
        return;
    }
    // The document's navigable - a frame's, a popup's or the host page's
    // traversable - navigated as any hyperlink targeting "_self" navigates it.
    dom.navigables.navigateByTarget(document, .{ .target = "_self", .url = refresh.url, .history_behavior = .replace });
}

/// Whether `document`'s active sandboxing flag set has the sandboxed
/// automatic features browsing context flag (set by a sandbox without
/// allow-scripts).
fn automaticFeaturesSandboxed(document: *runtime.Instance) bool {
    const internal = getInternal(document) orelse return false;
    return internal.active_sandboxing_flags.automatic_features;
}

/// `url_string` encoding-parsed relative to `document` and serialized,
/// owned by `allocator`; null on failure.
fn parseRelativeToDocument(document: *runtime.Instance, url_string: []const u8, allocator: std.mem.Allocator) ?[]u8 {
    const href = (@import("html").encoding_parse.encodingParseAndSerialize(document, url_string) catch return null) orelse return null;
    defer document.ctx.allocator.free(href);
    return allocator.dupe(u8, href) catch null;
}

/// Page Visibility "update the visibility state" of `document`.
/// Spec: https://html.spec.whatwg.org/multipage/interaction.html#update-the-visibility-state
fn updateVisibilityState(document: *runtime.Instance, state: enums.DocumentVisibilityState) void {
    const internal = getInternal(document) orelse return;
    // Step 1: "If document's visibility state equals visibilityState, then return."
    if (internal.visibility_state == state) return;
    // Step 2: set it.
    internal.visibility_state = state;
    internal.hidden = state == ._hidden_;
    // Step 4: "Run the screen orientation change steps with document"
    // (html.screen_orientation: a document that is visible again hears the
    // orientation it missed).
    @import("html").screen_orientation.changeSteps(document);
    // W3C Geolocation §6.5 step 5: resume position requests suspended while
    // document's visibility state was "hidden".
    @import("html").geolocation.visibilityChanged(document);
    // Step 7: "Fire an event named visibilitychange at document, with its
    // bubbles attribute initialized to true."
    fireEvent(document, document, "visibilitychange", true);
    // A hidden document has no rendering opportunity (update the rendering
    // step 3) and its loop arms none for it: shown again, it asks for one,
    // for the animation frame callbacks and the work that waited.
    if (state == ._visible_) @import("dom").update_the_rendering.requestFrame(document);
}

const LifecycleStep = enum { load, declarative_refresh, resume_script_delivery };

const LifecycleTask = struct {
    allocator: std.mem.Allocator,
    target: *runtime.Instance,
    generation: u64,
    step: LifecycleStep,
    /// Only delivery continuation captures the parser that lost its producer.
    parser_epoch: u64 = 0,
    /// A load task's token (Document.pending_load_token); 0 for other steps.
    load_token: u64 = 0,
    /// A load task that checks "the end" steps 9-10 again before it fires
    /// load (`QueuedLoad.recheck`); one that does not fires it.
    recheck_delay: bool = false,
    had_engine: bool = false,
    removed_parser_blocker: bool = false,
    /// The task's counted reference on its document, from its queueing to
    /// its run or drop (refcount step 7's missed holder, lane refcount8,
    /// H-RC8-DOC-LIFECYCLE: the zombie audit's full sweep found a windowless
    /// document's readystatechange and DOMContentLoaded taking it on after
    /// its tree counted zero). WebKit's document event tasks keep their
    /// document alive the same way.
    ref: @import("dom").node_holds.CountedRef = .{},
    /// Its place in its Browser's pending lifecycle tasks
    /// (dom.document_state.PendingLifecycleTasks), from its queueing to its
    /// run or drop.
    link: @import("dom").document_state.LifecycleLink = .{},
    /// Dropped unobserved (lifecycleDropUnobservedTasks, refcount step 7a):
    /// its hold is released already and its steps do nothing.
    cancelled: bool = false,
};

const PendingLifecycleTasks = @import("dom").document_state.PendingLifecycleTasks;

/// `task` joins its Browser's pending lifecycle tasks (refcount step 7a). On
/// out of memory it stays out: then nothing can drop it unobserved, and its
/// document waits for it, as before.
fn linkLifecycleTask(task: *LifecycleTask) void {
    const pending = runtime.BrowserScope.ofInstance(task.target).of(PendingLifecycleTasks) catch return;
    pending.add(&task.link, task.target);
}

/// `task` leaves its Browser's pending lifecycle tasks, if it is in them.
fn unlinkLifecycleTask(task: *LifecycleTask) void {
    if (!task.link.linked) return;
    const pending = PendingLifecycleTasks.of(task.target) orelse return;
    pending.remove(&task.link);
}

/// document_lifecycle.dropUnobservedLifecycleTasks (refcount step 7a; the
/// integrator's ruling (c)): `document`'s own last reference went - its
/// wrapper is gone, no holder names it, and a held node would keep its
/// wrapper, so its count - and it has no window. If no listener or activated
/// handler is on it (of any type: stricter than "of an event these tasks
/// fire", so it only ever keeps more), the readystatechange,
/// DOMContentLoaded and the rest its pending lifecycle tasks would dispatch
/// at it can be observed by nothing: each task is cancelled and its counted
/// hold released, and the tree goes by the ordinary rules. WebKit's
/// Document::removedLastRef stops a document's pending work the same way
/// when its last reference goes (commonTeardown).
fn lifecycleDropUnobservedTasks(document: *runtime.Instance) void {
    const pending = PendingLifecycleTasks.of(document) orelse return;
    if ((get_defaultView(document) catch null) != null) return;
    if (@import("dom").event_handlers.hasListeners(document)) return;
    const generation = runtime.SlabAllocator.generationOf(document);
    var at = pending.head;
    while (at) |link| {
        at = link.next;
        if (link.document != document or link.generation != generation) continue;
        const task: *LifecycleTask = @fieldParentPtr("link", link);
        pending.remove(link);
        task.cancelled = true;
        task.ref.release(task.target);
    }
}

fn queueLifecycleTask(target: *runtime.Instance, step: LifecycleStep) void {
    queueLifecycleTaskWith(target, step, 0, false);
}

fn queueLifecycleTaskWith(target: *runtime.Instance, step: LifecycleStep, load_token: u64, recheck_delay: bool) void {
    const allocator = target.ctx.allocator;
    const task = allocator.create(LifecycleTask) catch return;
    task.* = .{
        .allocator = allocator,
        .target = target,
        .generation = runtime.SlabAllocator.generationOf(target),
        .step = step,
        .load_token = load_token,
        .recheck_delay = recheck_delay,
    };
    task.ref.take(target, @import("dom").instance_bridge.getNodeBase(@ptrCast(target)));
    linkLifecycleTask(task);
    // HTML 13.2.7 "the end" step 11: "queue a global task on the DOM
    // manipulation task source given the Document's relevant global object"
    // - named as the task's document (lane queuetask1): a removed frame's load
    // is dropped, a cached page's waits. The global, not the Document: a
    // document with no browsing context has its creator's Window, fully
    // active, and its task runs. The declarative refresh's task is the same
    // document's.
    runtime.global_tasks.queueRealmGlobalTask(target.ctx, .dom_manipulation, &runLifecycleTask, task, &dropLifecycleTask) catch {
        // No loop to queue on (a context built for tests): the events are
        // still owed, so fire them now rather than lose them.
        runLifecycleTask(task);
    };
}

fn dropLifecycleTask(context: ?*anyopaque) void {
    const task: *LifecycleTask = @ptrCast(@alignCast(context orelse return));
    unlinkLifecycleTask(task);
    task.ref.release(task.target);
    task.allocator.destroy(task);
}

fn runLifecycleTask(context: ?*anyopaque) void {
    const task: *LifecycleTask = @ptrCast(@alignCast(context orelse return));
    defer task.allocator.destroy(task);
    defer task.ref.release(task.target);
    unlinkLifecycleTask(task);
    // Dropped unobserved with its document's last reference: nothing to do.
    if (task.cancelled) return;
    // Collected and its slot reissued: nothing is left to finish loading.
    if (runtime.SlabAllocator.generationOf(task.target) != task.generation) return;
    if (task.step == .resume_script_delivery) {
        if (!canResumeScriptDelivery(task)) return;
        // Engine-less native documents still run from their queued task.
        // A realm that used to have an engine is suppressed above instead.
        if (!task.target.ctx.hasEngine()) return lifecycleTaskSteps(task);
    }
    // A task runs from the event loop, in no realm: it runs in the target's.
    engine.runTaskInRealm(task.target.ctx, lifecycleTaskSteps, task) catch |err| {
        log.debug("document lifecycle task not run: {}", .{err});
    };
}

fn lifecycleTaskSteps(data: ?*anyopaque) void {
    const task: *LifecycleTask = @ptrCast(@alignCast(data.?));

    // The event loop runs only a task whose document is fully active: a
    // navigation that replaced the document before its "the end" ran leaves
    // those tasks nothing to do. Running them fired a second load at the
    // frame's container, for a document the frame no longer shows.
    switch (task.step) {
        .load, .declarative_refresh => if (!isShownByItsWindow(task.target)) return,
        .resume_script_delivery => {},
    }

    switch (task.step) {
        .load => {
            if (getInternal(task.target)) |internal| {
                // Its last child's load completed the document already.
                if (task.load_token != 0 and task.load_token == internal.early_load_token) return;
                // "The end" steps 9-10 again, for a load a script's end
                // queued (`QueuedLoad.recheck`): a task that ran between the
                // delay's end and this one may have inserted a script or an
                // image that delays the load. Delayed again: wait, and the
                // delayer's end queues the load anew
                // (lifecycleLoadDelayMayHaveEnded) - Blink's
                // CheckLoadEventSoon and WebKit's m_loadEventDelayTimer look
                // again the same way. A load an image's, a style sheet's or a
                // frame's end queued fires: HTML step 11, Chrome and Firefox
                // (QueuedLoad says why).
                //
                // Lane nav2 batch 6 (H-NAV2-DOC-LOAD-RECHECK) made every load
                // task look again, for a frame a DOMContentLoaded handler
                // inserts (crane/nav2b6-dcl-frame-delays-load.html,
                // trusted-types/inheriting-csp-for-local-schemes.html): the
                // load task was queued then before DOMContentLoaded's task
                // ran. DOMContentLoaded now fires as the parser stops
                // (lifecycleFinishLoading, the user's ruling of 2026-11-12)
                // and completeLoadUnlessDelayed checks steps 9-10 after its
                // listeners, so such a frame already delays the load at the
                // first check, and that reason no longer needs this branch.
                if (task.recheck_delay and task.load_token != 0 and internal.pending_load_token == task.load_token) {
                    const scripts_pending = internal.scripts.scripts_to_execute_asap.items.len > 0 or internal.scripts.scripts_to_execute_in_order_asap.items.len > 0;
                    if (scripts_pending or lifecycleDelaysLoadEvent(task.target)) {
                        internal.pending_load_token = 0;
                        internal.ready_for_post_load_tasks = false;
                        internal.load_waiting_on_delay = true;
                        return;
                    }
                }
                if (internal.pending_load_token == task.load_token) internal.pending_load_token = 0;
            }
            completeLoading(task.target);
        },

        // A refresh set up while the document loaded starts waiting now.
        .declarative_refresh => armDeclarativeRefresh(task.target),
        .resume_script_delivery => resumeScriptDelivery(task),
    }
}

/// Whether `document` is still its window's document - false once a
/// navigation has put another in its place. A document with no window is
/// not replaced by anything.
///
/// A navigation that makes a new Window leaves the old one's document in
/// place, so asking the Window is not enough: a destroyed document is never
/// fully active again. Being unsalvageable alone does not end activity.
fn isShownByItsWindow(document: *runtime.Instance) bool {
    if (getInternal(document)) |internal| {
        if (internal.destroyed) return false;
    }
    const window = (get_defaultView(document) catch null) orelse return true;
    const shown = interfaces.Window.get_document(window) catch return true;
    return shown == document;
}

/// `container`'s load event steps have run: its navigable no longer delays
/// its node document. If that document's "the end" has queued step 9's task
/// already - nothing else delays it - complete its load now, in this task,
/// rather than in that one.
///
/// Deviation from the spec text, stated (golden rule 2). In HTML, "the end"
/// spins the event loop at step 8 until nothing delays the load event and
/// then queues step 9's task, so a parent's load comes at least one task
/// after its last frame's - after any task that frame's load handlers
/// queued, such as a postMessage. The browsers complete the parent
/// synchronously, as soon as its last child is done: Blink
/// FrameLoader::DidFinishNavigation calls parent->CheckCompleted(), whose
/// Document::CheckCompletedInternal fires load
/// (core/loader/frame_loader.cc, core/dom/document.cc); Gecko
/// nsDocLoader::NotifyDoneWithOnload calls the parent's
/// ChildDoneWithOnload, whose DocLoaderIsEmpty fires its load
/// (uriloader/base/nsDocLoader.cpp). wpt.fyi (run cc74d2669f):
/// navigating-across-documents/grandparent_session_aboutsrcdoc.sub.window.html
/// passes 4/4 in Chrome 154, Firefox 157 and Safari 27; its frame's
/// navigation on the first message is a push only if the frame has
/// completely loaded by then. It runs from the child's completeLoading, once
/// the child's container load and pageshow are done (Blink's
/// DidFinishNavigation checks the parent after Document::ImplicitClose,
/// which dispatched both).
fn completeLoadingWithChild(container: *runtime.Instance) void {
    const document = (interfaces.Node.get_ownerDocument(container) catch null) orelse return;
    const internal = getInternal(document) orelse return;
    if (internal.pending_load_token == 0) return;
    if (!isShownByItsWindow(document)) return;
    internal.early_load_token = internal.pending_load_token;
    internal.pending_load_token = 0;
    completeLoading(document);
}

/// "The end" step 9's task: readiness "complete", load at the window, the
/// container's load, pageshow, and the parent's completion.
///
/// Deviation from the spec text, stated (golden rule 2; no newer spec is
/// involved). HTML fires pageshow (step 9.11) and then "completely finish
/// loading" (9.12) QUEUES the container's load event steps (its steps 4-5):
/// a frame's pageshow comes before the iframe element's load. All three
/// browsers fire the container's load inside the child's window load
/// dispatch, before pageshow: Blink LocalDOMWindow::DispatchLoadEvent
/// (`owner->DispatchLoad()` after the window's load;
/// DispatchLoadAndPageshowEvents fires pageshow after it,
/// core/frame/local_dom_window.cc), WebKit LocalDOMWindow::dispatchLoadEvent
/// ("Send a separate load event to the element that owns this frame",
/// page/LocalDOMWindow.cpp) and Gecko nsGlobalWindowInner::FireFrameLoadEvent
/// (from PostHandleEvent for the window's load, dom/base/nsGlobalWindowInner.cpp).
/// wpt.fyi (stable runs of 2026-10-18): navigation-api/ordering-and-transition/
/// {navigate,back}-cross-document-event-order-with-pagehide.html pass in
/// Chrome 155, Firefox 158 and Safari 27, which want [..., readystatecomplete,
/// onload (the iframe's), onpageshow]; the variants with unload pass in
/// Firefox and Safari (Chrome fires no unload, and still the iframe's load
/// before pageshow). So "completely finish loading" steps 3-5 run here,
/// right after the window's load, with the container's load event steps
/// synchronous, in the container's realm; then pageshow, if the container's
/// listeners left this document fully active (one that removes the frame
/// destroys it); then the completely loaded time; then the parent's own
/// completion.
fn completeLoading(document: *runtime.Instance) void {
    // A navigation its page started aborted it before this task ran
    // (lifecycleEndLoad): its load
    // ends without load, pageshow or its container's load - as Gecko's
    // nsDocumentViewer::LoadComplete for an NS_BINDING_ABORTED load. Its
    // readiness still becomes "complete" (as "abort a parser" step 5 leaves
    // a document whose parser a navigation aborted). So does the load of a
    // parser document.open() made while the document's load event was being
    // dispatched (the document open steps, step 14's stated deviation): the
    // load under way fires the events, once, and this one fires none.
    if (getInternal(document)) |internal| if (internal.load_aborted) {
        updateReadiness(document, ._complete_);
        return;
    };
    traceLoadDelay(document, "load (step 9)");
    // Step 9.1: "Update the current document readiness to "complete"."
    updateReadiness(document, ._complete_);
    // Steps 9.2-9.3: no browsing context, nothing more.
    const window = (get_defaultView(document) catch null) orelse return;
    // Step 9.4: the load event start time.
    @import("dom").performance_timeline.recordLoadTiming(document.ctx, .load_event_start);
    // Step 9.5: "Fire an event named load at window, with legacy target
    // override flag set" - the event's target is this document (DOM
    // dispatch step 5). The load event is under way from here until
    // pageshow has fired (step 9.11), with the container's load event steps
    // between: Blink's kLoadEventInProgress (Document::
    // DispatchLoadEventAndFinalize around DispatchLoadAndPageshowEvents) and
    // WebKit's m_processingLoadEvent (Document::implicitClose). A load
    // listener that unloads this document (it removes the document's frame)
    // gets pagehide and visibilitychange (`unloadSteps` step 10), and a
    // document.open() in any of these listeners mutes the load of the parser
    // it makes (the document open steps, step 14's stated deviation).
    const load_event_realm = document.ctx;
    const load_event_had_engine = load_event_realm.hasEngine();
    const load_event_generation = runtime.SlabAllocator.generationOf(document);
    if (getInternal(document)) |loading| loading.in_load_event = true;
    fireAtWindow(document, window, "load");
    // Step 9.8: the load event end time.
    @import("dom").performance_timeline.recordLoadTiming(document.ctx, .load_event_end);
    reportLifecycle(document, window, .load);
    // "Restore persisted state" step 2 at the latest: right after the
    // window's load event, before pageshow (Blink
    // LocalDOMWindow::DispatchLoadAndPageshowEvents -> RestoreImmediately).
    @import("html").forms.form_state.restoreAll(document);
    const internal = getInternal(document) orelse return;
    // The window's load listeners ran script: a document they took out of
    // its navigable (they removed its frame) finishes nothing more.
    if (!isShownByItsWindow(document)) return endLoadEvent(document, load_event_realm, load_event_had_engine, load_event_generation);
    // "Completely finish loading" steps 3-5, moved before steps 9.9-9.11
    // (above): the container's load event steps, now, in its realm (the
    // iframe load event steps, or a load at an object or embed element).
    // The document has not completely loaded yet - step 2 comes after
    // pageshow, below - so a navigation the container's listeners start is
    // one of a document that has not completely loaded, a replace, as one
    // its own load or pageshow listeners start is (Blink fires the owner's
    // load while its Document's load_event_progress_ is
    // kLoadEventInProgress, Document::DispatchLoadEventAndFinalize).
    //
    // Step 9.10, "set the Document's page showing to true", comes before
    // them too, and step 9.11's pageshow after: a frame its container's
    // listeners remove or navigate away is unloaded showing, so "unload a
    // document" fires pagehide at it, as all three browsers do for a frame
    // removed as soon as its load event fired
    // (fetch/api/basic/keepalive.any.js's "on 'pagehide'" cases pass in
    // Chrome 155, Firefox 158 and Safari 27; Blink's
    // Document::DispatchUnloadEvents fires pagehide once the load event has
    // started, whether pageshow has fired or not).
    const container = @import("dom").navigable_container.of(window);
    const was_showing = internal.page_showing;
    internal.page_showing = true;
    if (container) |element| runContainerLoadEventSteps(element);
    // Step 9.11: pageshow, persisted false - unless the document was showing
    // already, or the container's listeners left it not fully active (they
    // removed the frame: its document is destroyed, and had its pagehide).
    // A navigation they started has not committed: the document is still
    // active, and gets its pageshow.
    if (!isShownByItsWindow(document)) return endLoadEvent(document, load_event_realm, load_event_had_engine, load_event_generation);
    if (!was_showing) firePageShow(document, window);
    // The load event is over (Blink's kLoadEventCompleted): a document.open()
    // from here on - the parent's load listeners, below - loads again.
    endLoadEvent(document, load_event_realm, load_event_had_engine, load_event_generation);
    // The document is shown: its first rendering opportunity reveals it
    // (HTML "update the rendering" step 6), whether or not script asked for
    // an animation frame.
    if (!internal.has_been_revealed) @import("dom").update_the_rendering.requestFrame(document);
    // Step 9.12's "completely finish loading" step 2: the completely loaded
    // time - after pageshow, so a navigation its listeners start is a
    // replace (replace-before-load/*-during-pageshow.html).
    internal.completely_loaded = true;
    // Its navigable is done loading, unless a navigation of it is under way
    // (one its load or pageshow listeners started).
    if (!@import("dom").content_navigables.isNavigating(document)) reportLifecycle(document, window, .stopped_loading);
    // The SVG document fragments' timelines begin once the load event has
    // fired (SVG Animations 2 4.1, timelinebegin "loadend"; Blink
    // Document::DispatchLoadAndPageshowEvents -> SVGDocumentExtensions::
    // StartAnimations, after pageshow).
    @import("dom").smil.document_animations.startAnimations(document);
    // What the document kept for its load's reuse goes (dom.document_resources).
    if (@import("dom").document_resources.of(document)) |resources| resources.pruneLoaded();
    // This frame no longer delays its container document: the parent's own
    // load completes now if nothing else delays it (completeLoadingWithChild),
    // after this document's pageshow.
    if (container) |element| completeLoadingWithChild(element);
    // Step 9.13: "Queue the navigation timing entry for the Document."
    @import("dom").performance_timeline.queueNavigationTimingEntry(document.ctx);
    // HTML §4.6.8.9: top-level icon selection (or default /favicon.ico for
    // HTTP(S) documents with no <link rel="icon">), after load and pageshow
    // (Chrome 157 LocalFrame::UpdateFaviconURL, Firefox 159, Safari 27.2).
    if (container == null) @import("html").icon_loading.onDocumentLoaded(document);
    // A declarative refresh comes due `time` seconds after the completely
    // loaded time. Its wait starts in a task queued behind the container's
    // load event, so a refresh of no time never overtakes that event.
    if (internal.declarative_refresh != null) queueLifecycleTask(document, .declarative_refresh);
}

/// completeLoading's load event is over for `document`: `in_load_event`,
/// set as step 9.5 fired load at its window, is cleared - unless its
/// listeners ended the realm or took the document away (`generation` is the
/// document's when the load event began). Unloading clears it too
/// (`unloadSteps`).
fn endLoadEvent(document: *runtime.Instance, realm: runtime.Context, had_engine: bool, generation: u64) void {
    if (had_engine and !realm.hasEngine()) return;
    if (runtime.SlabAllocator.generationOf(document) != generation) return;
    if (getInternal(document)) |internal| internal.in_load_event = false;
}

/// html_core.navigation.observer: a lifecycle milestone of `document`, its
/// `window`'s, told to the Browser's navigation observer (CDP lifecycleEvent
/// DOMContentLoaded / load, domContentEventFired, loadEventFired,
/// frameStoppedLoading). Runs no script.
fn reportLifecycle(document: *runtime.Instance, window: *runtime.Instance, comptime kind: enum { dom_content_loaded, load, stopped_loading }) void {
    const bc = @import("dom").browser_state.browsingContextOf(window) orelse return;
    const observer = html_core.navigation.observer;
    const ref: observer.DocumentRef = .{ .document = document, .generation = runtime.SlabAllocator.generationOf(document) };
    observer.notify(bc.navigables, .{ .navigable_id = bc.id, .event = switch (kind) {
        .dom_content_loaded => .{ .dom_content_loaded = .{ .document = ref } },
        .load => .{ .load = .{ .document = ref } },
        .stopped_loading => .stopped_loading,
    } });
}

/// "Completely finish loading" steps 4-5 for `container`, run in the
/// container's realm - the child document's task is in the child's: the
/// iframe load event steps (dom.content_navigables), which also end the
/// delay its navigation put on its node document's load event, or for any
/// other container "fire an event named load at element".
fn runContainerLoadEventSteps(container: *runtime.Instance) void {
    engine.runInRealm(container.ctx, containerLoadEventSteps, container) catch |err| {
        log.debug("a container's load event steps did not run: {}", .{err});
    };
}

fn containerLoadEventSteps(data: ?*anyopaque) void {
    const container: *runtime.Instance = @ptrCast(@alignCast(data.?));
    if (!@import("dom").content_navigables.runLoadEventSteps(container)) {
        fireEvent(container, container, "load", false);
    }
}

/// Fire an event named `event_type` at `target`, created in `realm_of`'s
/// realm - the user agent's, so trusted (DOM 2.10).
fn fireEvent(realm_of: *runtime.Instance, target: *runtime.Instance, event_type: []const u8, bubbles: bool) void {
    fireEventWith(realm_of, target, event_type, .{ .bubbles = bubbles });
}

fn fireEventWith(realm_of: *runtime.Instance, target: *runtime.Instance, event_type: []const u8, init_dict: dictionaries.EventInit) void {
    const event = interfaces.Event.call_constructor(
        realm_of.ctx,
        runtime.DOMString.initInterned(event_type),
        webidl.Opt(dictionaries.EventInit).passed(init_dict),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    _ = @import("dom").fire_event.dispatchTrusted(target, event) catch {};
    // A listener that kept the event keeps it alive; otherwise it is done.
    event.releaseIfUnwrapped(generation);
}

/// "Fire a page transition event named pageshow at window with persisted"
/// false.
fn firePageShow(document: *runtime.Instance, window: *runtime.Instance) void {
    firePageTransition(document, window, "pageshow", false);
}

/// "Fire an event named `event_type` at" `window` "with legacy target
/// override flag set" (HTML's Window load and unload): an Event that does
/// not bubble and is not cancelable, whose target is `window`'s associated
/// Document while `window`'s listeners run (DOM dispatch steps 5 and 6.3).
fn fireAtWindow(document: *runtime.Instance, window: *runtime.Instance, event_type: []const u8) void {
    const event = interfaces.Event.call_constructor(
        document.ctx,
        runtime.DOMString.initInterned(event_type),
        webidl.Opt(dictionaries.EventInit).passed(.{}),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    _ = @import("dom").fire_event.dispatchTrustedLegacyTargetOverride(window, event) catch {};
    event.releaseIfUnwrapped(generation);
}

/// HTML "fire a page transition event" named `event_type` at window with
/// `persisted`: a PageTransitionEvent "with the persisted attribute
/// initialized to persisted, the cancelable attribute initialized to true,
/// the bubbles attribute initialized to true, and legacy target override
/// flag set" (whatwg/html#6794; Blink's PageTransitionEvent is
/// Bubbles::kYes, Cancelable::kYes, dispatched with LocalDOMWindow::
/// DispatchEvent(event, document())).
fn firePageTransition(document: *runtime.Instance, window: *runtime.Instance, event_type: []const u8, persisted: bool) void {
    const event = interfaces.PageTransitionEvent.call_constructor(
        document.ctx,
        runtime.DOMString.initInterned(event_type),
        webidl.Opt(dictionaries.PageTransitionEventInit).passed(.{ .base = .{ .bubbles = true, .cancelable = true }, .persisted = persisted }),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    _ = @import("dom").fire_event.dispatchTrustedLegacyTargetOverride(window, event) catch {};
    event.releaseIfUnwrapped(generation);
}

/// HTML 7.4.6.3 "reveal" `document`, update the rendering step 6.
/// HTML "update the rendering" step 12: "For each doc of docs, run the
/// fullscreen steps for doc" (Fullscreen 2, html.fullscreen).
fn fullscreenStep(document: *runtime.Instance, frame: @import("dom").update_the_rendering.Frame) void {
    _ = frame;
    @import("html").fullscreen.runFullscreenSteps(document);
}

fn revealStep(document: *runtime.Instance, frame: @import("dom").update_the_rendering.Frame) void {
    _ = frame;
    const internal = getInternal(document) orelse return;
    // 1. "If document's has been revealed is true, then return."
    if (internal.has_been_revealed) return;
    // 2. "Set document's has been revealed to true."
    internal.has_been_revealed = true;
    // 3. "Let transition be the result of resolving inbound cross-document
    // view-transition for document": null - Crane has no cross-document
    // view transitions (css-view-transitions-2 is not implemented), so
    // step 5 never runs.
    // 4. "Fire an event named pagereveal at document's relevant global
    // object, using PageRevealEvent with its viewTransition set to
    // transition." Chrome and Safari fire it (pagereveal/order-in-*: 1/1
    // each); Firefox does not ship it yet (0/1, wpt.fyi ffc4686d11).
    const window = (get_defaultView(document) catch null) orelse return;
    const event = interfaces.PageRevealEvent.call_constructor(
        document.ctx,
        runtime.DOMString.initInterned("pagereveal"),
        webidl.Opt(dictionaries.PageRevealEventInit).passed(.{ .base = .{}, .viewTransition = null }),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    _ = @import("dom").fire_event.dispatchTrusted(window, event) catch {};
    event.releaseIfUnwrapped(generation);
}

/// Operation: requestStorageAccess() (storage-access.idl). The
/// requestStorageAccess(StorageAccessTypes) overload is gone from
/// saa-non-cookie-storage.idl, so this is the only one.
pub fn call_requestStorageAccess(instance: *runtime.Instance) anyerror!runtime.JSValue {
    _ = instance;
    return error.NotImplemented;
}

/// Operation: createElementNS
/// DOM §4.6 - Creates an element in the given namespace
/// Spec: https://dom.spec.whatwg.org/#dom-document-createelementns
///
/// Steps:
/// 1. Validate and extract namespace and qualifiedName
/// 2. Parse qualifiedName for prefix:localName
/// 3. Create element with namespace, prefix, localName
pub fn call_createElementNS(instance: *runtime.Instance, namespace: ?runtime.DOMString, qualifiedName: runtime.DOMString, options: webidl.Opt(typedefs.DOMStringOrElementCreationOptions)) anyerror!*runtime.Instance {
    // A realm whose engine went during the binding's argument conversion
    // takes no further step. Unreachable today and untested: see
    // call_createElement's guard.
    if (instance.ctx.engineGone()) return error.InvalidStateError;
    const realm = instance.ctx;
    const allocator = realm.allocator;

    // DOM 4.5 "internal createElementNS steps" step 1: "Let (namespace,
    // prefix, localName) be the result of validating and extracting namespace
    // and qualifiedName given "element"."
    const extracted = try names.validateAndExtract(
        if (namespace) |ns| ns.asSlice() else null,
        qualifiedName.asSlice(),
        .element,
    );

    // Internal createElementNS step 2: flatten element creation options
    // (converted by the binding before these steps).
    const flattened = try @import("html").custom_element_creation.flatten(instance, elementCreationOptions(options));
    defer flattened.deinit(allocator);

    // Step 3: "Return the result of creating an element given document,
    // localName, namespace, prefix, is, and true."
    return @import("html").custom_element_creation.create(.{
        .document = instance,
        .local_name = extracted.local_name,
        .namespace = extracted.namespace,
        .prefix = extracted.prefix,
        .is_value = flattened.is_value,
        .registry = .{ .explicit = flattened.registry },
        .synchronous = true,
    });
}

/// Operation: captureEvents - HTML 16.3.3, "Other elements, attributes and
/// APIs" (Document's obsolete members): "The clear(), captureEvents(), and
/// releaseEvents() methods must do nothing." All three browsers ship it, and
/// pages call it without feature detection.
pub fn call_captureEvents(instance: *runtime.Instance) anyerror!void {
    _ = instance;
}

/// Operation: createNodeIterator
/// DOM §6.2 - Creates a NodeIterator object
/// Spec: https://dom.spec.whatwg.org/#dom-document-createnodeiterator
///
/// Steps:
/// 1. Create a NodeIterator object
/// 2. Set iterator's root to root
/// 3. Set iterator's reference to root
/// 4. Set iterator's pointer before reference to true
/// 5. Set iterator's whatToShow to whatToShow
/// 6. Set iterator's filter to filter
/// 7. Return iterator
pub fn call_createNodeIterator(instance: *runtime.Instance, root: *runtime.Instance, whatToShow: webidl.Opt(u32), filter: webidl.Opt(?runtime.BorrowedCallbackInterface)) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Removal runs pre-removing steps for iterators whose root's node
    // document is the removed node's document, even across factory documents.
    const root_document = if (try interfaces.Node.get_nodeType(root) == interfaces.Node.get_DOCUMENT_NODE())
        root
    else
        (try interfaces.Node.get_ownerDocument(root)) orelse return error.InvalidStateError;
    // The filter argument, BORROWED for the call: the iterator keeps its own.
    const filter_value: ?runtime.BorrowedCallbackInterface = if (filter.was_passed) filter.value else null;

    // Step 1: Create NodeIterator
    // Use interface instead of impl (per Golden Rule #13)
    const iterator = try interfaces.NodeIterator.init(internal.allocator, instance.ctx);
    errdefer interfaces.NodeIterator.deinit(iterator);

    // Steps 2-6: the iterator's own state, set through dom.traversal.
    const what_to_show: u32 = if (whatToShow.was_passed) whatToShow.value else 0xFFFFFFFF;
    try traversal.setUpNodeIterator(iterator, root, what_to_show, filter_value, root_document);

    // Register in the same document recorded for generation-safe teardown.
    try @import("dom").document_internals.registerNodeIterator(root_document, iterator);

    // Step 7: Return iterator
    return iterator;
}

/// Operation: measureText
pub fn call_measureText(instance: *runtime.Instance, text: runtime.DOMString, styleMap: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    _ = text;
    _ = styleMap;
    return error.NotImplemented;
}

// =============================================================================
// Helper Functions for External Use (DOMImplementation, etc.)
// =============================================================================

/// Set the document type (html or xml)
pub fn setDocumentType(instance: *runtime.Instance, doc_type: DocType) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    internal.doc_type = doc_type;
}

/// Set the content type (e.g., "text/html", "application/xml")
pub fn setContentType(instance: *runtime.Instance, content_type: []const u8) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // Clean up existing content type
    internal.content_type.deinit(internal.allocator);
    // Set new content type (allocate owned string)
    internal.content_type = try runtime.DOMString.initDupe(internal.allocator, content_type);
}

// =============================================================================
// Script Execution Management (HTML Standard §4.12.1.1)
// =============================================================================
//
// The script processing model's state on a Document - its script lists,
// currentScript, the ignore-destructive-writes counter - and its module and
// import maps are reached by html/script_execution.zig through the hooks this
// block installs, and a frame's parser sets its window through another; they
// are their own install, apart from the others in `init`.

const dom_document_scripts = @import("dom").document_scripts;
const dom_document_modules = @import("dom").document_modules;
const dom_document_browsing_context = @import("dom").document_browsing_context;

/// Install the hooks html's script processing model reaches a Document's
/// script state through. Idempotent; called from `init`, before any Document
/// exists to be asked.
fn installScriptHooks() void {
    dom_document_scripts.install(.{
        .scripts = &scriptsOf,
        .scripting_enabled = &isScriptingEnabled,
        .sandboxing_flags = &activeSandboxingFlags,
        .has_style_sheet_blocking_scripts = &hasStyleSheetBlockingScripts,
        .inline_script_allowed_by_csp = &isInlineScriptAllowedByCSP,
        .add_prefetch_hint = &addPrefetchHintStep,
        .url = &recordedUrl,
    });
    dom_document_browsing_context.install(.{ .set_window = &setDefaultView, .clear_window = &clearDefaultView });
    dom_document_modules.install(.{
        .allocator = &moduleAllocator,
        .get_module = &getModule,
        .set_module = &setModuleStep,
        .set_module_dispose_function = &setModuleDisposeFunction,
        .import_map_acquired = &hasImportMapAcquired,
        .acquire_import_map = &setImportMapAcquired,
        .add_import_mapping = &addImportMappingStep,
        .add_scoped_import_mapping = &addScopedImportMappingStep,
        .resolve_import_specifier = &resolveImportSpecifier,
        .add_integrity_mapping = &addIntegrityMappingStep,
        .resolve_module_integrity = &resolveModuleIntegrityStep,
        .get_loader = &moduleLoaderOf,
        .set_loader = &setModuleLoader,
        .visit_realm_loaders = &visitRealmModuleLoaders,
    });
}

/// dom.document_scripts: the document's scripts.
fn scriptsOf(instance: *runtime.Instance) ?*dom_document_scripts.Scripts {
    const internal = getInternal(instance) orelse return null;
    return &internal.scripts;
}

/// dom.document_scripts: the document's URL as recorded ("" when unset).
fn recordedUrl(instance: *runtime.Instance) []const u8 {
    const internal = getInternal(instance) orelse return "";
    return internal.url;
}

fn addPrefetchHintStep(instance: *runtime.Instance, url: []const u8, eagerness: SpeculationEagerness) error{ InvalidStateError, OutOfMemory }!void {
    return addPrefetchHint(instance, url, eagerness);
}

/// dom.document_modules: the allocator module scripts are made with.
fn moduleAllocator(instance: *runtime.Instance) ?std.mem.Allocator {
    const internal = getInternal(instance) orelse return null;
    return internal.allocator;
}

fn setModuleStep(instance: *runtime.Instance, url: []const u8, module: *anyopaque) dom_document_modules.Error!void {
    return setModule(instance, url, module);
}

fn moduleLoaderOf(instance: *runtime.Instance) ?*anyopaque {
    const internal = getInternal(instance) orelse return null;
    return internal.module_loader;
}

fn setModuleLoader(instance: *runtime.Instance, loader: *anyopaque, dispose: dom_document_modules.DisposeFn) dom_document_modules.Error!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    if (internal.module_loader != null) return error.InvalidStateError;
    internal.module_loader = loader;
    internal.dispose_module_loader = dispose;
}

fn visitRealmModuleLoaders(realm: runtime.Context, visit: dom_document_modules.VisitLoaderFn, data: ?*anyopaque) void {
    // The realm's Browser's documents.
    var entries = Registry.iterator(realm.browserScope() orelse return) orelse return;
    while (entries.next()) |entry| {
        const document: *runtime.Instance = @ptrCast(@alignCast(entry.instance));
        if (document.ctx != realm) continue;
        if (entry.internal.module_loader) |loader| visit(loader, data);
    }
}

fn addImportMappingStep(instance: *runtime.Instance, specifier: []const u8, resolved_url: []const u8) dom_document_modules.Error!void {
    return addImportMapping(instance, specifier, resolved_url);
}

/// HTML merge existing and new import maps step 5. A later map never
/// replaces an entry, including one whose integrity is the empty string.
fn addIntegrityMappingStep(instance: *runtime.Instance, url: []const u8, integrity: []const u8) dom_document_modules.Error!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const rare = try internal.ensureRareData(instance);
    if (rare.import_map_integrity.contains(url)) return;
    const owned_url = try internal.allocator.dupe(u8, url);
    errdefer internal.allocator.free(owned_url);
    const owned_integrity = try internal.allocator.dupe(u8, integrity);
    errdefer internal.allocator.free(owned_integrity);
    try rare.import_map_integrity.put(owned_url, owned_integrity);
}

fn resolveModuleIntegrityStep(instance: *runtime.Instance, url: []const u8) ?[]const u8 {
    const internal = getInternal(instance) orelse return null;
    const rare = internal.rareData() orelse return null;
    return rare.import_map_integrity.get(url);
}

fn addScopedImportMappingStep(instance: *runtime.Instance, scope_prefix: []const u8, specifier: []const u8, resolved_url: []const u8) dom_document_modules.Error!void {
    return addScopedImportMapping(instance, scope_prefix, specifier, resolved_url);
}

// =============================================================================
// Document Write / Parsing State Management (HTML Standard §8.4)
// =============================================================================

/// Get the current insertion point
/// Spec: https://html.spec.whatwg.org/multipage/parsing.html#insertion-point
///
/// Returns null if parsing has finished or not started.
pub fn getInsertionPoint(instance: *runtime.Instance) ?usize {
    const internal = getInternal(instance) orelse return null;
    return internal.insertion_point;
}

/// Set the insertion point (called when parser starts/updates position)
/// Spec: https://html.spec.whatwg.org/multipage/parsing.html#insertion-point
pub fn setInsertionPoint(instance: *runtime.Instance, position: ?usize) void {
    if (getInternal(instance)) |internal| {
        internal.insertion_point = position;
    }
}

/// Clear the insertion point (called when parsing finishes)
pub fn clearInsertionPoint(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        internal.insertion_point = null;
    }
}

/// Check if parsing is currently active (insertion point is defined)
pub fn isParsingActive(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.insertion_point != null;
}

/// Set the InputStreamManager for document.write() during parsing
/// Called by HTMLParser when starting to parse with scripting enabled.
pub fn setInputStreamManager(instance: *runtime.Instance, manager: ?*html_core.parser.document_write.InputStreamManager) void {
    if (getInternal(instance)) |internal| {
        internal.input_stream_manager = manager;
    }
}

/// Get the InputStreamManager (for document.write() during parsing)
pub fn getInputStreamManager(instance: *runtime.Instance) ?*html_core.parser.document_write.InputStreamManager {
    const internal = getInternal(instance) orelse return null;
    return internal.input_stream_manager;
}

/// Increment throw-on-dynamic-markup-insertion counter
/// Spec: https://html.spec.whatwg.org/multipage/dynamic-markup-insertion.html#throw-on-dynamic-markup-insertion-counter
/// Called during custom element reactions and other contexts where dynamic markup is not allowed.
pub fn incrementThrowOnDynamicMarkupInsertionCounter(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        internal.throw_on_dynamic_markup_insertion_counter += 1;
    }
}

/// Decrement throw-on-dynamic-markup-insertion counter
pub fn decrementThrowOnDynamicMarkupInsertionCounter(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        if (internal.throw_on_dynamic_markup_insertion_counter > 0) {
            internal.throw_on_dynamic_markup_insertion_counter -= 1;
        }
    }
}

/// Increment unload counter
/// Spec: https://html.spec.whatwg.org/multipage/browsing-the-web.html#unload-counter
/// Called during beforeunload/unload event handling
pub fn incrementUnloadCounter(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        internal.unload_counter += 1;
    }
}

/// Decrement unload counter
pub fn decrementUnloadCounter(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        if (internal.unload_counter > 0) {
            internal.unload_counter -= 1;
        }
    }
}

/// Check if the active parser was aborted
pub fn wasParserAborted(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.active_parser_was_aborted;
}

/// The active parser's input, including script-created writes.
pub fn getWriteBuffer(instance: *runtime.Instance) []const u8 {
    const internal = getInternal(instance) orelse return "";
    const stream = internal.input_stream_manager orelse return "";
    return stream.buffer.items;
}

/// HTML 8.1.3.4 "scripting is enabled" for a node of `instance`: the
/// document runs script at all (`scripting_enabled`), and its active
/// sandboxing flag set does not have the sandboxed scripts browsing context
/// flag set - "settings's global object's associated Document's active
/// sandboxing flag set does not have its sandboxed scripts browsing context
/// flag set".
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#concept-n-noscript
pub fn isScriptingEnabled(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    // HTML 8.1.3.4: scripting is disabled for a Node whose "node
    // document's browsing context is null". A document retained in the
    // back/forward cache still has its browsing context; this does not
    // disable it merely because it is inactive.
    if ((get_defaultView(instance) catch null) == null) return false;
    return internal.scripting_enabled and !internal.active_sandboxing_flags.scripts;
}

/// `instance`'s active sandboxing flag set (dom.document_scripts); empty for
/// an object that is no Document.
fn activeSandboxingFlags(instance: *runtime.Instance) SandboxingFlagSet {
    const internal = getInternal(instance) orelse return .empty;
    return internal.active_sandboxing_flags;
}

/// Set scripting enabled flag
pub fn setScriptingEnabled(instance: *runtime.Instance, enabled: bool) void {
    if (getInternal(instance)) |internal| {
        internal.scripting_enabled = enabled;
    }
}

// =============================================================================
// Module Map Management (HTML Standard §8.1.3.10)
// =============================================================================

/// Get a module from the module map by URL
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#module-map
///
/// Returns the cached V8 Module handle if found, null otherwise.
pub fn getModule(instance: *runtime.Instance, url: []const u8) ?*anyopaque {
    const internal = getInternal(instance) orelse return null;
    return internal.module_map.get(url);
}

/// Store a module in the module map
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#module-map
///
/// The module handle will be disposed when the document is destroyed.
pub fn setModule(instance: *runtime.Instance, url: []const u8, module: *anyopaque) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;

    // If a module already exists for this URL, dispose the old one first
    if (internal.module_map.get(url)) |old_module| {
        // Dispose the old module handle using stored function pointer
        // (null if no JS engine configured, e.g., in stub test mode)
        if (internal.dispose_module_fn) |dispose_fn| {
            dispose_fn(url, old_module);
        }
        // Remove old entry (key is already allocated)
        _ = internal.removeModuleMapEntry(url);
    }

    // Clone the URL for storage
    const owned_url = try internal.allocator.dupe(u8, url);
    errdefer internal.allocator.free(owned_url);

    try internal.module_map.put(owned_url, module);
}

/// Check if a module exists in the module map
pub fn hasModule(instance: *runtime.Instance, url: []const u8) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.module_map.contains(url);
}

/// Set the module disposal function for this document
/// Called when a JS engine is configured to enable proper module cleanup.
/// Without this, modules won't be disposed (acceptable in stub test mode).
pub fn setModuleDisposeFunction(instance: *runtime.Instance, dispose_fn: ?dom_document_modules.ModuleDisposeFn) void {
    if (getInternal(instance)) |internal| {
        internal.dispose_module_fn = dispose_fn;
    }
}

// =============================================================================
// Import Map Management (HTML Standard §8.1.6)
// =============================================================================

/// Check if import map has been acquired
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#import-map
///
/// Once an import map is acquired, subsequent import maps are ignored.
pub fn hasImportMapAcquired(instance: *runtime.Instance) bool {
    const internal = getInternal(instance) orelse return false;
    return internal.import_map_acquired;
}

/// Mark import map as acquired
pub fn setImportMapAcquired(instance: *runtime.Instance) void {
    if (getInternal(instance)) |internal| {
        internal.import_map_acquired = true;
    }
}

/// Add an import mapping
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#import-map
///
/// Maps a bare specifier to a resolved URL.
pub fn addImportMapping(instance: *runtime.Instance, specifier: []const u8, resolved_url: []const u8) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const rare = try internal.ensureRareData(instance);

    // Clone strings for storage
    const owned_specifier = try internal.allocator.dupe(u8, specifier);
    errdefer internal.allocator.free(owned_specifier);

    const owned_url = try internal.allocator.dupe(u8, resolved_url);
    errdefer internal.allocator.free(owned_url);

    // An existing mapping is replaced in its slot - the new key is equal to
    // the old one, so it hashes the same - rather than removed and put
    // again: nothing is ever removed from the map, so it leaves no
    // tombstone (tools/lint_tombstones.zig).
    if (rare.import_map_imports.getEntry(specifier)) |entry| {
        internal.allocator.free(entry.value_ptr.*);
        internal.allocator.free(entry.key_ptr.*);
        entry.key_ptr.* = owned_specifier;
        entry.value_ptr.* = owned_url;
        return;
    }

    try rare.import_map_imports.put(owned_specifier, owned_url);
}

/// Resolve an import specifier using the import map
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#resolve-a-module-specifier
///
/// Returns the resolved URL if found in the import map, null otherwise.
pub fn resolveImportSpecifier(instance: *runtime.Instance, specifier: []const u8, referrer_url: []const u8) ?[]const u8 {
    const internal = getInternal(instance) orelse return null;
    // No mapping was ever added: no import map to resolve with.
    const rare = internal.rareData() orelse return null;

    // Step 1: Check scopes (more specific takes precedence)
    // Find the longest matching scope prefix
    var best_scope: ?[]const u8 = null;
    var best_scope_len: usize = 0;

    var scope_it = rare.import_map_scopes.keyIterator();
    while (scope_it.next()) |scope_key| {
        if (std.mem.startsWith(u8, referrer_url, scope_key.*)) {
            if (scope_key.len > best_scope_len) {
                best_scope = scope_key.*;
                best_scope_len = scope_key.len;
            }
        }
    }

    // Check the matching scope's mappings
    if (best_scope) |scope| {
        if (rare.import_map_scopes.get(scope)) |scope_map| {
            if (scope_map.get(specifier)) |resolved| {
                return resolved;
            }
        }
    }

    // Step 2: Check top-level imports
    return rare.import_map_imports.get(specifier);
}

/// Add a scoped import mapping
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#import-map
pub fn addScopedImportMapping(
    instance: *runtime.Instance,
    scope_prefix: []const u8,
    specifier: []const u8,
    resolved_url: []const u8,
) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const rare = try internal.ensureRareData(instance);

    // Get or create the scope map
    const scope_map_ptr = rare.import_map_scopes.getPtr(scope_prefix) orelse blk: {
        const owned_scope = try internal.allocator.dupe(u8, scope_prefix);
        errdefer internal.allocator.free(owned_scope);

        const new_map = std.StringHashMap([]const u8).init(internal.allocator);
        try rare.import_map_scopes.put(owned_scope, new_map);
        break :blk rare.import_map_scopes.getPtr(scope_prefix).?;
    };

    // Clone strings for storage
    const owned_specifier = try internal.allocator.dupe(u8, specifier);
    errdefer internal.allocator.free(owned_specifier);

    const owned_url = try internal.allocator.dupe(u8, resolved_url);
    errdefer internal.allocator.free(owned_url);

    try scope_map_ptr.put(owned_specifier, owned_url);
}

// =============================================================================
// Content Security Policy Management (CSP Level 3)
// =============================================================================

/// Get the CSP list for this document
/// Spec: https://www.w3.org/TR/CSP3/ §2.2
pub fn getCSPList(instance: *runtime.Instance) ?*csp.CSPList {
    const internal = getInternal(instance) orelse return null;
    return &internal.policy_container.csp_list;
}

/// Set the CSP list for this document
/// Takes ownership of the CSP list.
pub fn setCSPList(instance: *runtime.Instance, csp_list: *csp.CSPList) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // The policy container\'s list is replaced by this one, which was
    // allocated with the document\'s allocator.
    internal.policy_container.csp_list.deinit();
    internal.policy_container.csp_list = csp_list.*;
    internal.allocator.destroy(csp_list);
}

/// Add a policy to the document's CSP list
/// Spec: https://www.w3.org/TR/CSP3/ §2.2.1
pub fn addCSPPolicy(instance: *runtime.Instance, policy: csp.Policy) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    try internal.policy_container.csp_list.append(policy);
}

/// CSP §4.2.3 "Should element's inline type behavior be blocked by Content
/// Security Policy?" for the inline script `element` (type "script") with
/// `source`: for each policy of the document's CSP list, the inline check
/// of the directive §6.8.4 picks (csp.inline_check: nonce, hash -
/// base64url too - 'strict-dynamic', 'unsafe-inline'); a policy it blocks
/// reports a violation - resource "inline", the element, a sample under
/// 'report-sample' - to the document's window, and blocks the script when
/// it is enforced. `nonce` is the element's nonce attribute when it is
/// nonceable (§6.7.3.1).
///
/// Spec: https://w3c.github.io/webappsec-csp/#should-block-inline
pub fn isInlineScriptAllowedByCSP(
    instance: *runtime.Instance,
    element: *runtime.Instance,
    source: []const u8,
    nonce: ?[]const u8,
    parser_inserted: bool,
) bool {
    // A document with no internal state has no policy container to read:
    // not knowing its policies fails closed (csp.CSPList.unavailable). It
    // used to allow ("No document = allow").
    const internal = getInternal(instance) orelse return false;
    if (internal.policy_container.csp_list.isEmpty()) return true;
    // CSP §4.2.3 uses the same nonce eligibility and violation-reporting
    // algorithm for inline scripts as for the other inline behaviors.
    return !@import("dom").csp_violations.shouldBlockInline(element, .script, source, .{
        .nonce = nonce,
        .parser_inserted = parser_inserted,
    });
}

// =============================================================================
// Speculation Rules Support (HTML Standard §7.6)
// =============================================================================

/// Add a prefetch hint from speculation rules
/// Spec: https://html.spec.whatwg.org/multipage/speculative-loading.html#consider-speculative-loads
pub fn addPrefetchHint(
    instance: *runtime.Instance,
    url: []const u8,
    eagerness: SpeculationEagerness,
) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    const rare = try internal.ensureRareData(instance);

    // Check if URL already exists - keep the more eager one
    if (rare.prefetch_hints.getPtr(url)) |existing_eagerness| {
        // More eager = earlier in enum order (immediate=0, conservative=3)
        if (@backingInt(eagerness) < @backingInt(existing_eagerness.*)) {
            // New eagerness is more eager, update
            existing_eagerness.* = eagerness;
        }
        // Otherwise keep existing
        return;
    }

    // Add new hint with owned key
    const owned_url = try internal.allocator.dupe(u8, url);
    errdefer internal.allocator.free(owned_url);

    try rare.prefetch_hints.put(owned_url, eagerness);
}

// =============================================================================
// Stylesheet Blocking (HTML Standard §14.3.3)
// =============================================================================

/// Check if document has a style sheet that is blocking scripts
/// Spec: https://html.spec.whatwg.org/multipage/semantics.html#has-a-style-sheet-that-is-blocking-scripts
///
/// HTML 4.2.7: check this document's set, then its node navigable's
/// immediate container document's set. Ancestors beyond that do not count.
pub fn hasStyleSheetBlockingScripts(instance: *runtime.Instance) bool {
    if (getInternal(instance) == null) return false;
    if (@import("dom").style_sheet_owners.blocksScripts(instance)) return true;
    const window = (get_defaultView(instance) catch null) orelse return false;
    const container = @import("dom").navigable_container.of(window) orelse return false;
    const container_document = (interfaces.Node.get_ownerDocument(container) catch null) orelse return false;
    if (getInternal(container_document) == null) return false;
    return @import("dom").style_sheet_owners.blocksScripts(container_document);
}

// =============================================================================
// Named Property Access (HTML Standard § 7.3.3)
// =============================================================================

/// HTML 3.1.7: "The supported property names of a Document object document
/// at any moment consist of the following, for each element element in a
/// document tree with document as its root, in tree order, ignoring later
/// duplicates: the value of element's id content attribute, if element is a
/// named element with that value as its name; and then the value of
/// element's name content attribute, if element is a named element with
/// that value as its name." Enumeration only (Object.keys(document)): a
/// walk, and none at all while the document's maps hold no name
/// (domindex1). The browsers order these three ways - Blink by insertion,
/// WebKit sorted, Gecko by hash - and none is a majority, so the spec's
/// order stands; id-before-name per element is also Chrome's and Safari's
/// (nameditem-supported-property-names-order: Chrome, Safari pass).
pub fn getSupportedPropertyNames(instance: *runtime.Instance, allocator: std.mem.Allocator) ![]runtime.DOMString {
    const list = try @import("dom").tree_ordered_map.supportedNames(instance, .document, allocator);
    // The unforgeable names are never visible (`unforgeable_names`): the
    // list holds only names the binding may show.
    var kept: usize = 0;
    for (list) |*name| {
        if (isUnforgeableName(name.asSlice())) {
            name.deinit(allocator);
            continue;
        }
        list[kept] = name.*;
        kept += 1;
    }
    if (kept == list.len) return list;
    if (allocator.resize(list, kept)) return list[0..kept];
    const copy = allocator.dupe(runtime.DOMString, list[0..kept]) catch |err| {
        for (list[0..kept]) |*name| name.deinit(allocator);
        allocator.free(list);
        return err;
    };
    allocator.free(list);
    return copy;
}

/// Document's [LegacyUnforgeable] members (HTML's partial interface: only
/// `location`). WebIDL 3.9.7 the named property visibility algorithm, step
/// 2: "If O has an own property named P, then return false" - and an
/// unforgeable attribute IS an own property of every Document (3.7.5),
/// which no named element shadows, [LegacyOverrideBuiltIns] or not
/// (named-access-on-the-window-object/strict-mode-redefine-readonly-property:
/// `<form name=location>` leaves document.location the Location, in all
/// three browsers). Stated deviation, compensated here: Crane's binding
/// defines Document's unforgeable attributes on Document.prototype, not on
/// the instance (v8 interface.zig makes only Location's members own), so its
/// visibility check cannot see them; the per-name query and the list leave
/// these names out instead, which is what the visibility algorithm answers.
const unforgeable_names = [_][]const u8{"location"};

fn isUnforgeableName(name: []const u8) bool {
    for (unforgeable_names) |unforgeable| if (std.mem.eql(u8, name, unforgeable)) return true;
    return false;
}

/// WebIDL 3.9.7 step 1 for ONE name - "is P a supported property name?" -
/// which the [LegacyOverrideBuiltIns] interceptor asks before every
/// property read of a document (document.body included): one lookup in the
/// document's maps, and none while they hold no name (domindex1; WebKit
/// HTMLDocument::isSupportedPropertyName, Blink HTMLDocument::HasNamedItem).
/// Agrees with the list above by construction: both read the maps' rule
/// (dom.tree_ordered_map keysOf).
pub fn isSupportedPropertyName(instance: *runtime.Instance, name: runtime.DOMString) anyerror!bool {
    if (isUnforgeableName(name.asSlice())) return false;
    return @import("dom").tree_ordered_map.isNamed(instance, .document, name.asSlice());
}

/// HTML 3.1.7 "determine the value of a named property" name for a
/// Document (domindex1):
///
/// 1. "Let elements be the list of named elements with the name name that
///    are in a document tree with the Document as their root." (The maps
///    count them and know the first.)
/// 2. "If elements has only one element, and that element is an iframe
///    element, and that iframe element's content navigable is not null, then
///    return the active WindowProxy of the element's content navigable."
/// 3. "Otherwise, if elements has only one element, return that element."
/// 4. "Otherwise, return an HTMLCollection rooted at the Document node,
///    whose filter matches only named elements with the name name." The
///    same collection while its wrapper lives (`document.a === document.a`;
///    Blink's EnsureCachedCollection(kDocumentNamedItems), WebKit's
///    documentNamedItems cache): all three browsers keep it
///    (nameditem-tree-order).
pub fn call_getter(instance: *runtime.Instance, name: runtime.DOMString) anyerror!runtime.JSValue {
    const tree_ordered_map = @import("dom").tree_ordered_map;
    // Step 1.
    const elements = tree_ordered_map.named(instance, .document, name.asSlice());
    if (elements.count == 0) return .undefined;
    if (elements.count == 1) {
        const first = elements.first.?;
        // Step 2.
        if (first.stateAs(interfaces.HTMLIFrameElement.State) != null) {
            if (try interfaces.HTMLIFrameElement.get_contentWindow(first)) |window| return .{ .instance = window };
        }
        // Step 3.
        return .{ .instance = first };
    }
    // Step 4.
    return .{ .instance = try tree_ordered_map.namedCollection(instance, .document, name.asSlice()) };
}

/// dom.teardown_sweeps: at its Browser's end, every Document state still in
/// `scope`'s table - an orphan's no teardown reached - frees what it owns.
fn sweepRemaining(scope: *runtime.BrowserScope) void {
    Registry.deinitAllAndClear(scope);
}

/// Getter for modelContext
pub fn get_modelContext(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = instance;
    return error.NotImplemented;
}

/// Both consumers compare identities, never sequence gaps. Sharing the
/// document's existing sequence keeps its state in the 2048-byte class.
fn nextSerial(internal: *InternalState) u64 {
    const serial = internal.next_serial;
    internal.next_serial += 1;
    return serial;
}

/// Own document state reached only through the generated installHooks chain.
/// CSS Shadow1 §4.2 reserves zero for the document's own tree scope.
fn nextTreeScopeSerial(document: *runtime.Instance) u64 {
    const internal = getInternal(document) orelse return 0;
    return nextSerial(internal);
}
