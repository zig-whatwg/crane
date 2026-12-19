//! An element's style state: its style attribute's declaration block
//! (CSSOM 6.7, HTML 3.2.6.5 "the style attribute") and its computed style,
//! cached under the key the engine validates it by (design section 5.1).
//!
//! The type lives here and the Element owns the state - one pointer in its
//! internal state, the block allocated on first use and freed in its
//! deinit - so it dies with the element and no side table keyed by its
//! address can outlive it (lesson architecture-an-address-keyed-entry-a-
//! teardown-misses-is-inherited). WebKit keeps the same two things on the
//! element too: the inline style in its ElementData and the computed style
//! of an element with no renderer in its ElementRareData.
//!
//! Nothing here holds a node: a computed style holds values only.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const css = @import("css");
const hooks = @import("hooks.zig");
const css_transitions = @import("../animations/css_transitions.zig");
const css_animations = @import("../animations/css_animations.zig");

const ComputedStyle = css.computed_style.ComputedStyle;
const DeclarationBlock = css.declarations.DeclarationBlock;

/// The inputs a cached computed style was resolved under (design 5.1).
pub const Key = struct {
    /// The node document's style tree version: its DOM tree version less
    /// the changes the style invalidation handled by invalidating the
    /// styles they reach (StyleEngine.styleTreeVersion, invalidation.zig).
    tree_version: u64,
    /// The engine's active-sheet generation (sheets, their contents, the
    /// media environment).
    generation: u64,
    /// The engine's slot-assignment version.
    slot_version: u64 = 0,
    /// The document's focused, hovered, pointed, activated and target
    /// elements, by address and generation.
    singletons: [5]u64,

    pub fn eql(a: Key, b: Key) bool {
        return a.tree_version == b.tree_version and a.generation == b.generation and a.slot_version == b.slot_version and std.mem.eql(u64, &a.singletons, &b.singletons);
    }
};

/// Which document singletons (focus, hover, active, target) a cached style
/// depended on during matching (Blink's Element AffectedByFocus /
/// AffectedByHover / AffectedByActive / AffectedByTarget), plus whether this
/// element itself was focused when resolved.
///
/// Fits in 1 byte beside `volatile` and `rendered` in existing alignment
/// padding (ElementStyle stays pinned at 272 bytes).
pub const SingletonDeps = packed struct(u8) {
    /// Matching evaluated :focus-within, or evaluated :focus/:focus-visible
    /// outside the subject's own focus bucket (combinator, :has(), :not(),
    /// :is(), pseudo-element, :host, ::slotted).
    any_focus: bool = false,
    /// This element matched :focus when its style was resolved; a flip in
    /// its own focus state invalidates it (so Buckets.focus rules apply
    /// while focused and drop when blurred).
    was_focused: bool = false,
    /// Matching evaluated :hover.
    any_hover: bool = false,
    /// Matching evaluated :active.
    any_active: bool = false,
    /// Matching evaluated :target.
    any_target: bool = false,
    _pad: u3 = 0,
};

