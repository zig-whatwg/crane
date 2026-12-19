//! Matching parsed selectors (src/selector/) against the DOM's elements:
//! DOM's querySelector, querySelectorAll, matches, webkitMatchesSelector
//! and closest.
//!
//! Spec:
//! - DOM 1.3 "scope-match a selectors string", 4.9 matches() / closest()
//! - Selectors 4 17.3 "match a selector against an element", 17.5 "match a
//!   selector against a tree" (specs/w3c/selectors-4.md)
//! - HTML 4.16.2 "Case-sensitivity of selectors" (specs/whatwg/html.md)
//! - CSS Scoping 3.1.1: for selectors matched in a shadow tree, the shadow
//!   host is the featureless parent of the tree's top-level elements.
//!
//! The walk follows the tree's own links (NodeBase) and reads an element's
//! names, ID, classes and attributes in place (dom.element_data); runtime
//! state - focus, form controls, custom states - comes through the owners'
//! hooks. No impl is named here (AGENTS.md "The impls boundary").
//!
//! Complex selectors match right to left with Stylo's failure results
//! (servo/components/selectors/matching.rs, matches_complex_selector_internal):
//! a failed combinator step says how far back to restart, which keeps
//! `a b c d` linear in depth rather than exponential.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const selector = @import("selector");
const NodeBase = @import("node_base.zig").NodeBase;
const instance_bridge = @import("instance_bridge.zig");
const element_data = @import("element_data.zig");
const attribute_values = @import("attribute_values.zig");
const attribute_names = @import("attribute_names.zig");
const query_index = @import("query_index.zig");
/// A reader's view of an element's data: its attributes' ids decode with its
/// Browser's tables (lane nd2 batch 2). Passed by value.
const ElementData = element_data.View;
const AttributeEntry = element_data.AttributeEntry;
const html_pseudo_classes = @import("html_pseudo_classes.zig");
const inspector_probes = @import("inspector_probes.zig");

/// Whether DevTools forces `which` on `element` (CSS.forcePseudoState):
/// one load and a branch while no DOM agent is enabled anywhere.
inline fn forced(element: *runtime.Instance, which: inspector_probes.ForcedPseudo) bool {
    return inspector_probes.active() and inspector_probes.forcePseudoState(element, which);
}
const focus_matching = @import("focus_matching.zig");
const custom_elements = @import("custom_elements.zig");
const target_element = @import("target_element.zig");
const element_style = @import("style/element_style.zig");
const document_internals = @import("document_internals.zig");
const invariant = @import("invariant");

const SelectorList = selector.SelectorList;
const ComplexSelector = selector.ComplexSelector;
const CompoundSelector = selector.CompoundSelector;
const SimpleSelector = selector.SimpleSelector;
const Combinator = selector.Combinator;
const AttributeSelector = selector.AttributeSelector;
const PseudoClassKind = selector.PseudoClassKind;
const NthPattern = selector.NthPattern;

const debug_checks = @import("builtin").mode == .debug;

const ELEMENT_NODE: u16 = 1;
const DOCUMENT_NODE: u16 = 9;
const DOCUMENT_FRAGMENT_NODE: u16 = 11;
const TEXT_NODE: u16 = 3;
const CDATA_SECTION_NODE: u16 = 4;

const html_namespace = "http://www.w3.org/1999/xhtml";
const svg_namespace = "http://www.w3.org/2000/svg";
const xml_namespace = "http://www.w3.org/XML/1998/namespace";

pub const Error = error{ SyntaxError, OutOfMemory };

// ============================================================================
// DOM entry points
// ============================================================================

/// DOM querySelector(selectors): the first element, in tree order, among
/// `scope`'s descendants that scope-matches `selectors`; null when none.
///
/// The selector comes parsed from the document's cache (`Selectors`), and
/// one with an ID selector finds its candidates through the tree scope's ID
/// map (`IdPlan`): the general walk's answer, without walking the tree.
pub fn querySelector(scope: *runtime.Instance, selectors: []const u8) Error!?*runtime.Instance {
    const scope_node = instance_bridge.getNodeBase(scope) orelse return querySelectorGeneral(scope, selectors);
    var matcher = Matcher.initForQuery(scope_node, scope);
    // DOM "scope-match a selectors string" steps 1-2: parse, or throw.
    var parsed = try Selectors.get(matcher.document, scope.ctx.getAllocator(), selectors);
    defer parsed.deinit();
    const list = parsed.list();
    var nth_cache = NthIndexCache{ .allocator = scope.ctx.getAllocator() };
    defer nth_cache.deinit();
    matcher.nth_cache = &nth_cache;
    var operands: AttributeOperands = .{ .scope = runtime.BrowserScope.ofInstance(scope) };
    matcher.attribute_operands = &operands;
    const has_scope = QueryHas.begin(&matcher, scope.ctx.getAllocator(), selectors, list);
    defer has_scope.end();
    const fast = FastPath.of(list);
    var first: ?*NodeBase = null;
    const Sink = struct {
        fn take(out: *?*NodeBase, node: *NodeBase) error{OutOfMemory}!bool {
            out.* = node;
            return false;
        }
    };
    if (try forEachById(&matcher, scope_node, list, fast, &first, Sink.take)) return if (first) |node| instanceOf(node) else null;
    if (try forEachByIndex(&matcher, scope_node, list, fast, &first, Sink.take)) return if (first) |node| instanceOf(node) else null;
    var walk = Walk.init(scope_node);
    while (walk.next()) |node| {
        if (matcher.matchesForQuery(node, list, fast)) return instanceOf(node);
    }
    return null;
}

/// DOM querySelectorAll(selectors): every element among `scope`'s
/// descendants that scope-matches `selectors`, in tree order, appended to
/// `out` as tree nodes. Parsed and searched as `querySelector` is.
pub fn querySelectorAll(allocator: std.mem.Allocator, scope: *runtime.Instance, selectors: []const u8, out: *std.ArrayList(*NodeBase)) Error!void {
    const scope_node = instance_bridge.getNodeBase(scope) orelse return querySelectorAllGeneral(allocator, scope, selectors, out);
    var matcher = Matcher.initForQuery(scope_node, scope);
    var parsed = try Selectors.get(matcher.document, scope.ctx.getAllocator(), selectors);
    defer parsed.deinit();
    const list = parsed.list();
    var nth_cache = NthIndexCache{ .allocator = allocator };
    defer nth_cache.deinit();
    matcher.nth_cache = &nth_cache;
    var operands: AttributeOperands = .{ .scope = runtime.BrowserScope.ofInstance(scope) };
    matcher.attribute_operands = &operands;
    const has_scope = QueryHas.begin(&matcher, allocator, selectors, list);
    defer has_scope.end();
    const fast = FastPath.of(list);
    const Sink = struct {
        list: *std.ArrayList(*NodeBase),
        allocator: std.mem.Allocator,
        fn take(self: *const @This(), node: *NodeBase) error{OutOfMemory}!bool {
            try self.list.append(self.allocator, node);
            return true;
        }
    };
    const sink: Sink = .{ .list = out, .allocator = allocator };
    if (try forEachById(&matcher, scope_node, list, fast, &sink, Sink.take)) return;
    if (try forEachByIndex(&matcher, scope_node, list, fast, &sink, Sink.take)) return;
    var walk = Walk.init(scope_node);
    while (walk.next()) |node| {
        if (matcher.matchesForQuery(node, list, fast)) try out.append(allocator, node);
    }
}

/// DOM matches(selectors) / webkitMatchesSelector(selectors): whether
/// `element` matches, with `element` the scoping root. Parsed through the
/// document's cache.
pub fn matches(element: *runtime.Instance, selectors: []const u8) Error!bool {
    const node = instance_bridge.getNodeBase(element) orelse return matchesGeneral(element, selectors);
    const matcher = Matcher.initForQuery(node, element);
    // Steps 1-2: parse, or throw a SyntaxError.
    var parsed = try Selectors.get(matcher.document, element.ctx.getAllocator(), selectors);
    defer parsed.deinit();
    if (node.node_type != ELEMENT_NODE) return false;
    // No attribute operands: for one element, looking each name and value
    // up costs more than reading the element's few attributes as bytes
    // (query.matches-attr read 6% more instructions with them).
    // Step 3: match against this, with scoping root this.
    return matcher.matchesList(.{ .node = node }, parsed.list());
}

/// DOM closest(selectors): the first of `element`'s inclusive ancestor
/// elements, nearest first, that matches, with `element` the scoping root.
/// Parsed through the document's cache.
pub fn closest(element: *runtime.Instance, selectors: []const u8) Error!?*runtime.Instance {
    const node = instance_bridge.getNodeBase(element) orelse return closestGeneral(element, selectors);
    var matcher = Matcher.initForQuery(node, element);
    var parsed = try Selectors.get(matcher.document, element.ctx.getAllocator(), selectors);
    defer parsed.deinit();
    const list = parsed.list();
    var operands: AttributeOperands = .{ .scope = runtime.BrowserScope.ofInstance(element) };
    matcher.attribute_operands = &operands;
    const has_scope = QueryHas.begin(&matcher, element.ctx.getAllocator(), selectors, list);
    defer has_scope.end();
    // Steps 3-4: "this's inclusive ancestors that are elements, in reverse
    // tree order".
    var current: ?*NodeBase = node;
    while (current) |candidate| : (current = candidate.parent_node) {
        if (candidate.node_type != ELEMENT_NODE) continue;
        if (matcher.matchesList(.{ .node = candidate }, list)) return instanceOf(candidate);
    }
    return null;
}

/// A query's parsed selector: the one `document` keeps for the text
/// (dom.tree_ordered_map's `selectorCache`: Blink's SelectorQueryCache,
/// selector_query.cc SelectorQueryCache::Add - 256 per document, keyed by
/// the text alone), or, when the document keeps none (none at all, or one
/// whose teardown began), a parse of this call's own. Parse errors are DOM's
/// SyntaxError either way, and are never kept.
const Selectors = struct {
    kept: ?*const SelectorList = null,
    own: SelectorList = undefined,

    fn get(document: ?*runtime.Instance, allocator: std.mem.Allocator, text: []const u8) Error!Selectors {
        if (document) |doc| if (@import("tree_ordered_map.zig").selectorCache(doc)) |cache| {
            const kept = cache.getOrParse(text) catch |err| return switch (err) {
                error.OutOfMemory => error.OutOfMemory,
                else => error.SyntaxError,
            };
            return .{ .kept = kept };
        };
        return .{ .own = try parse(allocator, text) };
    }

    /// Borrowed until `deinit`; a kept one until the document's cache next
    /// takes a text it does not keep (no query starts while this one runs:
    /// matching runs no script).
    fn list(self: *const Selectors) *const SelectorList {
        return self.kept orelse &self.own;
    }

    fn deinit(self: *Selectors) void {
        if (self.kept == null) self.own.deinit();
    }
};

/// A query's :has() results (GitHub #622, [ruling has1-3]): querySelector,
/// querySelectorAll and closest keep them for the call in a HasCache of
/// their own - Blink's SelectorQuery opens a CheckPseudoHasCacheScope for
/// QueryAll, QueryFirst and Closest (core/css/selector_query.cc), WebKit's
/// SelectorDataList a SelectorMatchingState per execution and closest,
/// Stylo's dom_apis SelectorCaches per call - when the list has a :has()
/// that is evaluated on other elements than the candidates (`asksOthers`):
/// `.section:has(.flag) .title` asks the same section for every title. A
/// candidate's own :has() is asked once per candidate, so a list with only
/// those, or with none, makes no cache - and one with no `(` at all is not
/// even looked at: a :has() is a function token, escaped or not. The cache
/// is allocated when the list needs one, not kept on the query's stack: a
/// HasCache in every query's frame would cost every query its 600 bytes'
/// initialization ([ruling has1-3], this reading accepted).
const QueryHas = struct {
    cache: ?*HasCache = null,
    allocator: std.mem.Allocator = undefined,
    document: ?*runtime.Instance = null,

    fn begin(matcher: *Matcher, allocator: std.mem.Allocator, text: []const u8, list: *const SelectorList) QueryHas {
        if (std.mem.indexOfScalar(u8, text, '(') == null) return .{};
        if (!asksOthers(list, true)) return .{};
        // No memory: the query walks every argument, as before.
        const cache = allocator.create(HasCache) catch return .{};
        cache.* = .{};
        cache.open(allocator);
        matcher.has_cache = cache;
        return .{ .cache = cache, .allocator = allocator, .document = matcher.document };
    }

    fn end(self: QueryHas) void {
        const cache = self.cache orelse return;
        if (debug_checks) tally(self.document, cache);
        cache.close();
        self.allocator.destroy(cache);
    }

    /// Debug builds: the query's walks and kept answers, added to its
    /// document's counters (StyleEngine.Rare.has_cache) for tests
    /// (tests/html/has1_query_test.zig) - when the document has them.
    fn tally(document: ?*runtime.Instance, cache: *const HasCache) void {
        const engine = @import("style/hooks.zig").engineOf(document orelse return) orelse return;
        const rare = engine.rare orelse return;
        rare.has_cache.evaluations += cache.evaluations;
        rare.has_cache.hits += cache.hits;
    }

    /// Whether a :has() in `list` is evaluated on another element than the
    /// one `list` is matched against - `subject` false when `list` itself is
    /// matched against other elements: in a compound left of a combinator,
    /// or in an argument matched against siblings or the host
    /// (:nth-child(of S), :host(S)). The positions StateReads.non_subject
    /// counts in style matching.
    fn asksOthers(list: *const SelectorList, subject: bool) bool {
        for (list.selectors) |*complex| {
            if (compoundAsksOthers(&complex.compound, subject)) return true;
            for (complex.combinators) |*pair| {
                if (compoundAsksOthers(&pair.compound, false)) return true;
            }
        }
        return false;
    }

    fn compoundAsksOthers(compound: *const CompoundSelector, subject: bool) bool {
        for (compound.simple_selectors) |*simple| switch (simple.*) {
            .PseudoClass => |*pseudo| switch (pseudo.kind) {
                .Has => if (!subject) return true,
                .Is, .Where, .Not => |argument| if (asksOthers(argument, subject)) return true,
                .NthChild, .NthLastChild => |pattern| if (pattern.of) |of| if (asksOthers(of, false)) return true,
                .Host => |argument| if (argument) |host| if (asksOthers(host, false)) return true,
                else => {},
            },
            else => {},
        };
        return false;
    }
};

/// The ID path of querySelector and querySelectorAll (lane perf2), after
/// Blink's SelectorQuery (third_party/blink/renderer/core/css/
/// selector_query.cc, Execute's ID lookup; before its 2025 rewrite,
/// SelectorQuery::ExecuteWithId and CanUseIdLookup): a one-selector list
/// with an ID selector in a compound needs its candidates only from where
/// the element with that ID is, which the tree scope's ID map
/// (dom.tree_ordered_map) knows without walking the tree. The subject is
/// matched by the full matcher either way, so the answer is the general
/// walk's (tests/dom/perf2_query_fast_paths_test.zig).
///
/// Blink's conditions, all of them:
/// - one complex selector in the list, not relative;
/// - not quirks mode: IDs then match ASCII case-insensitively and the map's
///   keys are exact (Blink: "querySelector is case-insensitive" there);
/// - the scope is in a tree scope (Blink IsInTreeScope): its tree's root is
///   a Document or a ShadowRoot, whose map holds every element of that tree
///   with the ID;
/// - the ID is the RIGHTMOST compound's that has one (Blink
///   last_compound_with_id_selector_, "the one on the lowest level").
/// Then:
/// - ID in the subject compound: the elements with the ID, in tree order,
///   that are descendants of the scope - one through the map's first, several
///   through its ordered list (Blink GetAllElementsById);
/// - ID in an earlier compound: with several elements that ID, the general
///   walk (Blink: nested same-ID elements make it a trap); with one, E, every
///   match descends from E - or, when the combinator right of E's compound
///   is a sibling combinator, from E's parent - so the walk is of that
///   subtree when E is in the scope (Blink's older ExecuteWithId, its
///   selector_id_affected_by_sibling_combinator_ start at the parent), and
///   of the whole scope otherwise; with none, nothing matches.
/// `forEachById` returns false when the ID path does not apply, and the
/// caller walks.
const IdPlan = struct {
    id: []const u8,
    subject: bool,
    sibling: bool,

    fn of(list: *const SelectorList, matcher: *const Matcher) ?IdPlan {
        if (matcher.quirks) return null;
        if (list.selectors.len != 1) return null;
        const complex = &list.selectors[0];
        if (complex.is_relative) return null;
        if (idIn(&complex.compound)) |id| return .{ .id = id, .subject = true, .sibling = false };
        for (complex.combinators, 0..) |*pair, i| {
            if (idIn(&pair.compound)) |id| {
                // The combinator between this compound and the one on its right.
                const right = complex.combinators[i].combinator;
                return .{ .id = id, .subject = false, .sibling = right == .NextSibling or right == .SubsequentSibling };
            }
        }
        return null;
    }

    /// The compound's own ID selector (not one inside a pseudo-class's
    /// argument): every element the compound matches has that ID.
    fn idIn(compound: *const CompoundSelector) ?[]const u8 {
        for (compound.simple_selectors) |*simple| switch (simple.*) {
            .Id => |id| return id.id,
            else => {},
        };
        return null;
    }
};

/// Run `take(context, node)` on each match the ID path finds, in tree
/// order, until it returns false; true when the ID path applied (the caller
/// is done), false when the caller must walk (`IdPlan`).
fn forEachById(matcher: *const Matcher, scope_node: *NodeBase, list: *const SelectorList, fast: FastPath, context: anytype, comptime take: anytype) error{OutOfMemory}!bool {
    const plan = IdPlan.of(list, matcher) orelse return false;
    const tree_ordered_map = @import("tree_ordered_map.zig");
    const elements = tree_ordered_map.idElements(rootOf(scope_node), plan.id, plan.subject) orelse return false;
    if (elements.count == 0) return true;
    if (plan.subject) {
        if (elements.count == 1) {
            const node = instance_bridge.getNodeBase(elements.first orelse return false) orelse return false;
            if (isDescendant(node, scope_node) and matcher.matchesForQuery(node, list, fast)) _ = try take(context, node);
            return true;
        }
        // The maps checked every link when they handed the list out
        // (tree_ordered_map orderedFrom), and matching changes no tree.
        for (elements.ordered) |link| {
            const node = instance_bridge.getNodeBase(link.get() orelse continue) orelse continue;
            if (!isDescendant(node, scope_node) or !matcher.matchesForQuery(node, list, fast)) continue;
            if (!try take(context, node)) return true;
        }
        return true;
    }
    if (elements.count > 1) return false;
    const id_node = instance_bridge.getNodeBase(elements.first orelse return false) orelse return false;
    var start = scope_node;
    if (isDescendant(id_node, scope_node)) {
        start = if (plan.sibling) id_node.parent_node.? else id_node;
    }
    var walk = Walk.init(start);
    while (walk.next()) |node| {
        if (matcher.matchesForQuery(node, list, fast) and !try take(context, node)) return true;
    }
    return true;
}

