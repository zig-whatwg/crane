//! Style invalidation for an attribute, child-list or text change: which
//! cached styles one change can make stale, instead of all of them.
//!
//! Every cached style is keyed on its document's DOM tree version
//! (element_style.Key), which every mutation moves, so one class change made
//! every style of the document stale - and the next geometry read, HTML
//! update the rendering 16.2.1's "recalculate styles" (engine.updateStyleForRead),
//! resolved every element and its ::before and ::after again (GitHub #131).
//! The browsers invalidate by the change: Blink's StyleEngine::
//! ClassChangedForElement, IdChangedForElement and AttributeChangedForElement
//! (core/css/style_engine.cc) collect the invalidation sets RuleInvalidationData
//! keeps for the changed class, id or attribute name and schedule them on the
//! element; WebKit's Style::ClassChangeInvalidation (style/
//! ClassChangeInvalidation.cpp) and its id and attribute siblings invalidate
//! by each name's MatchElement relation, which RuleFeatureSet computes per
//! compound selector (style/RuleFeature.cpp, computeNextRelation and
//! computeSubSelectorMatchElement): Subject, Parent and Ancestor; a
//! direct or indirect sibling; AnySibling for :nth-child(of S); a :has()
//! relation. Both mark the dirty elements and their ancestors (WebKit
//! Node::invalidateStyle -> markAncestorsForInvalidatedStyle), and the
//! next update walks only the marked paths (WebKit Document::updateStyleIfNeeded
//! returns when !needsStyleRecalc(); Blink's Document::
//! UpdateStyleAndLayoutTreeForElement when NeedsLayoutTreeUpdateForNode is
//! false, core/dom/document.cc).
//!
//! Crane's relations, from those (`Relation`):
//! - the element itself: always. A resolution of an element moves its
//!   serial, so each flat-tree descendant - whose cached style names its
//!   parent's serial - resolves again when next read, and so do its
//!   pseudo-elements: WebKit's Subject, Parent and Ancestor in one, and
//!   attr() (Blink's HasAttributeDependentStyle) with them.
//! - its next element sibling, when a selector reaches the name through a
//!   lone `+` (WebKit DirectSibling, and AncestorSibling through `+`);
//! - its following element siblings, through `~` or a chain of sibling
//!   combinators (IndirectSibling, AncestorSibling);
//! - all its element siblings, through :nth-child(An+B of S) (AnySibling);
//! - the :has() anchors on its path, when a :has() argument names it
//!   (`in_has`, `walkHasAnchors`, below);
//! - the whole document - the tree version's move stands, as before - when
//!   a selector reaches the name inside an @scope boundary, or a :has()
//!   argument holds a complex :is()/:where()/:not()/:nth-child(of S) that
//!   can match above its anchor (`has_opaque`), and for any attribute but
//!   class, id, style, data-* and
//!   aria-*, whose effects on matching are not all in selectors (a
//!   pseudo-class an attribute sets - :disabled, :checked, :link, :dir(),
//!   :lang() - or a presentational hint: Blink's per-element
//!   PseudoStateChanged and IsPresentationAttribute paths). A safe default:
//!   an allowlist.
//!
//! What the change did not invalidate keeps its cached style: the change
//! is HANDLED, and the document's style tree version - its DOM tree version
//! less the changes handled (StyleEngine.styleTreeVersion) - does not move.
//!
//! THE DEFAULT IS DOCUMENT-WIDE. Every check here that is not sure - an
//! attribute off the allowlist, a namespaced one, a name a selector reaches
//! in a way not modelled, a selector it cannot read, an ancestor with no
//! style state to mark, a change made while a style resolves, an element of
//! a use element's shadow tree, a realm whose style serials are not
//! counted (no animation registry) - and every change with nothing to gain (an
//! element out of the document, a document whose style was never read)
//! returns without handling the change, and
//! the tree version's move makes every style of the document stale, as it
//! did before this file.
//!
//! Child-list and text changes (queue 211, `childListChanged`,
//! `characterDataChanged`): one call per tree version move, beside each
//! link and unlink (dom.mutation) and each replace data (CharacterData),
//! as Blink's Element::ChildrenChanged runs CheckForEmptyStyleChange and
//! ContainerNode::CheckForSiblingStyleChanges, and WebKit's
//! Style::ChildChangeInvalidation its checkForSiblingStyleChanges. Their
//! flags - which children's matches read their position, their earlier
//! siblings, an element's emptiness - style matching records on the
//! elements (ElementStyle.Structure, selector_matching.recordStructure:
//! Blink's dynamic restyle flags). The same default: what reaches a style
//! outside the selectors' tree reads (`DocumentWide`, `textReaders`) leaves
//! the change to the whole document. Moves (DOM "move") and adoption never
//! reach here: their tree version moves stand.
//!
//! :has() (queue 219): style matching records each element whose :has() it
//! evaluated (its anchor) and, for a `+` or `~` argument, the anchor's
//! parent (ElementStyle.Structure.has_anchor and sibling_has_anchors: Blink's
//! AffectedBySubjectHas/AffectedByNonSubjectHas and SiblingsAffectedByHas
//! flags, set in SelectorChecker::CheckPseudoHas, core/css/
//! selector_checker.cc). A change an argument can see - a class, id or
//! attribute it names changed, an element it names or any element (an
//! argument reading positions or matching any element) inserted or removed
//! - walks up from the change for anchors: every ancestor, and the earlier
//! siblings at each level whose parent has `+`/`~` anchors (WebKit's
//! Invalidator::invalidateStyleWithMatchElement :has() walks, Source/
//! WebCore/style/StyleInvalidator.cpp; Blink's StyleEngine::
//! InvalidateAncestorsOrSiblingsAffectedByHas, core/css/style_engine.cc),
//! invalidating each anchor by how the compounds holding :has() relate to
//! their subjects (`has_outer`). Read at chromium main 909e76b78e91 and
//! 91009201191a, WebKit main 4109168d6af9 and c26fd40a5545.
//!
//! Read at chromium main 91009201191a and WebKit main c26fd40a5545
//! (2026-12-04), and for the child-list and text changes chromium main
//! 909e76b78e91 and WebKit main 4109168d6af9 (2026-12-05); the algorithm
//! only, no code.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const selector = @import("selector");
const NodeBase = @import("../node_base.zig").NodeBase;
const instance_bridge = @import("../instance_bridge.zig");
const element_data = @import("../element_data.zig");
const slot_helpers = @import("../slot_helpers.zig");
const refcount = @import("../refcount.zig");
const element_style = @import("element_style.zig");
const hooks = @import("hooks.zig");
const sheet_mod = @import("sheet.zig");
const engine_mod = @import("engine.zig");
const layout_source = @import("../layout_source.zig");

/// Which elements besides the changed one a name's selectors can reach.
pub const Relation = packed struct(u8) {
    next_sibling: bool = false,
    following_siblings: bool = false,
    any_siblings: bool = false,
    /// Not modelled: every style of the document is stale.
    document: bool = false,
    /// A compound left of a descendant or child combinator, or a :host()
    /// argument, names it: the element's descendants match on it (WebKit's
    /// Parent and Ancestor relations), so their caches cannot outlive its
    /// change even when its own style is unchanged.
    ancestor: bool = false,
    /// A :has() argument names it: the :has() anchors on the change's path
    /// (`walkHasAnchors`) may match differently (Blink's
    /// RuleInvalidationData::NeedsHasInvalidationForClass and its id,
    /// attribute and tag siblings; WebKit's hasPseudoClassInvalidationRuleSets).
    in_has: bool = false,
    /// The sibling compound it reaches is in an ancestor position: the
    /// siblings' descendants match on it too (`:nth-child(2 of .x) .y`,
    /// `.x + .b .c`), so the siblings never keep their subtrees' caches.
    /// Without it, a sibling's change is its own (Blink's sibling
    /// invalidation set with no descendant part).
    sibling_subtree: bool = false,
    _: u1 = 0,

    /// Whether the name reaches nothing but the element itself as a subject
    /// (and, through inheritance, its descendants): the condition for an
    /// invalidated element to keep its serial ([ruling stylerecalc1-2]).
    fn subjectOnly(self: Relation) bool {
        return !(self.ancestor or self.next_sibling or self.following_siblings or self.any_siblings or self.document);
    }

    fn merge(a: Relation, b: Relation) Relation {
        return @bitCast(@as(u8, @bitCast(a)) | @as(u8, @bitCast(b)));
    }
};

/// One rule's subject compound: keys (`Kind` and name) one of which every
/// element it matches carries - an id, a class, an attribute name or a
/// local name; or, when it names none, one of each argument's of an :is()
/// or :where() in it whose every argument's subject compound has one
/// (Blink's ExtractInvalidationSetFeaturesFromSelectorList: NarrowToFeatures
/// when all_sub_selectors_have_features) - or `whole` when there are none.
const Subject = union(enum) { whole, keys: SubjectKeys };

const SubjectKeys = struct {
    items: [capacity][]const u8 = undefined,
    len: u8 = 0,

    const capacity = 8;

    fn add(self: *SubjectKeys, key: []const u8) bool {
        for (self.items[0..self.len]) |known| if (known.ptr == key.ptr) return true;
        if (self.len == capacity) return false;
        self.items[self.len] = key;
        self.len += 1;
        return true;
    }
};

/// A descendant invalidation set (Blink's DescendantInvalidationSet): the
/// subject features (`Subject`) of the rules that name something in
/// an ancestor position, one of which each element those rules can style
/// carries - or `whole`, when some rule's subject names none.
pub const Subjects = struct {
    whole: bool = false,
    /// Interned in `Features.subject_keys`.
    keys: std.StringHashMapUnmanaged(void) = .empty,
    /// The kinds of the keys (`Probe`).
    kinds: Kinds = .{},
    /// The roots whose descendants this set walked since any style was
    /// last resolved, and no walked root left the tree since (`WalkMemo`),
    /// as addresses that are compared, never followed: a change of the same
    /// name on the same root then walks once while nothing consumes what the
    /// walk marked, as Blink schedules its invalidation sets and walks them
    /// once at the next update (core/css/invalidation/
    /// pending_invalidations.cc, PendingInvalidations::
    /// ScheduleInvalidationSetsForNode, applied by StyleInvalidator::
    /// Invalidate). Bounded: past it, every change walks.
    walked_memo: WalkMemo = .{},
    walked_len: u8 = 0,
    walked: [walked_capacity]usize = undefined,

    const walked_capacity = 8;

    fn hasWalked(self: *const Subjects, memo: WalkMemo, root: usize) bool {
        if (!memo.usable() or !self.walked_memo.eql(memo)) return false;
        for (self.walked[0..self.walked_len]) |known| if (known == root) return true;
        return false;
    }

    fn noteWalked(self: *Subjects, memo: WalkMemo, root: usize) void {
        if (!memo.usable()) return;
        if (!self.walked_memo.eql(memo)) {
            self.walked_memo = memo;
            self.walked_len = 0;
        }
        if (self.walked_len == walked_capacity) return;
        self.walked[self.walked_len] = root;
        self.walked_len += 1;
    }
};

/// When a walk memo stands (`Subjects.walked`): the last serial a style of
/// the document's event loop took (effect_stack.nextStyleSerial, a u64
/// counter every resolution moves and none reuses), so a memo dies with the
/// first style resolved after its walk - an update, or a read of anything
/// under its root, resolves its root first and may consume what the walk
/// marked; and the removal epoch (`Features.walk_epoch`), so it dies before
/// a walked root can be freed and its address reused. A serial of 0 (no
/// event loop) makes no memo.
const WalkMemo = struct {
    epoch: u64 = 0,
    serial: u64 = 0,

    fn eql(a: WalkMemo, b: WalkMemo) bool {
        return a.epoch == b.epoch and a.serial == b.serial;
    }

    fn usable(self: WalkMemo) bool {
        return self.serial != 0;
    }
};

/// The kind of a name a selector matches on.
const Kind = enum(u8) {
    class = 'c',
    id = 'i',
    attribute = 'a',
    /// A type selector's local name (a descendant set's subject feature).
    tag = 't',
};

/// Which kinds of key a descendant set holds: a walk reads only those of an
/// element (`Probe`).
const Kinds = packed struct(u8) {
    class: bool = false,
    id: bool = false,
    attribute: bool = false,
    tag: bool = false,
    _: u4 = 0,

    /// `key`'s kind, its first byte (`keyOf`); a byte no kind has reads as
    /// every kind.
    fn include(self: *Kinds, key: []const u8) void {
        const kind = std.enums.fromInt(Kind, key[0]) orelse {
            self.* = .{ .class = true, .id = true, .attribute = true, .tag = true };
            return;
        };
        switch (kind) {
            .class => self.class = true,
            .id => self.id = true,
            .attribute => self.attribute = true,
            .tag => self.tag = true,
        }
    }

    fn merge(self: Kinds, other: Kinds) Kinds {
        return @bitCast(@as(u8, @bitCast(self)) | @as(u8, @bitCast(other)));
    }
};