pub const Cached = struct {
    style: *ComputedStyle,
    /// The style without the animation and transition origins (the base
    /// style), OWNED, when it differs from `style`: kept only for an element
    /// an effect applied to, so that the next style change event has the
    /// before-change style CSS Transitions 1 section 3 compares (Blink keeps
    /// the base computed style on ElementAnimations for the same reason).
    /// Null: `style` is the base style.
    base: ?*ComputedStyle = null,
    key: Key,
    /// The style read per-element dynamic state not covered by a state
    /// invalidation hook (or inherited from one that did): resolved again on
    /// every read (design 5.3).
    @"volatile": bool,
    /// A change since it was resolved made it stale though its key still
    /// holds: a class, id, style, data-* or aria-* attribute change the
    /// style invalidation handled (invalidation.zig; WebKit's
    /// IsComputedStyleInvalidFlag). Resolved again when next read.
    invalidated: bool = false,
    /// Every change that invalidated it reached it only as a subject: no
    /// selector names the changed class, ID or attribute in an ancestor
    /// position (a descendant, child or sibling combinator, :has(),
    /// :nth-child(of S), a :host() argument). Its re-resolution then keeps
    /// its serial when the style it computes is the one it had, so its
    /// descendants stay cached (engine.resolvedStyle; Blink's
    /// StyleRecalcChange recalcs children only on a change).
    keep_serial: bool = false,
    /// A child's (or pseudo-element's) cascade took a non-inherited value
    /// from this style - `inherit` of a non-inherited longhand or of an
    /// `inherits: false` registered custom property (css.cascade.
    /// Dependencies.parent_non_inherited): a change of its non-inherited
    /// values then reaches its children, and its serial moves with them
    /// (engine.sameForChildren; Blink ComputedStyle::
    /// SetChildHasExplicitInheritance and ChildHasExplicitInheritance in
    /// ComputeDifferenceIgnoringInheritedFirstLineStyle).
    child_explicit_inheritance: bool = false,
    /// The pseudo-elements that make a box of their own and that a rule of
    /// the element's sheets can match (Blink's
    /// ComputedStyle::HasPseudoElementStyle): the ones the step-16 update
    /// resolves with no read (engine.addGeneratedPseudos).
    generated: Generated = .{},
    /// Document singleton dependencies recorded while matching this style.
    deps: SingletonDeps = .{},
    /// The element was being rendered when this style was resolved: no
    /// `display: none` on it or a flat-tree ancestor, and it has not been
    /// removed from the document since (its removing steps clear it). A
    /// style resolved while not rendered is no before-change style (CSS
    /// Transitions 1 section 3, CSS Transitions 2 section 3).
    rendered: bool = true,
    /// H-R3-ENGINE-KEY. The element's own animation component when resolved
    /// (dom.animations.effect_stack.component): 0 with no effect, so a
    /// running animation moves only its targets' keys.
    animations: u64 = 0,
    /// This style's serial (StyleEngine), and its flat-tree parent's when it
    /// was resolved: a parent resolved again since - an animated one or one
    /// whose own focus changed - makes its children resolve again too, so
    /// inheritance follows the new value. `base_serial` advances only on a
    /// real style change event (not an animation-only tick), so children know
    /// whether a parent's resolution is a CSS Transitions style change event.
    /// Four u32s occupy the exact same 16 bytes as two u64s.
    serial: u32 = 0,
    base_serial: u32 = 0,
    parent_serial: u32 = 0,
    parent_base_serial: u32 = 0,

    /// Whether this cached style's inputs still hold under `key` and
    /// `is_focused_now` (Blink's AffectedBy* selective invalidation):
    /// tree/generation/slot mismatches always invalidate; singleton moves
    /// invalidate only when this style depended on that singleton (or this
    /// element's own focus state flipped).
    pub fn validFor(self: *const Cached, key: Key, is_focused_now: bool) bool {
        if (self.invalidated) return false;
        if (self.key.tree_version != key.tree_version or
            self.key.generation != key.generation or
            self.key.slot_version != key.slot_version) return false;
        if (self.deps.was_focused != is_focused_now) return false;
        if (self.deps.any_focus and self.key.singletons[0] != key.singletons[0]) return false;
        if (self.deps.any_hover and self.key.singletons[1] != key.singletons[1]) return false;
        if (self.deps.any_active and (self.key.singletons[2] != key.singletons[2] or self.key.singletons[3] != key.singletons[3])) return false;
        if (self.deps.any_target and self.key.singletons[4] != key.singletons[4]) return false;
        return true;
    }

    /// The before-change style this cached style gives the next style
    /// change event: its base style, or null when it has none.
    pub fn beforeChange(self: *const Cached) ?*const ComputedStyle {
        if (!self.rendered) return null;
        return self.base orelse self.style;
    }

    /// The cache's hold on its styles ends: each is freed now, or by the
    /// last caller still reading it (dom.style.HeldStyle; lane cs1).
    fn release(self: Cached) void {
        self.style.release();
        if (self.base) |base| base.release();
    }
};

/// ::before, ::after and ::marker, by whether a rule can match them.
pub const Generated = packed struct(u8) {
    before: bool = false,
    after: bool = false,
    marker: bool = false,
    _: u5 = 0,

    pub const all: Generated = .{ .before = true, .after = true, .marker = true };

    pub fn has(self: Generated, name: []const u8) bool {
        if (std.mem.eql(u8, name, "before")) return self.before;
        if (std.mem.eql(u8, name, "after")) return self.after;
        if (std.mem.eql(u8, name, "marker")) return self.marker;
        return false;
    }
};