/// The index path of querySelector and querySelectorAll (lane qperf1,
/// GitHub #553, [rulings qperf1-4, qperf1-13] design B): a one-selector list
/// whose subject compound has a class or an attribute selector in no
/// namespace finds its candidates in the document's query index
/// (dom.query_index) - the elements with that class, with an attribute of
/// that name, or with that name and an exact value - instead of walking the
/// document, and the full matcher tests each, so the answer is the general
/// walk's (tests/dom/qperf1_query_index_test.zig compares them). The made
/// list with the fewest elements is read; a requirement asked for the first
/// time at a version is marked wanted, and one asked the second time is
/// made, with the compound's other wanted ones, in one walk. Only the
/// document's own tree: the scope's root is the Document (a shadow tree and
/// a disconnected tree walk). False when the index path does not apply - no
/// such selector, no made list (the first query of a requirement at a
/// version walks) - and the caller walks. Not yet: a subject with only a
/// tag name (no tag-name lists, GitHub #565), and a query after a mutation,
/// which drops the index instead of updating it (GitHub #566).
fn forEachByIndex(matcher: *const Matcher, scope_node: *NodeBase, list: *const SelectorList, fast: FastPath, context: anytype, comptime take: anytype) error{OutOfMemory}!bool {
    if (list.selectors.len != 1) return false;
    const complex = &list.selectors[0];
    if (complex.is_relative) return false;
    const document = matcher.document orelse return false;
    const document_node = instance_bridge.getNodeBase(document) orelse return false;
    if (rootOf(scope_node) != document_node) return false;
    // Something to index by, before any look-up.
    if (!IndexPlan.applies(&complex.compound, matcher)) return false;
    const scope = runtime.BrowserScope.ofInstance(document);
    // The requirements' ids first: a class operand's look-up can free a
    // parked record, which the index must see before it is read
    // (query_index.Slot.current drops it then).
    var plan: IndexPlan = .{};
    switch (plan.read(&complex.compound, matcher, scope)) {
        .none => return false,
        // A requirement no element has: nothing matches.
        .nothing => return true,
        .some => {},
    }
    const tree_ordered_map = @import("tree_ordered_map.zig");
    const index = tree_ordered_map.queryIndex(document) orelse return false;
    const candidates = plan.candidates(index, document_node, scope) orelse return false;
    const whole = scope_node == document_node;
    // An element's query tests each candidate for being inside it, a walk
    // up the tree: past a few dozen candidates the walk of its own subtree
    // is the cheaper answer.
    if (!whole and candidates.count() > max_scoped_candidates) return false;
    var it = candidates.iterator();
    while (it.next()) |node| {
        if (!whole and !isDescendant(node, scope_node)) continue;
        if (matcher.matchesForQuery(node, list, fast) and !try take(context, node)) return true;
    }
    return true;
}

/// The most index candidates an element's query (not the document's) tests
/// before it walks its own subtree instead.
const max_scoped_candidates = 64;

/// The subject compound's requirements the index answers (at most
/// `query_index.max_keys`): each a list's key and, for an exact value every
/// element compares identically, the value.
const IndexPlan = struct {
    requirements: [query_index.max_keys]Requirement = undefined,
    len: usize = 0,

    const Requirement = struct {
        key: query_index.Key,
        /// An exact value of the one name `key` names.
        value: ?attribute_values.ValueId = null,
    };

    const Read = enum { none, nothing, some };

    /// Whether the compound has a requirement the index can answer.
    fn applies(compound: *const CompoundSelector, matcher: *const Matcher) bool {
        for (compound.simple_selectors) |*simple| switch (simple.*) {
            .Class => if (!matcher.quirks) return true,
            .Attribute => |*attribute| if (attribute.namespace == .none) return true,
            else => {},
        };
        return false;
    }

    /// Reads the compound's requirements as ids: `.nothing` when one names a
    /// class, a name or a value no element has (nothing matches), `.none`
    /// when none applies.
    fn read(self: *IndexPlan, compound: *const CompoundSelector, matcher: *const Matcher, scope: *runtime.BrowserScope) Read {
        for (compound.simple_selectors) |*simple| {
            if (self.len == self.requirements.len) break;
            const requirement: Requirement = switch (simple.*) {
                .Class => |*class| blk: {
                    if (matcher.quirks) continue;
                    // No table: no element has a class.
                    const table = attribute_values.classTable(scope) orelse return .nothing;
                    // The class matcher's own operand (null: a name kept as
                    // bytes, which the index does not key).
                    const token = matcher.classOperand(table, class) orelse continue;
                    if (token == .empty) return .nothing;
                    break :blk .{ .key = .class(token) };
                },
                .Attribute => |*attribute| blk: {
                    if (attribute.namespace != .none) continue;
                    const cased = attribute.lower_name.ptr != attribute.name.ptr;
                    const written = attribute_names.find(scope, null, null, attribute.name);
                    const lower = if (cased) attribute_names.find(scope, null, null, attribute.lower_name) else written;
                    if (!cased or !matcher.html_document) {
                        // One name for every element.
                        const name = (if (cased and matcher.html_document) lower else written) orelse return .nothing;
                        if (exactValue(attribute, matcher)) |bytes| {
                            const value = valueIdOf(scope, bytes) orelse return .nothing;
                            break :blk .{ .key = .name(name, name), .value = value };
                        }
                        break :blk .{ .key = .name(name, name) };
                    }
                    // Lowercase for HTML elements, as written for the rest.
                    const first = lower orelse written orelse return .nothing;
                    break :blk .{ .key = .name(first, written orelse first) };
                },
                else => continue,
            };
            self.add(requirement);
        }
        return if (self.len == 0) .none else .some;
    }

    /// Adds `requirement`; a second one with the same key keeps the one with
    /// an exact value.
    fn add(self: *IndexPlan, requirement: Requirement) void {
        for (self.requirements[0..self.len]) |*held| {
            if (!std.meta.eql(held.key, requirement.key)) continue;
            if (held.value == null) held.value = requirement.value;
            return;
        }
        self.requirements[self.len] = requirement;
        self.len += 1;
    }

    /// The smallest made requirement's candidates - after making, in one
    /// walk, every requirement asked for the second time at this version
    /// (the rest are marked wanted) - or null when none is made.
    fn candidates(self: *const IndexPlan, index: *query_index.Index, root: *NodeBase, scope: *runtime.BrowserScope) ?query_index.Candidates {
        const requirements = self.requirements[0..self.len];
        var to_make: [query_index.max_keys]query_index.Key = undefined;
        var count: usize = 0;
        for (requirements) |requirement| {
            if (index.list(requirement.key) != null) continue;
            if (index.want(requirement.key)) {
                to_make[count] = requirement.key;
                count += 1;
            }
        }
        // No memory: those stay wanted and the made ones are read.
        if (count > 0) index.make(to_make[0..count], root, scope) catch {};
        var best: ?query_index.Candidates = null;
        for (requirements) |requirement| {
            const nodes = index.list(requirement.key) orelse continue;
            const these: query_index.Candidates = if (requirement.value) |value|
                index.withValue(requirement.key, @fromBackingInt(requirement.key.first), value, scope) orelse .{ .nodes = nodes }
            else
                .{ .nodes = nodes };
            if (best == null or these.count() < best.?.count()) best = these;
        }
        return best;
    }

    /// An exact value every element compares identically - so its value id
    /// names exactly the elements with it: no `i`, and not one of HTML's
    /// case-insensitive values in an HTML document.
    fn exactValue(attribute: *const AttributeSelector, matcher: *const Matcher) ?[]const u8 {
        const value = switch (attribute.matcher) {
            .Exact => |m| m.value,
            else => return null,
        };
        return switch (attribute.case) {
            .insensitive => null,
            .sensitive => value,
            .default => if (attribute.html_case_insensitive_value and matcher.html_document) null else value,
        };
    }

    fn valueIdOf(scope: *runtime.BrowserScope, value: []const u8) ?attribute_values.ValueId {
        if (value.len == 0) return .empty;
        const table = attribute_values.tableOf(scope) orelse return null;
        return table.find(value);
    }
};

/// Whether `node` is a descendant of `ancestor` (not `ancestor` itself).
fn isDescendant(node: *NodeBase, ancestor: *NodeBase) bool {
    var at = node.parent_node;
    while (at) |parent| : (at = parent.parent_node) {
        if (parent == ancestor) return true;
    }
    return false;
}

// The general paths: a fresh parse, and every descendant of the scope
// walked. What the fast paths answer exactly as (tests/dom/
// perf2_query_fast_paths_test.zig compares them on the same inputs).

/// querySelector by the general path.
pub fn querySelectorGeneral(scope: *runtime.Instance, selectors: []const u8) Error!?*runtime.Instance {
    const scope_node = instance_bridge.getNodeBase(scope) orelse return null;
    // DOM "scope-match a selectors string" steps 1-2. The parsed selector
    // lives for this call only: parse it on the stack while it fits.
    var parse_memory_buffer: [parse_stack_bytes]u8 = undefined;
    var parse_memory: std.heap.BufferFirstAllocator = .init(&parse_memory_buffer, scope.ctx.getAllocator());
    var list = try parse(parse_memory.allocator(), selectors);
    defer list.deinit();
    var nth_cache = NthIndexCache{ .allocator = scope.ctx.getAllocator() };
    defer nth_cache.deinit();
    var matcher = Matcher.initForQuery(scope_node, scope);
    matcher.nth_cache = &nth_cache;
    const fast = FastPath.of(&list);
    var walk = Walk.init(scope_node);
    while (walk.next()) |node| {
        if (matcher.matchesForQuery(node, &list, fast)) return instanceOf(node);
    }
    return null;
}

/// querySelectorAll by the general path.
pub fn querySelectorAllGeneral(allocator: std.mem.Allocator, scope: *runtime.Instance, selectors: []const u8, out: *std.ArrayList(*NodeBase)) Error!void {
    const scope_node = instance_bridge.getNodeBase(scope) orelse return;
    var parse_memory_buffer: [parse_stack_bytes]u8 = undefined;
    var parse_memory: std.heap.BufferFirstAllocator = .init(&parse_memory_buffer, scope.ctx.getAllocator());
    var list = try parse(parse_memory.allocator(), selectors);
    defer list.deinit();
    var nth_cache = NthIndexCache{ .allocator = allocator };
    defer nth_cache.deinit();
    var matcher = Matcher.initForQuery(scope_node, scope);
    matcher.nth_cache = &nth_cache;
    const fast = FastPath.of(&list);
    var walk = Walk.init(scope_node);
    while (walk.next()) |node| {
        if (matcher.matchesForQuery(node, &list, fast)) try out.append(allocator, node);
    }
}

/// matches() by the general path.
pub fn matchesGeneral(element: *runtime.Instance, selectors: []const u8) Error!bool {
    // Steps 1-2: parse, or throw a SyntaxError.
    var parse_memory_buffer: [parse_stack_bytes]u8 = undefined;
    var parse_memory: std.heap.BufferFirstAllocator = .init(&parse_memory_buffer, element.ctx.getAllocator());
    var list = try parse(parse_memory.allocator(), selectors);
    defer list.deinit();
    const node = instance_bridge.getNodeBase(element) orelse return false;
    if (node.node_type != ELEMENT_NODE) return false;
    // Step 3: match against this, with scoping root this.
    const matcher = Matcher.initForQuery(node, element);
    return matcher.matchesList(.{ .node = node }, &list);
}

/// closest() by the general path.
pub fn closestGeneral(element: *runtime.Instance, selectors: []const u8) Error!?*runtime.Instance {
    var parse_memory_buffer: [parse_stack_bytes]u8 = undefined;
    var parse_memory: std.heap.BufferFirstAllocator = .init(&parse_memory_buffer, element.ctx.getAllocator());
    var list = try parse(parse_memory.allocator(), selectors);
    defer list.deinit();
    const node = instance_bridge.getNodeBase(element) orelse return null;
    const matcher = Matcher.initForQuery(node, element);
    // Steps 3-4: "this's inclusive ancestors that are elements, in reverse
    // tree order".
    var current: ?*NodeBase = node;
    while (current) |candidate| : (current = candidate.parent_node) {
        if (candidate.node_type != ELEMENT_NODE) continue;
        if (matcher.matchesList(.{ .node = candidate }, &list)) return instanceOf(candidate);
    }
    return null;
}

/// The stack the entry points parse a selector into before falling back to
/// the realm's allocator: a typical selector list's tree fits, so a query
/// allocates nothing to parse (every call parses; WebKit, Blink and Gecko
/// cache the parse per document instead).
const parse_stack_bytes = 8192;

// ============================================================================
// The style engine's matching (src/dom/style/)
// ============================================================================

/// What a style match read beyond the DOM tree: document singleton states
/// (focus, hover, active, target), matching Blink's Element AffectedBy*
/// flags so moving focus/hover/active/target only invalidates elements whose
/// matching actually consulted that singleton (or whose own focus flipped).
/// Per-element dynamic states (form controls, dialog/popover, custom
/// elements, media) invalidate via dom.style.dynamicStateChanged /
/// observeTopLayer / observeFocusVisible rather than marking styles volatile.
pub const StateReads = struct {
    @"volatile": bool = false,
    /// How many compounds left of a combinator (or arguments matched against
    /// other elements) the match is inside: a :has() evaluated there makes a
    /// non-subject anchor (`recordHas`; Blink's SelectorChecker
    /// in_rightmost_compound).
    non_subject: u16 = 0,
    any_focus: bool = false,
    any_hover: bool = false,
    any_active: bool = false,
    any_target: bool = false,
};