/// The names some selector of a document's sheets reaches through a sibling
/// combinator, :nth-child(of S), :has() or an @scope boundary, with the
/// relation (Blink's RuleInvalidationData, WebKit's RuleFeatureSet, reduced
/// to what Crane's invalidation tells apart). A name not here relates to
/// the changed element and its descendants only. Keys: the kind's letter, a
/// colon, the ASCII-lowercased name (a superset in a case-sensitive
/// document). Built from the active sheets when first asked after they were
/// built; freed with them (StyleEngine.Rare.invalidation).
pub const Features = struct {
    allocator: Allocator,
    // tombstones: built once from the active sheets and freed with them; its one removal undoes a failed insert.
    names: std.StringHashMapUnmanaged(Relation) = .empty,
    /// A selector this does not read (an unresolved `&`): every change is
    /// the whole document's.
    opaque_selector: bool = false,
    /// Some selector uses :has(), which reads an element's descendants and
    /// later siblings: a change may change what an element above or before
    /// it matches - its :has() anchors (`walkHasAnchors`, queue 219).
    uses_has: bool = false,
    /// What :has() arguments read (Blink's RuleInvalidationDataVisitor::
    /// CollectValuesInHasArgument and AddValueOfSimpleSelectorInHasArgument,
    /// core/css/invalidation/rule_invalidation_data_visitor.cc): their
    /// classes, ids and attribute names are in `names` with `in_has`, their
    /// type selectors' local names here.
    has_tags: std.StringHashMapUnmanaged(void) = .empty,
    /// An argument compound names no class, id, attribute or type (`*`, a
    /// pseudo-class alone, :not() - Blink's universal_in_has_argument and
    /// not_pseudo_in_has_argument): any element inserted or removed may
    /// change what it matches.
    has_universal: bool = false,
    /// An argument reads positions or adjacency: a structural pseudo-class
    /// (:first-child, :nth-child(), :empty and the rest), a sibling
    /// combinator inside it, or a `+` it starts with - so an element no
    /// argument names, inserted or removed beside one, may change its match
    /// (Blink's ChildrenAffectedByDirectAdjacentRules on the anchor's parent,
    /// and its :has() flags for the positional pseudo-classes).
    has_structural: bool = false,
    /// An argument holds a complex selector in :is(), :where(), :not() or
    /// :nth-child(of S) - which can match an element above the anchor, so
    /// a change above an anchor can change its match (Blink's
    /// AffectedByLogicalCombinationsInHas; WebKit's scope-breaking :has()
    /// that falls back to the whole document) - or a :has() is in an @scope
    /// boundary: every change of the document is the whole document's.
    has_opaque: bool = false,
    /// How the compounds holding a :has() relate to their selector's
    /// subject, merged: empty when every :has() is in a subject compound
    /// (an anchor whose style the change leaves equal may keep its serial),
    /// `ancestor` when the anchor's descendants match on it, a sibling
    /// relation when its later siblings do (Blink's AffectedByNonSubjectHas
    /// and its :has() invalidation sets; WebKit's non-subject :has() walks).
    has_outer: Relation = .{},
    /// Descendant invalidation sets (queue 233; Blink's
    /// DescendantInvalidationSet, built by RuleInvalidationDataVisitor::
    /// UpdateInvalidationSetsForComplex): for each name a compound in an
    /// ancestor position names, a feature of each of those rules' subject
    /// compounds - so a change of the name invalidates, under its element,
    /// only the descendants carrying one (`invalidateDescendants`), and
    /// the whole subtree when some subject names nothing. Keys borrowed
    /// from `names`.
    descendant_sets: std.StringHashMapUnmanaged(Subjects) = .empty,
    /// The same for the anchors of :has() in an ancestor position
    /// (`has_outer.ancestor`).
    has_subjects: Subjects = .{},
    /// Every rule's subject, when `collect_rule_subjects` asks for it: a
    /// document sheet's added or removed rules as one set
    /// (`invalidateRuleSubjects`, Blink's StyleEngine::
    /// InvalidateForRuleSetChanges).
    rule_subjects: Subjects = .{},
    collect_rule_subjects: bool = false,
    /// Some selector has a ::part(): it styles elements of a shadow tree
    /// that carry none of its subject compound's names.
    uses_part: bool = false,
    /// The same for the forward and backward positional pseudo-classes
    /// (:nth-child(), :nth-of-type(), :first-of-type and their kin) in an
    /// ancestor position: what a child-list change under a parent whose
    /// children they read reaches below those children
    /// (`childListInvalidation`). Blink's NthSiblingInvalidationSet matches
    /// every sibling, and its sibling-descendant set holds the features
    /// right of the positional compound (RuleInvalidationDataVisitor::
    /// AddFeaturesToInvalidationSetsForSimpleSelector, core/css/
    /// invalidation/rule_invalidation_data_visitor.cc; StyleInvalidator::
    /// SiblingData::MatchCurrentInvalidationSets pushes it).
    positional_subjects: Subjects = .{},
    /// The same for :first-child and :last-child (:only-child both): Blink's
    /// pseudo invalidation sets for kPseudoFirstChild and kPseudoLastChild,
    /// scheduled by ContainerNode::CheckForSiblingStyleChanges through
    /// Element::PseudoStateChanged.
    first_child_subjects: Subjects = .{},
    last_child_subjects: Subjects = .{},
    /// The subject features the sets hold, interned.
    // tombstones: built once from the active sheets and freed with them; its one removal undoes a failed insert.
    subject_keys: std.StringHashMapUnmanaged(void) = .empty,
    /// The subject feature of the rule being added (`addContents`).
    subject: Subject = .whole,
    /// Some selector reads a state a form control's presence elsewhere can
    /// change: a form's or fieldset's :valid/:invalid (or :user-valid,
    /// :user-invalid), a :default submit button, a radio group's
    /// :indeterminate (`insertionReachesDocument`).
    reads_form_aggregate: bool = false,
    /// How the compounds holding each attribute-driven pseudo-class
    /// (`PseudoGroup`) relate to their selector's subject, merged: what a
    /// change of an attribute driving it reaches beyond the element itself
    /// (Blink's pseudo invalidation sets, scheduled by
    /// Element::PseudoStateChanged).
    pseudo: [@typeInfo(PseudoGroup).@"enum".field_names.len]Relation = @splat(.{}),
    /// How many descendant walks (`invalidateDescendants`) changes of this
    /// document have made: a count tests read.
    descendant_walks: u64 = 0,
    /// The walk memos' removal epoch (`WalkMemo`): it moves at every removal
    /// that takes a walked root out of the tree (`noteRemoved`). An element
    /// is removed from the tree (a child-list change) before it can be
    /// freed and its address reused by another, so a memo naming an address
    /// names the element it was made for.
    walk_epoch: u64 = 1,
    /// The style serial when the change being handled began (`noteSerial`).
    style_serial: u64 = 0,
    /// The roots every set's memo holds under `memo_roots_memo`, for
    /// `noteRemoved`; past its capacity, any removal moves the epoch.
    memo_roots: [memo_roots_capacity]usize = undefined,
    memo_roots_len: u8 = 0,
    memo_roots_overflow: bool = false,
    memo_roots_memo: WalkMemo = .{},

    /// How the compounds that read each part of the tree's structure
    /// (ElementStyle.Structure) relate to their selector's subject: empty
    /// for a subject compound alone, so an element whose structural state
    /// changed may keep its serial (C1); `ancestor` when its descendants
    /// match on it; a sibling relation when its later siblings do.
    structural: Structural = .{},

    pub const Structural = struct {
        first_child: Relation = .{},
        last_child: Relation = .{},
        forward: Relation = .{},
        backward: Relation = .{},
        empty: Relation = .{},
        /// The compound right of a `+` or `~` combinator: the element whose
        /// earlier siblings changed.
        adjacent: Relation = .{},
    };

    const memo_roots_capacity = 16;

    /// The memo a walk made now stands under.
    fn memo(self: *const Features) WalkMemo {
        return .{ .epoch = self.walk_epoch, .serial = self.style_serial };
    }

    /// A change begins: the serial its walks' memos stand under.
    fn noteSerial(self: *Features, node: *NodeBase) void {
        self.style_serial = styleSerialOf(node);
    }

    fn noteMemoRoot(self: *Features, root: usize) void {
        const now = self.memo();
        if (!now.usable()) return;
        if (!self.memo_roots_memo.eql(now)) {
            self.memo_roots_memo = now;
            self.memo_roots_len = 0;
            self.memo_roots_overflow = false;
        }
        for (self.memo_roots[0..self.memo_roots_len]) |known| if (known == root) return;
        if (self.memo_roots_len == memo_roots_capacity) {
            self.memo_roots_overflow = true;
            return;
        }
        self.memo_roots[self.memo_roots_len] = root;
        self.memo_roots_len += 1;
    }

    /// `removed` has just left the tree, still held (refcount.
    /// unlinkChildHeld): when it or a node under it is a root a standing
    /// memo names, move the epoch, before that root can be freed and its
    /// address reused. Any other removal keeps the memos - a script
    /// removing children one by one under a walked root (WPT's
    /// css/selectors/invalidation/has-complexity.html) walks it once per
    /// update. The check walks the removed subtree, which the removal's own
    /// steps visit anyway (DOM "remove": each shadow-including descendant's
    /// removing steps).
    fn noteRemoved(self: *Features, removed: *NodeBase) void {
        if (!self.memo_roots_memo.eql(self.memo())) return;
        if (self.memo_roots_len == 0 and !self.memo_roots_overflow) return;
        if (self.memo_roots_overflow or self.holdsMemoRootIn(removed)) self.walk_epoch +%= 1;
    }

    fn holdsMemoRootIn(self: *const Features, removed: *NodeBase) bool {
        var at: ?*NodeBase = removed;
        while (at) |node| : (at = nextInSubtree(node, removed, true)) {
            if (node.node_type != NodeBase.ELEMENT_NODE) continue;
            const address = @intFromPtr(node);
            for (self.memo_roots[0..self.memo_roots_len]) |root| if (root == address) return true;
        }
        return false;
    }

    pub fn deinit(self: *Features) void {
        var it = self.names.keyIterator();
        while (it.next()) |key| self.allocator.free(key.*);
        self.names.deinit(self.allocator);
        var tags = self.has_tags.keyIterator();
        while (tags.next()) |key| self.allocator.free(key.*);
        self.has_tags.deinit(self.allocator);
        var sets = self.descendant_sets.valueIterator();
        while (sets.next()) |set| set.keys.deinit(self.allocator);
        self.descendant_sets.deinit(self.allocator);
        self.has_subjects.keys.deinit(self.allocator);
        self.rule_subjects.keys.deinit(self.allocator);
        self.positional_subjects.keys.deinit(self.allocator);
        self.first_child_subjects.keys.deinit(self.allocator);
        self.last_child_subjects.keys.deinit(self.allocator);
        var subjects = self.subject_keys.keyIterator();
        while (subjects.next()) |key| self.allocator.free(key.*);
        self.subject_keys.deinit(self.allocator);
    }

    /// Every rule of `contents`, and its @scope boundaries.
    pub fn addContents(self: *Features, contents: *const sheet_mod.Contents) Allocator.Error!void {
        for (contents.rules.items) |*rule| {
            self.subject = try self.subjectOf(&rule.complex.compound);
            if (self.collect_rule_subjects) try self.addSubject(&self.rule_subjects);
            try self.addComplex(rule.complex, .self, .plain);
        }
        self.subject = .whole;
        for (contents.scopes.items) |scope| {
            if (scope.start) |list| try self.addList(list, .self, .scope);
            if (scope.end) |list| try self.addList(list, .self, .scope);
        }
    }

    /// Where a selector is: a rule's own (`plain`), a :has() argument's
    /// (`has`), or an @scope boundary's (`scope`, whose every name stays
    /// the whole document's).
    const Context = enum { plain, has, scope };

    fn addList(self: *Features, list: *const selector.SelectorList, outer: Outer, ctx: Context) Allocator.Error!void {
        for (list.selectors) |*complex| try self.addComplex(complex, outer, ctx);
    }

    /// The relation of a compound to the subject of the whole selector it is
    /// in, for a change on the element it matches (WebKit's
    /// computeNextRelation, reduced).
    const Outer = enum {
        self,
        ancestor,
        next,
        following,
        any,
        /// The sibling relations whose sibling compound is in an ancestor
        /// position (`Relation.sibling_subtree`).
        next_subtree,
        following_subtree,
        any_subtree,

        /// Whether an element this relation names has descendants that
        /// match on it.
        fn hasSubtree(outer: Outer) bool {
            return switch (outer) {
                .ancestor, .next_subtree, .following_subtree, .any_subtree => true,
                .self, .next, .following, .any => false,
            };
        }
    };

    /// `complex`, whose subject relates to the whole selector's subject by
    /// `outer`. `combinators[i]` joins compound i+1 (its `compound`, on the
    /// left) to compound i (the subject for i = 0).
    fn addComplex(self: *Features, complex: *const selector.ComplexSelector, outer: Outer, ctx: Context) Allocator.Error!void {
        try self.addCompound(&complex.compound, outer, ctx);
        const pairs = complex.combinators;
        // The relation of the compound right of combinator i (compound i):
        // for a sibling combinator, of the element whose earlier siblings it
        // reads. A run of `+` reaches further through it - in `.a + .b +
        // .c`, `.b`'s relation is `next` - so the elements a run of length n
        // reaches after a change are the first and the n - 1 its relation
        // names (Blink bounds the same walk by MaxDirectAdjacentSelectors).
        var right: Outer = outer;
        for (pairs, 0..) |*pair, i| {
            switch (pair.combinator) {
                .NextSibling, .SubsequentSibling => try self.noteStructural("adjacent", right, ctx),
                .Descendant, .Child => {},
            }
            // The compound left of combinator i; what joins it to the
            // compound on its right.
            const relation: Outer = switch (pair.combinator) {
                .Descendant, .Child => .ancestor,
                .NextSibling, .SubsequentSibling => blk: {
                    const lone_next = pair.combinator == .NextSibling;
                    // The compound right of the combinator - the one a
                    // sibling of the changed element matches - is in an
                    // ancestor position: that sibling's descendants match on
                    // it (`right` is `outer` for i = 0).
                    const subtree = right.hasSubtree();
                    if (i == 0) {
                        // Its right is this selector's subject.
                        if (outer == .any or outer == .any_subtree) break :blk if (subtree) .any_subtree else .any;
                        if (lone_next and (outer == .self or outer == .ancestor)) break :blk if (subtree) .next_subtree else .next;
                        break :blk if (subtree) .following_subtree else .following;
                    }
                    // Its right reaches the subject through a descendant
                    // or child combinator: only that sibling's subtree.
                    const after = pairs[i - 1].combinator;
                    if (lone_next and (after == .Descendant or after == .Child)) break :blk if (subtree) .next_subtree else .next;
                    break :blk if (subtree) .following_subtree else .following;
                },
            };
            try self.addCompound(&pair.compound, relation, ctx);
            right = relation;
        }
    }

    /// The relation a compound of relation `outer` gives the element it
    /// matches (`note`'s, with the subject's own left empty).
    fn relationFor(outer: Outer) Relation {
        return switch (outer) {
            .self => .{},
            .ancestor => .{ .ancestor = true },
            .next => .{ .next_sibling = true },
            .following => .{ .following_siblings = true },
            .any => .{ .any_siblings = true },
            .next_subtree => .{ .next_sibling = true, .sibling_subtree = true },
            .following_subtree => .{ .following_siblings = true, .sibling_subtree = true },
            .any_subtree => .{ .any_siblings = true, .sibling_subtree = true },
        };
    }

    /// A structural read (or, for `adjacent`, a sibling combinator) in a
    /// compound of relation `outer`. Inside a :has() argument it is the
    /// anchors' (`has_structural`); inside an @scope boundary the
    /// document's. A positional, :first-child or :last-child read in an
    /// ancestor position adds the rule's subject to that read's descendant
    /// set (`positional_subjects`, `first_child_subjects`,
    /// `last_child_subjects`).
    fn noteStructural(self: *Features, comptime part: []const u8, outer: Outer, ctx: Context) Allocator.Error!void {
        const add: Relation = switch (ctx) {
            .plain => relationFor(outer),
            .has => {
                self.has_structural = true;
                return;
            },
            .scope => .{ .document = true },
        };
        @field(self.structural, part) = @field(self.structural, part).merge(add);
        if (!add.ancestor) return;
        if (comptime (std.mem.eql(u8, part, "forward") or std.mem.eql(u8, part, "backward"))) {
            try self.addSubject(&self.positional_subjects);
        } else if (comptime std.mem.eql(u8, part, "first_child")) {
            try self.addSubject(&self.first_child_subjects);
        } else if (comptime std.mem.eql(u8, part, "last_child")) {
            try self.addSubject(&self.last_child_subjects);
        }
    }

    /// An attribute-driven pseudo-class in a compound of relation `outer`.
    fn notePseudo(self: *Features, group: PseudoGroup, outer: Outer, ctx: Context) void {
        const add: Relation = switch (ctx) {
            .plain => relationFor(outer),
            .has => .{ .in_has = true },
            .scope => .{ .document = true },
        };
        self.pseudo[@backingInt(group)] = self.pseudo[@backingInt(group)].merge(add);
    }

    /// The merged relation of the pseudo-classes in `groups`.
    fn pseudoRelation(self: *const Features, groups: PseudoGroups) Relation {
        var relation: Relation = .{};
        inline for (@typeInfo(PseudoGroup).@"enum".field_names, @typeInfo(PseudoGroup).@"enum".field_values) |name, value| {
            if (@field(groups, name)) relation = relation.merge(self.pseudo[value]);
        }
        return relation;
    }

    fn addCompound(self: *Features, compound: *const selector.CompoundSelector, relation: Outer, ctx: Context) Allocator.Error!void {
        if (ctx == .has and !carriesValue(compound)) self.has_universal = true;
        for (compound.simple_selectors) |*simple| switch (simple.*) {
            .Class => |class| try self.note(.class, class.class_name, relation, ctx),
            .Id => |id| try self.note(.id, id.id, relation, ctx),
            .Attribute => |attribute| try self.note(.attribute, attribute.lower_name, relation, ctx),
            .NamespacedAttribute => |namespaced| try self.note(.attribute, namespaced.attribute.lower_name, relation, ctx),
            .Nesting => self.opaque_selector = true,
            .PseudoClass => |pseudo| switch (pseudo.kind) {
                .Not, .Is, .Where => |list| {
                    if (ctx == .has and hasComplex(list)) self.has_opaque = true;
                    try self.addList(list, relation, ctx);
                },
                .Has => |list| {
                    self.uses_has = true;
                    switch (ctx) {
                        .plain => {
                            self.has_outer = self.has_outer.merge(relationFor(relation));
                            if (relation == .ancestor) try self.addSubject(&self.has_subjects);
                        },
                        // A :has() in an @scope boundary: its scope's
                        // elements are no anchors the walk finds. (A
                        // :has() inside a :has() argument is invalid.)
                        .has, .scope => self.has_opaque = true,
                    }
                    // A `+` argument: an element inserted or removed right
                    // after an anchor moves what is next to it, whatever it
                    // is (Blink's ChildrenAffectedByDirectAdjacentRules).
                    for (list.selectors) |*relative| if ((relative.initial_combinator orelse .Descendant) == .NextSibling) {
                        self.has_structural = true;
                    };
                    try self.addList(list, relation, if (ctx == .scope) .scope else .has);
                },
                .FirstChild => try self.noteStructural("first_child", relation, ctx),
                .LastChild => try self.noteStructural("last_child", relation, ctx),
                .OnlyChild => {
                    try self.noteStructural("first_child", relation, ctx);
                    try self.noteStructural("last_child", relation, ctx);
                },
                .FirstOfType, .NthOfType => try self.noteStructural("forward", relation, ctx),
                .LastOfType, .NthLastOfType => try self.noteStructural("backward", relation, ctx),
                .OnlyOfType => {
                    try self.noteStructural("forward", relation, ctx);
                    try self.noteStructural("backward", relation, ctx);
                },
                .Empty => try self.noteStructural("empty", relation, ctx),
                .Valid, .Invalid, .UserValid, .UserInvalid => {
                    self.reads_form_aggregate = true;
                    self.notePseudo(.validity, relation, ctx);
                },
                .Default => {
                    self.reads_form_aggregate = true;
                    self.notePseudo(.default, relation, ctx);
                },
                .Indeterminate => {
                    self.reads_form_aggregate = true;
                    self.notePseudo(.indeterminate, relation, ctx);
                },
                .Link, .AnyLink, .Visited => self.notePseudo(.link, relation, ctx),
                .Enabled, .Disabled => self.notePseudo(.disabled, relation, ctx),
                .Checked => self.notePseudo(.checked, relation, ctx),
                .Required, .Optional => self.notePseudo(.required, relation, ctx),
                .ReadOnly, .ReadWrite => self.notePseudo(.read_write, relation, ctx),
                .PlaceholderShown, .Autofill => self.notePseudo(.placeholder, relation, ctx),
                .InRange, .OutOfRange => self.notePseudo(.range, relation, ctx),
                .Open, .Modal => self.notePseudo(.open, relation, ctx),
                .PopoverOpen => self.notePseudo(.popover, relation, ctx),
                .Lang => self.notePseudo(.lang, relation, ctx),
                .Dir => self.notePseudo(.dir, relation, ctx),
                .Heading => self.notePseudo(.heading, relation, ctx),
                .Playing, .Paused, .Seeking, .Buffering, .Stalled, .Muted, .VolumeLocked => self.notePseudo(.media, relation, ctx),
                .Defined => self.notePseudo(.defined, relation, ctx),
                .State => self.notePseudo(.custom_state, relation, ctx),
                // WebKit computeSubSelectorMatchElement: AnySibling.
                .NthChild, .NthLastChild => |pattern| {
                    if (pseudo.kind == .NthChild) try self.noteStructural("forward", relation, ctx) else try self.noteStructural("backward", relation, ctx);
                    if (pattern.of) |list| {
                        if (ctx == .has and hasComplex(list)) self.has_opaque = true;
                        // S is matched against the element's siblings:
                        // their descendants match on it too unless the
                        // compound is the subject.
                        try self.addList(list, if (relation == .self) .any else .any_subtree, ctx);
                        // And against the element itself, which S counts
                        // and the compound matches: a change of a name in S
                        // moves its own index among "the list composed of
                        // their inclusive siblings that match the selector
                        // list S" (Selectors 4 13.3.1), so in an ancestor
                        // position its descendants match on it as well -
                        // the rule's subject, through the name's descendant
                        // set (GitHub #623). Blink's RuleInvalidationData
                        // Visitor makes an :nth-child left of a combinator
                        // invalidate the whole subtree, with a TODO to
                        // extract the compound's features instead (core/css/
                        // invalidation/rule_invalidation_data_visitor.cc,
                        // chromium e82046791d66): this is that narrowing. A
                        // sibling position reaches no element `any` does not.
                        if (relation == .ancestor) try self.addList(list, .ancestor, ctx);
                    }
                },
                // A :host() argument: the host's shadow tree matches on it.
                .Host => |maybe| if (maybe) |list| try self.addList(list, .ancestor, ctx),
                else => {},
            },
            .PseudoElement => |pseudo| {
                if (pseudo.part_names.len != 0 or std.mem.eql(u8, pseudo.name, "part")) self.uses_part = true;
                if (pseudo.argument) |list| try self.addList(list, relation, ctx);
            },
            .Type => |type_selector| if (ctx == .has) try self.noteHasTag(type_selector.lower_name),
            .Universal, .NamespaceURI => {},
        };
    }

    /// Whether a :has() argument's compound names a class, id, attribute
    /// or type - itself, or through an :is() or :where() whose every
    /// argument is a compound that does (Blink's
    /// AddValueOfSimpleSelectorInHasArgument returning true). One that does
    /// not (`*`, a pseudo-class alone, :not()) matches elements no name
    /// tells apart: `has_universal`.
    fn carriesValue(compound: *const selector.CompoundSelector) bool {
        for (compound.simple_selectors) |*simple| switch (simple.*) {
            .Class, .Id, .Attribute, .NamespacedAttribute, .Type => return true,
            .PseudoClass => |pseudo| switch (pseudo.kind) {
                .Is, .Where => |list| {
                    for (list.selectors) |*complex| {
                        if (complex.combinators.len != 0 or !carriesValue(&complex.compound)) break;
                    } else return true;
                },
                else => {},
            },
            else => {},
        };
        return false;
    }

    /// Whether `list` holds a complex selector (one with a combinator).
    fn hasComplex(list: *const selector.SelectorList) bool {
        for (list.selectors) |*complex| if (complex.combinators.len != 0) return true;
        return false;
    }

    fn noteHasTag(self: *Features, lower_name: []const u8) Allocator.Error!void {
        if (self.has_tags.contains(lower_name)) return;
        const owned = try self.allocator.dupe(u8, lower_name);
        errdefer self.allocator.free(owned);
        try self.has_tags.put(self.allocator, owned, {});
    }

    fn note(self: *Features, kind: Kind, name: []const u8, relation: Outer, ctx: Context) Allocator.Error!void {
        const add: Relation = switch (ctx) {
            .plain => if (relation == .self) return else relationFor(relation),
            .has => .{ .in_has = true },
            .scope => .{ .document = true },
        };
        var buffer: [key_capacity]u8 = undefined;
        const key = keyOf(&buffer, kind, name) orelse {
            // Too long to key: every change of its kind is the document's.
            self.opaque_selector = true;
            return;
        };
        const entry = try self.names.getOrPut(self.allocator, key);
        if (entry.found_existing) {
            entry.value_ptr.* = entry.value_ptr.merge(add);
        } else {
            entry.key_ptr.* = self.allocator.dupe(u8, key) catch |err| {
                self.names.removeByPtr(entry.key_ptr);
                return err;
            };
            entry.value_ptr.* = add;
        }
        // A name in an ancestor position: its descendant set gets this
        // rule's subject.
        if (ctx == .plain and relation == .ancestor) {
            const set = try self.descendant_sets.getOrPut(self.allocator, entry.key_ptr.*);
            if (!set.found_existing) set.value_ptr.* = .{};
            try self.addSubject(set.value_ptr);
        }
    }

    /// Add the current rule's subject to `set`.
    fn addSubject(self: *Features, set: *Subjects) Allocator.Error!void {
        if (set.whole) return;
        switch (self.subject) {
            .whole => {
                set.whole = true;
                set.keys.clearAndFree(self.allocator);
            },
            .keys => |keys| for (keys.items[0..keys.len]) |key| {
                try set.keys.put(self.allocator, key, {});
                set.kinds.include(key);
            },
        }
    }

    /// The subject feature of a rule whose subject compound is `compound`
    /// (Blink's ExtractInvalidationSetFeaturesFromCompound, one feature
    /// rather than all): an id, else a class, else an attribute name, else
    /// a local name - each one every element the compound matches carries;
    /// `whole` when it names none (`*`, a pseudo-class alone).
    fn subjectOf(self: *Features, compound: *const selector.CompoundSelector) Allocator.Error!Subject {
        var keys: SubjectKeys = .{};
        if (!try self.addSubjectKeys(compound, &keys, 0)) return .whole;
        return .{ .keys = keys };
    }

    /// The keys of `compound` (`Subject`) into `keys`; false when it names
    /// none, or more than `keys` holds.
    fn addSubjectKeys(self: *Features, compound: *const selector.CompoundSelector, keys: *SubjectKeys, depth: u8) Allocator.Error!bool {
        var best: ?struct { kind: Kind, name: []const u8 } = null;
        for (compound.simple_selectors) |*simple| switch (simple.*) {
            .Id => |id| best = .{ .kind = .id, .name = id.id },
            .Class => |class| if (best == null or best.?.kind != .id) {
                best = .{ .kind = .class, .name = class.class_name };
            },
            .Attribute => |attribute| if (best == null or best.?.kind == .tag) {
                best = .{ .kind = .attribute, .name = attribute.lower_name };
            },
            .NamespacedAttribute => |namespaced| if (best == null or best.?.kind == .tag) {
                best = .{ .kind = .attribute, .name = namespaced.attribute.lower_name };
            },
            .Type => |type_selector| if (best == null) {
                best = .{ .kind = .tag, .name = type_selector.lower_name };
            },
            else => {},
        };
        if (best) |found| {
            const key = try self.internSubjectKey(found.kind, found.name) orelse return false;
            return keys.add(key);
        }
        // An :is() or :where() whose every argument's subject compound names
        // something: one of theirs (NarrowToFeatures). Bounded in depth.
        if (depth == 4) return false;
        for (compound.simple_selectors) |*simple| switch (simple.*) {
            .PseudoClass => |pseudo| switch (pseudo.kind) {
                .Is, .Where => |list| {
                    const mark = keys.len;
                    var all = list.selectors.len != 0;
                    for (list.selectors) |*complex| {
                        if (!try self.addSubjectKeys(&complex.compound, keys, depth + 1)) {
                            all = false;
                            break;
                        }
                    }
                    if (all) return true;
                    keys.len = mark;
                },
                else => {},
            },
            else => {},
        };
        return false;
    }

    /// `kind`:`name` interned in `subject_keys`; null when too long to key.
    fn internSubjectKey(self: *Features, kind: Kind, name: []const u8) Allocator.Error!?[]const u8 {
        var buffer: [key_capacity]u8 = undefined;
        const key = keyOf(&buffer, kind, name) orelse return null;
        const entry = try self.subject_keys.getOrPut(self.allocator, key);
        if (!entry.found_existing) {
            entry.key_ptr.* = self.allocator.dupe(u8, key) catch |err| {
                self.subject_keys.removeByPtr(entry.key_ptr);
                return err;
            };
        }
        return entry.key_ptr.*;
    }

    fn lookup(self: *const Features, kind: Kind, name: []const u8) Relation {
        var buffer: [key_capacity]u8 = undefined;
        const key = keyOf(&buffer, kind, name) orelse return .{ .document = true };
        return self.names.get(key) orelse .{};
    }
};