pub const PseudoCached = struct {
    /// The pseudo-element's name, lowercase (`before`).
    name: []u8,
    cached: Cached,
};

/// Values 5 §10 cache: scalar identities only, with no node or realm hold.
/// The document generation rejects address reuse; tree_version rejects moves
/// and adoption. Allocated only when a winning value asks for sibling counts.
pub const SiblingCounts = struct {
    value: css.math_values.TreeCounts,
    document_address: usize,
    document_generation: u64,
    tree_version: u64,

    pub fn matches(self: SiblingCounts, address: usize, generation: u64, version: u64) bool {
        return self.document_address == address and self.document_generation == generation and self.tree_version == version;
    }
};

/// The presentational hints an element's style keeps, by kind: HTML §15's
/// background hint (eight HTML table and body tags), HTML 15.3.4's font
/// hint (the HTML font element), SVG 2 §6.6's presentation attributes (SVG
/// elements) and HTML 15's dimension, pixel length and aspect-ratio hints
/// (dimension_hints.zig: body, tables, hr, embedded content). One slot - a
/// pointer on every styled element instead of four (lane quick1 b4) - holds
/// a short chain, at most one hint of each kind: the background and the
/// dimension hints land on the same table and body elements (GitHub #522).
/// Each hint type starts with this header (`header`), and the slot points at
/// the first. An SVG hint is shared between elements (svg_hints.Cache), so
/// its `next` is never written: no SVG element carries another kind.
pub const Hint = struct {
    kind: Kind,
    /// The next hint of the element's chain.
    next: ?*Hint = null,

    pub const Kind = enum(u8) { background, font, svg, dimension };
};

/// HTML §15's dynamic background hint. Allocated only for the eight
/// eligible HTML tags with a nonempty background attribute. The strings
/// and typed value have no DOM/realm back link.
pub const BackgroundHint = struct {
    header: Hint = .{ .kind = .background },
    allocator: Allocator,
    input: []u8,
    source: *css.style_values.ResourceSource,
    block: DeclarationBlock,

    pub fn destroy(self: *BackgroundHint) void {
        self.block.deinit();
        self.source.unref();
        self.allocator.free(self.input);
        self.allocator.destroy(self);
    }
};

/// Typed OM identity allocated only when computedStyleMap() is called.
/// Wrapper edges hold the map; this generation-checked link is weak.
pub const ComputedMapLink = struct {
    object: @import("rules.zig").ObjectLink = .{},
};

/// An element's CSS transitions (running and completed) and CSS animations,
/// for it and its pseudo-elements. OWNED by its ElementStyle; no engine
/// handle, so the element's teardown frees it with no engine call.
pub const StyleAnimations = struct {
    transitions: css_transitions.ElementTransitions = .{},
    css_animations: css_animations.ElementAnimations = .{},

    pub fn destroy(self: *StyleAnimations, allocator: Allocator) void {
        self.transitions.deinit(allocator);
        self.css_animations.deinit(allocator);
        allocator.destroy(self);
    }
};