/// The :has() results of one extent in which no element's tree, attributes
/// or states can change (GitHub #622): a document's style update and every
/// TreeStyleReader scope open on it (a layout pass, a whole-tree read).
/// Owned by the document's style engine (StyleEngine.Rare), opened and
/// closed by those extents - nested ones share it - and reached by the
/// style matching of each read in it (`StyleMatcher.init`).
///
/// An entry is one :has() argument evaluated on one anchor: the anchor, the
/// argument's list (its address: a list is one :has() of one parsed rule)
/// and the scoping root it was matched under, with the result and the
/// singleton states the walk read (`Value`). Blink keeps a :has() result per
/// argument and element for one style recalc (CheckPseudoHasCacheScope,
/// core/css/check_pseudo_has_cache_scope.h, made in StyleEngine::RecalcStyle
/// and per SelectorQuery; keyed by the argument's text), WebKit per element
/// and argument selector for one TreeResolver pass
/// (Style::SelectorMatchingState's HasPseudoClassMatch, keyed by
/// `std::pair<const Element*, const CSSSelector*>`), Stylo per element and
/// selector for one traversal (selectors/relative_selector/cache.rs) - read
/// at chromium e43e6e2a3a4e, WebKit c8207e22cdd5 and servo/stylo
/// c8875e6aa6cd for the design. The key is the address, as WebKit's and
/// Stylo's: no argument text is built or hashed per lookup, and two rules
/// with equal arguments walk once each per anchor - bounded by the rules,
/// not by the elements they style. Memoizing each existential predicate
/// per (node, subexpression) is what bounds XPath evaluation to
/// O(|D|·|Q|) (Gottlob, Koch, Pichler, "Efficient Algorithms for
/// Processing XPath Queries", VLDB 2002).
///
/// The outermost close empties it: no result outlives its extent, so a
/// change between two updates never meets one. Inside an extent nothing
/// can move what a result read (no script runs; the reader asserts the tree
/// version, the generation and the slot version); a read whose DOM tree
/// version or style generation differs from its entries' empties it first
/// (`forRead`), as a TreeStyleReader prepares again.
pub const HasCache = struct {
    /// The extents open on it: the outermost close empties it.
    opens: u32 = 0,
    /// Its owner's allocator, for a table past `inline_slots`.
    allocator: ?std.mem.Allocator = null,
    /// The entries: open addressing, linear probing, at most half full. In
    /// place until they outgrow `inline_slots` (an extent that walks a few
    /// anchors' arguments allocates nothing), then in `heap_slots`, four
    /// times larger at each growth and freed at the outermost close: nothing
    /// is kept between extents. A table of its own, not std's HashMap: on an
    /// extent where every evaluation misses (250 cards, each title asking
    /// its own card) std's growth and probing cost 781 instructions a miss,
    /// against a walk of the card's twelve elements (lane has1's qsanth
    /// micro case, branch stacks on linux-2).
    /// Which slots hold an entry is a bitmap beside them (`used`): a grown
    /// table zeroes one bit a slot, not its 32 bytes (zeroing them cost the
    /// all-miss case about 22,000 instructions of memset a query).
    inline_slots: [inline_capacity]Slot = undefined,
    inline_used: [1]u64 = .{0},
    heap_slots: []Slot = &.{},
    heap_used: []u64 = &.{},
    count: u32 = 0,
    /// The DOM tree version and style generation of the read its entries
    /// were made for (`forRead`).
    dom_version: u64 = 0,
    generation: u64 = 0,
    /// The reads that found those moved under entries and emptied them:
    /// never expected inside an extent.
    resets: u32 = 0,
    /// Debug builds, read by tests (tests/html/has1_cache_test.zig): the
    /// :has() arguments matching walked while the cache was open, and the
    /// evaluations the cache answered instead.
    evaluations: usize = 0,
    hits: usize = 0,

    pub const inline_capacity = 16;

    /// One :has() of one rule, evaluated on `anchor` - with `scope` the
    /// scoping root :scope matches (Matcher.scope, `scoped` inside an
    /// @scope rule) and `featureless` for the shadow host seen from its own
    /// tree (`:host:has()`). Nothing else of the matcher reaches an
    /// argument: no pseudo-element and no :has() is valid inside :has()
    /// (selector/parser.zig `real`, `in_has`).
    pub const Key = struct {
        anchor: *const NodeBase,
        list: *const SelectorList,
        scope: *const NodeBase,
        flags: Flags,

        pub const Flags = packed struct(u8) {
            scoped: bool,
            featureless: bool,
            _: u6 = 0,
        };
    };

    /// The result, and what the walk read that a style's validity depends
    /// on (StateReads): every later match of the extent reads it too.
    pub const Value = packed struct(u8) {
        matched: bool,
        @"volatile": bool = false,
        any_focus: bool = false,
        any_hover: bool = false,
        any_active: bool = false,
        any_target: bool = false,
        _: u2 = 0,

        fn of(matched: bool, reads: StateReads) Value {
            return .{
                .matched = matched,
                .@"volatile" = reads.@"volatile",
                .any_focus = reads.any_focus,
                .any_hover = reads.any_hover,
                .any_active = reads.any_active,
                .any_target = reads.any_target,
            };
        }

        /// A match that takes this result reads what its walk read.
        fn giveTo(self: Value, reads: *StateReads) void {
            if (self.@"volatile") reads.@"volatile" = true;
            if (self.any_focus) reads.any_focus = true;
            if (self.any_hover) reads.any_hover = true;
            if (self.any_active) reads.any_active = true;
            if (self.any_target) reads.any_target = true;
        }
    };

    /// One entry of the table. 32 bytes.
    const Slot = struct {
        anchor: *const NodeBase,
        list: *const SelectorList,
        scope: *const NodeBase,
        flags: u8,
        value: u8,

        fn of(key: Key, value: Value) Slot {
            return .{ .anchor = key.anchor, .list = key.list, .scope = key.scope, .flags = @bitCast(key.flags), .value = @bitCast(value) };
        }

        fn holds(self: *const Slot, key: Key) bool {
            return self.anchor == key.anchor and self.list == key.list and self.scope == key.scope and
                self.flags == @as(u8, @bitCast(key.flags));
        }

        fn keyOf(self: *const Slot) Key {
            return .{ .anchor = self.anchor, .list = self.list, .scope = self.scope, .flags = @bitCast(self.flags) };
        }
    };

    /// The slots and their occupancy bits (a power-of-two count of slots).
    const Table = struct {
        slots: []Slot,
        used: []u64,

        fn isUsed(self: Table, i: usize) bool {
            return (self.used[i >> 6] >> @intCast(i & 63)) & 1 != 0;
        }

        fn mark(self: Table, i: usize) void {
            self.used[i >> 6] |= @as(u64, 1) << @intCast(i & 63);
        }

        /// `key` into the first empty slot of its probe (`key` is not there).
        fn place(self: Table, key: Key, value: Value) void {
            const mask = self.slots.len - 1;
            var i = home(key, self.slots.len);
            while (self.isUsed(i)) i = (i + 1) & mask;
            self.slots[i] = .of(key, value);
            self.mark(i);
        }
    };

    /// `find`'s answer: the kept value, or the empty slot `key` goes in.
    pub const Found = union(enum) {
        hit: Value,
        free: usize,
    };

    /// An extent begins: its style reads match with this cache. `allocator`
    /// is its owner's, the same at every open.
    pub fn open(self: *HasCache, allocator: std.mem.Allocator) void {
        self.allocator = allocator;
        self.opens += 1;
    }

    /// The extent `open` began ends; the outermost one empties the cache.
    pub fn close(self: *HasCache) void {
        invariant.assert(self.opens != 0, @src());
        self.opens -= 1;
        if (self.opens == 0) self.drop();
    }

    pub fn deinit(self: *HasCache) void {
        self.drop();
        self.* = .{};
    }

    /// Every entry gone, and the heap table's memory.
    fn drop(self: *HasCache) void {
        if (self.heap_slots.len != 0) {
            if (self.allocator) |allocator| {
                freeSlots(allocator, self.heap_slots);
                allocator.free(self.heap_used);
            }
            self.heap_slots = &.{};
            self.heap_used = &.{};
        }
        self.inline_used = .{0};
        self.count = 0;
    }

    /// The cache for one style read while an extent is open, the read's
    /// inputs its DOM tree version and its style generation; null outside
    /// every extent. Inputs other than its entries' empty it first.
    pub fn forRead(self: *HasCache, dom_version: u64, generation: u64) ?*HasCache {
        if (self.opens == 0) return null;
        if (self.dom_version != dom_version or self.generation != generation) {
            if (self.count != 0) {
                self.resets += 1;
                self.drop();
            }
            self.dom_version = dom_version;
            self.generation = generation;
        }
        return self;
    }

    fn table(self: *HasCache) Table {
        if (self.heap_slots.len != 0) return .{ .slots = self.heap_slots, .used = self.heap_used };
        return .{ .slots = &self.inline_slots, .used = &self.inline_used };
    }

    /// Where `key` starts its probe in a table of `len` slots (a power of
    /// two): the anchor's and the list's addresses mixed by two multiplies,
    /// the top bits taken (Fibonacci hashing).
    fn home(key: Key, len: usize) usize {
        const a: u64 = @intFromPtr(key.anchor);
        const l: u64 = @intFromPtr(key.list);
        const h = (a ^ (l *% 0x9E3779B97F4A7C15)) *% 0xff51afd7ed558ccd;
        const bits: u6 = @intCast(@ctz(len));
        return @intCast(h >> @intCast(@as(u7, 64) - bits));
    }

    /// The kept result of `key`'s walk in this extent, or the slot to keep
    /// it in (`fill`).
    pub fn find(self: *HasCache, key: Key) Found {
        const t = self.table();
        const mask = t.slots.len - 1;
        var i = home(key, t.slots.len);
        while (true) : (i = (i + 1) & mask) {
            if (!t.isUsed(i)) return .{ .free = i };
            if (t.slots[i].holds(key)) return .{ .hit = @bitCast(t.slots[i].value) };
        }
    }

    /// The result of `key`'s walk in this extent, if one was kept.
    pub fn get(self: *HasCache, key: Key) ?Value {
        return switch (self.find(key)) {
            .hit => |value| value,
            .free => null,
        };
    }

    /// Keep `key`'s result in the slot `find` gave (no entry made since).
    /// Out of memory to grow, it is not kept: the next match walks the
    /// argument again.
    pub fn fill(self: *HasCache, free: usize, key: Key, value: Value) void {
        const t = self.table();
        if ((self.count + 1) * 2 > t.slots.len) {
            self.grow() catch return;
            self.table().place(key, value);
        } else {
            t.slots[free] = .of(key, value);
            t.mark(free);
        }
        self.count += 1;
    }

    /// `find` then `fill`: keep `key`'s result, replacing a kept one.
    pub fn put(self: *HasCache, key: Key, value: Value) void {
        switch (self.find(key)) {
            .hit => {
                const t = self.table();
                const mask = t.slots.len - 1;
                var i = home(key, t.slots.len);
                while (!t.slots[i].holds(key)) i = (i + 1) & mask;
                t.slots[i].value = @bitCast(value);
            },
            .free => |free| self.fill(free, key, value),
        }
    }

    /// A table four times as large, the entries moved into it.
    fn grow(self: *HasCache) error{OutOfMemory}!void {
        const allocator = self.allocator orelse return error.OutOfMemory;
        const old = self.table();
        const len = old.slots.len * 4;
        const slots = try allocSlots(allocator, len);
        errdefer freeSlots(allocator, slots);
        const used = try allocator.alloc(u64, len / 64);
        @memset(used, 0);
        const bigger: Table = .{ .slots = slots, .used = used };
        for (old.slots, 0..) |*slot, i| {
            if (old.isUsed(i)) bigger.place(slot.keyOf(), @bitCast(slot.value));
        }
        if (self.heap_slots.len != 0) {
            freeSlots(allocator, self.heap_slots);
            allocator.free(self.heap_used);
        }
        self.heap_slots = slots;
        self.heap_used = used;
    }

    /// A heap table of `len` slots, unwritten: std's `alloc` and `free`
    /// write 0xaa over every byte in a ReleaseSafe build (Allocator.zig's
    /// `@memset(..., undefined)`), 32 bytes a slot that the bitmap says no
    /// read reaches - the all-miss case's tables are 43 KB a query. The
    /// allocator's raw entry points, as attribute_values.zig's records and
    /// ClassNames blocks take theirs (review Z5); dropping ReleaseSafe's
    /// undefined fill is the user's 2026-11-06 approval of Z2 - Crane builds
    /// carry no poisoning. `freeSlots` releases exactly the bytes taken here
    /// (the unit tests grow and free through std.testing.allocator).
    fn allocSlots(allocator: std.mem.Allocator, len: usize) error{OutOfMemory}![]Slot {
        const memory = allocator.rawAlloc(len * @sizeOf(Slot), .of(Slot), @returnAddress()) orelse return error.OutOfMemory;
        const slots: [*]Slot = @ptrCast(@alignCast(memory));
        return slots[0..len];
    }

    fn freeSlots(allocator: std.mem.Allocator, slots: []Slot) void {
        allocator.rawFree(std.mem.sliceAsBytes(slots), .of(Slot), @returnAddress());
    }
};

/// What a style match's pseudo-class `kind` on `node` read beyond the
/// element itself. Out of line: a query passes no StateReads, and its
/// matching loop keeps the code it had (tests/perf's dom.query-selector-all).
noinline fn recordPseudoClassRead(reads: *StateReads, node: *NodeBase, kind: PseudoClassKind) void {
    switch (kind) {
        .Focus, .FocusWithin, .FocusVisible => reads.any_focus = true,
        .Hover => reads.any_hover = true,
        .Active => reads.any_active = true,
        .Target => reads.any_target = true,
        // The tree reads (Blink's SelectorChecker::CheckPseudoClass:
        // SetChildrenAffectedByFirstChildRules and the rest on the parent,
        // SetStyleAffectedByEmpty on the element).
        .FirstChild => recordStructure(node, .first_child),
        .LastChild => recordStructure(node, .last_child),
        .OnlyChild => {
            recordStructure(node, .first_child);
            recordStructure(node, .last_child);
        },
        .FirstOfType, .NthChild, .NthOfType => recordStructure(node, .forward),
        .LastOfType, .NthLastChild, .NthLastOfType => recordStructure(node, .backward),
        .OnlyOfType => {
            recordStructure(node, .forward);
            recordStructure(node, .backward);
        },
        .Empty => recordStructure(node, .empty),
        .Has => |list| recordHas(node, list, reads.non_subject != 0),
        else => {},
    }
}

/// A style match evaluated `node`'s :has(`list`): `node` is a :has()
/// anchor, and, for an argument that starts with `+` or `~`, its parent's
/// children's earlier siblings are where a change looks for anchors (Blink's
/// SelectorChecker::CheckPseudoHas: SetAffectedBySubjectHas or
/// SetAffectedByNonSubjectHas on the anchor, SiblingsAffectedByHas flags on
/// the siblings; WebKit's affectedByHasWith*SiblingRelationship on the
/// parent). A shadow root's children's parent flag is kept on its host. An
/// element with no style state records nothing: the invalidation's walk
/// (invalidation.walkHasAnchors) passes over it - one whose state could not
/// be made here caches no style either, and its parent, styled before it,
/// has a state to take the sibling flag.
noinline fn recordHas(node: *NodeBase, list: *const SelectorList, non_subject: bool) void {
    if (node.node_type != ELEMENT_NODE) return;
    const element = instanceOf(node) orelse return;
    const state = element_style.of(element) orelse return;
    if (non_subject) state.structure.has_non_subject_anchor = true else state.structure.has_anchor = true;
    for (list.selectors) |*relative| switch (relative.initial_combinator orelse .Descendant) {
        .NextSibling, .SubsequentSibling => {
            const parent = node.parent_node orelse return;
            const holder = if (parent.node_type == ELEMENT_NODE) parent else if (isShadowRoot(parent)) hostOf(parent) orelse return else return;
            const holder_element = instanceOf(holder) orelse return;
            const holder_state = element_style.of(holder_element) orelse return;
            holder_state.structure.sibling_has_anchors = true;
            return;
        },
        .Descendant, .Child => {},
    };
}

/// A featureless shadow host's :host:has() (matchesHostHas), whose
/// arguments read the host's shadow tree: the host is its anchor - taken as
/// both kinds, as the compound's position is not followed here.
noinline fn recordHostHas(host: *NodeBase) void {
    if (host.node_type != ELEMENT_NODE) return;
    const element = instanceOf(host) orelse return;
    const state = element_style.of(element) orelse return;
    state.structure.has_anchor = true;
    state.structure.has_non_subject_anchor = true;
}

/// A style match's sibling combinator from `subject` (`matchCombinators`).
noinline fn recordAdjacent(subject: Subject, combinator: Combinator) void {
    if (subject.featureless) return;
    switch (combinator) {
        .NextSibling => recordStructure(subject.node, .direct_adjacent),
        .SubsequentSibling => recordStructure(subject.node, .indirect_adjacent),
        .Child, .Descendant => {},
    }
}

/// A read of the tree's structure by a style match (element_style.
/// ElementStyle.Structure).
const StructureRead = enum { first_child, last_child, forward, backward, direct_adjacent, indirect_adjacent, empty };

/// Record on `node`'s parent - or, for :empty, on `node` - that a style
/// match read its children's structure, as Blink's SelectorChecker sets its
/// dynamic restyle flags during style matching only (a query passes no
/// StateReads, and records nothing). A parent with no style state gets one;
/// when none can be made the flag is lost, and the child-list invalidation
/// leaves every change under an element with no style state to the whole
/// document (invalidation.childListChanged).
noinline fn recordStructure(node: *NodeBase, read: StructureRead) void {
    const target = if (read == .empty) node else node.parent_node orelse return;
    // A Document's or a shadow root's children: the invalidation never
    // handles changes there.
    if (target.node_type != ELEMENT_NODE) return;
    const element = instanceOf(target) orelse return;
    const state = element_style.of(element) orelse return;
    switch (read) {
        .first_child => state.structure.first_child = true,
        .last_child => state.structure.last_child = true,
        .forward => state.structure.forward = true,
        .backward => state.structure.backward = true,
        .direct_adjacent => state.structure.direct_adjacent = true,
        .indirect_adjacent => state.structure.indirect_adjacent = true,
        .empty => state.structure.empty = true,
    }
}