const key_capacity = 256;

fn keyOf(buffer: *[key_capacity]u8, kind: Kind, name: []const u8) ?[]const u8 {
    if (name.len + 2 > buffer.len) return null;
    buffer[0] = @backingInt(kind);
    buffer[1] = ':';
    _ = std.ascii.lowerString(buffer[2..][0..name.len], name);
    return buffer[0 .. name.len + 2];
}

/// The attributes whose every effect on a style is through selectors that
/// name them, attr(), or the element's own declarations or presentational
/// hint - an allowlist, whose default (null) is document-wide:
/// - class and id (whose matching, Selectors 4 6.6 and 6.7, reads them) and
///   the style attribute;
/// - the author's data-* (HTML 3.2.6.6: "intended to store custom data ...
///   no more appropriate attributes or elements") and aria-* (no
///   pseudo-class or hint reads them);
/// - [ruling stylerecalc1-2], each reviewed against the pseudo-classes
///   (selector_matching.zig, html_pseudo_classes.zig, focus_matching.zig),
///   the hints (html-hints.css, resource_loading, font_hints, svg_hints) and
///   the UA rules (in `Features`): title, role, alt, src, srcset, sizes,
///   nonce, loading, decoding, crossorigin, referrerpolicy, integrity,
///   async, defer and http-equiv read by none of them - a style or link's
///   title, a stylesheet link's crossorigin or integrity and a media src
///   move the sheets or the media state by their owners' own paths; and
///   width and height of an HTML element, whose only other effect is its own
///   presentational hint (Blink's IsPresentationAttribute maps them onto the
///   element's own style).
/// Not: `content` (a meta element's color-scheme, which the next read pulls
/// and which moves the generation mid-update), width and height of an SVG
/// or MathML element (SVG presentation attributes, which a use element's
/// instance follows), and every attribute not listed.
const Modelled = enum { class, id, style, other };

/// The attribute-driven pseudo-classes, grouped by the attributes that
/// drive them (`readersOf`).
const PseudoGroup = enum(u5) { link, disabled, checked, default, indeterminate, required, read_write, placeholder, validity, range, open, popover, lang, dir, heading, media, defined, custom_state };

const PseudoGroups = packed struct(u32) {
    link: bool = false,
    disabled: bool = false,
    checked: bool = false,
    default: bool = false,
    indeterminate: bool = false,
    required: bool = false,
    read_write: bool = false,
    placeholder: bool = false,
    validity: bool = false,
    range: bool = false,
    open: bool = false,
    popover: bool = false,
    lang: bool = false,
    dir: bool = false,
    heading: bool = false,
    media: bool = false,
    defined: bool = false,
    custom_state: bool = false,
    _: u14 = 0,
};

/// What reads an attribute of an element ([ruling stylerecalc1-13], the
/// audited reader table; it replaces ruling stylerecalc1-2's allowlist,
/// whose default was the whole document). Every attribute is read by the
/// selectors naming it (keyed by its local name, as Blink's
/// StyleEngine::AttributeChangedForElement keys every attribute, namespaced
/// or not), and the element itself is always invalidated - which covers
/// every reader of the element's own style: presentational hints (Blink's
/// IsPresentationAttribute / CollectStyleForPresentationAttribute), SVG
/// presentation attributes (SVGElement::CollectStyleForPresentationAttribute),
/// the style attribute. The rows are the readers beyond the element: the
/// pseudo-classes an attribute drives (Blink's per-element
/// PseudoStateChanged calls in ParseAttribute), inherited state (its
/// subtree), and the few attributes that reach the whole document. The
/// attribute oracle in tests/html/stylerecalc1_forced_read_test.zig checks
/// the table against a full recompute; a reader it finds gets a row.
const Readers = struct {
    which: Modelled = .other,
    pseudo: PseudoGroups = .{},
    /// The element's subtree reads it (an inherited state).
    subtree: bool = false,
    /// A form-owner or radio-group state reads it: the whole document when
    /// the sheets read one (Features.reads_form_aggregate).
    form: bool = false,
    /// It may change a dir=auto ancestor's direction.
    auto_dir_ancestor: bool = false,
    /// The whole document reads it.
    document: bool = false,
};

const html_ns = "http://www.w3.org/1999/xhtml";
const svg_ns = "http://www.w3.org/2000/svg";
const xlink_ns = "http://www.w3.org/1999/xlink";
const xml_ns = "http://www.w3.org/XML/1998/namespace";