pub const ElementStyle = struct {
    allocator: Allocator,
    /// The style attribute's declarations, once parsed.
    inline_block: ?DeclarationBlock = null,
    inline_state: InlineState = .unparsed,
    /// CSSOM "declaration block's updating flag": the block is being
    /// written into the attribute, whose change steps must not parse it.
    updating: bool = false,
    /// True when this ElementStyle block itself was allocated in its
    /// Browser's cage `.satellite` partition (`createForElement`); fits in
    /// existing alignment padding next to `updating` (`@sizeOf(ElementStyle)`
    /// stays pinned at 272 bytes).
    in_satellite: bool = false,
    /// Where HTML update the rendering 16.2.1's next style update walks
    /// after changes the style invalidation handled (invalidation.zig,
    /// engine.recalculateStyles): WebKit's needsStyleRecalc and
    /// childNeedsStyleRecalc flags, Blink's NeedsStyleRecalc and
    /// ChildNeedsStyleRecalc. In existing alignment padding.
    walk: Walk = .{},
    /// What the platform's layout last read of the element (GitHub #637):
    /// whether a value it reads may have moved since - the answer of
    /// dom.layout_source's `styleChanged` (protocol 6.9). In existing
    /// alignment padding.
    layout: LayoutRead = .{},
    /// What style matching read of the tree's structure around the element
    /// (`Structure`): the child-list invalidation's flags
    /// (invalidation.childListChanged). In existing alignment padding.
    structure: Structure = .{},
    sibling_counts: ?*SiblingCounts = null,
    cached: ?Cached = null,
    /// Typed OM §5.3 method identity. Wrapper edges keep this map live; this
    /// generation-checked identity is weak and is never read during teardown.
    computed_map: ?*ComputedMapLink = null,
    pseudo: std.ArrayList(PseudoCached) = .empty,
    /// The element's presentational hint (`Hint`): a background hint
    /// (resource_loading.backgroundHint), an HTML font element's
    /// color/face/size hint (font_hints.zig) or an SVG element's
    /// presentation attributes (svg_hints.zig).
    hint: ?*Hint = null,
    /// CSS Transitions 1 section 3 and CSS Animations 1 section 2: the
    /// element's transitions and CSS animations (dom.animations), made at the
    /// first of either. One pointer for both, so ElementStyle does not grow.
    /// Holds no engine handle: borrowed links and values.
    animations: ?*StyleAnimations = null,

    /// Whether a value the platform's layout reads of the element may have
    /// moved since its LayoutSource last answered it (GitHub #637): the
    /// element's own style, each of its ::before, ::after and ::marker
    /// boxes', and the HTML state its box takes (dom.layout_source
    /// `elementState`). A resolution moves a bit when its values differ
    /// where the layout reads (dom.layout_source.layoutValuesDiffer) - Blink
    /// decides the same at its style recalc (ComputedStyle::
    /// VisualInvalidationDiff), Gecko (ComputedStyle::CalcStyleDifference)
    /// and WebKit (Style::difference) too; the layout source's answers
    /// clear them. Every bit starts set: unknown is changed.
    pub const LayoutRead = packed struct(u8) {
        own: bool = true,
        before: bool = true,
        after: bool = true,
        marker: bool = true,
        /// HTML's state `style` last answered.
        state: State = .{},
        _: u1 = 0,

        pub const State = packed struct(u3) {
            line_if_empty: bool = false,
            base_select: bool = false,
            picker_open: bool = false,
        };

        /// The element's style was answered, with `state`.
        pub fn answered(self: *LayoutRead, state: State) void {
            self.own = false;
            self.state = state;
        }

        /// Pseudo-element `name`'s style was answered.
        pub fn answeredPseudo(self: *LayoutRead, name: []const u8) void {
            self.setPseudo(name, false);
        }

        /// The element's children were answered with these pseudo-elements'
        /// boxes: one listed with none has nothing more to answer.
        pub fn listed(self: *LayoutRead, before: bool, after: bool, marker: bool) void {
            if (!before) self.before = false;
            if (!after) self.after = false;
            if (!marker) self.marker = false;
        }

        /// A resolution of pseudo-element `name` that may have moved a value.
        pub fn markPseudo(self: *LayoutRead, name: []const u8) void {
            self.setPseudo(name, true);
        }

        pub fn anyChanged(self: LayoutRead) bool {
            return self.own or self.before or self.after or self.marker;
        }

        pub fn pseudoChanged(self: LayoutRead, name: []const u8) bool {
            if (std.mem.eql(u8, name, "before")) return self.before;
            if (std.mem.eql(u8, name, "after")) return self.after;
            if (std.mem.eql(u8, name, "marker")) return self.marker;
            return true;
        }

        /// Pseudo-element `name`'s bit as it is in `was`.
        pub fn restorePseudo(self: *LayoutRead, name: []const u8, was: LayoutRead) void {
            self.setPseudo(name, was.pseudoChanged(name));
        }

        fn setPseudo(self: *LayoutRead, name: []const u8, value: bool) void {
            if (std.mem.eql(u8, name, "before")) self.before = value else if (std.mem.eql(u8, name, "after")) self.after = value else if (std.mem.eql(u8, name, "marker")) self.marker = value;
        }
    };

    pub const Walk = packed struct(u8) {
        /// The element's style was invalidated: the update resolves its
        /// whole shadow-including subtree.
        subtree: bool = false,
        /// A shadow-including descendant's was: the update descends here.
        descendants: bool = false,
        /// A read resolved the element since `subtree` was set: its
        /// descendants may hold the serial it had before that resolution,
        /// so the update walks its whole subtree even when its own
        /// re-resolution keeps its serial (engine.updateInvalidated).
        resolved: bool = false,
        _: u5 = 0,
    };

    /// Blink's dynamic restyle flags (ContainerNode::
    /// ChildrenAffectedBy*Rules, Element::StyleAffectedByEmpty; WebKit's
    /// childrenAffectedBy*/styleAffectedByEmpty), set by style matching
    /// (selector_matching.Matcher.recordStructure) and never cleared: a
    /// flag set too often costs a resolution, one missing a stale style.
    /// The first six and `sibling_has_anchors` are about the element's
    /// CHILDREN - some child's match read it - `empty` and `has_anchor`
    /// about the element itself.
    pub const Structure = packed struct(u16) {
        /// Whether a child is its parent's first element child
        /// (:first-child, :only-child).
        first_child: bool = false,
        /// Whether a child is the last (:last-child, :only-child).
        last_child: bool = false,
        /// A child's position counted from the first: :nth-child(),
        /// :nth-of-type(), :first-of-type, :only-of-type, sibling-index()
        /// and sibling-count().
        forward: bool = false,
        /// Counted from the last: :nth-last-child(), :nth-last-of-type(),
        /// :last-of-type, :only-of-type, sibling-count().
        backward: bool = false,
        /// A child's previous element sibling (the `+` combinator).
        direct_adjacent: bool = false,
        /// A child's earlier element siblings (the `~` combinator).
        indirect_adjacent: bool = false,
        /// Whether the element itself has no element or text child (:empty).
        empty: bool = false,
        /// A style match evaluated a :has() in a rule's subject compound on
        /// the element itself - its anchor, whose own match alone depends on
        /// it (Blink's AffectedBySubjectHas, set in SelectorChecker::
        /// CheckPseudoHas when in_rightmost_compound): a change in its
        /// descendants or later siblings an argument names invalidates the
        /// element (invalidation.walkHasAnchors).
        has_anchor: bool = false,
        /// Some child is the anchor of a :has() whose argument starts with
        /// `+` or `~`: a change at a child, or in a child's subtree, looks
        /// for anchors among the earlier children (Blink's
        /// SiblingsAffectedByHas flags; WebKit's
        /// affectedByHasWith*SiblingRelationship on the parent).
        sibling_has_anchors: bool = false,
        /// The same for a :has() in a compound left of a combinator, or in
        /// an argument matched against other elements (:nth-child(of S),
        /// :host(S)): what matches on the anchor - its descendants, its
        /// later siblings - may change too (Blink's AffectedByNonSubjectHas;
        /// invalidation.invalidateHasAnchor applies the sheets' has_outer).
        has_non_subject_anchor: bool = false,
        _: u6 = 0,

        pub fn any(self: Structure) bool {
            return @as(u16, @bitCast(self)) != 0;
        }
    };

    pub const InlineState = enum {
        /// Parse the attribute's value on the next read.
        unparsed,
        parsed,
        /// Content Security Policy blocked the value: "the style rules
        /// defined in the attribute's value must not be applied".
        blocked,
    };

    pub fn create(allocator: Allocator) Allocator.Error!*ElementStyle {
        const self = try allocator.create(ElementStyle);
        self.* = .{ .allocator = allocator };
        return self;
    }

    /// Allocate an ElementStyle for a live Element in its Browser's cage
    /// `.satellite` partition (allocator-hardening batch B2, item 3). Sub-
    /// allocations (`pseudo` names, hints, animations) keep `element.ctx.allocator`.
    pub fn createForElement(element: *runtime.Instance) Allocator.Error!*ElementStyle {
        const scope = runtime.BrowserScope.ofInstance(element);
        if (scope.existingHeapEngine()) |eng| {
            const mem = try eng.allocSatellite(@sizeOf(ElementStyle), @alignOf(ElementStyle), @returnAddress());
            const self: *ElementStyle = @ptrCast(@alignCast(mem));
            self.* = .{ .allocator = element.ctx.allocator, .in_satellite = true };
            return self;
        }
        return create(element.ctx.allocator);
    }

    pub fn destroy(self: *ElementStyle) void {
        if (self.inline_block) |*block| block.deinit();
        if (self.sibling_counts) |counts| self.allocator.destroy(counts);
        if (self.computed_map) |link| self.allocator.destroy(link);
        self.dropHint();
        self.dropCache();
        self.pseudo.deinit(self.allocator);
        if (self.animations) |animations| animations.destroy(self.allocator);
        if (self.in_satellite) {
            runtime.heap.Engine.freeSatelliteOf(self, @sizeOf(ElementStyle), @alignOf(ElementStyle));
        } else {
            self.allocator.destroy(self);
        }
    }

    /// The element's transitions and CSS animations, made on first use.
    pub fn ensureAnimations(self: *ElementStyle) Allocator.Error!*StyleAnimations {
        if (self.animations) |animations| return animations;
        const made = try self.allocator.create(StyleAnimations);
        made.* = .{};
        self.animations = made;
        return made;
    }

    /// Cache a measured pair if possible; callers retain their stack answer
    /// on allocation failure, so caching never changes a computed value.
    pub fn cacheSiblingCounts(self: *ElementStyle, counts: SiblingCounts) bool {
        const record = self.sibling_counts orelse self.allocator.create(SiblingCounts) catch return false;
        record.* = counts;
        self.sibling_counts = record;
        return true;
    }

    /// The chain's hint of `kind`, if it holds one.
    fn hintOf(self: *const ElementStyle, kind: Hint.Kind) ?*Hint {
        var at = self.hint;
        while (at) |hint| : (at = hint.next) {
            if (hint.kind == kind) return hint;
        }
        return null;
    }

    /// The background hint, if the slot holds one.
    pub fn backgroundHint(self: *const ElementStyle) ?*BackgroundHint {
        const hint = self.hintOf(.background) orelse return null;
        return @alignCast(@fieldParentPtr("header", hint));
    }

    /// The font hint, if the slot holds one.
    pub fn fontHint(self: *const ElementStyle) ?*@import("font_hints.zig").FontHint {
        const hint = self.hintOf(.font) orelse return null;
        return @alignCast(@fieldParentPtr("header", hint));
    }

    /// The SVG presentation-attribute hint, if the slot holds one.
    pub fn svgHint(self: *const ElementStyle) ?*@import("svg_hints.zig").SvgHint {
        const hint = self.hintOf(.svg) orelse return null;
        return @alignCast(@fieldParentPtr("header", hint));
    }

    /// The dimension, pixel length and aspect-ratio hint, if the slot
    /// holds one (dimension_hints.zig).
    pub fn dimensionHint(self: *const ElementStyle) ?*@import("dimension_hints.zig").DimensionHint {
        const hint = self.hintOf(.dimension) orelse return null;
        return @alignCast(@fieldParentPtr("header", hint));
    }

    /// Keep `hint` in the slot: in place of the chain's hint of its kind
    /// (destroyed), else linked at the chain's head. An element alone in
    /// its kind writes no `next`: a shared SVG hint is never linked.
    pub fn setHint(self: *ElementStyle, hint: *Hint) void {
        var link: *?*Hint = &self.hint;
        while (link.*) |old| : (link = &old.next) {
            if (old.kind != hint.kind) continue;
            if (old.next) |rest| {
                // Another kind follows: an HTML hint, never a shared one.
                if (hint.kind == .svg) @panic("ElementStyle.setHint: an SVG hint linked into a chain");
                hint.next = rest;
                old.next = null;
            }
            link.* = hint;
            destroyHint(old);
            return;
        }
        if (self.hint) |first| {
            if (hint.kind == .svg or first.kind == .svg) @panic("ElementStyle.setHint: an SVG hint linked into a chain");
            hint.next = first;
        }
        self.hint = hint;
    }

    /// Unlink and destroy the chain's hint of `kind`, if any.
    fn dropKind(self: *ElementStyle, kind: Hint.Kind) void {
        var link: *?*Hint = &self.hint;
        while (link.*) |hint| : (link = &hint.next) {
            if (hint.kind != kind) continue;
            link.* = hint.next;
            hint.next = null;
            destroyHint(hint);
            return;
        }
    }

    pub fn dropBackgroundHint(self: *ElementStyle) void {
        self.dropKind(.background);
    }

    pub fn dropFontHint(self: *ElementStyle) void {
        self.dropKind(.font);
    }

    pub fn dropSvgHint(self: *ElementStyle) void {
        self.dropKind(.svg);
    }

    pub fn dropDimensionHint(self: *ElementStyle) void {
        self.dropKind(.dimension);
    }

    /// Drop the slot's hints, whatever their kinds.
    pub fn dropHint(self: *ElementStyle) void {
        while (self.hint) |hint| {
            self.hint = hint.next;
            hint.next = null;
            destroyHint(hint);
        }
    }

    fn destroyHint(hint: *Hint) void {
        switch (hint.kind) {
            .background => @as(*BackgroundHint, @alignCast(@fieldParentPtr("header", hint))).destroy(),
            .font => @as(*@import("font_hints.zig").FontHint, @alignCast(@fieldParentPtr("header", hint))).destroy(),
            .svg => @as(*@import("svg_hints.zig").SvgHint, @alignCast(@fieldParentPtr("header", hint))).destroy(),
            .dimension => @as(*@import("dimension_hints.zig").DimensionHint, @alignCast(@fieldParentPtr("header", hint))).destroy(),
        }
    }

    /// Forget every cached style.
    pub fn dropCache(self: *ElementStyle) void {
        // Unknown from here: what the layout read is compared with nothing.
        self.layout = .{ .state = self.layout.state };
        if (self.cached) |c| c.release();
        self.cached = null;
        for (self.pseudo.items) |p| {
            p.cached.release();
            self.allocator.free(p.name);
        }
        self.pseudo.clearRetainingCapacity();
    }

    /// Replace the cached style (taken). A value the layout reads may have
    /// moved (`layout.own`): a caller that compared them and found none
    /// puts the bit back as it was (engine.resolvedStyleWith).
    pub fn setCached(self: *ElementStyle, cached: Cached) void {
        if (self.cached) |old| old.release();
        self.cached = cached;
        self.layout.own = true;
    }

    /// The element left the document (its removing steps): no cached style
    /// of it is a before-change style any more.
    pub fn markRemoved(self: *ElementStyle) void {
        if (self.cached) |*c| c.rendered = false;
        for (self.pseudo.items) |*p| p.cached.rendered = false;
    }

    pub fn pseudoCached(self: *ElementStyle, name: []const u8) ?*PseudoCached {
        for (self.pseudo.items) |*p| if (std.mem.eql(u8, p.name, name)) return p;
        return null;
    }

    /// Replace the cached style of pseudo-element `name` (taken). A value
    /// the layout reads of its box may have moved, as `setCached`.
    pub fn setPseudoCached(self: *ElementStyle, name: []const u8, cached: Cached) Allocator.Error!void {
        self.layout.markPseudo(name);
        if (self.pseudoCached(name)) |existing| {
            existing.cached.release();
            existing.cached = cached;
            return;
        }
        errdefer cached.release();
        const copy = try self.allocator.dupe(u8, name);
        errdefer self.allocator.free(copy);
        try self.pseudo.append(self.allocator, .{ .name = copy, .cached = cached });
    }
};