/// Matching a style rule's selectors against one element (Selectors 4 17.3
/// "match a selector against an element", with no scoping root: `:scope`
/// is the root element, as for a style sheet's rules).
pub const StyleMatcher = struct {
    matcher: Matcher,

    /// For `element`, in the tree it is in - its document, or the shadow
    /// tree it is in (whose host is featureless to it, CSS Scoping 3.1.1).
    /// `has_cache`: the read's :has() results (`HasCache.forRead`), null
    /// outside a style update or a reader scope.
    pub fn init(element: *runtime.Instance, reads: *StateReads, has_cache: ?*HasCache) ?StyleMatcher {
        const node = instance_bridge.getNodeBase(element) orelse return null;
        var root = node;
        while (root.parent_node) |parent| root = parent;
        const root_instance = instanceOf(root) orelse return null;
        var matcher = Matcher.init(root, root_instance);
        matcher.state_reads = reads;
        matcher.has_cache = has_cache;
        return .{ .matcher = matcher };
    }

    /// For the shadow host `host`, matched against the rules of its shadow
    /// root `shadow`'s style sheets: seen from inside, the host is
    /// featureless (CSS Scoping 3.1.1) - only :host, :host() and the logical
    /// combinations of them match it - and nothing is above it.
    pub fn initForHost(host: *runtime.Instance, shadow: *runtime.Instance, reads: *StateReads, has_cache: ?*HasCache) ?StyleMatcher {
        _ = instance_bridge.getNodeBase(host) orelse return null;
        const shadow_node = instance_bridge.getNodeBase(shadow) orelse return null;
        var matcher = Matcher.init(shadow_node, shadow);
        matcher.state_reads = reads;
        matcher.has_cache = has_cache;
        return .{ .matcher = matcher };
    }

    /// Whether `complex`, a rule of the host's shadow tree (`initForHost`),
    /// matches the host `host` itself.
    /// `inline`: the style engine's rule loop and its scoped-rule path
    /// (engine.zig scopedProximity) both call it, and the second call site
    /// cost it LLVM's inlining into the loop: lane quick2's cost window
    /// measured +1.5-4.4% instructions per style resolution (style1 benches;
    /// a sample profile showed StyleMatcher.matches out of line). Forced
    /// inline, with the scoped path noinline: +0.2-2.0%.
    pub inline fn matchesHost(self: *StyleMatcher, host: *runtime.Instance, complex: *const ComplexSelector, pseudo: ?[]const u8) bool {
        const node = instance_bridge.getNodeBase(host) orelse return false;
        if (complex.compound.hasPseudoElement() != (pseudo != null)) return false;
        self.matcher.pseudo_target = pseudo;
        defer self.matcher.pseudo_target = null;
        return self.matcher.matchesComplex(.{ .node = node, .featureless = true }, complex);
    }

    /// Whether `complex`, a rule of the shadow tree `slot` is in (the
    /// matcher is `init(slot)`), matches `element` - or its `pseudo` - as
    /// ::slotted() (CSS Scoping 3.2.2): `element` is assigned, after
    /// flattening, to `slot`. In the subject compound, the simple selectors
    /// before ::slotted() and the combinators to its left match the slot in
    /// its tree; its argument and what follows it match `element`.
    /// `inline`: as matchesHost.
    pub inline fn matchesSlotted(self: *StyleMatcher, element: *runtime.Instance, slot: *runtime.Instance, complex: *const ComplexSelector, pseudo: ?[]const u8) bool {
        const node = instance_bridge.getNodeBase(element) orelse return false;
        const slot_node = instance_bridge.getNodeBase(slot) orelse return false;
        return self.matchesAround(node, slot_node, complex, "slotted", pseudo, &.{});
    }

    /// Whether `complex`, a rule of the tree `host` is in (the matcher is
    /// `init(host)`), matches `element` - or its `pseudo` - as ::part() (CSS
    /// Shadow Parts 4.1): `element` is in `host`'s shadow tree and its part
    /// names include every name ::part() lists. The simple selectors before
    /// ::part() and the combinators match the host; what follows ::part()
    /// matches `element`. `exposed` includes names forwarded by exportparts.
    /// `inline`: as matchesHost.
    pub inline fn matchesPart(self: *StyleMatcher, element: *runtime.Instance, host: *runtime.Instance, complex: *const ComplexSelector, pseudo: ?[]const u8, exposed: []const []const u8) bool {
        const node = instance_bridge.getNodeBase(element) orelse return false;
        const host_node = instance_bridge.getNodeBase(host) orelse return false;
        return self.matchesAround(node, host_node, complex, "part", pseudo, exposed);
    }

    /// ::slotted() and ::part(): the subject compound split at the
    /// pseudo-element named `name` - its left part matched against `outer`
    /// (the slot, the host) and its argument, part names and right part
    /// against `element` - then the combinators from `outer`.
    fn matchesAround(self: *StyleMatcher, element: *NodeBase, outer: *NodeBase, complex: *const ComplexSelector, name: []const u8, pseudo: ?[]const u8, exposed: []const []const u8) bool {
        if (element.node_type != ELEMENT_NODE or outer.node_type != ELEMENT_NODE) return false;
        const simples = complex.compound.simple_selectors;
        const at = for (simples, 0..) |*simple, i| {
            if (simple.* == .PseudoElement and std.mem.eql(u8, simple.PseudoElement.name, name)) break i;
        } else return false;
        const outer_data = dataOf(outer) orelse return false;
        for (simples[0..at]) |*simple| {
            if (!self.matcher.matchesSimple(outer, outer_data, simple)) return false;
        }
        // The pseudo-element's own condition, then the rest of the compound,
        // matched against `element` in its own tree.
        const root = rootOf(element);
        const root_instance = instanceOf(root) orelse return false;
        var inner = Matcher.init(root, root_instance);
        inner.state_reads = self.matcher.state_reads;
        inner.has_cache = self.matcher.has_cache;
        const data = dataOf(element) orelse return false;
        const own = &simples[at].PseudoElement;
        if (own.argument) |list| if (!inner.matchesList(.{ .node = element }, list)) return false;
        if (own.part_names.len != 0 and !hasPartNames(exposed, own.part_names)) return false;
        // A sub-pseudo-element (::slotted(x)::before) is what `pseudo` asks
        // for, exactly when one is asked for.
        var sub: ?[]const u8 = null;
        for (simples[at + 1 ..]) |*simple| switch (simple.*) {
            .PseudoElement => |p| sub = p.name,
            else => if (!inner.matchesSimple(element, data, simple)) return false,
        };
        if ((sub == null) != (pseudo == null)) return false;
        if (sub) |own_sub| if (!std.ascii.eqlIgnoreCase(own_sub, pseudo.?)) return false;
        if (complex.combinators.len == 0) return true;
        return self.matcher.matchCombinators(complex, 0, .{ .node = outer }) == .matched;
    }

    /// Whether `complex` matches `element` - or, with `pseudo`, that
    /// pseudo-element of it: the subject compound must name the
    /// pseudo-element exactly when one is asked for.
    /// `inline`: as matchesHost.
    pub inline fn matches(self: *StyleMatcher, element: *runtime.Instance, complex: *const ComplexSelector, pseudo: ?[]const u8) bool {
        const node = instance_bridge.getNodeBase(element) orelse return false;
        if (node.node_type != ELEMENT_NODE) return false;
        if (complex.compound.hasPseudoElement() != (pseudo != null)) return false;
        self.matcher.pseudo_target = pseudo;
        defer self.matcher.pseudo_target = null;
        return self.matcher.matchesComplex(.{ .node = node }, complex);
    }

    // ------------------------------------------------------------------
    // Scoped style rules (CSS Cascade 6 3.5)
    // ------------------------------------------------------------------

    /// A scoping root (Cascade 6 3.5.4): an element; the featureless
    /// shadow host, when an @scope's start matches it (`:host`) or it is a
    /// shadow tree's implicit scope; or a document, the implicit scope of a
    /// sheet with no owner element in the document's tree.
    pub const ScopeRoot = struct {
        node: *NodeBase,
        featureless: bool = false,
    };

    /// One scope an @scope rule makes that a subject is in: its root, and
    /// the subject's scope proximity to it - "generational ... hops between
    /// the scoping root and the scoped style rule subject" (3.1).
    pub const Activation = struct {
        root: ScopeRoot,
        proximity: u16,
    };

    /// What `enterScope` replaced.
    pub const SavedScope = struct { scope: *NodeBase, scoped: bool };

    /// Match with `root` as the scoping root (3.5.1: :scope matches it, &
    /// is :where(:scope)) until `leaveScope`.
    pub fn enterScope(self: *StyleMatcher, root: ScopeRoot) SavedScope {
        const saved: SavedScope = .{ .scope = self.matcher.scope, .scoped = self.matcher.scoped };
        self.matcher.scope = root.node;
        self.matcher.scoped = true;
        return saved;
    }

    pub fn leaveScope(self: *StyleMatcher, saved: SavedScope) void {
        self.matcher.scope = saved.scope;
        self.matcher.scoped = saved.scoped;
    }

    /// The subject `matchesHost` matches: the featureless host.
    pub fn hostSubject(host: *runtime.Instance) ?ScopeRoot {
        const node = instance_bridge.getNodeBase(host) orelse return null;
        return .{ .node = node, .featureless = true };
    }

    /// The subject `matches` matches.
    pub fn elementSubject(element: *runtime.Instance) ?ScopeRoot {
        const node = instance_bridge.getNodeBase(element) orelse return null;
        return .{ .node = node };
    }

    /// Cascade 6 3.5.4 "Identifying Scoping Roots and Limits", for one
    /// subject: append to `out`, nearest root first, each scope of an
    /// @scope rule that `subject` is in. A root is an inclusive ancestor of
    /// `subject` (through a shadow tree's featureless host) that matches
    /// `start` - with `:scope` and `&` in it meaning a root of `outer`, the
    /// enclosing @scope rule's scopes the root is in (3.5.5), or the top
    /// level's with no `outer` - or, with no `start`, is `implicit` (in an
    /// outer scope, when there is one). The subject is in the scope unless
    /// an element from it up to the root matches `end` with that root as
    /// :scope.
    pub fn scopeActivations(
        self: *StyleMatcher,
        subject: ScopeRoot,
        start: ?*const SelectorList,
        end: ?*const SelectorList,
        implicit: ?ScopeRoot,
        outer: ?[]const Activation,
        out: *std.ArrayList(Activation),
        allocator: std.mem.Allocator,
    ) error{OutOfMemory}!void {
        var chain_buffer: [64 * @sizeOf(Subject)]u8 align(@alignOf(Subject)) = undefined;
        var chain_memory: std.heap.BufferFirstAllocator = .init(&chain_buffer, allocator);
        const chain_allocator = chain_memory.allocator();
        var chain: std.ArrayList(Subject) = .empty;
        defer chain.deinit(chain_allocator);
        // The subject's inclusive ancestors, as combinators see them, then
        // the document above its document element (an implicit root only).
        var current: ?Subject = .{ .node = subject.node, .featureless = subject.featureless };
        while (current) |c| {
            if (chain.items.len == std.math.maxInt(u16)) break;
            try chain.append(chain_allocator, c);
            current = self.matcher.parentElement(c);
            if (current == null and !c.featureless) {
                if (c.node.parent_node) |p| if (p.node_type == DOCUMENT_NODE) {
                    current = .{ .node = p, .featureless = true };
                };
            }
        }
        for (chain.items, 0..) |candidate, distance| {
            const is_document = candidate.node.node_type == DOCUMENT_NODE;
            const is_root = if (start) |list| blk: {
                if (is_document) break :blk false;
                const outers = outer orelse break :blk self.matcher.matchesList(candidate, list);
                for (outers) |o| {
                    // The candidate must be in that outer scope: an
                    // inclusive descendant of its root.
                    if (o.proximity < distance) continue;
                    const saved = self.enterScope(o.root);
                    defer self.leaveScope(saved);
                    if (self.matcher.matchesList(candidate, list)) break :blk true;
                }
                break :blk false;
            } else if (implicit) |root| blk: {
                if (root.node != candidate.node) break :blk false;
                // An implicit scope inside another @scope is constrained by
                // it too (3.5.5): its root must be in one of the outer scopes.
                const outers = outer orelse break :blk true;
                for (outers) |o| if (o.proximity >= distance) break :blk true;
                break :blk false;
            } else false;
            if (!is_root) continue;
            if (end) |limits| {
                // The scoping limits: the root's descendants that match
                // <scope-end> (3.5.4) - and the root itself, as all three
                // browsers have it: `@scope (.a) to (:scope)` scopes nothing
                // (scope-evaluation.html "Scope with no elements", Chrome
                // 26/26, Firefox 26/26, Safari 24/26 at wpt.fyi 2358bd4835;
                // scope-nesting.html `to (.b&)`, scope-hover.html
                // `to (:scope:hover)` all pass in the three). Golden rule 2.
                const saved = self.enterScope(.{ .node = candidate.node, .featureless = candidate.featureless });
                defer self.leaveScope(saved);
                const limited = for (chain.items[0 .. distance + 1]) |below| {
                    if (self.matcher.matchesList(below, limits)) break true;
                } else false;
                if (limited) continue;
            }
            try out.append(allocator, .{
                .root = .{ .node = candidate.node, .featureless = candidate.featureless },
                .proximity = @intCast(distance),
            });
        }
    }
};

/// CSS Shadow Parts 4.1: the exposed set holds every selector name.
/// The engine supplies the set for this host; all other matching stays here.
fn hasPartNames(exposed: []const []const u8, names: []const []const u8) bool {
    for (names) |wanted| {
        const found = for (exposed) |name| {
            if (std.mem.eql(u8, name, wanted)) break true;
        } else false;
        if (!found) return false;
    }
    return true;
}

/// The root of `node`'s tree.
fn rootOf(node: *NodeBase) *NodeBase {
    var root = node;
    while (root.parent_node) |parent| root = parent;
    return root;
}

/// HTML 4.10.7 / 15.5.16: an HTML select renders as a list box when it has
/// the `multiple` attribute or a display size above 1, and as a drop-down
/// box otherwise (Blink HTMLSelectElement::UsesMenuList). The display size
/// is the size attribute's non-negative integer, 1 when it does not parse.
pub const SelectKind = enum { none, drop_down, list_box };

pub fn selectKindOf(data: ElementData) SelectKind {
    if (!std.mem.eql(u8, data.localName(), "select") or !isHtml(data)) return .none;
    if (data.findAttribute(null, "multiple") != null) return .list_box;
    if (data.findAttribute(null, "size")) |size| {
        const n = std.fmt.parseInt(u32, std.mem.trim(u8, size.value, " \t\n\r\x0c"), 10) catch 0;
        if (n > 1) return .list_box;
    }
    return .drop_down;
}

/// Selectors 4 17.1 "parse a selector"; failure is DOM's SyntaxError.
pub fn parse(allocator: std.mem.Allocator, selectors: []const u8) Error!SelectorList {
    return selector.parse(allocator, selectors) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => error.SyntaxError,
    };
}

// ============================================================================
// Tree walking
// ============================================================================

/// One query's attribute operands (lane qperf1, GitHub #553): for an
/// attribute selector in no namespace, the attribute name id each of its two
/// names has in the query's Browser (attribute_names.find) - the name as
/// written, and the lowercase one an HTML element in an HTML document
/// compares - and, for an exact value, the value's id (attribute_values
/// Table.find). Looked up when the query first meets the selector, with no
/// record made and no reference taken: matching runs no script, so no
/// attribute of the Browser changes while the query runs, and a name or a
/// value no record has is no attribute's. An element's attributes are then
/// compared as ids, where each entry's name was decoded and compared as
/// bytes - a third of `querySelector('[data-testid="card-37"]')`'s
/// instructions. Blink compares an attribute's QualifiedName and its
/// AtomicString value the same way, by pointer (selector_query.cc
/// MatchCompound, attribute_item.Matches and AttributeValueMatchesExact);
/// WebKit's compiled checker compares the same pointers; Gecko compares its
/// atoms (dom_apis.rs query_selector_single_query, attr_matches).
///
/// Per query, on the stack: nothing outlives it, and the selector - which
/// may be the document's cached one - is not written.
const AttributeOperands = struct {
    /// The Browser of the query's scope: an element of another Browser (none
    /// in one tree) is matched by bytes.
    scope: *runtime.BrowserScope,
    len: usize = 0,
    entries: [capacity]Entry = undefined,

    /// A selector with more attribute selectors than this matches the rest
    /// by bytes. Small: in ReleaseSafe the table is filled on every query,
    /// matches() and closest() included.
    const capacity = 8;

    const Entry = struct {
        selector: *const AttributeSelector,
        /// [0]: the name as written; [1]: its ASCII lowercase. Null when no
        /// attribute of the Browser has that name.
        names: [2]?attribute_names.NameId,
        /// An exact value's id; null when no attribute of the Browser has
        /// that value. Read only when `exact`.
        value: ?attribute_values.ValueId,
        exact: bool,
    };

    /// `attribute`'s operands in `scope`, looked up on first use; null when
    /// the element is another Browser's or the table is full.
    fn of(self: *AttributeOperands, attribute: *const AttributeSelector, scope: *runtime.BrowserScope) ?*const Entry {
        if (scope != self.scope) return null;
        for (self.entries[0..self.len]) |*entry| {
            if (entry.selector == attribute) return entry;
        }
        if (self.len == capacity) return null;
        const written = attribute_names.find(self.scope, null, null, attribute.name);
        const lower = if (attribute.lower_name.ptr == attribute.name.ptr) written else attribute_names.find(self.scope, null, null, attribute.lower_name);
        const value: ?attribute_values.ValueId = switch (attribute.matcher) {
            .Exact => |m| if (m.value.len == 0)
                .empty
            else if (attribute_values.tableOf(self.scope)) |table| table.find(m.value) else null,
            else => null,
        };
        self.entries[self.len] = .{ .selector = attribute, .names = .{ written, lower }, .value = value, .exact = attribute.matcher == .Exact };
        self.len += 1;
        return &self.entries[self.len - 1];
    }
};

/// The element descendants of a root, in tree order (not into shadow trees
/// or template contents, which are not children).
const Walk = struct {
    root: *NodeBase,
    current: ?*NodeBase,

    fn init(root: *NodeBase) Walk {
        return .{ .root = root, .current = root };
    }

    fn next(self: *Walk) ?*NodeBase {
        while (true) {
            const node = self.current orelse return null;
            self.current = following(node, self.root);
            const candidate = self.current orelse return null;
            if (candidate.node_type == ELEMENT_NODE) return candidate;
        }
    }
};

/// The node after `node` in tree order within `root`'s inclusive
/// descendants, or null.
fn following(node: *NodeBase, root: *NodeBase) ?*NodeBase {
    if (node.firstChild()) |child| return child;
    var current = node;
    while (current != root) {
        if (current.next_sibling) |sibling| return sibling;
        current = current.parent_node orelse return null;
    }
    return null;
}

/// Whether `pseudo` selects the pseudo-element the style engine resolves,
/// `wanted`: its lowercase name, and for a named pseudo-element the name it
/// is for in parentheses - "view-transition-group(root)", "highlight(foo)";
/// "view-transition-group()" is the `*` of getComputedStyle's argument, so
/// an escaped `\*`, the ordinary name "*", stays apart from it (View
/// Transitions 1 §5.2.1, css-view-transitions/pseudo-get-computed-style-
/// escaped-star.html: Chrome and Firefox). `originating` is the element
/// whose pseudo-element it is.
pub fn pseudoTargetMatches(wanted: []const u8, pseudo: *const selector.PseudoElementSelector, originating: *NodeBase) bool {
    const open = std.mem.indexOfScalar(u8, wanted, '(');
    const wanted_name = if (open) |i| wanted[0..i] else wanted;
    if (!std.ascii.eqlIgnoreCase(wanted_name, pseudo.name)) return false;
    const named = pseudo.isNamedViewTransition() or std.mem.eql(u8, pseudo.name, "highlight");
    if (!named) return true;
    // A named pseudo-element is always resolved for a name.
    const i = open orelse return false;
    if (wanted.len < i + 2 or wanted[wanted.len - 1] != ')') return false;
    const argument = wanted[i + 1 .. wanted.len - 1];
    // View Transitions 1 §5.2.1: `*` matches every name, a <custom-ident>
    // that name only; a highlight's name is always one.
    if (pseudo.name_argument) |name| if (!std.mem.eql(u8, name, argument)) return false;
    // View Transitions 2 §10.4: the captured element's class list contains
    // every class - a list that exists only during a view transition.
    if (pseudo.class_arguments.len != 0) {
        const element = instanceOf(originating) orelse return false;
        if (argument.len == 0) return false;
        return @import("style/hooks.zig").viewTransitionClasses(element, argument, pseudo.class_arguments);
    }
    return true;
}

fn instanceOf(node: *NodeBase) ?*runtime.Instance {
    return node.registeredInstance();
}

fn dataOf(node: *NodeBase) ?ElementData {
    return element_data.of(instanceOf(node) orelse return null);
}

/// Selectors 4 3.2.1: whether a featureless element (the shadow host seen
/// from inside its shadow tree, a scoping root document) is allowed to match
/// `compound` - all its simple selectors are, and at least one of them can
/// match it by itself:
/// - :host, :host() and :scope ("simple selectors it is explicitly defined
///   to match");
/// - :is(), :where() and :not() "if their argument selector is allowed to
///   match it", a list being allowed when one of its complex selectors' subject
///   compounds is;
/// - :has() "if and only if the compound selector it's part of contains at
///   least one other simple selector that's allowed to match it";
/// - a pseudo-element, which originates from the rest of the compound: alone,
///   from an implied universal selector, which never matches a featureless
///   element (`::before` is not the host's, `:host::before` is).
/// A default namespace (the parser's implicit NamespaceURI) does not prevent
/// a compound of only :host, :host() and :scope from matching; any other
/// compound carries the implied universal selector it stands for, and does
/// not match. Deviation from 3.2.1's "the default namespace does not prevent
/// the match": Chrome, Firefox and Safari all refuse `:is(:host)` and
/// `:where(:host)` under a default namespace, the host's own or a foreign
/// one, and accept `:host` and `:host:host` (css/selectors/
/// featureless-007.html, wpt.fyi aligned run 2358bd4835) - golden rule 2.
fn featurelessAllows(compound: *const CompoundSelector) bool {
    var allowed = false;
    var namespaced = false;
    var host_only = true;
    for (compound.simple_selectors) |*simple| switch (simple.*) {
        .NamespaceURI => namespaced = true,
        .PseudoElement => {},
        .PseudoClass => |pseudo| switch (pseudo.kind) {
            .Host, .Scope => allowed = true,
            .Is, .Where, .Not => |list| {
                if (!featurelessAllowsList(list)) return false;
                allowed = true;
                host_only = false;
            },
            // Allowed beside another allowed simple selector (`allowed`),
            // wherever it sits in the compound. featureless-006's
            // `:not(:has(.nope):host)` fails in all three browsers: Firefox
            // has no :has() on the host, Safari no :not() on it, and Chrome,
            // the only one with both, seems to need :has() after :host.
            // Golden rule 2's mechanism-by-mechanism step finds no majority
            // for the order, so the spec decides.
            .Has => host_only = false,
            else => return false,
        },
        else => return false,
    };
    if (namespaced and !host_only) return false;
    return allowed;
}

