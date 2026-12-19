//! The style engine of a Document (Blink's StyleEngine): which style sheets
//! apply to it, in CSSOM's "final CSS style sheets" order, and the computed
//! style of each of its elements, resolved when something asks.
//!
//! Sheets. The elements that own sheets (style and link) register as
//! candidates while they are connected - Blink's AddStyleSheetCandidateNode
//! / RemoveStyleSheetCandidateNode - and bump `sheets_version` whenever
//! their sheet changes. The active sheets are rebuilt from the candidates,
//! in tree order, the first time style is asked for after a change: each
//! enabled sheet whose media matches (CSSOM 6.2 and the "add a CSS style
//! sheet" disabled-flag steps), its @import sheets substituted where their
//! rules stand (Cascade 5 6.1), with the author layers ordered per 6.4.3.
//!
//! Computed style. WebKit's Element::resolveComputedStyle shape: walk the
//! element's flat-tree ancestors, resolve from the rootmost one whose
//! cached style is missing, stale or volatile, downward, caching each in
//! the element's own ElementStyle. A cached style is valid while its key
//! still holds (design section 5.1) - the document's DOM tree version
//! (which every mutation already moves), the engine's generation (sheets,
//! their contents, the media environment) and the document's focus, hover,
//! active and target elements - unless matching read per-element dynamic
//! state (5.3), which makes it volatile. All of it is pulled when a style
//! is read: no mutation path runs any of this code.
//!
//! Shadow trees (CSS Scoping 3): each connected shadow tree's sheets are a
//! scope of their own - matched against the tree's elements, their :host
//! rules against the host - ordered by tree context (Cascade 5 6.1: for
//! normal declarations the outer context wins, for important ones the
//! inner); the document's sheets do not apply in a shadow tree. Slot
//! assignment, which can change with no mutation, moves the slot version,
//! part of every cached style's key. ::slotted() rules of a slot's tree
//! apply to the elements assigned to the slot, after flattening, and
//! ::part() rules of a host's tree to the elements of its shadow tree with
//! those part names, including exportparts names forwarded through successive
//! hosts. Exported pseudo-element matching is not implemented yet.
//!
//! Spec: https://drafts.csswg.org/cssom-1/#css-style-sheet-collections
//! Spec: https://drafts.csswg.org/css-cascade-5/#value-stages
//! Spec: https://drafts.csswg.org/css-scoping-1/#flattening

const std = @import("std");
const builtin = @import("builtin");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
/// The JavaScript engine protocol: `holdTeardowns`, a TreeStyleReader
/// scope's rule that no script runs (`engine` names the style engine here).
const script_engine = @import("engine");
const interfaces = @import("interfaces");
const css = @import("css");
const NodeBase = @import("../node_base.zig").NodeBase;
const instance_bridge = @import("../instance_bridge.zig");
const element_data = @import("../element_data.zig");
const refcount = @import("../refcount.zig");
const script_timing = @import("../script_timing.zig");
const document_internals = @import("../document_internals.zig");
const focused_area = @import("../focused_area.zig");
const pointer_states = @import("../pointer_states.zig");
const target_element = @import("../target_element.zig");
const slot_helpers = @import("../slot_helpers.zig");
const custom_elements = @import("../custom_elements.zig");
const tree_scope = @import("../tree_scope.zig");
const navigable_container = @import("../navigable_container.zig");
const top_layer_mod = @import("../top_layer.zig");
const svg_use_shadow = @import("../svg_use_shadow.zig");
const view_transition_tree = @import("../view_transitions.zig");
const selector_matching = @import("../selector_matching.zig");
const attribute_values = @import("../attribute_values.zig");
const html_pseudo_classes = @import("../html_pseudo_classes.zig");
const hooks = @import("hooks.zig");
const sheet_mod = @import("sheet.zig");
const style_rules = @import("rules.zig");
const inspect_mod = @import("inspect.zig");
const ua_sheet = @import("ua_sheet.zig");
const element_style = @import("element_style.zig");
const held_style = @import("held_style.zig");
pub const HeldStyle = held_style.HeldStyle;
// H-R3-ENGINE-KEY / H-R3-ENGINE-RESOLVE (lane rendering3): Web Animations.
const animations = struct {
    const effect_stack = @import("../animations/effect_stack.zig");
    const css_transitions = @import("../animations/css_transitions.zig");
    const css_animations = @import("../animations/css_animations.zig");
};
const environment_variables = @import("environment_variables.zig");
pub const resource_loading = @import("resource_loading.zig");
const font_hints = @import("font_hints.zig");
const dimension_hints = @import("dimension_hints.zig");
const svg_hints = @import("svg_hints.zig");
const smil_animations = @import("../smil/document_animations.zig");
pub const available_images = @import("available_images.zig");
const matched_properties_cache = @import("matched_properties_cache.zig");
const invalidation = @import("invalidation.zig");
const ancestor_filter = @import("ancestor_filter.zig");
/// Why each full-document style update ran (GitHub #427).
pub const update_counts = @import("update_counts.zig");

const ComputedStyle = css.computed_style.ComputedStyle;
const MediaValues = css.media_queries.MediaValues;
const Matched = css.cascade.Matched;
const SheetRecord = sheet_mod.SheetRecord;
const Contents = sheet_mod.Contents;
const ElementStyle = element_style.ElementStyle;
const Key = element_style.Key;

const html_namespace = "http://www.w3.org/1999/xhtml";
const svg_namespace = "http://www.w3.org/2000/svg";
const mathml_namespace = "http://www.w3.org/1998/Math/MathML";

pub const Error = Allocator.Error;

/// A registered sheet owner: an element that may have a sheet.
const Owner = struct {
    element: *runtime.Instance,
    generation: u64,

    fn live(self: Owner) bool {
        return runtime.SlabAllocator.generationOf(self.element) == self.generation;
    }
};

/// One sheet in the cascade, in final order.
const ActiveSheet = struct {
    /// Held while the active sheets are: a sheet removed since they were
    /// built is still here, and freed, when they are next rebuilt.
    record: *SheetRecord,
    contents: *Contents,
    contents_version: u64,
    /// Order of appearance base: the sheet's index, shifted past every rule
    /// position in it.
    order_base: u32,
    /// Each of the sheet's layers' place in the document's author layer
    /// order.
    layer_order: []u16,
    /// The layer an `@import ... layer(...)` put the whole sheet in.
    import_layer: ?u16,
};

/// A shadow tree's sheets in the cascade (CSS Scoping 3: a shadow root's
/// style sheets apply to its tree, :host rules to its host, ::slotted rules
/// to what its slots are assigned).
const Scope = struct {
    /// The shadow root, as a tree node.
    root: *NodeBase,
    /// The same, weakly: a later build reads it to reach a tree whose
    /// sheets went away (scopedRebuild), and a root freed since reads null.
    ref: ?slot_helpers.NodeRef = null,
    /// Its shadow-including depth: 1 for a shadow tree in the document, 2
    /// for one inside it (Cascade 5 6.1 "Context").
    depth: u16,
    sheets: std.ArrayList(ActiveSheet) = .empty,

    fn deinit(self: *Scope, allocator: Allocator) void {
        freeSheets(allocator, &self.sheets);
    }
};

fn freeSheets(allocator: Allocator, sheets: *std.ArrayList(ActiveSheet)) void {
    for (sheets.items) |s| {
        allocator.free(s.layer_order);
        s.record.unref();
    }
    sheets.deinit(allocator);
}

const Active = struct {
    sheets_version: u64,
    media: MediaValues,
    quirks: bool,
    /// The document tree's sheets.
    sheets: std.ArrayList(ActiveSheet) = .empty,
    /// Each connected shadow tree's that has any.
    scopes: std.ArrayList(Scope) = .empty,
    /// Whether an author sheet here styles ::before, ::after or ::marker
    /// (generatedPseudoRules); null until first asked.
    generated_pseudo_rules: ?bool = null,
    /// Whether a sheet here has a style rule inside @starting-style
    /// (startingStyleRules); null until first asked.
    starting_style_rules: ?bool = null,
    /// Whether a sheet here declares an @property rule whose condition
    /// holds (propertyRegistry); null until first asked. A build is made
    /// for one set of sheets, their contents and the media values, all an
    /// @property rule's registration depends on (GitHub #436).
    property_rules: ?bool = null,
    /// Whether every sheet the build looked at reports a change of its
    /// contents to this document (`sheetDocument`): such a change moves the
    /// engine's sheets version (animationsSheetChanged), so the sheets
    /// version alone says the build is current and no sheet is compared
    /// (`contentsFresh`; GitHub #436). False when a sheet reports to
    /// another document or to none - a constructed sheet a shadow tree kept
    /// across documents (ShadowRoot's adopting steps keep a template's) -
    /// whose changes only its contents version shows.
    reported: bool = false,
    /// Every top-level sheet the build looked at - the disabled ones and
    /// those whose media did not match too - with the version it saw, held:
    /// a sheet enabled again or edited moves its version.
    watched: std.ArrayList(Watched) = .empty,

    const Watched = struct { record: *SheetRecord, version: u64 };

    fn deinit(self: *Active, allocator: Allocator) void {
        freeSheets(allocator, &self.sheets);
        for (self.scopes.items) |*scope| scope.deinit(allocator);
        self.scopes.deinit(allocator);
        for (self.watched.items) |w| w.record.unref();
        self.watched.deinit(allocator);
    }

    /// The sheets of the shadow tree whose root is `root`, if it has any.
    fn scopeOf(self: *Active, root: *NodeBase) ?*Scope {
        for (self.scopes.items) |*scope| if (scope.root == root) return scope;
        return null;
    }

    /// `record` was looked at.
    fn watch(self: *Active, allocator: Allocator, record: *SheetRecord) Error!void {
        try self.watched.append(allocator, .{ .record = record, .version = record.contents_version });
        record.ref();
    }

    /// Whether every sheet's rules and flags are the ones it was built from.
    fn contentsCurrent(self: *const Active) bool {
        for (self.sheets.items) |s| if (s.record.contents_version != s.contents_version) return false;
        for (self.scopes.items) |scope| for (scope.sheets.items) |s| if (s.record.contents_version != s.contents_version) return false;
        for (self.watched.items) |w| if (w.record.contents_version != w.version) return false;
        return true;
    }
};

pub const StyleEngine = struct {
    allocator: Allocator,
    owners: std.ArrayList(Owner) = .empty,
    /// The state few documents use, made on first use (WebKit's
    /// DocumentRareData pattern): the engine is embedded in Document's state,
    /// which sits just under its allocation size class.
    rare: ?*Rare = null,
    /// The matched-properties cache (matched_properties_cache.zig: Blink's
    /// MatchedPropertiesCache, WebKit's MatchedDeclarationsCache), made at
    /// the first style whose cascade wrote a group of its own: nearly every
    /// document that resolves a style makes one, so it is no Rare state. Its
    /// word was the slot version's, which moved to Rare: only documents with
    /// slots move it (tests/dom/style_engine_size_test.zig).
    matched_properties: ?*matched_properties_cache.MatchedPropertiesCache = null,
    /// Moves on every change to the set of sheets or one of their flags
    /// (owners connecting and disconnecting, media, disabled, title).
    sheets_version: u64 = 1,
    active: ?Active = null,
    /// Moves every time the active sheets are rebuilt, and when the page's
    /// supported color schemes change: part of each cached style's key.
    generation: u64 = 1,
    /// A style read of this document is resolving: nothing it reaches may
    /// read style again (the active sheets and the lineage's caches are in
    /// use). Checked in Debug builds (`enterResolution`).
    resolving: bool = false,
    /// HTML 4.2.5.1, "the page's supported color schemes": the color scheme
    /// support the first valid color-scheme meta element names
    /// (`Support.none` for null), as of the last style read that found
    /// `page_color_schemes_dirty` set. The engine is embedded in Document's
    /// state, so both bytes sit in this struct's tail padding: see
    /// tests/dom/style_engine_size_test.zig before adding a field.
    page_color_schemes: css.color_scheme.Support = .none,
    /// A color-scheme meta element was inserted into or removed from the
    /// document, or changed its name or content, since `page_color_schemes`
    /// was found ("user agents must re-run the above algorithm"): the next
    /// style read runs it, once for a whole batch of changes (Blink's
    /// Document::ColorSchemeMetaChanged and WebKit's
    /// metaElementColorSchemeChanged walk on every change). Set at first:
    /// nothing has run it for this document.
    page_color_schemes_dirty: bool = true,
    /// A registered sheet owner moved by DOM "move" (`movingSteps`): it ran
    /// no removing or insertion steps, so `owners` may be out of tree order
    /// until `orderOwners` sorts it - once, at the next read of the list.
    /// A byte of the tail padding, as the two above.
    owners_unordered: bool = false,

    /// What `rare` holds.
    pub const Rare = struct {
        /// Moves at every build of the active sheets that keeps the
        /// generation (a change scoped to some styles, `ensureActive`): with
        /// the generation it keys what holds a rule by address - the
        /// matched-properties cache's entries, a CSS animation's keyframes
        /// (`rulesEpoch`) - so none outlives the rule block it names.
        rules_epoch: u64 = 0,
        /// The document's face set: each unconditional @font-face of the
        /// active sheets by key (`faceKey`: family, src and every
        /// descriptor, with the base URL its src resolves against), with how
        /// many sheets carry it - so a shadow tree's sheet that adds or
        /// removes a copy of a face the document keeps is a change of that
        /// tree alone ([ruling load119-27]). Keys owned; counted again at
        /// every build that moves the generation (`recountFaces`).
        face_counts: std.StringHashMapUnmanaged(u32) = .empty,
        face_counts_valid: bool = false,
        /// CSSOM View 4.2: the MediaQueryList objects whose document this
        /// is, in the order they were created - raw back links each list
        /// removes in its own teardown, the generation a teardown net. The
        /// engine never keeps a list alive.
        media_query_lists: std.ArrayList(Owner) = .empty,
        /// Shadow roots whose adoptedStyleSheets were set (a shadow tree with
        /// no style element is a scope only through them): raw back links
        /// with their generation, never holds.
        adopting_roots: std.ArrayList(Owner) = .empty,
        /// CSSOM 6.2's preferred CSS style sheet set name once something
        /// changed it - HTML's default-style pragma - owned. Null until then:
        /// it is the first titled persistent sheet's title (buildActive).
        /// CSSOM's "last CSS style sheet set name" has no field: nothing
        /// selects a set (selectedStyleSheetSet left CSSOM), so it stays null.
        preferred_set_name: ?[]u8 = null,
        /// Values 5 §9.4: one document mapping, allocated only when a
        /// non-fixed random value is computed. The seed owns no handles.
        random_seed: ?[32]u8 = null,
        /// The environment revision the cached styles were computed with
        /// (hooks.environmentRevision; 0 until a provider reports one).
        environment_revision: u64 = 0,
        /// The last observed Document-owned top-layer entry revision.
        top_layer_revision: u64 = 0,
        /// The last observed revision of :focus-visible's inputs
        /// (`observeFocusVisible`).
        focus_visible_revision: u64 = 0,
        /// Whether this document has a fullscreen element, as of the
        /// top-layer revision `fullscreen_revision`: Fullscreen 5.2's
        /// user-agent sheet is matched only then (`observeFullscreen`).
        fullscreen_rules: bool = false,
        fullscreen_revision: u64 = 0,
        /// Used style resources, absent on documents with no resource
        /// values. Kept out of the embedded StyleEngine's size class.
        resources: ?*resource_loading.State = null,
        /// HTML's completed image cache is independent of CSS interest:
        /// making it never schedules a style walk or a rendering turn.
        images: ?*available_images.Cache = null,
        /// Properties and Values §2.1: document registrations, allocated only
        /// when a script or an active document stylesheet registers a name.
        property_registry: ?*css.property_registry.Registry = null,
        property_registry_generation: ?u64 = null,
        /// The registrations as the cascade reads them, each initial value
        /// computed once (css.registered_properties; lane vars1b2), for the
        /// registry version and viewport in `registered_key`. One reference
        /// held; every style computed with it holds its own.
        registered: ?*css.registered_properties.Snapshot = null,
        registered_key: RegisteredKey = .{},
        /// CSS Transitions and CSS Animations from style: whether the
        /// document declares any, and what its last step-16 style update saw
        /// (`AnimationGate`).
        animations: AnimationGate = .{},
        /// SVG 2 §6.6: the presentation-attribute hints elements with equal
        /// presentation attributes share (svg_hints.Cache; Blink's
        /// PresentationAttributeCache). Made at the first SVG hint.
        svg_hints: ?*svg_hints.Cache = null,
        /// Moves whenever a slot's assigned nodes change (DOM "assign
        /// slottables"): part of each cached style's key, since a slotted
        /// element inherits from its slot. 1 while the engine has no Rare
        /// (StyleEngine.slotVersion).
        slot_version: u64 = 1,
        /// CSS View Transitions 1 §7.1.1: the document's view transition
        /// state (dom.view_transitions) and its "dynamic view transition
        /// style sheet", a user-agent origin sheet after the global one
        /// (html.css's View Transitions section), matched for pseudo-elements
        /// only (`collectMatched`). Null while no transition wrote rules.
        view_transitions: @import("../view_transitions.zig").DocumentState = .{},
        view_transition_sheet: ?*Contents = null,
        /// The style invalidation's state (invalidation.zig).
        invalidation: InvalidationState = .{},
        /// The document's inspector style sheet (Blink's StyleEngine::
        /// CreateInspectorStyleSheet, inspector_style_sheet_): an author
        /// sheet DevTools' CSS.createStyleSheet made, after every other
        /// sheet of the document. Held; null until DevTools makes one.
        inspector_sheet: ?*SheetRecord = null,
        /// Debug builds (GitHub #119, [ruling load119-12]): the steps the
        /// sheet owners' tree-order bookkeeping took - each comparison and
        /// each sibling link it walked - while this Rare exists. A test
        /// reads it (tests/html/load119_owner_order_test.zig).
        tree_order_steps: usize = 0,
        /// Debug builds (GitHub #119, [ruling load119-17]): the elements the
        /// step-16 update has walked (`UpdateWalk.update`) while this Rare
        /// exists. A test reads it (tests/html/load119_kept_serial_read_test.zig).
        update_walk_visits: usize = 0,
        /// Debug builds (GitHub #119, [ruling load119-34] (iv)): the
        /// candidate rules the update walk's ancestor filter rejected
        /// (matchContents) while this Rare exists. A test reads it
        /// (tests/html/load119_ancestor_filter_walk_test.zig).
        ancestor_filter_rejections: usize = 0,
        /// Debug builds (GitHub #119, [ruling load119-42]): the elements
        /// the update walks' ancestor filters pushed while this Rare
        /// exists. A test reads it
        /// (tests/html/load119_ancestor_filter_walk_test.zig).
        ancestor_filter_pushes: usize = 0,
        /// GitHub #597: the reader every style read of this document goes
        /// through while a whole-tree walk holds it open
        /// (TreeStyleReader.open), and how many scopes are open: a walk that
        /// starts inside another's extent shares the outer reader, and only
        /// the last close clears it. In Rare, not in the engine: the engine
        /// is embedded in Document's state at its size class's edge
        /// (tests/dom/style_engine_size_test.zig).
        tree_reader: ?*TreeStyleReader = null,
        tree_reads: u32 = 0,
        /// Debug builds (GitHub #557): the checks of the active sheets
        /// (`ensureActive`) while this Rare exists. A test reads it
        /// (tests/html/mdperf1_dump_style_filter_test.zig): a dump's reader
        /// checks once, not once per read.
        active_checks: usize = 0,
        /// Debug builds (GitHub #597): the style reads (`resolvedStyleWith`)
        /// while this Rare exists. A test reads it
        /// (tests/devtools/treeread1_reader_style_test.zig): a walk's reads
        /// walk one lineage entry or two each, whatever their number.
        style_reads: usize = 0,
        /// Debug builds (GitHub #557): the flat-tree lineage entries the
        /// reads walked (`resolvedStyleWith`) while this Rare exists. A test
        /// reads it: a dump's reader walks each read from the nearest
        /// ancestor it read.
        lineage_entries: usize = 0,
        /// Debug builds (GitHub #436): the freshness checks of the active
        /// sheets that compared each sheet's contents version
        /// (`contentsFresh`), while this Rare exists. A test reads it
        /// (tests/html/load119_sheet_checks_test.zig).
        freshness_walks: usize = 0,
        /// Debug builds (GitHub #436): the registry lookups that read the
        /// active sheets' @property rules (`propertyRegistry`), while this
        /// Rare exists. A test reads it
        /// (tests/html/load119_sheet_checks_test.zig).
        property_rule_scans: usize = 0,
        /// Debug builds (GitHub #586): the reads' setups (`prepare`: the
        /// active sheets, the color schemes, the singletons, the key and the
        /// registered properties) while this Rare exists. A test reads it
        /// (tests/html/inv1_read_context_test.zig): an update, or a layout
        /// pass, prepares its reads once.
        prepares: usize = 0,
        /// Debug builds (GitHub #586): the TreeStyleReader scopes opened
        /// (`TreeStyleReader.open`) while this Rare exists. A test reads it:
        /// a geometry read with nothing to lay out opens none.
        reader_opens: usize = 0,
        /// GitHub #622: the :has() results of the style update or the
        /// TreeStyleReader scopes open on this document (both open and
        /// close it), which style matching reads through each read's
        /// Resolution.has_cache.
        has_cache: selector_matching.HasCache = .{},

        fn deinit(self: *Rare, allocator: Allocator) void {
            self.has_cache.deinit();
            self.invalidation.dropFeatures(allocator);
            // Hints its elements still hold live on, uncached.
            if (self.svg_hints) |cache| cache.destroy();
            if (self.resources) |resources| resources.destroy();
            if (self.images) |images| {
                images.deinit();
                allocator.destroy(images);
            }
            if (self.property_registry) |registry| {
                registry.deinit();
                allocator.destroy(registry);
            }
            if (self.registered) |snapshot| snapshot.release();
            self.view_transitions.deinit(allocator);
            if (self.view_transition_sheet) |contents| contents.destroy();
            self.media_query_lists.deinit(allocator);
            self.adopting_roots.deinit(allocator);
            clearFaceCounts(&self.face_counts, allocator);
            self.face_counts.deinit(allocator);
            if (self.preferred_set_name) |name| allocator.free(name);
            if (self.inspector_sheet) |record| record.unref();
        }
    };

    /// What the style invalidation keeps per document (invalidation.zig).
    pub const InvalidationState = struct {
        /// How many of the document's DOM tree version moves were changes
        /// the invalidation handled - their stale styles invalidated one by
        /// one - which the style tree version leaves out
        /// (`styleTreeVersion`).
        handled: u64 = 0,
        /// A handled change invalidated a style since the last step-16
        /// update: the next one walks the marked paths
        /// (`recalculateStyles`).
        pending: bool = false,
        /// How many dynamic state changes (`stateChangeHandled`) the
        /// invalidation handled: they move no tree version and no
        /// generation, so the layout input revision reads this count
        /// (`dynamicStateChanges`; dom.layout_source).
        state_changes: u64 = 0,
        /// The names the active sheets' selectors reach other elements
        /// through; built when first asked, dropped with the active sheets.
        features: ?*invalidation.Features = null,

        fn dropFeatures(self: *InvalidationState, allocator: Allocator) void {
            const features = self.features orelse return;
            features.deinit();
            allocator.destroy(features);
            self.features = null;
        }
    };

    /// The style tree version every cached style of `document` is keyed on
    /// (element_style.Key): its DOM tree version (refcount.treeVersion),
    /// which every mutation moves, less the moves of the changes the style
    /// invalidation handled by invalidating what they reach
    /// (invalidation.zig). Every other mutation still makes every style of
    /// the document stale.
    pub fn styleTreeVersion(self: *const StyleEngine, document: *runtime.Instance) u64 {
        return self.styleTreeVersionFrom(refcount.treeVersion(document) orelse 0);
    }

    /// `styleTreeVersion` from a DOM tree version the caller read already
    /// (dom.layout_source.revision: one lookup of the document's counts a
    /// geometry read, not two).
    pub fn styleTreeVersionFrom(self: *const StyleEngine, tree_version: u64) u64 {
        const handled: u64 = if (self.rare) |rare| rare.invalidation.handled else 0;
        return tree_version -% handled;
    }

    /// Whether a style of this document has been read: before, none is
    /// cached.
    pub fn hasActiveSheets(self: *const StyleEngine) bool {
        return self.active != null;
    }

    /// A change the style invalidation handled (invalidation.zig): its tree
    /// version move leaves the style tree version, and the next step-16
    /// update walks the marked paths. Unrecorded when the record cannot be
    /// made: the move stands.
    pub fn domChangeHandled(self: *StyleEngine) void {
        const rare = self.ensureRare() catch return;
        rare.invalidation.handled +%= 1;
        rare.invalidation.pending = true;
    }

    /// The names the active sheets' selectors - the user agent's, the
    /// document's and its shadow trees' - reach other elements through
    /// (invalidation.Features), built at the first change after the active
    /// sheets were; null with no active sheets.
    pub fn invalidationFeatures(self: *StyleEngine) Error!?*const invalidation.Features {
        const rare = try self.ensureRare();
        if (rare.invalidation.features) |features| return features;
        const active = if (self.active) |*a| a else return null;
        // A stale view of the sheets - one removed or edited since it was
        // built, its old contents freed - is never read (ensureActive's own
        // test): the next read rebuilds it and moves the generation, so until
        // then every change is the whole document's.
        if (active.sheets_version != self.sheets_version or !self.contentsFresh(active)) return null;
        const features = try self.allocator.create(invalidation.Features);
        features.* = .{ .allocator = self.allocator };
        errdefer {
            features.deinit();
            self.allocator.destroy(features);
        }
        // The user agent's sheets. The dynamic view transition sheet styles
        // the document element's ::view-transition-* pseudo-elements by
        // view-transition-name and view-transition-class, no attribute.
        if (ua_sheet.get()) |ua| for ([_]*Contents{ ua.rules, ua.hints, ua.quirks, ua.fullscreen }) |contents| {
            try features.addContents(contents);
        };
        for (active.sheets.items) |s| try features.addContents(s.contents);
        for (active.scopes.items) |scope| for (scope.sheets.items) |s| try features.addContents(s.contents);
        rare.invalidation.features = features;
        return features;
    }

    pub fn init(allocator: Allocator) StyleEngine {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *StyleEngine) void {
        // The cache's holders first: they hold values only, never the sheets
        // or anything else this engine owns.
        if (self.matched_properties) |cache| cache.destroy();
        self.matched_properties = null;
        if (self.active) |*a| a.deinit(self.allocator);
        self.active = null;
        self.owners.deinit(self.allocator);
        if (self.rare) |rare| {
            rare.deinit(self.allocator);
            self.allocator.destroy(rare);
            self.rare = null;
        }
    }

    /// Whether the registered `owner` precedes `node`. `addOwner` drops the
    /// dead ones before an insertion; one that is not connected (between its
    /// removal and its removing steps) has no place: it counts as before.
    fn ownerPrecedes(owner: Owner, node: *NodeBase, steps: ?*usize) bool {
        if (!owner.live()) return true;
        const owner_node = instance_bridge.getNodeBase(owner.element) orelse return true;
        if (!owner_node.is_connected) return true;
        return precedes(owner_node, node, steps);
    }

    /// Where the tree-order bookkeeping counts its steps: the Rare state's
    /// `tree_order_steps`, in Debug builds, when the engine has one.
    fn orderSteps(self: *StyleEngine) ?*usize {
        if (builtin.mode != .debug) return null;
        const rare = self.rare orelse return null;
        return &rare.tree_order_steps;
    }

    /// What keys a hold on a rule by address (the matched-properties
    /// cache's entries, a CSS animation's keyframes): the generation, and the
    /// builds of the active sheets that kept it (Rare.rules_epoch). Both only
    /// grow, so the sum moves whenever either does: every build of the
    /// active sheets moves it, and a rule block freed with its sheet is never
    /// compared with a block that took its address.
    fn rulesEpoch(self: *const StyleEngine) u64 {
        const epoch: u64 = if (self.rare) |rare| rare.rules_epoch else 0;
        return self.generation +% epoch;
    }

    fn ensureRare(self: *StyleEngine) Error!*Rare {
        if (self.rare) |rare| return rare;
        const rare = try self.allocator.create(Rare);
        rare.* = .{};
        self.rare = rare;
        return rare;
    }

    /// The matched-properties cache, made on first use; null when there is
    /// no room for it (every resolution then runs the cascade, unshared).
    fn matchedPropertiesCache(self: *StyleEngine) ?*matched_properties_cache.MatchedPropertiesCache {
        return self.matched_properties orelse {
            const made = matched_properties_cache.MatchedPropertiesCache.create(self.allocator) catch return null;
            self.matched_properties = made;
            return made;
        };
    }

    /// The slot version every cached style's key carries.
    /// The dynamic state changes the invalidation handled so far (a
    /// :hover, :focus or :checked change that moved no other input): what
    /// a layout's input revision reads beside the tree version and the
    /// generation (dom.layout_source; GitHub #511).
    pub fn dynamicStateChanges(self: *const StyleEngine) u64 {
        const rare = self.rare orelse return 0;
        return rare.invalidation.state_changes;
    }

    pub fn slotVersion(self: *const StyleEngine) u64 {
        const rare = self.rare orelse return 1;
        return rare.slot_version;
    }

    /// A slot's assigned nodes changed and the invalidation could not
    /// reach the nodes they move (slotAssignmentChanged): every cached
    /// style's key moves.
    fn moveSlotVersion(self: *StyleEngine) void {
        const rare = self.ensureRare() catch {
            // No room for the version: the generation, in every cached
            // style's key too, moves instead, so every style - the slotted
            // ones included - is resolved again.
            self.moveGeneration(.slot_fallback);
            return;
        };
        rare.slot_version +%= 1;
    }

    fn ensurePropertyRegistry(self: *StyleEngine) Error!*css.property_registry.Registry {
        const rare = try self.ensureRare();
        if (rare.property_registry) |registry| return registry;
        const registry = try self.allocator.create(css.property_registry.Registry);
        registry.* = .init(self.allocator);
        rare.property_registry = registry;
        return registry;
    }

    /// Refresh before a cascade read. The returned registry is borrowed until
    /// the next sheet/registration change; absent registrations allocate no
    /// rare state. Current browsers ignore registrations from shadow sheets.
    pub fn propertyRegistry(self: *StyleEngine, document: *runtime.Instance) Error!?*const css.property_registry.Registry {
        return self.propertyRegistryOf(try self.ensureActive(document));
    }

    /// `propertyRegistry` for the active sheets the caller has just checked
    /// (`ensureActive`): a read's setup checks them once, not again for its
    /// registrations (`prepare`; GitHub #586).
    fn propertyRegistryOf(self: *StyleEngine, active: *Active) Error!?*const css.property_registry.Registry {
        if (self.rare) |rare| {
            if (rare.property_registry_generation == self.generation) return rare.property_registry;
        }
        // No registration, script's or these sheets': the answer stands
        // until the sheets are built again (GitHub #436). Before, every
        // resolution read every scope's sheets for it.
        if (active.property_rules == false and (self.rare == null or self.rare.?.property_registry == null)) return null;
        if (builtin.mode == .debug) if (self.rare) |rare| {
            rare.property_rule_scans += 1;
        };
        var declared = css.property_registry.Declared.init(self.allocator);
        defer declared.deinit();
        // §2.8: "All registrations, whether they appear in the outermost
        // document or within a shadow tree, interact in a single global
        // registration map for the Document" (css-houdini-drafts#1085,
        // 2023-02; WPT css-properties-values-api/at-property-shadow.html
        // updated to it, wpt#44922). Chrome, Firefox and Safari still read
        // document-scope rules only (csswg-drafts#10541, open; interop#673
        // asks to drop the test), with no engine's stated intent to keep
        // that: golden rule 2, the newer spec. The order across trees is not
        // specified: the shadow trees' rules first, in tree order, then the
        // document's, so a document rule wins over a shadow tree's - the
        // outer context, as normal declarations cascade (Cascade 5 6.1).
        for (active.scopes.items) |*scope| for (scope.sheets.items) |sheet| for (sheet.contents.property_rules.items) |entry| {
            if (sheet.contents.conditionHolds(entry.condition, &active.media))
                try declared.add(entry.rule.data.property);
        };
        // §2.1: the last rule in document stylesheet order wins. Imports are
        // already substituted by ensureActive; layer precedence is irrelevant.
        for (active.sheets.items) |sheet| for (sheet.contents.property_rules.items) |entry| {
            if (sheet.contents.conditionHolds(entry.condition, &active.media))
                try declared.add(entry.rule.data.property);
        };
        active.property_rules = declared.entries.count() != 0;
        const existing = if (self.rare) |rare| rare.property_registry else null;
        if (existing == null and declared.entries.count() == 0) return null;
        const registry = existing orelse try self.ensurePropertyRegistry();
        registry.replaceDeclared(&declared);
        self.rare.?.property_registry_generation = self.generation;
        return registry;
    }

    const RegisteredKey = struct { version: u64 = 0, viewport_width: f64 = 0, viewport_height: f64 = 0 };

    /// The document's registrations for the cascade (Properties and Values
    /// API 1; design: wpt-results/lanes/vars1b2-unit1-c53b90634d/
    /// cascade-design.md section 2): a snapshot with each initial value
    /// computed once, rebuilt only when the registry's version or the
    /// viewport (the one global input of an initial value) moved - Blink's
    /// StyleInitialData, made lazily per document and dropped on
    /// PropertyRegistryChanged. Null when the document registers nothing,
    /// so the cascade's fast path reads no registry at all. Borrowed until
    /// the next style read.
    fn registeredSnapshot(self: *StyleEngine, active: *Active) Error!?*css.registered_properties.Snapshot {
        const media = &active.media;
        const registry = (try self.propertyRegistryOf(active)) orelse return null;
        const rare = self.rare.?;
        if (registry.scripted.entries.count() == 0 and registry.declared.entries.count() == 0) {
            if (rare.registered) |old| old.release();
            rare.registered = null;
            return null;
        }
        const key: RegisteredKey = .{ .version = registry.version, .viewport_width = media.width, .viewport_height = media.height };
        if (rare.registered) |snapshot| if (std.meta.eql(rare.registered_key, key)) return snapshot;
        // §2.1: a script registration wins over a declared one of its name.
        var sources: std.ArrayList(css.registered_properties.Source) = .empty;
        defer sources.deinit(self.allocator);
        for ([_]*const css.property_registry.Declared{ &registry.scripted, &registry.declared }, 0..) |set, n| {
            var it = set.entries.iterator();
            while (it.next()) |entry| {
                const registration = entry.value_ptr.*;
                if (n == 1 and registry.scripted.entries.contains(registration.name)) continue;
                try sources.append(self.allocator, .{
                    .name = registration.name,
                    .syntax_text = registration.syntax_text,
                    .inherits = registration.inherits,
                    .initial_value = if (registration.initial_value) |*value| value else null,
                });
            }
        }
        const snapshot = try css.registered_properties.Snapshot.create(self.allocator, .{ .viewport_width = media.width, .viewport_height = media.height }, sources.items);
        if (rare.registered) |old| old.release();
        rare.registered = snapshot;
        rare.registered_key = key;
        return snapshot;
    }

    /// §4.1: only a successful script registration changes computed style.
    /// All objects/URLs were converted by the caller; this retains no realm.
    pub fn registerProperty(self: *StyleEngine, document: *runtime.Instance, options: css.properties.ParseOptions, definition: css.property_registry.Definition) (Error || error{ SyntaxError, InvalidModificationError })!void {
        std.debug.assert(hooks.engineOf(document) == self);
        const registry = try self.ensurePropertyRegistry();
        try registry.register(options, definition);
        self.moveGeneration(.registered_property);
        if (self.resourceState()) |resources| resources.invalidate();
    }

    /// The document's SVG presentation-attribute hint cache, made on first
    /// use; null when there is no room for it (each hint is then its
    /// element's own).
    pub fn svgHintCache(self: *StyleEngine) ?*svg_hints.Cache {
        const rare = self.ensureRare() catch return null;
        return rare.svg_hints orelse {
            const made = svg_hints.Cache.create(self.allocator) catch return null;
            rare.svg_hints = made;
            return made;
        };
    }

    /// How many hints the document's SVG hint cache holds (0 with none).
    pub fn svgHintCount(self: *const StyleEngine) usize {
        const rare = self.rare orelse return 0;
        const cache = rare.svg_hints orelse return 0;
        return cache.count();
    }

    pub fn resourceState(self: *StyleEngine) ?*resource_loading.State {
        return if (self.rare) |rare| rare.resources else null;
    }

    pub fn availableImages(self: *StyleEngine) ?*available_images.Cache {
        return if (self.rare) |rare| rare.images else null;
    }

    pub fn ensureAvailableImages(self: *StyleEngine) Error!*available_images.Cache {
        const rare = try self.ensureRare();
        if (rare.images) |images| return images;
        const images = try self.allocator.create(available_images.Cache);
        images.* = available_images.Cache.init(self.allocator);
        rare.images = images;
        return images;
    }

    pub fn ensureResourceState(self: *StyleEngine, document: *runtime.Instance) Error!*resource_loading.State {
        const rare = try self.ensureRare();
        if (rare.resources) |resources| return resources;
        const resources = try resource_loading.State.create(self.allocator, document);
        rare.resources = resources;
        return resources;
    }

    /// The shadow root `root` adopted style sheets.
    pub fn addAdoptingRoot(self: *StyleEngine, root: *runtime.Instance) Error!void {
        const rare = try self.ensureRare();
        for (rare.adopting_roots.items) |o| if (o.element == root and o.live()) return;
        try rare.adopting_roots.append(self.allocator, .{ .element = root, .generation = runtime.SlabAllocator.generationOf(root) });
    }

    /// CSSOM 6.2 "change the preferred CSS style sheet set name" with
    /// `name` (HTML 4.2.5.3, the default style state). "1. Let current be
    /// the preferred CSS style sheet set name. 2. Set [it] to name. 3. If
    /// name is not a case-sensitive match for current and last CSS style
    /// sheet set name is null enable a CSS style sheet set with name name":
    /// each titled sheet's actual disabled flag changes synchronously.
    /// StyleSheet.disabled reads the same flag buildActive uses.
    pub fn changePreferredStyleSheetSetName(self: *StyleEngine, name: []const u8) Error!void {
        const rare = try self.ensureRare();
        if (rare.preferred_set_name) |current| {
            if (std.mem.eql(u8, current, name)) return;
        }
        const owned = try self.allocator.dupe(u8, name);
        if (rare.preferred_set_name) |current| self.allocator.free(current);
        rare.preferred_set_name = owned;
        self.enableStyleSheetSet(name);
        self.sheetsChanged();
    }

    /// CSSOM 6.2 "enable a CSS style sheet set", steps 1–2. Untitled
    /// persistent sheets are not in a named set and keep their flags.
    fn enableStyleSheetSet(self: *StyleEngine, name: []const u8) void {
        for (self.owners.items) |owner| {
            if (!owner.live()) continue;
            const record = hooks.sheetOf(owner.element) orelse continue;
            if (record.title.len != 0) record.disabled = !std.mem.eql(u8, record.title, name);
        }
    }

    /// A style read begins. Re-entering one - matching or a hook reaching
    /// computedStyle for the same document while it resolves - would rebuild
    /// the active sheets and replace cached styles under the outer read
    /// (Codex row 61 Q16): a Debug build stops there.
    fn enterResolution(self: *StyleEngine) void {
        if (builtin.mode == .debug and self.resolving) @panic("dom.style.computedStyle re-entered while it resolves the same document");
        self.resolving = true;
    }

    /// A MediaQueryList whose document this is was made (matchMedia).
    pub fn addMediaQueryList(self: *StyleEngine, list: *runtime.Instance) Error!void {
        const rare = try self.ensureRare();
        try rare.media_query_lists.append(self.allocator, .{ .element = list, .generation = runtime.SlabAllocator.generationOf(list) });
    }

    /// The MediaQueryList `list` is going.
    pub fn removeMediaQueryList(self: *StyleEngine, list: *runtime.Instance) void {
        const rare = self.rare orelse return;
        var i: usize = 0;
        while (i < rare.media_query_lists.items.len) {
            const entry = rare.media_query_lists.items[i];
            if (entry.element == list or !entry.live()) {
                _ = rare.media_query_lists.orderedRemove(i);
                continue;
            }
            i += 1;
        }
    }

    /// `element` (a style or link element of this document) may own a
    /// sheet. Idempotent.
    pub fn addOwner(self: *StyleEngine, element: *runtime.Instance) Error!void {
        if (hooks.sheetOf(element)) |record| {
            resource_loading.sheetChanged(record);
            animationsSheetChanged(record);
        }
        // Registered already: taken out and put back, in case it moved.
        var i: usize = 0;
        while (i < self.owners.items.len) {
            const o = self.owners.items[i];
            if (o.element == element or !o.live()) {
                _ = self.owners.orderedRemove(i);
                continue;
            }
            i += 1;
        }
        try self.insertOwner(.{ .element = element, .generation = runtime.SlabAllocator.generationOf(element) });
        self.sheetsChanged();
        // CSSOM 6.2 "add a CSS style sheet", steps 3–6. Registration
        // order establishes the preferred name; cascade order remains tree
        // order. Removing the first sheet never selects a different name.
        const record = hooks.sheetOf(element) orelse return;
        if (record.disabled) return;
        const preferred = if (self.rare) |rare| rare.preferred_set_name orelse "" else "";
        if (record.title.len != 0 and !record.alternate and preferred.len == 0)
            try self.changePreferredStyleSheetSetName(record.title);
        const current = if (self.rare) |rare| rare.preferred_set_name orelse "" else "";
        record.disabled = record.title.len != 0 and !std.mem.eql(u8, record.title, current);
    }

    /// `element` no longer owns a sheet in this document.
    pub fn removeOwner(self: *StyleEngine, element: *runtime.Instance) void {
        var i: usize = 0;
        while (i < self.owners.items.len) {
            const o = self.owners.items[i];
            if (o.element == element or !o.live()) {
                _ = self.owners.orderedRemove(i);
                continue;
            }
            i += 1;
        }
        self.sheetsChanged();
    }

    /// The final sweep's exit for `element`, a sheet owner of this document
    /// that no deinit reached (an orphan held past every realm's end, GH
    /// #414): its entry goes, and any dead one, as `removeOwner` drops them -
    /// and nothing else. No `sheetsChanged`: its resource invalidation reads
    /// the document's realm (document_activity), which a Browser's end has
    /// freed. The sheets will never be read again; the engine ends with its
    /// document's sweep. Reads only `owners` and the entries' slab stamps.
    pub fn ownerSwept(self: *StyleEngine, element: *runtime.Instance) void {
        var i: usize = 0;
        while (i < self.owners.items.len) {
            const o = self.owners.items[i];
            if (o.element == element or !o.live()) {
                _ = self.owners.orderedRemove(i);
                continue;
            }
            i += 1;
        }
    }

    /// `owner` into `owners` at its place in shadow-including tree order, so
    /// collecting the active sheets sorts nothing (GitHub #119, [ruling
    /// load119-12]): sorting every owner at each rebuild was 10-12% of
    /// techcrunch.com's window agent before load. Blink keeps its style
    /// sheet candidates the same way - StyleEngine's TreeOrderedList (third_
    /// party/blink/renderer/core/dom/tree_ordered_list.h, TreeOrderedList::
    /// Add, read for the design: it walks back from the end comparing
    /// document positions, shadow trees as composed). Here the end is tried
    /// first - a parser's sheets and appended ones follow the last owner -
    /// and any other place is found by a binary search, each comparison
    /// costing the distance between two nodes (`precedes`), so a sheet a
    /// script puts at the front of n siblings costs O(n) steps, not the
    /// O(n) comparisons of a walk back from the end.
    fn insertOwner(self: *StyleEngine, owner: Owner) Error!void {
        self.orderOwners();
        const node = instance_bridge.getNodeBase(owner.element) orelse return self.owners.append(self.allocator, owner);
        const steps = self.orderSteps();
        const items = self.owners.items;
        if (items.len == 0 or ownerPrecedes(items[items.len - 1], node, steps)) return self.owners.append(self.allocator, owner);
        // items[hi] does not precede `node`; every item before lo does.
        var lo: usize = 0;
        var hi: usize = items.len - 1;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            if (ownerPrecedes(items[mid], node, steps)) lo = mid + 1 else hi = mid;
        }
        try self.owners.insert(self.allocator, lo, owner);
    }

    /// A registered owner was moved by DOM "move" (`movingSteps`): the
    /// list is put back in tree order at its next read, and the active
    /// sheets are rebuilt.
    fn ownerMoved(self: *StyleEngine) void {
        self.owners_unordered = true;
        self.sheetsChanged();
    }

    /// `owners` back in tree order after a move (`ownerMoved`): one stable
    /// sort, the dead entries dropped and the unconnected ones last. Blink
    /// takes a moved candidate out of its TreeOrderedList and adds it back
    /// (HTMLLinkElement::RemovedFrom and InsertedInto during an atomic move);
    /// a moved subtree's owners move together here, so they are placed once
    /// for all, after the move.
    fn orderOwners(self: *StyleEngine) void {
        if (!self.owners_unordered) return;
        self.owners_unordered = false;
        var i: usize = 0;
        while (i < self.owners.items.len) {
            if (!self.owners.items[i].live()) {
                _ = self.owners.orderedRemove(i);
                continue;
            }
            i += 1;
        }
        std.mem.sort(Owner, self.owners.items, self.orderSteps(), struct {
            fn lessThan(steps: ?*usize, a: Owner, b: Owner) bool {
                const na = instance_bridge.getNodeBase(a.element) orelse return false;
                const nb = instance_bridge.getNodeBase(b.element) orelse return false;
                if (na.is_connected != nb.is_connected) return na.is_connected;
                if (!na.is_connected) return false;
                return precedes(na, nb, steps);
            }
        }.lessThan);
    }

    /// HTML 4.2.5.1's re-run trigger for the page's supported color schemes
    /// (HTMLMetaElement's own steps call it): the next style read finds
    /// them again.
    pub fn pageColorSchemesChanged(self: *StyleEngine) void {
        self.page_color_schemes_dirty = true;
    }

    /// CSS Environment Variables 1: the document's environment variables
    /// changed (a safe-area inset, say): every cached style is recomputed on
    /// its next read - the generation each one's key carries moves, as a
    /// media change makes it move; no sheet is rebuilt.
    pub fn environmentChanged(self: *StyleEngine) void {
        self.moveGeneration(.environment);
    }

    /// Every cached style of the document is keyed again: the generation
    /// each one's key carries moves - the one place it does - and, when the
    /// document has its rare state, `cause` is recorded for the next full
    /// update's count (GitHub #427, update_counts.zig; a test pins this as
    /// the only move).
    fn moveGeneration(self: *StyleEngine, cause: update_counts.GenerationCause) void {
        self.generation +%= 1;
        const rare = self.rare orelse return;
        rare.animations.generation_causes.insert(cause);
        if (rare.animations.trace) update_counts.traceGeneration(@intFromPtr(self), cause);
    }

    /// env() values are PULLED like media values: each style read compares
    /// the document's environment revision with the one its cached styles
    /// were computed with, and a moved revision invalidates them all (0: no
    /// provider, never invalidates; the last revision lives in Rare, so the
    /// embedded engine keeps its size).
    pub fn observeEnvironment(self: *StyleEngine, revision: u64) Error!void {
        const seen: u64 = if (self.rare) |r| r.environment_revision else 0;
        if (revision == seen) return;
        (try self.ensureRare()).environment_revision = revision;
        self.moveGeneration(.environment);
    }

    /// Selectors 4 section 9: top-layer membership changes ancestor state
    /// matching even when the focused/hovered/active element is unchanged.
    /// Pull its revision like environment variables; absent state stays 0
    /// and allocates no Rare data. No mutation path enters style resolution.
    pub fn observeTopLayer(self: *StyleEngine, revision: u64) Error!void {
        const seen: u64 = if (self.rare) |r| r.top_layer_revision else 0;
        if (revision == seen) return;
        (try self.ensureRare()).top_layer_revision = revision;
        self.moveGeneration(.top_layer);
    }

    /// Selectors 4 9.4: :focus-visible reads the user agent's heuristic - the
    /// last input modality, what a focus() call's focusVisible decided, and
    /// whether the element takes text input (designMode included) - none of
    /// which moves the tree version, and the focused element itself is in
    /// every key already (`singletonKey`). Its inputs' revision
    /// (dom.focus_matching.focusVisibleRevision) is pulled like the top
    /// layer's, and a moved revision recomputes every style - Blink likewise
    /// invalidates a focused element's style when its :focus-visible state
    /// changes rather than resolving it on every read - so a focused
    /// element's style is cached like any other. Before, matching marked it volatile, which made every style
    /// read inside a focused editing host resolve again (lane tpc).
    pub fn observeFocusVisible(self: *StyleEngine, revision: u64) Error!void {
        const seen: u64 = if (self.rare) |r| r.focus_visible_revision else 0;
        if (revision == seen) return;
        (try self.ensureRare()).focus_visible_revision = revision;
        self.moveGeneration(.focus_visible);
    }

    /// Fullscreen 5.2's user-agent rules (ua_sheet's fullscreen sheet) are
    /// matched only while this document has a fullscreen element, as Blink
    /// adds its fullscreen sheet only once an element goes fullscreen
    /// (CSSDefaultStyleSheets::EnsureDefaultStyleSheetForFullscreen) and
    /// WebKit adds its own on demand: in the main sheet the universal
    /// :not(:root):fullscreen rule cost every element's resolution (lane
    /// ifr1's cost window: style1's flush bench +4.8% instructions per
    /// resolution). Re-read only when the top-layer revision moved - which
    /// recomputes every style (observeTopLayer) - so a resolution pays one
    /// bool. The document's own top layer: a frame's fullscreen element turns
    /// on its document's sheet, and its container in the parent turns on the
    /// parent's.
    fn observeFullscreen(self: *StyleEngine, document: *runtime.Instance) void {
        const rare = self.rare orelse return;
        if (rare.fullscreen_revision == rare.top_layer_revision) return;
        rare.fullscreen_revision = rare.top_layer_revision;
        const state = (@import("../top_layer.zig").ofDocument(document, false) catch null) orelse {
            rare.fullscreen_rules = false;
            return;
        };
        rare.fullscreen_rules = state.fullscreenElement() != null;
    }

    /// The document's inspector style sheet (Blink's StyleEngine::
    /// CreateInspectorStyleSheet): made now - empty, owned by the document -
    /// if it has none, and returned borrowed. DevTools' CSS.createStyleSheet.
    /// `force` makes a new one in its place, as Blink's does every time it
    /// is called (the old one leaves the active sheets).
    pub fn inspectorSheet(self: *StyleEngine, document: *runtime.Instance, force: bool) Error!*SheetRecord {
        const rare = try self.ensureRare();
        if (!force) if (rare.inspector_sheet) |record| return record;
        const record = try SheetRecord.create(self.allocator, "", .{ .owner_node = null });
        record.inspector_document = document;
        if (rare.inspector_sheet) |old| old.unref();
        rare.inspector_sheet = record;
        self.sheetsChanged();
        return record;
    }

    /// The document's inspector style sheet, if DevTools made one.
    pub fn existingInspectorSheet(self: *const StyleEngine) ?*SheetRecord {
        const rare = self.rare orelse return null;
        return rare.inspector_sheet;
    }

    /// A sheet of this document was made, removed or changed one of its
    /// flags: the active sheets are rebuilt when style is next read.
    pub fn sheetsChanged(self: *StyleEngine) void {
        self.sheets_version +%= 1;
        if (self.resourceState()) |resources| resources.invalidate();
    }

    /// An SVG animation's override style changed as its timeline moved
    /// (dom.smil.document_animations): no DOM mutation moved the tree
    /// version, so every cached style is keyed again on the generation.
    pub fn animatedOverrideStyleChanged(self: *StyleEngine) void {
        self.moveGeneration(.svg_animation);
    }

    /// An element's dynamic pseudo-class state changed without a DOM tree
    /// mutation (Blink Element::PseudoStateChanged / WebKit
    /// Element::invalidateStyleForSubtree / Gecko Element::UpdateState,
    /// adapted to Crane's pull-based generation model): form controls
    /// (checked/indeterminate/selected/value/validity/user-validity/picker),
    /// custom elements (:defined, :state()), and media playback/mute state.
    ///
    /// Fast path: disconnected elements and documents that have never read
    /// style (`active == null`) pay nothing. Otherwise bumps `generation`
    /// so cached styles recompute on next read, and wakes the rendering loop
    /// if the document declares CSS transitions or animations.
    pub fn notifyDynamicStateChanged(self: *StyleEngine, document: *runtime.Instance) void {
        if (self.active == null) return;
        self.moveGeneration(.dynamic_state);
        if (self.declaresAnimations()) @import("../update_the_rendering.zig").requestFrame(document);
    }

    /// A dynamic state change the style invalidation handled
    /// (invalidation.stateChanged): no DOM mutation moved the tree version
    /// and the generation stays, so the next step-16 update walks the marked
    /// paths; the rendering loop wakes as for notifyDynamicStateChanged.
    pub fn stateChangeHandled(self: *StyleEngine, document: *runtime.Instance) void {
        if (self.active == null) return;
        const rare = self.ensureRare() catch return self.notifyDynamicStateChanged(document);
        rare.invalidation.pending = true;
        rare.invalidation.state_changes +%= 1;
        if (self.declaresAnimations()) @import("../update_the_rendering.zig").requestFrame(document);
    }

    /// Whether `active`'s sheets are the ones it was built from, the
    /// sheets version already found unmoved. When every sheet reports its
    /// changes here (`Active.reported`) that is the answer, O(1), as
    /// Blink's CSSStyleSheet::DidMutate marks its tree scope's active style
    /// dirty (StyleEngine::SetNeedsActiveStyleUpdate) and the update reads
    /// that one flag, never the sheets (core/css/css_style_sheet.cc,
    /// style_engine.cc; read for the design). Otherwise each sheet's
    /// contents version is compared with the one the build saw: a stale
    /// view's contents are freed, so this check is what keeps them unread.
    /// Debug builds compare them on the O(1) path too (GitHub #436).
    fn contentsFresh(self: *StyleEngine, active: *const Active) bool {
        if (active.reported) {
            if (builtin.mode == .debug) invariant.assert(active.contentsCurrent(), @src());
            return true;
        }
        if (builtin.mode == .debug) if (self.rare) |rare| {
            rare.freshness_walks += 1;
        };
        return active.contentsCurrent();
    }

    /// Whether a change to each sheet `active` was built from reaches this
    /// engine (`sheetDocument` is `document`).
    fn sheetsReportHere(document: *runtime.Instance, active: *const Active) bool {
        for (active.sheets.items) |s| if (sheetDocument(s.record) != document) return false;
        for (active.scopes.items) |scope| for (scope.sheets.items) |s| if (sheetDocument(s.record) != document) return false;
        for (active.watched.items) |w| if (sheetDocument(w.record) != document) return false;
        return true;
    }

    /// The active sheets, rebuilt first if anything they depend on moved.
    fn ensureActive(self: *StyleEngine, document: *runtime.Instance) Error!*Active {
        if (builtin.mode == .debug) if (self.rare) |rare| {
            rare.active_checks += 1;
        };
        try self.observeEnvironment(hooks.environmentRevision(document));
        try self.observeTopLayer(@import("../top_layer.zig").revisionOf(document));
        try self.observeFocusVisible(@import("../focus_matching.zig").focusVisibleRevision(document));
        self.observeFullscreen(document);
        const media = hooks.mediaValues(document);
        const quirks = isQuirks(document);
        // The previous build, held until the new one is compared with it: a
        // change scoped to some styles keeps the generation (scopedRebuild).
        var previous: ?Active = null;
        defer if (previous) |*p| p.deinit(self.allocator);
        if (self.active) |*a| {
            if (a.sheets_version == self.sheets_version and a.quirks == quirks and a.media.eql(media) and self.contentsFresh(a)) return a;
            previous = a.*;
            self.active = null;
        }
        // The invalidation's names were the old sheets'.
        if (self.rare) |rare| rare.invalidation.dropFeatures(self.allocator);
        var built: Active = .{ .sheets_version = self.sheets_version, .media = media, .quirks = quirks };
        errdefer built.deinit(self.allocator);
        try self.buildActive(document, &built);
        self.active = built;
        const scoped = if (previous) |*p| self.scopedRebuild(document, p, &self.active.?) else false;
        // From here a style of the document can be cached: the mutation
        // hooks' cheap test (NodeBase.DocumentBits.styles_read).
        if (instance_bridge.getNodeBase(document)) |base| if (base.node_type == NodeBase.DOCUMENT_NODE) {
            base.documentBits().styles_read = true;
        };
        if (!scoped) {
            self.moveGeneration(.sheets_rebuilt);
            self.recountFaces(&self.active.?);
        }
        // The net for sheets that join without addOwner (adopted and
        // constructed sheets): an active sheet that declares a transition or
        // an animation opens the gate.
        if (!self.declaresAnimations()) if (activeDeclaresAnimations(&self.active.?)) self.noteAnimationDeclaration(document);
        return &self.active.?;
    }

    /// Whether this document declares CSS transitions or CSS animations
    /// (`AnimationGate`).
    fn declaresAnimations(self: *const StyleEngine) bool {
        const rare = self.rare orelse return false;
        return rare.animations.declares;
    }

    /// A transition or animation declaration reached this document: from now on its
    /// rendering opportunities update its style, and its mutations ask for
    /// one (dom.update_the_rendering's watch).
    fn noteAnimationDeclaration(self: *StyleEngine, document: *runtime.Instance) void {
        const rare = self.ensureRare() catch return;
        if (rare.animations.declares) return;
        rare.animations.declares = true;
        // From here its style updates run (`recalculate`): its Browser's
        // trace switch, read once (update_counts.UpdateTrace).
        rare.animations.trace = update_counts.traceEnabled(document);
        @import("../update_the_rendering.zig").watchStyle(document);
    }

    /// CSSOM 6.2's final CSS style sheets of the document, enabled and
    /// matching.
    /// A build of the active sheets that changed only some styles' rules
    /// (ensureActive, `old` the previous build, `new` this one): the shadow
    /// trees whose sheets changed and the document tree's elements a
    /// document sheet's added or removed rules name are invalidated
    /// (invalidation.invalidateShadowScope, invalidateRuleSubjects) and the
    /// generation stays, as Blink's StyleEngine::
    /// UpdateActiveStyleSheetsInShadow applies a shadow tree's changed rule
    /// sets to that tree scope and StyleEngine::InvalidateForRuleSetChanges
    /// a document's by their features (core/css/style_engine.cc; read for
    /// the design). The rules epoch moves either way (rulesEpoch), so no
    /// matched-properties entry or CSS animation outlives a freed rule block.
    /// False - the generation moves, every cached style is keyed again - for
    /// a change of the media environment or quirks mode, a sheet edited in
    /// place, a change of the document's layer order, an added or removed
    /// sheet with a global rule (@property, @keyframes and the rest:
    /// `localRules`; @font-face in a shadow tree only when the document's face
    /// set changes, [ruling load119-27]) or with rules a subject cannot name, or a
    /// mark that cannot be made ([ruling load119-26]).
    fn scopedRebuild(self: *StyleEngine, document: *runtime.Instance, old: *const Active, new: *const Active) bool {
        if (!old.media.eql(new.media) or old.quirks != new.quirks) return false;
        const rare = self.ensureRare() catch return false;
        var changed: std.ArrayList(*const Contents) = .empty;
        defer changed.deinit(self.allocator);
        if (!sameSheets(old.sheets.items, new.sheets.items)) {
            if (!self.sheetDiff(old.sheets.items, new.sheets.items, &changed, null)) return false;
        }
        var roots: std.ArrayList(*NodeBase) = .empty;
        defer roots.deinit(self.allocator);
        var scope_changes: std.ArrayList(*const Contents) = .empty;
        defer scope_changes.deinit(self.allocator);
        var faces: FaceDelta = .{};
        defer faces.deinit(self.allocator);
        for (old.scopes.items) |*scope| {
            if (scopeIn(new, scope.root)) |after| {
                if (sameSheets(scope.sheets.items, after.sheets.items)) continue;
                if (!self.sheetDiff(scope.sheets.items, after.sheets.items, &scope_changes, &faces)) return false;
                roots.append(self.allocator, after.root) catch return false;
                continue;
            }
            // Its sheets went away: the tree, when it is still there.
            if (!self.sheetDiff(scope.sheets.items, &.{}, &scope_changes, &faces)) return false;
            const ref = scope.ref orelse return false;
            const root = ref.get() orelse continue;
            if (!root.is_connected and !hostConnected(root)) continue;
            roots.append(self.allocator, root) catch return false;
        }
        for (new.scopes.items) |*scope| {
            if (scopeIn(old, scope.root) != null) continue;
            if (!self.sheetDiff(&.{}, scope.sheets.items, &scope_changes, &faces)) return false;
            roots.append(self.allocator, scope.root) catch return false;
        }
        // A face the document gains or loses: every style (Blink's
        // StyleEngine::FontsNeedUpdate marks every element for recalc when
        // its fonts change, core/css/style_engine.cc).
        var net = faces.net(self.allocator) catch return false;
        defer net.deinit(self.allocator);
        if (net.count() != 0 and !rare.face_counts_valid) countActiveFaces(rare, self.allocator, old);
        if (!faceSetStays(rare, &net)) return false;
        const document_node = instance_bridge.getNodeBase(document) orelse return false;
        if (changed.items.len != 0 and !invalidation.invalidateRuleSubjects(self.allocator, document_node, changed.items)) return false;
        for (roots.items) |root| if (!invalidation.invalidateShadowScope(root)) return false;
        applyFaceNet(rare, &net);
        rare.rules_epoch +%= 1;
        rare.invalidation.pending = true;
        // The last step-16 update's styles stand under the new sheets but for
        // the marks, which the next update walks.
        if (rare.animations.updated) |*updated| {
            if (updated.key.generation == self.generation) updated.sheets_version = self.sheets_version;
        }
        return true;
    }

    /// The sheets in `old` and not `new` (removed) and in `new` and not
    /// `old` (added) appended to `changed`; false when the change reaches
    /// every style: a sheet in both whose contents or, in the document tree
    /// (`document_tree`), whose layer order changed, or an added or removed
    /// sheet with a global rule. A removed sheet's contents are read only
    /// while its record still has them (a sheet edited since was rebuilt).
    fn sheetDiff(self: *StyleEngine, old: []const ActiveSheet, new: []const ActiveSheet, changed: *std.ArrayList(*const Contents), faces: ?*FaceDelta) bool {
        const document_tree = faces == null;
        // In the document tree the sheets in both builds keep their order,
        // and none is listed twice (adoptedStyleSheets may list one sheet
        // more than once): otherwise the cascade order of rules no added or
        // removed sheet holds changed.
        if (document_tree) {
            if (hasDuplicateSheet(old) or hasDuplicateSheet(new)) return false;
            var last: ?usize = null;
            for (new) |*after| {
                const index = sheetIndex(old, after.record) orelse continue;
                if (last) |previous_index| if (index < previous_index) return false;
                last = index;
            }
        }
        for (old) |*before| {
            const after = sheetIn(new, before.record) orelse {
                if (before.record.contents_version != before.contents_version) return false;
                if (!self.localRules(before, faces, .removed)) return false;
                changed.append(self.allocator, before.contents) catch return false;
                continue;
            };
            if (after.contents != before.contents or after.contents_version != before.contents_version) return false;
            if (document_tree and (!std.mem.eql(u16, after.layer_order, before.layer_order) or after.import_layer != before.import_layer)) return false;
        }
        for (new) |*after| {
            if (sheetIn(old, after.record) != null) continue;
            if (!self.localRules(after, faces, .added)) return false;
            changed.append(self.allocator, after.contents) catch return false;
        }
        return true;
    }

    /// Whether an added or removed sheet's rules reach no style beyond what
    /// its selectors name: no global rule - or, in a shadow tree (`faces`),
    /// @font-face, its faces noted for the face set's check, and @keyframes.
    fn localRules(self: *StyleEngine, sheet: *const ActiveSheet, faces: ?*FaceDelta, side: FaceDelta.Side) bool {
        const contents = sheet.contents;
        // A shadow tree's @keyframes (`faces` is a shadow tree's) reach only
        // the animation-names declared in that tree, in a tree inside it
        // and in its :host and ::slotted() rules - findKeyframes looks a
        // name up from the declaring tree outward through the hosts - which
        // is what invalidateShadowScope invalidates; a held keyframes rule
        // is keyed on the rules epoch this rebuild moves (GitHub #427,
        // [ruling walk2-4]). The document's own reach every tree's.
        const global_keyframes = faces == null and contents.keyframes_rules.items.len != 0;
        if (contents.property_rules.items.len != 0 or global_keyframes or contents.other_global_rules) return false;
        if (contents.font_rules.items.len == 0) return true;
        const delta = faces orelse return false;
        for (contents.font_rules.items) |entry| {
            const key = (faceKey(self.allocator, sheet.record, entry) catch return false) orelse return false;
            delta.add(self.allocator, side, key) catch {
                self.allocator.free(key);
                return false;
            };
        }
        return true;
    }

    /// The document's face set counted again from `active` (Rare.face_counts),
    /// after a build that moved the generation.
    fn recountFaces(self: *StyleEngine, active: *const Active) void {
        // Never made for it: a document whose style state stays small (the
        // Rare state unmade) is counted when a scoped build first asks.
        const rare = self.rare orelse return;
        countActiveFaces(rare, self.allocator, active);
    }

    /// `active`'s faces counted into `rare.face_counts`, which they replace.
    fn countActiveFaces(rare: *Rare, allocator: Allocator, active: *const Active) void {
        clearFaceCounts(&rare.face_counts, allocator);
        rare.face_counts_valid = false;
        countFaces(&rare.face_counts, allocator, active.sheets.items) catch return;
        for (active.scopes.items) |*scope| countFaces(&rare.face_counts, allocator, scope.sheets.items) catch return;
        rare.face_counts_valid = true;
    }

    fn sheetIndex(sheets: []const ActiveSheet, record: *SheetRecord) ?usize {
        for (sheets, 0..) |*s, i| if (s.record == record) return i;
        return null;
    }

    fn hasDuplicateSheet(sheets: []const ActiveSheet) bool {
        for (sheets, 0..) |*a, i| for (sheets[i + 1 ..]) |*b| if (a.record == b.record) return true;
        return false;
    }

    fn sheetIn(sheets: []const ActiveSheet, record: *SheetRecord) ?*const ActiveSheet {
        for (sheets) |*s| if (s.record == record) return s;
        return null;
    }

    fn scopeIn(active: *const Active, root: *NodeBase) ?*const Scope {
        for (active.scopes.items) |*scope| if (scope.root == root) return scope;
        return null;
    }

    /// Whether two builds' sheet lists are the same sheets, contents and
    /// layer orders, in the same order.
    fn sameSheets(a: []const ActiveSheet, b: []const ActiveSheet) bool {
        if (a.len != b.len) return false;
        for (a, b) |x, y| {
            if (x.record != y.record or x.contents != y.contents or x.contents_version != y.contents_version) return false;
            if (x.import_layer != y.import_layer or !std.mem.eql(u16, x.layer_order, y.layer_order)) return false;
        }
        return true;
    }

    fn buildActive(self: *StyleEngine, document: *runtime.Instance, active: *Active) Error!void {
        // Owners in tree order: `owners` keeps them so (`insertOwner`,
        // `orderOwners` after a move).
        self.orderOwners();
        var owners: std.ArrayList(*runtime.Instance) = .empty;
        defer owners.deinit(self.allocator);
        // A sheet in a shadow tree is that tree's, not the document's.
        var shadow_owners: std.ArrayList(*runtime.Instance) = .empty;
        defer shadow_owners.deinit(self.allocator);
        for (self.owners.items) |o| {
            if (!o.live()) continue;
            const node = instance_bridge.getNodeBase(o.element) orelse continue;
            if (!node.is_connected) continue;
            var root = node;
            while (root.parent_node) |p| root = p;
            if (root.node_type != NodeBase.DOCUMENT_NODE) {
                if (isShadowRoot(root)) try shadow_owners.append(self.allocator, o.element);
                continue;
            }
            try owners.append(self.allocator, o.element);
        }
        if (builtin.mode == .debug) checkTreeOrder(owners.items);
        try self.buildScopes(document, active, shadow_owners.items);

        var layers = LayerTree.init(self.allocator);
        defer layers.deinit();
        var pending: std.ArrayList(Pending) = .empty;
        defer pending.deinit(self.allocator);
        for (owners.items) |owner| {
            const record = hooks.sheetOf(owner) orelse continue;
            try active.watch(self.allocator, record);
            if (record.disabled) continue;
            if (!record.mediaMatches(&active.media)) continue;
            try self.addSheet(document, record, null, &active.media, &layers, &pending, 0);
        }
        // CSSOM 6.2 "final CSS style sheets" 2: "The contents of
        // DocumentOrShadowRoot's adoptedStyleSheets' backing list, in array
        // order" - each enabled one whose media matches.
        if (hooks.adoptedSheetsOf(document)) |adopted| for (adopted.records.items) |record| {
            try active.watch(self.allocator, record);
            if (record.disabled or !record.mediaMatches(&active.media)) continue;
            try self.addSheet(document, record, null, &active.media, &layers, &pending, 0);
        };
        // Blink's StyleEngine::CollectUserStyleSheets ... then the inspector
        // style sheet, an author sheet after the document's own
        // (StyleEngine::UpdateActiveStyleSheetsInImport's inspector sheet).
        if (self.rare) |rare| if (rare.inspector_sheet) |record| {
            try active.watch(self.allocator, record);
            try self.addSheet(document, record, null, &active.media, &layers, &pending, 0);
        };
        try self.finishSheets(&layers, &pending, &active.sheets);
        active.reported = sheetsReportHere(document, active);
    }

    /// Order the layers of one tree's sheets, then make each sheet's map.
    fn finishSheets(self: *StyleEngine, layers: *LayerTree, pending: *std.ArrayList(Pending), out: *std.ArrayList(ActiveSheet)) Error!void {
        try layers.order();
        for (pending.items, 0..) |p, index| {
            const map = try self.allocator.alloc(u16, p.contents.layers.items.len);
            errdefer self.allocator.free(map);
            for (p.layer_nodes, 0..) |node, i| map[i] = layers.nodes.items[node].rank;
            self.allocator.free(p.layer_nodes);
            p.record.ref();
            errdefer p.record.unref();
            try out.append(self.allocator, .{
                .record = p.record,
                .contents = p.contents,
                .contents_version = p.record.contents_version,
                .order_base = @as(u32, @intCast(index + 1)) << 20,
                .layer_order = map,
                .import_layer = if (p.import_layer_node) |n| layers.nodes.items[n].rank else null,
            });
        }
        pending.clearRetainingCapacity();
    }

    /// Each connected shadow tree's sheets: its style and link elements'
    /// (`owners`, in tree order) - enabled, media matching; a shadow tree has
    /// no style sheet sets (HTML gives a sheet a title only in a document
    /// tree) - then its adoptedStyleSheets. Each tree has its own layer
    /// order (Cascade 5 6.4.3: layers are per tree context).
    fn buildScopes(self: *StyleEngine, document: *runtime.Instance, active: *Active, owners: []const *runtime.Instance) Error!void {
        var roots: std.ArrayList(*NodeBase) = .empty;
        defer roots.deinit(self.allocator);
        for (owners) |owner| {
            var root = instance_bridge.getNodeBase(owner).?;
            while (root.parent_node) |p| root = p;
            if (std.mem.indexOfScalar(*NodeBase, roots.items, root) == null) try roots.append(self.allocator, root);
        }
        if (self.rare) |rare| {
            var i: usize = 0;
            while (i < rare.adopting_roots.items.len) {
                const o = rare.adopting_roots.items[i];
                if (!o.live()) {
                    _ = rare.adopting_roots.swapRemove(i);
                    continue;
                }
                i += 1;
                const root = instance_bridge.getNodeBase(o.element) orelse continue;
                if (!root.is_connected and !hostConnected(root)) continue;
                if (root.node_type == NodeBase.DOCUMENT_NODE) continue;
                if (std.mem.indexOfScalar(*NodeBase, roots.items, root) == null) try roots.append(self.allocator, root);
            }
        }
        for (roots.items) |root| {
            var layers = LayerTree.init(self.allocator);
            defer layers.deinit();
            var pending: std.ArrayList(Pending) = .empty;
            defer pending.deinit(self.allocator);
            for (owners) |owner| {
                var owner_root = instance_bridge.getNodeBase(owner).?;
                while (owner_root.parent_node) |p| owner_root = p;
                if (owner_root != root) continue;
                const record = hooks.sheetOf(owner) orelse continue;
                try active.watch(self.allocator, record);
                if (record.disabled or !record.mediaMatches(&active.media)) continue;
                try self.addSheet(document, record, null, &active.media, &layers, &pending, 0);
            }
            if (instanceOf(root)) |root_instance| if (hooks.adoptedSheetsOf(root_instance)) |adopted| for (adopted.records.items) |record| {
                try active.watch(self.allocator, record);
                if (record.disabled or !record.mediaMatches(&active.media)) continue;
                try self.addSheet(document, record, null, &active.media, &layers, &pending, 0);
            };
            if (pending.items.len == 0) continue;
            try active.scopes.append(self.allocator, .{ .root = root, .ref = slot_helpers.NodeRef.to(root), .depth = shadowDepth(root) });
            try self.finishSheets(&layers, &pending, &active.scopes.items[active.scopes.items.len - 1].sheets);
        }
    }

    const Pending = struct {
        record: *SheetRecord,
        contents: *Contents,
        layer_nodes: []usize,
        import_layer_node: ?usize,
    };

    /// `record` and, before its own rules, its imports (Cascade 5 6.1:
    /// "as if their style sheets were substituted in place of the @import
    /// rule").
    fn addSheet(self: *StyleEngine, document: *runtime.Instance, record: *SheetRecord, parent_layer: ?usize, media: *const MediaValues, layers: *LayerTree, pending: *std.ArrayList(Pending), depth: usize) Error!void {
        if (depth > 16) return;
        var url_context = record.urlContext(document);
        const contents = try record.contentsOf(record.parseOptions(&url_context));
        // The sheet's layer declarations, in order, under `parent_layer`.
        const layer_nodes = try self.allocator.alloc(usize, contents.layers.items.len);
        var layer_nodes_owned = true;
        defer if (layer_nodes_owned) self.allocator.free(layer_nodes);
        for (contents.layers.items, 0..) |name, i| layer_nodes[i] = try layers.declare(parent_layer, name);
        for (contents.imports.items) |import_rule| {
            const child = import_rule.child orelse continue;
            if (!import_rule.media.matches(media)) continue;
            const child_layer: ?usize = if (import_rule.layer) |l| layer_nodes[l] else parent_layer;
            try self.addSheet(document, child, child_layer, media, layers, pending, depth + 1);
        }
        try pending.append(self.allocator, .{ .record = record, .contents = contents, .layer_nodes = layer_nodes, .import_layer_node = parent_layer });
        layer_nodes_owned = false;
    }
};

/// Cascade 5 6.4.3's layer order as a tree: layers sorted by first
/// declaration, nested layers grouped within their parent, and a parent's
/// own (implicit sub-layer) rules after its nested layers.
const LayerTree = struct {
    allocator: Allocator,
    nodes: std.ArrayList(Node) = .empty,

    const Node = struct {
        /// The full dotted name.
        name: []const u8,
        parent: ?usize,
        children: std.ArrayList(usize) = .empty,
        rank: u16 = 0,
    };

    fn init(allocator: Allocator) LayerTree {
        return .{ .allocator = allocator };
    }

    fn deinit(self: *LayerTree) void {
        for (self.nodes.items) |*n| {
            n.children.deinit(self.allocator);
            self.allocator.free(n.name);
        }
        self.nodes.deinit(self.allocator);
    }

    /// The node for layer `name` (dotted) under `parent`, declared now if
    /// new; each dotted prefix is declared too.
    fn declare(self: *LayerTree, parent: ?usize, name: []const u8) Error!usize {
        var current = parent;
        var it = std.mem.splitScalar(u8, name, '.');
        while (it.next()) |segment| {
            const prefix = if (current) |c| self.nodes.items[c].name else "";
            const full = if (prefix.len == 0) try self.allocator.dupe(u8, segment) else try std.fmt.allocPrint(self.allocator, "{s}.{s}", .{ prefix, segment });
            var found: ?usize = null;
            for (self.nodes.items, 0..) |n, i| if (n.parent == current and std.mem.eql(u8, n.name, full)) {
                found = i;
            };
            if (found) |f| {
                self.allocator.free(full);
                current = f;
                continue;
            }
            self.nodes.append(self.allocator, .{ .name = full, .parent = current }) catch |err| {
                self.allocator.free(full);
                return err;
            };
            const index = self.nodes.items.len - 1;
            if (current) |c| try self.nodes.items[c].children.append(self.allocator, index);
            current = index;
        }
        return current.?;
    }

    /// Rank every layer: post-order, children before their parent.
    fn order(self: *LayerTree) Error!void {
        var rank: u16 = 0;
        for (self.nodes.items, 0..) |n, i| if (n.parent == null) self.visit(i, &rank);
    }

    fn visit(self: *LayerTree, index: usize, rank: *u16) void {
        for (self.nodes.items[index].children.items) |child| self.visit(child, rank);
        self.nodes.items[index].rank = rank.*;
        rank.* +|= 1;
    }
};

fn isQuirks(document: *runtime.Instance) bool {
    return document_internals.getMode(document) == .quirks;
}

/// Whether `a` precedes `b` in shadow-including tree order (DOM 4.2: a
/// shadow root comes right after its host, before the host's children), the
/// order StyleEngine keeps its owners in. Nodes of two unconnected trees have
/// no order: false both ways. Two siblings are told apart by walking out from
/// `a` in both directions at once, so a comparison costs the distance
/// between them, not the length of their sibling list. `steps` (debug
/// builds) counts the comparison and each sibling link walked.
fn precedes(a: *NodeBase, b: *NodeBase, steps: ?*usize) bool {
    if (steps) |count| count.* += 1;
    if (a == b) return false;
    var chain_a: [256]*NodeBase = undefined;
    var chain_b: [256]*NodeBase = undefined;
    const la = shadowIncludingChain(a, &chain_a);
    const lb = shadowIncludingChain(b, &chain_b);
    if (chain_a[la - 1] != chain_b[lb - 1]) return false;
    // Walk down from the root while the chains agree.
    var i: usize = 0;
    while (i < la and i < lb and chain_a[la - 1 - i] == chain_b[lb - 1 - i]) i += 1;
    if (i == la) return true; // a is an ancestor of b
    if (i == lb) return false;
    const sa = chain_a[la - 1 - i];
    const sb = chain_b[lb - 1 - i];
    // Below their common node, one may be its shadow root: first.
    if (sa.parent_node == null) return true;
    if (sb.parent_node == null) return false;
    var forward = sa.next_sibling;
    var backward = sa.previousSibling();
    while (forward != null or backward != null) {
        if (forward) |f| {
            if (steps) |count| count.* += 1;
            if (f == sb) return true;
            forward = f.next_sibling;
        }
        if (backward) |p| {
            if (steps) |count| count.* += 1;
            if (p == sb) return false;
            backward = p.previousSibling();
        }
    }
    return false;
}

/// Debug builds: `owners` (one tree's, connected) are in tree order - the
/// order `insertOwner` keeps and the cascade reads. A miss is a bookkeeping
/// bug: a registered owner moved without its removing and insertion steps.
/// A node deeper than `precedes` reads (256 ancestors) has no checked order.
fn checkTreeOrder(owners: []const *runtime.Instance) void {
    if (owners.len < 2) return;
    var chain: [256]*NodeBase = undefined;
    for (owners[0 .. owners.len - 1], owners[1..]) |a, b| {
        const na = instance_bridge.getNodeBase(a) orelse continue;
        const nb = instance_bridge.getNodeBase(b) orelse continue;
        if (shadowIncludingChain(na, &chain) == chain.len or shadowIncludingChain(nb, &chain) == chain.len) continue;
        if (!precedes(na, nb, null)) @panic("dom.style: a document's sheet owners are out of tree order");
    }
}

/// `node` and its shadow-including ancestors (a shadow root's parent is its
/// host), nearest first, at most `out.len`.
fn shadowIncludingChain(node: *NodeBase, out: *[256]*NodeBase) usize {
    var n: usize = 0;
    var current: ?*NodeBase = node;
    while (current) |c| {
        if (n == out.len) break;
        out[n] = c;
        n += 1;
        current = c.parent_node orelse shadowHostOf(c);
    }
    return n;
}

/// The host of `node` when it is a shadow root, else null.
fn shadowHostOf(node: *NodeBase) ?*NodeBase {
    if (!isShadowRoot(node)) return null;
    const host = interfaces.ShadowRoot.get_host(instanceOf(node) orelse return null) catch return null;
    return instance_bridge.getNodeBase(host);
}

// ============================================================================
// Computed style
// ============================================================================

fn instanceOf(node: *NodeBase) ?*runtime.Instance {
    return node.registeredInstance();
}

fn isShadowRoot(node: *NodeBase) bool {
    if (node.node_type != NodeBase.DOCUMENT_FRAGMENT_NODE) return false;
    const instance = instanceOf(node) orelse return false;
    return instance.vtable == &interfaces.ShadowRoot.vtable;
}

const FlatParent = union(enum) {
    /// The root element: no parent element.
    root,
    element: *NodeBase,
    /// Not in the flat tree (a shadow host's unassigned child), or not in
    /// a document.
    none,
};

/// CSS Scoping 2.1 "the flat tree": a slotted element's parent is its
/// slot, a shadow root's child's is the host, every other element's its
/// parent element.
fn flatParent(node: *NodeBase, slotted: *bool) FlatParent {
    slotted.* = false;
    if (slot_helpers.slottable(node)) |s| if (s.state.assignedSlot()) |slot| {
        slotted.* = true;
        return .{ .element = slot };
    };
    const parent = node.parent_node orelse return .none;
    switch (parent.node_type) {
        NodeBase.DOCUMENT_NODE => return .root,
        NodeBase.ELEMENT_NODE => {
            // A host's light child is in the flat tree only through a slot.
            if (parent.is_shadow_host) return .none;
            return .{ .element = parent };
        },
        NodeBase.DOCUMENT_FRAGMENT_NODE => {
            if (!isShadowRoot(parent)) return .none;
            const host = interfaces.ShadowRoot.get_host(instanceOf(parent) orelse return .none) catch return .none;
            return .{ .element = instance_bridge.getNodeBase(host) orelse return .none };
        },
        else => return .none,
    }
}

/// A @font-face rule's identity in the document's face set: the base URL
/// its src's relative URLs resolve against, and its CSSOM serialization -
/// family, src and every descriptor. Null for one in a conditional rule,
/// whose match follows the media environment ([ruling load119-27]).
fn faceKey(allocator: Allocator, record: *const SheetRecord, entry: sheet_mod.FontRuleData) Error!?[]u8 {
    if (entry.condition != null) return null;
    const text = try entry.rule.serialize(allocator);
    defer allocator.free(text);
    return try std.mem.concat(allocator, u8, &.{ record.base_url, "\n", text });
}

fn clearFaceCounts(counts: *std.StringHashMapUnmanaged(u32), allocator: Allocator) void {
    var keys = counts.keyIterator();
    while (keys.next()) |key| allocator.free(key.*);
    counts.clearRetainingCapacity();
}

/// Each unconditional face of `sheets` counted into `counts`.
fn countFaces(counts: *std.StringHashMapUnmanaged(u32), allocator: Allocator, sheets: []const ActiveSheet) Error!void {
    for (sheets) |*sheet| for (sheet.contents.font_rules.items) |entry| {
        const key = (try faceKey(allocator, sheet.record, entry)) orelse continue;
        const slot = counts.getOrPut(allocator, key) catch |err| {
            allocator.free(key);
            return err;
        };
        if (slot.found_existing) {
            allocator.free(key);
            slot.value_ptr.* += 1;
        } else slot.value_ptr.* = 1;
    };
}

/// The faces a scoped build's added and removed shadow-tree sheets carry
/// (StyleEngine.scopedRebuild). Keys owned.
const FaceDelta = struct {
    added: std.ArrayList([]u8) = .empty,
    removed: std.ArrayList([]u8) = .empty,

    const Side = enum { added, removed };

    fn add(self: *FaceDelta, allocator: Allocator, side: Side, key: []u8) Error!void {
        try (if (side == .added) &self.added else &self.removed).append(allocator, key);
    }

    /// Each key's net change: +1 per added copy, -1 per removed one. Its
    /// keys borrow this delta's.
    fn net(self: *const FaceDelta, allocator: Allocator) Error!std.StringHashMapUnmanaged(i64) {
        var out: std.StringHashMapUnmanaged(i64) = .empty;
        errdefer out.deinit(allocator);
        for (self.added.items) |key| (try out.getOrPutValue(allocator, key, 0)).value_ptr.* += 1;
        for (self.removed.items) |key| (try out.getOrPutValue(allocator, key, 0)).value_ptr.* -= 1;
        return out;
    }

    fn deinit(self: *FaceDelta, allocator: Allocator) void {
        for (self.added.items) |key| allocator.free(key);
        for (self.removed.items) |key| allocator.free(key);
        self.added.deinit(allocator);
        self.removed.deinit(allocator);
    }
};

/// Whether the document's face set keeps every face after `net`: no key's
/// count goes from none to some or from some to none.
fn faceSetStays(rare: *const StyleEngine.Rare, net: *const std.StringHashMapUnmanaged(i64)) bool {
    if (net.count() == 0) return true;
    if (!rare.face_counts_valid) return false;
    var it = net.iterator();
    while (it.next()) |entry| {
        const before: i64 = rare.face_counts.get(entry.key_ptr.*) orelse 0;
        const after = before + entry.value_ptr.*;
        if (after < 0) return false;
        if ((before == 0) != (after == 0)) return false;
    }
    return true;
}

/// `net` applied to the face counts (faceSetStays held: no count reaches
/// or leaves zero).
fn applyFaceNet(rare: *StyleEngine.Rare, net: *const std.StringHashMapUnmanaged(i64)) void {
    var it = net.iterator();
    while (it.next()) |entry| {
        const count = rare.face_counts.getPtr(entry.key_ptr.*) orelse continue;
        count.* = @intCast(@as(i64, count.*) + entry.value_ptr.*);
    }
}

/// Whether the shadow root `root`'s host is connected.
fn hostConnected(root: *NodeBase) bool {
    if (!isShadowRoot(root)) return false;
    const host = interfaces.ShadowRoot.get_host(instanceOf(root) orelse return false) catch return false;
    const node = instance_bridge.getNodeBase(host) orelse return false;
    return node.is_connected;
}

/// The number of shadow roots on `root`'s shadow-including ancestor chain,
/// itself included: 0 for the document.
fn shadowDepth(root: *NodeBase) u16 {
    var depth: u16 = 0;
    var current: *NodeBase = root;
    while (isShadowRoot(current)) {
        depth +|= 1;
        const host = interfaces.ShadowRoot.get_host(instanceOf(current) orelse break) catch break;
        var next = instance_bridge.getNodeBase(host) orelse break;
        while (next.parent_node) |p| next = p;
        current = next;
    }
    return depth;
}

/// HTML 4.2.5.1, "to obtain a page's supported color-schemes": the first
/// meta element in tree order that is in a document tree, has a name that
/// is an ASCII case-insensitive match for "color-scheme" and a content
/// attribute that parses as a color-scheme value names them (`Support.none`
/// for `normal`); none, null (`Support.none`). The walk follows the
/// document's children only, so a shadow tree's meta elements and a
/// template's contents are not candidates (not in a document tree); and only
/// an HTML meta element (an SVG-namespace "meta" is not one: Chrome 151,
/// Firefox 144 and Safari 27.0.1 ignore it).
fn pageColorSchemes(allocator: Allocator, document: *runtime.Instance) Error!css.color_scheme.Support {
    const root = instance_bridge.getNodeBase(document) orelse return .none;
    var next: ?*NodeBase = root.firstChild();
    while (next) |node| {
        if (node.node_type == NodeBase.ELEMENT_NODE) if (instanceOf(node)) |element| if (colorSchemeMetaContent(element)) |content| {
            if (try css.properties.parseColorSchemeSupport(allocator, content)) |support| return support;
        };
        // Preorder: the first child, else the next sibling of the nearest
        // inclusive ancestor that has one.
        if (node.firstChild()) |child| {
            next = child;
            continue;
        }
        var current = node;
        next = while (true) {
            if (current.next_sibling) |sibling| break sibling;
            const parent = current.parent_node orelse break null;
            if (parent == root) break null;
            current = parent;
        };
    }
    return .none;
}

/// Step 1's candidate test for one element: its content attribute's value,
/// when it is an HTML meta element named color-scheme with one.
fn colorSchemeMetaContent(element: *runtime.Instance) ?[]const u8 {
    const data = element_data.of(element) orelse return null;
    const ns = data.namespaceSlice() orelse return null;
    if (!std.mem.eql(u8, ns, html_namespace)) return null;
    if (!std.mem.eql(u8, data.localName(), "meta")) return null;
    const name = data.findAttribute(null, "name") orelse return null;
    if (!std.ascii.eqlIgnoreCase(name.value, "color-scheme")) return null;
    const content = data.findAttribute(null, "content") orelse return null;
    return content.value;
}

const SingletonState = struct {
    key: [5]u64,
    focused: ?*runtime.Instance,
};

/// The document's singleton states, by address and generation, together with
/// the designated focused element (if live) so `Resolution.isFocused` checks
/// focus in O(1) for non-focused elements.
fn singletonState(document: *runtime.Instance) SingletonState {
    var key: [5]u64 = @splat(0);
    var focused: ?*runtime.Instance = null;
    if (focused_area.get(document)) |d| if (d.isLive()) {
        key[0] = @intFromPtr(d.element) ^ d.generation;
        focused = d.element;
    };
    const states = [_]pointer_states.State{ .hovered, .pointed, .activated };
    for (states, 0..) |state, i| {
        if (pointer_states.get(document, state)) |e| key[1 + i] = @intFromPtr(e) ^ runtime.SlabAllocator.generationOf(e);
    }
    if (target_element.get(document)) |e| key[4] = @intFromPtr(e) ^ runtime.SlabAllocator.generationOf(e);
    return .{ .key = key, .focused = focused };
}

/// The document's singleton states, by address and generation.
fn singletonKey(document: *runtime.Instance) [5]u64 {
    return singletonState(document).key;
}

/// What resolving one lineage shares.
const Resolution = struct {
    /// The update walk's ancestor filter (ancestor_filter.Walk) for
    /// `ancestor_node`, the element being resolved: a candidate it rules out
    /// is not matched. Asked for only when a candidate has ancestor hashes
    /// (matchContents), so a resolution that matches none costs the walk
    /// nothing ([ruling load119-42]). Null for every other resolution,
    /// whose candidates are all matched.
    ancestor_walk: ?*ancestor_filter.Walk = null,
    ancestor_node: ?*NodeBase = null,
    allocator: Allocator,
    document: *runtime.Instance,
    engine: *StyleEngine,
    active: *Active,
    key: Key,
    /// The document's currently designated focused element (if any), for O(1)
    /// focus checks on ordinary elements (`isFocused`).
    focused_element: ?*runtime.Instance = null,
    root_font_size: f64 = 16,
    root_line_height: f64 = 19.2,
    root_vertical: bool = false,
    root_upright: bool = false,
    /// The page color scheme (CSS Color Adjustment 1 2.1) and the user's
    /// preferred one, found once per style read.
    page_color_scheme: css.color_scheme.Scheme = .light,
    preferred_color_scheme: css.color_scheme.Scheme = .light,
    /// The document's registered custom properties (StyleEngine.
    /// registeredSnapshot), found once per style read; null when none.
    registered: ?*css.registered_properties.Snapshot = null,
    matched: std.ArrayList(Matched) = .empty,
    /// collectMatched matched a block of the element's own (its style
    /// attribute's, a presentational hint ElementStyle keeps).
    own_blocks: bool = false,
    /// The last cascade took a non-inherited value from its parent
    /// (css.cascade.Dependencies.parent_non_inherited, or a cache hit's
    /// entry's): the parent's Cached.child_explicit_inheritance.
    parent_non_inherited: bool = false,
    /// The ::before, ::after and ::marker rules collectMatched found able to
    /// match the element it matched for (pseudo null): Cached.generated.
    generated: element_style.Generated = .{},
    /// The index in `matched` of the element's SMIL override block (the
    /// specified values its SVG animations set), and whether it has SMIL
    /// animations whose values are computed on it (resolveSmil). Set by
    /// collectMatched for every element.
    smil_entry: ?usize = null,
    smil_computed: bool = false,
    /// The source the SMIL override blocks take (element-attached, after the
    /// style attribute: collectMatched).
    smil_source: css.cascade.Source = .{ .origin = .author },
    candidates: std.ArrayList(u32) = .empty,
    /// collectMatched matches the rules inside @starting-style too: the
    /// starting style's cascade (CSS Transitions 2 3.3).
    starting: bool = false,
    /// A rule inside @starting-style matched since `starting` was set.
    starting_matched: bool = false,
    /// CSS Pseudo 4 §3.5: the highlight pseudo-element being resolved
    /// inherits from `highlight_parent` (css.cascade.Context.highlight), set
    /// by pseudoStyle around its resolveOne.
    highlight: bool = false,
    highlight_parent: ?*const ComputedStyle = null,
    /// Scoped style rules (Cascade 6 3.5), for the subject and sheet being
    /// matched (`beginScopes`): each @scope rule's scopes the subject is in,
    /// found when a rule of it is first a candidate - a span of
    /// `activations` - and the sheet's implicit scoping root.
    scope_spans: std.ArrayList(?ScopeSpan) = .empty,
    activations: std.ArrayList(Activation) = .empty,
    implicit_root: ?ScopeRoot = null,
    /// The document's top-layer state (dom.top_layer), read once per style
    /// read (`inTopLayer`): null in a document that never had one.
    top_layer: ?*top_layer_mod.State = null,
    top_layer_read: bool = false,
    /// The element collectMatched is matching rules for, as an @container
    /// condition asks (`containerQueries`); a pseudo-element's originating
    /// element with `pseudo` set.
    query_subject: ?QuerySubject = null,
    /// CDP's DOM.getQueryingDescendantsForContainer (`queriesContainer`):
    /// set only for that read - null on every resolution a page makes, one
    /// test per candidate rule.
    container_probe: ?*ContainerProbe = null,
    /// CDP's CSS.getMatchedStylesForNode (`inspectMatchedRules`): set only
    /// during that read-only inspection - null on every normal resolution.
    inspect_collector: ?*inspect_mod.Collector = null,
    /// GitHub #622: the document's :has() results while a style update or
    /// a TreeStyleReader scope is open on it (Rare.has_cache), for every
    /// StyleMatcher this read makes; null otherwise.
    has_cache: ?*selector_matching.HasCache = null,

    /// Whether `element` currently matches `:focus` (including a shadow host
    /// containing the focused element). O(1) when the document has no focused
    /// element or `element` is neither the focused element nor a shadow host.
    fn isFocused(self: *const Resolution, element: *runtime.Instance, node: *const NodeBase) bool {
        const focused = self.focused_element orelse return false;
        if (element != focused and !node.is_shadow_host) return false;
        return @import("../focus_matching.zig").matchesFocus(element);
    }

    /// The element whose rules are being matched, for @container conditions
    /// (sheet.Contents.conditionHoldsFor).
    fn containerQueries(self: *Resolution) ?sheet_mod.ContainerQueries {
        if (self.query_subject == null) return null;
        return .{ .context = self, .holds = containerHolds };
    }

    /// Position 4 §3.1 "Top Layer Styling" applies to an element in its
    /// node document's top layer and to that element's ::backdrop. Whether
    /// `element` (pseudo null) or its ::backdrop is one; the cascade's
    /// adjustments also require the element's overlay to compute to auto
    /// ("rendered in the top layer", §3.3).
    fn inTopLayer(self: *Resolution, element: *runtime.Instance, pseudo: ?[]const u8) bool {
        if (pseudo) |p| if (!std.mem.eql(u8, p, "backdrop")) return false;
        if (!self.top_layer_read) {
            self.top_layer_read = true;
            self.top_layer = top_layer_mod.ofDocument(self.document, false) catch null;
        }
        const state = self.top_layer orelse return false;
        return state.inTopLayer(element);
    }

    fn deinit(self: *Resolution) void {
        self.matched.deinit(self.allocator);
        self.candidates.deinit(self.allocator);
        self.scope_spans.deinit(self.allocator);
        self.activations.deinit(self.allocator);
    }
};

const ComplexRef = @FieldType(sheet_mod.RuleData, "complex");
const Activation = selector_matching.StyleMatcher.Activation;
const ScopeRoot = selector_matching.StyleMatcher.ScopeRoot;
const ScopeSpan = struct { start: u32, len: u32 };

/// Before matching `contents`' rules against one subject: forget the scopes
/// found for the previous one, and find the sheet's implicit scoping root
/// (Cascade 6 3.5.4) - "the parent element of the owner node of the
/// stylesheet"; with none, the shadow host of a shadow tree, else the root of
/// the node tree. An imported sheet's owner node is its root sheet's (Blink
/// StyleScope's implicit root reads the owner of the sheet chain's root).
/// A sheet with no owner node (a constructed sheet) takes the tree it applies
/// to: the one `tree_node` is in.
fn beginScopes(res: *Resolution, contents: *const Contents, active_sheet: ?*const ActiveSheet, tree_node: *NodeBase) Error!void {
    res.activations.clearRetainingCapacity();
    res.scope_spans.clearRetainingCapacity();
    try res.scope_spans.appendNTimes(res.allocator, null, contents.scopes.items.len);
    res.implicit_root = null;
    const sheet = active_sheet orelse return;
    var record = sheet.record;
    while (record.parentSheet()) |parent| record = parent;
    if (record.owner_node) |owner| {
        const owner_node = instance_bridge.getNodeBase(owner) orelse return;
        const parent = owner_node.parent_node orelse return;
        res.implicit_root = treeScopeRoot(parent);
        return;
    }
    var root = tree_node;
    while (root.parent_node) |p| root = p;
    res.implicit_root = treeScopeRoot(root);
}

/// `node` as a scoping root: an element; for a shadow root, its host,
/// featureless; for a document, the document, featureless.
fn treeScopeRoot(node: *NodeBase) ?ScopeRoot {
    if (node.node_type == NodeBase.ELEMENT_NODE) return .{ .node = node };
    if (isShadowRoot(node)) {
        const host = interfaces.ShadowRoot.get_host(instanceOf(node) orelse return null) catch return null;
        return .{ .node = instance_bridge.getNodeBase(host) orelse return null, .featureless = true };
    }
    if (node.node_type == NodeBase.DOCUMENT_NODE) return .{ .node = node, .featureless = true };
    return null;
}

/// The scopes of `contents`' @scope rule `index` that `subject` is in,
/// nearest root first: a span of `res.activations`, found once per subject
/// and sheet (`beginScopes`). An inner @scope's roots are found relative to
/// the enclosing rule's (3.5.5).
fn scopeActivations(res: *Resolution, matcher: *selector_matching.StyleMatcher, subject: ScopeRoot, contents: *const Contents, index: u32) Error!ScopeSpan {
    if (res.scope_spans.items[index]) |span| return span;
    const scope = contents.scopes.items[index];
    var outer_buffer: [8 * @sizeOf(Activation)]u8 align(@alignOf(Activation)) = undefined;
    var outer_memory: std.heap.BufferFirstAllocator = .init(&outer_buffer, res.allocator);
    const outer_allocator = outer_memory.allocator();
    var outer: std.ArrayList(Activation) = .empty;
    defer outer.deinit(outer_allocator);
    if (scope.parent) |parent| {
        const span = try scopeActivations(res, matcher, subject, contents, parent);
        // Copied: finding this rule's scopes appends to the same list.
        try outer.appendSlice(outer_allocator, res.activations.items[span.start..][0..span.len]);
    }
    const start: u32 = @intCast(res.activations.items.len);
    try matcher.scopeActivations(subject, scope.start, scope.end, res.implicit_root, if (scope.parent != null) outer.items else null, &res.activations, res.allocator);
    const span: ScopeSpan = .{ .start = start, .len = @intCast(res.activations.items.len - start) };
    res.scope_spans.items[index] = span;
    return span;
}

/// A scoped style rule (Cascade 6 3.5.3) of `contents`, in @scope rule
/// `index`: whether `match` matches with the root of some scope the
/// subject is in as :scope, and the subject's proximity to the nearest
/// such root (3.1 "Scope Proximity"). Null: it does not match.
/// `noinline`: out of the rule loops, which every element runs, so that
/// a sheet without @scope compiles them as before (lane quick2's cost
/// window; StyleMatcher.matches).
noinline fn scopedProximity(res: *Resolution, matcher: *selector_matching.StyleMatcher, subject: ScopeRoot, contents: *const Contents, index: u32, context: anytype, comptime match: fn (@TypeOf(context), *selector_matching.StyleMatcher) bool) Error!?u16 {
    const span = try scopeActivations(res, matcher, subject, contents, index);
    for (res.activations.items[span.start..][0..span.len]) |activation| {
        const saved = matcher.enterScope(activation.root);
        defer matcher.leaveScope(saved);
        if (match(context, matcher)) return activation.proximity;
    }
    return null;
}

/// The computed style of `element` - or of its pseudo-element `pseudo`
/// (lowercase, without colons) - resolved now if its cached one is not
/// valid, HELD for the caller (held_style.zig): it stays valid, unchanged,
/// until the caller releases it, whatever style reads happen meanwhile -
/// `defer held.release()` at once, and never past the native call that took
/// it. Null for an element that has no style: not connected, not in the
/// flat tree, or before a Document installed its engine.
pub fn computedStyle(element: *runtime.Instance, pseudo: ?[]const u8) Error!?HeldStyle {
    const style = (try resolvedStyle(element, pseudo)) orelse return null;
    return try held_style.hold(element.ctx, style);
}

/// A reader of many elements' computed styles in one tree, in tree order,
/// while nothing changes between its reads: the HTML engine's document dumps
/// (GitHub #557: the Markdown walk, fit mode's scoring walk, the link dump),
/// which run no script. Each read is `computedStyle(element, null)` -
/// resolved now if its cached style is not valid, and HELD - with the
/// ancestor filter the style update's walk keeps (ancestor_filter.Walk,
/// Blink's SelectorFilter, WebKit's SelectorFilter, Stylo's StyleBloom): a
/// candidate rule whose ancestor compounds name an id, class or type no
/// ancestor carries is rejected before it is matched. In a document with no
/// animations no update runs (`recalculate`), so a dump's read is each
/// element's first resolution, and unfiltered every descendant-combinator
/// candidate was matched by walking its ancestors: 141 M of a 113 KB page's
/// 297 M-instruction dump. Resolution is the same either way; the filter
/// only saves the matching that cannot succeed. The filter follows the
/// elements read: an element in tree order after the last is answered at
/// once, any other re-syncs it (`Walk.filterFor`), and an element of a
/// shadow tree is matched unfiltered - so a flat-tree walk (shadow roots,
/// slotted nodes) reads correctly in any order. One reader per sequence of
/// reads with no DOM change between them: its stack names the ancestors of
/// the last element read.
///
/// The reads' own setup, too (GitHub #557: 40% of a dump whose every style
/// was cached): a read checks the active sheets (`ensureActive`: the media
/// values, the environment, the top layer, focus-visible), the page color
/// scheme, the singleton states and the registered properties, and walks
/// its element's flat-tree lineage from the root, validating each cached
/// style on the way. None of that can change between two reads that run no
/// script. The reader takes those inputs ONCE (`Prepared`, again only when
/// the tree version, the generation or the slot version moved, or the
/// document changed), and keeps the lineage it last walked with the
/// resolution's state after each entry (`LineageState`), so a read starts
/// below the nearest ancestor it already read - in tree order, its parent.
/// The style each read resolves, and when it resolves one, are what
/// `computedStyle` gives: the lineage above that ancestor was validated by
/// an earlier read of the same inputs, and a reused entry must still hold
/// the style it held then, be no volatile style (resolved again on every
/// read) and no drop-down select (whose children inherit from its picker).
/// Debug builds assert at each read that the tree version, the generation
/// and the slot version are the prepared ones.
pub const TreeStyleReader = struct {
    allocator: Allocator,
    filter: ancestor_filter.Walk,
    prepared: ?Prepared = null,
    /// The last read's flat-tree lineage below the reuse point, root first,
    /// each entry with the resolution's state after it.
    lineage: std.ArrayList(LineageState) = .empty,
    /// The document element's metrics (Values 4 6.1.1), from the read that
    /// walked the root.
    root: RootMetrics = .{},
    /// The reads that found the prepared inputs moved and prepared again
    /// (`readerInputs`; GitHub #597): never expected, since no script runs
    /// while a reader is open. A test reads it.
    reprepares: u32 = 0,
    /// The opens that found no room for the engine's Rare state and left
    /// the reads plain (`open`). A test reads it.
    unscoped_opens: u32 = 0,
    /// Debug builds assert at each read that the prepared inputs never
    /// moved. False: the release build's fallback runs instead - only for a
    /// test of that fallback (tests/html/treeread1_read_scope_test.zig).
    assert_stable: bool = true,

    pub fn init(allocator: Allocator) TreeStyleReader {
        return .{ .allocator = allocator, .filter = .{ .allocator = allocator } };
    }

    pub fn deinit(self: *TreeStyleReader) void {
        self.filter.deinit();
        self.lineage.deinit(self.allocator);
    }

    /// Forget what the reader knows - its prepared inputs, its lineage and
    /// its ancestor filter - and keep its lineage's buffer, for a reader
    /// that serves extent after extent (dom.layout_source's layout passes;
    /// GitHub #586): the next read prepares again, and its lineage grows
    /// into the capacity the last extent left. Not while a scope is open on
    /// it.
    pub fn reset(self: *TreeStyleReader) void {
        self.prepared = null;
        self.lineage.clearRetainingCapacity();
        self.filter.deinit();
        self.filter = .{ .allocator = self.allocator };
        self.root = .{};
    }

    /// Every style read of `document`'s elements through this reader until
    /// the scope closes (GitHub #597): a walk's own reads, a
    /// pseudo-element's, `generatedPseudos`, the rendering checks, and the
    /// reads of whatever the walk calls - the host's focus and inert
    /// answers, AccName's hidden checks - with no reader of their own. A
    /// walk reads a whole tree with no change between its reads, as a
    /// browser reads its layout tree after one style update: Blink
    /// serializes the accessibility tree with the document lifecycle frozen
    /// (AXObjectCacheImpl, ScopedFreezeAXCache) and reads innerText from the
    /// layout tree after UpdateStyleAndLayout; Gecko and WebKit flush style
    /// and layout once and read frames or renderers. Crane resolves style
    /// lazily, so its walk keeps the read's inputs prepared once instead.
    ///
    /// The rules of a scope:
    /// - no script runs while it is open: it holds `document`'s realm's
    ///   teardowns (engine.holdTeardowns), whose Debug check panics at every
    ///   script entry point (Blink's ScriptForbiddenScope). In a release
    ///   build, a read that finds the tree version, the generation or the
    ///   slot version moved prepares again, with its filter and lineage
    ///   emptied (`readerInputs`);
    /// - a scope opened while another is open on the same document shares
    ///   the outer reader, and its close leaves the outer one open: the
    ///   OUTERMOST walk's reader serves the whole extent, so an inner walk
    ///   never assumes its own reader's state (its filter, its prepared
    ///   inputs, its counters) is the one in use;
    /// - `defer scope.close()` at the open, so no return path leaves one
    ///   open. No room for the engine's Rare state: an inert scope, the
    ///   reads plain (correct, unscoped), counted in `unscoped_opens`.
    pub fn open(self: *TreeStyleReader, document: *runtime.Instance) ReadScope {
        const engine = hooks.engineOf(document) orelse return .{ .rare = null, .hold = .{ .realm = null } };
        const rare = engine.ensureRare() catch {
            self.unscoped_opens += 1;
            return .{ .rare = null, .hold = .{ .realm = null } };
        };
        if (builtin.mode == .debug) rare.reader_opens += 1;
        if (rare.tree_reads == 0) rare.tree_reader = self;
        rare.tree_reads += 1;
        rare.has_cache.open(engine.allocator);
        return .{ .rare = rare, .hold = script_engine.holdTeardowns(document.ctx) };
    }

    /// `computedStyle(element, null)`, resolved with the reader's filter and
    /// inputs: HELD - `defer held.release()` at once.
    pub fn computedStyle(self: *TreeStyleReader, element: *runtime.Instance) Error!?HeldStyle {
        const style = (try resolvedStyleWith(element, null, &self.filter, self)) orelse return null;
        return try held_style.hold(element.ctx, style);
    }

    /// `isBeingRenderedOrDelegating(element)`, its style read through the
    /// reader.
    pub fn isBeingRenderedOrDelegating(self: *TreeStyleReader, element: *runtime.Instance) Error!bool {
        return renderedInFlatTreeWith(null, self, element, true, false);
    }

    /// `isBeingRendered(element)`, its style read through the reader.
    pub fn isBeingRendered(self: *TreeStyleReader, element: *runtime.Instance) Error!bool {
        return renderedInFlatTreeWith(null, self, element, false, false);
    }

    /// The index in `lineage` of `node`, searched from the deepest entry.
    fn indexOf(self: *const TreeStyleReader, node: *NodeBase) ?usize {
        var k = self.lineage.items.len;
        while (k > 0) {
            k -= 1;
            if (self.lineage.items[k].node == node) return k;
        }
        return null;
    }

    /// Whether the resolution may start below lineage entry `k`: it still
    /// holds the style it held when the reader walked it, and neither it nor
    /// anything above it is volatile or a select's picker parent.
    fn reusable(self: *const TreeStyleReader, k: usize) bool {
        const entry = self.lineage.items[k];
        if (!entry.reusable) return false;
        const e = instanceOf(entry.node) orelse return false;
        const state = element_style.existingOf(e) orelse return false;
        const cached = state.cached orelse return false;
        return cached.style == entry.style and cached.serial == entry.serial;
    }
};

/// An open TreeStyleReader scope (`TreeStyleReader.open`): `close` it once.
pub const ReadScope = struct {
    /// The document's engine's Rare state, or null for an inert scope.
    rare: ?*StyleEngine.Rare,
    hold: script_engine.TeardownHold,

    pub fn close(self: ReadScope) void {
        if (self.rare) |rare| {
            rare.tree_reads -= 1;
            if (rare.tree_reads == 0) rare.tree_reader = null;
            rare.has_cache.close();
        }
        self.hold.release();
    }
};

/// The inputs a read resolves with that no read changes (TreeStyleReader;
/// `prepare`, the prologue of every read).
const Prepared = struct {
    document: *runtime.Instance,
    active: *Active,
    key: Key,
    /// The document's DOM tree version when prepared (refcount.treeVersion):
    /// it moves on every change to the tree, an attribute or a text - the
    /// key's style tree version does not move for a change the style
    /// invalidation handled (an ancestor's class), under which a reader's
    /// lineage and filter would be stale (GitHub #597).
    dom_version: u64,
    focused_element: ?*runtime.Instance,
    preferred_color_scheme: css.color_scheme.Scheme,
    page_color_scheme: css.color_scheme.Scheme,
    registered: ?*css.registered_properties.Snapshot,
};

/// A lineage entry a reader walked, and the resolution's state after it -
/// what the next entry down inherits from.
const LineageState = struct {
    node: *NodeBase,
    /// The entry's cached style and serial when it was walked.
    style: *const ComputedStyle,
    serial: u32,
    /// No volatile style at or above it, and no drop-down select.
    reusable: bool,
    parent_style: ?*const ComputedStyle,
    parent_after_change: ?*const ComputedStyle,
    parent_volatile: bool,
    parent_serial: u32,
    parent_base_serial: u32,
    parent_rendered: bool,
    parent_state: ?*ElementStyle,
};

/// The root element's metrics root-relative lengths read (Values 4 6.1.1).
const RootMetrics = struct {
    font_size: f64 = 16,
    line_height: f64 = 19.2,
    vertical: bool = false,
    upright: bool = false,
};

/// The style `computedStyle` holds, resolved now (and the style change
/// events it is starting), kept by no one: for a read that needs the style
/// resolved and nothing of it - getAnimations()'s and commitStyles()'s
/// "pending style changes" (Web Animations 1).
pub fn resolveStyle(element: *runtime.Instance, pseudo: ?[]const u8) Error!void {
    _ = try resolvedStyle(element, pseudo);
}

/// The base style of `element` (or of its pseudo-element `pseudo`) - its
/// style without the animation and transition origins - resolved now, held
/// as `computedStyle` holds: getKeyframes()'s implicit values (CSS
/// Animations 2's CSSAnimation keyframes). The computed style itself when
/// no effect applies.
pub fn baseStyle(element: *runtime.Instance, pseudo: ?[]const u8) Error!?HeldStyle {
    const style = (try resolvedStyle(element, pseudo)) orelse return null;
    const state = element_style.existingOf(element) orelse return try held_style.hold(element.ctx, style);
    const cached: *const element_style.Cached = if (pseudo) |p| &(state.pseudoCached(p) orelse return try held_style.hold(element.ctx, style)).cached else &(state.cached orelse return try held_style.hold(element.ctx, style));
    return try held_style.hold(element.ctx, cached.base orelse cached.style);
}

/// The computed style of `element` (or of its pseudo-element), resolved now
/// if its cached one is not valid. BORROWED, and only until the next style
/// read of the element or of anything in its flat tree - a volatile style
/// (and everything below one) is resolved again, and the cached one
/// released, on every read. Private to this file: everything else reads
/// through `computedStyle`, which holds it (lane cs1).
fn resolvedStyle(element: *runtime.Instance, pseudo: ?[]const u8) Error!?*const ComputedStyle {
    return resolvedStyleWith(element, pseudo, null, null);
}

/// The inputs of a read of `document`'s styles, found before its lineage is
/// walked: the active sheets (rebuilt if anything they depend on moved),
/// the page color scheme, the singleton states, the cache key and the
/// registered properties (resolvedStyleWith; TreeStyleReader keeps them).
fn prepare(engine: *StyleEngine, document: *runtime.Instance) Error!Prepared {
    if (builtin.mode == .debug) if (engine.rare) |rare| {
        rare.prepares += 1;
    };
    const active = try engine.ensureActive(document);
    // HTML 4.2.5.1's re-run, when a meta element's own steps asked for it.
    // A changed answer moves the generation every cached style is keyed
    // on: the meta's post-connection steps run after the whole batch was
    // inserted, so a style read in between (a script earlier in the same
    // fragment) has cached styles under the tree version that is still
    // current.
    if (engine.page_color_schemes_dirty) {
        const found = try pageColorSchemes(engine.allocator, document);
        engine.page_color_schemes_dirty = false;
        if (!found.eql(engine.page_color_schemes)) {
            engine.page_color_schemes = found;
            engine.moveGeneration(.color_schemes);
        }
    }
    const singletons = singletonState(document);
    const key: Key = .{ .tree_version = engine.styleTreeVersion(document), .generation = readGeneration(engine, document), .slot_version = engine.slotVersion(), .singletons = singletons.key };
    // CSS Color Adjustment 1 2.1: "the page color scheme is determined by
    // finding the used color scheme, given the preferred color scheme and
    // the page's supported color schemes". The preference is the host's, as
    // prefers-color-scheme reads it; a change to it moves the media values,
    // and with them the generation every cached style is keyed on.
    const preferred: css.color_scheme.Scheme = if (active.media.prefers_color_scheme == .dark) .dark else .light;
    return .{
        .document = document,
        .active = active,
        .key = key,
        .dom_version = refcount.treeVersion(document) orelse 0,
        .focused_element = singletons.focused,
        .preferred_color_scheme = preferred,
        .page_color_scheme = css.color_scheme.used(engine.page_color_schemes, preferred),
        // The registrations of the sheets just checked: one check a read.
        .registered = try engine.registeredSnapshot(active),
    };
}

/// A reader's prepared inputs for a read of `document`, when they still
/// hold: the same document, and the DOM tree version, style tree version,
/// generation and slot version they were taken at (Debug asserts that those
/// never moved under a reader). Null: prepare again.
fn readerInputs(engine: *StyleEngine, document: *runtime.Instance, reader: *TreeStyleReader) ?Prepared {
    const p = reader.prepared orelse return null;
    if (p.document != document) return null;
    const same = (refcount.treeVersion(document) orelse 0) == p.dom_version and engine.styleTreeVersion(document) == p.key.tree_version and
        readGeneration(engine, document) == p.key.generation and engine.slotVersion() == p.key.slot_version;
    if (builtin.mode == .debug and reader.assert_stable) invariant.assert(same, @src());
    if (same) return p;
    // Never expected: said, so a dump that prepared again shows on stderr,
    // and counted.
    reader_log.warn("a style reader's inputs moved between two reads: prepared again", .{});
    reader.reprepares += 1;
    return null;
}

const reader_log = std.log.scoped(.style_reader);

/// resolvedStyleIn, through a TreeStyleReader's prepared inputs and the
/// lineage it last walked when `reader` is given.
fn resolvedStyleWith(element: *runtime.Instance, pseudo: ?[]const u8, given_walk: ?*ancestor_filter.Walk, given_reader: ?*TreeStyleReader) Error!?*const ComputedStyle {
    const node = instance_bridge.getNodeBase(element) orelse return null;
    if (node.node_type != NodeBase.ELEMENT_NODE or !node.is_connected) return null;
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return null;
    const engine = hooks.engineOf(document) orelse return null;
    // GitHub #597: a read with no walk and no reader of its own, inside a
    // whole-tree walk's scope (TreeStyleReader.open), reads through the
    // walk's reader and its filter. The style update's own walk passes its
    // filter and its reader (UpdateWalk; GitHub #586): the filter, made for
    // the element it visits, filters that element alone (`ancestor_walk`
    // below), and the lineage above it is matched unfiltered.
    const scoped: ?*TreeStyleReader = if (given_walk == null and given_reader == null) (if (engine.rare) |rare| rare.tree_reader else null) else null;
    if (builtin.mode == .debug) if (engine.rare) |rare| {
        rare.style_reads += 1;
    };
    const reader = given_reader orelse scoped;
    const walk = if (scoped) |r| &r.filter else given_walk;
    // Long Animation Frames §3.2.3: a read that recalculates a style is a
    // style recalculation of its document - "begin style recalculation" and
    // "end style recalculation" - counted, while a script is pending, as
    // that script's forced style duration. Begun at the first element the
    // read resolves (below), not for a read every cache answers: Blink
    // probes only a style update that runs (Document::UpdateStyleAndLayoutTree
    // with style dirty). Ended when the read returns.
    var forced: ?script_timing.StyleWork = null;
    defer script_timing.endStyleOrLayoutWork(forced);
    engine.enterResolution();
    defer engine.resolving = false;
    const prepared = (if (reader) |r| readerInputs(engine, document, r) else null) orelse fresh: {
        const p = try prepare(engine, document);
        if (reader) |r| {
            // Prepared again (`readerInputs`: never expected): the filter's
            // stack holds the ids and classes its ancestors had then.
            if (r.prepared != null) {
                r.filter.deinit();
                r.filter = .{ .allocator = r.allocator };
            }
            r.prepared = p;
            r.lineage.clearRetainingCapacity();
        }
        break :fresh p;
    };
    var res: Resolution = .{
        .allocator = engine.allocator,
        .document = document,
        .engine = engine,
        .active = prepared.active,
        .key = prepared.key,
        .focused_element = prepared.focused_element,
        .preferred_color_scheme = prepared.preferred_color_scheme,
        .page_color_scheme = prepared.page_color_scheme,
        .registered = prepared.registered,
        .has_cache = if (engine.rare) |rare| rare.has_cache.forRead(prepared.dom_version, prepared.key.generation) else null,
    };
    defer res.deinit();

    // The flat-tree lineage, the element first - with a reader, up to the
    // nearest ancestor it walked and may start below (`reuse`, its index in
    // the reader's lineage).
    var lineage: std.ArrayList(LineageEntry) = .empty;
    defer lineage.deinit(engine.allocator);
    var reuse: ?usize = null;
    var current: *NodeBase = node;
    while (true) {
        if (reader) |r| if (current != node) if (r.indexOf(current)) |k| if (r.reusable(k)) {
            reuse = k;
            break;
        };
        var slotted = false;
        const parent = flatParent(current, &slotted);
        try lineage.append(engine.allocator, .{ .node = current, .slotted = slotted });
        switch (parent) {
            .root => break,
            .none => return null,
            .element => |p| current = p,
        }
    }
    // The lineage's last entry is the root's unless it stops below a reused
    // ancestor.
    const has_root = reuse == null;

    // From the root down: reuse each valid cache, resolve the rest.
    var parent_style: ?*const ComputedStyle = null;
    // The parent's after-change (base) style, which a starting style
    // inherits from (CSS Transitions 2 3.3).
    var parent_after_change: ?*const ComputedStyle = null;
    var parent_volatile = false;
    var parent_serial: u32 = 0;
    var parent_base_serial: u32 = 0;
    var parent_rendered = true;
    // The style state of the lineage element above (the flat-tree parent),
    // whose child_explicit_inheritance a child's `inherit` sets.
    var parent_state: ?*ElementStyle = null;
    // CSS Transitions 2 3.2: this read is one style change event; its
    // transitions share one generation, taken at the first.
    var generation: ?u64 = null;
    // H-R3-ENGINE-KEY: the effect stack's view for this read, found once
    // (again after a transition started or was canceled).
    var animation_reader = animations.effect_stack.reader(element);
    if (reader) |r| {
        r.lineage.shrinkRetainingCapacity(if (reuse) |k| k + 1 else 0);
        if (reuse) |k| {
            const above = r.lineage.items[k];
            parent_style = above.parent_style;
            parent_after_change = above.parent_after_change;
            parent_volatile = above.parent_volatile;
            parent_serial = above.parent_serial;
            parent_base_serial = above.parent_base_serial;
            parent_rendered = above.parent_rendered;
            parent_state = above.parent_state;
            res.root_font_size = r.root.font_size;
            res.root_line_height = r.root.line_height;
            res.root_vertical = r.root.vertical;
            res.root_upright = r.root.upright;
        }
    }
    var i = lineage.items.len;
    while (i > 0) {
        i -= 1;
        const entry = lineage.items[i];
        if (builtin.mode == .debug) if (engine.rare) |rare| {
            rare.lineage_entries += 1;
        };
        const e = instanceOf(entry.node) orelse return null;
        const state = element_style.of(e) orelse return null;
        // The walk's filter holds the ancestors of the element it visits,
        // the lineage's first entry (index 0; the root is the last): only
        // that element's candidates, and its pseudo-elements' after the
        // loop, are filtered.
        res.ancestor_walk = if (i == 0) walk else null;
        res.ancestor_node = entry.node;
        // H-R3-ENGINE-KEY: the element's own animation component, and its
        // parent's style serial (an animated parent resolves alone).
        const animated = animation_reader.component(e, null);
        const is_focused_now = res.isFocused(e, entry.node);
        const must_resolve = parent_volatile or blk: {
            const cached = state.cached orelse break :blk true;
            break :blk cached.@"volatile" or !cached.validFor(res.key, is_focused_now) or cached.animations != animated or cached.parent_serial != parent_serial;
        };
        // Resolved again only because subject-only changes invalidated it
        // (Cached.keep_serial): it keeps its serial, below, when the style it
        // computes is the one it had.
        const keep_eligible = !parent_volatile and if (state.cached) |cached| blk: {
            if (!cached.invalidated or !cached.keep_serial or cached.@"volatile") break :blk false;
            var unmarked = cached;
            unmarked.invalidated = false;
            break :blk unmarked.validFor(res.key, is_focused_now) and cached.animations == animated and cached.parent_serial == parent_serial;
        } else false;
        if (must_resolve) {
            // Resolved while the update still owes its subtree a walk: the
            // walk may not take its serial as its descendants' (Walk.resolved)
            // unless the resolution kept it - a kept serial is the one their
            // caches hold (the keep below reuses it), so only a moved one
            // orphans them. Set after the resolution, where the kept serial
            // is known.
            const serial_before: u32 = if (state.cached) |c| c.serial else 0;
            const subtree_marked = state.walk.subtree;
            if (forced == null) forced = script_timing.beginForcedStyleRecalculation(document);
            var reads: selector_matching.StateReads = .{};
            const event = styleChangeEvent(state.cached, res.key, is_focused_now, parent_base_serial, parent_volatile);
            const resolved = try resolveOne(&res, e, entry.node, state, null, parent_style, has_root and i == lineage.items.len - 1, &reads, .{
                .event = event,
                .parent_rendered = parent_rendered,
                .parent_after_change = parent_after_change,
                .generation = &generation,
            });
            // It took a non-inherited value from its parent: the parent's
            // non-inherited changes reach it from now on.
            if (res.parent_non_inherited) if (parent_state) |ps| if (ps.cached) |*pc| {
                pc.child_explicit_inheritance = true;
            };
            if (resolved.transitions_changed) animation_reader = animations.effect_stack.reader(element);
            const component = if (resolved.transitions_changed) animation_reader.component(e, null) else animated;
            var serial: u32 = @truncate(animations.effect_stack.nextStyleSerial(document.ctx));
            var base_serial: u32 = if (event != null) serial else if (state.cached) |c| c.base_serial else serial;
            // The style it had, computed again (inheritedEqual and
            // nonInheritedEqual, the custom properties and the other
            // fields a child reads): no descendant's inputs moved, so they
            // keep their caches - Blink's StyleRecalcChange, which recalcs
            // children only on a change (core/css/style_recalc_change.h) -
            // and the step-16 update walks none of them (updateInvalidated).
            // Kept when the new style differs from the old only in values no
            // child reads (`sameForChildren`), not only when it is the same:
            // Blink's kNonInherited difference leaves the children alone.
            var child_explicit_inheritance = false;
            if (keep_eligible) if (state.cached) |old| {
                if (old.base == null and resolved.base == null and old.rendered == resolved.rendered and
                    !resolved.transitions_changed and component == old.animations and sameForChildren(old.style, resolved.style, old.child_explicit_inheritance))
                {
                    serial = old.serial;
                    child_explicit_inheritance = old.child_explicit_inheritance;
                    // Its own values moved (a style change event): the base
                    // serial advances, as it does at every change - only the
                    // serial its children compare stays. The same style
                    // keeps both.
                    if (old.style == resolved.style or old.style.nonInheritedEqual(resolved.style)) base_serial = old.base_serial;
                }
            };
            // GitHub #547: a laid-out document's layout reads the children's
            // styles again when the values they read moved (the serial: no
            // style is compared here; one bit test where nothing is laid
            // out). A narrower test - the inherited values a box reads -
            // left styles stale under stylerecalc1's forced-read fuzz, so
            // every serial move counts until that gap is found.
            const laid_out = @import("../refcount.zig").layoutWatched(res.document);
            const reaches_layout = laid_out and serial != serial_before;
            // GitHub #637: whether a value the layout reads moved, decided
            // here, where the old and the new style are both at hand - Blink's
            // LayoutObject::SetStyle (ComputedStyle::VisualInvalidationDiff),
            // Gecko's ComputedStyle::CalcStyleDifference and WebKit's
            // RenderElement::setStyle (Style::difference) decide it at their
            // style recalc. The layout asks it before reading the element
            // again (dom.layout_source `styleChanged`); setCached marks it
            // moved, and only this comparison, in a laid-out document, puts
            // the mark back.
            const layout_same = laid_out and if (state.cached) |old|
                old.rendered == resolved.rendered and old.generated == res.generated and !@import("../layout_source.zig").layoutValuesDiffer(old.style, resolved.style)
            else
                false;
            const layout_was = state.layout;
            const deps: element_style.SingletonDeps = .{
                .any_focus = reads.any_focus,
                .was_focused = is_focused_now,
                .any_hover = reads.any_hover,
                .any_active = reads.any_active,
                .any_target = reads.any_target,
            };
            state.setCached(.{
                .style = resolved.style,
                .base = resolved.base,
                .key = res.key,
                .@"volatile" = reads.@"volatile" or parent_volatile,
                .deps = deps,
                .animations = component,
                .serial = serial,
                .base_serial = base_serial,
                .parent_serial = parent_serial,
                .parent_base_serial = parent_base_serial,
                .rendered = resolved.rendered,
                .generated = res.generated,
                .child_explicit_inheritance = child_explicit_inheritance,
            });
            // A moved serial is the one the descendants' caches do not hold:
            // the update's walk of this subtree may not take it as theirs
            // (Walk.resolved). A kept one is, so they stand.
            if (subtree_marked and state.cached.?.serial != serial_before) state.walk.resolved = true;
            if (layout_same) state.layout.own = layout_was.own;
            if (reaches_layout) @import("../layout_source.zig").changed(e, .inherited);
        }
        const cached = state.cached.?;
        if (has_root and i == lineage.items.len - 1) {
            // Values 4 §6.1.1: copy available root metrics at the existing
            // root pass. Descendants retain no style pointer and recascade
            // nothing just to evaluate their root-relative lengths.
            res.root_font_size = cached.style.get(.font_size).length.value;
            res.root_line_height = switch (cached.style.get(.line_height)) {
                .length => |length| length.value,
                .number => |number| number * res.root_font_size,
                else => res.root_font_size * 1.2, // Existing normal estimate.
            };
            const mode = cached.style.keyword(.writing_mode);
            res.root_vertical = mode == .vertical_rl or mode == .vertical_lr;
            res.root_upright = cached.style.keyword(.text_orientation) == .upright;
        }
        parent_state = state;
        parent_style = cached.style;
        parent_after_change = cached.base orelse cached.style;
        parent_volatile = cached.@"volatile";
        parent_serial = cached.serial;
        parent_base_serial = cached.base_serial;
        parent_rendered = cached.rendered;
        // HTML 15.5.16: a drop-down select's shadow tree puts its children
        // - all but a first-child <button>, which the select button slot
        // takes - in the select popover slot inside the select popover,
        // ::picker(select). So they inherit from the picker's style, as in
        // Blink and WebKit, whose select popover is a real UA shadow element
        // (Safari's select-picker-exit-animation result, the picker's
        // colour on the option, shows the same).
        if (i > 0 and selectKind(e) == .drop_down and !isSelectButton(e, lineage.items[i - 1].node)) {
            const picker = try pseudoStyle(&res, e, entry.node, state, "picker", &animation_reader, &generation);
            parent_style = picker.style;
            parent_after_change = picker.base orelse picker.style;
            parent_volatile = picker.@"volatile";
            parent_serial = picker.serial;
            parent_base_serial = picker.base_serial;
            parent_rendered = picker.rendered;
        }
        // The reader keeps the state after the entry, for the reads below it.
        if (reader) |r| {
            if (has_root and i == lineage.items.len - 1) r.root = .{ .font_size = res.root_font_size, .line_height = res.root_line_height, .vertical = res.root_vertical, .upright = res.root_upright };
            try r.lineage.append(r.allocator, .{
                .node = entry.node,
                .style = cached.style,
                .serial = cached.serial,
                // A drop-down select's children inherit from its picker or,
                // for its button, from it: the state after it depends on the
                // child the read came down to.
                .reusable = !parent_volatile and selectKind(e) != .drop_down,
                .parent_style = parent_style,
                .parent_after_change = parent_after_change,
                .parent_volatile = parent_volatile,
                .parent_serial = parent_serial,
                .parent_base_serial = parent_base_serial,
                .parent_rendered = parent_rendered,
                .parent_state = parent_state,
            });
        }
    }
    const state = element_style.existingOf(element) orelse return null;
    const own = state.cached orelse return null;
    const p = pseudo orelse return own.style;
    if (!hasPseudoElement(element, p)) return null;
    return (try pseudoStyle(&res, element, node, state, p, &animation_reader, &generation)).style;
}

/// Whether `b`, an element's style resolved again, reads the same to its
/// children (and pseudo-elements) as `a`, the one they inherited from:
/// Blink's ComputedStyle::ComputeDifferenceIgnoringInheritedFirstLineStyle
/// below kInherited, after which ApplyComputedStyleDiff (element.cc) leaves
/// the children alone. Every inherited value, the inherited and the
/// element's own registered custom properties, and the style's other fields
/// (color scheme, box context, flags, registrations) must match. The
/// non-inherited values may differ, except where a child reads one:
/// - `inherit` of a non-inherited value (`explicit`: the style's
///   child_explicit_inheritance; Blink ChildHasExplicitInheritance);
/// - its display, which blockifies a flex or grid container's children
///   (css.cascade.blockifiesChildren; Blink kDescendantAffecting on a
///   BlockifiesChildren change) and takes a display: none subtree out of
///   rendering;
/// - a query container's (container-type, container-name): its
///   descendants' @container queries read them and the container's values.
/// The cascade reads nothing else of the parent's (css/cascade.zig: its
/// inherited values, display, color and fonts).
fn sameForChildren(a: *const ComputedStyle, b: *const ComputedStyle, explicit: bool) bool {
    if (a == b) return true;
    if (!(a.inheritedEqual(b) and a.used_color_scheme == b.used_color_scheme and a.box_context == b.box_context and
        std.meta.eql(a.flags, b.flags) and a.registered == b.registered and
        css.custom_properties.CustomProperties.eql(a.custom, b.custom) and
        css.custom_properties.CustomProperties.eql(a.custom_own, b.custom_own))) return false;
    if (a.nonInheritedEqual(b)) return true;
    if (explicit) return false;
    if (!a.display().eql(b.display())) return false;
    // A child's lone `legacy` computes to its parent's legacy justify-items
    // (Align 3 7.1; Blink: a JustifyItems change is kInherited).
    if (!a.get(.justify_items).eql(b.get(.justify_items))) return false;
    if (isQueryContainer(a) or isQueryContainer(b)) return false;
    return true;
}

/// A container a descendant's @container query can find (CSS Conditional 5
/// §7: a container-type, or a container-name, makes one).
fn isQueryContainer(style: *const ComputedStyle) bool {
    if (style.keyword(.container_type) != .normal) return true;
    const name = style.get(.container_name);
    return !(name == .keyword and name.keyword == .none);
}

/// The cached style of `element`'s pseudo-element `p`, resolved again when
/// stale. A pseudo-element's style inherits from its originating element's
/// (`state.cached`, already current). H-R3-ENGINE-KEY.
fn pseudoStyle(res: *Resolution, element: *runtime.Instance, node: *NodeBase, state: *ElementStyle, p: []const u8, animation_reader: *animations.effect_stack.Reader, generation: *?u64) Error!*const element_style.Cached {
    const own = state.cached.?;
    const pseudo_animated = animation_reader.component(element, p);
    if (state.pseudoCached(p)) |cached| {
        if (!cached.cached.@"volatile" and !own.@"volatile" and cached.cached.validFor(res.key, false) and cached.cached.animations == pseudo_animated and cached.cached.parent_serial == own.serial) return &cached.cached;
    }
    var reads: selector_matching.StateReads = .{};
    const previous: ?element_style.Cached = if (state.pseudoCached(p)) |cached| cached.cached else null;
    // CSS Pseudo 4 §3.5: a highlight pseudo-element inherits from the same
    // highlight of its originating element's parent element (resolved
    // first, from the root down, each cached as this one is).
    const highlight = isHighlightPseudo(p);
    const highlight_parent: ?*const ComputedStyle = if (highlight) try highlightParentStyle(res, node, p, animation_reader, generation) else null;
    res.highlight = highlight;
    res.highlight_parent = highlight_parent;
    defer {
        res.highlight = false;
        res.highlight_parent = null;
    }
    // CSS View Transitions 1 §3.2: a view transition pseudo-element exists
    // only while its document shows the transition's pseudo-element tree;
    // out of it (before setup, after "clear view transition") its style is
    // still read, but it generates no box, so its CSS animations and
    // transitions end (CSS Animations 2 2.1) as the pseudo-element goes.
    const exists = !view_transition_tree.isViewTransitionPseudoElement(p) or view_transition_tree.originatesPseudoElement(element, p);
    const event = styleChangeEvent(previous, res.key, false, own.base_serial, own.@"volatile");
    const resolved = try resolveOne(res, element, node, state, p, own.style, false, &reads, .{
        .event = event,
        .parent_rendered = own.rendered and exists,
        .parent_after_change = own.base orelse own.style,
        .generation = generation,
    });
    // It took a non-inherited value from its originating element: that
    // element's non-inherited changes reach it from now on.
    if (res.parent_non_inherited) if (state.cached) |*c| {
        c.child_explicit_inheritance = true;
    };
    if (resolved.transitions_changed) animation_reader.* = animations.effect_stack.reader(element);
    const component = if (resolved.transitions_changed) animations.effect_stack.component(element, p) else pseudo_animated;
    const serial: u32 = @truncate(animations.effect_stack.nextStyleSerial(res.document.ctx));
    const base_serial: u32 = if (event != null) serial else if (previous) |prev| prev.base_serial else serial;
    const deps: element_style.SingletonDeps = .{
        .any_focus = reads.any_focus,
        .was_focused = false,
        .any_hover = reads.any_hover,
        .any_active = reads.any_active,
        .any_target = reads.any_target,
    };
    // GitHub #637: as an element's resolution (resolvedStyleWith), whether a
    // value the layout reads of the pseudo-element's box moved.
    const layout_same = @import("../refcount.zig").layoutWatched(res.document) and if (previous) |prev|
        prev.rendered == resolved.rendered and !@import("../layout_source.zig").layoutValuesDiffer(prev.style, resolved.style)
    else
        false;
    const layout_was = state.layout;
    try state.setPseudoCached(p, .{
        .style = resolved.style,
        .base = resolved.base,
        .key = res.key,
        .@"volatile" = reads.@"volatile" or own.@"volatile",
        .deps = deps,
        .animations = component,
        .serial = serial,
        .base_serial = base_serial,
        .parent_serial = own.serial,
        .parent_base_serial = own.base_serial,
        .rendered = resolved.rendered,
    });
    if (layout_same) state.layout.restorePseudo(p, layout_was);
    return &state.pseudoCached(p).?.cached;
}

/// Whether the author origin - the document's and its shadow trees' style
/// sheets, and the element's style attribute; never the UA sheet or HTML's
/// presentational hints - declares any of the properties `names` (lowercase
/// CSS property names, longhand or shorthand, matched as written) for
/// `element` itself. Read-only: it matches the element's rules as its
/// cascade does and keeps nothing. False for an element without a style.
///
/// The editing join's one question (src/html/execcommand/delete.zig): a
/// <pre> whose white-space is the UA sheet's alone adds no white-space span
/// when a line moves out of it, an author-specified one does (Chrome and
/// Safari; editing/other/join-pre-and-other-block.html).
pub fn authorDeclares(element: *runtime.Instance, names: []const []const u8) Error!bool {
    const node = instance_bridge.getNodeBase(element) orelse return false;
    if (node.node_type != NodeBase.ELEMENT_NODE or !node.is_connected) return false;
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return false;
    const engine = hooks.engineOf(document) orelse return false;
    const state = element_style.of(element) orelse return false;
    engine.enterResolution();
    defer engine.resolving = false;
    const active = try engine.ensureActive(document);
    const singletons = singletonState(document);
    var res: Resolution = .{
        .allocator = engine.allocator,
        .document = document,
        .engine = engine,
        .active = active,
        .key = .{ .tree_version = engine.styleTreeVersion(document), .generation = readGeneration(engine, document), .slot_version = engine.slotVersion(), .singletons = singletons.key },
        .focused_element = singletons.focused,
    };
    defer res.deinit();
    var reads: selector_matching.StateReads = .{};
    try collectMatched(&res, element, node, state, null, &reads);
    for (res.matched.items) |matched| {
        if (matched.source.origin != .author) continue;
        for (matched.block.entries.items) |*entry| {
            const declared = entry.name();
            for (names) |name| {
                if (std.mem.eql(u8, declared, name)) return true;
            }
        }
    }
    return false;
}

/// Whether `element` has the pseudo-element `name` at all. CSS Forms'
/// ::picker(select) is a drop-down box's picker: a select that is a list
/// box (`multiple`, or a display size above 1) has none, and its computed
/// declarations are empty (CSSOM 7.2 step 5's null obj). Chrome, the one
/// engine shipping ::picker, answers so
/// (customizable-select/select-picker-pseudo-box-type.html).
/// CSS Pseudo 4 §3.1's highlight pseudo-elements, as the style engine
/// names them (`p`: the name, and ::highlight()'s argument).
fn isHighlightPseudo(p: []const u8) bool {
    for ([_][]const u8{ "selection", "target-text", "search-text", "spelling-error", "grammar-error" }) |name| {
        if (std.mem.eql(u8, p, name)) return true;
    }
    return std.mem.startsWith(u8, p, "highlight(");
}

/// The highlight pseudo-element `p` of the flat-tree parent element of
/// `node` (whose own style its lineage resolution cached), or null at the
/// root: what a highlight of `node` inherits from (CSS Pseudo 4 §3.5).
fn highlightParentStyle(res: *Resolution, node: *NodeBase, p: []const u8, animation_reader: *animations.effect_stack.Reader, generation: *?u64) Error!?*const ComputedStyle {
    var slotted = false;
    const parent_node = switch (flatParent(node, &slotted)) {
        .element => |parent| parent,
        else => return null,
    };
    const parent = instanceOf(parent_node) orelse return null;
    const parent_state = element_style.existingOf(parent) orelse return null;
    if (parent_state.cached == null) return null;
    return (try pseudoStyle(res, parent, parent_node, parent_state, p, animation_reader, generation)).style;
}

fn hasPseudoElement(element: *runtime.Instance, name: []const u8) bool {
    if (!std.mem.eql(u8, name, "picker")) return true;
    return selectKind(element) == .drop_down;
}

/// HTML 4.10.7 / 15.5.16: whether `element` is an HTML select rendered as a
/// drop-down box or a list box (the rule :-internal-list-box matches by).
fn selectKind(element: *runtime.Instance) selector_matching.SelectKind {
    const data = element_data.of(element) orelse return .none;
    return selector_matching.selectKindOf(data);
}

/// HTML 15.5.16's select button slot: it takes the select's first child
/// element when that is an HTML button.
fn isSelectButton(select: *runtime.Instance, child: *NodeBase) bool {
    const select_node = instance_bridge.getNodeBase(select) orelse return false;
    var current = select_node.firstChild();
    while (current) |c| : (current = c.next_sibling) {
        if (c.node_type != NodeBase.ELEMENT_NODE) continue;
        if (c != child) return false;
        const e = instanceOf(c) orelse return false;
        const data = element_data.of(e) orelse return false;
        return std.mem.eql(u8, data.localName(), "button") and std.mem.eql(u8, data.namespaceSlice() orelse "", html_namespace);
    }
    return false;
}

/// What base appearance the element or pseudo-element can have
/// (css.cascade.AppearanceSupport): a select, and a drop-down select's
/// ::picker(select).
/// An HTML legend element: its computed display is blockified (css.cascade
/// adjust, golden rule 2).
fn isHtmlLegend(element: *runtime.Instance) bool {
    const data = element_data.of(element) orelse return false;
    const ns = data.namespaceSlice() orelse return false;
    return std.mem.eql(u8, ns, html_namespace) and std.mem.eql(u8, data.localName(), "legend");
}

fn appearanceSupport(element: *runtime.Instance, pseudo: ?[]const u8) css.cascade.AppearanceSupport {
    const kind = selectKind(element);
    if (kind == .none) return .none;
    const p = pseudo orelse return .select;
    return if (kind == .drop_down and std.mem.eql(u8, p, "picker")) .picker else .none;
}

const LineageEntry = struct {
    node: *NodeBase,
    slotted: bool,
};

/// What a resolution knows about the style change event it may be.
const StyleChange = struct {
    /// Null: an animation-only resolution (only the element's animation
    /// component or its parent's serial moved), which is no style change
    /// event: Blink skips the transition update when the recalc is an
    /// animation style change (CSSAnimations::CalculateTransitionUpdate,
    /// `animation_style_recalc`).
    event: ?Event,
    /// The flat-tree parent was being rendered (no `display: none` up the
    /// lineage).
    parent_rendered: bool,
    /// The flat-tree parent's after-change style - its base style - which
    /// the starting style inherits from (CSS Transitions 2 3.3); null at
    /// the root.
    parent_after_change: ?*const ComputedStyle,
    generation: *?u64,

    const Event = struct {
        /// The before-change style: the previous resolution's base style;
        /// null when there was none or it was not rendered.
        before: ?*const ComputedStyle,
    };
};

/// Whether resolving again a style cached as `cached` is a style change
/// event (CSS Transitions 1 section 3): its inputs moved - the key, this
/// element's own focus, a parent's non-animation style change, or a volatile
/// style's per-element state - rather than only its animations.
fn styleChangeEvent(cached: ?element_style.Cached, key: Key, is_focused_now: bool, parent_base_serial: u32, parent_volatile: bool) ?StyleChange.Event {
    const c = cached orelse return .{ .before = null };
    if (!c.validFor(key, is_focused_now) or c.parent_base_serial != parent_base_serial or c.@"volatile" or parent_volatile) return .{ .before = c.beforeChange() };
    return null;
}

/// One resolution's results: the computed style and, when effects applied,
/// its base style (both OWNED), and whether it is being rendered.
const Resolved = struct {
    style: *ComputedStyle,
    base: ?*ComputedStyle,
    rendered: bool,
    /// A transition started or was canceled: the effects moved.
    transitions_changed: bool,
};

/// The cascade for one element (or pseudo-element), its parent's style
/// computed. At a style change event the base style - the cascade without
/// the animation and transition origins - is the after-change style CSS
/// Transitions 1 section 3 starts transitions from (Blink
/// CalculateAfterChangeStyle: `state.base_style`); the transitions run
/// before the animated cascade, so a new transition's value applies at once.
fn resolveOne(res: *Resolution, element: *runtime.Instance, node: *NodeBase, state: *ElementStyle, pseudo: ?[]const u8, parent: ?*const ComputedStyle, is_root: bool, reads: *selector_matching.StateReads, change: StyleChange) Error!Resolved {
    res.matched.clearRetainingCapacity();
    res.own_blocks = false;
    res.parent_non_inherited = false;
    try collectMatched(res, element, node, state, pseudo, reads);
    var random_context: RandomContext = .{
        .engine = res.engine,
        .identity = .{
            .address = @intFromPtr(element),
            .generation = runtime.SlabAllocator.generationOf(element),
            .pseudo = pseudo,
        },
    };
    var container_context: ContainerContext = .{ .node = node, .inclusive = pseudo != null };
    var container_note: css.math_values.UnavailableNote = .{};
    var function_lookup: FunctionLookup = .{ .res = res, .node = node };
    const ctx: css.cascade.Context = .{
        .allocator = element.ctx.allocator,
        .parent = parent,
        .environment = .{ .context = res.document, .lookup = environment_variables.lookup },
        .content_attributes = .{ .context = element, .get = contentAttribute, .scoped = scopedContentAttribute },
        .tree_counts = .{ .context = node, .get = treeCounts },
        .random_base = .{ .context = &random_context, .get = randomBase },
        .container = .{ .context = &container_context, .get = containerEligibility, .note = &container_note },
        .pseudo = pseudo,
        .root_font_size = if (is_root) 16 else res.root_font_size,
        .root_line_height = if (is_root) 19.2 else res.root_line_height,
        .root_vertical = !is_root and res.root_vertical,
        .root_upright = !is_root and res.root_upright,
        .viewport_width = res.active.media.width,
        .viewport_height = res.active.media.height,
        .is_root = is_root and pseudo == null,
        .page_color_scheme = res.page_color_scheme,
        .preferred_color_scheme = res.preferred_color_scheme,
        // CSS Variables 1 §2.1: a url() substitution brings in resolves
        // against the consuming declaration's base, in this element's realm.
        .url_resolver = .{ .context = element, .resolve = substitutedUrl },
        // if()'s media() test reads the document's media values (row 123).
        .media_values = &res.active.media,
        // if()'s supports() test answers selector() as @supports does.
        .selector_check = &style_rules.selectorSupported,
        // Properties and Values API 1: the registrations; null when none.
        .registered = res.registered,
        // CSS Mixins 1 §3: the custom functions, tree-scoped.
        .custom_functions = .{ .context = &function_lookup, .find = FunctionLookup.find },
        // HTML 15.5.16: a select and its picker support base appearance.
        .appearance_support = appearanceSupport(element, pseudo),
        // A legend's computed display is blockified (css.cascade adjust).
        .blockify_display = pseudo == null and isHtmlLegend(element),
        // Position 4 §3.1: an element in the top layer, or its ::backdrop.
        .top_layer = res.inTopLayer(element, pseudo),
        // CSS Pseudo 4 §3.5 highlight inheritance (pseudoStyle).
        .highlight = res.highlight,
        .highlight_parent = res.highlight_parent,
    };
    // The SMIL override block of computed values (resolveSmil): `matched`
    // points at it until this resolution ends.
    var smil_block: ?*css.declarations.DeclarationBlock = null;
    defer if (smil_block) |block| {
        block.deinit();
        res.allocator.destroy(block);
    };
    const base = blk: {
        const cascaded = try cascadeOrHit(res, ctx, pseudo);
        if (pseudo != null or !res.smil_computed) break :blk cascaded;
        errdefer cascaded.destroy();
        const animated = (try resolveSmil(res, element, ctx, &smil_block)) orelse break :blk cascaded;
        cascaded.destroy();
        break :blk animated;
    };
    errdefer base.destroy();
    const rendered = change.parent_rendered and base.display().box != .none;
    var transitions_changed = false;
    if (change.event) |event| {
        // CSS Animations first, then CSS Transitions, as Blink's
        // CalculateAnimationUpdate precedes CalculateTransitionUpdate: a
        // property an animation starts driving starts no transition.
        var lookup: KeyframesLookup = .{ .res = res, .node = node };
        transitions_changed = animations.css_animations.styleChangeEvent(element, pseudo, .{
            .after = base,
            .rendered = rendered,
            .keyframes = .{ .context = &lookup, .find = KeyframesLookup.find },
            .generation = res.engine.rulesEpoch(),
        });
        // CSS Transitions 2 3.3: "If an element does not have a
        // before-change style for a given style change event, the starting
        // style is used instead of the before-change style to compare with
        // the after-change style to start transitions."
        var starting: ?*ComputedStyle = null;
        defer if (starting) |style| style.destroy();
        if (event.before == null and rendered) starting = try startingStyle(res, element, node, state, pseudo, ctx, change.parent_after_change);
        transitions_changed = animations.css_transitions.styleChangeEvent(element, pseudo, .{
            .before = event.before orelse starting,
            .after = base,
            .rendered = rendered,
            .generation = change.generation,
        }) or transitions_changed;
    }
    // H-R3-ENGINE-RESOLVE.
    if (animations.effect_stack.component(element, pseudo) != 0) {
        if (try resolveAnimated(res, element, pseudo, ctx, base)) |style| {
            return .{ .style = style, .base = base, .rendered = rendered, .transitions_changed = transitions_changed };
        }
    }
    return .{ .style = base, .base = null, .rendered = rendered, .transitions_changed = transitions_changed };
}

/// CSS Transitions 2 3.3, the starting style of `element` (or its
/// pseudo-element): "the after-change style with @starting-style rules
/// applied in addition", inheriting "from the parent's after-change style
/// just like after-change style does" - the cascade of every rule that
/// matches, those inside @starting-style too, over the parent's base style.
/// OWNED. Null - no starting style to transition from - when:
/// - no @starting-style rule matches: the starting style is the after-change
///   style, and comparing the two starts nothing;
/// - the starting style is display: none: an element whose starting style
///   generates no box has nothing to transition from (Blink
///   Element::StyleForLayoutObject: "old_style = style->Display() ==
///   EDisplay::kNone ? nullptr : style"; css/css-transitions/
///   starting-style-rule-none.html passes in Chrome, Firefox and Safari).
/// Blink resolves the style twice when a starting rule matched, the first
/// one with the starting rules; this resolves the starting style only for an
/// element with no before-change style, after the after-change style.
fn startingStyle(res: *Resolution, element: *runtime.Instance, node: *NodeBase, state: *ElementStyle, pseudo: ?[]const u8, after_change: css.cascade.Context, parent_after_change: ?*const ComputedStyle) Error!?*ComputedStyle {
    if (!startingStyleRules(res.active)) return null;
    // The after-change cascade's own list stays for the animated cascade
    // (resolveAnimated reads it): this one is the starting style's alone.
    const after_matched = res.matched;
    const after_own_blocks = res.own_blocks;
    res.matched = .empty;
    res.starting = true;
    res.starting_matched = false;
    defer {
        res.matched.deinit(res.allocator);
        res.matched = after_matched;
        res.own_blocks = after_own_blocks;
        res.starting = false;
    }
    // Its state reads mark nothing: the starting style is never cached.
    var reads: selector_matching.StateReads = .{};
    try collectMatched(res, element, node, state, pseudo, &reads);
    if (!res.starting_matched) return null;
    var ctx = after_change;
    ctx.parent = parent_after_change;
    const style = try css.cascade.cascade(ctx, res.matched.items);
    if (style.display().box == .none) {
        style.destroy();
        return null;
    }
    return style;
}

/// Whether a sheet of the active sheets - the document's or a shadow
/// tree's - has a style rule inside @starting-style (found once per build
/// of the active sheets). Without one no element has a starting style.
fn startingStyleRules(active: *Active) bool {
    if (active.starting_style_rules) |known| return known;
    const found = for (active.sheets.items) |*s| {
        if (s.contents.starting_rules) break true;
    } else for (active.scopes.items) |*scope| {
        if (for (scope.sheets.items) |*s| {
            if (s.contents.starting_rules) break true;
        } else false) break true;
    } else false;
    active.starting_style_rules = found;
    return found;
}

/// The style the cascade computes for `ctx` over res.matched (CSS Cascade 5
/// section 4.4) - from the matched-properties cache when an element the same
/// declarations matched under an equal parent has it already, without
/// running the cascade (Blink StyleResolver::ApplyMatchedCache, WebKit
/// Resolver::applyMatchedProperties; matched_properties_cache.zig). On a miss
/// the cascade runs, records what it read, and the cache shares and keeps
/// the result. The caller owns the style.
fn cascadeOrHit(res: *Resolution, ctx: css.cascade.Context, pseudo: ?[]const u8) Error!*ComputedStyle {
    const cache = res.engine.matchedPropertiesCache() orelse {
        var deps: css.cascade.Dependencies = .{};
        var with_deps = ctx;
        with_deps.dependencies = &deps;
        const style = try css.cascade.cascade(with_deps, res.matched.items);
        if (deps.parent_non_inherited) res.parent_non_inherited = true;
        return style;
    };
    var lookup: matched_properties_cache.Lookup = .{
        .key = matched_properties_cache.keyOf(res.matched.items, pseudo, ctx.parent),
        // Its blocks compared by address: the rules epoch, which every build
        // of the active sheets moves (rulesEpoch), with the read's.
        .generation = res.key.generation +% (res.engine.rulesEpoch() -% res.engine.generation),
        .matched = res.matched.items,
        .parent = ctx.parent,
        .inputs = .of(ctx),
    };
    // What no entry can stand for (design 3.2): the root and a select or its
    // picker (WebKit isCacheable: the document element, base appearance) and
    // a pseudo-element outside ::before/::after/::marker. A resolution that
    // matched a block of the element's own is looked up by that block's
    // content (design 3.6; Blink MatchResult::AddMatchedProperties).
    const pseudo_slot = matched_properties_cache.Pseudo.of(pseudo);
    // A legend neither (its blockified display is an input no entry keys on;
    // Blink IsCacheCompatible keys a legend's entry by its element type).
    // An element in the top layer neither (Position 4 §3.1's adjustments
    // are an input no entry keys on; a top-layer change recomputes every
    // style anyway, observeTopLayer).
    const cacheable = ctx.parent != null and !ctx.is_root and ctx.appearance_support == .none and
        !ctx.blockify_display and !ctx.top_layer and pseudo_slot != null;
    if (cacheable) {
        lookup.pseudo = pseudo_slot.?;
        var hit_inherits = false;
        if (cache.findReporting(lookup, &hit_inherits)) |held| {
            if (hit_inherits) res.parent_non_inherited = true;
            const style = try held.clone(ctx.allocator);
            if (comptime builtin.mode == .debug) selfCheck(ctx, res.matched.items, style);
            return style;
        }
    }
    // Recorded for every resolution, cacheable or not: the parent's
    // child_explicit_inheritance reads it.
    var dependencies: css.cascade.Dependencies = .{};
    var recording = ctx;
    recording.dependencies = &dependencies;
    recording.custom_store = .{ .cache = &cache.custom_store, .generation = lookup.generation };
    const style = try css.cascade.cascade(recording, res.matched.items);
    if (dependencies.parent_non_inherited) res.parent_non_inherited = true;
    // A miss with an own block: `add` adopts and admits by its shape key
    // too (a hit never reads it, so it is made here).
    if (res.own_blocks) lookup.shape = matched_properties_cache.shapeOf(res.matched.items, pseudo, ctx.parent);
    cache.add(lookup, if (cacheable) dependencies else null, style);
    // Debug builds: the style adoption left (its groups and records maybe an
    // entry's now) reads what the cascade computed. With the check on every
    // hit, every style - so every parent a key and a correspondence read -
    // is checked.
    if (comptime builtin.mode == .debug) missCheck(ctx, res.matched.items, style);
    return style;
}

/// Debug builds (the bug-finding WPT runner, the unit tests): a cache hit
/// is checked against the cascade it skipped - the same values, records and
/// flags, and a cascade that reads nothing of the element's own. A
/// difference is a wrong computed value: stop there.
fn selfCheck(ctx: css.cascade.Context, matched: []const Matched, style: *const ComputedStyle) void {
    const difference = matched_properties_cache.differenceFromCascade(ctx, matched, style) catch return;
    if (difference) |d| switch (d) {
        .longhand => |l| std.debug.panic("matched-properties cache hit differs from the cascade in {s}", .{@tagName(l)}),
        .custom => |name| std.debug.panic("matched-properties cache hit differs from the cascade in custom property {s}", .{name}),
        .flags => std.debug.panic("matched-properties cache hit differs from the cascade in its header flags", .{}),
        .uncacheable => |deps| std.debug.panic("matched-properties cache hit for a cascade that reads its element's own inputs: {any}", .{deps}),
    };
}

/// Debug builds: a missed style after adoption (`add` may have replaced its
/// groups and custom property records with an entry's equal ones) against
/// the cascade run again - every longhand (Value.eql), every custom property
/// by name through the readers, the header flags. Unlike a hit, a miss may
/// read inputs of its own.
fn missCheck(ctx: css.cascade.Context, matched: []const Matched, style: *const ComputedStyle) void {
    const difference = matched_properties_cache.differenceFromCascade(ctx, matched, style) catch return;
    if (difference) |d| switch (d) {
        .longhand => |l| std.debug.panic("matched-properties cache adoption changed {s}", .{@tagName(l)}),
        .custom => |name| std.debug.panic("matched-properties cache adoption changed custom property {s}", .{name}),
        .flags => std.debug.panic("matched-properties cache adoption changed the header flags", .{}),
        .uncacheable => {},
    };
}

/// The @keyframes lookup a resolution gives its CSS animations
/// (css_animations.Keyframes).
const KeyframesLookup = struct {
    res: *Resolution,
    node: *NodeBase,

    fn find(context: *anyopaque, declaring_scope: u64, name: []const u8) ?animations.css_animations.Keyframes.Found {
        const self: *KeyframesLookup = @ptrCast(@alignCast(context));
        return findKeyframes(self.res, self.node, declaring_scope, name);
    }
};

/// CSS Animations 1 section 3 and CSS Scoping's tree-scoped references: the
/// @keyframes rule named `name` that an animation-name declared in the tree
/// scope `declaring_scope` (css.animation_values.List.tree_scope, the
/// winning declaration's) refers to for the element `node`. The declaring
/// tree first, then outward through each host's tree to the document - Blink
/// StyleResolver::FindKeyframesRule from the ScopedCSSName's TreeScope,
/// WebKit's nameStyleScopeOrdinal. A :host or ::slotted() rule declares in a
/// tree inside the element's, so the scope is found by its serial among the
/// trees that have sheets; a declaration of a tree with none (a style
/// attribute's) starts at the element's own tree. With the rule, the tree
/// scope it was found in: tree-scoped names in its keyframes resolve there
/// (GH #609; CSS Mixins 1 §3's <dashed-function>s).
fn findKeyframes(res: *Resolution, node: *NodeBase, declaring_scope: u64, name: []const u8) ?animations.css_animations.Keyframes.Found {
    // The document's own sheets declare in scope 0: nothing is outside them.
    if (declaring_scope == 0) return .{ .rule = keyframesIn(res, res.active.sheets.items, name) orelse return null };
    var root: *NodeBase = start: {
        for (res.active.scopes.items) |*scope| {
            if (scopeSerial(scope.root) == declaring_scope) break :start scope.root;
        }
        var r = node;
        while (r.parent_node) |p| r = p;
        break :start r;
    };
    var hops: usize = 0;
    while (hops < 64) : (hops += 1) {
        if (root.node_type == NodeBase.DOCUMENT_NODE) return .{ .rule = keyframesIn(res, res.active.sheets.items, name) orelse return null };
        if (res.active.scopeOf(root)) |scope| if (keyframesIn(res, scope.sheets.items, name)) |rule| return .{ .rule = rule, .tree_scope = scopeSerial(root) };
        if (!isShadowRoot(root)) return null;
        const host = interfaces.ShadowRoot.get_host(instanceOf(root) orelse return null) catch return null;
        var next = instance_bridge.getNodeBase(host) orelse return null;
        while (next.parent_node) |p| next = p;
        root = next;
    }
    return null;
}

/// The @keyframes rule named `name` among one tree's active `sheets`: "If
/// multiple @keyframes rules are defined with the same name, the last one in
/// document order wins" (CSS Animations 1 section 3), the highest-priority
/// cascade layer first (Cascade 5 6.4: at-rules "use the layer order when
/// resolving collisions"). Names are case-sensitive.
fn keyframesIn(res: *Resolution, sheets: []const ActiveSheet, name: []const u8) ?*style_rules.Rule {
    var best: ?*style_rules.Rule = null;
    var best_layer: u16 = 0;
    for (sheets) |*s| for (s.contents.keyframes_rules.items) |entry| {
        if (!std.mem.eql(u8, entry.rule.prelude, name)) continue;
        if (!s.contents.conditionHolds(entry.condition, &res.active.media)) continue;
        const layer: u16 = if (entry.layer) |l| s.layer_order[l] else s.import_layer orelse css.cascade.unlayered;
        if (best == null or layer >= best_layer) {
            best = entry.rule;
            best_layer = layer;
        }
    };
    return best;
}

/// The custom function lookup a resolution gives the cascade
/// (css.cascade.Context.custom_functions; CSS Mixins 1 §3).
const FunctionLookup = struct {
    res: *Resolution,
    node: *NodeBase,

    fn find(context: *anyopaque, allocator: std.mem.Allocator, declaring_scope: u64, name: []const u8) std.mem.Allocator.Error!?css.custom_functions.Function {
        const self: *FunctionLookup = @ptrCast(@alignCast(context));
        return findFunction(self.res, self.node, allocator, declaring_scope, name);
    }
};

/// CSS Mixins 1 §3 "replace a dashed function" step 1: "dereferencing the
/// dashed function's name as a tree-scoped reference" (§2.1.1: "The name of
/// a @function rule is a tree-scoped name"; CSS Scoping 3 tree-scoped
/// references) - the declaring tree first, then outward through each host's
/// tree to the document, as findKeyframes walks (Blink
/// StyleEngine::FindFunctionAcrossScopes; WebKit d0f53b880e1 and
/// 50e6a9b7f52 for :host rules).
fn findFunction(res: *Resolution, node: *NodeBase, allocator: std.mem.Allocator, declaring_scope: u64, name: []const u8) std.mem.Allocator.Error!?css.custom_functions.Function {
    if (declaring_scope == 0) return functionIn(res, res.active.sheets.items, allocator, name, 0);
    var root: *NodeBase = start: {
        for (res.active.scopes.items) |*scope| {
            if (scopeSerial(scope.root) == declaring_scope) break :start scope.root;
        }
        var r = node;
        while (r.parent_node) |p| r = p;
        break :start r;
    };
    var hops: usize = 0;
    while (hops < 64) : (hops += 1) {
        if (root.node_type == NodeBase.DOCUMENT_NODE) return functionIn(res, res.active.sheets.items, allocator, name, 0);
        if (res.active.scopeOf(root)) |scope| if (try functionIn(res, scope.sheets.items, allocator, name, scopeSerial(root))) |found| return found;
        if (!isShadowRoot(root)) return null;
        const host = interfaces.ShadowRoot.get_host(instanceOf(root) orelse return null) catch return null;
        var next = instance_bridge.getNodeBase(host) orelse return null;
        while (next.parent_node) |p| next = p;
        root = next;
    }
    return null;
}

/// The @function rule named `name` among one tree's active `sheets`: "If
/// more than one @function exists for a given name, then the rule in the
/// stronger cascade layer wins, and rules defined later win within the same
/// layer" (§2.1.1; Blink AddNameDefiningRules). Its body's declaration runs
/// whose conditional rules hold now - @media against the document's media
/// values, @container for this element's query container (§3.1 "resolve
/// function styles" step 3: values that refer to the element refer to the
/// calling context's root element) - in order, in `allocator`.
fn functionIn(res: *Resolution, sheets: []const ActiveSheet, allocator: std.mem.Allocator, name: []const u8, scope: u64) std.mem.Allocator.Error!?css.custom_functions.Function {
    var best_sheet: ?*const ActiveSheet = null;
    var best: sheet_mod.FunctionRuleData = undefined;
    var best_layer: u16 = 0;
    for (sheets) |*s| for (s.contents.function_rules.items) |entry| {
        if (!std.mem.eql(u8, entry.rule.data.function.definition.name, name)) continue;
        if (!s.contents.conditionHolds(entry.condition, &res.active.media)) continue;
        const layer: u16 = if (entry.layer) |l| s.layer_order[l] else s.import_layer orelse css.cascade.unlayered;
        if (best_sheet == null or layer >= best_layer) {
            best_sheet = s;
            best = entry;
            best_layer = layer;
        }
    };
    const sheet = best_sheet orelse return null;
    const contents = sheet.contents;
    const queries = res.containerQueries();
    var body: std.ArrayList(*const css.declarations.DeclarationBlock) = .empty;
    var container = false;
    for (contents.function_bodies.items[best.body_start..best.body_end]) |item| {
        if (contents.conditionReadsContainer(item.condition)) container = true;
        if (!contents.conditionHoldsFor(item.condition, &res.active.media, queries)) continue;
        try body.append(allocator, item.block);
    }
    return .{
        .definition = best.rule.data.function.definition,
        .tree_scope = scope,
        .body = try body.toOwnedSlice(allocator),
        .container = container,
    };
}

/// Conditional 5 §7: borrowed for one resolution. Ordinary units never
/// call the provider, and no value keeps this node or stack context.
const ContainerContext = struct { node: *NodeBase, inclusive: bool };

/// Conditional 5 §§5.1, 7 and Contain 2 §§3.1–3.2: each physical axis
/// selects an eligible flat ancestor; generated pseudos include their
/// originating element. Styles on this lineage have already been computed.
/// Q96/Q100's Chrome/Firefox/Safari probes agree with WebKit's
/// StyleLengthResolution::resolveContainerUnit: skip boxless containers.
fn containerEligibility(raw: *anyopaque, axis: css.math_values.Context.ContainerAxis) css.math_values.Context.ContainerEligibility {
    const context: *const ContainerContext = @ptrCast(@alignCast(raw));
    var slotted = false;
    var next: FlatParent = if (context.inclusive) .{ .element = context.node } else flatParent(context.node, &slotted);
    var eligible = false;
    while (next == .element) {
        const node = next.element;
        const element = instanceOf(node) orelse return .no_eligible_container;
        const state = element_style.existingOf(element) orelse return .no_eligible_container;
        const computed = (state.cached orelse return .no_eligible_container).style;
        if (computed.display().box == .none) {
            // An inner candidate has no box under display:none. A boxed
            // container farther outward may still serve a hidden consumer.
            eligible = false;
        } else if (!eligible) {
            // Conditional 5 §5.1: a size or inline-size container, with
            // or without scroll-state and anchored (Anchor Position 2 §2.1).
            const supports_axis = if (css.container_values.sizeType(computed.get(.container_type))) |kind| switch (kind) {
                .size => true,
                .inline_size => blk: {
                    const vertical = computed.keyword(.writing_mode) != .horizontal_tb;
                    break :blk axis == (if (vertical) css.math_values.Context.ContainerAxis.height else .width);
                },
            } else false;
            if (supports_axis and @import("content_visibility.zig").applies(element, computed.display())) eligible = true;
        }
        next = flatParent(node, &slotted);
    }
    return if (eligible) .eligible_geometry_unavailable else .no_eligible_container;
}

/// H-R3-ENGINE-RESOLVE. Web Animations 1 5.4.5 "applying the composited
/// result": the base style
/// (the cascade without animations), the effect stack over it, and the
/// cascade again with the composited values at the animation origin (Cascade
/// 5 6.2) - Blink's StyleCascade::ApplyAnimations after the declared
/// cascade, WebKit's base style then setAnimatedPropertiesInStyle. Null when
/// no effect applies after all (the caller cascades as usual).
///
/// `base` is the caller's (borrowed). The CSS transitions with an owning
/// element composite into a block of their own at the transitions level,
/// above every important declaration (CSS Transitions 2 4.2; Blink's
/// active_interpolations_for_transitions beside those for animations).
fn resolveAnimated(res: *Resolution, element: *runtime.Instance, pseudo: ?[]const u8, ctx: css.cascade.Context, base: *const ComputedStyle) Error!?*ComputedStyle {
    var above: AboveCascade = .{ .ctx = ctx, .matched = res.matched.items, .inherits = &res.parent_non_inherited };
    const cascader: animations.effect_stack.Cascader = .{ .context = &above, .cascadeAbove = AboveCascade.run };
    var animation_block = try animations.effect_stack.animatedBlock(res.allocator, element, pseudo, base, cascader, .animations);
    defer if (animation_block) |*b| b.deinit();
    var transition_block = try animations.effect_stack.animatedBlock(res.allocator, element, pseudo, base, cascader, .transitions);
    defer if (transition_block) |*b| b.deinit();
    if (animation_block == null and transition_block == null) return null;
    const restore = res.matched.items.len;
    defer res.matched.shrinkRetainingCapacity(restore);
    if (animation_block) |*b| try res.matched.append(res.allocator, .{ .block = b, .source = .{ .origin = .animation } });
    if (transition_block) |*b| try res.matched.append(res.allocator, .{ .block = b, .source = .{ .origin = .transition } });
    return try cascadeRecorded(res, ctx, res.matched.items);
}

/// The cascade over `matched`, recording whether it took a non-inherited
/// value from the parent (Resolution.parent_non_inherited): every cascade
/// a resolution runs - the animated one, SMIL's, @starting-style's - as
/// cascadeOrHit records its own.
fn cascadeRecorded(res: *Resolution, ctx: css.cascade.Context, matched: []const Matched) Error!*ComputedStyle {
    var deps: css.cascade.Dependencies = .{};
    var recording = ctx;
    recording.dependencies = &deps;
    const style = try css.cascade.cascade(recording, matched);
    if (deps.parent_non_inherited) res.parent_non_inherited = true;
    return style;
}

/// SVG Animations 2 2.6: the override style of `element`'s CSS property
/// animations whose values are COMPUTED on it (dom.smil.css_values: an
/// interpolated, additive or cumulative color, number or length), as
/// Gecko does it - the underlying value is the element's style without SMIL
/// (SMILCSSProperty::GetBaseValue), each from/to/by/values string a value
/// computed in the element's context (SMILCSSValueType::ValueFromString),
/// here through AboveCascade as a keyframe's is; the arithmetic is Chrome's
/// and Safari's (Blink SVGColorProperty's straight sRGB channels; ruling
/// smil2-2). The block goes into `matched` right after the specified SMIL
/// block, with the same source, so the animated cascade (resolveAnimated)
/// keeps it; `out` owns it until the resolution ends. Null when no
/// animation applies after all.
fn resolveSmil(res: *Resolution, element: *runtime.Instance, ctx: css.cascade.Context, out: *?*css.declarations.DeclarationBlock) Error!?*ComputedStyle {
    // The cascade without the SMIL override block: the underlying values.
    const without = try res.allocator.alloc(Matched, res.matched.items.len);
    defer res.allocator.free(without);
    var count: usize = 0;
    for (res.matched.items, 0..) |entry, i| {
        if (res.smil_entry == i) continue;
        without[count] = entry;
        count += 1;
    }
    const underlying = try cascadeRecorded(res, ctx, without[0..count]);
    defer underlying.destroy();
    var above: AboveCascade = .{ .ctx = ctx, .matched = without[0..count], .inherits = &res.parent_non_inherited };
    const cascader: animations.effect_stack.Cascader = .{ .context = &above, .cascadeAbove = AboveCascade.run };
    var computed = (try smil_animations.computedOverrideBlock(ctx.allocator, res.document, element, underlying, cascader)) orelse return null;
    const block = res.allocator.create(css.declarations.DeclarationBlock) catch |err| {
        computed.deinit();
        return err;
    };
    block.* = computed;
    out.* = block;
    try res.matched.append(res.allocator, .{ .block = block, .source = res.smil_source });
    res.own_blocks = true;
    return try cascadeRecorded(res, ctx, res.matched.items);
}

/// The element's cascade with one more block above every origin (5.3.2
/// "compute a property value" for a keyframe's declarations).
const AboveCascade = struct {
    ctx: css.cascade.Context,
    matched: []const Matched,
    /// Set when a keyframe's or transition's value took a non-inherited
    /// value from the parent (`inherit` in a keyframe): the resolution's
    /// Resolution.parent_non_inherited.
    inherits: *bool,

    fn run(context: *anyopaque, under: ?*const css.declarations.DeclarationBlock, block: *const css.declarations.DeclarationBlock, block_scope: u64) Error!*ComputedStyle {
        const self: *AboveCascade = @ptrCast(@alignCast(context));
        const allocator = self.ctx.allocator;
        const extended = try allocator.alloc(Matched, self.matched.len + 2);
        defer allocator.free(extended);
        @memcpy(extended[0..self.matched.len], self.matched);
        var len = self.matched.len;
        if (under) |u| {
            extended[len] = .{ .block = u, .source = .{ .origin = .animation } };
            len += 1;
        }
        // GH #609: the keyframe block's declarations resolve tree-scoped
        // names in its @keyframes rule's tree (CSS Scoping 3).
        extended[len] = .{ .block = block, .source = .{ .origin = .transition, .tree_scope = .{ .serial = block_scope } } };
        var deps: css.cascade.Dependencies = .{};
        var recording = self.ctx;
        recording.dependencies = &deps;
        const style = try css.cascade.cascade(recording, extended[0 .. len + 1]);
        if (deps.parent_non_inherited) self.inherits.* = true;
        return style;
    }
};

/// A url() substituted into a value, parsed against `base` (the consuming
/// declaration's base URL); null when it does not parse (it stays as
/// written).
fn substitutedUrl(context: *const anyopaque, allocator: Allocator, base: []const u8, url: []const u8) ?[]u8 {
    const element: *runtime.Instance = @ptrCast(@alignCast(@constCast(context)));
    const webidl = @import("webidl");
    const base_arg = if (base.len > 0) webidl.Opt(runtime.USVString).passed(base) else webidl.Opt(runtime.USVString).notPassed();
    const parsed = (interfaces.URL.call_static_parse(element, url, base_arg) catch null) orelse return null;
    defer runtime.Instance.deinit(parsed);
    const href = interfaces.URL.get_href(parsed) catch return null;
    defer element.ctx.allocator.free(href);
    return allocator.dupe(u8, href) catch null;
}

/// Values 5 §10: DOM elements only, one-based, using the originating node
/// for pseudo-elements. Blink CSSMathSiblingFunctionValue uses the same
/// DOM sibling relation; Q44 follows the newer outer-scope zero rule.
/// The two-pass fill follows selector_matching's NthIndexCache design,
/// but scalar records live on ElementStyle across separate style reads.
pub fn treeCounts(context: *anyopaque) css.math_values.TreeCounts {
    const node: *NodeBase = @ptrCast(@alignCast(context));
    const parent = node.parent_node orelse return .{ .index = 1, .count = 1 };
    // The element's style reads its position from both ends: its parent's
    // children are affected by positional rules (Blink schedules its
    // TreeCountingInvalidationSet with the :nth-* flags,
    // StyleEngine::ScheduleNthPseudoInvalidations). An element parent only:
    // the invalidation never handles a change under a Document or a shadow
    // root.
    if (parent.node_type == NodeBase.ELEMENT_NODE) if (instanceOf(parent)) |parent_element| if (element_style.of(parent_element)) |state| {
        state.structure.forward = true;
        state.structure.backward = true;
    };
    const element = instanceOf(node);
    const document = if (element) |e| interfaces.Node.get_ownerDocument(e) catch null else null;
    const version = if (document) |d| refcount.treeVersion(d) else null;
    const address = if (document) |d| @intFromPtr(d) else 0;
    const generation = if (document) |d| runtime.SlabAllocator.generationOf(d) else 0;
    if (version) |v| if (element) |e| if (element_style.existingOf(e)) |state| if (state.sibling_counts) |cached| {
        if (cached.matches(address, generation, v)) return cached.value;
    };
    var counts: css.math_values.TreeCounts = .{ .index = 1, .count = 0 };
    var next = parent.firstChild();
    while (next) |sibling| : (next = sibling.next_sibling) {
        if (sibling.node_type != NodeBase.ELEMENT_NODE) continue;
        counts.count += 1;
        if (sibling == node) counts.index = counts.count;
    }
    // Count first, then fill every sibling with the same total. A failed
    // cache allocation leaves the stack answer intact and no node is kept.
    if (version) |v| {
        var index: usize = 0;
        next = parent.firstChild();
        while (next) |sibling| : (next = sibling.next_sibling) {
            if (sibling.node_type != NodeBase.ELEMENT_NODE) continue;
            index += 1;
            const sibling_element = instanceOf(sibling) orelse continue;
            const state = element_style.of(sibling_element) orelse continue;
            _ = state.cacheSiblingCounts(.{
                .value = .{ .index = index, .count = counts.count },
                .document_address = address,
                .document_generation = generation,
                .tree_version = v,
            });
        }
    }
    return counts;
}

/// Values 5 §9.4: borrowed only while the cascade computes this element.
/// The key owns its names; neither the hash nor the computed value retains
/// this stack context, an element pointer, or the pseudo name.
const RandomContext = struct {
    engine: *StyleEngine,
    identity: css.random_values.Identity,
};

fn randomBase(context: *anyopaque, key: css.random_values.CacheKey) Allocator.Error!f64 {
    const input: *RandomContext = @ptrCast(@alignCast(context));
    const rare = try input.engine.ensureRare();
    if (rare.random_seed == null) {
        var seed: [32]u8 = undefined;
        @import("platform").fillRandom(&seed);
        rare.random_seed = seed;
    }
    return css.random_values.baseValue(rare.random_seed.?, key, input.identity);
}

/// attr() on a pseudo-element reads its originating element. The cascade
/// calls this synchronously; no computed value keeps the context pointer.
fn contentAttribute(context: *const anyopaque, name: []const u8) ?[]const u8 {
    const element: *const runtime.Instance = @ptrCast(@alignCast(context));
    const value = element_data.of(@constCast(element)) orelse return null;
    const document = interfaces.Node.get_ownerDocument(@constCast(element)) catch null;
    const is_html = std.mem.eql(u8, value.namespaceSlice() orelse "", html_namespace) and
        (if (document) |owner| document_internals.getDocumentType(owner) == .html else false);
    var it = value.attributeIterator();
    while (it.next()) |entry| {
        if (entry.namespace_uri != null) continue;
        const matches = if (is_html) std.ascii.eqlIgnoreCase(entry.local_name, name) else std.mem.eql(u8, entry.local_name, name);
        if (matches) return entry.value;
    }
    return null;
}

/// Values 5 §8.7, CSS Scoping (csswg-drafts#12721): a ::part reference
/// reads the host in its declaration's scope, including exportparts. A
/// slotted or :host declaration names an inner scope, not an ancestor of
/// the real element, and therefore keeps that element. No pointer escapes.
fn attributeOrigin(element: *runtime.Instance, declaration_scope: u64) *runtime.Instance {
    var candidate = element;
    while (true) {
        var root = instance_bridge.getNodeBase(candidate) orelse return element;
        while (root.parent_node) |parent| root = parent;
        if (scopeSerial(root) == declaration_scope) return candidate;
        if (!isShadowRoot(root)) return element;
        candidate = interfaces.ShadowRoot.get_host(instanceOf(root) orelse return element) catch return element;
    }
}

/// Namespace-aware, declaration-scoped lookup for the shared attr Host.
/// The legacy get(name) remains available to existing content callers.
fn scopedContentAttribute(context: *const anyopaque, declaration_scope: u64, map: ?*const css.substitution.NamespaceMap, prefix: ?[]const u8, name: []const u8) ?css.substitution.Attribute {
    const styled: *const runtime.Instance = @ptrCast(@alignCast(context));
    const element = attributeOrigin(@constCast(styled), declaration_scope);
    const namespace = if (prefix) |p| (map orelse return null).lookup(p) orelse return null else "";
    const data = element_data.of(element) orelse return null;
    const document = interfaces.Node.get_ownerDocument(element) catch null;
    const is_html = std.mem.eql(u8, data.namespaceSlice() orelse "", html_namespace) and
        (if (document) |owner| document_internals.getDocumentType(owner) == .html else false);
    var iterator = data.attributeIterator();
    while (iterator.next()) |entry| {
        if (!std.mem.eql(u8, namespace, entry.namespace_uri orelse "")) continue;
        const matches = if (is_html) std.ascii.eqlIgnoreCase(entry.local_name, name) else std.mem.eql(u8, entry.local_name, name);
        if (!matches) continue;
        return .{
            .origin = @intFromPtr(element),
            .value = entry.value,
            .namespace = if (namespace.len == 0) null else entry.namespace_uri,
            .local_name = entry.local_name,
        };
    }
    return null;
}

// ============================================================================
// Container queries (CSS Conditional 5 5.4, 6.2)
// ============================================================================

/// The element whose rules collectMatched matches (Resolution.query_subject).
const QuerySubject = struct {
    node: *NodeBase,
    /// A pseudo-element of `node`: its originating element is the first
    /// candidate query container ("generated pseudos include their
    /// originating element", as containerEligibility reads 5.1).
    pseudo: bool,
};

/// A selected query container: the element and its computed style (cached:
/// the lineage resolves root-down, so an ancestor's style is current before
/// its descendants' rules are matched).
const QueryContainer = struct {
    element: *runtime.Instance,
    style: *const ComputedStyle,
};

/// sheet.ContainerQueries' `holds` for the resolution's subject: an
/// @container rule's <container-condition>#, "true if any of its component
/// <container-condition>s are true" (5.4), each selecting its own query
/// container. Out of memory, a condition is not true.
fn containerHolds(context: *anyopaque, compiled: *const css.container_queries.Compiled) bool {
    const res: *Resolution = @ptrCast(@alignCast(context));
    const subject = res.query_subject orelse return false;
    for (compiled.conditions) |condition| {
        if (containerConditionHolds(res, subject, condition) catch false) return true;
    }
    return false;
}

/// One <container-condition> (5.4): "the query container to be queried is
/// selected from among the element's ancestor query containers that are
/// established as a valid query container for all the container features
/// in the <container-query>. If the <container-query> contains unknown or
/// unsupported container features, no query container will be selected
/// ... The <container-name> filters the set of query containers considered
/// to just those with a matching query container name." With no eligible
/// ancestor the query is unknown; with no <container-query> the container
/// is eligible "as long as the <container-name> matches".
fn containerConditionHolds(res: *Resolution, subject: QuerySubject, condition: css.container_queries.CompiledCondition) anyerror!bool {
    if (condition.needs.unknown) return false;
    const container = queryContainer(subject, condition.name, condition.needs) orelse return false;
    const holds = if (condition.query) |query| blk: {
        var evaluation: ContainerEvaluation = .{ .res = res, .container = container };
        break :blk (try css.container_queries.Compiled.evaluate(query, &evaluation)) == .true;
    } else true;
    // The probe: this rule's @container selected the probed container.
    if (res.container_probe) |probe| if (holds and container.element == probe.container) {
        probe.pending = true;
    };
    return holds;
}

/// What `queriesContainer` asks of one resolution: whether a rule that
/// matched the element had an @container whose query container is
/// `container` (Blink's InspectorDOMAgent::ContainerQueriedByElement walks
/// the matched rules' parent @container rules for the same answer).
pub const ContainerProbe = struct {
    container: *runtime.Instance,
    /// The rule being matched now selected the container.
    pending: bool = false,
    /// A matched rule did.
    hit: bool = false,
};

/// Whether `element`'s style queries `container`: one of the style rules
/// that match it sits in an @container rule whose query container, for
/// this element, is `container` (CDP's
/// DOM.getQueryingDescendantsForContainer; Blink's
/// ContainerQueriedByElement). Read only: the element's rules are matched
/// once more with the probe set, and nothing is cached from it.
pub fn queriesContainer(element: *runtime.Instance, container: *runtime.Instance) bool {
    // The element's (and its ancestors') styles first: the query containers
    // are read from their cached styles.
    _ = (resolvedStyle(element, null) catch return false) orelse return false;
    const node = instance_bridge.getNodeBase(element) orelse return false;
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return false;
    const engine = hooks.engineOf(document) orelse return false;
    const state = element_style.of(element) orelse return false;
    engine.enterResolution();
    defer engine.resolving = false;
    const active = engine.ensureActive(document) catch return false;
    var probe: ContainerProbe = .{ .container = container };
    const singletons = singletonState(document);
    var res: Resolution = .{
        .allocator = engine.allocator,
        .document = document,
        .engine = engine,
        .active = active,
        .key = .{ .tree_version = engine.styleTreeVersion(document), .generation = readGeneration(engine, document), .slot_version = engine.slotVersion(), .singletons = singletons.key },
        .focused_element = singletons.focused,
        .container_probe = &probe,
    };
    defer res.deinit();
    var reads: selector_matching.StateReads = .{};
    collectMatched(&res, element, node, state, null, &reads) catch return false;
    return probe.hit;
}

/// Active stylesheets of `document` (document tree, shadow trees, and
/// watched top-level sheets including disabled / non-matching-media sheets),
/// deduplicated in document order. Read-only, for CDP `CSS.enable` /
/// `CSS.styleSheetAdded`.
pub fn activeStyleSheets(allocator: Allocator, document: *runtime.Instance) Error![]inspect_mod.ActiveSheetEntry {
    const engine = hooks.engineOf(document) orelse return &.{};
    engine.enterResolution();
    defer engine.resolving = false;
    const active = try engine.ensureActive(document);
    var out: std.ArrayList(inspect_mod.ActiveSheetEntry) = .empty;
    errdefer out.deinit(allocator);
    const appendUnique = struct {
        fn add(a: Allocator, list: *std.ArrayList(inspect_mod.ActiveSheetEntry), rec: *SheetRecord, is_shadow: bool) Error!void {
            for (list.items) |existing| if (existing.record == rec) return;
            try list.append(a, .{ .record = rec, .is_shadow = is_shadow });
        }
    }.add;
    for (active.sheets.items) |s| try appendUnique(allocator, &out, s.record, false);
    for (active.watched.items) |w| try appendUnique(allocator, &out, w.record, false);
    for (active.scopes.items) |scope| {
        for (scope.sheets.items) |s| try appendUnique(allocator, &out, s.record, true);
    }
    return out.toOwnedSlice(allocator);
}

const inspected_pseudos = [_][]const u8{
    "before",
    "after",
    "marker",
    "first-line",
    "first-letter",
    "selection",
    "placeholder",
    "backdrop",
};

/// Read-only inspection of all matched CSS rules, presentational hints,
/// pseudo-element rules, referenced `@keyframes` rules, active `@property`
/// rules, and `CSS.registerProperty` registrations for `element`.
/// Used by CDP `CSS.getMatchedStylesForNode` and `CSS.getInlineStylesForNode`.
pub fn inspectMatchedRules(allocator: Allocator, element: *runtime.Instance) Error!inspect_mod.Inspection {
    // Ensure lineage styles are resolved so @container style queries and
    // computed animation-name are current.
    _ = (try resolvedStyle(element, null)) orelse return .{};
    const node = instance_bridge.getNodeBase(element) orelse return .{};
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return .{};
    const engine = hooks.engineOf(document) orelse return .{};
    const state = element_style.of(element) orelse return .{};
    const registry = try engine.propertyRegistry(document);
    engine.enterResolution();
    defer engine.resolving = false;
    const active = try engine.ensureActive(document);

    var collector: inspect_mod.Collector = .{ .allocator = allocator };
    defer collector.deinit();

    const singletons = singletonState(document);
    var res: Resolution = .{
        .allocator = engine.allocator,
        .document = document,
        .engine = engine,
        .active = active,
        .key = .{ .tree_version = engine.styleTreeVersion(document), .generation = readGeneration(engine, document), .slot_version = engine.slotVersion(), .singletons = singletons.key },
        .focused_element = singletons.focused,
        .inspect_collector = &collector,
    };
    defer res.deinit();

    var result: inspect_mod.Inspection = .{};
    errdefer result.deinit(allocator);

    var reads: selector_matching.StateReads = .{};
    try collectMatched(&res, element, node, state, null, &reads);
    result.matched_rules = try collector.buildMatchedRules(allocator);
    if (collector.presentation_hints.items.len > 0) {
        result.presentation_hints = try allocator.dupe(*const css.declarations.DeclarationBlock, collector.presentation_hints.items);
    }

    // Pseudo-element matched rules.
    var pseudos: std.ArrayList(inspect_mod.PseudoMatches) = .empty;
    errdefer {
        for (pseudos.items) |pm| {
            for (pm.matches) |m| allocator.free(m.matching_selectors);
            if (pm.matches.len > 0) allocator.free(pm.matches);
        }
        pseudos.deinit(allocator);
    }
    for (inspected_pseudos) |pseudo_name| {
        res.matched.clearRetainingCapacity();
        collector.reset();
        try collectMatched(&res, element, node, state, pseudo_name, &reads);
        if (collector.raw.items.len > 0) {
            const pm_rules = try collector.buildMatchedRules(allocator);
            try pseudos.append(allocator, .{ .pseudo_type = pseudo_name, .matches = pm_rules });
        }
    }
    if (pseudos.items.len > 0) {
        result.pseudo_matches = try pseudos.toOwnedSlice(allocator);
    }

    // Referenced @keyframes rules (from computed animation-name).
    if (state.cached) |cached| {
        const anim_names = cached.style.get(.animation_name);
        if (anim_names == .animation_list) {
            var kf_list: std.ArrayList(inspect_mod.KeyframesEntry) = .empty;
            errdefer kf_list.deinit(allocator);
            for (anim_names.animation_list.items.items) |item| {
                if (item != .name) continue;
                if (findKeyframesEntry(&res, node, anim_names.animation_list.tree_scope.serial, item.name)) |entry| {
                    var dup = false;
                    for (kf_list.items) |k| if (k.rule == entry.rule) {
                        dup = true;
                        break;
                    };
                    if (!dup) try kf_list.append(allocator, entry);
                }
            }
            if (kf_list.items.len > 0) {
                result.keyframes_rules = try kf_list.toOwnedSlice(allocator);
            }
        }
    }

    // Active @property rules.
    {
        var prop_rules: std.ArrayList(inspect_mod.PropertyRuleEntry) = .empty;
        errdefer prop_rules.deinit(allocator);
        for (active.sheets.items) |*s| {
            for (s.contents.property_rules.items) |entry| {
                if (!s.contents.conditionHoldsFor(entry.condition, &active.media, null)) continue;
                try prop_rules.append(allocator, .{ .rule = entry.rule, .sheet = s.record });
            }
        }
        if (prop_rules.items.len > 0) {
            result.property_rules = try prop_rules.toOwnedSlice(allocator);
        }
    }

    // Script-registered custom properties (`CSS.registerProperty`).
    if (registry) |reg| {
        if (reg.scripted.entries.count() > 0) {
            var regs: std.ArrayList(inspect_mod.RegisteredPropertyEntry) = .empty;
            errdefer regs.deinit(allocator);
            var it = reg.scripted.entries.valueIterator();
            while (it.next()) |rec_ptr| {
                const rec = rec_ptr.*;
                try regs.append(allocator, .{
                    .name = rec.name,
                    .syntax = rec.syntax_text,
                    .inherits = rec.inherits,
                    .initial_value = rec.initial_text,
                });
            }
            result.registered_properties = try regs.toOwnedSlice(allocator);
        }
    }

    return result;
}

fn findKeyframesEntry(res: *Resolution, node: *NodeBase, declaring_scope: u64, name: []const u8) ?inspect_mod.KeyframesEntry {
    if (declaring_scope == 0) return keyframesEntryIn(res, res.active.sheets.items, name);
    var current: ?*NodeBase = node;
    while (current) |n| {
        var root = n;
        while (root.parent_node) |p| root = p;
        if (scopeSerial(root) == declaring_scope) {
            if (root.node_type == NodeBase.DOCUMENT_NODE) return keyframesEntryIn(res, res.active.sheets.items, name);
            if (res.active.scopeOf(root)) |scope| {
                if (keyframesEntryIn(res, scope.sheets.items, name)) |entry| return entry;
            }
            // SVG 2 5.5.3: a use-element shadow tree cloned from another
            // document has that document's sheets (collectMatched). They
            // were made active when its instance matched them; a failure to
            // make them so now finds no @keyframes there.
            if (svg_use_shadow.ruleSourceOf(root)) |source| if (source == .document) {
                const sheets = otherDocumentSheets(res, source.document) catch &.{};
                if (keyframesEntryIn(res, sheets, name)) |entry| return entry;
            };
            break;
        }
        if (isShadowRoot(root)) {
            const host = interfaces.ShadowRoot.get_host(instanceOf(root) orelse break) catch break;
            current = instance_bridge.getNodeBase(host);
        } else break;
    }
    return keyframesEntryIn(res, res.active.sheets.items, name);
}

fn keyframesEntryIn(res: *Resolution, sheets: []const ActiveSheet, name: []const u8) ?inspect_mod.KeyframesEntry {
    var best: ?inspect_mod.KeyframesEntry = null;
    var best_layer: u16 = 0;
    for (sheets) |*s| for (s.contents.keyframes_rules.items) |entry| {
        if (!std.mem.eql(u8, entry.rule.prelude, name)) continue;
        if (!s.contents.conditionHoldsFor(entry.condition, &res.active.media, null)) continue;
        const layer = if (entry.layer) |l| s.layer_order[l] else s.import_layer orelse css.cascade.unlayered;
        if (best == null or layer >= best_layer) {
            best = .{ .rule = entry.rule, .sheet = s.record };
            best_layer = layer;
        }
    };
    return best;
}

/// The nearest flat-tree ancestor - the originating element first for a
/// pseudo-element - that is a valid query container for `needs` and, with a
/// name, lists it in its container-name (5.1-5.2): every element is a style
/// container (container-type: normal "remains a query container for
/// container style queries"); a size feature needs a size or inline-size
/// container, scroll-state() a scroll-state one.
fn queryContainer(subject: QuerySubject, name: []const u8, needs: css.container_queries.Needs) ?QueryContainer {
    var slotted = false;
    var next: FlatParent = if (subject.pseudo) .{ .element = subject.node } else flatParent(subject.node, &slotted);
    while (next == .element) {
        const node = next.element;
        const element = instanceOf(node) orelse return null;
        const state = element_style.existingOf(element) orelse return null;
        const style = (state.cached orelse return null).style;
        if (eligibleQueryContainer(style, name, needs)) return .{ .element = element, .style = style };
        next = flatParent(node, &slotted);
    }
    return null;
}

/// The pseudo-elements an element generates boxes for, of those CDP's DOM
/// domain reports (Blink keeps a PseudoElement node for each:
/// ForEachSupportedPseudo's before, after, marker, backdrop).
pub const GeneratedPseudos = packed struct(u4) {
    before: bool = false,
    after: bool = false,
    marker: bool = false,
    backdrop: bool = false,
};

/// Which pseudo-elements `element` has now, as Blink decides at its style
/// recalc whether to make a PseudoElement (Element::UpdatePseudoElement:
/// CanGeneratePseudoElement - the element has a computed style that is not
/// display: none - and PseudoElementLayoutObjectIsNeeded - the
/// pseudo-element's own display is not none and, for ::before and ::after,
/// its content is not none or normal; ::marker only on a list item, its
/// content not none; ::backdrop only in the top layer). Read only: styles
/// are resolved as getComputedStyle would. CDP's DOM agents ask (lane
/// cdpd1).
pub fn generatedPseudos(element: *runtime.Instance) GeneratedPseudos {
    return generatedPseudosWith(element, true);
}

/// generatedPseudos as a layout needs them: an outside ::marker takes no
/// space in its list item's flow (CSS Lists 3 3.1; Blink places it beside
/// the first line, outside the content box), so only an inside marker is
/// looked at - an outside one's style is never resolved for a geometry
/// read (the platform layout's LayoutSource.children).
pub fn generatedPseudosForLayout(element: *runtime.Instance) GeneratedPseudos {
    return generatedPseudosWith(element, false);
}

fn generatedPseudosWith(element: *runtime.Instance, outside_markers: bool) GeneratedPseudos {
    const style = (resolvedStyle(element, null) catch null) orelse return .{};
    const state = element_style.existingOf(element) orelse return .{};
    const cached = state.cached orelse return .{};
    if (!cached.rendered) return .{};
    const display = style.display();
    if (display.box == .none) return .{};
    var out: GeneratedPseudos = .{};
    // ::before and ::after only where a rule with content can match the
    // element (Cached.generated, a superset): elsewhere neither has a box,
    // and resolving their styles to find that out costs two resolutions per
    // element on every full read (Blink's Element::CanGeneratePseudoElement
    // asks the same bits first). A list item's ::marker always may: the
    // user agent's list-style makes it.
    if (cached.generated.before) out.before = pseudoGenerates(element, "before", true);
    if (cached.generated.after) out.after = pseudoGenerates(element, "after", true);
    if (display.list_item and (outside_markers or style.keyword(.list_style_position) == .inside)) out.marker = pseudoGenerates(element, "marker", false);
    if (inTopLayerOf(element) and style.keyword(.overlay) == .auto) out.backdrop = pseudoGenerates(element, "backdrop", false);
    return out;
}

/// The pseudo-element `name` of `element` has a box: its display is not
/// none, and its content generates something - a list for ::before and
/// ::after (none and normal compute to nothing there), anything but none
/// otherwise.
fn pseudoGenerates(element: *runtime.Instance, comptime name: []const u8, comptime needs_list: bool) bool {
    const style = (resolvedStyle(element, name) catch null) orelse return false;
    if (style.display().box == .none) return false;
    const content = style.get(.content);
    if (content == .content) return true;
    if (needs_list) return false;
    return !(content == .keyword and content.keyword == .none);
}

fn inTopLayerOf(element: *runtime.Instance) bool {
    const layer = (top_layer_mod.ofElement(element, false) catch null) orelse return false;
    return layer.inTopLayer(element);
}

/// What CDP's DOM.getContainerForNode asks for (Blink's ContainerSelector
/// from its params): a container name, the axes a size query would read,
/// and the scroll-state and anchored container types.
pub const ContainerRequest = struct {
    name: []const u8 = "",
    physical_horizontal: bool = false,
    physical_vertical: bool = false,
    logical_inline: bool = false,
    logical_block: bool = false,
    scroll_state: bool = false,
    anchored: bool = false,
};

/// The element's query container for `request` (CDP DOM.getContainerForNode:
/// Blink's StyleResolver::FindContainerForElement ->
/// ContainerQueryEvaluator::FindContainer): the nearest flat-tree ancestor
/// whose computed container-name lists the name (any, with none) and whose
/// container-type has every type the request selects
/// (ContainerSelector::Type: a physical axis is the candidate's inline or
/// block axis by its writing mode; inline needs inline-size or size, block
/// needs size). Read only: styles are resolved as getComputedStyle would.
/// No anchored container type exists here, so a request for one finds none.
pub fn findQueryContainer(element: *runtime.Instance, request: ContainerRequest) ?*runtime.Instance {
    if (request.anchored) return null;
    const node = instance_bridge.getNodeBase(element) orelse return null;
    var slotted = false;
    var next = flatParent(node, &slotted);
    while (next == .element) {
        const candidate = instanceOf(next.element) orelse return null;
        const style = (resolvedStyle(candidate, null) catch null) orelse return null;
        if (requestMatches(style, request)) return candidate;
        next = flatParent(next.element, &slotted);
    }
    return null;
}

fn requestMatches(style: *const ComputedStyle, request: ContainerRequest) bool {
    if (request.name.len != 0 and !css.container_values.namesContain(style.get(.container_name), request.name)) return false;
    const horizontal = switch (style.keyword(.writing_mode)) {
        .vertical_rl, .vertical_lr, .sideways_rl, .sideways_lr => false,
        else => true,
    };
    const inline_axis = request.logical_inline or (if (horizontal) request.physical_horizontal else request.physical_vertical);
    const block_axis = request.logical_block or (if (horizontal) request.physical_vertical else request.physical_horizontal);
    const container_type = style.get(.container_type);
    const size = css.container_values.sizeType(container_type);
    if (inline_axis and size == null) return false;
    if (block_axis and size != .size) return false;
    if (request.scroll_state and !css.container_values.hasScrollState(container_type)) return false;
    return true;
}

fn eligibleQueryContainer(style: *const ComputedStyle, name: []const u8, needs: css.container_queries.Needs) bool {
    if (name.len != 0 and !css.container_values.namesContain(style.get(.container_name), name)) return false;
    const container_type = style.get(.container_type);
    if (needs.size and css.container_values.sizeType(container_type) == null) return false;
    if (needs.scroll_state and !css.container_values.hasScrollState(container_type)) return false;
    return true;
}

/// A container style query (6.2) against a selected query container: its
/// computed values, and query values "computed with respect to the query
/// container". Custom properties only, as all three engines ship them
/// (container_queries.featureName; a standard property's feature is
/// unknown, if_function.isQueryableStyleFeature).
const ContainerEvaluation = struct {
    res: *Resolution,
    container: QueryContainer,

    /// A style() query of the compiled condition (container_queries.Node).
    pub fn styleQuery(self: *ContainerEvaluation, query: *const css.if_function.StyleQuery) anyerror!css.container_queries.Truth {
        return query.evaluate(self) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => .false,
        };
    }

    /// One <style-feature>, for if_function's expression tree.
    pub fn evaluate(self: *ContainerEvaluation, feature: css.if_function.StyleFeature) Error!css.if_function.Truth {
        var arena = std.heap.ArenaAllocator.init(self.res.allocator);
        defer arena.deinit();
        const a = arena.allocator();
        switch (feature) {
            // "A style feature without a value evaluates to true if the
            // computed value is different from the initial value for the
            // given property."
            .boolean => |name| {
                const value = self.container.style.customValue(name) orelse return .false;
                if (self.registration(name)) |entry| {
                    if (entry.initial) |initial| if (css.cascade.tokensEqual(value.computed().text, initial.computed().text)) return .false;
                }
                return .true;
            },
            // "evaluates to true if the computed value of the given property
            // on the query container matches the given value (which is also
            // computed with respect to the query container)".
            .plain => |plain| {
                const current = self.container.style.customValue(plain.name);
                if (css.custom_properties.cssWideKeyword(plain.value)) |keyword| {
                    // "The remaining non-cascade-dependent CSS-wide keywords
                    // are computed with respect to the query container";
                    // revert and revert-layer make the query false.
                    const expected: ?*css.custom_properties.Text = switch (keyword) {
                        .initial => if (self.registration(plain.name)) |entry| entry.initial else null,
                        .inherit, .unset => self.parentValue(plain.name),
                        .revert, .revert_layer, .revert_rule => return .false,
                    };
                    if (current == null or expected == null) return if (current == null and expected == null) .true else .false;
                    return if (css.cascade.tokensEqual(current.?.computed().text, expected.?.computed().text)) .true else .false;
                }
                const value = current orelse return .false;
                const query = (try self.substitute(a, plain.value)) orelse return .false;
                // TODO(maj3): a registered property with a syntax compares
                // its query value computed under the registration (as if()
                // does, cascade.Builder.queryValueMatchesCallback); here the
                // substituted tokens are compared.
                return if (css.cascade.tokensEqual(value.computed().text, query)) .true else .false;
            },
            // 6.2 "To evaluate a <style-range>": a custom property name is
            // substituted as var() would, other operands substituted, each
            // parsed as one numeric value (else false), and compared.
            .range => |range| {
                var values: [3]css.substitution.Numeric = undefined;
                const math = self.mathContext();
                for (range.operands, 0..) |operand, i| {
                    const text = if (std.mem.startsWith(u8, operand, "--") and css.custom_properties.isName(operand))
                        (self.container.style.customValue(operand) orelse return .false).computed().text
                    else
                        (try self.substitute(a, operand)) orelse return .false;
                    values[i] = (try css.cascade.numericOperand(a, text, math)) orelse return .false;
                }
                return css.if_function.compareRange(values[0..range.operands.len], range.comparisons);
            },
        }
    }

    fn registration(self: *const ContainerEvaluation, name: []const u8) ?*const css.registered_properties.Snapshot.Entry {
        const snapshot = self.container.style.registered orelse return null;
        return snapshot.find(name);
    }

    /// The container's parent's computed value of `name` (inherit and unset:
    /// custom properties inherit), or the initial value at the root.
    fn parentValue(self: *const ContainerEvaluation, name: []const u8) ?*css.custom_properties.Text {
        const node = instance_bridge.getNodeBase(self.container.element) orelse return null;
        var slotted = false;
        const parent = switch (flatParent(node, &slotted)) {
            .element => |p| p,
            else => return if (self.registration(name)) |entry| entry.initial else null,
        };
        const element = instanceOf(parent) orelse return null;
        const state = element_style.existingOf(element) orelse return null;
        const cached = state.cached orelse return null;
        return cached.style.customValue(name);
    }

    /// `text` with its arbitrary substitution functions substituted for the
    /// query container: var() reads its computed custom properties, attr()
    /// its attributes. Null for the guaranteed-invalid value.
    fn substitute(self: *ContainerEvaluation, a: Allocator, text: []const u8) Error!?[]const u8 {
        const source = css.substitution.originalText(text);
        if (!css.substitution.mentionsFunction(source)) return source;
        const nodes = css.substitution.parse(a, source) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return null,
        };
        const host: css.substitution.Host = .{
            .context = self,
            .custom_value = customValueOfContainer,
            .attribute = attributeOfContainer,
            .math = self.mathContext(),
        };
        const rendered = css.substitution.substituteAndRender(a, nodes, host, .{}) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return null,
        };
        return rendered.text;
    }

    fn customValueOfContainer(context: *anyopaque, name: []const u8) css.substitution.Error!?css.substitution.Computed {
        const self: *ContainerEvaluation = @ptrCast(@alignCast(context));
        const value = self.container.style.customValue(name) orelse return null;
        return value.computed();
    }

    fn attributeOfContainer(context: *anyopaque, declaration_scope: u64, map: ?*const css.substitution.NamespaceMap, prefix: ?[]const u8, local_name: []const u8) ?css.substitution.Attribute {
        const self: *ContainerEvaluation = @ptrCast(@alignCast(context));
        _ = declaration_scope;
        // The container's own attribute: the query value is computed with
        // respect to the query container, which is no declaration's
        // shadow-scoped element.
        return scopedContentAttribute(self.container.element, scopeSerial(rootOf(self.container.element) orelse return null), map, prefix, local_name);
    }

    /// The container's font metrics for em and lh, the root's for rem and
    /// rlh, the viewport for the viewport units (Values 4 6.1).
    fn mathContext(self: *const ContainerEvaluation) css.math_values.Context {
        const style_ = self.container.style;
        const em = style_.get(.font_size).length.value;
        const mode = style_.keyword(.writing_mode);
        return .{
            .font_size = em,
            .root_font_size = self.res.root_font_size,
            .line_height = switch (style_.get(.line_height)) {
                .length => |length| length.value,
                .number => |number| number * em,
                else => em * 1.2,
            },
            .root_line_height = self.res.root_line_height,
            .vertical = mode == .vertical_rl or mode == .vertical_lr,
            .upright = style_.keyword(.text_orientation) == .upright,
            .root_vertical = self.res.root_vertical,
            .root_upright = self.res.root_upright,
            .viewport_vertical = mode != .horizontal_tb,
            .viewport_width = self.res.active.media.width,
            .viewport_height = self.res.active.media.height,
        };
    }
};

/// `data`'s class tokens - its class value's distinct tokens, from the
/// values table's token list (attribute_values.Table.classNames, made on the
/// value's first class read; a one-token value is its own token) - in
/// `buffer`, for the rule buckets (sheet.ElementKeys.classes). Null when
/// there is no token list to read (no values table, no memory to make one)
/// or more tokens than `buffer` holds: the buckets split the value then.
fn classTokensOf(data: element_data.View, buffer: [][]const u8) ?[]const []const u8 {
    const id = data.classId();
    if (id == .empty) return buffer[0..0];
    const table = attribute_values.classTable(data.scope) orelse return null;
    if (id.isOneToken()) {
        buffer[0] = table.get(id).bytes();
        return buffer[0..1];
    }
    const names = table.classNames(id) catch return null;
    const tokens = names.tokens();
    if (tokens.len > buffer.len) return null;
    for (tokens, 0..) |token, i| buffer[i] = table.get(token).bytes();
    return buffer[0..tokens.len];
}

/// A point in a document's style history the resource selection steps
/// (resource_loading.renderingSteps) compare against: a style serial taken
/// then, and the cache key every style resolved at that point would carry.
/// GitHub #119 ([ruling load119-6]): a rendering step selected the CSS
/// images and fonts of EVERY element after any DOM change, reading each
/// element's style again - on theguardian.com the two walks held 22% of the
/// window agent's thread. Blink selects an element's images as that
/// element's style is resolved (StyleResolver::ResolveStyle ends with
/// state.LoadPendingResources(), ElementStyleResources::LoadPendingImages:
/// core/css/resolver/style_resolver.cc and element_style_resources.cc,
/// chromium main 73258034a2; read for the design), so an element whose
/// style did not change is not looked at again. Here a step skips the
/// elements whose style is the one it had at the previous step's mark.
pub const StyleMark = struct {
    serial: u32,
    key: element_style.Key,
    focused: ?*runtime.Instance,
};

/// A mark of `document`'s styles now (StyleMark), or null when it has no
/// style engine or none of its styles was ever read. Takes a style serial:
/// every style resolved after it carries a later one.
pub fn styleMark(document: *runtime.Instance) ?StyleMark {
    const engine = hooks.engineOf(document) orelse return null;
    if (engine.active == null) return null;
    const singletons = singletonState(document);
    const key: element_style.Key = .{ .tree_version = engine.styleTreeVersion(document), .generation = readGeneration(engine, document), .slot_version = engine.slotVersion(), .singletons = singletons.key };
    const serial = animations.effect_stack.nextStyleSerial(document.ctx);
    // A realm with no animation registry counts no serials: nothing can be
    // told unchanged there.
    if (serial == 0) return null;
    return .{ .serial = @truncate(serial), .key = key, .focused = singletons.focused };
}

/// Whether `element`'s style is the one it had at `since`: cached, valid
/// under `now`'s key, not invalidated, not volatile, with no running
/// effect, resolved before `since` was taken, and resolved under its
/// flat-tree parent's current style - and its cached ::before and ::after
/// styles the same. The caller walks the document in tree order and reads
/// (computedStyle) every element this says no to, so a parent resolved
/// again has its serial in place when its children are asked. False when
/// anything is unsure.
pub fn styleUnchangedSince(element: *runtime.Instance, since: StyleMark, now: StyleMark) bool {
    if (since.key.generation != now.key.generation) return false;
    const node = instance_bridge.getNodeBase(element) orelse return false;
    if (node.node_type != NodeBase.ELEMENT_NODE or !node.is_connected) return false;
    const state = element_style.existingOf(element) orelse return false;
    const cached = if (state.cached) |*c| c else return false;
    if (!cachedUnchanged(cached, since, now, focusedNow(now, element, node))) return false;
    var slotted = false;
    const parent_serial: u32 = switch (flatParent(node, &slotted)) {
        .root => 0,
        .none => return false,
        .element => |parent| cachedSerialOf(parent),
    };
    if (cached.parent_serial != parent_serial) return false;
    for (state.pseudo.items) |*p| {
        if (!std.mem.eql(u8, p.name, "before") and !std.mem.eql(u8, p.name, "after")) continue;
        // One no rule makes has no box to select from (pseudoMayGenerate).
        if (!cached.generated.has(p.name)) continue;
        if (!cachedUnchanged(&p.cached, since, now, false) or p.cached.parent_serial != cached.serial) return false;
    }
    return true;
}

/// Whether a rule can make `element`'s pseudo-element `name` - ::before,
/// ::after or ::marker - a box: its cached style's Cached.generated (Blink's
/// ComputedStyle::HasPseudoElementStyle, which Element::
/// CanGeneratePseudoElement reads). True for any other name, and when the
/// element has no cached style yet. One no rule makes has no box, no
/// generated content and no animation: a rendering step's resource passes
/// and the step-16 update pass it over, and its style is resolved when
/// script reads it (getComputedStyle(element, '::before')). GitHub #119
/// ([rulings nyt1-1, load119-15], F3a): those passes resolved and cached
/// both of every element's, and each update resolved them again - three
/// styles per element on nytimes.com and espn.com.
pub fn pseudoMayGenerate(element: *runtime.Instance, name: []const u8) bool {
    if (!isGeneratedPseudo(name)) return true;
    const state = element_style.existingOf(element) orelse return true;
    const cached = state.cached orelse return true;
    return cached.generated.has(name);
}

fn isGeneratedPseudo(name: []const u8) bool {
    return std.mem.eql(u8, name, "before") or std.mem.eql(u8, name, "after") or std.mem.eql(u8, name, "marker");
}

fn cachedUnchanged(cached: *const element_style.Cached, since: StyleMark, now: StyleMark, is_focused_now: bool) bool {
    if (cached.@"volatile" or cached.animations != 0) return false;
    if (!cached.validFor(now.key, is_focused_now)) return false;
    // Resolved before `since`: within one generation - one serial epoch,
    // whose u32 serials span less than 2^31 - the wrapping difference says
    // which came first.
    const age: i32 = @bitCast(since.serial -% cached.serial);
    return age > 0;
}

/// Resolution.isFocused for a mark's focused element.
fn focusedNow(mark: StyleMark, element: *runtime.Instance, node: *const NodeBase) bool {
    const focused = mark.focused orelse return false;
    if (element != focused and !node.is_shadow_host) return false;
    return @import("../focus_matching.zig").matchesFocus(element);
}

/// The cellpadding attribute of the HTML table cell `cell`'s table: its
/// row's parent when that is a table, else the row group's parent (HTML
/// 4.9's table model: a cell's row is a tr child of the table or of a
/// thead, tbody or tfoot child of it).
fn tableCellpadding(cell: *NodeBase) ?[]const u8 {
    const row = cell.parent_node orelse return null;
    if (!isHtmlNamed(row, "tr")) return null;
    var table = row.parent_node orelse return null;
    if (isHtmlNamed(table, "thead") or isHtmlNamed(table, "tbody") or isHtmlNamed(table, "tfoot")) table = table.parent_node orelse return null;
    if (!isHtmlNamed(table, "table")) return null;
    const instance = table.registeredInstance() orelse return null;
    const data = element_data.of(instance) orelse return null;
    return data.findValue(null, "cellpadding");
}

fn isHtmlNamed(node: *NodeBase, local: []const u8) bool {
    if (node.node_type != NodeBase.ELEMENT_NODE) return false;
    const instance = node.registeredInstance() orelse return false;
    const data = element_data.of(instance) orelse return false;
    const ns = data.namespaceSlice() orelse return false;
    return std.mem.eql(u8, ns, html_namespace) and std.mem.eql(u8, data.localName(), local);
}

/// The root of `element`'s tree (a document or a shadow root).
fn rootOf(element: *runtime.Instance) ?*NodeBase {
    var root = instance_bridge.getNodeBase(element) orelse return null;
    while (root.parent_node) |parent| root = parent;
    return root;
}

/// Cascade 5 section 5: every declaration block that applies to the
/// element, with where it enters the cascade.
fn collectMatched(res: *Resolution, element: *runtime.Instance, node: *NodeBase, state: *ElementStyle, pseudo: ?[]const u8, reads: *selector_matching.StateReads) Error!void {
    // CSS Conditional 5 5.4: an @container rule's style rules match this
    // element where its query is true for this element's query container.
    res.query_subject = .{ .node = node, .pseudo = pseudo != null };
    const data = element_data.of(element) orelse return;
    const ns = data.namespaceSlice();
    const is_html = if (ns) |n| std.mem.eql(u8, n, html_namespace) else false;

    // The keys the rule buckets file rules under.
    var lower_buffer: [64]u8 = undefined;
    const local = data.localName();
    const local_lower = if (local.len <= lower_buffer.len) std.ascii.lowerString(lower_buffer[0..local.len], local) else local;
    // Its attribute names, lowercased, for the attribute buckets: a name
    // already lowercase as it is, another copied lowercased. An element
    // with more names than the storage, or an uppercase name longer than
    // its buffer, makes every attribute rule a candidate
    // (ElementKeys.all_attribute_names) - never one rule fewer (GitHub
    // #425: the 33rd name and every name over 48 bytes were skipped, and
    // a rule keyed on them never matched).
    var names_storage: [32][]const u8 = undefined;
    var name_buffers: [32][48]u8 = undefined;
    var name_count: usize = 0;
    var all_attribute_names = true;
    const background_eligible = pseudo == null and is_html and resource_loading.hasBackgroundHint(local);
    var background: ?[]const u8 = null;
    // HTML 15.3.4: an HTML font element's color, face and size hints.
    const font_eligible = pseudo == null and is_html and std.mem.eql(u8, local, "font");
    // SVG 2 §6.6: an SVG element's presentation attributes. An HTML element
    // pays only the `is_html` test here.
    const svg_eligible = pseudo == null and !is_html and if (ns) |n| std.mem.eql(u8, n, svg_namespace) else false;
    var font_attributes: font_hints.Attributes = .{};
    // HTML 15's dimension, pixel length and aspect-ratio hints
    // (dimension_hints.zig; GitHub #522).
    const dimension_eligible = pseudo == null and is_html and dimension_hints.eligible(local);
    var dimension_attributes: dimension_hints.Attributes = .{};
    var has_href = false;
    var it = data.attributeIterator();
    while (it.next()) |entry| {
        if (entry.namespace_uri == null) {
            if (font_eligible) font_attributes.take(entry.local_name, entry.value);
            if (dimension_eligible) dimension_attributes.take(entry.local_name, entry.value);
            if (background_eligible and std.mem.eql(u8, entry.local_name, "background")) background = entry.value;
            if (std.mem.eql(u8, entry.local_name, "href")) has_href = true;
        }
        if (entry.namespace_uri != null or !all_attribute_names) continue;
        if (name_count == names_storage.len) {
            all_attribute_names = false;
            continue;
        }
        const n = entry.local_name;
        const lower = for (n) |c| {
            if (std.ascii.isUpper(c)) break false;
        } else true;
        if (lower) {
            names_storage[name_count] = n;
        } else if (n.len <= name_buffers[name_count].len) {
            names_storage[name_count] = std.ascii.lowerString(name_buffers[name_count][0..n.len], n);
        } else {
            all_attribute_names = false;
            continue;
        }
        name_count += 1;
    }
    const is_root = pseudo == null and node.parent_node != null and node.parent_node.?.node_type == NodeBase.DOCUMENT_NODE;
    const is_link = pseudo == null and has_href and ((is_html and (std.mem.eql(u8, local, "a") or std.mem.eql(u8, local, "area"))) or
        (!is_html and ns != null and std.mem.eql(u8, ns.?, mathml_namespace) and std.mem.eql(u8, local, "a")));
    // The element's class tokens, split once for every sheet and every
    // generated-content request of this resolution: its class value's token
    // list (Blink's ElementRuleCollector reads element.ClassNames(); GitHub
    // #119). A value of more tokens than the buffer is split by each sheet.
    var class_token_buffer: [64][]const u8 = undefined;
    const class_tokens = classTokensOf(data, &class_token_buffer);
    const keys: sheet_mod.ElementKeys = .{
        .id = data.idValue(),
        .class_name = data.classValue(),
        .classes = class_tokens,
        .local_name_lower = local_lower,
        .attribute_names = names_storage[0..name_count],
        .all_attribute_names = all_attribute_names,
        .is_focused = pseudo == null and res.isFocused(element, node),
        .is_root = is_root,
        .is_link = is_link,
        // The :autofill bucket's rules (lane smalls3 item 1c): read through
        // the predicate selector matching answers :autofill with, which
        // matches HTML elements only.
        .is_autofilled = pseudo == null and is_html and html_pseudo_classes.matches(element, .autofill),
        // Debug builds count the candidate collection's passes over the
        // class value with the values table's own (sheet.ElementKeys).
        .class_scans = if (comptime builtin.mode == .debug) (if (attribute_values.classTable(data.scope)) |table| &table.class_scans else null) else null,
    };

    var matcher = selector_matching.StyleMatcher.init(element, reads, res.has_cache) orelse return;
    const quirks = res.active.quirks;
    var root = node;
    while (root.parent_node) |p| root = p;
    const own_scope = scopeSerial(root);

    // The UA origin, and HTML's presentational hints.
    if (ua_sheet.get()) |ua| {
        try matchContents(res, &matcher, element, keys, ua.rules, pseudo, is_html, quirks, .{ .origin = .user_agent, .tree_scope = .{ .serial = own_scope } }, null, null);
        // Fullscreen 5.2's rules, only while the document has a fullscreen
        // element (StyleEngine.observeFullscreen). Their order is between
        // html.css's last rule and html-quirks.css's first (1 << 20), where
        // html.css's last block had them: every tie resolves as before.
        if (res.engine.rare) |rare| if (rare.fullscreen_rules) {
            try matchContents(res, &matcher, element, keys, ua.fullscreen, pseudo, is_html, quirks, .{ .origin = .user_agent, .order = 1 << 19, .tree_scope = .{ .serial = own_scope } }, null, null);
        };
        // View Transitions 1 §7.1.1: the dynamic view transition style sheet,
        // "in the user-agent origin, ordered after the global view
        // transition user agent style sheet" (html.css): its rules style the
        // ::view-transition-* pseudo-elements only.
        if (pseudo != null) if (res.engine.rare) |rare| if (rare.view_transition_sheet) |dynamic| {
            try matchContents(res, &matcher, element, keys, dynamic, pseudo, is_html, quirks, .{ .origin = .user_agent, .order = (1 << 19) + (1 << 18), .tree_scope = .{ .serial = own_scope } }, null, null);
        };
        if (quirks) try matchContents(res, &matcher, element, keys, ua.quirks, pseudo, is_html, quirks, .{ .origin = .user_agent, .order = 1 << 20, .tree_scope = .{ .serial = own_scope } }, null, null);
        try matchContents(res, &matcher, element, keys, ua.hints, pseudo, is_html, quirks, .{ .origin = .presentational_hint, .tree_scope = .{ .serial = own_scope } }, null, .zero);
    }
    if (background_eligible) if (try resource_loading.backgroundHint(element, state, background)) |hint| {
        try res.matched.append(res.allocator, .{ .block = hint, .source = .{ .origin = .presentational_hint, .per_element = true, .tree_scope = .{ .serial = own_scope } } });
        res.own_blocks = true;
        if (res.inspect_collector) |ic| try ic.recordHint(hint);
    };
    if (font_eligible) if (try font_hints.fontHint(state, font_attributes)) |hint| {
        try res.matched.append(res.allocator, .{ .block = hint, .source = .{ .origin = .presentational_hint, .per_element = true } });
        res.own_blocks = true;
        if (res.inspect_collector) |ic| try ic.recordHint(hint);
    };
    if (dimension_eligible) {
        // 15.3.8: a td's or th's table's cellpadding (the table the cell's
        // row is in: tr, then a row group or the table itself).
        if (std.mem.eql(u8, local, "td") or std.mem.eql(u8, local, "th")) dimension_attributes.set(.table_cellpadding, tableCellpadding(node));
        if (try dimension_hints.dimensionHint(state, local, dimension_attributes)) |hint| {
            try res.matched.append(res.allocator, .{ .block = hint, .source = .{ .origin = .presentational_hint, .per_element = true, .tree_scope = .{ .serial = own_scope } } });
            res.own_blocks = true;
            if (res.inspect_collector) |ic| try ic.recordHint(hint);
        }
    }
    // At the author presentational hint origin, specificity 0, before every
    // author rule (SVG 2 §6.6; CSS Cascade 5 §6.2), as HTML's hints.
    if (svg_eligible) if (try svg_hints.svgHint(element, state, data, local, res.engine.svgHintCache(), res.document)) |hint| {
        try res.matched.append(res.allocator, .{ .block = hint, .source = .{ .origin = .presentational_hint, .per_element = true, .tree_scope = .{ .serial = own_scope } } });
        res.own_blocks = true;
        if (res.inspect_collector) |ic| try ic.recordHint(hint);
    };

    // The author origin (CSS Scoping 3): the sheets of the element's own
    // tree - the document's, or its shadow tree's - in that tree's context.
    var own_depth: u16 = 0;
    if (root.node_type == NodeBase.DOCUMENT_NODE) {
        for (res.active.sheets.items) |*s| {
            try matchContents(res, &matcher, element, keys, s.contents, pseudo, is_html, quirks, .{ .origin = .author, .order = s.order_base }, s, null);
        }
    } else if (res.active.scopeOf(root)) |scope| {
        own_depth = scope.depth;
        for (scope.sheets.items) |*s| {
            try matchContents(res, &matcher, element, keys, s.contents, pseudo, is_html, quirks, .{ .origin = .author, .order = s.order_base, .tree_depth = scope.depth, .tree_scope = .{ .serial = scopeSerial(scope.root) } }, s, null);
        }
    } else if (isShadowRoot(root)) {
        own_depth = shadowDepth(root);
        // SVG 2 5.5.3: an element instance of a use-element shadow tree,
        // which has no sheets of its own (an instanced style makes none),
        // matches the sheets of the tree its use element's reference
        // resolved in, or of the other document it was cloned from
        // (dom.svg_use_shadow.ruleSourceOf, which cites the browsers) -
        // matched in its own shadow tree (`matcher`: the use element is the
        // featureless host, so a selector whose ancestors were not cloned
        // does not match), in its own tree context as its style attribute is
        // (Blink MatchElementScopeRules: BeginAddingAuthorRulesForTreeScope(
        // element.GetTreeScope())), the values keeping the sheets' tree scope
        // for the names they reference (Blink ScopedRuleTreeScope(
        // element_scope_resolver->GetTreeScope())); another document's sheets
        // name the shadow tree's scope, where `findKeyframesEntry` finds
        // their @keyframes. Their conditions are evaluated with this
        // document's media ("CSS media queries within a shadow tree's scope
        // are evaluated using the same device features and dimensions as the
        // corresponding light document").
        if (svg_use_shadow.ruleSourceOf(root)) |source| switch (source) {
            .tree => |tree| if (tree.node_type == NodeBase.DOCUMENT_NODE) {
                for (res.active.sheets.items) |*s| {
                    try matchContents(res, &matcher, element, keys, s.contents, pseudo, is_html, quirks, .{ .origin = .author, .order = s.order_base, .tree_depth = own_depth }, s, null);
                }
            } else if (res.active.scopeOf(tree)) |scope| {
                for (scope.sheets.items) |*s| {
                    try matchContents(res, &matcher, element, keys, s.contents, pseudo, is_html, quirks, .{ .origin = .author, .order = s.order_base, .tree_depth = own_depth, .tree_scope = .{ .serial = scopeSerial(scope.root) } }, s, null);
                }
            },
            .document => |other| for (try otherDocumentSheets(res, other)) |*s| {
                try matchContents(res, &matcher, element, keys, s.contents, pseudo, is_html, quirks, .{ .origin = .author, .order = s.order_base, .tree_depth = own_depth, .tree_scope = .{ .serial = own_scope } }, s, null);
            },
            .none => {},
        };
    }
    // A shadow host: its shadow tree's :host rules, the host featureless
    // there (3.1.1), in the shadow tree's - inner - context.
    if (node.is_shadow_host) if (custom_elements.shadowRootOf(element)) |shadow| if (instance_bridge.getNodeBase(shadow)) |shadow_node| {
        if (res.active.scopeOf(shadow_node)) |scope| if (selector_matching.StyleMatcher.initForHost(element, shadow, reads, res.has_cache)) |host_matcher| {
            var m = host_matcher;
            for (scope.sheets.items) |*s| {
                try matchHostRules(res, &m, element, s.contents, pseudo, quirks, .{ .origin = .author, .order = s.order_base, .tree_depth = scope.depth, .tree_scope = .{ .serial = scopeSerial(scope.root) } }, s);
            }
        };
    };

    // ::slotted() (CSS Scoping 3.2.2): the rules of the tree of each slot
    // the element is assigned to, after flattening - a slot assigned to a
    // slot of an outer shadow tree passes its slottables on - each in that
    // slot's tree's (inner) context.
    var assigned = node;
    var hops: usize = 0;
    while (slot_helpers.slottable(assigned)) |slottable| : (hops += 1) {
        if (hops == 64) break;
        const slot = slottable.state.assignedSlot() orelse break;
        const slot_instance = instanceOf(slot) orelse break;
        var slot_root = slot;
        while (slot_root.parent_node) |p| slot_root = p;
        if (res.active.scopeOf(slot_root)) |scope| if (selector_matching.StyleMatcher.init(slot_instance, reads, res.has_cache)) |slot_matcher| {
            var m = slot_matcher;
            for (scope.sheets.items) |*s| {
                try matchAroundRules(res, &m, .slotted, element, slot_instance, &.{}, s.contents, pseudo, .{ .origin = .author, .order = s.order_base, .tree_depth = scope.depth, .tree_scope = .{ .serial = scopeSerial(scope.root) } }, s);
            }
        };
        assigned = slot;
    }
    // CSS Shadow Parts §5.1: start with this element's part names, match
    // each host in its own scope, then forward ONLY its exportparts names.
    if (isShadowRoot(root)) if (data.findAttribute(null, "part")) |part| part: {
        const parts = css.shadow_parts;
        var buffers = [_]parts.NameBuffer{ parts.nameBuffer(res.allocator), parts.nameBuffer(res.allocator) };
        const allocators = [_]Allocator{ buffers[0].get(), buffers[1].get() };
        var current: usize = 0;
        var names = try parts.fromAttribute(allocators[current], part.value);
        defer names.deinit(allocators[current]);
        var part_root = root;
        while (names.items.len != 0 and isShadowRoot(part_root)) {
            const host = interfaces.ShadowRoot.get_host(instanceOf(part_root) orelse break :part) catch break :part;
            const host_node = instance_bridge.getNodeBase(host) orelse break :part;
            var host_root = host_node;
            while (host_root.parent_node) |p| host_root = p;
            var part_matcher = selector_matching.StyleMatcher.init(host, reads, res.has_cache) orelse break :part;
            if (host_root.node_type == NodeBase.DOCUMENT_NODE) {
                for (res.active.sheets.items) |*s| {
                    try matchAroundRules(res, &part_matcher, .part, element, host, names.items, s.contents, pseudo, .{ .origin = .author, .order = s.order_base }, s);
                }
            } else if (res.active.scopeOf(host_root)) |scope| {
                for (scope.sheets.items) |*s| {
                    try matchAroundRules(res, &part_matcher, .part, element, host, names.items, s.contents, pseudo, .{ .origin = .author, .order = s.order_base, .tree_depth = scope.depth, .tree_scope = .{ .serial = scopeSerial(host_root) } }, s);
                }
            }
            if (!isShadowRoot(host_root)) break;
            const host_data = element_data.of(host) orelse break;
            const exported = host_data.findAttribute(null, "exportparts") orelse break;
            const next = 1 - current;
            const forwarded = try parts.forward(allocators[next], names.items, exported.value);
            names.deinit(allocators[current]);
            buffers[current].first.fixed_buffer_allocator.reset();
            names = forwarded;
            current = next;
            part_root = host_root;
        }
    };

    // Element-attached declarations: the style attribute (CSS Style
    // Attributes, Cascade 5 6.1 "Element-Attached Styles").
    if (pseudo == null and ns != null) {
        const n = ns.?;
        if (std.mem.eql(u8, n, html_namespace) or std.mem.eql(u8, n, svg_namespace) or std.mem.eql(u8, n, mathml_namespace)) {
            if (try inlineBlock(element, state, quirks)) |block| {
                try res.matched.append(res.allocator, .{ .block = block, .source = .{ .origin = .author, .element_attached = true, .per_element = true, .tree_depth = own_depth, .tree_scope = .{ .serial = own_scope } } });
                res.own_blocks = true;
            }
        }
    }
    // SVG Animations 2 2.6: an animation of a CSS property sets the
    // property's override style - element-attached, after the style
    // attribute, normal (Blink StyleResolver::MatchAllRules adds an SVG
    // element's AnimatedSMILStyleProperties after its inline style; Gecko's
    // cascade level SMILOverride follows StyleAttrNormal).
    // Its computed values (an interpolated color, number or length) come in
    // resolveSmil, after the cascade without them.
    res.smil_entry = null;
    res.smil_computed = svg_eligible and smil_animations.hasComputedEffects(res.document, element);
    res.smil_source = .{ .origin = .author, .element_attached = true, .per_element = true, .tree_depth = own_depth, .tree_scope = .{ .serial = own_scope } };
    if (svg_eligible) if (smil_animations.animatedStyleBlock(res.document, element)) |block| {
        res.smil_entry = res.matched.items.len;
        try res.matched.append(res.allocator, .{ .block = block, .source = res.smil_source });
        res.own_blocks = true;
    };
    // The pseudo-elements with a box of their own a rule can match: the
    // ones the step-16 update resolves without a read (Cached.generated).
    if (pseudo == null) res.generated = try pseudoRulesFor(res, &matcher, element, node, root, keys, quirks);
}

/// ::before, ::after and ::marker of `element` that a rule of its sheets -
/// the user agent's and its own tree's - can match, found as Blink finds them
/// during the element's own matching (ElementRuleCollector::DidMatchRule ->
/// SetHasPseudoElementStyle; Element::CanGeneratePseudoElement then makes
/// only those): the rules its keys select (sheet.Buckets.generated), matched
/// with the pseudo-element (ignoring @media and @container conditions and
/// taking a scoped rule as matching - a superset, which only costs a
/// resolution). A shadow host's, a slotted element's, a part's and a use
/// element's instance's are reached by other trees' rules (:host::before,
/// ::slotted(x)::before, ::part(x)::before, another document's sheets): all
/// three taken as possible.
fn pseudoRulesFor(res: *Resolution, matcher: *selector_matching.StyleMatcher, element: *runtime.Instance, node: *NodeBase, root: *NodeBase, keys: sheet_mod.ElementKeys, quirks: bool) Error!element_style.Generated {
    if (node.is_shadow_host) return .all;
    if (slot_helpers.slottable(node)) |slottable| if (slottable.state.assignedSlot() != null) return .all;
    if (isShadowRoot(root)) {
        if (svg_use_shadow.ruleSourceOf(root) != null) return .all;
        if (element_data.of(element)) |data| if (data.findAttribute(null, "part") != null) return .all;
    }
    var found: element_style.Generated = .{};
    if (ua_sheet.get()) |ua| {
        try generatedIn(res, matcher, element, keys, ua.rules, quirks, &found);
        if (res.engine.rare) |rare| if (rare.fullscreen_rules) try generatedIn(res, matcher, element, keys, ua.fullscreen, quirks, &found);
        if (quirks) try generatedIn(res, matcher, element, keys, ua.quirks, quirks, &found);
    }
    if (root.node_type == NodeBase.DOCUMENT_NODE) {
        for (res.active.sheets.items) |*s| try generatedIn(res, matcher, element, keys, s.contents, quirks, &found);
    } else if (res.active.scopeOf(root)) |scope| {
        for (scope.sheets.items) |*s| try generatedIn(res, matcher, element, keys, s.contents, quirks, &found);
    }
    return found;
}

fn generatedIn(res: *Resolution, matcher: *selector_matching.StyleMatcher, element: *runtime.Instance, keys: sheet_mod.ElementKeys, contents: *const Contents, quirks: bool, found: *element_style.Generated) Error!void {
    if (found.before and found.after and found.marker) return;
    res.candidates.clearRetainingCapacity();
    try contents.buckets.generated.collect(keys, quirks, &res.candidates, res.allocator);
    for (res.candidates.items) |index| {
        const rule = &contents.rules.items[index];
        const name = rule.pseudo orelse continue;
        if (found.has(name) or rule.starting) continue;
        // ::before and ::after only from a rule that declares `content`:
        // without one the pseudo-element makes no box (CSS Pseudo 4 3.1,
        // content: normal computes to none on them), and Blink's
        // ElementRuleCollector::DidMatchRule sets no HasPseudoElementStyle
        // bit for such a rule (`*::before { box-sizing: border-box }` would
        // otherwise give every element both).
        if (!std.mem.eql(u8, name, "marker") and !declaresContent(rule.block)) continue;
        if (rule.scope == null and !matcher.matches(element, rule.complex, name)) continue;
        if (std.mem.eql(u8, name, "before")) found.before = true else if (std.mem.eql(u8, name, "after")) found.after = true else if (std.mem.eql(u8, name, "marker")) found.marker = true;
    }
}

/// Whether `block` declares `content` - itself, or through `all` or a var()
/// left for computed-value time.
fn declaresContent(block: *const css.declarations.DeclarationBlock) bool {
    for (block.entries.items) |*entry| switch (entry.*) {
        .typed => |d| if (d.longhand == .content) return true,
        .unparsed => |u| if (std.mem.eql(u8, u.name, "content") or std.mem.eql(u8, u.name, "all")) return true,
        .custom => {},
    };
    return false;
}

/// Reuse the existing document-local shadow identity, never a new counter.
fn scopeSerial(root: *NodeBase) u64 {
    return tree_scope.serialOf(instanceOf(root) orelse return 0);
}

/// The active sheets of `other`, a document a use-element shadow tree was
/// cloned from (SVG 2 5.5.3: "the stylesheet objects generated when
/// processing that document apply to the shadow tree"); none for this
/// resolution's own document. They live as long as that document, which the
/// SVG resource cache keeps for this one's life (style/svg_resources.zig).
fn otherDocumentSheets(res: *Resolution, other: *runtime.Instance) Error![]const ActiveSheet {
    const engine = hooks.engineOf(other) orelse return &.{};
    if (engine == res.engine) return &.{};
    const active = try engine.ensureActive(other);
    return active.sheets.items;
}

const SpecificityOverride = enum { zero };

/// A shadow tree's rules that can match its host: those filed with no key
/// (a featureless host has no id, class or type to file them under).
fn matchHostRules(res: *Resolution, matcher: *selector_matching.StyleMatcher, host: *runtime.Instance, contents: *const Contents, pseudo: ?[]const u8, quirks: bool, base: css.cascade.Source, active_sheet: *const ActiveSheet) Error!void {
    _ = quirks;
    const candidates = if (pseudo != null) contents.buckets.pseudo.items else contents.buckets.universal.items;
    // The sheet applies to the host's shadow tree: its implicit scope is
    // found there (the host, featureless), not in the host's own tree.
    var subject: ScopeRoot = undefined;
    if (contents.scopes.items.len != 0) {
        subject = selector_matching.StyleMatcher.hostSubject(host) orelse return;
        const shadow = custom_elements.shadowRootOf(host) orelse return;
        try beginScopes(res, contents, active_sheet, instance_bridge.getNodeBase(shadow) orelse return);
    }
    for (candidates) |index| {
        const rule = &contents.rules.items[index];
        // CSS Transitions 2 3.3: "Style rules in @starting-style do not
        // apply to after-change style."
        if (rule.starting and !res.starting) continue;
        if (res.container_probe) |probe| probe.pending = false;
        if (!contents.conditionHoldsFor(rule.condition, &res.active.media, res.containerQueries())) continue;
        var proximity = css.cascade.no_scope;
        if (rule.scope) |scope_index| {
            const Args = struct { host: *runtime.Instance, complex: ComplexRef, pseudo: ?[]const u8 };
            proximity = (try scopedProximity(res, matcher, subject, contents, scope_index, Args{ .host = host, .complex = rule.complex, .pseudo = pseudo }, struct {
                fn run(args: Args, m: *selector_matching.StyleMatcher) bool {
                    return m.matchesHost(args.host, args.complex, args.pseudo);
                }
            }.run)) orelse continue;
        } else if (!matcher.matchesHost(host, rule.complex, pseudo)) continue;
        var source = base;
        source.order = base.order + rule.position;
        source.specificity = rule.specificity;
        source.scope_proximity = proximity;
        if (rule.layer) |l| source.layer = active_sheet.layer_order[l] else if (active_sheet.import_layer) |l| source.layer = l;
        if (rule.starting) res.starting_matched = true;
        try res.matched.append(res.allocator, .{ .block = rule.block, .source = source });
        if (res.inspect_collector) |ic| try ic.recordRule(contents, rule, source, active_sheet.record);
        if (res.container_probe) |probe| if (probe.pending) {
            probe.hit = true;
        };
    }
}

const AroundKind = enum { slotted, part };

/// A sheet's ::slotted() or ::part() rules that match `element` through
/// `outer` - the slot it is assigned to, the host whose part it is.
fn matchAroundRules(res: *Resolution, matcher: *selector_matching.StyleMatcher, kind: AroundKind, element: *runtime.Instance, outer: *runtime.Instance, exposed: []const []const u8, contents: *const Contents, pseudo: ?[]const u8, base: css.cascade.Source, active_sheet: *const ActiveSheet) Error!void {
    const candidates = switch (kind) {
        .slotted => contents.buckets.slotted.items,
        .part => contents.buckets.part.items,
    };
    // A scoped ::slotted() or ::part() rule: the slot or host - the element
    // its selector's combinators start from, in the sheet's tree - is what
    // must be in scope, and its proximity is the rule's.
    var subject: ScopeRoot = undefined;
    if (contents.scopes.items.len != 0) {
        subject = selector_matching.StyleMatcher.elementSubject(outer) orelse return;
        try beginScopes(res, contents, active_sheet, subject.node);
    }
    const Args = struct { kind: AroundKind, element: *runtime.Instance, outer: *runtime.Instance, complex: ComplexRef, pseudo: ?[]const u8, exposed: []const []const u8 };
    const Scoped = struct {
        fn run(args: Args, m: *selector_matching.StyleMatcher) bool {
            return switch (args.kind) {
                .slotted => m.matchesSlotted(args.element, args.outer, args.complex, args.pseudo),
                .part => m.matchesPart(args.element, args.outer, args.complex, args.pseudo, args.exposed),
            };
        }
    };
    for (candidates) |index| {
        const rule = &contents.rules.items[index];
        // CSS Transitions 2 3.3: "Style rules in @starting-style do not
        // apply to after-change style."
        if (rule.starting and !res.starting) continue;
        if (res.container_probe) |probe| probe.pending = false;
        if (!contents.conditionHoldsFor(rule.condition, &res.active.media, res.containerQueries())) continue;
        var proximity = css.cascade.no_scope;
        if (rule.scope) |scope_index| {
            const args: Args = .{ .kind = kind, .element = element, .outer = outer, .complex = rule.complex, .pseudo = pseudo, .exposed = exposed };
            proximity = (try scopedProximity(res, matcher, subject, contents, scope_index, args, Scoped.run)) orelse continue;
        } else {
            const matched = switch (kind) {
                .slotted => matcher.matchesSlotted(element, outer, rule.complex, pseudo),
                .part => matcher.matchesPart(element, outer, rule.complex, pseudo, exposed),
            };
            if (!matched) continue;
        }
        var source = base;
        source.tree_count_allowed = kind != .part;
        source.order = base.order + rule.position;
        source.specificity = rule.specificity;
        source.scope_proximity = proximity;
        if (rule.layer) |l| source.layer = active_sheet.layer_order[l] else if (active_sheet.import_layer) |l| source.layer = l;
        if (rule.starting) res.starting_matched = true;
        try res.matched.append(res.allocator, .{ .block = rule.block, .source = source });
        if (res.inspect_collector) |ic| try ic.recordRule(contents, rule, source, active_sheet.record);
        if (res.container_probe) |probe| if (probe.pending) {
            probe.hit = true;
        };
    }
}

/// Debug builds ([rulings load119-38, load119-39] (iv-c)): a rule filed
/// under a key its subject compound's :is() or :where() arguments share
/// (sheet.sharedArgumentKey) matches no element without that key - the
/// elements whose candidates leave it out. A scoped rule's match needs its
/// scoping roots, and is not checked here.
fn checkArgumentKeyed(matcher: *selector_matching.StyleMatcher, element: *runtime.Instance, keys: sheet_mod.ElementKeys, contents: *const Contents, pseudo: ?[]const u8, quirks: bool) void {
    const generated = if (pseudo) |name| sheet_mod.isGenerated(name) else false;
    if (pseudo != null and !generated) return;
    for (contents.buckets.argument_keyed.items) |entry| {
        if (entry.generated != generated or keys.carries(entry.key, quirks)) continue;
        const rule = &contents.rules.items[entry.index];
        if (rule.scope != null) continue;
        var check = matcher.*;
        check.matcher.state_reads = null;
        if (check.matches(element, rule.complex, pseudo)) @panic("a rule filed under its :is() arguments' shared key matched an element without that key");
    }
}

fn matchContents(res: *Resolution, matcher: *selector_matching.StyleMatcher, element: *runtime.Instance, keys: sheet_mod.ElementKeys, contents: *const Contents, pseudo: ?[]const u8, is_html: bool, quirks: bool, base: css.cascade.Source, active_sheet: ?*const ActiveSheet, specificity: ?SpecificityOverride) Error!void {
    if (contents.html_only and !is_html) return;
    res.candidates.clearRetainingCapacity();
    try contents.collectCandidates(keys, pseudo, quirks, &res.candidates, res.allocator);
    if (builtin.mode == .debug) checkArgumentKeyed(matcher, element, keys, contents, pseudo, quirks);
    // Cascade 6 3.5: only a sheet with @scope rules pays for scoping - a
    // length test here, and one null test per candidate below.
    var subject: ScopeRoot = undefined;
    if (contents.scopes.items.len != 0) {
        subject = selector_matching.StyleMatcher.elementSubject(element) orelse return;
        try beginScopes(res, contents, active_sheet, subject.node);
    }
    const Args = struct { element: *runtime.Instance, complex: ComplexRef, pseudo: ?[]const u8 };
    const Run = struct {
        fn run(args: Args, m: *selector_matching.StyleMatcher) bool {
            return m.matches(args.element, args.complex, args.pseudo);
        }
    };
    // The walk's ancestor filter, asked for at the first candidate with
    // ancestor hashes.
    var filter: ?*const ancestor_filter.Filter = null;
    var filter_asked = false;
    for (res.candidates.items) |index| {
        const rule = &contents.rules.items[index];
        // The walk's ancestor filter: a hash of the rule's ancestor
        // compounds no ancestor carries ([ruling load119-34]; Blink's
        // SelectorFilter::FastRejectSelector). Debug builds match every
        // rejected candidate too: a rejection of a matching rule is a wrong
        // style, and panics there.
        if (rule.ancestor_hashes.len != 0) if (res.ancestor_walk) |walk| if (!filter_asked) {
            filter_asked = true;
            filter = walk.filterFor(res.ancestor_node.?);
        };
        if (filter) |f| if (rule.ancestor_hashes.len != 0 and rule.ancestor_hashes.rejectedBy(f)) {
            if (builtin.mode == .debug) {
                if (res.engine.rare) |rare| rare.ancestor_filter_rejections += 1;
                var check = matcher.*;
                check.matcher.state_reads = null;
                if (check.matches(element, rule.complex, pseudo)) @panic("the ancestor filter rejected a rule that matches");
            }
            continue;
        };
        // CSS Transitions 2 3.3: "Style rules in @starting-style do not
        // apply to after-change style."
        if (rule.starting and !res.starting) continue;
        if (res.container_probe) |probe| probe.pending = false;
        if (!contents.conditionHoldsFor(rule.condition, &res.active.media, res.containerQueries())) continue;
        var proximity = css.cascade.no_scope;
        if (rule.scope) |scope_index| {
            proximity = (try scopedProximity(res, matcher, subject, contents, scope_index, Args{ .element = element, .complex = rule.complex, .pseudo = pseudo }, Run.run)) orelse continue;
        } else if (!matcher.matches(element, rule.complex, pseudo)) continue;
        var source = base;
        source.order = base.order + rule.position;
        source.specificity = if (specificity != null) .{} else rule.specificity;
        source.scope_proximity = proximity;
        if (active_sheet) |s| {
            if (rule.layer) |l| source.layer = s.layer_order[l] else if (s.import_layer) |l| source.layer = l;
        }
        if (rule.starting) res.starting_matched = true;
        try res.matched.append(res.allocator, .{ .block = rule.block, .source = source });
        if (res.inspect_collector) |ic| try ic.recordRule(contents, rule, source, if (active_sheet) |s| s.record else null);
        if (res.container_probe) |probe| if (probe.pending) {
            probe.hit = true;
        };
    }
}

/// The element's style attribute's declarations (parsed on first use
/// after a change), or null when it has none or CSP blocked it.
fn inlineBlock(element: *runtime.Instance, state: *ElementStyle, quirks: bool) Error!?*const css.declarations.DeclarationBlock {
    switch (state.inline_state) {
        .blocked => return null,
        .parsed => return if (state.inline_block) |*b| b else null,
        .unparsed => {},
    }
    const data = element_data.of(element) orelse return null;
    const value = if (data.findAttribute(null, "style")) |entry| entry.value else {
        state.inline_state = .parsed;
        if (state.inline_block) |*b| b.clear();
        return null;
    };
    try reparseInline(element, state, value, quirks);
    return if (state.inline_block) |*b| b else null;
}

/// Parse `value` into the element's inline declaration block.
pub fn reparseInline(element: *runtime.Instance, state: *ElementStyle, value: []const u8, quirks: bool) Error!void {
    var context = try resource_loading.inlineParseContext(element, state.allocator, quirks, value);
    defer context.deinit();
    const options = context.options();
    if (state.inline_block) |*b| {
        try b.setCssText(options, value);
    } else {
        state.inline_block = try css.declarations.DeclarationBlock.parse(options, value);
    }
    state.inline_state = .parsed;
    // The net for a style attribute set while its element had no document
    // engine to tell: a parsed inline block that declares a transition or
    // an animation opens the gate.
    if (state.inline_block) |*block| if (blockDeclaresAnimations(block)) {
        const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return;
        if (hooks.engineOf(document)) |engine| engine.noteAnimationDeclaration(document);
    };
}

// ============================================================================
// CSS Transitions and CSS Animations: the gate, the step-16 style update and
// the flush
// ============================================================================
//
// CSS Transitions 1 section 3 does not say when computed values update; it
// asks that a style change event "update the computed value for all
// properties and elements to reflect all of these changes at the same time
// (or at least it must be undetectable that it was done at a different
// time)". Crane resolves style when something asks (computedStyle), and each
// resolution whose inputs moved is the element's style change event. A
// document-wide update - every element of the document resolved - runs at
// HTML step 16 and at the getAnimations() flush, but ONLY for a document that
// declares transitions: a transition can start only from an after-change
// style whose transition-duration or transition-delay is not the initial 0s,
// and those properties are neither inherited nor animatable, so only a
// declaration of them in a sheet or a style attribute can give one. The same
// holds for CSS animations (lane anim1 C2, tmp/plans/anim1b3-design.md
// section 7): an animation exists only where animation-name names a
// @keyframes rule, and animation-name is neither inherited nor animatable.
// So the gate is one sticky bit for both. A document with neither would gain
// nothing observable from the update, and the update costs about 2 us per
// element per rendering opportunity (tmp/plans/anim1b2-design.md section 5,
// measured on the release console).
//
// Stated deviations this gate brings, against a browser that updates the
// style of every document at every rendering opportunity (the integrator's
// condition 2, design 1.5):
// 1. In a document that declared no transition before, the elements' cached
//    styles can be older than a browser's previous frame: a transition
//    declared in the SAME task as its change, on an element never read since
//    an unread change, starts from that older value or, for an element never
//    resolved, not at all.
// 2. A pseudo-element never read has no before-change style: the update
//    resolves the pseudo-element styles already cached, ::before, ::after
//    and ::marker when an author sheet styles one of them (lane anim1 C2:
//    their CSS animations start at the update), and a drop-down select's
//    ::picker(select) (lane sel1). The others (::backdrop, ::placeholder,
//    ::first-line, ...) still start their transitions only when read.
// 3. An inherited property under an animating ancestor: the child's base
//    style inherits the ancestor's animated value (Blink re-resolves the
//    base chain through animating ancestors), so a child's own transition on
//    it can start when the child is resolved for an unrelated change while
//    the ancestor animates. A starting style inherits from its parent's base
//    style (CSS Transitions 2 3.3), which itself inherits a grandparent's
//    animated value the same way.
// (@starting-style, once the fourth, is CSS Transitions 2 3.3's starting
// style since lane sel1: `startingStyle`.)

/// A document's CSS transitions and CSS animations gate (StyleEngine.Rare).
pub const AnimationGate = struct {
    /// Sticky: a sheet or a style attribute of the document declared a
    /// transition (transition-duration, transition-delay or `transition`) or
    /// an animation (animation-name or `animation`).
    declares: bool = false,
    /// The style inputs the last step-16 update resolved under, and whether
    /// it met a volatile style (resolved again on every read).
    updated: ?Inputs = null,
    updated_volatile: bool = false,
    /// GitHub #427: the document's non-clean updates, by caller, and its
    /// full ones by what moved (update_counts.zig).
    counts: update_counts.Counts = .{},
    /// What moved the generation since the last full update
    /// (StyleEngine.moveGeneration).
    generation_causes: update_counts.GenerationCauses = .empty,
    /// Its Browser traces its style updates (update_counts.UpdateTrace),
    /// as read when the gate opened.
    trace: bool = false,

    const Inputs = struct {
        key: Key,
        sheets_version: u64,

        fn eql(a: Inputs, b: Inputs) bool {
            return a.key.eql(b.key) and a.sheets_version == b.sheets_version;
        }
    };
};

/// DOM moving steps (Element's installHooks registers them): a style sheet
/// owner moved by DOM "move" - a style, link or SVG style element, an
/// xml-stylesheet processing instruction - keeps its sheet and stays a
/// candidate (no removing or insertion steps run), but its place among the
/// document's sheets is its tree order (CSSOM 6.2, "document or shadow root
/// CSS style sheets"), so the active sheets are rebuilt in the new order
/// when style is next read. Blink re-registers it for the same reason:
/// HTMLLinkElement::RemovedFrom calls RemoveStyleSheetCandidateNode during an
/// atomic move, and InsertedInto adds it again
/// (dom/nodes/moveBefore/stylesheet-cascade-order.html).
pub fn movingSteps(node: *NodeBase, old_parent: ?*NodeBase) void {
    _ = old_parent;
    if (node.node_type != NodeBase.ELEMENT_NODE and node.node_type != NodeBase.PROCESSING_INSTRUCTION_NODE) return;
    const owner = instanceOf(node) orelse return;
    if (hooks.sheetOf(owner) == null) return;
    const document = (interfaces.Node.get_ownerDocument(owner) catch null) orelse return;
    const engine = hooks.engineOf(document) orelse return;
    engine.ownerMoved();
}

/// CSSOM View's layout-dependent reads of `element` - getBoundingClientRect,
/// getClientRects and the offset*, client* and scroll* getters - update style
/// before they answer, as the browsers' do: Blink's
/// Element::GetBoundingClientRect, Element::OffsetWidth and
/// HTMLElement::offsetWidthForBinding (core/dom/element.cc,
/// core/html/html_element.cc) each start with
/// Document::UpdateStyleAndLayoutForNode; Gecko's flush FlushType::Layout.
/// Crane has no layout, so this is the style half: HTML update the rendering
/// 16.2.1's "recalculate styles" for the element's node document, the same
/// gated pass the rendering opportunity runs (a no-op when no style input
/// moved since the last one), in that document's realm. Each resolution
/// whose inputs moved is the element's style change event, so the
/// before-change style of a later change is the one this read saw (CSS
/// Transitions 1 section 3; dom/nodes/moveBefore/continue-css-transition-*,
/// css/css-transitions/properties-value-*). A document that declares no
/// transition or animation skips it: there a resolution is unobservable
/// until something reads a style, and that read resolves it.
pub fn updateStyleForRead(element: *runtime.Instance) void {
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return;
    if (!declaresAnimations(document)) return;
    @import("engine").runInRealm(document.ctx, recalculateForRead, document) catch {};
}

fn recalculateForRead(context: ?*anyopaque) void {
    recalculate(@ptrCast(@alignCast(context orelse return)), .forced_read);
}

/// Whether `document` declares CSS transitions or CSS animations: its
/// rendering opportunities update its style (step 16) and its mutations ask
/// for one.
pub fn declaresAnimations(document: *runtime.Instance) bool {
    const engine = hooks.engineOf(document) orelse return false;
    return engine.declaresAnimations();
}

/// Whether CSS text mentions a transition or an animation: one scan, ASCII
/// case-insensitive. A mention in a URL or a string opens the gate too,
/// which costs only the update.
fn textMentionsAnimation(text: []const u8) bool {
    const transition = "transition";
    const animation = "animation";
    if (text.len < animation.len) return false;
    var i: usize = 0;
    while (i + animation.len <= text.len) : (i += 1) {
        switch (text[i] | 0x20) {
            't' => if (i + transition.len <= text.len and std.ascii.eqlIgnoreCase(text[i..][0..transition.len], transition)) return true,
            'a' => if (std.ascii.eqlIgnoreCase(text[i..][0..animation.len], animation)) return true,
            else => {},
        }
    }
    return false;
}

/// A declaration of transition-* or animation-* (the shorthands included:
/// a block stores a shorthand as its longhands).
fn blockDeclaresAnimations(block: *const css.declarations.DeclarationBlock) bool {
    for (block.entries.items) |*entry| {
        const name = entry.name();
        if (std.ascii.startsWithIgnoreCase(name, "transition") or std.ascii.startsWithIgnoreCase(name, "animation")) return true;
    }
    return false;
}

fn ruleDeclaresAnimations(rule: *style_rules.Rule) bool {
    if (rule.block()) |block| if (blockDeclaresAnimations(block)) return true;
    if (rule.data == .import) if (rule.data.import.child) |child| {
        if (sheetDeclaresAnimations(child)) return true;
    };
    if (rule.children()) |children| for (children.items) |child| {
        if (ruleDeclaresAnimations(child)) return true;
    };
    return false;
}

fn sheetDeclaresAnimations(record: *SheetRecord) bool {
    if (record.rules) |rules| {
        for (rules.items) |rule| {
            if (ruleDeclaresAnimations(rule)) return true;
        }
        return false;
    }
    if (record.text) |text| if (textMentionsAnimation(text)) return true;
    return false;
}

fn activeDeclaresAnimations(active: *const Active) bool {
    for (active.sheets.items) |sheet| if (sheetDeclaresAnimations(sheet.record)) return true;
    for (active.scopes.items) |scope| for (scope.sheets.items) |sheet| {
        if (sheetDeclaresAnimations(sheet.record)) return true;
    };
    return false;
}

/// The document a change to `record` is reported to (animationsSheetChanged
/// moves that document's sheets version): its outermost sheet's owner
/// node's document, else that sheet's constructor document; null for a
/// sheet with neither - one its owner let go, or an @import whose rule left
/// its sheet.
fn sheetDocument(record: *SheetRecord) ?*runtime.Instance {
    var root = record;
    while (root.parentSheet()) |parent| root = parent;
    if (root.owner_node) |owner| return interfaces.Node.get_ownerDocument(owner) catch null;
    return root.constructorDocument();
}

/// A sheet joined a document or changed (StyleEngine.addOwner,
/// SheetRecord.changed): one that declares a transition or an animation
/// opens its document's gate, and in a document already declaring them the
/// change asks for the rendering opportunity whose style update starts them
/// (a sheet change moves no DOM tree version, so the watch does not see it;
/// a @keyframes rule inserted later starts its animations there, CSS
/// Animations 1 section 2).
pub fn animationsSheetChanged(record: *SheetRecord) void {
    const document = sheetDocument(record) orelse return;
    const engine = hooks.engineOf(document) orelse return;
    // The active sheets are brought up to date before the next style update
    // reads its inputs (recalculateStyles' check of the sheets version), as
    // for a sheet joining or leaving: Blink's CSSStyleSheet::DidMutate marks
    // its tree scope dirty (StyleEngine::SetNeedsActiveStyleUpdate) and
    // Document::UpdateStyleAndLayoutTree runs StyleEngine::UpdateActiveStyle
    // before it recalculates (core/css/style_engine.cc; LGPL, read for the
    // idea). Before, the update read inputs the change had not moved, took
    // the marked branch, and its first resolution rebuilt the sheets and
    // moved the generation under the walk (GitHub #427, [ruling walk2-5]).
    // A build all of whose sheets report here reads only this version
    // (StyleEngine.contentsFresh, GitHub #436).
    engine.sheets_version +%= 1;
    if (engine.declaresAnimations()) {
        @import("../update_the_rendering.zig").requestFrame(document);
        return;
    }
    if (sheetDeclaresAnimations(record)) engine.noteAnimationDeclaration(document);
}

/// DOM "handle attribute changes" (the Element interface's owner calls it
/// for every attribute change, after the node document's tree version
/// moved for it): the style invalidation's (invalidation.zig), and the
/// transitions gate's (`styleAttributeChanged`).
pub fn attributeChanged(element: *runtime.Instance, local_name: []const u8, old_value: ?[]const u8, value: ?[]const u8, namespace: ?[]const u8) void {
    invalidation.attributeChanged(element, local_name, old_value, value, namespace);
    styleAttributeChanged(element, local_name, value, namespace);
}

/// DOM insert and remove steps, at each link and unlink of `node` under
/// `parent` (dom.mutation calls it beside every refcount.linkChild and
/// refcount.unlinkChildHeld, one call per tree version move): the style
/// invalidation's (invalidation.childListChanged). `previous` and `next`
/// are its siblings at the change.
pub fn childListChanged(parent: *NodeBase, node: *NodeBase, previous: ?*NodeBase, next: ?*NodeBase, inserted: bool) void {
    invalidation.childListChanged(parent, node, previous, next, inserted);
}

/// DOM "adopt" set `node`'s node document from `old` to `new` (the Node
/// interface's owner calls it beside refcount.nodeDocumentChanged, which
/// moved `old`'s tree version, and `new`'s when there was an `old`; each is
/// null when that document has no live counts and nothing moved): the style
/// invalidation's (invalidation.adoptionHandled; GitHub #427).
pub fn nodeDocumentChanged(node: *NodeBase, old: ?*runtime.Instance, new: ?*runtime.Instance) void {
    const previous = old orelse return;
    if (node.node_type == NodeBase.DOCUMENT_NODE) return;
    invalidation.adoptionHandled(node, previous);
    if (new) |document| invalidation.adoptionHandled(node, document);
}

/// DOM "replace data" for `node`, after its tree version move
/// (CharacterData's owner calls it beside refcount.characterDataChanged):
/// the style invalidation's (invalidation.characterDataChanged).
pub fn characterDataChanged(node: *NodeBase) void {
    invalidation.characterDataChanged(node);
}

/// A style attribute whose value mentions a transition or an animation
/// opens its node document's gate. One scan, of style attribute values
/// only.
fn styleAttributeChanged(element: *runtime.Instance, local_name: []const u8, value: ?[]const u8, namespace: ?[]const u8) void {
    if (namespace != null or !std.mem.eql(u8, local_name, "style")) return;
    const text = value orelse return;
    if (!textMentionsAnimation(text)) return;
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return;
    const engine = hooks.engineOf(document) orelse return;
    engine.noteAnimationDeclaration(document);
}

/// The generation a style read keys its cached styles on: the engine's,
/// moved by its realm's style serial epoch (effect_stack.beginStyleRead).
/// Taken once per read, at its start - before any style of it resolves and
/// takes a serial - so no cached style of an earlier epoch is valid in this
/// one, and no u32 serial is compared across the counter's wrap (lane
/// smalls3 item 1b, ruling smalls3-2). Both only ever grow, so the sum
/// moves whenever either does.
fn readGeneration(engine: *StyleEngine, document: *runtime.Instance) u64 {
    return engine.generation +% animations.effect_stack.beginStyleRead(document.ctx);
}

/// Tests only: the serial of `element`'s cached style, or null when it has
/// none (tests/html/smalls3_style_serial_epoch_test.zig).
pub fn cachedStyleSerialForTest(element: *runtime.Instance) ?u32 {
    if (!builtin.is_test) @compileError("cachedStyleSerialForTest is for tests");
    const state = element_style.of(element) orelse return null;
    const cached = state.cached orelse return null;
    return cached.serial;
}

/// Notify the style engine that `element`'s dynamic pseudo-class state
/// changed without a DOM tree mutation (see StyleEngine.notifyDynamicStateChanged).
pub fn dynamicStateChanged(element: *runtime.Instance) void {
    const node = instance_bridge.getNodeBase(element) orelse return;
    if (!node.is_connected) return;
    // What the layout reads of the element's state besides its style (an
    // editing host's line, a customizable select's picker: layout_source's
    // elementState), read again by a laid-out document's layout (GitHub #547).
    @import("../layout_source.zig").changed(element, .style);
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return;
    const engine = hooks.engineOf(document) orelse return;
    // The styles that read the element's states, invalidated ([ruling
    // stylerecalc1-23]); what that does not model makes every style stale.
    if (invalidation.stateChanged(element)) return engine.stateChangeHandled(document);
    engine.notifyDynamicStateChanged(document);
}

/// HTML update the rendering step 16.2.1, "recalculate styles", for a
/// document that declares transitions or animations: every element's style resolved (each
/// resolution whose inputs moved is its style change event), and the cached
/// pseudo-element styles with them - when a style input of the whole
/// document moved since the last update. When none did, only the subtrees
/// of the styles that handled changes invalidated since (invalidation.zig),
/// by the marks on their ancestors: nothing at all when there are none, as
/// WebKit's Document::updateStyleIfNeeded returns when !needsStyleRecalc()
/// and Blink's Document::UpdateStyleAndLayoutTreeForElement when
/// NeedsLayoutTreeUpdateForNodeIncludingDisplayLocked is false, and their
/// style recalc descends only where childNeedsStyleRecalc (WebKit
/// Style::TreeResolver) / ChildNeedsStyleRecalc (Blink Element::RecalcStyle).
/// Run in the document's realm (dom.update_the_rendering).
pub fn recalculateStyles(document: *runtime.Instance) void {
    recalculate(document, .rendering);
}

/// `recalculateStyles` for `caller`, which the counts and the trace name
/// (GitHub #427, update_counts.zig): the rendering update's step 16, or a
/// read a script forced (`updateStyleForRead`).
fn recalculate(document: *runtime.Instance, caller: update_counts.Caller) void {
    const engine = hooks.engineOf(document) orelse return;
    if (!engine.declaresAnimations()) return;
    const rare = engine.rare orelse return;
    // Pull pulled revisions before comparing AnimationGate.Inputs so top-layer
    // (:modal, :popover-open, :fullscreen), environment, and :focus-visible
    // changes always trigger step-16 transitions even with no volatile styles.
    engine.observeEnvironment(hooks.environmentRevision(document)) catch {};
    engine.observeTopLayer(@import("../top_layer.zig").revisionOf(document)) catch {};
    engine.observeFocusVisible(@import("../focus_matching.zig").focusVisibleRevision(document)) catch {};
    // The active sheets first when they are missing or behind the sheets,
    // as Blink's Document::UpdateStyleAndLayoutTree updates the active
    // style before it recalculates (StyleEngine::UpdateActiveStyle): a build
    // moves the generation, and inputs read before it would make the next
    // update a full walk again for nothing. Only then: every forced read
    // comes here, and the clean ones must stay a few loads
    // (tests/perf's style.geometry-read).
    if (if (engine.active) |*a| a.sheets_version != engine.sheets_version else true) _ = engine.ensureActive(document) catch {};
    const inputs: AnimationGate.Inputs = .{
        .key = .{ .tree_version = engine.styleTreeVersion(document), .generation = engine.generation, .slot_version = engine.slotVersion(), .singletons = singletonKey(document) },
        .sheets_version = engine.sheets_version,
    };
    const root = instance_bridge.getNodeBase(document) orelse return;
    if (rare.animations.updated) |updated| if (updated.eql(inputs) and !rare.animations.updated_volatile) {
        if (!rare.invalidation.pending) return;
        rare.invalidation.pending = false;
        const lookups = beginClassLookups(document);
        defer endClassLookups(lookups);
        // One update: each :has() argument evaluated once per anchor
        // (selector_matching.HasCache; GitHub #622).
        rare.has_cache.open(engine.allocator);
        defer rare.has_cache.close();
        const style_work = script_timing.beginStyleOrLayoutWork(document, .style);
        defer script_timing.endStyleOrLayoutWork(style_work);
        rare.animations.counts.recordMarked(caller);
        const traced: ?i64 = if (rare.animations.trace) monotonicNs() else null;
        defer if (traced) |start| update_counts.traceUpdate(document, caller, false, .empty, @intCast(monotonicNs() - start));
        // Marks it could not finish walking may be gone: the next update
        // resolves everything.
        const any_volatile = updateInvalidated(engine.allocator, root) catch {
            rare.animations.updated = null;
            return;
        };
        if (any_volatile) rare.animations.updated_volatile = true;
        return;
    };
    // GitHub #427: what moved since the last full update - every input, the
    // generation by the sites that moved it.
    const causes = fullUpdateCauses(&rare.animations, inputs);
    rare.animations.generation_causes = .empty;
    const started = monotonicNs();
    // Long Animation Frames §3.2.3: begin and end style recalculation of
    // document around the recalculation itself - the rendering update's
    // (step 16.2.1, a style period "record rendering time" counts) or a read
    // a script forced (updateStyleForRead: the pending script's forced style
    // duration). Nothing else of step 16 is inside it: its pending
    // animations can settle a promise, an entry point of its own.
    const lookups = beginClassLookups(document);
    defer endClassLookups(lookups);
    rare.has_cache.open(engine.allocator);
    defer rare.has_cache.close();
    const style_work = script_timing.beginStyleOrLayoutWork(document, .style);
    defer script_timing.endStyleOrLayoutWork(style_work);
    // Every mark is passed (updateSubtree clears them).
    rare.invalidation.pending = false;
    defer {
        const ns: u64 = @intCast(@max(0, monotonicNs() - started));
        rare.animations.counts.recordFull(caller, causes, ns);
        if (rare.animations.trace) update_counts.traceUpdate(document, caller, true, causes, ns);
    }
    rare.animations.updated_volatile = updateSubtree(engine.allocator, root) catch return;
    // The update itself may move nothing it is keyed on; record what it saw.
    rare.animations.updated = inputs;
}

/// The monotonic clock (ns): the full updates' time (update_counts.Counts).
fn monotonicNs() i64 {
    return @intCast(@import("platform").monotonicNow().ns);
}

/// Why a full update runs (GitHub #427): each input of `gate.updated` that
/// `now` moved - the generation by what moved it (`moveGeneration`), and
/// `generation_other` when nothing recorded a cause - or `first` when no
/// update had run, and `volatile_style` when the last met a volatile style.
fn fullUpdateCauses(gate: *const AnimationGate, now: AnimationGate.Inputs) update_counts.Causes {
    var causes: update_counts.Causes = .empty;
    const updated = gate.updated orelse {
        causes.insert(.first);
        return causes;
    };
    if (gate.updated_volatile) causes.insert(.volatile_style);
    if (updated.key.tree_version != now.key.tree_version) causes.insert(.tree);
    if (updated.key.slot_version != now.key.slot_version) causes.insert(.slot);
    for (updated.key.singletons, now.key.singletons, 0..) |was, is, index| {
        if (was != is) causes.insert(update_counts.Cause.ofSingleton(index));
    }
    if (updated.sheets_version != now.sheets_version) causes.insert(.sheets);
    if (updated.key.generation != now.key.generation) {
        var it = gate.generation_causes.iterator();
        var any = false;
        while (it.next()) |cause| {
            causes.insert(update_counts.Cause.ofGeneration(cause));
            any = true;
        }
        if (!any) causes.insert(.generation_other);
    }
    return causes;
}

/// GitHub #427: `document`'s style update counts (update_counts.Counts),
/// or null while it has no rare style state.
pub fn styleUpdateCounts(document: *runtime.Instance) ?update_counts.Counts {
    const engine = hooks.engineOf(document) orelse return null;
    const rare = engine.rare orelse return null;
    return rare.animations.counts;
}

/// A style update of `document` keeps its class-name look-ups (GitHub
/// #315, attribute_values.Table.findForStyle): each selector class name is
/// looked up in its Browser's values table once per update, not once per
/// check - Blink's selectors hold their class names as atoms, compared by
/// identity (SelectorChecker::CheckOne). Returns the table to end with
/// `endClassLookups` (in a defer: an error exit or an update inside an
/// update never leaves the look-ups kept, nor empties them under an outer
/// one - they nest by a count). Null when the Browser has no values table
/// yet (no class value made one).
fn beginClassLookups(document: *runtime.Instance) ?*attribute_values.Table {
    const scope = document.ctx.browser_scope orelse return null;
    const table = attribute_values.classTable(scope) orelse return null;
    table.beginStyleLookups();
    return table;
}

fn endClassLookups(table: ?*attribute_values.Table) void {
    if (table) |t| t.endStyleLookups();
}

/// The step-16 update when no style input of the whole document moved: the
/// whole subtree of each element a handled change invalidated
/// (`ElementStyle.walk.subtree`), found from `root` through the marks on
/// their shadow-including ancestors (`walk.descendants`), which it clears as
/// it passes - and, through each slot in those subtrees, the elements
/// assigned to it (`appendSlotted`). Returns whether any resolved style is
/// volatile.
fn updateInvalidated(allocator: Allocator, root: *NodeBase) !bool {
    var subtrees: std.ArrayList(*NodeBase) = .empty;
    defer subtrees.deinit(allocator);
    try collectMarked(allocator, root, true, &subtrees);
    // One walk context for the whole update (GitHub #586): its reads
    // prepared once and each started at its flat-tree parent's entry
    // (UpdateWalk.reader). Made at the first subtree, as the filter below:
    // an update that walks none - a change that reached no style, a class
    // set to the value it had - pays nothing for it.
    var reader: ?TreeStyleReader = null;
    defer if (reader) |*r| r.deinit();
    var walk: UpdateWalk = .{ .allocator = allocator };
    defer walk.deinit();
    // One ancestor filter for every subtree this update walks: a root next
    // to the last pushes only the ancestors they do not share, not its
    // whole chain and a fresh 4 KB filter ([ruling load119-42]). Made at
    // the first subtree: an update that walks none pays nothing for it.
    var filter: ?ancestor_filter.Walk = null;
    defer if (filter) |*f| {
        if (builtin.mode == .debug) countFilterPushes(root, f.pushes);
        f.deinit();
    };
    var any_volatile = false;
    var i: usize = 0;
    while (i < subtrees.items.len) : (i += 1) {
        const node = subtrees.items[i];
        if (!node.is_connected) continue;
        // The invalidated element first. When it keeps its serial (it
        // computed the style it had, and only subject-only changes reached
        // it: resolvedStyle), its descendants keep their caches: only the
        // marked ones below it are walked. Not when a read resolved it
        // since it was marked and moved its serial: its descendants may hold
        // the one it had before (Walk.resolved). A read that kept it left
        // the cache valid (`invalidated` clear) with the serial they hold -
        // it could keep it only because every mark was subject-only
        // (keep_eligible) - so that element is a keep too (GitHub #119,
        // [ruling load119-18]; Blink recalcs children only on a change of
        // their parent's style, StyleRecalcChange).
        const keep_candidate = if (instanceOf(node)) |element| blk: {
            const state = element_style.existingOf(element) orelse break :blk false;
            const cached = state.cached orelse break :blk false;
            break :blk !state.walk.resolved and (!cached.invalidated or cached.keep_serial);
        } else false;
        const serial = cachedSerialOf(node);
        if (reader == null) {
            reader = .init(allocator);
            walk.reader = &reader.?;
        }
        if (try walk.update(node)) any_volatile = true;
        if (keep_candidate and cachedSerialOf(node) == serial) {
            try collectMarked(allocator, node, false, &subtrees);
            continue;
        }
        if (filter == null) filter = .{ .allocator = allocator };
        // Its subtree below it: it was resolved just above (GitHub #586: the
        // walk resolved each such element twice, once here and once as its
        // subtree's root).
        if (try updateSubtreeWith(allocator, node, &filter.?, &reader.?, .below_root)) any_volatile = true;
        // Bounded: past it the rest resolve when read, or at the next full
        // update.
        if (subtrees.items.len < max_slotted_subtrees) try appendSlotted(allocator, &subtrees, node);
    }
    return any_volatile;
}

/// The elements under `from` (and `from` itself with `inclusive`) whose
/// whole subtree the update resolves (`ElementStyle.walk.subtree`, or no
/// style state at all), found through the marks on their shadow-including
/// ancestors (`walk.descendants`), which it clears as it passes; appended
/// to `out` in tree order.
fn collectMarked(allocator: Allocator, from: *NodeBase, inclusive: bool, out: *std.ArrayList(*NodeBase)) Allocator.Error!void {
    var stack: std.ArrayList(*NodeBase) = .empty;
    defer stack.deinit(allocator);
    if (inclusive) try stack.append(allocator, from) else try pushChildren(allocator, &stack, from);
    while (stack.pop()) |node| {
        if (node.node_type == NodeBase.ELEMENT_NODE) {
            const element = instanceOf(node) orelse continue;
            // An element never styled under a marked ancestor - no style
            // state, or one with no style in it (made since for something
            // else: its inline declaration block, element_style.of): inserted
            // since the last update (a full update leaves every connected
            // element a style, and an insertion makes no state -
            // invalidation's markInserted, [ruling stylerecalc1-18]). Its
            // whole subtree is resolved, as Blink's recalc resolves a node
            // whose NeedsStyleRecalc the insertion set.
            const state = element_style.existingOf(element) orelse {
                try out.append(allocator, node);
                continue;
            };
            if (state.cached == null) {
                state.walk = .{};
                try out.append(allocator, node);
                continue;
            }
            const walk = state.walk;
            // `resolved` stays for updateInvalidated, whose walk.update
            // clears it.
            state.walk = .{ .resolved = walk.subtree and walk.resolved };
            if (walk.subtree) {
                try out.append(allocator, node);
                continue;
            }
            if (!walk.descendants) continue;
        } else if (node.node_type != NodeBase.DOCUMENT_NODE and !isShadowRoot(node)) continue;
        try pushChildren(allocator, &stack, node);
    }
}

/// `node`'s children onto `stack`, in reverse so it hands them out in tree
/// order: a host's shadow tree, then its light children.
fn pushChildren(allocator: Allocator, stack: *std.ArrayList(*NodeBase), node: *NodeBase) Allocator.Error!void {
    var child = node.lastChild();
    while (child) |c| : (child = c.previousSibling()) try stack.append(allocator, c);
    if (node.is_shadow_host) if (@import("../tree_helpers.zig").shadowRootForHost(node)) |shadow| try stack.append(allocator, shadow);
}

/// The most subtrees the update follows through slots (`appendSlotted`).
const max_slotted_subtrees = 4096;

/// The elements assigned to the slots of `root`'s shadow-including subtree
/// that are not in it themselves: a slot's assigned nodes are its children
/// in the flat tree (CSS Scoping 3 3.1, "flattening"), which inherit from
/// it, but a host's light children - not the slot's descendants - so a
/// change above a slot reaches them only through it. The browsers' style
/// recalc walks the flat tree (Blink's Element::RecalcStyle through
/// FlatTreeTraversal, WebKit's Style::TreeResolver over the composed tree).
fn appendSlotted(allocator: Allocator, out: *std.ArrayList(*NodeBase), root: *NodeBase) Allocator.Error!void {
    var walk = @import("../tree_helpers.zig").ShadowIncludingWalk.init(root);
    while (walk.next()) |node| {
        const state = slot_helpers.slotState(node) orelse continue;
        for (state.assigned_nodes.items) |ref| {
            const assigned = ref.get() orelse continue;
            if (assigned.node_type != NodeBase.ELEMENT_NODE) continue;
            if (shadowIncludingInclusiveAncestor(root, assigned)) continue;
            try out.append(allocator, assigned);
        }
    }
}

/// Whether `ancestor` is `node` or one of its shadow-including ancestors.
fn shadowIncludingInclusiveAncestor(ancestor: *NodeBase, node: *NodeBase) bool {
    var at: ?*NodeBase = node;
    while (at) |current| {
        if (current == ancestor) return true;
        at = current.parent_node orelse blk: {
            if (!isShadowRoot(current)) break :blk null;
            const host = interfaces.ShadowRoot.get_host(instanceOf(current) orelse break :blk null) catch break :blk null;
            break :blk instance_bridge.getNodeBase(host);
        };
    }
    return false;
}

/// Resolve every connected element of the shadow-including subtree of
/// `root` (and the pseudo-element styles each has cached). Returns whether
/// any resolved style is volatile.
fn updateSubtree(allocator: Allocator, root: *NodeBase) !bool {
    var filter: ancestor_filter.Walk = .{ .allocator = allocator };
    defer filter.deinit();
    defer if (builtin.mode == .debug) countFilterPushes(root, filter.pushes);
    var reader: TreeStyleReader = .init(allocator);
    defer reader.deinit();
    return updateSubtreeWith(allocator, root, &filter, &reader, .inclusive);
}

/// Where a subtree walk starts (`updateSubtreeWith`): at its root, or below
/// it when the caller resolved the root already.
const SubtreeStart = enum { inclusive, below_root };

/// updateSubtree with the ancestor filter and the walk context of the
/// update it is part of: one update's subtrees share one filter, which
/// re-syncs to each subtree's root (ancestor_filter.Walk.enter; [ruling
/// load119-42]), and one reader (`UpdateWalk.reader`).
fn updateSubtreeWith(allocator: Allocator, root: *NodeBase, filter: *ancestor_filter.Walk, reader: *TreeStyleReader, start: SubtreeStart) !bool {
    var nodes = try @import("../tree_helpers.zig").getShadowIncludingInclusiveDescendants(allocator, root);
    defer nodes.deinit();
    // In tree order: the ancestor filter follows the walk down and up - for
    // a subtree large enough to repay it ([ruling load119-42]). Its fixed
    // cost per update is the 4 KB made and zeroed and the root's ancestors
    // pushed: perf_bench's style.geometry-read-toggle-300 re-walks one
    // card's subtree (12 elements, about 25 nodes) 2,600 times a launch and
    // read +11.9 M instructions with the filter on the Linux shadow pair -
    // about 4,600 an update. A rejected candidate saves one failed ancestor
    // match, a few hundred instructions (the saved espn.com copy: 361,201
    // rejections took a walk from 78 to 14 ms), and a page's elements
    // reject a handful each, so the filter breaks even somewhere around 10
    // to 25 elements; 64 nodes (about 30 elements with their text) is on
    // the safe side of that. Matching gives the same result either way.
    const filtered = nodes.items().len >= filtered_subtree_nodes;
    var walk: UpdateWalk = .{ .allocator = allocator, .filter = if (filtered) filter else null, .reader = reader };
    defer walk.deinit();
    var any_volatile = false;
    for (nodes.items(), 0..) |node, index| {
        if (index == 0 and start == .below_root) continue;
        if (node.node_type != NodeBase.ELEMENT_NODE or !node.is_connected) continue;
        if (try walk.update(node)) any_volatile = true;
    }
    return any_volatile;
}

/// The nodes (elements and others) a subtree walk needs before it uses the
/// ancestor filter (`updateSubtreeWith`).
const filtered_subtree_nodes = 64;

/// Debug builds: `pushes` elements an update's ancestor filter pushed,
/// counted on the document's engine (Rare.ancestor_filter_pushes) when that
/// has its Rare state.
fn countFilterPushes(node: *NodeBase, pushes: usize) void {
    const instance = node.registeredInstance() orelse return;
    const document = if (node.node_type == NodeBase.DOCUMENT_NODE) instance else (interfaces.Node.get_ownerDocument(instance) catch null) orelse return;
    const engine = hooks.engineOf(document) orelse return;
    const rare = engine.rare orelse return;
    rare.ancestor_filter_pushes += pushes;
}

/// One update's per-element step (updateSubtree, updateInvalidated).
const UpdateWalk = struct {
    allocator: Allocator,
    /// The ancestor filter of a walk over a subtree in tree order
    /// (updateSubtree); null for single elements.
    filter: ?*ancestor_filter.Walk = null,
    /// The update's walk context (GitHub #586): every read of the update
    /// goes through one TreeStyleReader, so its inputs are prepared once and
    /// each read starts at the nearest lineage entry it already read - in
    /// tree order, its flat-tree parent - instead of preparing again and
    /// validating the lineage from the root. Blink's style recalc carries
    /// one StyleRecalcContext down the tree (core/css/style_recalc_context.h)
    /// and WebKit's Style::TreeResolver a parent stack (style/
    /// StyleTreeResolver.cpp, pushParent): neither validates an ancestor per
    /// element. No script runs during an update, and nothing it resolves
    /// moves the tree version, the generation or the slot version the
    /// reader's inputs are taken at (Debug asserts it at each read:
    /// readerInputs). The reader's own ancestor filter stays unused: the
    /// walk's `filter` is the one its matching reads.
    reader: ?*TreeStyleReader = null,
    names: std.ArrayList([]u8) = .empty,
    /// Asked after the first resolution: the active sheets exist then.
    generated: ?bool = null,

    fn deinit(self: *UpdateWalk) void {
        for (self.names.items) |n| self.allocator.free(n);
        self.names.deinit(self.allocator);
    }

    /// Resolve `node`'s style, the pseudo-element styles it has cached, and
    /// the pseudo-elements a browser makes a box for without a read; clear
    /// its walk marks. Returns whether its style is volatile.
    fn update(self: *UpdateWalk, node: *NodeBase) !bool {
        const allocator = self.allocator;
        const element = instanceOf(node) orelse return false;
        if (builtin.mode == .debug) countWalkVisit(element);
        // Walked: no mark of the invalidation's is left on it.
        if (element_style.existingOf(element)) |state| state.walk = .{};
        _ = resolvedStyleWith(element, null, self.filter, self.reader) catch return false;
        if (self.generated == null) self.generated = generatedPseudoRules(node);
        const state = element_style.existingOf(element) orelse return false;
        const any_volatile = if (state.cached) |cached| cached.@"volatile" else false;
        // The pseudo-element styles already cached, by name: resolving one
        // may replace the list's entries.
        for (self.names.items) |n| allocator.free(n);
        self.names.clearRetainingCapacity();
        for (state.pseudo.items) |p| {
            // A ::before, ::after or ::marker no rule makes has no box and
            // no animation: its style is resolved when read (pseudoMayGenerate).
            if (isGeneratedPseudo(p.name)) if (state.cached) |c| if (!c.generated.has(p.name)) continue;
            try self.names.append(allocator, try allocator.dupe(u8, p.name));
        }
        // ::before, ::after and ::marker too, when an author sheet styles
        // one of them and a rule can match the element's
        // (Cached.generated): their CSS animations and transitions start at
        // this update as a browser's frame starts them, with no read.
        if (self.generated.?) try addGeneratedPseudos(allocator, &self.names, state);
        // A drop-down select's ::picker(select) too: its box exists whether
        // or not script reads it, so its style change events - and the
        // transitions they start, @starting-style's among them - come at
        // this update (HTML 15.5.16; customizable-select/select-picker-
        // starting-style.html, Chrome 157 1/1).
        if (selectKind(element) == .drop_down) try addPseudo(allocator, &self.names, "picker");
        try addViewTransitionPseudos(allocator, &self.names, node);
        for (self.names.items) |n| _ = resolvedStyleWith(element, n, self.filter, self.reader) catch continue;
        return any_volatile;
    }
};

/// Debug builds: one element walked by the step-16 update, counted on its
/// document's engine (Rare.update_walk_visits) when that has its Rare state.
fn countWalkVisit(element: *runtime.Instance) void {
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return;
    const engine = hooks.engineOf(document) orelse return;
    const rare = engine.rare orelse return;
    rare.update_walk_visits += 1;
}

/// The serial of `node`'s cached style; 0 when it has none.
fn cachedSerialOf(node: *NodeBase) u32 {
    const element = instanceOf(node) orelse return 0;
    const state = element_style.existingOf(element) orelse return 0;
    const cached = state.cached orelse return 0;
    return cached.serial;
}

/// The document element's view transition pseudo-elements while its
/// document shows their tree (CSS View Transitions 1 §3.2): they are boxes
/// whose CSS animations - the transition's own and the author's - run with
/// no read, at the frames that drive the transition (§7.8 waits for them).
fn addViewTransitionPseudos(allocator: Allocator, names: *std.ArrayList([]u8), node: *NodeBase) Allocator.Error!void {
    const parent = node.parent_node orelse return;
    if (parent.node_type != NodeBase.DOCUMENT_NODE) return;
    const document = instanceOf(parent) orelse return;
    try view_transition_tree.appendPseudoElementNames(document, allocator, names);
}

/// The pseudo-elements a browser generates boxes for, whose CSS animations
/// and transitions run without a read: ::before, ::after, and ::marker on a
/// list item (CSS Pseudo 4).
fn addGeneratedPseudos(allocator: Allocator, names: *std.ArrayList([]u8), state: *ElementStyle) Allocator.Error!void {
    const cached = state.cached orelse return;
    const list_item = cached.style.display().list_item;
    for ([_][]const u8{ "marker", "before", "after" }) |name| {
        if (std.mem.eql(u8, name, "marker") and !list_item) continue;
        // Only where a rule can match it (Cached.generated): a browser makes
        // no ::before or ::after without one (Blink's
        // Element::CanGeneratePseudoElement), so no animation runs there.
        if (!cached.generated.has(name)) continue;
        try addPseudo(allocator, names, name);
    }
}

/// Add the pseudo-element `name` to `names` unless it is there.
fn addPseudo(allocator: Allocator, names: *std.ArrayList([]u8), name: []const u8) Allocator.Error!void {
    for (names.items) |n| if (std.mem.eql(u8, n, name)) return;
    try names.append(allocator, try allocator.dupe(u8, name));
}

/// Whether an author sheet of `node`'s document or of one of its shadow
/// trees has a rule for ::before, ::after or ::marker (found once per build
/// of the active sheets). Without one those pseudo-elements generate no box
/// with an animation, and the step-16 update resolves none of them.
fn generatedPseudoRules(node: *NodeBase) bool {
    var root = node;
    while (root.parent_node) |p| root = p;
    while (isShadowRoot(root)) {
        const host = interfaces.ShadowRoot.get_host(instanceOf(root) orelse return false) catch return false;
        root = instance_bridge.getNodeBase(host) orelse return false;
        while (root.parent_node) |p| root = p;
    }
    const document = instanceOf(root) orelse return false;
    const engine = hooks.engineOf(document) orelse return false;
    const active = if (engine.active) |*a| a else return false;
    if (active.generated_pseudo_rules) |known| return known;
    const found = sheetsStyleGenerated(active.sheets.items) or for (active.scopes.items) |*scope| {
        if (sheetsStyleGenerated(scope.sheets.items)) break true;
    } else false;
    active.generated_pseudo_rules = found;
    return found;
}

fn sheetsStyleGenerated(sheets: []const ActiveSheet) bool {
    for (sheets) |*s| {
        const b = &s.contents.buckets;
        for ([_][]const u32{ b.pseudo.items, b.slotted.items, b.part.items }) |indices| for (indices) |index| {
            const p = s.contents.rules.items[index].pseudo orelse continue;
            if (std.ascii.eqlIgnoreCase(p, "before") or std.ascii.eqlIgnoreCase(p, "after") or std.ascii.eqlIgnoreCase(p, "marker")) return true;
        };
    }
    return false;
}

/// CSS Transitions 2 6.2 "requirements on pending style changes": before
/// getAnimations() answers, the pending style changes of `root` - an
/// element (its subtree too with `subtree`), a document or a shadow root -
/// are processed. The element itself is always resolved; a subtree only in a
/// document that declares transitions or animations (none can start
/// elsewhere).
pub fn flushForAnimations(root: *runtime.Instance, subtree: bool) void {
    const node = instance_bridge.getNodeBase(root) orelse return;
    if (node.node_type == NodeBase.ELEMENT_NODE) {
        _ = resolvedStyle(root, null) catch {};
        if (element_style.existingOf(root)) |state| {
            // Its cached pseudo-element styles, and ::before, ::after and
            // ::marker, whose animations a browser runs without a read.
            const allocator = root.ctx.allocator;
            var names: std.ArrayList([]u8) = .empty;
            defer {
                for (names.items) |n| allocator.free(n);
                names.deinit(allocator);
            }
            for (state.pseudo.items) |p| {
                // One no rule makes runs no animation (pseudoMayGenerate).
                if (isGeneratedPseudo(p.name)) if (state.cached) |c| if (!c.generated.has(p.name)) continue;
                const copy = allocator.dupe(u8, p.name) catch break;
                names.append(allocator, copy) catch {
                    allocator.free(copy);
                    break;
                };
            }
            addGeneratedPseudos(allocator, &names, state) catch {};
            // The document element's view transition pseudo-elements while
            // their tree is shown (CSS View Transitions 1 §3.2).
            addViewTransitionPseudos(allocator, &names, node) catch {};
            for (names.items) |name| _ = resolvedStyle(root, name) catch {};
        }
        if (!subtree) return;
    }
    const document = if (node.node_type == NodeBase.DOCUMENT_NODE) root else (interfaces.Node.get_ownerDocument(root) catch null) orelse return;
    const engine = hooks.engineOf(document) orelse return;
    if (!engine.declaresAnimations()) return;
    _ = updateSubtree(engine.allocator, node) catch {};
}

/// CSS View Transitions 1 §7.1.1: `document`'s view transition state, made
/// with the engine's rare data; null for a document without a style engine.
pub fn viewTransitionState(document: *runtime.Instance) ?*@import("../view_transitions.zig").DocumentState {
    // A read: "update the rendering" asks for every document on every
    // rendering opportunity, so only startViewTransition() makes the rare
    // record (ensureViewTransitionState).
    const engine = hooks.engineOf(document) orelse return null;
    const rare = engine.rare orelse return null;
    return &rare.view_transitions;
}

/// `document`'s view transition state, made with the rare record if need
/// be; null when the document has no style engine.
pub fn ensureViewTransitionState(document: *runtime.Instance) Error!?*@import("../view_transitions.zig").DocumentState {
    const engine = hooks.engineOf(document) orelse return null;
    const rare = try engine.ensureRare();
    return &rare.view_transitions;
}

/// Replace `document`'s dynamic view transition style sheet's rules with
/// `text` (null: no rules). Every cached style is recomputed against it.
pub fn setViewTransitionSheet(document: *runtime.Instance, text: ?[]const u8) Error!void {
    const engine = hooks.engineOf(document) orelse return;
    // No rules to clear without a rare record: none is made for it.
    const rare = if (text == null) (engine.rare orelse return) else try engine.ensureRare();
    if (rare.view_transition_sheet == null and text == null) return;
    const made: ?*Contents = if (text) |t| try Contents.parse(engine.allocator, t, .{ .user_agent = true }) else null;
    if (rare.view_transition_sheet) |old| old.destroy();
    rare.view_transition_sheet = made;
    engine.moveGeneration(.view_transition);
}

/// Whether `document`'s style engine matches Fullscreen 5.2's user-agent
/// sheet now (StyleEngine.observeFullscreen): as of its last style read.
pub fn matchesFullscreenSheet(document: *runtime.Instance) bool {
    const engine = hooks.engineOf(document) orelse return false;
    const rare = engine.rare orelse return false;
    return rare.fullscreen_rules;
}

/// HTML "being rendered", as a layout-less Crane answers it (ruling Q4):
/// the element is connected, in a document with a browsing context, in the
/// flat tree, and neither it nor any flat-tree ancestor has `display:
/// none`; an element with `display: contents` has no box of its own (it is
/// "delegating its rendering to its children").
pub fn isBeingRendered(element: *runtime.Instance) Error!bool {
    return renderedInFlatTree(null, element, false, false);
}

/// HTML 6.6.2 also accepts an element delegating rendering to its children.
/// Accepting its own display:contents does not bypass a hidden ancestor.
pub fn isBeingRenderedOrDelegating(element: *runtime.Instance) Error!bool {
    return renderedInFlatTree(null, element, true, false);
}

/// HTML focusability and CSS UI 4 §6.3. Reuse the target's style read for
/// CSS inertness, without changing the general rendering predicates.
pub fn isRenderedForFocus(element: *runtime.Instance) Error!bool {
    return renderedInFlatTree(null, element, true, true);
}

/// Whether `element` or one of its flat-tree ancestors has a computed
/// `display: none` (AccName's hidden check: dom/accessibility.zig
/// displayHidden; GitHub #597). One read resolves the element's lineage, and
/// every ancestor's cached style is current after it, so the ancestors are
/// read from their caches: a read per ancestor per check was most of the
/// accessibility tree's reads (61 per element on a 7,251-element page).
/// Null for an element with no computed style: not connected, not in the
/// flat tree, no engine.
pub fn displayNoneInFlatTree(element: *runtime.Instance) Error!?bool {
    const style = (try resolvedStyle(element, null)) orelse return null;
    if (style.display().box == .none) return true;
    var current: *NodeBase = instance_bridge.getNodeBase(element) orelse return null;
    while (true) {
        var slotted = false;
        switch (flatParent(current, &slotted)) {
            .root, .none => return false,
            .element => |p| {
                current = p;
                const e = instanceOf(current) orelse return false;
                const state = element_style.existingOf(e) orelse return false;
                const cached = state.cached orelse return false;
                if (cached.style.display().box == .none) return true;
            },
        }
    }
}

/// Whether `element` generates a principal box, as far as computed style
/// says: connected, in the flat tree of a document with a browsing
/// context, not display: none (nor any flat-tree ancestor), not display:
/// contents itself, and not in skipped contents - Blink's "has a
/// LayoutObject" (dom.containing_block reads it; lane io2). An element
/// whose style cannot be resolved has none.
pub fn generatesPrincipalBox(element: *runtime.Instance) bool {
    return renderedInFlatTree(null, element, false, false) catch false;
}

/// `element`'s parent in the flat tree, when it is an element: its assigned
/// slot, its parent element, or the host of the shadow root it is a child
/// of. Null at the document, for an unassigned light child of a shadow
/// host, and outside a tree (dom.containing_block; lane io2).
pub fn flatTreeParentElement(element: *runtime.Instance) ?*runtime.Instance {
    const node = instance_bridge.getNodeBase(element) orelse return null;
    var slotted = false;
    return switch (flatParent(node, &slotted)) {
        .element => |parent| instanceOf(parent),
        .root, .none => null,
    };
}

/// `selection`: the resource selection asking, if one is (its count).
fn renderedInFlatTree(selection: ?*ResourceSelection, element: *runtime.Instance, comptime accepts_contents: bool, comptime check_interactivity: bool) Error!bool {
    return renderedInFlatTreeWith(selection, null, element, accepts_contents, check_interactivity);
}

/// renderedInFlatTree, the element's style read through `reader` when one
/// is given (TreeStyleReader.isBeingRendered*).
fn renderedInFlatTreeWith(selection: ?*ResourceSelection, reader: ?*TreeStyleReader, element: *runtime.Instance, comptime accepts_contents: bool, comptime check_interactivity: bool) Error!bool {
    const node = instance_bridge.getNodeBase(element) orelse return false;
    if (node.node_type != NodeBase.ELEMENT_NODE or !node.is_connected) return false;
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return false;
    const view = interfaces.Document.get_defaultView(document) catch null;
    if (view == null) return false;
    // Resolve the flat-tree lineage ONCE; every ancestor's cached style is
    // guaranteed current immediately after this call, avoiding an O(depth^2)
    // loop of redundant resolvedStyle calls.
    ResourceSelection.noteRead(selection);
    const style = (try resolvedStyleWith(element, null, if (reader) |r| &r.filter else null, reader)) orelse return false;
    if (style.display().box == .none) return false;
    if (!accepts_contents and style.display().box == .contents) return false;
    // Inherited computed interactivity is checked on the target only. An
    // explicit auto can restore CSS interaction, but not HTML inertness.
    // Chrome's extra propagation anticipates unmerged WHATWG/html#10956
    // (crbug.com/413291835); the current text and WPT require this rule.
    if (check_interactivity and style.keyword(.interactivity) == .inert) return false;
    if (ResourceSelection.sharing(selection)) |shared| return sharedLineage(shared, node);
    var current: *NodeBase = node;
    while (true) {
        var slotted = false;
        switch (flatParent(current, &slotted)) {
            .root => return true,
            .none => return false,
            .element => |p| {
                current = p;
                const e = instanceOf(current) orelse return false;
                ResourceSelection.noteRead(selection);
                const st = element_style.existingOf(e) orelse return false;
                const c = st.cached orelse return false;
                const s = c.style;
                if (s.display().box == .none) return false;
                // CSS Contain 2 section 4: skipped contents produce no boxes,
                // but the containing element keeps its own box.
                if (@import("content_visibility.zig").contentsSkipped(e, s)) return false;
            },
        }
    }
}

/// CSSOM 7.2 step 5's condition on `element`, but the flat tree's (which
/// computedStyle's null answers): connected, and its shadow-including root
/// has a browsing context whose container, if any, is being rendered.
pub fn hasComputedStyle(element: *runtime.Instance) Error!bool {
    const node = instance_bridge.getNodeBase(element) orelse return false;
    if (!node.is_connected) return false;
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return false;
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return false;
    if (navigable_container.of(window)) |container| {
        if (container != element and !try isBeingRendered(container)) return false;
    }
    // In the flat tree: computedStyle answers null otherwise, without this
    // resolving the style twice.
    return true;
}

/// Resource eligibility also excludes a slot's unused fallback subtree.
/// Keep the shared flat-parent algorithm unchanged; these resource walks
/// need the additional CSS Scoping 2.1 flattened-children rule.
fn resourceFlatParent(node: *NodeBase) FlatParent {
    var slotted = false;
    const parent = flatParent(node, &slotted);
    if (!slotted and parent == .element) {
        if (slot_helpers.slotState(parent.element)) |slot| if (slot.hasAssignedNodes()) return .none;
    }
    return parent;
}

/// One rendering step's resource selection (resource_loading.renderingSteps,
/// font_loading.selectUsedFonts): what it asked the style engine, passed to
/// the eligibility helpers below. GitHub #119: on news pages the selection
/// took 45-74% of the Browser thread, each element's and text's eligibility
/// reading every flat-tree ancestor's style again.
///
/// A selection made with an allocator (`init`) shares answers between the
/// nodes it asks about: what each node's flat-tree lineage answered is kept
/// for the step, so N elements and texts read each style a bounded number of
/// times instead of once per descendant. No script runs during the step and
/// no node moves, so an answer holds for all of it. Blink and WebKit select a
/// style's images when that element's style is resolved, each element once
/// (Blink ElementStyleResources::LoadPendingResources, WebKit
/// Style::loadPendingResources). A selection with no allocator (`.{}`)
/// shares nothing.
pub const ResourceSelection = struct {
    allocator: ?Allocator = null,
    /// isCssImageResourceOrigin's answer for a node: its resource flat-tree
    /// lineage has no display:none and reaches the document.
    origin: std.AutoHashMapUnmanaged(*NodeBase, bool) = .empty,
    /// renderedInFlatTree's walk for a node: whether its flat-tree ancestors'
    /// cached styles let it render (none is display:none or skips its
    /// contents, and the walk reaches the document).
    lineage: std.AutoHashMapUnmanaged(*NodeBase, bool) = .empty,
    /// fontStyleForText's check: whether a node or a DOM ancestor of it is a
    /// textarea.
    in_textarea: std.AutoHashMapUnmanaged(*NodeBase, bool) = .empty,
    /// One walk's nodes, before its answer is known.
    chain: std.ArrayListUnmanaged(*NodeBase) = .empty,
    /// The styles the selection read: each resolution and each cached style
    /// an eligibility walk looked at (tests).
    style_reads: usize = 0,

    pub fn init(allocator: Allocator) ResourceSelection {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *ResourceSelection) void {
        const allocator = self.allocator orelse return;
        self.origin.deinit(allocator);
        self.lineage.deinit(allocator);
        self.in_textarea.deinit(allocator);
        self.chain.deinit(allocator);
    }

    pub fn noteRead(selection: ?*ResourceSelection) void {
        if (selection) |s| s.style_reads += 1;
    }

    /// `selection`, when it shares answers.
    fn sharing(selection: ?*ResourceSelection) ?*ResourceSelection {
        const s = selection orelse return null;
        return if (s.allocator != null) s else null;
    }

    /// Record `answer` for every node of the walk just made.
    fn settle(self: *ResourceSelection, map: *std.AutoHashMapUnmanaged(*NodeBase, bool), answer: bool) Allocator.Error!bool {
        for (self.chain.items) |visited| try map.put(self.allocator.?, visited, answer);
        return answer;
    }
};

/// isCssImageResourceOrigin's lineage walk from `node`, sharing answers: a
/// node's answer is its own display's and then its resource flat parent's,
/// so every node a walk passes gets the answer the walk ends with.
fn sharedOrigin(selection: *ResourceSelection, node: *NodeBase) Error!bool {
    selection.chain.clearRetainingCapacity();
    var current = node;
    const answer = while (true) {
        if (selection.origin.get(current)) |known| break known;
        try selection.chain.append(selection.allocator.?, current);
        const instance = instanceOf(current) orelse break false;
        ResourceSelection.noteRead(selection);
        const style = (try resolvedStyle(instance, null)) orelse break false;
        if (style.display().box == .none) break false;
        switch (resourceFlatParent(current)) {
            .root => break true,
            .none => break false,
            .element => |parent| current = parent,
        }
    };
    return selection.settle(&selection.origin, answer);
}

/// renderedInFlatTree's ancestor walk from `node`, sharing answers: a node's
/// answer is its flat parent's cached style's and then the parent's own
/// answer, so every node a walk passes gets the answer the walk ends with.
fn sharedLineage(selection: *ResourceSelection, node: *NodeBase) Error!bool {
    selection.chain.clearRetainingCapacity();
    var current = node;
    const answer = while (true) {
        if (selection.lineage.get(current)) |known| break known;
        try selection.chain.append(selection.allocator.?, current);
        var slotted = false;
        switch (flatParent(current, &slotted)) {
            .root => break true,
            .none => break false,
            .element => |parent| {
                const e = instanceOf(parent) orelse break false;
                ResourceSelection.noteRead(selection);
                const st = element_style.existingOf(e) orelse break false;
                const c = st.cached orelse break false;
                if (c.style.display().box == .none) break false;
                if (@import("content_visibility.zig").contentsSkipped(e, c.style)) break false;
                current = parent;
            },
        }
    };
    return selection.settle(&selection.lineage, answer);
}

/// fontStyleForText's textarea check from `start` up the DOM parents,
/// sharing answers: a node is in a textarea when it or any ancestor is one.
fn sharedInTextarea(selection: *ResourceSelection, start: ?*NodeBase) Error!bool {
    selection.chain.clearRetainingCapacity();
    var ancestor = start;
    const answer = while (ancestor) |current| : (ancestor = current.parent_node) {
        if (selection.in_textarea.get(current)) |known| break known;
        try selection.chain.append(selection.allocator.?, current);
        const instance = instanceOf(current) orelse continue;
        if (instance.stateAs(interfaces.HTMLTextAreaElement.State) != null) break true;
    } else false;
    return selection.settle(&selection.in_textarea, answer);
}

/// Firefox/Safari fetch descendant CSS images in skipped contents (liaison
/// Q5 browser probe); all three exclude display:none and absent flat-tree
/// nodes. This deliberately has its own walk so the generic rendered
/// predicate's content-visibility rule does not change image requests.
pub fn isCssImageResourceOrigin(element: *runtime.Instance) Error!bool {
    return isCssImageResourceOriginIn(null, element);
}

/// `isCssImageResourceOrigin`, for a resource selection.
pub fn isCssImageResourceOriginIn(selection: ?*ResourceSelection, element: *runtime.Instance) Error!bool {
    const node = instance_bridge.getNodeBase(element) orelse return false;
    if (node.node_type != NodeBase.ELEMENT_NODE or !node.is_connected) return false;
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return false;
    if ((interfaces.Document.get_defaultView(document) catch null) == null) return false;
    if (ResourceSelection.sharing(selection)) |shared| return sharedOrigin(shared, node);
    var current = node;
    while (true) {
        const instance = instanceOf(current) orelse return false;
        ResourceSelection.noteRead(selection);
        const style = (try resolvedStyle(instance, null)) orelse return false;
        if (style.display().box == .none) return false;
        switch (resourceFlatParent(current)) {
            .root => return true,
            .none => return false,
            .element => |parent| current = parent,
        }
    }
}

/// Font selection uses the style that text inherits in the flat tree:
/// assigned text inherits from its slot; a shadow-root child from its host.
/// Fonts inside skipped contents do not start loading (Chrome/Firefox,
/// liaison Q5). An element's own box can render while its text is skipped.
/// HELD, as `computedStyle` holds.
pub fn fontStyleForText(selection: ?*ResourceSelection, node: *NodeBase) Error!?HeldStyle {
    if (node.node_type != NodeBase.TEXT_NODE or !node.is_connected) return null;
    // HTML 15.5.17: a textarea renders its current value, not its source
    // children. The control consumer reads that value through the interface.
    if (ResourceSelection.sharing(selection)) |shared| {
        if (try sharedInTextarea(shared, node.parent_node)) return null;
    } else {
        var ancestor = node.parent_node;
        while (ancestor) |current| : (ancestor = current.parent_node) {
            const instance = instanceOf(current) orelse continue;
            if (instance.stateAs(interfaces.HTMLTextAreaElement.State) != null) return null;
        }
    }
    const parent = switch (resourceFlatParent(node)) {
        .element => |element| instanceOf(element) orelse return null,
        .root, .none => return null,
    };
    if (!try isCssImageResourceOriginIn(selection, parent) or !try renderedInFlatTree(selection, parent, true, false)) return null;
    ResourceSelection.noteRead(selection);
    const style = (try resolvedStyle(parent, null)) orelse return null;
    return if (contentsSkipped(parent, style)) null else try held_style.hold(parent.ctx, style);
}

/// Q62's control probe: only a rendered control's displayed text and
/// first-available-font metrics request fonts, including empty controls.
/// HELD, as `computedStyle` holds.
pub fn fontStyleForControl(selection: ?*ResourceSelection, element: *runtime.Instance) Error!?HeldStyle {
    if (!try isCssImageResourceOriginIn(selection, element) or !try renderedInFlatTree(selection, element, false, false)) return null;
    ResourceSelection.noteRead(selection);
    const style = (try resolvedStyle(element, null)) orelse return null;
    return if (contentsSkipped(element, style)) null else try held_style.hold(element.ctx, style);
}

/// Whether the generated text of `element`'s pseudo-elements selects fonts:
/// generated text uses its originating element for flat-tree/contents
/// eligibility, while font matching reads the pseudo-element's style (the
/// caller's, held).
pub fn generatedTextSelectsFonts(selection: ?*ResourceSelection, element: *runtime.Instance) Error!bool {
    if (!try isCssImageResourceOriginIn(selection, element) or !try renderedInFlatTree(selection, element, true, false)) return false;
    ResourceSelection.noteRead(selection);
    const origin = (try resolvedStyle(element, null)) orelse return false;
    return !contentsSkipped(element, origin);
}

/// Tests: every eligibility answer one resource selection gives over
/// `document`'s shadow-including tree equals a fresh walk's - the answers a
/// selection shares between nodes (ResourceSelection) must be the ones each
/// node's own walk gives. Whether a style is answered, not which: a volatile
/// style is a new one on every read. Returns the nodes checked.
pub fn resourceEligibilityAgreesForTest(document: *runtime.Instance) !usize {
    if (!builtin.is_test) @compileError("resourceEligibilityAgreesForTest is for tests");
    const allocator = std.testing.allocator;
    const root = instance_bridge.getNodeBase(document) orelse return error.NoDocument;
    var nodes = try @import("../tree_helpers.zig").getShadowIncludingInclusiveDescendants(allocator, root);
    defer nodes.deinit();
    var selection = ResourceSelection.init(allocator);
    defer selection.deinit();
    var checked: usize = 0;
    for (nodes.items()) |node| {
        const instance = instanceOf(node) orelse continue;
        if (node.node_type == NodeBase.TEXT_NODE) {
            const shared = try fontStyleForText(&selection, node);
            defer if (shared) |held| held.release();
            const fresh = try fontStyleForText(null, node);
            defer if (fresh) |held| held.release();
            if ((shared == null) != (fresh == null)) {
                std.debug.print("fontStyleForText differs: shared {} fresh {}\n", .{ shared != null, fresh != null });
                return error.EligibilityDiffers;
            }
            checked += 1;
            continue;
        }
        if (node.node_type != NodeBase.ELEMENT_NODE) continue;
        const local = if (element_data.of(instance)) |data| data.localName() else "?";
        inline for (.{ "origin", "rendered", "delegating", "generated" }) |which| {
            const shared = try eligibilityForTest(which, &selection, instance);
            const fresh = try eligibilityForTest(which, null, instance);
            if (shared != fresh) {
                std.debug.print("{s} differs on <{s}>: shared {} fresh {}\n", .{ which, local, shared, fresh });
                return error.EligibilityDiffers;
            }
        }
        const shared = try fontStyleForControl(&selection, instance);
        defer if (shared) |held| held.release();
        const fresh = try fontStyleForControl(null, instance);
        defer if (fresh) |held| held.release();
        if ((shared == null) != (fresh == null)) {
            std.debug.print("fontStyleForControl differs on <{s}>: shared {} fresh {}\n", .{ local, shared != null, fresh != null });
            return error.EligibilityDiffers;
        }
        checked += 1;
    }
    return checked;
}

fn eligibilityForTest(comptime which: []const u8, selection: ?*ResourceSelection, element: *runtime.Instance) Error!bool {
    if (comptime std.mem.eql(u8, which, "origin")) return isCssImageResourceOriginIn(selection, element);
    if (comptime std.mem.eql(u8, which, "rendered")) return renderedInFlatTree(selection, element, false, false);
    if (comptime std.mem.eql(u8, which, "delegating")) return renderedInFlatTree(selection, element, true, false);
    return generatedTextSelectsFonts(selection, element);
}

fn contentsSkipped(element: *runtime.Instance, style: *const ComputedStyle) bool {
    // Q47 merge wiring: row118 e72b8c09 supplies CSS Contain 2 §4's
    // applicability check, including the originating element's own text.
    return @import("content_visibility.zig").contentsSkipped(element, style);
}

/// DOM "assign slottables" changed `slot`'s assigned nodes: every cached
/// style of its document is resolved again (a slotted element inherits
/// from its slot).
pub fn slotAssignmentChanged(slot: *NodeBase, old: []const slot_helpers.NodeRef, new: []const slot_helpers.NodeRef) void {
    const instance = instanceOf(slot) orelse return;
    const document = (interfaces.Node.get_ownerDocument(instance) catch null) orelse return;
    const engine = hooks.engineOf(document) orelse return;
    if (engine.resourceState()) |resources| resources.invalidate();
    // The nodes whose slot changed, and the slot (invalidation.
    // slotAssignmentChanged): Blink's SlotAssignment::RecalcAssignment marks
    // each slottable whose assigned slot changed through
    // Node::FlatTreeParentChanged, not the document (GitHub #119, [ruling
    // load119-26]). A dir=auto slot's direction reads its assigned nodes'
    // text, which reaches its flat-tree descendants' :dir(): every cached
    // style is keyed again, as is any change the invalidation cannot make.
    if (!isAutoDirection(instance) and invalidation.slotAssignmentChanged(slot, old, new)) return engine.stateChangeHandled(document);
    engine.moveSlotVersion();
}

/// Whether `element`'s dir attribute is in the auto state (HTML 3.2.6.4).
fn isAutoDirection(element: *runtime.Instance) bool {
    const data = element_data.of(element) orelse return true;
    const dir = data.findValue(null, "dir") orelse return false;
    return std.ascii.eqlIgnoreCase(dir, "auto");
}

/// The engine of `document`, for the owners' registration.
pub fn engineOf(document: *runtime.Instance) ?*StyleEngine {
    return hooks.engineOf(document);
}

/// CSSOM 6.2 "document or shadow root CSS style sheets" of `scope` - a
/// Document or a ShadowRoot - appended to `out`: the CSS style sheets
/// associated with it, in tree order (style and link elements whose root is
/// `scope` and that have a sheet - disabled ones and ones whose media does
/// not match included). Borrowed: valid until the sheets next change.
/// (Crane has no style sheets from HTTP Link headers.)
pub fn scopeSheets(scope: *runtime.Instance, out: *std.ArrayList(*SheetRecord), allocator: Allocator) Error!void {
    const scope_node = instance_bridge.getNodeBase(scope) orelse return;
    const document = if (scope_node.node_type == NodeBase.DOCUMENT_NODE) scope else ((interfaces.Node.get_ownerDocument(scope) catch null) orelse return);
    const engine = hooks.engineOf(document) orelse return;
    engine.orderOwners();
    var owners: std.ArrayList(*runtime.Instance) = .empty;
    defer owners.deinit(allocator);
    for (engine.owners.items) |o| {
        if (!o.live()) continue;
        const node = instance_bridge.getNodeBase(o.element) orelse continue;
        if (!node.is_connected) continue;
        var root = node;
        while (root.parent_node) |p| root = p;
        if (root != scope_node) continue;
        if (hooks.sheetOf(o.element) == null) continue;
        try owners.append(allocator, o.element);
    }
    for (owners.items) |owner| try out.append(allocator, hooks.sheetOf(owner).?);
}

/// CSS Font Loading 3 §4.2: discover CSS-connected faces from the same
/// active sheets that drive style. Imports precede their importing sheet;
/// adopted sheets and each shadow scope retain the engine's existing order.
/// `callback.visit(rule, root)` receives BORROWED pointers and must not
/// mutate styles, sheets or rules. A rule kept beyond this call takes ref().
/// The root labels declarations; this function makes no font lookup choice.
pub fn visitFontRules(document: *runtime.Instance, callback: anytype) !void {
    const engine = hooks.engineOf(document) orelse return;
    const active = try engine.ensureActive(document);
    try visitFontSheets(engine, document, active, active.sheets.items, document, callback);
    for (active.scopes.items) |scope| {
        const root = instanceOf(scope.root) orelse continue;
        try visitFontSheets(engine, document, active, scope.sheets.items, root, callback);
    }
}

fn visitFontSheets(engine: *StyleEngine, document: *runtime.Instance, active: *Active, sheets: []const ActiveSheet, root: *runtime.Instance, callback: anytype) !void {
    const generation = engine.generation;
    const sheets_version = engine.sheets_version;
    const tree_version = if (builtin.mode == .debug) refcount.treeVersion(document) else null;
    for (sheets) |sheet| for (sheet.contents.font_rules.items) |entry| {
        if (!sheet.contents.conditionHolds(entry.condition, &active.media)) continue;
        try callback.visit(entry.rule, root);
        if (builtin.mode == .debug) {
            // Check before reading the next borrowed index entry: a callback
            // that edits/rebuilds a sheet could otherwise invalidate it.
            std.debug.assert(engine.generation == generation and engine.sheets_version == sheets_version);
            std.debug.assert(refcount.treeVersion(document) == tree_version);
            std.debug.assert(active.contentsCurrent());
        }
    };
}

/// CSSOM View 4.2 "evaluate media queries and report changes" for
/// `document` (HTML update the rendering, step "for each doc of docs,
/// evaluate media queries and report changes for doc"): "For each
/// MediaQueryList object target that has doc as its document, in the order
/// they were created, oldest first", the list reports its own change
/// (`hooks.reportMediaQueryList`: it fires `change` if its matches state
/// changed since the last time). A listener can make or drop lists, so the
/// lists are taken first, and each is checked to be live before it runs.
pub fn reportMediaQueryChanges(document: *runtime.Instance) void {
    const engine = hooks.engineOf(document) orelse return;
    const rare = engine.rare orelse return;
    if (rare.media_query_lists.items.len == 0) return;
    const lists = engine.allocator.dupe(Owner, rare.media_query_lists.items) catch return;
    defer engine.allocator.free(lists);
    for (lists) |entry| {
        if (!entry.live()) continue;
        hooks.reportMediaQueryList(entry.element);
    }
}

test "layer order: first declaration, nested within the parent, children before the parent's own" {
    var tree = LayerTree.init(std.testing.allocator);
    defer tree.deinit();
    const type_layer = try tree.declare(null, "reset.type");
    const reset = try tree.declare(null, "reset");
    const framework = try tree.declare(null, "framework");
    const theme = try tree.declare(framework, "theme");
    try tree.order();
    try std.testing.expectEqual(@as(u16, 0), tree.nodes.items[type_layer].rank);
    try std.testing.expectEqual(@as(u16, 1), tree.nodes.items[reset].rank);
    try std.testing.expectEqual(@as(u16, 2), tree.nodes.items[theme].rank);
    try std.testing.expectEqual(@as(u16, 3), tree.nodes.items[framework].rank);
}