/// `element`'s style state, made on first use; null for an instance that
/// is not an Element (or before Element installed its hook).
pub fn of(element: *runtime.Instance) ?*ElementStyle {
    const slot = hooks.elementStyleSlot(element) orelse return null;
    if (slot.*) |found| return found;
    const made = ElementStyle.createForElement(element) catch return null;
    slot.* = made;
    hooks.controlStyleStateCreated(element);
    return made;
}

comptime {
    // In ReleaseFast/ReleaseSmall (`!std.debug.runtime_safety`), Zig packs the
    // optional tags of `inline_block: ?DeclarationBlock` and `cached: ?Cached`
    // (-16 B total: 272 -> 256 B). Pin both modes so neither silently grows.
    const expected: usize = if (std.debug.runtime_safety) 272 else 256;
    if (@sizeOf(usize) == 8 and @sizeOf(ElementStyle) != expected)
        @compileError(std.fmt.comptimePrint("ElementStyle size changed from {d} bytes: {d}", .{ expected, @sizeOf(ElementStyle) }));
}

/// `element`'s style state if it has one already.
pub fn existingOf(element: *runtime.Instance) ?*ElementStyle {
    const slot = hooks.elementStyleSlot(element) orelse return null;
    return slot.*;
}

test "an element's style state keeps one cached style per pseudo-element" {
    const state = try ElementStyle.create(std.testing.allocator);
    defer state.destroy();
    const key: Key = .{ .tree_version = 1, .generation = 1, .singletons = @splat(0) };
    state.setCached(.{ .style = try ComputedStyle.initial(std.testing.allocator), .key = key, .@"volatile" = false });
    state.setCached(.{ .style = try ComputedStyle.initial(std.testing.allocator), .key = key, .@"volatile" = false });
    try state.setPseudoCached("before", .{ .style = try ComputedStyle.initial(std.testing.allocator), .key = key, .@"volatile" = false });
    try state.setPseudoCached("before", .{ .style = try ComputedStyle.initial(std.testing.allocator), .key = key, .@"volatile" = false });
    try std.testing.expectEqual(@as(usize, 1), state.pseudo.items.len);
    try std.testing.expect(key.eql(state.pseudoCached("before").?.cached.key));
}