/// A selector list is allowed to match a featureless element when one of its
/// complex selectors is - that is, its subject compound (Selectors 4 3.2.1).
fn featurelessAllowsList(list: *const SelectorList) bool {
    for (list.selectors) |*complex| {
        if (featurelessAllows(&complex.compound)) return true;
    }
    return false;
}

fn isShadowRoot(node: *NodeBase) bool {
    if (node.node_type != DOCUMENT_FRAGMENT_NODE) return false;
    const instance = instanceOf(node) orelse return false;
    return instance.vtable == &interfaces.ShadowRoot.vtable;
}

/// A shadow root's host, as a tree node; null when the host is gone.
fn hostOf(shadow: *NodeBase) ?*NodeBase {
    const instance = instanceOf(shadow) orelse return null;
    const host = interfaces.ShadowRoot.get_host(instance) catch return null;
    return instance_bridge.getNodeBase(host);
}

fn previousElementSibling(node: *NodeBase) ?*NodeBase {
    var sibling = node.previousSibling();
    while (sibling) |s| : (sibling = s.previousSibling()) {
        if (s.node_type == ELEMENT_NODE) return s;
    }
    return null;
}

fn nextElementSibling(node: *NodeBase) ?*NodeBase {
    var sibling = node.next_sibling;
    while (sibling) |s| : (sibling = s.next_sibling) {
        if (s.node_type == ELEMENT_NODE) return s;
    }
    return null;
}

/// Whether the element is in the HTML namespace: its name record's
/// namespace (element_name.namespaceOf), one byte compared where the URI's
/// 28 were on every element a cased type or attribute selector met.
inline fn isHtml(data: ElementData) bool {
    return data.name.isHtml();
}

fn namespaceIs(data: ElementData, ns: []const u8) bool {
    const own = data.namespaceSlice() orelse return false;
    return std.mem.eql(u8, own, ns);
}

/// Two elements have the same expanded name: local name and namespace
/// (Selectors 4 13.4 "same type"). Their name records' `matches` (Blink's
/// QualifiedName::Matches): one pointer compare for two elements of a
/// known name (lane nd2 N2).
fn sameType(a: ElementData, b: ElementData) bool {
    return a.name.matches(b.name);
}

// ============================================================================
// Matching
// ============================================================================

/// What a selector is matched against: an element, or - in a shadow tree -
/// the shadow host seen from inside, which is featureless (Selectors 4
/// 3.2.1): only :host and :host() match it.
const Subject = struct {
    node: *NodeBase,
    featureless: bool = false,
};

/// Stylo's SelectorMatchingResult: how far a failed match tells the
/// combinator loops above it to back off.
const Result = enum {
    matched,
    not_matched_restart_from_closest_later_sibling,
    not_matched_restart_from_closest_descendant,
    not_matched_globally,
};