fn readersOf(element: *runtime.Instance, local_name: []const u8, namespace: ?[]const u8, old: ?[]const u8, new: ?[]const u8) Readers {
    const data = element_data.of(element) orelse return .{ .document = true };
    const element_ns = data.namespaceSlice() orelse "";
    const html = std.mem.eql(u8, element_ns, html_ns);
    const svg = std.mem.eql(u8, element_ns, svg_ns);
    const tag = data.localName();
    const is = struct {
        fn eq(a: []const u8, b: []const u8) bool {
            return std.mem.eql(u8, a, b);
        }
    }.eq;
    // A namespaced attribute: xml:lang reads as lang (Blink
    // Element::AttributeChanged: xml:lang -> PseudoStateChanged(kPseudoLang)
    // for this and descendants), xlink:href on an SVG a as href (its :link);
    // the rest - xmlns declarations, xml:space, xlink:title - by the
    // selectors naming them.
    if (namespace) |ns| {
        if (is(ns, xml_ns) and is(local_name, "lang")) return .{ .pseudo = .{ .lang = true }, .subtree = true };
        if (is(ns, xlink_ns) and is(local_name, "href") and svg) return .{ .pseudo = .{ .link = true } };
        return .{};
    }
    if (is(local_name, "class")) return .{ .which = .class };
    if (is(local_name, "id")) return .{ .which = .id };
    if (is(local_name, "style")) return .{ .which = .style };
    // :lang() of the element and every descendant without its own (Blink
    // Element::AttributeChanged, kLangAttr: PseudoStateChangedForThisAndDescendants).
    if (is(local_name, "lang")) return .{ .pseudo = .{ .lang = true }, .subtree = true };
    // :dir() of the element and its descendants, and a dir=auto ancestor's
    // direction, which skips descendants with a dir attribute (Blink
    // HTMLElement::DirAttributeChanged and
    // AdjustDirectionalityIfNeededAfterChildAttributeChanged).
    if (is(local_name, "dir")) return .{ .pseudo = .{ .dir = true }, .subtree = true, .auto_dir_ancestor = true };
    // The slot a light child is assigned to, or a slot's name: the
    // assignment (Blink Element::SlotAttributeChanged and HTMLSlotElement's
    // name -> slot assignment recalc), whose change reaches the nodes it
    // moves (slotAssignmentChanged); beyond it, only the selectors naming
    // the attribute.
    if (is(local_name, "slot")) return .{};
    if (svg) {
        // An SVG a's link (Blink SVGAElement::SvgAttributeChanged ->
        // PseudoStateChanged(kPseudoLink)).
        if (is(local_name, "href") and is(tag, "a")) return .{ .pseudo = .{ .link = true } };
        return .{};
    }
    if (!html) return .{};
    if (is(tag, "slot") and is(local_name, "name")) return .{};
    // The computed heading levels of the element's shadow-including
    // descendant headings, which add every HTML ancestor's headingoffset up
    // to the first with headingreset (HTML "get an element's computed
    // heading offset"; :heading()): WebKit HTMLElement::attributeChanged,
    // headingoffset / headingreset ->
    // updateEffectiveHeadingOffsetForElementAndDescendants; Gecko
    // nsGenericHTMLElement::AfterSetAttr -> UpdateHeadingElementsOffsetChange
    // ("all shadow-including descendant heading elements should be
    // updated").
    if (is(local_name, "headingoffset") or is(local_name, "headingreset")) return .{ .pseudo = .{ .heading = true }, .subtree = true };
    // A hyperlink's :link / :any-link / :visited (Blink HTMLAnchorElement::
    // ParseAttribute and HTMLAreaElement: PseudoStateChanged(kPseudoLink)).
    if (is(local_name, "href") and (is(tag, "a") or is(tag, "area") or is(tag, "link"))) return .{ .pseudo = .{ .link = true } };
    // The base URL every relative URL resolves against.
    if (is(local_name, "href") and is(tag, "base")) return .{ .document = true };
    // The body's link colors (Blink HTMLBodyElement::ParseAttribute: link,
    // vlink, alink set the document's TextLinkColors and restyle all).
    if (is(tag, "body") and (is(local_name, "link") or is(local_name, "vlink") or is(local_name, "alink"))) return .{ .document = true };
    // A color-scheme meta: the root's used color scheme (Blink
    // HTMLMetaElement::NameRemoved / ProcessContent -> ColorSchemeMetaChanged).
    if (is(tag, "meta") and (is(local_name, "name") or is(local_name, "content"))) {
        const named = data.findValue(null, "name") orelse "";
        const was = if (is(local_name, "name")) old orelse "" else named;
        const now = if (is(local_name, "name")) new orelse "" else named;
        if (std.ascii.eqlIgnoreCase(was, "color-scheme") or std.ascii.eqlIgnoreCase(now, "color-scheme")) return .{ .document = true };
        return .{};
    }
    // A table's borders, padding and spacing style its cells (Blink
    // HTMLTableElement::ParseAttribute -> SetNeedsTableStyleRecalc and
    // AdditionalCellStyle). Crane has no cellpadding hint yet (GitHub #238):
    // the row stands for when it has.
    if (is(tag, "table") and (is(local_name, "border") or is(local_name, "cellpadding") or is(local_name, "cellspacing") or is(local_name, "rules") or is(local_name, "frame"))) return .{ .subtree = true };
    // Editing hosts' :read-write (Blink HTMLElement::ParseAttribute,
    // contenteditable -> PseudoStateChangedForThisAndDescendants).
    if (is(local_name, "contenteditable")) return .{ .pseudo = .{ .read_write = true }, .subtree = true };
    // Exported parts reach the host's shadow trees' ::part() matches.
    if (is(local_name, "exportparts")) return .{ .subtree = true };
    // A dialog's or details' openness; a popover's (Blink
    // HTMLDetailsElement / HTMLDialogElement ParseAttribute ->
    // PseudoStateChanged(kPseudoOpen); HTMLElement popover).
    if (is(local_name, "open")) return .{ .pseudo = .{ .open = true }, .subtree = true };
    if (is(local_name, "popover")) return .{ .pseudo = .{ .popover = true } };
    // disabled: the element's and, for a fieldset, an optgroup or a select,
    // their descendants' :disabled / :enabled (Blink
    // HTMLFormControlElement::DisabledAttributeChanged,
    // HTMLFieldSetElement::DisabledAttributeChanged ->
    // InvalidateDisabledStateUnder, HTMLOptGroupElement).
    // A disabled control is barred from constraint validation, so it
    // matches neither :in-range nor :out-of-range (HTML's :in-range is for
    // candidates for constraint validation; Crane's range() reads
    // willValidate).
    if (is(local_name, "disabled")) return .{
        .pseudo = .{ .disabled = true, .read_write = true, .validity = true, .default = true, .range = true },
        .subtree = is(tag, "fieldset") or is(tag, "optgroup") or is(tag, "select") or is(tag, "option"),
        .form = true,
    };
    // The form-control states (Blink HTMLInputElement::ParseAttribute and
    // its InputType, HTMLOptionElement, HTMLTextAreaElement,
    // HTMLSelectElement: PseudoStateChanged for each), and the form owner's
    // and radio group's when the sheets read them.
    const form_control = is(tag, "input") or is(tag, "button") or is(tag, "select") or is(tag, "textarea") or is(tag, "option") or
        is(tag, "optgroup") or is(tag, "output") or is(tag, "fieldset") or is(tag, "form") or is(tag, "progress") or is(tag, "meter") or
        is(tag, "object") or @import("../custom_elements.zig").isFormAssociated(element);
    if (form_control) {
        if (is(local_name, "type")) return .{ .pseudo = all_form_states, .subtree = true, .form = true };
        if (is(local_name, "checked") or is(local_name, "selected")) return .{ .pseudo = .{ .checked = true, .default = true, .indeterminate = true, .validity = true }, .subtree = is(tag, "option"), .form = true };
        if (is(local_name, "value")) return .{ .pseudo = .{ .placeholder = true, .validity = true, .range = true, .indeterminate = true, .checked = true }, .subtree = is(tag, "option"), .form = true };
        if (is(local_name, "name")) return .{ .pseudo = .{ .checked = true, .indeterminate = true, .validity = true }, .form = true };
        if (is(local_name, "required")) return .{ .pseudo = .{ .required = true, .validity = true }, .form = true };
        // "A readonly input matches neither :in-range nor :out-of-range"
        // (Blink HTMLInputElement::ParseAttribute, kReadonlyAttr ->
        // InputType::InRangeChanged).
        if (is(local_name, "readonly")) return .{ .pseudo = .{ .read_write = true, .validity = true, .range = true }, .form = true };
        if (is(local_name, "placeholder")) return .{ .pseudo = .{ .placeholder = true } };
        if (is(local_name, "min") or is(local_name, "max") or is(local_name, "step") or is(local_name, "pattern") or
            is(local_name, "minlength") or is(local_name, "maxlength") or is(local_name, "low") or is(local_name, "high") or is(local_name, "optimum"))
            return .{ .pseudo = .{ .validity = true, .range = true }, .form = true };
        if (is(local_name, "multiple") or is(local_name, "size")) return .{ .pseudo = .{ .validity = true }, .subtree = is(tag, "select"), .form = true };
        if (is(local_name, "form") or is(local_name, "novalidate") or is(local_name, "formnovalidate")) return .{ .pseudo = .{ .validity = true, .default = true }, .form = true };
        if (is(local_name, "label") or is(local_name, "list")) return .{ .subtree = is(tag, "option") or is(tag, "optgroup") };
    }
    return .{};
}

const all_form_states: PseudoGroups = .{
    .disabled = true,
    .checked = true,
    .default = true,
    .indeterminate = true,
    .required = true,
    .read_write = true,
    .placeholder = true,
    .validity = true,
    .range = true,
    .link = true,
    .open = true,
};

/// The nearest ancestor whose direction is auto and reads `node`'s
/// subtree's text - the walk stops at an ancestor with any other dir.
fn autoDirectionAncestor(node: *NodeBase) ?*NodeBase {
    var at = node.parent_node;
    while (at) |ancestor| : (at = ancestor.parent_node) {
        if (ancestor.node_type != NodeBase.ELEMENT_NODE) return null;
        const element = ancestor.registeredInstance() orelse return null;
        const data = element_data.of(element) orelse return null;
        if (data.findValue(null, "dir")) |dir| return if (std.ascii.eqlIgnoreCase(dir, "auto")) ancestor else null;
        if (std.mem.eql(u8, data.localName(), "bdi")) return ancestor;
    }
    return null;
}

/// What a change of `local_name` from `old` to `new` reaches through the
/// sheets' names (`Change`).
fn changeOf(features: *const Features, which: Modelled, local_name: []const u8, old: ?[]const u8, new: ?[]const u8) Change {
    var change: Change = .{};
    change.add(features, .attribute, local_name);
    switch (which) {
        // Each class in one list and not the other (Blink's
        // ClassChangedForElement(old_classes, new_classes); WebKit's
        // computeClassChanges).
        .class => {
            const before = old orelse "";
            const after = new orelse "";
            var added: Tokens = .of(after);
            while (added.next()) |name| if (!hasToken(before, name)) change.add(features, .class, name);
            var removed: Tokens = .of(before);
            while (removed.next()) |name| if (!hasToken(after, name)) change.add(features, .class, name);
        },
        // The old id and the new (Blink's IdChangedForElement).
        .id => {
            const before = old orelse "";
            const after = new orelse "";
            if (!std.mem.eql(u8, before, after)) {
                if (before.len != 0) change.add(features, .id, before);
                if (after.len != 0) change.add(features, .id, after);
            }
        },
        .style, .other => {},
    }
    return change;
}

/// What one attribute change reaches through the names it changed: their
/// relations merged (`Features.names`), and the descendant sets of those in
/// an ancestor position (`Features.descendant_sets`) - each name keyed once
/// for both, its set looked up only when its relation says it has one
/// (`note` makes a set for exactly the names it gives `ancestor`).
const Change = struct {
    relation: Relation = .{},
    sets: SetList = .{},
    /// A set is the whole subtree (some subject names nothing), or the
    /// change reaches more sets than `SetList` holds.
    whole: bool = false,

    fn add(self: *Change, features: *const Features, kind: Kind, name: []const u8) void {
        var buffer: [key_capacity]u8 = undefined;
        const key = keyOf(&buffer, kind, name) orelse {
            // Too long to key: not modelled (`Features.lookup`).
            self.relation.document = true;
            return;
        };
        const relation = features.names.get(key) orelse return;
        self.relation = self.relation.merge(relation);
        if (!relation.ancestor or self.whole) return;
        const set = features.descendant_sets.getPtr(key) orelse return;
        if (set.whole or !self.sets.add(set)) self.whole = true;
    }
};

/// The tokens of `list` split on ASCII whitespace (Infra's "split on ASCII
/// whitespace", which a class attribute's set is parsed by): what
/// std.mem.tokenizeAny over the five whitespace bytes yields, each byte
/// tested by one switch rather than a search of the delimiters - the walks
/// split every class attribute they pass.
const Tokens = struct {
    list: []const u8,
    at: usize = 0,

    fn of(list: []const u8) Tokens {
        return .{ .list = list };
    }

    fn next(self: *Tokens) ?[]const u8 {
        var i = self.at;
        while (i < self.list.len and isAsciiWhitespace(self.list[i])) i += 1;
        const start = i;
        while (i < self.list.len and !isAsciiWhitespace(self.list[i])) i += 1;
        self.at = i;
        return if (i == start) null else self.list[start..i];
    }
};

fn isAsciiWhitespace(byte: u8) bool {
    return switch (byte) {
        ' ', '\t', '\n', 0x0c, '\r' => true,
        else => false,
    };
}

fn hasToken(list: []const u8, token: []const u8) bool {
    var it: Tokens = .of(list);
    while (it.next()) |candidate| if (std.mem.eql(u8, candidate, token)) return true;
    return false;
}

/// Invalidate `node`'s cached style: its next read resolves it again (and,
/// through its serial, its descendants and pseudo-elements), and the next
/// step-16 update walks its subtree. Marks its shadow-including ancestors
/// for that walk up to the first already marked (WebKit
/// markAncestorsForInvalidatedStyle). False when an ancestor has no style
/// state to mark: the caller leaves the document's styles stale instead.
fn invalidate(node: *NodeBase, subject_only: bool) bool {
    const element = node.registeredInstance() orelse return false;
    // A laid-out document's layout reads the element's style again at its
    // next read; what reaches no box (a colour) changes nothing there
    // (GitHub #547). One bit test on a document never laid out.
    layout_source.changedNode(node, .style);
    const state = element_style.existingOf(element) orelse return true;
    // Nothing cached: the next read resolves it anyway, and no update since
    // the last one that resolved everything has (see engine.recalculateStyles).
    const cached = if (state.cached) |*c| c else return true;
    // Its serial may be kept only while every change that invalidated it
    // reached it as a subject alone (Cached.keep_serial).
    cached.keep_serial = if (cached.invalidated) cached.keep_serial and subject_only else subject_only;
    cached.invalidated = true;
    // Its pseudo-elements' styles too: a rule like `.a::before`, or an
    // attr() in one, depends on its classes and attributes even when its own
    // style does not, and they would otherwise stay valid under a kept serial.
    for (state.pseudo.items) |*p| p.cached.invalidated = true;
    state.walk.subtree = true;
    var at = node;
    while (shadowIncludingParentElement(at)) |parent| {
        const parent_element = parent.registeredInstance() orelse return false;
        const parent_state = element_style.existingOf(parent_element) orelse return false;
        if (parent_state.walk.descendants) break;
        parent_state.walk.descendants = true;
        at = parent;
    }
    return true;
}