test "a cached style owns its base style, and a removed element's cache is no before-change style" {
    const state = try ElementStyle.create(std.testing.allocator);
    defer state.destroy();
    const key: Key = .{ .tree_version = 1, .generation = 1, .singletons = @splat(0) };
    const style = try ComputedStyle.initial(std.testing.allocator);
    const base = try ComputedStyle.initial(std.testing.allocator);
    state.setCached(.{ .style = style, .base = base, .key = key, .@"volatile" = false });
    try std.testing.expect(state.cached.?.beforeChange() == base);
    // Replacing it frees both (std.testing.allocator fails the test on a leak).
    const plain = try ComputedStyle.initial(std.testing.allocator);
    state.setCached(.{ .style = plain, .key = key, .@"volatile" = false });
    try std.testing.expect(state.cached.?.beforeChange() == plain);
    try state.setPseudoCached("before", .{ .style = try ComputedStyle.initial(std.testing.allocator), .base = try ComputedStyle.initial(std.testing.allocator), .key = key, .@"volatile" = false });
    state.markRemoved();
    try std.testing.expect(state.cached.?.beforeChange() == null);
    try std.testing.expect(state.pseudoCached("before").?.cached.beforeChange() == null);
}

test "the background hint's element types are not the font element (the hint slot holds one kind)" {
    const resource_loading = @import("resource_loading.zig");
    for ([_][]const u8{ "body", "table", "thead", "tbody", "tfoot", "tr", "td", "th" }) |name| {
        try std.testing.expect(resource_loading.hasBackgroundHint(name));
    }
    try std.testing.expect(!resource_loading.hasBackgroundHint("font"));
}