/// One query's matching state: its scoping root and what it decides once
/// for the whole tree (every candidate shares the scope's node document).
const Matcher = struct {
    /// The scoping root (DOM: the node querySelector was called on, or the
    /// element of matches() and closest()).
    scope: *NodeBase,
    /// The node document, and whether it is an HTML document (HTML 4.16.2)
    /// in quirks mode (Selectors 4 6.6/6.7: IDs and classes match ASCII
    /// case-insensitively in quirks mode).
    document: ?*runtime.Instance,
    html_document: bool,
    quirks: bool,
    /// The shadow root whose tree the selector is matched in, and its host.
    shadow_root: ?*NodeBase = null,
    shadow_host: ?*NodeBase = null,
    /// :has(): the element relative selectors are anchored at - the
    /// featureless shadow host itself for a `:host:has()` (`anchor_featureless`).
    anchor: ?*NodeBase = null,
    anchor_featureless: bool = false,
    /// The query's child indices (querySelector and querySelectorAll; null
    /// for matches() and closest(), which look at one element).
    nth_cache: ?*NthIndexCache = null,
    /// The query's attribute operands (`AttributeOperands`; null for the
    /// style engine's matching and the general paths): attribute selectors
    /// in no namespace match by name and value ids.
    attribute_operands: ?*AttributeOperands = null,
    /// The style engine's matching (`StyleMatcher`): the pseudo-element the
    /// subject compound must name - null for the element itself - and where
    /// the per-element dynamic state a match read is recorded.
    pseudo_target: ?[]const u8 = null,
    state_reads: ?*StateReads = null,
    /// The style matching's :has() results while a style update or a
    /// reader scope is open (`HasCache`; null for every DOM query).
    has_cache: ?*HasCache = null,
    /// Matching a scoped style rule (Cascade 6 3.5, StyleMatcher.enterScope):
    /// `scope` is the scoping root - an element, a featureless shadow host or
    /// a document - and :scope matches that node and nothing else (no root
    /// element stands in for a document); a document root is the
    /// featureless parent of its document element.
    scoped: bool = false,
    /// A DOM query (querySelector, querySelectorAll, matches, closest): class
    /// checks compare ids and fill the compiled selector's class operands
    /// (`hasClass`). The style engine's matching - whose rules' selectors no
    /// query cache owns, the process-wide UA sheet's among them - compares
    /// the element's tokens with the table's record of the name, and writes
    /// nothing to the selector (`hasClassToken`).
    class_ids: bool = false,

    fn init(scope: *NodeBase, scope_instance: *runtime.Instance) Matcher {
        const document: ?*runtime.Instance = if (scope.node_type == DOCUMENT_NODE)
            scope_instance
        else
            interfaces.Node.get_ownerDocument(scope_instance) catch null;
        var matcher = Matcher{
            .scope = scope,
            .document = document,
            .html_document = if (document) |doc| document_internals.getDocumentType(doc) == .html else false,
            .quirks = if (document) |doc| document_internals.getMode(doc) == .quirks else false,
        };
        var root = scope;
        while (root.parent_node) |parent| root = parent;
        if (isShadowRoot(root)) {
            matcher.shadow_root = root;
            matcher.shadow_host = hostOf(root);
        }
        return matcher;
    }

    /// `init`, for a DOM query's matching (`class_ids`).
    fn initForQuery(scope: *NodeBase, scope_instance: *runtime.Instance) Matcher {
        var matcher = init(scope, scope_instance);
        matcher.class_ids = true;
        return matcher;
    }

    /// querySelector's candidates are the scope's descendants. A selector of
    /// one simple selector takes a fast path that answers exactly as the full
    /// matcher would, without its per-element machinery.
    fn matchesForQuery(self: *const Matcher, node: *NodeBase, list: *const SelectorList, fast: FastPath) bool {
        return switch (fast) {
            .none => self.matchesList(.{ .node = node }, list),
            // The subject filter rejects most elements: inline, with the
            // element's data read once for it and the subject compound.
            .filtered => |filter| if (dataOf(node)) |data| self.passesFilter(data, filter) and
                self.matchesFiltered(node, &list.selectors[0], data) else false,
            .all => true,
            .tag => |tag| if (dataOf(node)) |data| self.matchesType(data, tag.name, tag.lower_name, .any) else false,
            .class => |name| if (dataOf(node)) |data| self.hasClass(data, name) else false,
            .id => |id| if (dataOf(node)) |data| self.idIs(data, id) else false,
            .attribute => |attribute| if (dataOf(node)) |data| self.matchesAttribute(data, attribute) else false,
        };
    }

    /// A one-selector list's subject compound starts with this type, class or
    /// ID selector: an element failing it fails the selector, so it is
    /// rejected without the full matcher (WebKit's SelectorDataList does the
    /// same with the rightmost compound).
    inline fn passesFilter(self: *const Matcher, data: ElementData, filter: SubjectFilter) bool {
        return switch (filter) {
            .tag => |tag| self.matchesType(data, tag.name, tag.lower_name, .any),
            .class => |name| self.hasClass(data, name),
            .id => |id| self.idIs(data, id),
        };
    }

    /// `.filtered`, once the subject filter passed: the one complex selector,
    /// with the element's data the filter read (`matchesComplex` read it
    /// again).
    fn matchesFiltered(self: *const Matcher, node: *NodeBase, complex: *const ComplexSelector, data: ElementData) bool {
        const subject: Subject = .{ .node = node };
        if (!self.matchesCompoundData(subject, &complex.compound, data)) return false;
        if (complex.combinators.len == 0 and !complex.is_relative) return true;
        return self.matchCombinators(complex, 0, subject) == .matched;
    }

    /// "Match a selector against an element": any complex selector of the
    /// list.
    fn matchesList(self: *const Matcher, subject: Subject, list: *const SelectorList) bool {
        for (list.selectors) |*complex| {
            if (self.matchesComplex(subject, complex)) return true;
        }
        return false;
    }

    fn matchesComplex(self: *const Matcher, subject: Subject, complex: *const ComplexSelector) bool {
        // The subject compound first: most elements fail it, and then no
        // combinator is walked.
        if (!self.matchesCompound(subject, &complex.compound)) return false;
        if (complex.combinators.len == 0 and !complex.is_relative) return true;
        return self.matchCombinators(complex, 0, subject) == .matched;
    }

    /// Selectors 4 17.3 "match a complex selector against an element", from
    /// the compound at `index` (0 is the subject, k the compound left of
    /// combinator k-1) against `subject`, then the combinators to its left.
    /// A relative selector's last step is its anchor (3.4).
    fn matchChain(self: *const Matcher, complex: *const ComplexSelector, index: usize, subject: Subject) Result {
        const compound = if (index == 0) &complex.compound else &complex.combinators[index - 1].compound;
        if (!(if (index == 0) self.matchesCompound(subject, compound) else self.matchesNonSubject(subject, compound))) return .not_matched_restart_from_closest_later_sibling;
        return self.matchCombinators(complex, index, subject);
    }

    /// `matchesCompound` for a compound left of a combinator: a :has() it
    /// evaluates makes a non-subject anchor (`StateReads.non_subject`).
    fn matchesNonSubject(self: *const Matcher, subject: Subject, compound: *const CompoundSelector) bool {
        const reads = self.state_reads orelse return self.matchesCompound(subject, compound);
        reads.non_subject += 1;
        defer reads.non_subject -= 1;
        return self.matchesCompound(subject, compound);
    }

    /// `matchesList` for a list matched against other elements than the
    /// one whose style is resolved through it (:nth-child(of S) against the
    /// siblings, :host(S) against the host from its shadow tree).
    fn matchesListNonSubject(self: *const Matcher, subject: Subject, list: *const SelectorList) bool {
        const reads = self.state_reads orelse return self.matchesList(subject, list);
        reads.non_subject += 1;
        defer reads.non_subject -= 1;
        return self.matchesList(subject, list);
    }

    /// The rest of matchChain, once the compound at `index` matched `subject`.
    fn matchCombinators(self: *const Matcher, complex: *const ComplexSelector, index: usize, subject: Subject) Result {
        if (index == complex.combinators.len) {
            if (!complex.is_relative) return .matched;
            return self.matchAnchor(complex.initial_combinator orelse .Descendant, subject);
        }
        const combinator = complex.combinators[index].combinator;
        // A style match through a sibling combinator reads the subject's
        // earlier siblings: its parent's children are affected by adjacent
        // rules (Blink's SelectorChecker: SetChildrenAffectedByDirect/
        // IndirectAdjacentRules). Here, once per subject, and out of line:
        // a query's loop keeps the code it had (tests/perf's
        // dom.query-selector-all).
        if (self.state_reads != null) recordAdjacent(subject, combinator);
        var candidate = self.relatedElement(combinator, subject) orelse return candidateNotFound(combinator);
        while (true) {
            const result = self.matchChain(complex, index + 1, candidate);
            switch (result) {
                .matched, .not_matched_globally => return result,
                else => {},
            }
            switch (combinator) {
                .NextSibling => return result,
                .Child => return .not_matched_restart_from_closest_descendant,
                .SubsequentSibling => if (result == .not_matched_restart_from_closest_descendant) return result,
                .Descendant => {},
            }
            candidate = self.relatedElement(combinator, candidate) orelse return candidateNotFound(combinator);
        }
    }

    /// A relative selector's leftmost compound matched `subject`: does the
    /// anchor relate to it by `combinator`? The anchor is one more compound,
    /// matched by identity, reached through the same loop.
    fn matchAnchor(self: *const Matcher, combinator: Combinator, subject: Subject) Result {
        const anchor = self.anchor orelse return .not_matched_globally;
        var candidate = self.relatedElement(combinator, subject) orelse return candidateNotFound(combinator);
        while (true) {
            if (candidate.node == anchor and candidate.featureless == self.anchor_featureless) return .matched;
            switch (combinator) {
                .NextSibling => return .not_matched_restart_from_closest_later_sibling,
                .Child => return .not_matched_restart_from_closest_descendant,
                .SubsequentSibling, .Descendant => {},
            }
            candidate = self.relatedElement(combinator, candidate) orelse return candidateNotFound(combinator);
        }
    }

    /// Stylo: no element to try is a global failure for an ancestor
    /// combinator, and sends a sibling combinator back to the closest
    /// descendant combinator.
    fn candidateNotFound(combinator: Combinator) Result {
        return switch (combinator) {
            .NextSibling, .SubsequentSibling => .not_matched_restart_from_closest_descendant,
            .Child, .Descendant => .not_matched_globally,
        };
    }

    /// The element `combinator` relates to `from` - for a combinator that
    /// tries several, called again on its last answer for the next one
    /// (descendant: the next ancestor; subsequent sibling: the next earlier
    /// sibling).
    fn relatedElement(self: *const Matcher, combinator: Combinator, from: Subject) ?Subject {
        return switch (combinator) {
            .Child, .Descendant => self.parentElement(from),
            .NextSibling, .SubsequentSibling => if (from.featureless) null else if (previousElementSibling(from.node)) |s| Subject{ .node = s } else null,
        };
    }

    /// The parent element for combinators: in the shadow tree being matched,
    /// a top-level element's parent is the featureless host (CSS Scoping
    /// 3.1.1), and nothing is above the host.
    fn parentElement(self: *const Matcher, from: Subject) ?Subject {
        if (from.featureless) return null;
        const parent = from.node.parent_node orelse return null;
        if (parent.node_type == ELEMENT_NODE) return .{ .node = parent };
        if (self.shadow_root) |root| if (parent == root) {
            if (self.shadow_host) |host| return .{ .node = host, .featureless = true };
        };
        // Cascade 6 3.5.4: a document that is a scoping root (an implicit
        // scope with no owner element) is above its document element, for
        // :scope alone (scope-implicit-constructed-document.html: `> html`
        // matches the root element, `:scope` no element).
        if (self.scoped and parent == self.scope and parent.node_type == DOCUMENT_NODE) return .{ .node = parent, .featureless = true };
        return null;
    }

    // ========================================================================
    // Compounds and simple selectors
    // ========================================================================

    fn matchesCompound(self: *const Matcher, subject: Subject, compound: *const CompoundSelector) bool {
        if (subject.featureless) return self.matchesFeaturelessCompound(subject, compound);
        // `*` alone matches every element, with no element data to read.
        if (compound.simple_selectors.len == 1 and compound.simple_selectors[0] == .Universal and
            compound.simple_selectors[0].Universal.namespace == .any) return true;
        const data = dataOf(subject.node) orelse return false;
        return self.matchesCompoundData(subject, compound, data);
    }

    /// `matchesCompound` for an element whose data the caller read. Inline:
    /// every compound of every complex selector comes through here, :has()'s
    /// and :is()'s included, and the call cost them 1-4% of their
    /// instructions.
    inline fn matchesCompoundData(self: *const Matcher, subject: Subject, compound: *const CompoundSelector, data: ElementData) bool {
        for (compound.simple_selectors) |*simple| {
            if (!self.matchesSimple(subject.node, data, simple)) return false;
        }
        // Quirks Mode 4.1: in quirks mode such a compound "must not match
        // elements that would not also match the :any-link selector".
        if (compound.active_hover_quirk and self.quirks) {
            const element = instanceOf(subject.node) orelse return false;
            return html_pseudo_classes.matches(element, .any_link);
        }
        return true;
    }

    /// Selectors 4 3.2.1: a compound matches a featureless element only if
    /// all its simple selectors are allowed to match it (`featurelessAllows`)
    /// and do - :host and :host(), :scope for its scoping root, the logical
    /// combinations of allowed selectors, and :has() beside one of those.
    fn matchesFeaturelessCompound(self: *const Matcher, subject: Subject, compound: *const CompoundSelector) bool {
        if (!featurelessAllows(compound)) return false;
        for (compound.simple_selectors) |*simple| {
            const kind = switch (simple.*) {
                // featurelessAllows decided whether the default namespace
                // prevents the match.
                .NamespaceURI => continue,
                // CSS Scoping 3.1.1: `:host::before` styles the host's
                // ::before - the pseudo-element the style engine resolves
                // (pseudo_target), as matchesSimple accepts it for an
                // ordinary subject. Chrome, Firefox and Safari apply it
                // (css/css-shadow/keyframes-006.html).
                .PseudoElement => |*pseudo| {
                    const wanted = self.pseudo_target orelse return false;
                    if (!pseudoTargetMatches(wanted, pseudo, subject.node)) return false;
                    continue;
                },
                .PseudoClass => |pseudo| pseudo.kind,
                else => return false,
            };
            const ok = switch (kind) {
                // A featureless document (a scoping root, parentElement) is
                // no shadow host.
                .Host => |argument| if (subject.node.node_type != ELEMENT_NODE) false else if (argument) |list| self.hostMatches(subject.node, list) else true,
                .Is, .Where => |list| self.matchesList(subject, list),
                // 3.2.1: "logical combination pseudo-classes, if their
                // argument selector is allowed to match it" -
                // featurelessAllows checked that, so `:not(:host(.nope))`
                // matches the host and `:not(.foo:host)` never does
                // (css/selectors/featureless-006.html: Chrome and Firefox).
                .Not => |list| !self.matchesList(subject, list),
                .Has => |list| blk: {
                    if (self.state_reads != null) recordHostHas(subject.node);
                    break :blk self.matchesHostHas(subject, list);
                },
                // Cascade 6 3.5.1: ":scope ... match[es] the @scope rule's
                // scoping root, including the featureless shadow host when
                // that host is the scoping root."
                .Scope => self.scoped and self.scope == subject.node,
                else => false,
            };
            if (!ok) return false;
        }
        return true;
    }

    /// CSS Shadow 1 3.1.1: "the shadow host also appears in its shadow tree,
    /// with the contents of the shadow tree treated as its children" - a
    /// `:host:has()` anchors its relative selectors at the featureless host
    /// and finds them in the host's shadow tree, where the host has no
    /// siblings (css/selectors/invalidation/host-has-shadow-tree-element-at-
    /// {subject,nonsubject}-position.html, featureless-006.html: Chrome and
    /// Safari).
    fn matchesHostHas(self: *const Matcher, subject: Subject, list: *const SelectorList) bool {
        const root = self.shadow_root orelse return false;
        if (self.shadow_host != subject.node) return false;
        if (self.hasCacheHere()) |cache| return self.matchesHasCached(cache, subject.node, root, list);
        return self.walkHostHasWith(root, subject.node, list, self.state_reads);
    }

    /// matchesHostHas's walk of the shadow tree `root` of `host`, its
    /// matches' reads recorded in `reads`. Inline, as walkHasWith.
    inline fn walkHostHasWith(self: *const Matcher, root: *NodeBase, host: *NodeBase, list: *const SelectorList, reads: ?*StateReads) bool {
        if (debug_checks) if (self.has_cache) |cache| {
            cache.evaluations += 1;
        };
        var anchored = self.*;
        anchored.state_reads = reads;
        anchored.anchor = host;
        anchored.anchor_featureless = true;
        for (list.selectors) |*relative| {
            switch (relative.initial_combinator orelse .Descendant) {
                .Descendant, .Child => {
                    var walk = Walk.init(root);
                    while (walk.next()) |candidate| {
                        if (anchored.matchesComplex(.{ .node = candidate }, relative)) return true;
                    }
                },
                .NextSibling, .SubsequentSibling => {},
            }
        }
        return false;
    }

    fn matchesSimple(self: *const Matcher, node: *NodeBase, data: ElementData, simple: *const SimpleSelector) bool {
        return switch (simple.*) {
            // CSSOM's unresolved AST never reaches matching: stylesheet
            // build resolves it; DOM parsing lowers & to :where(:scope).
            .Nesting => false,
            .Universal => |universal| universal.namespace == .any or data.namespaceSlice() == null,
            .Type => |type_selector| self.matchesType(data, type_selector.tag_name, type_selector.lower_name, type_selector.namespace),
            .Class => |*class| self.hasClass(data, class),
            .Id => |id| self.idIs(data, id.id),
            .Attribute => |*attribute| self.matchesAttribute(data, attribute),
            .NamespaceURI => |constraint| std.mem.eql(u8, data.namespaceSlice() orelse "", constraint.uri),
            .NamespacedAttribute => |attribute| self.matchesNamespacedAttribute(data, &attribute.attribute, attribute.uri),
            .PseudoClass => |*pseudo| self.matchesPseudoClassRead(node, data, pseudo.kind),
            // A pseudo-element is no element of the tree - except to the
            // style engine resolving that pseudo-element's style, for which
            // the compound's other simple selectors match its originating
            // element.
            .PseudoElement => |*pseudo| if (self.pseudo_target) |wanted| pseudoTargetMatches(wanted, pseudo, node) else false,
        };
    }

    /// HTML 4.16.2: an HTML element in an HTML document compares the type
    /// selector converted to ASCII lowercase; every other element its
    /// original case. Both are identical-to comparisons.
    fn matchesType(self: *const Matcher, data: ElementData, name: []const u8, lower_name: []const u8, namespace: selector.NamespaceConstraint) bool {
        if (namespace == .none and data.namespaceSlice() != null) return false;
        const local = data.localName();
        // A name written in lowercase is both forms: no namespace test.
        if (lower_name.ptr == name.ptr) return std.mem.eql(u8, local, name);
        const wanted = if (self.html_document and isHtml(data)) lower_name else name;
        return std.mem.eql(u8, local, wanted);
    }

    /// Selectors 4 6.6: one of the element's classes (its class attribute
    /// split on ASCII whitespace) is `name`.
    ///
    /// A DOM query (`class_ids`) reads the class value's token list and
    /// compares ids (lane nd2 batch 3): the element's class value is a record
    /// id whose flags say whether it is one token (then it is its own class:
    /// one compare, no table read), else its record's ClassNames hold its
    /// tokens' ids, split once per distinct value (Blink's
    /// ElementData::ClassNames().Contains(selector.Value()), a scan of the
    /// SpaceSplitString's vector). In quirks mode both sides are the ASCII
    /// lowercase (Blink's SetClassFoldingCase and SetValue(value,
    /// match_lower_case)). The style engine's matching reads the same tokens
    /// (`hasClassToken`, GitHub #315).
    fn hasClass(self: *const Matcher, data: ElementData, class: *const selector.ClassSelector) bool {
        if (!self.class_ids) return self.hasClassToken(data, class.class_name);
        const id = data.classId();
        if (id == .empty) return false;
        // A class value means its Browser made its values table.
        const table = attribute_values.classTable(data.scope) orelse return false;
        const operand = self.classOperand(table, class) orelse return self.hasClassBytes(data, class.class_name);
        const found = if (self.quirks) table.hasFoldedToken(id, operand) else table.hasToken(id, operand);
        return found catch self.hasClassBytes(data, class.class_name);
    }

    /// The class selector's name as an id of `table` - the compiled
    /// selector's cached one while it is valid (parser.ClassOperand: no
    /// record an operand named has been freed since), else read again - or
    /// null for a name kept as bytes (or no memory to read it).
    fn classOperand(self: *const Matcher, table: *attribute_values.Table, class: *const selector.ClassSelector) ?attribute_values.ValueId {
        // The cell is the compiled selector's own, written on this thread
        // only (the document's selector cache, or this query's parse).
        const cell: *selector.ClassOperand = @constCast(&class.operand);
        if (cell.table == @as(*const anyopaque, table) and cell.frees == table.operand_frees and cell.folded == self.quirks) {
            if (cell.bytes) return null;
            const cached: attribute_values.ValueId = @fromBackingInt(cell.id);
            return cached;
        }
        const id = table.operandOf(class.class_name, self.quirks) catch return null;
        // Read after operandOf, whose release may have freed other records.
        cell.* = .{
            .table = table,
            .frees = table.operand_frees,
            .id = if (id) |i| @backingInt(i) else 0,
            .folded = self.quirks,
            .bytes = id == null,
        };
        return id;
    }

    /// The style engine's class check (GitHub #315): the element's class
    /// value's tokens, as a DOM query's (`hasClass`), compared with the
    /// table's record of `name` - found, never interned, and written to no
    /// selector. A style rule's compiled selector may be the process-wide UA
    /// sheet's, which every Browser's thread reads (ua_sheet.zig), so its
    /// class operand cell, a weak per-table cache for the query matcher
    /// (selector.ClassOperand), stays the query matcher's; and interning
    /// each rule's name would park a record for every class of every sheet,
    /// whose churn frees records the cells name. A name with no record is
    /// no element's token: an element's tokens are counted records while
    /// its value's token list lives, which is made before the look-up. Blink
    /// compares the element's SpaceSplitString atoms with the selector's
    /// (SelectorChecker::CheckOne, kClass: ClassNames().Contains(selector.
    /// Value()); core/css/selector_checker.cc, core/dom/space_split_string.h,
    /// Chromium 157.0.8103.51, read for the design). Before, every class
    /// selector the style matcher tried scanned the element's whole class
    /// attribute (`hasClassBytes`): 78% of Airbnb's load profile.
    fn hasClassToken(self: *const Matcher, data: ElementData, name: []const u8) bool {
        const id = data.classId();
        if (id == .empty) return false;
        // A class value means its Browser made its values table.
        const table = attribute_values.classTable(data.scope) orelse return self.hasClassBytes(data, name);
        if (!self.quirks) {
            // The tokens first: a look-up then finds every one of them. In a
            // style update the name is looked up once, not per check
            // (`Table.findForStyle`, keyed by the selector's bytes).
            if (!id.isOneToken()) _ = table.classNames(id) catch return self.hasClassBytes(data, name);
            const token = table.findForStyle(name) orelse return false;
            return table.hasToken(id, token) catch self.hasClassBytes(data, name);
        }
        // Quirks mode: both sides ASCII-lowercased (`hasFoldedToken`), the
        // folded name in a buffer of this call's - looked up each time (the
        // kept look-ups are keyed by a selector's own bytes).
        var buffer: [256]u8 = undefined;
        if (name.len > buffer.len) return self.hasClassBytes(data, name);
        const folded = table.foldedOf(id) catch return self.hasClassBytes(data, name);
        if (!folded.isOneToken()) _ = table.classNames(folded) catch return self.hasClassBytes(data, name);
        const token = table.find(std.ascii.lowerString(buffer[0..name.len], name)) orelse return false;
        return table.hasToken(folded, token) catch self.hasClassBytes(data, name);
    }

    /// The byte compare (no values table, a name too long to keep as an id,
    /// no memory for a token list): Selectors 4 6.6 over the value's bytes.
    fn hasClassBytes(self: *const Matcher, data: ElementData, name: []const u8) bool {
        const classes = data.classValue();
        // A pass over a class value's bytes (attribute_values.Table.class_scans).
        if (debug_checks and classes.len > 0) {
            if (attribute_values.classTable(data.scope)) |table| table.class_scans += 1;
        }
        return classListHas(classes, name, self.quirks);
    }

    fn idIs(self: *const Matcher, data: ElementData, id: []const u8) bool {
        const own = data.idValue();
        return if (self.quirks) std.ascii.eqlIgnoreCase(own, id) else std.mem.eql(u8, own, id);
    }

    /// Selectors 4 6 and 6.4, HTML 4.16.2: an attribute in the selector's
    /// namespace whose name matches - the lowercase name for an attribute of
    /// an HTML element in an HTML document, the name as written otherwise -
    /// and whose value matches.
    ///
    /// Deviation: HTML 4.16.2 compares "the names of attributes that
    /// themselves have namespaces" in their original case; Chrome, Firefox
    /// and Safari all compare the lowercase for those too on an HTML element
    /// in an HTML document (dom/nodes/ParentNode-querySelector-All.html,
    /// `[*|TiTlE]` matching a `title` set with setAttributeNS: PASS in all
    /// three at wpt.fyi cc74d2669f; Gecko's AttrSelectorWithOptionalNamespace
    /// picks `local_name_lower` by the element alone).
    fn matchesAttribute(self: *const Matcher, data: ElementData, attribute: *const AttributeSelector) bool {
        // Whether the element is an HTML element in an HTML document decides
        // the name only when the selector's name has upper case, and the
        // value only for HTML's list without a modifier: read it then.
        const name_cased = attribute.lower_name.ptr != attribute.name.ptr;
        const name_html = name_cased and self.html_document and isHtml(data);
        const wanted = if (name_html) attribute.lower_name else attribute.name;
        if (attribute.namespace == .none) {
            // A query compares the element's attributes as ids
            // (`AttributeOperands`), with the bytes below as its answer.
            if (self.attribute_operands) |operands| {
                if (operands.of(attribute, data.scope)) |found| return self.matchesAttributeByIds(data, attribute, found, name_html);
            }
            // At most one attribute in no namespace has the name.
            const entry = data.findAttribute(null, wanted) orelse return false;
            const value_html = name_html or (attribute.html_case_insensitive_value and attribute.case == .default and
                self.html_document and isHtml(data));
            return matchesValue(attribute, &entry, value_html);
        }
        var it = data.attributeIterator();
        while (it.next()) |entry| {
            if (attribute.namespace == .none and entry.namespace_uri != null) continue;
            if (!std.mem.eql(u8, entry.local_name, wanted)) continue;
            // The value's case rule, read only for an attribute that is there.
            const value_html = name_html or (attribute.html_case_insensitive_value and attribute.case == .default and
                self.html_document and isHtml(data));
            if (matchesValue(attribute, &entry, value_html)) return true;
        }
        return false;
    }

    /// `matchesAttribute` for an attribute selector in no namespace, by the
    /// query's operands: the entry whose name id is the wanted name's (at
    /// most one attribute in no namespace has it), then an exact value
    /// matched case-sensitively by its value id - one record per value in a
    /// Browser, so equal ids are equal bytes - and any other value test over
    /// the value's bytes, as `matchesValue` tests them.
    fn matchesAttributeByIds(self: *const Matcher, data: ElementData, attribute: *const AttributeSelector, operands: *const AttributeOperands.Entry, name_html: bool) bool {
        const name = operands.names[@intFromBool(name_html)] orelse return false;
        const index = data.indexOfNameId(name) orelse return false;
        const value_html = name_html or (attribute.html_case_insensitive_value and attribute.case == .default and
            self.html_document and isHtml(data));
        if (operands.exact and !valueIsInsensitive(attribute, value_html, null)) {
            const wanted = operands.value orelse return false;
            return data.valueIdAt(index) == wanted;
        }
        const entry: AttributeEntry = .{
            .namespace_uri = null,
            .prefix = null,
            .local_name = if (name_html) attribute.lower_name else attribute.name,
            .value = data.valueAt(index) orelse return false,
        };
        return matchesValue(attribute, &entry, value_html);
    }

    /// CSS Namespaces 3 section 6: a named prefix constrains the attribute's
    /// expanded name. This path is entered only by the new resolved-URI arm.
    fn matchesNamespacedAttribute(self: *const Matcher, data: ElementData, attribute: *const AttributeSelector, uri: []const u8) bool {
        const name_cased = attribute.lower_name.ptr != attribute.name.ptr;
        const name_html = name_cased and self.html_document and isHtml(data);
        const wanted = if (name_html) attribute.lower_name else attribute.name;
        const entry = data.findAttribute(if (uri.len == 0) null else uri, wanted) orelse return false;
        const value_html = name_html or (attribute.html_case_insensitive_value and attribute.case == .default and
            self.html_document and isHtml(data));
        return matchesValue(attribute, &entry, value_html);
    }

    // ========================================================================
    // Pseudo-classes
    // ========================================================================

    /// matchesPseudoClass, recording for the style engine which document
    /// singletons were consulted so unaffected elements stay cached across
    /// focus/hover/active/target moves (Blink's AffectedBy* flags).
    fn matchesPseudoClassRead(self: *const Matcher, node: *NodeBase, data: ElementData, kind: PseudoClassKind) bool {
        if (self.state_reads) |reads| recordPseudoClassRead(reads, node, kind);
        return self.matchesPseudoClass(node, data, kind);
    }

    fn matchesPseudoClass(self: *const Matcher, node: *NodeBase, data: ElementData, kind: PseudoClassKind) bool {
        const element = instanceOf(node) orelse return false;
        return switch (kind) {
            // 13.1: "the root of the document".
            .Root => if (node.parent_node) |parent| parent.node_type == DOCUMENT_NODE else false,
            .Empty => isEmpty(node),
            // 13.3/13.4: among the element's inclusive siblings - an element
            // with no parent is its own only sibling (all three engines,
            // css/selectors/child-indexed-pseudo-class.html).
            .FirstChild => previousElementSibling(node) == null,
            .LastChild => nextElementSibling(node) == null,
            .OnlyChild => previousElementSibling(node) == null and nextElementSibling(node) == null,
            // View Transitions 1 §3.1: the view transition pseudo-element the
            // style engine resolves (pseudo_target) has no sibling in the
            // view transition tree. It follows only a named view transition
            // pseudo-element, whose originating element is `node`.
            .PseudoElementOnlyChild => if (self.pseudo_target) |wanted| @import("style/hooks.zig").viewTransitionOnlyChild(element, wanted) else false,
            .FirstOfType => self.typeIndex(node, data, false) == 1,
            .LastOfType => self.typeIndex(node, data, true) == 1,
            .OnlyOfType => self.typeIndex(node, data, false) == 1 and self.typeIndex(node, data, true) == 1,
            .NthChild => |pattern| self.matchesNthChild(node, pattern, false),
            .NthLastChild => |pattern| self.matchesNthChild(node, pattern, true),
            .NthOfType => |pattern| matchesNth(self.typeIndex(node, data, false), pattern),
            .NthLastOfType => |pattern| matchesNth(self.typeIndex(node, data, true), pattern),

            .Not => |list| !self.matchesList(.{ .node = node }, list),
            .Is, .Where => |list| self.matchesList(.{ .node = node }, list),
            .Has => |list| self.matchesHas(node, list),
            .Scope => self.matchesScope(node),
            // Only the featureless host matches it (matchesFeaturelessCompound).
            .Host => false,
            .Lang => |ranges| self.matchesLang(node, ranges),

            .Dir => |direction| switch (direction) {
                .ltr => html_pseudo_classes.matches(element, .dir_ltr),
                .rtl => html_pseudo_classes.matches(element, .dir_rtl),
                .other => false,
            },
            // HTML 4.16.3, through the states the Document keeps
            // (dom.pointer_states): only selectors using them pay for them.
            .Hover => forced(element, .hover) or html_pseudo_classes.matches(element, .hover),
            .Active => forced(element, .active) or html_pseudo_classes.matches(element, .active),
            // The focus state of the element's top-level traversable
            // (html.focus), through the hook Document installs.
            .Focus => forced(element, .focus) or focus_matching.matchesFocus(element),
            .FocusWithin => forced(element, .focus_within) or focus_matching.matchesFocusWithin(element),
            .FocusVisible => forced(element, .focus_visible) or focus_matching.matchesFocusVisible(element),
            // HTML 4.13.7.5: the identifier is in the element's states set.
            .State => |name| custom_elements.matchesState(element, name),
            .Defined => custom_elements.isDefined(element),
            // Selectors 4 8.2 / HTML: the document's target element.
            .Target => forced(element, .target) or if (self.document) |document| target_element.get(document) == element else false,
            .AnyLink, .Link => html_pseudo_classes.matches(element, .any_link),
            .Visited => forced(element, .visited) or html_pseudo_classes.matches(element, .visited),
            .Enabled => forced(element, .enabled) or html_pseudo_classes.matches(element, .enabled),
            .Disabled => forced(element, .disabled) or html_pseudo_classes.matches(element, .disabled),
            .ReadOnly => forced(element, .read_only) or html_pseudo_classes.matches(element, .read_only),
            .ReadWrite => forced(element, .read_write) or html_pseudo_classes.matches(element, .read_write),
            .Checked => forced(element, .checked) or html_pseudo_classes.matches(element, .checked),
            .Valid => forced(element, .valid) or html_pseudo_classes.matches(element, .valid),
            .Invalid => forced(element, .invalid) or html_pseudo_classes.matches(element, .invalid),
            .Default => html_pseudo_classes.matches(element, .default),
            .Indeterminate => forced(element, .indeterminate) or html_pseudo_classes.matches(element, .indeterminate),
            .Required => forced(element, .required) or html_pseudo_classes.matches(element, .required),
            .Optional => forced(element, .optional) or html_pseudo_classes.matches(element, .optional),
            .InRange => forced(element, .in_range) or html_pseudo_classes.matches(element, .in_range),
            .OutOfRange => forced(element, .out_of_range) or html_pseudo_classes.matches(element, .out_of_range),
            .PlaceholderShown => forced(element, .placeholder_shown) or html_pseudo_classes.matches(element, .placeholder_shown),
            .Autofill => forced(element, .autofill) or html_pseudo_classes.matches(element, .autofill),
            .UserValid => forced(element, .user_valid) or html_pseudo_classes.matches(element, .user_valid),
            .UserInvalid => forced(element, .user_invalid) or html_pseudo_classes.matches(element, .user_invalid),
            .Open => forced(element, .open) or html_pseudo_classes.matches(element, .open),
            .PopoverOpen => html_pseudo_classes.matches(element, .popover_open),
            .Modal => html_pseudo_classes.matches(element, .modal),
            .Fullscreen => html_pseudo_classes.matches(element, .fullscreen),
            .Playing => html_pseudo_classes.matches(element, .playing),
            .Paused => html_pseudo_classes.matches(element, .paused),
            .Seeking => html_pseudo_classes.matches(element, .seeking),
            .Buffering => html_pseudo_classes.matches(element, .buffering),
            .Stalled => html_pseudo_classes.matches(element, .stalled),
            .Muted => html_pseudo_classes.matches(element, .muted),
            .VolumeLocked => html_pseudo_classes.matches(element, .volume_locked),
            .Heading => |levels| html_pseudo_classes.matches(element, .{ .heading = levels }),
            // The UA sheet's :-internal-list-box (HTML 15.5.16).
            .InternalListBox => selectKindOf(data) == .list_box,
        };
    }

    /// Selectors 4 8.4 :scope - the scoping root when it is an element. A
    /// document scoping root makes it its document element; a
    /// DocumentFragment or shadow root one matches nothing, as in all three
    /// engines (css/selectors/scope-selector.html: `:scope > div` in a
    /// shadow root or fragment finds nothing) - the spec's "virtual scoping
    /// root" that would be the parent of the fragment's top-level elements
    /// ships nowhere.
    fn matchesScope(self: *const Matcher, node: *NodeBase) bool {
        if (self.scope == node) return true;
        if (self.scoped) return false;
        if (self.scope.node_type == DOCUMENT_NODE) return node.parent_node == self.scope;
        return false;
    }

    /// CSS Scoping 3.2.1 :host(<compound>): the host matches the compound,
    /// as an ordinary element.
    fn hostMatches(self: *const Matcher, host: *NodeBase, list: *const SelectorList) bool {
        return self.matchesListNonSubject(.{ .node = host }, list);
    }

    /// Selectors 4 4.5 :has(): one of the relative selectors matches an
    /// element when anchored at `node` - through the extent's HasCache when
    /// one is open and the :has() is evaluated on an element other than the
    /// one being styled (`hasCacheHere`).
    fn matchesHas(self: *const Matcher, node: *NodeBase, list: *const SelectorList) bool {
        if (self.hasCacheHere()) |cache| return self.matchesHasCached(cache, node, null, list);
        return self.walkHasWith(node, list, self.state_reads);
    }

    /// The HasCache a :has() evaluated now goes through (GitHub #622): the
    /// extent's, when the :has() is evaluated on an element other than the
    /// one being styled - left of a combinator, or in an argument matched
    /// against other elements (:nth-child(of S), :host(S)): `.section:has(
    /// .flag) .title` asks the same anchor for every title under it. Not in
    /// the subject compound ([ruling has1-2]): Blink, WebKit and Stylo cache
    /// a :has() wherever it is (CheckPseudoHasCacheScope "regardless of the
    /// :has() pseudo-class location"; matchHasArgumentSelector;
    /// match_relative_selectors), but they restyle a tree in one pass, and
    /// Blink shares one walk among nested anchors through its Matched and
    /// checked marks. Crane resolves one element at a time: a subject :has()
    /// is evaluated once per resolution of its anchor - twice when a
    /// ::before, ::after or ::marker rule names it, for the generated check
    /// and the pseudo-element - so an entry there would only cost an insert
    /// and memory per anchor, never be read.
    inline fn hasCacheHere(self: *const Matcher) ?*HasCache {
        const cache = self.has_cache orelse return null;
        if (self.state_reads) |reads| if (reads.non_subject == 0) return null;
        return cache;
    }

    /// `anchor`'s :has(`list`) - the featureless host's, whose shadow tree
    /// `host_root` is, for `:host:has()` - through `cache`: a kept result and the states its walk read, or a walk
    /// whose result and reads are kept. The anchor's own flags were
    /// recorded before (recordHas, recordHostHas), on a hit as on a walk, as
    /// all three engines set theirs before the lookup; the flags a walk
    /// sets on the elements it visits are never cleared
    /// (element_style.ElementStyle.Structure), so a hit needs none of them
    /// again.
    noinline fn matchesHasCached(self: *const Matcher, cache: *HasCache, anchor: *NodeBase, host_root: ?*NodeBase, list: *const SelectorList) bool {
        const key: HasCache.Key = .{
            .anchor = anchor,
            .list = list,
            .scope = self.scope,
            .flags = .{ .scoped = self.scoped, .featureless = host_root != null },
        };
        const free = switch (cache.find(key)) {
            .hit => |value| {
                if (debug_checks) {
                    cache.hits += 1;
                    self.checkCachedHas(anchor, host_root, list, value);
                }
                if (self.state_reads) |reads| value.giveTo(reads);
                return value.matched;
            },
            .free => |free| free,
        };
        // The walk's own reads, apart from what this match read before it:
        // what every later match taking the result reads too. A query reads
        // none. The walk keeps nothing (no :has() is valid inside :has()),
        // so `free` is still the key's slot after it.
        var own: StateReads = .{};
        const walk_reads: ?*StateReads = if (self.state_reads) |reads| blk: {
            own.non_subject = reads.non_subject;
            break :blk &own;
        } else null;
        const matched = if (host_root) |root| self.walkHostHasWith(root, anchor, list, walk_reads) else self.walkHasWith(anchor, list, walk_reads);
        const value = HasCache.Value.of(matched, own);
        if (self.state_reads) |reads| value.giveTo(reads);
        cache.fill(free, key, value);
        return matched;
    }

    /// Debug builds: a kept result is what a walk gives now, reading the
    /// same states.
    noinline fn checkCachedHas(self: *const Matcher, anchor: *NodeBase, host_root: ?*NodeBase, list: *const SelectorList, value: HasCache.Value) void {
        var scratch: StateReads = .{};
        var checker = self.*;
        checker.has_cache = null;
        const check_reads: ?*StateReads = if (self.state_reads) |reads| blk: {
            scratch.non_subject = reads.non_subject;
            break :blk &scratch;
        } else null;
        const matched = if (host_root) |root| checker.walkHostHasWith(root, anchor, list, check_reads) else checker.walkHasWith(anchor, list, check_reads);
        if (matched != value.matched) invariant.fail(@src(), "a kept :has() result differs from a walk of its argument now");
        if (self.state_reads != null and @as(u8, @bitCast(HasCache.Value.of(matched, scratch))) != @as(u8, @bitCast(value)))
            invariant.fail(@src(), "a kept :has() result reads other states than a walk of its argument now");
    }

    /// matchesHas's walk, its matches' reads recorded in `reads`. A
    /// relative selector starting with a descendant or child combinator can
    /// only match inside `node`'s subtree; one starting with a sibling
    /// combinator only among its later siblings and their subtrees.
    /// Inline: the uncached path keeps the one call and the one copy of the
    /// matcher it had before the cache (a separate function read 24
    /// instructions more per :has() in lane has1's qsasubject micro case,
    /// branch stacks on linux-2).
    inline fn walkHasWith(self: *const Matcher, node: *NodeBase, list: *const SelectorList, reads: ?*StateReads) bool {
        if (debug_checks) if (self.has_cache) |cache| {
            cache.evaluations += 1;
        };
        var anchored = self.*;
        anchored.state_reads = reads;
        anchored.anchor = node;
        anchored.anchor_featureless = false;
        for (list.selectors) |*relative| {
            const combinator = relative.initial_combinator orelse .Descendant;
            const simple_chain = relative.combinators.len == 0;
            switch (combinator) {
                .Descendant, .Child => {
                    if (simple_chain and combinator == .Child) {
                        var child = node.firstChild();
                        while (child) |c| : (child = c.next_sibling) {
                            if (c.node_type == ELEMENT_NODE and anchored.matchesComplex(.{ .node = c }, relative)) return true;
                        }
                        continue;
                    }
                    var walk = Walk.init(node);
                    while (walk.next()) |candidate| {
                        if (anchored.matchesComplex(.{ .node = candidate }, relative)) return true;
                    }
                },
                .NextSibling, .SubsequentSibling => {
                    var sibling = nextElementSibling(node);
                    while (sibling) |s| : (sibling = nextElementSibling(s)) {
                        if (anchored.matchesComplex(.{ .node = s }, relative)) return true;
                        if (!simple_chain) {
                            var walk = Walk.init(s);
                            while (walk.next()) |candidate| {
                                if (anchored.matchesComplex(.{ .node = candidate }, relative)) return true;
                            }
                        }
                        if (simple_chain and combinator == .NextSibling) break;
                    }
                },
            }
        }
        return false;
    }

    /// 13.3.1 :nth-child(An+B [of S]): the element's 1-based index among its
    /// inclusive siblings - only those matching S, which the element must
    /// match too, with "of S".
    fn matchesNthChild(self: *const Matcher, node: *NodeBase, pattern: NthPattern, from_end: bool) bool {
        if (pattern.of) |of| {
            if (!self.matchesListNonSubject(.{ .node = node }, of)) return false;
            var index: i64 = 1;
            var sibling = if (from_end) nextElementSibling(node) else previousElementSibling(node);
            while (sibling) |s| : (sibling = if (from_end) nextElementSibling(s) else previousElementSibling(s)) {
                if (self.matchesListNonSubject(.{ .node = s }, of)) index += 1;
            }
            return matchesNth(index, pattern);
        }
        if (self.cachedIndices(node)) |indices| return matchesNth(if (from_end) indices.last_child else indices.child, pattern);
        var index: i64 = 1;
        var sibling = if (from_end) nextElementSibling(node) else previousElementSibling(node);
        while (sibling) |s| : (sibling = if (from_end) nextElementSibling(s) else previousElementSibling(s)) index += 1;
        return matchesNth(index, pattern);
    }

    /// The element's index among its inclusive siblings, and of its type,
    /// from either end - O(1) through the query's cache once its parent has
    /// many children. Null to count directly: a short sibling list, no
    /// cache (matches(), closest()), or no memory for one.
    fn cachedIndices(self: *const Matcher, node: *NodeBase) ?NthIndexCache.Indices {
        const cache = self.nth_cache orelse return null;
        if (cache.map.get(node)) |indices| return indices;
        const parent = node.parent_node orelse return null;
        if (!hasManyElementChildren(parent)) return null;
        cache.fill(parent) catch return null;
        return cache.map.get(node);
    }

    /// 13.4: the element's 1-based index among its inclusive siblings of the
    /// same type, from the first (or the last).
    fn typeIndex(self: *const Matcher, node: *NodeBase, data: ElementData, from_end: bool) i64 {
        if (self.cachedIndices(node)) |indices| return if (from_end) indices.last_of_type else indices.of_type;
        return countTypeIndex(node, data, from_end);
    }

    /// Selectors 4 7.2 :lang(): the element's content language matches one
    /// of the ranges by extended filtering (RFC 4647 3.3.2), ASCII
    /// case-insensitively.
    fn matchesLang(self: *const Matcher, node: *NodeBase, ranges: []const []const u8) bool {
        _ = self;
        const language = languageOf(node);
        for (ranges) |range| {
            if (languageRangeMatches(language, range)) return true;
        }
        return false;
    }
};