/// The parent element in the shadow-including tree: a shadow root's host
/// for the elements at the top of its tree; null at the document.
fn shadowIncludingParentElement(node: *NodeBase) ?*NodeBase {
    const parent = node.parent_node orelse return null;
    switch (parent.node_type) {
        NodeBase.ELEMENT_NODE => return parent,
        NodeBase.DOCUMENT_FRAGMENT_NODE => {
            const root = parent.registeredInstance() orelse return null;
            if (root.vtable != &interfaces.ShadowRoot.vtable) return null;
            const host = interfaces.ShadowRoot.get_host(root) catch return null;
            return instance_bridge.getNodeBase(host);
        },
        else => return null,
    }
}

fn elementSibling(node: *NodeBase, comptime forward: bool) ?*NodeBase {
    var at = if (forward) node.next_sibling else node.previousSibling();
    while (at) |sibling| : (at = if (forward) sibling.next_sibling else sibling.previousSibling()) {
        if (sibling.node_type == NodeBase.ELEMENT_NODE) return sibling;
    }
    return null;
}

/// DOM "handle attribute changes" for `element`, after its node document's
/// tree version moved for the change (refcount.attributeChanged): the
/// change's cached styles invalidated, and the change handled - unless it
/// reaches what this does not model, when the tree version's move stands
/// and every style of the document is stale, as before.
pub fn attributeChanged(element: *runtime.Instance, local_name: []const u8, old: ?[]const u8, new: ?[]const u8, namespace: ?[]const u8) void {
    const node = instance_bridge.getNodeBase(element) orelse return;
    // A document whose style was never read has none cached: the move
    // costs nothing, and nothing here is looked up (NodeBase.DocumentBits.
    // styles_read; tests/perf's dom.setter-loop, dom.class-list).
    if (node.getNodeDocument()) |document_base| {
        if (!document_base.documentBits().styles_read) return;
    } else return;
    // An element out of the document has no style a read uses (Blink's
    // ShouldSkipInvalidationFor: !InActiveDocument), and the insertion that
    // brings it back invalidates it (markInserted): handled with nothing to
    // invalidate - script builds a new element's attributes before it
    // inserts it, and the read after the insertion would otherwise resolve
    // the document. First, and before any lookup but the cheap ones
    // (`readEngine`): tests/perf's dom.setter-loop and dom.class-list build
    // detached trees attribute by attribute.
    if (!node.is_connected) return detachedChangeHandled(node);
    const reads = readersOf(element, local_name, namespace, old, new);
    if (reads.document) return;
    const which = reads.which;
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return;
    const engine = hooks.engineOf(document) orelse return;
    // A document whose style was never read has none cached: the move
    // costs nothing.
    if (!engine.hasActiveSheets()) return;
    if (refcount.treeVersion(document) == null) return;
    // A change made while a style of the document resolves (an animated
    // attribute) is not modelled: Blink skips invalidation in style recalc
    // (StyleEngine::ShouldSkipInvalidationFor).
    if (engine.resolving) return;
    // An attribute set to the value it had reaches no style: no selector,
    // attr() or declaration reads anything that changed (Blink's
    // Element::AttributeChanged returns for an unchanged class value, and
    // Element::WillModifyAttribute calls StyleEngine::
    // AttributeChangedForElement only when the values differ). Only the
    // style invalidation is skipped: DOM "change an attribute" still queued
    // its mutation record and custom element callback, and the attribute's
    // own change steps ran. A removal and an addition are each a change.
    // The style attribute is the exception: its text is parsed again
    // whatever it was (CSSOM's attribute change steps set the declarations
    // to the result of parsing it; Blink's Element::StyleAttributeChanged
    // and WebKit's StyledElement::styleAttributeChanged reparse and
    // invalidate unconditionally), and a relative URL in it resolves
    // against the base URL in force - so may a CSSOM change that serializes
    // to the text it had (css/cssom/css-style-attr-decl-block.html).
    if (which != .style and sameValue(old, new)) {
        handled(engine);
        return;
    }
    // An invalidated element's descendants and pseudo-elements follow it
    // through the serial chain: each cached style records its parent's
    // serial (Cached.parent_serial), and a parent resolved again takes a new
    // one. The serials are counted on the realm's animation registry
    // (effect_stack.nextStyleSerial: one counter per event loop, kept there
    // so the StyleEngine embedded in Document's state does not grow; made
    // first for an animated parent resolved alone, H-R3-ENGINE-KEY). Every
    // window realm of a Browser's tab has a registry - the tab's frame
    // clock's (browser/rendering.zig `framesOf`, made on first use) - so a
    // document with no browsing context in such a realm (DOMParser's,
    // createHTMLDocument's, a template's contents) is handled too. A realm
    // no event loop runs has none: tests/v8's standalone harness (and a
    // worker's realm, which has no styled document). There every serial is
    // 0, the chain never moves, and a parent resolved again would leave its
    // children cached - so every change stays document-wide, as before.
    if (@import("../animations/registry.zig").of(document.ctx) == null) return;
    // An element of a use element's shadow tree matches another tree's
    // sheets (svg_use_shadow.ruleSourceOf): its instance tree, whole
    // (invalidateUseTree).
    if (inUseShadowTree(node)) {
        if (invalidateUseTree(node)) handled(engine);
        return;
    }
    const features = featuresOf(engine) orelse return;
    if (features.opaque_selector) return;
    // The serial this change's walk memos stand under (WalkMemo).
    features.noteSerial(node);
    var change = changeOf(features, which, local_name, old, new);
    // What reads the attribute beyond the selectors naming it: the states
    // of the pseudo-classes it drives, where the sheets read them, and the
    // element's subtree for an inherited one (`readersOf`).
    if (reads.form and features.reads_form_aggregate) return;
    const pseudo = features.pseudoRelation(reads.pseudo);
    change.relation = change.relation.merge(pseudo);
    if (pseudo.ancestor or reads.subtree) {
        change.relation.ancestor = true;
        change.whole = true;
    }
    if (reads.auto_dir_ancestor) if (autoDirectionAncestor(node)) |ancestor| if (!invalidate(ancestor, false)) return;
    const relation = change.relation;
    if (relation.document) return;
    // A :has() argument names it: the anchors above it and before it
    // (Blink's StyleEngine::ClassChangedForElement and its id and attribute
    // siblings -> InvalidateAncestorsOrSiblingsAffectedByHas with
    // ForAttributeOrPseudoStateChange; WebKit's ClassChangeInvalidation
    // through the :has() rule sets).
    if (relation.in_has) {
        if (features.has_opaque) return;
        // A state the element's descendants take from it (`reads.subtree`:
        // lang, dir, headingoffset, a fieldset's disabled): the element is
        // an anchor above them as well, whose :has() rules reach its
        // siblings (Blink's PseudoStateChangedForThisAndDescendants and
        // Gecko's UpdateHeadingElementsOffsetChange change each
        // descendant's state, and each change invalidates that
        // descendant's :has() anchors - the element among them; WPT's
        // css/selectors/invalidation/heading-pseudo-class-in-has-with-
        // headingoffset.html, `#ancestor:has(:heading(1)) ~ #x`).
        if (reads.subtree) if (element_style.existingOf(element)) |state| if (!invalidateHasAnchor(features, node, state.structure)) return;
        const parent = node.parent_node orelse return;
        if (!walkHasAnchors(features, parent, elementSibling(node, false))) return;
    }
    // A name in an ancestor position reaches, under the element, the
    // descendants its rules' subjects can match (`descendant_sets`): the
    // element then keeps its subtree's caches when its own style comes out
    // equal, and those descendants are invalidated one by one (Blink's
    // StyleInvalidator::Invalidate over the descendant invalidation sets;
    // WebKit's Invalidator::invalidateStyleForDescendants). A set some
    // subject names nothing in is the whole subtree, as before. A shadow
    // host's shadow tree may read its attributes beyond selectors (a ::part
    // rule's attr() reads the host: engine.attributeOrigin), so its
    // descendants never keep their caches across its change.
    const by_sets = relation.ancestor and !node.is_shadow_host and !change.whole;
    var own = relation;
    if (by_sets) own.ancestor = false;
    if (!invalidate(node, keepsSubtree(own) and !node.is_shadow_host)) return;
    if (by_sets and !invalidateDescendantsOnce(features, node, &change.sets)) return;
    if (!invalidateSiblings(node, relation)) return;
    handled(engine);
}

/// A dynamic pseudo-class state of `element` changed with no DOM mutation
/// (engine.dynamicStateChanged: a form control's value, checkedness,
/// indeterminacy, validity or picker, a custom element's definition or
/// custom states, a media element's playback or muted state): the styles
/// that read the states the element's kind has (`stateGroupsOf`)
/// invalidated - the element, and what the sheets reach from it (its
/// siblings, its subtree, the :has() anchors above it) - and, when the
/// sheets read a form owner's state, the forms, fieldsets and select above
/// it (Blink ListedElement::FormOwnerSetNeedsValidityCheck and
/// FieldSetAncestorsSetNeedsValidityCheck; HTMLOptionElement's select).
/// [ruling stylerecalc1-23]: Blink's Element::PseudoStateChanged per state,
/// keyed here by the element's kind rather than per call. Returns whether it
/// was handled; when not (a radio button under sheets that read a group's
/// state, a form owner named by a `form` attribute, what the invalidation
/// does not model), the caller makes every style of the document stale.
pub fn stateChanged(element: *runtime.Instance) bool {
    const node = instance_bridge.getNodeBase(element) orelse return false;
    if (!node.is_connected) return true;
    const document_base = node.getNodeDocument() orelse return false;
    if (!document_base.documentBits().styles_read) return true;
    const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return false;
    const engine = hooks.engineOf(document) orelse return false;
    if (!engine.hasActiveSheets()) return true;
    if (refcount.treeVersion(document) == null) return false;
    if (engine.resolving) return false;
    if (@import("../animations/registry.zig").of(document.ctx) == null) return false;
    if (inUseShadowTree(node)) return invalidateUseTree(node);
    const features = featuresOf(engine) orelse return false;
    if (features.opaque_selector) return false;
    const kind = stateGroupsOf(element);
    // A form owner's or radio group's state reads it (:valid, :invalid,
    // :default and :indeterminate on a form, fieldset or radio).
    var holders: [8]*NodeBase = undefined;
    var held: usize = 0;
    if (kind.form and features.reads_form_aggregate) {
        const data = element_data.of(element) orelse return false;
        // Another radio of its group: not walked.
        if (std.mem.eql(u8, data.localName(), "input")) if (data.findValue(null, "type")) |t| if (std.ascii.eqlIgnoreCase(t, "radio")) return false;
        // A form owner elsewhere in the tree.
        if (data.findValue(null, "form") != null) return false;
        var at = node.parent_node;
        while (at) |a| : (at = a.parent_node) {
            if (a.node_type != NodeBase.ELEMENT_NODE) break;
            const ancestor = a.registeredInstance() orelse return false;
            const ancestor_data = element_data.of(ancestor) orelse continue;
            const name = ancestor_data.localName();
            if (!std.mem.eql(u8, name, "form") and !std.mem.eql(u8, name, "fieldset") and !std.mem.eql(u8, name, "select") and !std.mem.eql(u8, name, "datalist")) continue;
            if (held == holders.len) return false;
            holders[held] = a;
            held += 1;
        }
    }
    features.noteSerial(node);
    if (!stateReaches(features, node, kind.groups)) return false;
    const aggregate: PseudoGroups = .{ .validity = true, .checked = true, .default = true, .indeterminate = true };
    for (holders[0..held]) |holder| if (!stateReaches(features, holder, aggregate)) return false;
    return true;
}

/// The states an element's kind has (`stateChanged`): a form control's,
/// a media element's, a custom element's (its definition and custom
/// states); `form` when a form owner's or radio group's state may follow.
fn stateGroupsOf(element: *runtime.Instance) struct { groups: PseudoGroups, form: bool } {
    var groups: PseudoGroups = .{ .defined = true, .custom_state = true };
    var form = false;
    const data = element_data.of(element) orelse return .{ .groups = all_states, .form = true };
    const tag = data.localName();
    const is = struct {
        fn eq(a: []const u8, b: []const u8) bool {
            return std.mem.eql(u8, a, b);
        }
    }.eq;
    if (is(tag, "input") or is(tag, "button") or is(tag, "select") or is(tag, "textarea") or is(tag, "option") or
        is(tag, "optgroup") or is(tag, "output") or is(tag, "fieldset") or is(tag, "form") or is(tag, "progress") or
        is(tag, "meter") or is(tag, "object") or @import("../custom_elements.zig").isFormAssociated(element))
    {
        groups = @bitCast(@as(u32, @bitCast(groups)) | @as(u32, @bitCast(all_form_states)));
        form = true;
    }
    if (is(tag, "video") or is(tag, "audio")) groups.media = true;
    return .{ .groups = groups, .form = form };
}

const all_states: PseudoGroups = blk: {
    var groups = all_form_states;
    groups.media = true;
    groups.defined = true;
    groups.custom_state = true;
    break :blk groups;
};

/// The styles `node`'s state change in `groups` reaches, invalidated: the
/// element, and what the sheets' relations for those states reach from it.
fn stateReaches(features: *Features, node: *NodeBase, groups: PseudoGroups) bool {
    const relation = features.pseudoRelation(groups);
    if (relation.document) return false;
    if (relation.in_has) {
        if (features.has_opaque) return false;
        const parent = node.parent_node orelse return false;
        if (!walkHasAnchors(features, parent, elementSibling(node, false))) return false;
    }
    if (!invalidate(node, keepsSubtree(relation) and !node.is_shadow_host)) return false;
    return invalidateSiblings(node, relation);
}

/// The engine's Features for the active sheets (`invalidationFeatures`),
/// writable: the engine keeps it as `StyleEngine.Rare.invalidation.features`
/// and hands it out read-only, and its walk count and walk memos change with
/// every walk.
fn featuresOf(engine: *engine_mod.StyleEngine) ?*Features {
    _ = (engine.invalidationFeatures() catch return null) orelse return null;
    const rare = engine.rare orelse return null;
    return rare.invalidation.features;
}

fn sameValue(old: ?[]const u8, new: ?[]const u8) bool {
    const a = old orelse return new == null;
    const b = new orelse return false;
    return std.mem.eql(u8, a, b);
}

/// The descendant sets one change reaches; more than fit is the whole
/// subtree.
const SetList = struct {
    items: [16]*Subjects = undefined,
    len: usize = 0,

    fn add(self: *SetList, set: *Subjects) bool {
        if (self.len == self.items.len) return false;
        for (self.items[0..self.len]) |known| if (known == set) return true;
        self.items[self.len] = set;
        self.len += 1;
        return true;
    }
};

/// A change handled (StyleEngine.domChangeHandled).
fn handled(engine: *engine_mod.StyleEngine) void {
    engine.domChangeHandled();
}

/// Whether an element a change reaches by `relation` may keep its serial
/// when its own style comes out equal: nothing under it matches on the
/// change - its siblings, when the relation names them, are invalidated
/// apart (`invalidateSiblings`).
fn keepsSubtree(relation: Relation) bool {
    return !relation.ancestor and !relation.document;
}

/// `invalidateDescendants` for the sets in `sets` whose memo does not
/// already name `root` (`WalkMemo`: no style resolved and no walked root
/// removed since that walk; the caller noted the change's serial first,
/// `Features.noteSerial`). While no style was resolved, nothing consumed
/// what that walk marked; what entered the subtree since was marked by its
/// insertion (markInserted), and a descendant whose own names changed was
/// invalidated by that change.
fn invalidateDescendantsOnce(features: *Features, root: *NodeBase, sets: *SetList) bool {
    const memo = features.memo();
    const address = @intFromPtr(root);
    var todo: SetList = .{};
    for (sets.items[0..sets.len]) |set| {
        if (set.hasWalked(memo, address)) continue;
        _ = todo.add(set);
    }
    if (todo.len == 0) return true;
    if (!invalidateDescendants(features, root, todo.items[0..todo.len])) return false;
    for (todo.items[0..todo.len]) |set| set.noteWalked(memo, address);
    features.noteMemoRoot(address);
    return true;
}