test "Cached.validFor selectively invalidates only on recorded singleton dependencies or own focus flips" {
    const base_key: Key = .{ .tree_version = 1, .generation = 2, .slot_version = 3, .singletons = .{ 10, 20, 30, 40, 50 } };
    const style = try ComputedStyle.initial(std.testing.allocator);
    defer style.release();
    const cached: Cached = .{ .style = style, .key = base_key, .@"volatile" = false, .deps = .{} };
    // Unrelated singleton changes keep an independent cached style valid.
    const moved_all: Key = .{ .tree_version = 1, .generation = 2, .slot_version = 3, .singletons = .{ 11, 21, 31, 41, 51 } };
    try std.testing.expect(cached.validFor(moved_all, false));
    // Own focus flipping always invalidates.
    try std.testing.expect(!cached.validFor(base_key, true));
    // Tree, generation, or slot version always invalidates.
    try std.testing.expect(!cached.validFor(.{ .tree_version = 2, .generation = 2, .slot_version = 3, .singletons = base_key.singletons }, false));
    try std.testing.expect(!cached.validFor(.{ .tree_version = 1, .generation = 3, .slot_version = 3, .singletons = base_key.singletons }, false));
    try std.testing.expect(!cached.validFor(.{ .tree_version = 1, .generation = 2, .slot_version = 4, .singletons = base_key.singletons }, false));
    // Recording any_focus invalidates when singletons[0] changes, but not singletons[1..].
    const focus_dep: Cached = .{ .style = style, .key = base_key, .@"volatile" = false, .deps = .{ .any_focus = true } };
    try std.testing.expect(focus_dep.validFor(.{ .tree_version = 1, .generation = 2, .slot_version = 3, .singletons = .{ 10, 99, 99, 99, 99 } }, false));
    try std.testing.expect(!focus_dep.validFor(.{ .tree_version = 1, .generation = 2, .slot_version = 3, .singletons = .{ 11, 20, 30, 40, 50 } }, false));
}