// ============================================================================
// Helpers
// ============================================================================

/// HTML 4.16.2 and Selectors 4 6.1-6.3: the attribute's value against the
/// selector's. `i` is ASCII case-insensitive and `s` identical-to; without
/// one, an attribute (in no namespace) on HTML's list of an HTML element in
/// an HTML document compares ASCII case-insensitively.
fn matchesValue(attribute: *const AttributeSelector, entry: *const AttributeEntry, html: bool) bool {
    const insensitive = valueIsInsensitive(attribute, html, entry.namespace_uri);
    const value = entry.value;
    return switch (attribute.matcher) {
        .Presence => true,
        .Exact => |m| eql(value, m.value, insensitive),
        // 6.2: "If "val" is the empty string then the selector does not
        // represent anything."
        .Prefix => |m| m.value.len != 0 and value.len >= m.value.len and eql(value[0..m.value.len], m.value, insensitive),
        .Suffix => |m| m.value.len != 0 and value.len >= m.value.len and eql(value[value.len - m.value.len ..], m.value, insensitive),
        .Substring => |m| m.value.len != 0 and contains(value, m.value, insensitive),
        // 6.1 [att~=val]: a whitespace-separated word; "If "val" contains
        // whitespace, it will never represent anything ... nor if it is the
        // empty string."
        .Includes => |m| blk: {
            if (m.value.len == 0 or std.mem.indexOfAny(u8, m.value, " \t\n\r\x0C") != null) break :blk false;
            var words = std.mem.tokenizeAny(u8, value, " \t\n\r\x0C");
            while (words.next()) |word| if (eql(word, m.value, insensitive)) break :blk true;
            break :blk false;
        },
        // [att|=val]: exactly val, or val immediately followed by "-".
        .DashMatch => |m| eql(value, m.value, insensitive) or
            (value.len > m.value.len and value[m.value.len] == '-' and eql(value[0..m.value.len], m.value, insensitive)),
    };
}

/// Whether the attribute selector's value matches ASCII case-insensitively:
/// its `i` modifier, or - with no modifier - HTML 4.16.2's list of
/// attributes whose values an HTML element in an HTML document (`html`)
/// compares that way, for an attribute in no namespace.
fn valueIsInsensitive(attribute: *const AttributeSelector, html: bool, namespace_uri: ?[]const u8) bool {
    return switch (attribute.case) {
        .insensitive => true,
        .sensitive => false,
        .default => attribute.html_case_insensitive_value and html and namespace_uri == null,
    };
}

fn eql(a: []const u8, b: []const u8, insensitive: bool) bool {
    return if (insensitive) std.ascii.eqlIgnoreCase(a, b) else std.mem.eql(u8, a, b);
}

fn contains(haystack: []const u8, needle: []const u8, insensitive: bool) bool {
    if (!insensitive) return std.mem.indexOf(u8, haystack, needle) != null;
    return std.ascii.findIgnoreCase(haystack, needle) != null;
}

/// Whether the class attribute value `classes`, split on ASCII whitespace
/// (DOM's ordered set parser), holds `name`.
fn classListHas(classes: []const u8, name: []const u8, insensitive: bool) bool {
    if (name.len == 0 or classes.len < name.len) return false;
    if (insensitive) {
        var words = std.mem.tokenizeAny(u8, classes, " \t\n\r\x0C");
        while (words.next()) |word| if (std.ascii.eqlIgnoreCase(word, name)) return true;
        return false;
    }
    // Find `name` where whitespace or an end bounds it on both sides: a
    // substring search, no tokenizing (the common class attribute holds one
    // or two names).
    var from: usize = 0;
    while (std.mem.indexOfPos(u8, classes, from, name)) |at| {
        const end = at + name.len;
        if ((at == 0 or isAsciiWhitespace(classes[at - 1])) and (end == classes.len or isAsciiWhitespace(classes[end]))) {
            // A name holding whitespace (`.a\ b`) is no token, though its
            // bytes may appear bounded by whitespace ("a b"): Blink's token
            // vector never holds it. Checked on a hit only.
            for (name) |c| if (isAsciiWhitespace(c)) return false;
            return true;
        }
        from = at + 1;
    }
    return false;
}

fn isAsciiWhitespace(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0C;
}

/// How querySelector tests each candidate: a selector of exactly one simple
/// selector directly (a type selector in any namespace, a class, an ID, an
/// attribute selector, or `*`); a one-selector list through a filter on its
/// subject's first simple selector, then the full matcher; anything else
/// through the full matcher.
const FastPath = union(enum) {
    none,
    filtered: SubjectFilter,
    all,
    tag: SubjectFilter.Tag,
    class: *const selector.ClassSelector,
    id: []const u8,
    attribute: *const AttributeSelector,

    fn of(list: *const SelectorList) FastPath {
        if (list.selectors.len != 1) return .none;
        const complex = &list.selectors[0];
        if (complex.is_relative) return .none;
        const compound = &complex.compound;
        if (complex.combinators.len == 0 and compound.simple_selectors.len == 1 and !compound.active_hover_quirk) {
            const first = &compound.simple_selectors[0];
            switch (first.*) {
                .Universal => |universal| if (universal.namespace == .any) return .all,
                .Type => |t| if (t.namespace == .any) return .{ .tag = .{ .name = t.tag_name, .lower_name = t.lower_name } },
                .Class => |*c| return .{ .class = c },
                .Id => |id| return .{ .id = id.id },
                .Attribute => |*attribute| return .{ .attribute = attribute },
                else => {},
            }
        }
        return if (SubjectFilter.of(compound)) |filter| .{ .filtered = filter } else .none;
    }
};