/// The last serial a style of `node`'s event loop took (effect_stack.
/// nextStyleSerial; the registry `readEngine` and attributeChanged require),
/// or 0 where no loop runs.
fn styleSerialOf(node: *NodeBase) u64 {
    const document_base = node.getNodeDocument() orelse return 0;
    const document = document_base.registeredInstance() orelse return 0;
    const registry = @import("../animations/registry.zig").of(document.ctx) orelse return 0;
    return registry.style_serial;
}

/// Invalidate the shadow-including descendants of `root` that carry a
/// feature of one of `sets` (Blink's InvalidationSet::InvalidatesElement:
/// one of its classes, ids, attributes or tag names), each as a subject. A
/// :host() argument's rules style the host's shadow tree; a descendant
/// combinator's the light tree: both are walked.
fn invalidateDescendants(features: *Features, root: *NodeBase, sets: []const *const Subjects) bool {
    features.descendant_walks +%= 1;
    const probe: Probe = .of(sets);
    var at: ?*NodeBase = nextInSubtree(root, root, true);
    while (at) |node| : (at = nextInSubtree(node, root, true)) {
        if (node.node_type != NodeBase.ELEMENT_NODE) continue;
        if (!probe.carriedBy(node)) continue;
        if (!invalidate(node, !node.is_shadow_host)) return false;
    }
    return true;
}

/// The node after `node` in `root`'s shadow-including subtree, in tree
/// order (a host's shadow tree before its light children), or null.
fn nextInSubtree(node: *NodeBase, root: *NodeBase, descend: bool) ?*NodeBase {
    if (descend) {
        if (node.is_shadow_host) if (@import("../tree_helpers.zig").shadowRootForHost(node)) |shadow| if (shadow.firstChild()) |first| return first;
        if (node.firstChild()) |child| return child;
    }
    var up: ?*NodeBase = node;
    while (up) |u| {
        if (u == root) return null;
        if (u.next_sibling) |next| return next;
        // The end of a shadow tree: on to its host's light children.
        const parent = u.parent_node orelse return null;
        if (shadowHostOf(parent)) |host| {
            if (host == root) {
                if (host.firstChild()) |child| return child;
                return null;
            }
            if (host.firstChild()) |child| return child;
            up = host;
            continue;
        }
        up = parent;
    }
    return null;
}

/// What a walk looks for in each element: a key of one of `sets` (Blink's
/// InvalidationSet::InvalidatesElement, core/css/invalidation/
/// invalidation_set.cc, which reads an element's id, classes, tag name or
/// attributes only when the set holds that kind; and its Backing keeps one
/// name as a string, a hash set only past one - invalidation_set.h).
const Probe = struct {
    sets: []const *const Subjects,
    kinds: Kinds = .{},
    /// The sets' one key, when together they hold one (interned:
    /// `Features.subject_keys`): compared, not hashed.
    single: ?[]const u8 = null,

    fn of(sets: []const *const Subjects) Probe {
        var probe: Probe = .{ .sets = sets };
        var single: ?[]const u8 = null;
        var many = false;
        for (sets) |set| {
            probe.kinds = probe.kinds.merge(set.kinds);
            if (many or set.keys.count() == 0) continue;
            if (set.keys.count() > 1) {
                many = true;
                continue;
            }
            var keys = set.keys.keyIterator();
            const key = (keys.next() orelse continue).*;
            if (single) |known| {
                if (known.ptr != key.ptr) many = true;
            } else single = key;
        }
        if (!many) probe.single = single;
        return probe;
    }

    /// Whether `node` carries a key of the sets - or may: an element with no
    /// data to read reads as carrying one.
    fn carriedBy(self: *const Probe, node: *NodeBase) bool {
        const element = node.registeredInstance() orelse return true;
        const data = element_data.of(element) orelse return true;
        if (self.kinds.tag and self.has(.tag, data.localName())) return true;
        if (self.kinds.class) {
            var classes: Tokens = .of(data.classValue());
            while (classes.next()) |class| if (self.has(.class, class)) return true;
        }
        if (self.kinds.id) {
            const id = data.idValue();
            if (id.len != 0 and self.has(.id, id)) return true;
        }
        if (self.kinds.attribute) {
            var index: usize = 0;
            while (data.attributeAt(index)) |attribute| : (index += 1) {
                if (attribute.namespace_uri != null) continue;
                if (self.has(.attribute, attribute.local_name)) return true;
            }
        }
        return false;
    }

    /// Whether `kind`:`name` is a key of the sets: ASCII case-insensitively,
    /// as the keys are lowercased (`keyOf`). The one key is compared with no
    /// key built - its kind, its length, then its bytes; a name too long to
    /// key is no key of hashed sets either, but reads as one there.
    fn has(self: *const Probe, kind: Kind, name: []const u8) bool {
        if (self.single) |single| return single[0] == @backingInt(kind) and single.len - 2 == name.len and std.ascii.eqlIgnoreCase(single[2..], name);
        var buffer: [key_capacity]u8 = undefined;
        const key = keyOf(&buffer, kind, name) orelse return true;
        for (self.sets) |set| if (set.keys.contains(key)) return true;
        return false;
    }
};

/// The siblings `relation` names of `element`: as subjects alone, keeping
/// their subtrees' caches, unless their descendants match on it too
/// (`sibling_subtree`).
fn invalidateSiblings(element: *NodeBase, relation: Relation) bool {
    const keep = !relation.sibling_subtree;
    if (relation.any_siblings) {
        var at = elementSibling(element, false);
        while (at) |sibling| : (at = elementSibling(sibling, false)) if (!invalidate(sibling, keep and !sibling.is_shadow_host)) return false;
    }
    if (relation.any_siblings or relation.following_siblings) {
        var at = elementSibling(element, true);
        while (at) |sibling| : (at = elementSibling(sibling, true)) if (!invalidate(sibling, keep and !sibling.is_shadow_host)) return false;
    } else if (relation.next_sibling) {
        if (elementSibling(element, true)) |sibling| if (!invalidate(sibling, keep and !sibling.is_shadow_host)) return false;
    }
    return true;
}

/// A change in an SVG `<use>` element's instance tree (svg_use_shadow): the
/// instances match the referenced element's tree's sheets, not the tree
/// they are in, so no selector relation of this document's features reads
/// them; the use element and its whole instance tree are resolved again, as
/// Blink's SVGUseElement::InvalidateShadowTree rebuilds and restyles the
/// instances of its use element alone (core/svg/svg_use_element.cc; read for
/// the design), not the document. False when the use element cannot be
/// marked.
fn invalidateUseTree(node: *NodeBase) bool {
    var root = node;
    while (root.parent_node) |parent| root = parent;
    const host = shadowHostOf(root) orelse return false;
    if (!host.is_connected) return true;
    return invalidate(host, false);
}

fn inUseShadowTree(node: *NodeBase) bool {
    var root = node;
    while (root.parent_node) |parent| root = parent;
    return @import("../svg_use_shadow.zig").ruleSourceOf(root) != null;
}

// ============================================================================
// Child-list and text changes (queue 211)
// ============================================================================

/// The document of `parent` whose styles a change under it can make stale,
/// with its engine and features - null when the change is left to the
/// document-wide answer (the tree version's move stands). Cheap returns
/// first, before any lookup: a document whose style was never read, or a
/// realm with no animation registry (main's condition for every mutation's
/// hook; tests/perf's dom.* rows mutate documents never read).
fn styledDocument(node: *NodeBase) ?struct { engine: *engine_mod.StyleEngine, features: *Features } {
    const engine = readEngine(node) orelse return null;
    const features = featuresOf(engine) orelse return null;
    if (features.opaque_selector) return null;
    return .{ .engine = engine, .features = features };
}

/// The style engine of `node`'s node document when a style of it was read
/// and could be handled (attributeChanged's conditions), else null: the
/// cheap checks alone, no features.
fn readEngine(node: *NodeBase) ?*engine_mod.StyleEngine {
    const document_base = node.getNodeDocument() orelse return null;
    // A document whose style was never read: no call at all.
    if (!document_base.documentBits().styles_read) return null;
    const document = document_base.registeredInstance() orelse return null;
    const engine = hooks.engineOf(document) orelse return null;
    if (!engine.hasActiveSheets()) return null;
    // As attributeChanged: no registry, no serial chain (every serial 0).
    if (@import("../animations/registry.zig").of(document.ctx) == null) return null;
    if (engine.resolving) return null;
    return engine;
}

/// A change in a tree out of the document - an attribute of a detached
/// element, a child of a fragment or a removed subtree: nothing there has a
/// style a read uses (an element out of the document resolves none:
/// engine.flatParent), and the insertion that brings it back marks it
/// (markInserted). Handled with nothing to invalidate.
fn detachedChangeHandled(node: *NodeBase) void {
    const engine = readEngine(node) orelse return;
    handled(engine);
}

/// DOM "adopt" set `node`'s node document, and refcount.nodeDocumentChanged
/// moved the tree version of `document` - the old document or the new one -
/// for it (GitHub #427, [ruling walk2-4]). The node is out of every tree:
/// adopt removes it from its parent first (that removal is the child-list
/// change, invalidated as any), and its descendants go with it. So no cached
/// style of either document reads it, and the insertion that brings it into
/// a tree marks it (`markInserted`): handled with nothing to invalidate, as
/// a change in a detached tree (`detachedChangeHandled`). Blink restyles
/// nothing when it adopts either: TreeScopeAdopter::MoveTreeToNewScope
/// moves the donating document's DOM tree version for its collection caches
/// only (core/dom/tree_scope_adopter.cc; LGPL, read for the idea). A node
/// still connected - never so for adopt - leaves the move standing. On
/// nytimes.com, forced full updates of 320-355 ms had nothing in their
/// window but an adoption (lane walk2's census, wpt-results/lanes/walk2/
/// census2-4134da95e).
pub fn adoptionHandled(node: *NodeBase, document: *runtime.Instance) void {
    if (node.is_connected) return;
    const document_base = instance_bridge.getNodeBase(document) orelse return;
    if (document_base.node_type != NodeBase.DOCUMENT_NODE) return;
    // readEngine's conditions, for this document rather than the node's.
    if (!document_base.documentBits().styles_read) return;
    const engine = hooks.engineOf(document) orelse return;
    if (!engine.hasActiveSheets()) return;
    if (@import("../animations/registry.zig").of(document.ctx) == null) return;
    if (engine.resolving) return;
    handled(engine);
}

/// A document sheet's rules were added or removed (StyleEngine.ensureActive,
/// `sheets` the added and the removed ones, no global rule among them):
/// the elements of the document tree that carry one of those rules'
/// subject features, each as a subject - its pseudo-elements with it, its
/// children following through its serial - as Blink's StyleEngine::
/// InvalidateForRuleSetChanges schedules the changed rule sets' invalidation
/// sets on the document (core/css/style_engine.cc; read for the design).
/// The document tree only: its sheets' selectors match nothing in a shadow
/// tree but through ::part(), which reaches elements that carry none of the
/// subject's names. False when the rules reach what a subject cannot name -
/// a subject that names nothing (`*`, a pseudo-class alone), ::part(), an
/// unresolved `&`, an @scope - or a mark cannot be made: every cached style
/// is keyed again.
pub fn invalidateRuleSubjects(allocator: Allocator, document: *NodeBase, sheets: []const *const sheet_mod.Contents) bool {
    var features: Features = .{ .allocator = allocator, .collect_rule_subjects = true };
    defer features.deinit();
    for (sheets) |contents| {
        if (contents.scopes.items.len != 0) return false;
        features.addContents(contents) catch return false;
    }
    if (features.opaque_selector or features.uses_part or features.rule_subjects.whole) return false;
    if (features.rule_subjects.keys.count() == 0) return true;
    const sets = [_]*const Subjects{&features.rule_subjects};
    const probe: Probe = .of(&sets);
    var at: ?*NodeBase = document.firstChild();
    while (at) |node| : (at = nextInLightTree(node, document)) {
        if (node.node_type != NodeBase.ELEMENT_NODE) continue;
        if (!probe.carriedBy(node)) continue;
        if (!invalidate(node, !node.is_shadow_host)) return false;
    }
    return true;
}

/// The node after `node` in `root`'s light subtree, in tree order.
fn nextInLightTree(node: *NodeBase, root: *NodeBase) ?*NodeBase {
    if (node.firstChild()) |child| return child;
    var up: *NodeBase = node;
    while (up != root) {
        if (up.next_sibling) |next| return next;
        up = up.parent_node orelse return null;
    }
    return null;
}

/// The sheets of the shadow tree whose root is `root` changed
/// (StyleEngine.ensureActive, no global rule among them): every element of
/// that tree and of the shadow trees under it - a sheet's rules match
/// there, and through ::part() in the trees under it - its host (:host
/// rules), and the host's children (::slotted() rules), as Blink's
/// StyleEngine::UpdateActiveStyleSheetsInShadow applies the changed rule
/// sets to that tree scope alone (core/css/style_engine.cc; read for the
/// design). False when a mark cannot be made: every cached style is keyed
/// again.
pub fn invalidateShadowScope(root: *NodeBase) bool {
    const host = shadowHostOf(root) orelse return false;
    if (!host.is_connected) return true;
    if (!invalidate(host, false)) return false;
    var child = host.firstChild();
    while (child) |c| : (child = c.next_sibling) {
        if (c.node_type == NodeBase.ELEMENT_NODE and !invalidate(c, !c.is_shadow_host)) return false;
    }
    return invalidateTree(root);
}

/// Every element under `root`, and under each shadow root a host among them
/// has, invalidated with its subtree.
fn invalidateTree(root: *NodeBase) bool {
    var child = root.firstChild();
    while (child) |c| : (child = c.next_sibling) {
        if (c.node_type != NodeBase.ELEMENT_NODE) continue;
        if (!invalidate(c, false)) return false;
        if (c.is_shadow_host) if (@import("../tree_helpers.zig").shadowRootForHost(c)) |shadow| if (!invalidateTree(shadow)) return false;
        if (!invalidateTree(c)) return false;
    }
    return true;
}

/// HTML elements a child-list change must leave to the whole document when
/// they are inserted or removed (or are in the subtree that is): each
/// reaches a style through a path that is not a selector's tree read, and
/// that path notifies the style of nothing today.
const DocumentWide = enum {
    /// A form control or form-associated custom element, a form, a
    /// fieldset or its legend, an option, an optgroup or a datalist: form
    /// and fieldset :valid/:invalid, :default (the first submit button),
    /// a radio group's :indeterminate and checkedness, a fieldset's
    /// :disabled through its first legend, a select's options' :disabled
    /// and its first-child button (html/pseudo_classes.zig,
    /// html/form_associated.zig, engine.isSelectButton).
    form,
    /// A meta element (the content-language pragma :lang() reads,
    /// Document.zig's pragma, which makes no style call) or a base element
    /// (the document base URL relative url() values resolve against).
    document_metadata,
    /// The document element, head or body: the root's metrics, the
    /// quirks-mode body rules.
    root,
};

/// DOM "assign slottables" changed `slot`'s assigned nodes from `old` to
/// `new` (engine.slotAssignmentChanged, before the assignment's step 3):
/// each node in one list and not the other moves in the flat tree - its
/// inherited values are another slot's, or none, and the ::slotted() rules
/// it matches are another tree's - so it is invalidated as a subject, its
/// children following through its serial when its style changes; and the
/// slot. Blink's SlotAssignment::RecalcAssignment calls
/// Node::FlatTreeParentChanged on each slottable whose assigned slot
/// changed, which sets its style recalc (core/dom/slot_assignment.cc,
/// core/dom/node.cc; read for the design), and leaves the rest of the
/// document alone. A slot inserted into or removed from a shadow tree
/// reaches styles only through the assignment it changes, which comes here
/// (DOM "assign slottables for a tree"), so it is no DocumentWide element;
/// and a shadow host's light child inserted or removed is a child-list
/// change like any other (childListInvalidation), its slot's part coming
/// here (DOM insert's "assign a slot", remove's "assign slottables").
/// False when the change cannot be handled here: every cached style is
/// keyed again (StyleEngine.moveSlotVersion).
pub fn slotAssignmentChanged(slot: *NodeBase, old: []const slot_helpers.NodeRef, new: []const slot_helpers.NodeRef) bool {
    // The slot's flat-tree children changed: a laid-out document's layout
    // generates its boxes again (GitHub #547).
    layout_source.changedNode(slot, .tree);
    _ = styledDocument(slot) orelse return false;
    if (!invalidate(slot, !slot.is_shadow_host)) return false;
    for ([_][]const slot_helpers.NodeRef{ old, new }, [_][]const slot_helpers.NodeRef{ new, old }) |list, other| {
        for (list) |ref| {
            const node = ref.get() orelse continue;
            if (node.node_type != NodeBase.ELEMENT_NODE or !node.is_connected) continue;
            if (listHolds(other, node)) continue;
            if (!invalidate(node, !node.is_shadow_host)) return false;
        }
    }
    return true;
}

fn listHolds(list: []const slot_helpers.NodeRef, node: *NodeBase) bool {
    for (list) |ref| if (ref.is(node)) return true;
    return false;
}

fn documentWideElement(element: *runtime.Instance) ?DocumentWide {
    const data = element_data.of(element) orelse return null;
    const ns = data.namespaceSlice() orelse return null;
    if (!std.mem.eql(u8, ns, "http://www.w3.org/1999/xhtml")) return null;
    const name = data.localName();
    const table = .{
        .{ "form", DocumentWide.form },
        .{ "button", DocumentWide.form },
        .{ "fieldset", DocumentWide.form },
        .{ "legend", DocumentWide.form },
        .{ "input", DocumentWide.form },
        .{ "object", DocumentWide.form },
        .{ "output", DocumentWide.form },
        .{ "select", DocumentWide.form },
        .{ "textarea", DocumentWide.form },
        .{ "option", DocumentWide.form },
        .{ "optgroup", DocumentWide.form },
        .{ "datalist", DocumentWide.form },
        .{ "meta", DocumentWide.document_metadata },
        .{ "base", DocumentWide.document_metadata },
        .{ "html", DocumentWide.root },
        .{ "head", DocumentWide.root },
        .{ "body", DocumentWide.root },
    };
    inline for (table) |entry| if (std.mem.eql(u8, name, entry[0])) return entry[1];
    if (@import("../custom_elements.zig").isFormAssociated(element)) return .form;
    return null;
}

/// Whether inserting or removing `element` (of `kind`) reaches a style
/// beyond its own subtree. Form controls: only through a state that reads
/// their presence elsewhere - a form's or fieldset's validity, the form's
/// default button, a radio group's indeterminacy (Blink invalidates exactly
/// those from HTMLFormControlElement::InsertedInto / RemovedFrom and
/// HTMLFormElement::Associate / Disassociate: PseudoStateChanged(
/// kPseudoDefault / kPseudoValid / kPseudoInvalid / kPseudoIndeterminate)),
/// so when no selector reads one, nothing else; a legend: the disabledness
/// of its fieldset's other descendants (HTMLFieldSetElement::
/// ChildrenChanged -> InvalidateDisabledStateUnder). A meta: only the
/// pragma that sets the content language (:lang()) or the meta that names
/// the color schemes (the root's used color scheme) - Blink
/// HTMLMetaElement::ProcessContent. A base, a slot and the root elements:
/// always.
fn insertionReachesDocument(features: *const Features, element: *runtime.Instance, kind: DocumentWide) bool {
    const data = element_data.of(element) orelse return true;
    const name = data.localName();
    return switch (kind) {
        .form => features.reads_form_aggregate or std.mem.eql(u8, name, "legend"),
        .document_metadata => if (std.mem.eql(u8, name, "meta")) metaReachesDocument(data) else true,
        .root => true,
    };
}

fn metaReachesDocument(data: element_data.View) bool {
    if (data.findValue(null, "http-equiv")) |pragma| if (std.ascii.eqlIgnoreCase(pragma, "content-language")) return true;
    if (data.findValue(null, "name")) |meta_name| if (std.ascii.eqlIgnoreCase(meta_name, "color-scheme")) return true;
    return false;
}

fn documentWideParent(element: *runtime.Instance) bool {
    const data = element_data.of(element) orelse return true;
    const ns = data.namespaceSlice() orelse return false;
    if (!std.mem.eql(u8, ns, "http://www.w3.org/1999/xhtml")) return false;
    const name = data.localName();
    inline for (.{ "slot", "select", "optgroup", "option", "datalist" }) |listed| if (std.mem.eql(u8, name, listed)) return true;
    return false;
}

/// Whether `root`'s inclusive light subtree holds an element of
/// `documentWideElement`.
fn subtreeIsDocumentWide(features: *const Features, root: *NodeBase) bool {
    var at: ?*NodeBase = root;
    while (at) |node| {
        if (node.node_type == NodeBase.ELEMENT_NODE) {
            if (node.registeredInstance()) |element| if (documentWideElement(element)) |kind| if (insertionReachesDocument(features, element, kind)) return true;
            if (node.firstChild()) |child| {
                at = child;
                continue;
            }
        }
        // The next node in tree order within `root`.
        var up: ?*NodeBase = node;
        at = null;
        while (up) |u| {
            if (u == root) break;
            if (u.next_sibling) |next| {
                at = next;
                break;
            }
            up = u.parent_node;
        }
    }
    return false;
}

/// What a text change under `parent` reaches besides :empty (which counts
/// a text child whatever its data): the nearest element whose direction is
/// its text's (dir=auto, or a bdi with no dir attribute: HTML's auto
/// directionality, which `:dir()` and the UA's `[dir]:dir(rtl)` rules read
/// - an element with any other dir attribute stops the walk, its text
/// leaving the auto ancestors above it), and a textarea (its value while
/// clean: :placeholder-shown, :valid). Null when nothing above reads the
/// text; `.document_wide` when the change is left to the whole document: a
/// shadow host's light tree whose text a dir=auto slot reads (HTML "auto
/// directionality" of a slot reads what is assigned to it), or one inside a
/// select (its button and options). A host's light tree that no dir=auto
/// slot reads is like any other: what it assigns to slots reaches styles
/// through the assignment (slotAssignmentChanged).
const TextReaders = union(enum) {
    none,
    element: *NodeBase,
    document_wide,
};

fn textReaders(parent: *NodeBase) TextReaders {
    var found: TextReaders = .none;
    var at: ?*NodeBase = parent;
    var direction_settled = false;
    while (at) |node| : (at = node.parent_node) {
        if (node.node_type != NodeBase.ELEMENT_NODE) break;
        // Its light children are assigned to slots: a dir=auto slot reads
        // the text of what is assigned to it. Changed among the children
        // themselves, any such slot of its shadow tree may.
        if (node.is_shadow_host and node == parent and hasAutoDirectionSlot(node)) return .document_wide;
        const element = node.registeredInstance() orelse return .document_wide;
        const data = element_data.of(element) orelse return .document_wide;
        const html = if (data.namespaceSlice()) |ns| std.mem.eql(u8, ns, "http://www.w3.org/1999/xhtml") else false;
        const name = data.localName();
        if (html and std.mem.eql(u8, name, "select")) return .document_wide;
        // A host's light child: its text is read by the slot it is assigned
        // to when that slot's direction is auto.
        if (node.parent_node) |above| if (above.is_shadow_host) if (slot_helpers.slottable(node)) |s| if (s.state.assignedSlot()) |slot| if (autoDirection(slot)) return .document_wide;
        if (node == parent and html and std.mem.eql(u8, name, "textarea")) found = .{ .element = node };
        if (!direction_settled) {
            if (data.findAttribute(null, "dir")) |dir| {
                direction_settled = true;
                if (std.ascii.eqlIgnoreCase(dir.value, "auto")) found = .{ .element = node };
            } else if (html and std.mem.eql(u8, name, "bdi")) {
                direction_settled = true;
                found = .{ .element = node };
            }
        }
    }
    return found;
}

/// Whether `node` is an element whose dir attribute is in the auto state.
fn autoDirection(node: *NodeBase) bool {
    const element = node.registeredInstance() orelse return true;
    const data = element_data.of(element) orelse return true;
    const dir = data.findAttribute(null, "dir") orelse return false;
    return std.ascii.eqlIgnoreCase(dir.value, "auto");
}

/// Whether the shadow tree of the host `host` holds an HTML slot whose
/// direction is auto (its own tree only: a nested host's slots read that
/// host's light children).
fn hasAutoDirectionSlot(host: *NodeBase) bool {
    const root = @import("../tree_helpers.zig").shadowRootForHost(host) orelse return false;
    var at: ?*NodeBase = root.firstChild();
    while (at) |node| {
        if (node.node_type == NodeBase.ELEMENT_NODE) if (node.registeredInstance()) |element| if (element_data.of(element)) |data| {
            const html = if (data.namespaceSlice()) |ns| std.mem.eql(u8, ns, "http://www.w3.org/1999/xhtml") else false;
            if (html and std.mem.eql(u8, data.localName(), "slot") and autoDirection(node)) return true;
        };
        if (node.firstChild()) |child| {
            at = child;
            continue;
        }
        var up: *NodeBase = node;
        at = null;
        while (true) {
            if (up.next_sibling) |next| {
                at = next;
                break;
            }
            const parent = up.parent_node orelse break;
            if (parent == root) break;
            up = parent;
        }
    }
    return false;
}

fn isElementOrText(node: *NodeBase) bool {
    return switch (node.node_type) {
        NodeBase.ELEMENT_NODE, NodeBase.TEXT_NODE, NodeBase.CDATA_SECTION_NODE => true,
        else => false,
    };
}

/// Whether `parent` has an element, text or CDATA child other than
/// `except` (selector_matching's :empty).
fn hasContentChild(parent: *NodeBase, except: ?*NodeBase) bool {
    var child = parent.firstChild();
    while (child) |c| : (child = c.next_sibling) {
        if (c != except and isElementOrText(c)) return true;
    }
    return false;
}

fn elementAtOrBefore(node: ?*NodeBase) ?*NodeBase {
    var at = node;
    while (at) |n| : (at = n.previousSibling()) if (n.node_type == NodeBase.ELEMENT_NODE) return n;
    return null;
}

fn elementAtOrAfter(node: ?*NodeBase) ?*NodeBase {
    var at = node;
    while (at) |n| : (at = n.next_sibling) if (n.node_type == NodeBase.ELEMENT_NODE) return n;
    return null;
}

/// Invalidate `element`, whose structural state changed, by the relation
/// its reads have in the sheets: itself (keeping its serial when the reads
/// are its own compound's alone), and its later or all siblings when a
/// sibling compound reads it. False to leave the change to the document.
fn invalidateStructural(element: *NodeBase, relation: Relation) bool {
    if (relation.document) return false;
    if (!invalidate(element, keepsSubtree(relation) and !element.is_shadow_host)) return false;
    return invalidateSiblings(element, relation);
}

/// An element whose :first-child or :last-child state changed
/// (`invalidateStructural`), read by `relation`: in an ancestor position,
/// itself as a subject and the descendants the rules' subjects name
/// (`set`, Blink's pseudo invalidation set for kPseudoFirstChild or
/// kPseudoLastChild with its descendant features, scheduled by
/// Element::PseudoStateChanged from ContainerNode::
/// CheckForSiblingStyleChanges) - the subtree when one of those subjects
/// names nothing, or the element is a shadow host.
fn invalidatePositional(features: *Features, element: *NodeBase, relation: Relation, set: *Subjects) bool {
    if (relation.document) return false;
    if (!relation.ancestor or set.whole or element.is_shadow_host) return invalidateStructural(element, relation);
    var own = relation;
    own.ancestor = false;
    if (!invalidate(element, keepsSubtree(own))) return false;
    var sets: SetList = .{};
    _ = sets.add(set);
    if (!invalidateDescendantsOnce(features, element, &sets)) return false;
    return invalidateSiblings(element, relation);
}

/// An element brought into the document (or put back): it has no style
/// for its new place, its old one invalid (never keeping its serial, so its
/// descendants resolve again through the serial chain), and the update
/// resolves its whole subtree as a browser's frame does (Blink's
/// Node::InsertedInto -> SetNeedsStyleRecalc(kSubtreeStyleChange); WebKit's
/// Element::insertedIntoAncestor -> invalidateStyleForSubtree), so a CSS
/// animation on it starts there. False when its ancestors cannot be marked.
fn markInserted(node: *NodeBase) bool {
    const element = node.registeredInstance() orelse return false;
    // A laid-out document's layout reads its style again: an element moved
    // keeps its boxes, which its new place may restyle (GitHub #547).
    layout_source.changedNode(node, .style);
    // An element never styled carries no mark and gets no style state here
    // ([ruling stylerecalc1-18]): a control's first ElementStyle is its first
    // style (its style-state-created hook, read by
    // font_loading.controlValueChanged). The marked update resolves a
    // state-less element it reaches under a marked ancestor as a whole
    // subtree (engine.collectMarked) - Blink's inserted node carries its own
    // NeedsStyleRecalc flag (Node::SetNeedsStyleRecalc), no ComputedStyle.
    if (element_style.existingOf(element)) |state| {
        if (state.cached) |*cached| {
            cached.keep_serial = false;
            cached.invalidated = true;
            for (state.pseudo.items) |*p| p.cached.invalidated = true;
        }
        state.walk.subtree = true;
    }
    // The ancestors that have a style state carry the mark down to it
    // (Blink's Node::MarkAncestorsWithChildNeedsStyleRecalc); one never
    // styled is passed over - the update reaches it under the next marked
    // ancestor up, and resolves its whole subtree.
    var at = node;
    while (shadowIncludingParentElement(at)) |parent| {
        at = parent;
        const parent_element = parent.registeredInstance() orelse return false;
        const parent_state = element_style.existingOf(parent_element) orelse continue;
        if (parent_state.walk.descendants) break;
        parent_state.walk.descendants = true;
    }
    return true;
}

/// Whether inserting or removing `node` (and its subtree) can change what
/// a :has() argument matches: an argument reads positions or matches any
/// element, or names a class, id, attribute or type an element of the
/// subtree has (Blink's RuleInvalidationData::
/// NeedsHasInvalidationForInsertedOrRemovedElement over the inclusive
/// descendants, StyleEngine::ScheduleInvalidationsForHasPseudoAffectedBy*;
/// WebKit's ChildChangeInvalidation::invalidateForChangedElement keyed by
/// makePseudoClassInvalidationKeys). A text or comment child reaches an
/// argument only by position (:empty, :first-child and the rest).
fn hasArgumentsReach(features: *const Features, node: *NodeBase) bool {
    if (features.has_universal or features.has_structural) return true;
    var at: ?*NodeBase = node;
    while (at) |n| {
        if (n.node_type == NodeBase.ELEMENT_NODE) {
            if (elementHasArgumentNames(features, n)) return true;
            if (n.firstChild()) |child| {
                at = child;
                continue;
            }
        }
        // The next node in tree order within `node`.
        var up: ?*NodeBase = n;
        at = null;
        while (up) |u| {
            if (u == node) break;
            if (u.next_sibling) |next| {
                at = next;
                break;
            }
            up = u.parent_node;
        }
    }
    return false;
}