/// The first simple selector of a subject compound, when it is one an
/// element can be rejected by cheaply.
const SubjectFilter = union(enum) {
    tag: Tag,
    class: *const selector.ClassSelector,
    id: []const u8,

    const Tag = struct { name: []const u8, lower_name: []const u8 };

    fn of(compound: *const CompoundSelector) ?SubjectFilter {
        if (compound.simple_selectors.len == 0) return null;
        const first = &compound.simple_selectors[0];
        return switch (first.*) {
            .Type => |t| if (t.namespace == .any) .{ .tag = .{ .name = t.tag_name, .lower_name = t.lower_name } } else null,
            .Class => |*c| .{ .class = c },
            .Id => |id| .{ .id = id.id },
            else => null,
        };
    }
};

/// 13.2 :empty: no element child and no text (Selectors 3's "text nodes
/// ... must be considered" content; comments and processing instructions
/// are not).
fn isEmpty(node: *NodeBase) bool {
    var child = node.firstChild();
    while (child) |c| : (child = c.next_sibling) {
        switch (c.node_type) {
            ELEMENT_NODE, TEXT_NODE, CDATA_SECTION_NODE => return false,
            else => {},
        }
    }
    return true;
}

/// The element's 1-based index among its inclusive siblings of the same
/// type, from the first (or the last), counted.
fn countTypeIndex(node: *NodeBase, data: ElementData, from_end: bool) i64 {
    var index: i64 = 1;
    var sibling = if (from_end) nextElementSibling(node) else previousElementSibling(node);
    while (sibling) |s| : (sibling = if (from_end) nextElementSibling(s) else previousElementSibling(s)) {
        const other = dataOf(s) orelse continue;
        if (sameType(data, other)) index += 1;
    }
    return index;
}

/// One query's child indices (Stylo's NthIndexCache, Blink's
/// NthIndexCache): counting an element's earlier siblings for each element
/// of a long sibling list is quadratic in its length, so the first element
/// asked about in such a list fills the indices of all its siblings in one
/// pass. The tree does not change during a query.
const NthIndexCache = struct {
    allocator: std.mem.Allocator,
    map: std.AutoHashMapUnmanaged(*NodeBase, Indices) = .empty,

    const Indices = struct {
        child: i64,
        last_child: i64,
        of_type: i64,
        last_of_type: i64,
    };

    fn deinit(self: *NthIndexCache) void {
        self.map.deinit(self.allocator);
    }

    /// Every element child of `parent`, indexed: forward for the positions
    /// and the running per-type counts, then backward from the totals.
    fn fill(self: *NthIndexCache, parent: *NodeBase) std.mem.Allocator.Error!void {
        var types: std.HashMapUnmanaged(TypeKey, i64, TypeKey.Context, std.hash_map.default_max_load_percentage) = .empty;
        defer types.deinit(self.allocator);
        var total: i64 = 0;
        var child = parent.firstChild();
        while (child) |c| : (child = c.next_sibling) {
            if (c.node_type != ELEMENT_NODE) continue;
            const key = TypeKey.of(c);
            const seen = try types.getOrPut(self.allocator, key);
            if (!seen.found_existing) seen.value_ptr.* = 0;
            seen.value_ptr.* += 1;
            total += 1;
            try self.map.put(self.allocator, c, .{ .child = total, .last_child = 0, .of_type = seen.value_ptr.*, .last_of_type = 0 });
        }
        child = parent.firstChild();
        while (child) |c| : (child = c.next_sibling) {
            if (c.node_type != ELEMENT_NODE) continue;
            const indices = self.map.getPtr(c).?;
            indices.last_child = total - indices.child + 1;
            indices.last_of_type = types.get(TypeKey.of(c)).? - indices.of_type + 1;
        }
    }

    /// An element's type: its local name and namespace (13.4).
    const TypeKey = struct {
        local: []const u8,
        namespace: []const u8,

        fn of(node: *NodeBase) TypeKey {
            const data = dataOf(node) orelse return .{ .local = "", .namespace = "" };
            return .{ .local = data.localName(), .namespace = data.namespaceSlice() orelse "" };
        }

        const Context = struct {
            pub fn hash(_: Context, key: TypeKey) u64 {
                var hasher = std.hash.Wyhash.init(0);
                hasher.update(key.local);
                hasher.update("\x00");
                hasher.update(key.namespace);
                return hasher.final();
            }
            pub fn eql(_: Context, a: TypeKey, b: TypeKey) bool {
                return std.mem.eql(u8, a.local, b.local) and std.mem.eql(u8, a.namespace, b.namespace);
            }
        };
    };
};

/// Whether `parent` has enough element children for the cache to pay: below
/// that, counting siblings directly costs less than filling it.
fn hasManyElementChildren(parent: *NodeBase) bool {
    var count: usize = 0;
    var child = parent.firstChild();
    while (child) |c| : (child = c.next_sibling) {
        if (c.node_type != ELEMENT_NODE) continue;
        count += 1;
        if (count >= 32) return true;
    }
    return false;
}

/// CSS Syntax 3 6: the index is An+B for some integer n >= 0.
pub fn matchesNth(index: i64, pattern: NthPattern) bool {
    const a: i64 = pattern.a;
    const b: i64 = pattern.b;
    if (a == 0) return index == b;
    const diff = index - b;
    // n = diff / a must be a non-negative integer.
    if (@rem(diff, a) != 0) return false;
    return @divTrunc(diff, a) >= 0;
}

/// HTML 3.2.6.2: the language of an element - the first of its xml:lang
/// (XML namespace), its lang in no namespace (HTML and SVG elements), its
/// shadow root's host's language, its parent element's, then its document's
/// pragma-set default. HTTP Content-Language is not recorded yet, so the
/// final fallback is the empty string (unknown).
pub fn languageOf(start: *NodeBase) []const u8 {
    var current: ?*NodeBase = start;
    while (current) |node| {
        if (node.node_type == ELEMENT_NODE) {
            if (dataOf(node)) |data| {
                if (element_data.getAttributeByNamespaceAndLocalName(data, xml_namespace, "lang")) |attr| return attr.value;
                if (isHtml(data) or namespaceIs(data, svg_namespace)) {
                    if (element_data.getAttributeByNamespaceAndLocalName(data, null, "lang")) |attr| return attr.value;
                }
            }
        }
        const parent = node.parent_node orelse break;
        if (isShadowRoot(parent)) {
            current = hostOf(parent);
        } else if (parent.node_type == ELEMENT_NODE) {
            current = parent;
        } else break;
    }
    const instance = instanceOf(start) orelse return "";
    const document = (interfaces.Node.get_ownerDocument(instance) catch null) orelse return "";
    return @import("document_language.zig").get(document) orelse "";
}

/// Selectors 4 7.2 and RFC 4647 3.3.2 "Extended Filtering", ASCII
/// case-insensitive. A wildcard range does not match an untagged language
/// (the empty string); the empty range matches only that.
pub fn languageRangeMatches(language: []const u8, range: []const u8) bool {
    if (range.len == 0) return language.len == 0;
    if (language.len == 0) return false;
    var range_tags = std.mem.splitScalar(u8, range, '-');
    var tags = std.mem.splitScalar(u8, language, '-');
    // 1-2: the first subtags match, or the range's is "*".
    const first_range = range_tags.next().?;
    const first_tag = tags.next().?;
    if (!std.mem.eql(u8, first_range, "*") and !std.ascii.eqlIgnoreCase(first_range, first_tag)) return false;
    var tag = tags.next();
    // 3: each remaining range subtag.
    while (range_tags.next()) |subtag| {
        // A: "*" matches zero or more subtags.
        if (std.mem.eql(u8, subtag, "*")) continue;
        while (true) {
            // B: no more language subtags: fail.
            const current = tag orelse return false;
            // C: equal subtags: on to the next of both.
            if (std.ascii.eqlIgnoreCase(subtag, current)) {
                tag = tags.next();
                break;
            }
            // D: a singleton subtag in the language: fail.
            if (current.len == 1) return false;
            // E: skip the language subtag and try again.
            tag = tags.next();
        }
    }
    // 4: the range's subtags are exhausted: match.
    return true;
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "An+B: index is An+B for some n >= 0" {
    try testing.expect(matchesNth(3, .{ .a = 4, .b = -1 }));
    try testing.expect(matchesNth(7, .{ .a = 4, .b = -1 }));
    try testing.expect(!matchesNth(4, .{ .a = 4, .b = -1 }));
    try testing.expect(matchesNth(1, .{ .a = -1, .b = 3 }));
    try testing.expect(matchesNth(3, .{ .a = -1, .b = 3 }));
    try testing.expect(!matchesNth(4, .{ .a = -1, .b = 3 }));
    try testing.expect(matchesNth(5, .{ .a = 0, .b = 5 }));
    try testing.expect(!matchesNth(1, .{ .a = 0, .b = 0 }));
    try testing.expect(matchesNth(2, .{ .a = 2, .b = 0 }));
    try testing.expect(!matchesNth(1, .{ .a = 2, .b = 0 }));
}

test "extended filtering per RFC 4647 3.3.2, as :lang() uses it" {
    try testing.expect(languageRangeMatches("en", "en"));
    try testing.expect(languageRangeMatches("en-US", "en"));
    try testing.expect(languageRangeMatches("EN-us", "en-US"));
    try testing.expect(!languageRangeMatches("en", "en-US"));
    try testing.expect(!languageRangeMatches("fr", "en"));
    // Implicit wildcards between subtags.
    try testing.expect(languageRangeMatches("de-Latn-DE", "de-DE"));
    try testing.expect(languageRangeMatches("de-DE-1996", "de-DE"));
    try testing.expect(!languageRangeMatches("de-x-DE", "de-DE"));
    // A leading wildcard.
    try testing.expect(languageRangeMatches("de-CH", "*-CH"));
    try testing.expect(languageRangeMatches("und", "*"));
    try testing.expect(!languageRangeMatches("", "*"));
    // The empty range matches only an untagged language.
    try testing.expect(languageRangeMatches("", ""));
    try testing.expect(!languageRangeMatches("en", ""));
}

test "class lists: a whole name bounded by ASCII whitespace or an end" {
    try testing.expect(classListHas("row", "row", false));
    try testing.expect(classListHas("a\trow\nb", "row", false));
    try testing.expect(!classListHas("rows narrow", "row", false));
    try testing.expect(classListHas("narrow row", "row", false));
    try testing.expect(!classListHas("", "row", false));
    try testing.expect(classListHas("A ROW", "row", true));
    try testing.expect(!classListHas("ROW", "row", false));
    // A name with whitespace is no class (Blink: no token holds it).
    try testing.expect(!classListHas("a b", "a b", false));
    try testing.expect(!classListHas("x a\tb", "a\tb", true));
}

test "attribute values: empty operands never match, ~= splits on ASCII whitespace" {
    const entry = AttributeEntry{ .namespace_uri = null, .prefix = null, .local_name = "class", .value = "a\tb" };
    var attribute = AttributeSelector{ .name = "class", .lower_name = "class", .matcher = .{ .Prefix = .{ .value = "" } } };
    try testing.expect(!matchesValue(&attribute, &entry, true));
    attribute.matcher = .{ .Suffix = .{ .value = "" } };
    try testing.expect(!matchesValue(&attribute, &entry, true));
    attribute.matcher = .{ .Substring = .{ .value = "" } };
    try testing.expect(!matchesValue(&attribute, &entry, true));
    attribute.matcher = .{ .Includes = .{ .value = "b" } };
    try testing.expect(matchesValue(&attribute, &entry, true));
    attribute.matcher = .{ .Includes = .{ .value = "a b" } };
    try testing.expect(!matchesValue(&attribute, &entry, true));
}

test "HTML's case-insensitive value list applies only to HTML elements in HTML documents" {
    const entry = AttributeEntry{ .namespace_uri = null, .prefix = null, .local_name = "type", .value = "HEY\u{CF}" };
    var attribute = AttributeSelector{ .name = "type", .lower_name = "type", .matcher = .{ .Prefix = .{ .value = "hey" } }, .html_case_insensitive_value = true };
    try testing.expect(matchesValue(&attribute, &entry, true));
    try testing.expect(!matchesValue(&attribute, &entry, false));
    // ASCII case-insensitive: Ï is not ï.
    attribute.matcher = .{ .Prefix = .{ .value = "hey\u{EF}" } };
    try testing.expect(!matchesValue(&attribute, &entry, true));
    // `s` overrides the list.
    attribute.matcher = .{ .Prefix = .{ .value = "hey" } };
    attribute.case = .sensitive;
    try testing.expect(!matchesValue(&attribute, &entry, true));
}

test "HasCache: kept results by anchor, argument and scope, past the inline entries, emptied by the outermost close" {
    var nodes: [20]NodeBase = undefined;
    var lists: [2]SelectorList = undefined;
    var cache: HasCache = .{};
    defer cache.deinit();
    // Outside every extent there is no cache to read through.
    try testing.expect(cache.forRead(1, 1) == null);
    cache.open(testing.allocator);
    const read = cache.forRead(1, 1) orelse return error.NoCache;
    const key = struct {
        fn of(anchor: *NodeBase, list: *SelectorList, scope: *NodeBase, scoped: bool) HasCache.Key {
            return .{ .anchor = anchor, .list = list, .scope = scope, .flags = .{ .scoped = scoped, .featureless = false } };
        }
    }.of;
    // More entries than the inline slots take at half load: a heap table.
    for (&nodes, 0..) |*node, i| {
        switch (read.find(key(node, &lists[0], &nodes[0], false))) {
            .hit => return error.KeptBeforePut,
            .free => |free| read.fill(free, key(node, &lists[0], &nodes[0], false), .{ .matched = i % 3 == 0, .any_hover = i == 5 }),
        }
    }
    try testing.expectEqual(@as(u32, nodes.len), read.count);
    try testing.expect(read.heap_slots.len >= 2 * nodes.len);
    // A kept result replaced in place.
    read.put(key(&nodes[4], &lists[0], &nodes[0], false), .{ .matched = true, .any_focus = true });
    try testing.expectEqual(@as(u32, nodes.len), read.count);
    try testing.expect((read.get(key(&nodes[4], &lists[0], &nodes[0], false)) orelse return error.NotKept).any_focus);
    for (&nodes, 0..) |*node, i| {
        const value = read.get(key(node, &lists[0], &nodes[0], false)) orelse return error.NotKept;
        try testing.expectEqual(i % 3 == 0 or i == 4, value.matched);
        try testing.expectEqual(i == 5, value.any_hover);
        // Another argument, scoping root or @scope on the same anchor is
        // another entry.
        try testing.expect(read.get(key(node, &lists[1], &nodes[0], false)) == null);
        try testing.expect(read.get(key(node, &lists[0], &nodes[1], false)) == null);
        try testing.expect(read.get(key(node, &lists[0], &nodes[0], true)) == null);
    }
    // A nested extent shares it, and its close keeps the entries.
    cache.open(testing.allocator);
    cache.close();
    try testing.expect(cache.get(key(&nodes[12], &lists[0], &nodes[0], false)) != null);
    // The outermost close empties it, and frees the heap table.
    cache.close();
    try testing.expectEqual(@as(u32, 0), cache.count);
    try testing.expectEqual(@as(usize, 0), cache.heap_slots.len);
    cache.open(testing.allocator);
    defer cache.close();
    const again = cache.forRead(1, 1) orelse return error.NoCache;
    try testing.expect(again.get(key(&nodes[3], &lists[0], &nodes[0], false)) == null);
}

test "HasCache: tables grown twice free each one they replace, and the last at the close" {
    var nodes: [100]NodeBase = undefined;
    var list: SelectorList = undefined;
    var cache: HasCache = .{};
    defer cache.deinit();
    cache.open(testing.allocator);
    const read = cache.forRead(1, 1) orelse return error.NoCache;
    for (&nodes, 0..) |*node, i| {
        const key: HasCache.Key = .{ .anchor = node, .list = &list, .scope = &nodes[0], .flags = .{ .scoped = false, .featureless = false } };
        read.put(key, .{ .matched = i % 2 == 0 });
    }
    // 16 slots in place, then 64, then 256 on the heap: at most half full.
    try testing.expectEqual(@as(usize, 256), read.heap_slots.len);
    for (&nodes, 0..) |*node, i| {
        const key: HasCache.Key = .{ .anchor = node, .list = &list, .scope = &nodes[0], .flags = .{ .scoped = false, .featureless = false } };
        try testing.expectEqual(i % 2 == 0, (read.get(key) orelse return error.NotKept).matched);
    }
    // std.testing.allocator fails the test if a raw free misses a byte.
    cache.close();
    try testing.expectEqual(@as(usize, 0), cache.heap_slots.len);
}

test "HasCache: a read whose tree version or generation moved under kept results empties them" {
    var nodes: [12]NodeBase = undefined;
    var list: SelectorList = undefined;
    var cache: HasCache = .{};
    defer cache.deinit();
    cache.open(testing.allocator);
    defer cache.close();
    const key = struct {
        fn of(anchor: *NodeBase, l: *SelectorList, scope: *NodeBase) HasCache.Key {
            return .{ .anchor = anchor, .list = l, .scope = scope, .flags = .{ .scoped = false, .featureless = true } };
        }
    }.of;
    for (&nodes) |*node| (cache.forRead(7, 3) orelse return error.NoCache).put(key(node, &list, &nodes[0]), .{ .matched = true });
    // The same inputs keep them.
    try testing.expect((cache.forRead(7, 3) orelse return error.NoCache).get(key(&nodes[10], &list, &nodes[0])) != null);
    try testing.expectEqual(@as(u32, 0), cache.resets);
    // A moved DOM tree version empties them, the heap table's too.
    try testing.expect((cache.forRead(8, 3) orelse return error.NoCache).get(key(&nodes[10], &list, &nodes[0])) == null);
    try testing.expect(cache.get(key(&nodes[1], &list, &nodes[0])) == null);
    try testing.expectEqual(@as(u32, 1), cache.resets);
    cache.put(key(&nodes[2], &list, &nodes[0]), .{ .matched = false });
    // So does a moved generation.
    try testing.expect((cache.forRead(8, 4) orelse return error.NoCache).get(key(&nodes[2], &list, &nodes[0])) == null);
    try testing.expectEqual(@as(u32, 2), cache.resets);
}

test "HasCache.Value: a kept result gives later matches the states its walk read" {
    const reads: StateReads = .{ .any_focus = true, .any_target = true };
    const value = HasCache.Value.of(true, reads);
    var later: StateReads = .{ .any_hover = true };
    value.giveTo(&later);
    try testing.expect(later.any_focus and later.any_target and later.any_hover);
    try testing.expect(!later.any_active and !later.@"volatile");
}