/// Whether a :has() argument names `node`'s type, id, a class of its or an
/// attribute it has.
fn elementHasArgumentNames(features: *const Features, node: *NodeBase) bool {
    const element = node.registeredInstance() orelse return true;
    const data = element_data.of(element) orelse return true;
    if (features.has_tags.count() != 0) {
        var buffer: [key_capacity]u8 = undefined;
        const name = data.localName();
        if (name.len > buffer.len) return true;
        if (features.has_tags.contains(std.ascii.lowerString(buffer[0..name.len], name))) return true;
    }
    var index: usize = 0;
    while (data.attributeAt(index)) |attribute| : (index += 1) {
        if (attribute.namespace_uri != null) continue;
        if (features.lookup(.attribute, attribute.local_name).in_has) return true;
        if (std.mem.eql(u8, attribute.local_name, "class")) {
            var classes: Tokens = .of(attribute.value);
            while (classes.next()) |class| if (features.lookup(.class, class).in_has) return true;
        } else if (std.mem.eql(u8, attribute.local_name, "id")) {
            if (attribute.value.len != 0 and features.lookup(.id, attribute.value).in_has) return true;
        }
    }
    return false;
}

/// Invalidate the :has() anchors a change at `parent` - after `before`, the
/// last element before it among `parent`'s children, or null - may reach:
/// up the ancestors, each one that is an anchor (WebKit's Invalidator::
/// invalidateStyleWithMatchElement, HasRelation::Descendant: every
/// ancestor); and at each level whose parent's children are anchors of a
/// `+` or `~` argument, the earlier siblings that are (HasRelation::
/// IndirectSibling and SiblingDescendant: every earlier sibling of the
/// element and of its ancestors) - the flags style matching recorded
/// bounding the walk, as Blink's StyleEngine::
/// InvalidateAncestorsOrSiblingsAffectedByHas does by its
/// AncestorsOrAncestorSiblingsAffectedByHas and SiblingsAffectedByHas
/// flags. At a shadow root, its host (Blink's IsFirstElementShadowHost:
/// :host:has() reads the shadow tree), and no further. An ancestor with no
/// style state is passed over (GitHub #119, [rulings nyt1-1, load119-15]):
/// a state is made on an element's first style and kept, so one without was
/// never matched - no :has() was evaluated on it or recorded on its
/// children (selector_matching.recordHas), and no style of it or under it is
/// cached - and the anchors above it are what the change can reach. Blink's
/// walk passes through the elements a :has() match visited, and an element
/// no match visited carries no flag (core/css/style_engine.cc
/// InvalidateAncestorsOrSiblingsAffectedByHas, read for the design). Giving
/// up there left the change to the whole document: on espn.com, six full
/// updates a run from lists filled before their container's first style.
/// False to leave the change to the document: an anchor `invalidate`
/// cannot mark.
fn walkHasAnchors(features: *Features, from: *NodeBase, before: ?*NodeBase) bool {
    var parent = from;
    var scan = before;
    while (true) {
        const host: ?*NodeBase = if (parent.node_type == NodeBase.ELEMENT_NODE) null else shadowHostOf(parent);
        if (parent.node_type != NodeBase.ELEMENT_NODE and host == null) return true;
        const holder = host orelse parent;
        if (element_style.existingOf(holder.registeredInstance() orelse return false)) |holder_state| {
            if (scan) |first| if (holder_state.structure.sibling_has_anchors) {
                var at: ?*NodeBase = first;
                while (at) |sibling| : (at = elementSibling(sibling, false)) {
                    const sibling_element = sibling.registeredInstance() orelse return false;
                    const sibling_state = element_style.existingOf(sibling_element) orelse continue;
                    if (!invalidateHasAnchor(features, sibling, sibling_state.structure)) return false;
                }
            };
            if (!invalidateHasAnchor(features, holder, holder_state.structure)) return false;
        }
        if (host != null) return true;
        scan = elementSibling(parent, false);
        parent = parent.parent_node orelse return true;
    }
}

/// A shadow root's host; null for any other node.
fn shadowHostOf(node: *NodeBase) ?*NodeBase {
    if (node.node_type != NodeBase.DOCUMENT_FRAGMENT_NODE) return null;
    const root = node.registeredInstance() orelse return null;
    if (root.vtable != &interfaces.ShadowRoot.vtable) return null;
    const host = interfaces.ShadowRoot.get_host(root) catch return null;
    return instance_bridge.getNodeBase(host);
}

/// A :has() anchor whose match may have changed: itself - keeping its
/// serial when every :has() is in a subject compound and the anchor's
/// style comes out equal - and, by `has_outer`, what matches on it: its
/// subtree (through its serial), its next or later siblings (Blink's
/// StyleEngine::InvalidateElementAffectedByHas: SetNeedsStyleRecalc for a
/// subject :has(), the :has() invalidation sets for a non-subject one).
fn invalidateHasAnchor(features: *Features, anchor: *NodeBase, structure: element_style.ElementStyle.Structure) bool {
    // An anchor of :has() in subject compounds only: itself, keeping its
    // serial when its style comes out equal (Blink's
    // StyleEngine::InvalidateElementAffectedByHas: SetNeedsStyleRecalc
    // with kLocalStyleChange for AffectedBySubjectHas). The sheets'
    // has_outer is what matches on a non-subject anchor.
    if (!structure.has_non_subject_anchor) {
        if (!structure.has_anchor) return true;
        return invalidate(anchor, !anchor.is_shadow_host);
    }
    const outer = features.has_outer;
    // A :has() in an ancestor position: the anchor as a subject, and the
    // descendants its rules' subjects can match (queue 233), unless one of
    // those subjects names nothing.
    if (outer.ancestor and !features.has_subjects.whole and !anchor.is_shadow_host) {
        var own = outer;
        own.ancestor = false;
        if (!invalidate(anchor, keepsSubtree(own))) return false;
        // Once between updates, however many changes under it reach the
        // anchor (Blink schedules the anchor's :has() invalidation sets and
        // walks them at the next update; WPT's
        // css/selectors/invalidation/has-complexity.html appends and removes
        // 25,000 elements under one).
        var sets: SetList = .{};
        _ = sets.add(&features.has_subjects);
        if (!invalidateDescendantsOnce(features, anchor, &sets)) return false;
        return invalidateSiblings(anchor, outer);
    }
    return invalidateStructural(anchor, outer);
}

/// DOM insert or remove steps for `node` under `parent`, just after its
/// node document's tree version moved for the link or unlink
/// (refcount.linkChild, refcount.unlinkChildHeld): `previous` and `next`
/// are its siblings at the change (for a removal, the ones it had). The
/// styles the change can make stale invalidated, and the change handled -
/// unless it reaches what this does not model (`DocumentWide`,
/// `textReaders`, :has()), when the move stands and every style of the
/// document is stale, as before. Blink's Element::ChildrenChanged:
/// CheckForEmptyStyleChange, then ContainerNode::CheckForSiblingStyleChanges
/// (core/dom/container_node.cc), whose flags the matcher records
/// (ElementStyle.Structure); WebKit's Style::ChildChangeInvalidation::
/// checkForSiblingStyleChanges (Source/WebCore/style/
/// ChildChangeInvalidation.cpp).
pub fn childListChanged(parent: *NodeBase, node: *NodeBase, previous: ?*NodeBase, next: ?*NodeBase, inserted: bool) void {
    // A change in a tree out of the document (a fragment, a removed
    // subtree, a template's contents in this document).
    if (!parent.is_connected) return detachedChangeHandled(parent);
    const styled = styledDocument(parent) orelse return;
    // The serial this change's walk memos stand under, and a removed walked
    // root forgets them all before it can be freed (WalkMemo).
    styled.features.noteSerial(parent);
    if (!inserted) styled.features.noteRemoved(node);
    if (childListInvalidation(styled.features, parent, node, previous, next, inserted)) handled(styled.engine);
}

fn childListInvalidation(features: *Features, parent: *NodeBase, node: *NodeBase, previous: ?*NodeBase, next: ?*NodeBase, inserted: bool) bool {
    // Document-wide, by what the change reaches (each a reason above):
    // a :has() whose argument can match above its anchor;
    if (features.has_opaque) return false;
    // a Document's children (a shadow root's are handled below, with every
    // structural relation taken as read), and a use element's instances,
    // which match another tree's sheets;
    const shadow_root = parent.node_type == NodeBase.DOCUMENT_FRAGMENT_NODE and shadowHostOf(parent) != null;
    if (parent.node_type != NodeBase.ELEMENT_NODE and !shadow_root) return false;
    // a use element's instances match another tree's sheets: its
    // instance tree, whole (invalidateUseTree);
    if (inUseShadowTree(parent)) return invalidateUseTree(parent);
    const parent_element = parent.registeredInstance() orelse return false;
    // a slot's children are its fallback content, shown or not by its
    // assignment; a select's, an optgroup's, an option's or a datalist's
    // are the options and the button whose states and inheritance
    // (engine.isSelectButton) follow their order;
    if (!shadow_root and documentWideParent(parent_element)) return false;
    // the elements whose insertion or removal reaches a style outside the
    // selectors (`DocumentWide`);
    if (node.node_type == NodeBase.ELEMENT_NODE and subtreeIsDocumentWide(features, node)) return false;
    // what reads the text and the elements under the parent: a dir=auto
    // element's direction, a textarea's value; a host's light tree, a
    // select's contents.
    const readers = textReaders(parent);
    if (readers == .document_wide) return false;
    // A parent whose style was never resolved records no structure (the
    // matcher records it while it matches the parent's children:
    // selector_matching.recordStructure), and no cached style under it can
    // exist - a read of anything under it resolves it first (the lineage):
    // its :empty and its children's positions reach no cached style (Blink's
    // ContainerNode::ChildrenChanged checks the ChildrenAffectedBy* flags
    // style recalc sets, none on an element never recalculated). The :has()
    // anchors above it and the text readers are still reached.
    //
    // A shadow root records no structure: the matcher records a child's
    // structural reads on its parent element, and a shadow root is none
    // (Blink records them on the ShadowRoot itself - SelectorChecker sets
    // the ContainerNode's ChildrenAffectedBy* restyle flags on the
    // parentNode, and ContainerNode::CheckForSiblingStyleChanges reads them
    // for any container). Every structural relation of its children is
    // taken as read: the cost is its children, not the document's elements.
    const flags: element_style.ElementStyle.Structure = if (shadow_root) .{
        .first_child = true,
        .last_child = true,
        .forward = true,
        .backward = true,
        .direct_adjacent = true,
        .indirect_adjacent = true,
    } else if (element_style.existingOf(parent_element)) |state| state.structure else .{};
    // The :has() anchors the change may reach: when an argument reads
    // positions or any element, or names something in the inserted or
    // removed subtree (Blink's StyleEngine::
    // ScheduleInvalidationsForHasPseudoAffectedByInsertion and ...ByRemoval,
    // filtered by RuleInvalidationData::
    // NeedsHasInvalidationForInsertedOrRemovedElement; WebKit's
    // ChildChangeInvalidation::traverseAddedElements and
    // traverseRemovedElements).
    if (features.uses_has and hasArgumentsReach(features, node)) {
        if (!walkHasAnchors(features, parent, elementAtOrBefore(previous))) return false;
    }

    if (readers == .element) if (!invalidate(readers.element, false)) return false;
    if (node.node_type == NodeBase.ELEMENT_NODE and inserted) {
        if (!markInserted(node)) return false;
    }
    // :empty: the parent's state flips when the node was its only element
    // or text child (Blink's Element::CheckForEmptyStyleChange).
    if (flags.empty and isElementOrText(node) and !hasContentChild(parent, if (inserted) node else null)) {
        if (!invalidateStructural(parent, features.structural.empty)) return false;
    }
    // The sibling checks see elements only (an element was inserted or
    // removed; a text or comment child moves no element's position).
    if (node.node_type != NodeBase.ELEMENT_NODE) return true;
    const before = elementAtOrBefore(previous);
    const after = elementAtOrAfter(next);
    // Forward positional reads (:nth-child, :nth-of-type, :first-of-type,
    // :only-of-type, sibling-index()) of the elements after it, backward
    // ones of those before it: every child (Blink's
    // StyleEngine::ScheduleNthPseudoInvalidations; WebKit's
    // invalidateForForward/BackwardPositionalRules walk one side).
    if ((flags.forward and after != null) or (flags.backward and before != null)) {
        const relation = features.structural.forward.merge(features.structural.backward);
        if (relation.document) return false;
        // Every child, as a subject (Blink's NthSiblingInvalidationSet
        // matches every sibling): a sibling relation of the reads reaches no
        // element but them, and their subtrees only through a sibling
        // compound in an ancestor position (`sibling_subtree`). Reads in an
        // ancestor position reach, under each child, the elements their
        // rules' subjects name (`positional_subjects`, Blink's
        // sibling-descendant set) - or, when some subject names nothing, the
        // child's subtree. A shadow host's subtree resolves with it.
        const narrowed = !relation.ancestor or !features.positional_subjects.whole;
        const keep = narrowed and !relation.sibling_subtree;
        var child = parent.firstChild();
        while (child) |c| : (child = c.next_sibling) {
            if (c == node or c.node_type != NodeBase.ELEMENT_NODE) continue;
            if (!invalidate(c, keep and !c.is_shadow_host)) return false;
            if (!keep or c.is_shadow_host or !relation.ancestor or c.firstChild() == null) continue;
            var sets: SetList = .{};
            _ = sets.add(&features.positional_subjects);
            if (!invalidateDescendantsOnce(features, c, &sets)) return false;
        }
    }
    // :first-child: the element after it was first before an insertion,
    // or is first after a removal; :last-child, the element before it.
    if (flags.first_child and before == null) if (after) |first| {
        if (!invalidatePositional(features, first, features.structural.first_child, &features.first_child_subjects)) return false;
    };
    if (flags.last_child and after == null) if (before) |last| {
        if (!invalidatePositional(features, last, features.structural.last_child, &features.last_child_subjects)) return false;
    };
    // `+` and `~`: the elements after it read their earlier siblings
    // (Blink's ScheduleInvalidationsForInsertedSibling and
    // ScheduleInvalidationsForRemovedSibling, reduced to the flags). `~`:
    // every following element. `+`: the next one, and the ones a longer
    // run of `+` reaches from it (its relation's sibling bits).
    if (flags.indirect_adjacent) {
        const relation = features.structural.adjacent;
        if (relation.document) return false;
        var at = after;
        while (at) |sibling| : (at = elementSibling(sibling, true)) {
            if (!invalidate(sibling, relation.subjectOnly() and !sibling.is_shadow_host)) return false;
        }
    } else if (flags.direct_adjacent) if (after) |next_element| {
        if (!invalidateStructural(next_element, features.structural.adjacent)) return false;
    };
    return true;
}

/// DOM "replace data" for `node`, just after its node document's tree
/// version moved for the change (refcount.characterDataChanged): a text's
/// data reaches no selector Crane matches but through the readers of
/// `textReaders` (:empty counts a text child whatever its data, so data
/// alone cannot flip it - WebKit's ChildChangeInvalidation::
/// emptyStateMayChange returns false for TextChanged), and a comment's or
/// processing instruction's none (an xml-stylesheet's moves the sheets by
/// its own path). Blink's CharacterData::DidModifyData ->
/// ContainerNode::ChildrenChanged(kTextChanged).
pub fn characterDataChanged(node: *NodeBase) void {
    const parent = node.parent_node orelse return detachedChangeHandled(node);
    // Out of the document; or a comment's or a processing instruction's
    // data, which no style reads (an xml-stylesheet's moves the sheets by
    // its own path); or a shadow root's text, assigned nowhere and read by
    // no auto direction above the root (a Document has no text child).
    if (!parent.is_connected or (node.node_type != NodeBase.TEXT_NODE and node.node_type != NodeBase.CDATA_SECTION_NODE) or
        parent.node_type != NodeBase.ELEMENT_NODE) return detachedChangeHandled(node);
    const engine = readEngine(node) orelse return;
    if (inUseShadowTree(parent)) {
        if (invalidateUseTree(parent)) handled(engine);
        return;
    }
    switch (textReaders(parent)) {
        .none => {},
        .document_wide => return,
        .element => |reader| if (!invalidate(reader, false)) return,
    }
    handled(engine);
}
