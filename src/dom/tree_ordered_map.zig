//! A tree scope's maps from an element's ID - and a document's, from its
//! named properties' names - to the elements of that tree scope: what
//! getElementById, the Document's named getter and the Window's named
//! properties answer from, instead of walking the tree on every read.
//!
//! Blink's TreeOrderedMap (core/dom/tree_ordered_map.{h,cc}) and WebKit's
//! TreeScopeOrderedMap (Source/WebCore/dom/TreeScopeOrderedMap.cpp), whose
//! design this takes: an entry per key remembers how many elements of the
//! scope have that key and, once a reader asked, which of them is first in
//! tree order. Adding a second element forgets the first (it may precede the
//! old one); removing the first keeps the second when the entry's ordered
//! list is known; a reader that finds no first walks the scope's tree to the
//! first element with the key and remembers it (Blink TreeOrderedMap::Get).
//! The ordered list a collection reads is built the same way, on demand
//! (Blink GetAllElementsById). A key one element has - nearly every ID - is
//! answered without a walk.
//!
//! The kinds of key (`Kind`):
//! - `id` (DOM 4.2.4 getElementById: "the first element, in tree order,
//!   within this's descendants, whose ID is elementId"), for a Document's and
//!   a ShadowRoot's tree (Blink TreeScope::elements_by_id_);
//! - `document_named`, a Document's named elements (HTML 3.1.7, "Document
//!   named properties"; WebKit HTMLDocument::m_documentNamedItem,
//!   DocumentNameCollection::elementMatches);
//! - `window_named`, the elements among a Window's named objects (HTML
//!   7.2.2.3; WebKit m_windowNamedItem, WindowNameCollection::elementMatches).
//!   The document-tree child navigables named by their target name are the
//!   Window's to find, not this map's.
//!
//! The maps are EXACT, by construction: mutation.zig calls `inserted`,
//! `removed` and `moved` where it links and unlinks a node - before any
//! insertion, removing or moving step, form owner reset or slot assignment
//! can read them (Blink and WebKit update theirs in InsertedInto/RemovedFrom,
//! before IdTargetObserver notification) - and Element calls
//! `beginChange`/`endChange` around its id and name attribute change steps.
//! Each walks the moved node's LIGHT subtree: a shadow tree inside it keeps
//! its own tree scope. Adoption needs no step of its own (adopt step 2
//! removes the node, the insertion that follows adds it). An entry holds
//! links (instance and slab generation), never a bare pointer a reader would
//! trust: a link that no longer reads its element means the maps are not
//! exact.
//!
//! EXACT OR WALK. An allocation that fails while the maps change (a key's
//! copy, a hash insert) leaves them DEGRADED: emptied, no hook updates them,
//! and every reader first tries to rebuild them from a walk of the scope's
//! tree and, while that fails, walks the tree for its answer. A link that
//! no longer reads its element, or a walk that finds fewer elements than an
//! entry counts, degrades them too (and logs it: it is a bug).
//!
//! The TYPE lives here and the tree scope keeps the state (the element_data
//! pattern): Document's and ShadowRoot's InternalState embed one `Maps` by
//! value, and each installs its accessor from its installHooks.
//!
//! A Document also keeps here the HTMLCollections its and its Window's named
//! getters made for a name with several matches, by link: Blink's
//! EnsureCachedCollection (kDocumentNamedItems, kWindowNamedItems), a weak
//! cache, so `document.a === document.a` while the collection's wrapper
//! lives, and a new collection once it was collected. The wrapper cache owns
//! a collection; the cache holds no reference.
//!
//! lint-impls: hook for Document, ShadowRoot
const std = @import("std");
const builtin = @import("builtin");
const invariant = @import("invariant");
const tombstones = @import("infra").tombstones;
const runtime = @import("runtime");
const NodeBase = @import("node_base.zig").NodeBase;
const element_data = @import("element_data.zig");
const instance_bridge = @import("instance_bridge.zig");
const live_collections = @import("live_collections.zig");
const query_index = @import("query_index.zig");
const image_maps = @import("image_maps.zig");
const Hook = @import("hook.zig").Hook;
const engine = @import("engine");

const log = std.log.scoped(.tree_ordered_map);

const html_namespace = "http://www.w3.org/1999/xhtml";

/// What a key names, in a tree scope (the file's comment).
pub const Kind = enum { id, document_named, window_named };

/// The two named-property kinds, as the collections that read them name them.
pub const NamedKind = enum {
    /// A Document's named elements.
    document,
    /// The elements among a Window's named objects.
    window,
    /// HTMLAllCollection's "all"-named element(s) (HTML 2.6.4.1): an
    /// "all"-named element whose name attribute is the name, or any element
    /// whose ID is. WALKED on every read: no map keeps it - it has no `Kind`
    /// and no entry - so the mutation path (`inserted`, `removed`, `moved`,
    /// `beginChange`/`endChange`), which updates only the map kinds of
    /// `kindsOf`, never knows it exists, and a document no script asks
    /// `document.all` by name pays nothing for it.
    all,

    /// The map kind that keeps this kind's names; null for `.all`, which only
    /// a walk answers.
    fn kind(self: NamedKind) ?Kind {
        return switch (self) {
            .document => .document_named,
            .window => .window_named,
            .all => null,
        };
    }
};

/// Which tree scope a `Maps` is: a ShadowRoot keeps IDs only.
pub const Scope = enum { document, shadow_root };

/// An element of the scope, by its instance and slab generation.
pub const Link = live_collections.Link;

/// An element's ID, its type for the named-element rules (an HTML element of
/// one of the five types, or `other`), and its name attribute's value when
/// that type reads it - read in place, borrowed for the call.
const Facts = struct {
    named_type: NamedType,
    id: []const u8,
    name: []const u8,

    fn hasKeys(self: Facts) bool {
        return self.id.len > 0 or self.name.len > 0;
    }
};

/// The HTML elements a name attribute can make a named element or object.
const NamedType = enum { other, embed, form, iframe, img, object };

fn namedTypeOf(data: element_data.View) NamedType {
    if (!data.name.isHtml()) return .other;
    const local = data.localName();
    // Local names are case-sensitive: an HTML element made as "IMG" by
    // createElementNS is no img element.
    inline for (.{ "embed", "form", "iframe", "img", "object" }, .{ NamedType.embed, .form, .iframe, .img, .object }) |name, value| {
        if (std.mem.eql(u8, local, name)) return value;
    }
    return .other;
}

fn factsOfData(data: element_data.View) Facts {
    const named_type = namedTypeOf(data);
    const name: []const u8 = if (named_type == .other) "" else if (element_data.getAttributeByNamespaceAndLocalName(data, null, "name")) |attribute| attribute.value else "";
    return .{ .named_type = named_type, .id = data.idValue(), .name = name };
}

fn instanceOf(node: *NodeBase) ?*runtime.Instance {
    return node.registeredInstance();
}

fn factsOf(node: *NodeBase) ?Facts {
    if (node.node_type != NodeBase.ELEMENT_NODE) return null;
    const data = element_data.of(instanceOf(node) orelse return null) orelse return null;
    return factsOfData(data);
}

/// HTML 2.6.4.1's "all"-named elements: "a, button, embed, form, frame,
/// frameset, iframe, img, input, map, meta, object, select, and textarea".
fn isAllNamed(data: element_data.View) bool {
    if (!data.name.isHtml()) return false;
    const local = data.localName();
    // Case-sensitive, as `namedTypeOf`'s.
    inline for (.{ "a", "button", "embed", "form", "frame", "frameset", "iframe", "img", "input", "map", "meta", "object", "select", "textarea" }) |name| {
        if (std.mem.eql(u8, local, name)) return true;
    }
    return false;
}

/// An element's keys as HTMLAllCollection reads them (`NamedKind.all`), ID
/// first: its ID, and its name attribute's value when it is an "all"-named
/// element - the empty string for none, and for a name equal to the ID (the
/// supported property names' "they differ from each other").
fn allKeysOf(node: *NodeBase) ?[2][]const u8 {
    if (node.node_type != NodeBase.ELEMENT_NODE) return null;
    const data = element_data.of(instanceOf(node) orelse return null) orelse return null;
    const id = data.idValue();
    var name: []const u8 = "";
    if (isAllNamed(data)) {
        if (element_data.getAttributeByNamespaceAndLocalName(data, null, "name")) |attribute| name = attribute.value;
    }
    if (std.mem.eql(u8, id, name)) name = "";
    return .{ id, name };
}

/// The first element of `root`'s light tree with `key` as an "all"-named
/// name or ID; with `start` set, the first one after it.
fn findAllFrom(root: *NodeBase, start: ?*NodeBase, key: []const u8) ?*NodeBase {
    var at = if (start) |node| nextInTree(node, root) else root.firstChild();
    while (at) |node| : (at = nextInTree(node, root)) {
        const keys = allKeysOf(node) orelse continue;
        if (std.mem.eql(u8, keys[0], key) or std.mem.eql(u8, keys[1], key)) return node;
    }
    return null;
}

/// The keys an element with `facts` has as a `kind`, ID first (HTML's
/// supported property names list an element's ID before its name): at most
/// two, distinct, the empty string for none.
///
/// - document_named (HTML 3.1.7 "named element"): an embed, form, iframe,
///   img or object element by its name attribute; an object by its ID; an
///   img by its ID only while it has a non-empty name attribute too.
/// - window_named (HTML 7.2.2.3 "named objects"): an embed, form, img or
///   object element by its name attribute; any element by its ID.
fn keysOf(facts: Facts, kind: Kind) [2][]const u8 {
    var by_id: []const u8 = "";
    var by_name: []const u8 = "";
    switch (kind) {
        .id => by_id = facts.id,
        .document_named => {
            if (facts.named_type != .other) by_name = facts.name;
            if (facts.named_type == .object or (facts.named_type == .img and facts.name.len > 0)) by_id = facts.id;
        },
        .window_named => {
            if (facts.named_type != .other and facts.named_type != .iframe) by_name = facts.name;
            by_id = facts.id;
        },
    }
    if (std.mem.eql(u8, by_id, by_name)) by_name = "";
    return .{ by_id, by_name };
}

/// Whether an element with `facts` has `key` (non-empty) as a `kind`: the
/// filter the walks and the collections apply, the same rule as `keysOf`.
fn hasKey(facts: Facts, kind: Kind, key: []const u8) bool {
    const keys = keysOf(facts, kind);
    return std.mem.eql(u8, keys[0], key) or std.mem.eql(u8, keys[1], key);
}

fn kindsOf(scope: Scope) []const Kind {
    return switch (scope) {
        .document => &.{ .id, .document_named, .window_named },
        .shadow_root => &.{.id},
    };
}

/// One key's elements of one kind.
const Entry = struct {
    count: u32 = 0,
    /// The first of them in tree order, once a reader found it; null while
    /// unknown.
    first: ?Link = null,
    /// All of them in tree order, once a reader asked; null while unknown.
    ordered: ?[]Link = null,

    fn forgetOrder(self: *Entry, allocator: std.mem.Allocator) void {
        if (self.ordered) |list| allocator.free(list);
        self.ordered = null;
    }
};

const Slot = std.EnumArray(Kind, Entry);

/// The HTMLCollections a document's named getters made for one name.
const Collections = struct {
    document: ?Link = null,
    window: ?Link = null,
    all: ?Link = null,

    fn of(self: *Collections, kind: NamedKind) *?Link {
        return switch (kind) {
            .document => &self.document,
            .window => &self.window,
            .all => &self.all,
        };
    }

    fn live(self: Collections) bool {
        if (self.document) |link| if (link.get() != null) return true;
        if (self.window) |link| if (link.get() != null) return true;
        if (self.all) |link| if (link.get() != null) return true;
        return false;
    }
};

/// One tree scope's maps (the file's comment).
pub const Maps = struct {
    allocator: std.mem.Allocator,
    scope: Scope,
    /// Each key, owned, and its entries.
    ///
    /// Every new ID or name is a key the map never saw, and emptied keys
    /// leave in batches, so std's map - which never grows while puts and
    /// removes balance - kept every batch's tombstones (a 1,069-file runner
    /// sample: starved in 44 of 4,082 samples; src/infra/tombstones.zig).
    /// The batch is the only real source of removals, so the map is
    /// rehashed in place right after it (`sweepEmptySlots`), rather than
    /// carrying a TombstoneGuard: Maps is part of a Document's state, which
    /// must stay in its allocation class (tests/html/af2_autofocus_test.zig).
    // tombstones: rehashed in place after every batch of removals (sweepEmptySlots); otherwise only an allocation failure in add removes, the one key it just put
    map: std.StringHashMapUnmanaged(Slot) = .empty,
    /// How many registrations each kind holds: a kind with none answers
    /// every query without a lookup.
    totals: std.EnumArray(Kind, u32) = .initFill(0),
    /// The maps are not exact (the file's comment): no hook updates them,
    /// and every reader rebuilds them or walks.
    degraded: bool = false,
    /// The scope's teardown has begun: nothing is kept from here on.
    ended: bool = false,
    /// A document's named-property collections, by name (owned).
    // tombstones: a document's, written only when script reads a named property that makes a collection, and swept only past twice what stayed (`sweep_at`); empty at every insert of a 1,069-file runner sample
    collections: std.StringHashMapUnmanaged(Collections) = .empty,
    /// The size at which remembering a collection first sweeps out the names
    /// whose collections are all gone.
    sweep_at: u32 = 16,
    /// A document's query caches (`QueryCaches`), made when script first
    /// asks for a list or a selector: one pointer here keeps the Document's
    /// state in its allocation class (tests/html/document_size_class.zig),
    /// and a document that never queries pays nothing - Blink makes its
    /// NodeListsNodeData (node rare data) and its SelectorQueryCache on first
    /// use too. A Document's only; a ShadowRoot's maps keep none.
    query_caches: ?*QueryCaches = null,
    /// How many of `map`'s keys no element has any more (kept for reuse;
    /// `remove` says how long).
    empty_slots: u32 = 0,
    /// The most keys elements had at once since the last sweep of the
    /// emptied ones: what bounds how many emptied keys are kept.
    live_peak: u32 = 0,

    pub fn init(allocator: std.mem.Allocator, scope: Scope) Maps {
        return .{ .allocator = allocator, .scope = scope };
    }

    /// With the scope: frees everything, and keeps nothing after.
    pub fn deinit(self: *Maps) void {
        self.clear();
        self.map.deinit(self.allocator);
        var names = self.collections.keyIterator();
        while (names.next()) |name| self.allocator.free(name.*);
        self.collections.deinit(self.allocator);
        self.collections = .empty;
        if (self.query_caches) |caches| {
            caches.deinit(self.allocator);
            self.allocator.destroy(caches);
            self.query_caches = null;
        }
        self.map = .empty;
        self.ended = true;
        self.degraded = true;
    }

    /// Every key and entry goes; the maps are empty (and exact for an empty
    /// tree).
    fn clear(self: *Maps) void {
        var it = self.map.iterator();
        while (it.next()) |kv| {
            for (std.enums.values(Kind)) |kind| kv.value_ptr.getPtr(kind).forgetOrder(self.allocator);
            self.allocator.free(kv.key_ptr.*);
        }
        self.map.clearRetainingCapacity();
        self.totals = .initFill(0);
        self.empty_slots = 0;
        self.live_peak = 0;
    }

    /// An allocation failed, or the maps were found inexact: empty them and
    /// let every reader walk until a rebuild succeeds.
    fn degrade(self: *Maps) void {
        self.clear();
        self.degraded = true;
    }

    /// The kinds `key` is one of `facts`'s keys of, in this scope.
    fn kindsWithKey(self: *const Maps, facts: Facts, key: []const u8) std.EnumSet(Kind) {
        var kinds: std.EnumSet(Kind) = .empty;
        for (kindsOf(self.scope)) |kind| {
            if (hasKey(facts, kind, key)) kinds.insert(kind);
        }
        return kinds;
    }

    /// Add `member` under `key` for each of `kinds`: one hash lookup. True
    /// when `key` became a document's named-property name (its
    /// `document_named` entry's first element).
    fn add(self: *Maps, kinds: std.EnumSet(Kind), key: []const u8, member: Link) error{OutOfMemory}!bool {
        const gop = try self.map.getOrPut(self.allocator, key);
        if (!gop.found_existing) {
            gop.key_ptr.* = self.allocator.dupe(u8, key) catch |err| {
                self.map.removeByPtr(gop.key_ptr);
                return err;
            };
            gop.value_ptr.* = .initFill(.{});
            self.live_peak = @max(self.live_peak, self.map.count() - self.empty_slots);
        } else if (slotIsEmpty(gop.value_ptr)) {
            self.empty_slots -= 1;
        }
        var became_named = false;
        var it = kinds.iterator();
        while (it.next()) |kind| {
            const entry = gop.value_ptr.getPtr(kind);
            if (kind == .document_named and entry.count == 0) became_named = true;
            // Blink TreeOrderedMap::Add: a second element may precede the
            // first.
            entry.first = if (entry.count == 0) member else null;
            entry.forgetOrder(self.allocator);
            entry.count += 1;
            self.totals.getPtr(kind).* += 1;
        }
        return became_named;
    }

    /// Take `member` out from under `key` for each of `kinds`: one lookup,
    /// no allocation. True when `key` stopped being a document's
    /// named-property name (its `document_named` entry's last element went).
    fn remove(self: *Maps, kinds: std.EnumSet(Kind), key: []const u8, member: Link) bool {
        const slot = self.map.getPtr(key) orelse {
            self.inexact("removed key not kept", key);
            return false;
        };
        var stopped_named = false;
        var it = kinds.iterator();
        while (it.next()) |kind| {
            const entry = slot.getPtr(kind);
            if (entry.count == 0) {
                self.inexact("removed key not kept", key);
                return false;
            }
            if (entry.count == 1) {
                if (kind == .document_named) stopped_named = true;
                entry.forgetOrder(self.allocator);
                entry.* = .{};
            } else {
                // Blink TreeOrderedMap::Remove: the second of a known order
                // is the new first.
                if (entry.first) |first| if (sameLink(first, member)) {
                    entry.first = null;
                    if (entry.ordered) |list| if (list.len > 1 and sameLink(list[0], member)) {
                        entry.first = list[1];
                    };
                };
                entry.forgetOrder(self.allocator);
                entry.count -= 1;
            }
            self.totals.getPtr(kind).* -= 1;
        }
        if (!slotIsEmpty(slot)) return stopped_named;
        // Its key stays for the next element that has it - a churn of the
        // same elements (all removed, then all put back) makes no key copy
        // and no hash insert - until the emptied keys outnumber the most the
        // scope had live at once since the last sweep (and 64), when they
        // all go: kept keys are bounded by twice the scope's peak, and each
        // sweep is paid for by at least as many removals as it visits.
        self.empty_slots += 1;
        if (self.empty_slots > @max(64, self.live_peak)) self.sweepEmptySlots();
        return stopped_named;
    }

    fn sweepEmptySlots(self: *Maps) void {
        var it = self.map.iterator();
        while (it.next()) |kv| {
            if (!slotIsEmpty(kv.value_ptr)) continue;
            const owned = kv.key_ptr.*;
            self.map.removeByPtr(kv.key_ptr);
            self.allocator.free(owned);
        }
        // The batch's tombstones go at once, after the walk: in place, no
        // allocation. Nothing holds an *Entry across a removal (`remove` ends
        // here; `entryOf`'s readers change no tree), and at least
        // max(64, live_peak) removals pay for this pass over the table.
        self.map.rehash(std.hash_map.StringContext{});
        self.empty_slots = 0;
        self.live_peak = self.map.count();
    }

    fn inexact(self: *Maps, comptime what: []const u8, key: []const u8) void {
        log.err(what ++ ": the tree scope's maps are not exact (key \"{s}\"); readers walk the tree", .{key});
        self.degrade();
    }

    /// An element's distinct keys: its ID and its name (when its type reads
    /// it), each at most once.
    fn distinctKeys(facts: Facts) [2][]const u8 {
        return .{ facts.id, if (std.mem.eql(u8, facts.name, facts.id)) "" else facts.name };
    }

    /// Register an element with `facts` under each of its keys. A failed
    /// allocation degrades the maps: no half-registered element stays.
    /// `root` is the scope's root, told when a name becomes one of its
    /// named-property names (`namedPropertyChanged`).
    fn register(self: *Maps, facts: Facts, member: Link, root: *NodeBase) void {
        if (self.degraded) return;
        for (distinctKeys(facts)) |key| {
            if (key.len == 0) continue;
            const kinds = self.kindsWithKey(facts, key);
            if (kinds.count() == 0) continue;
            const became_named = self.add(kinds, key, member) catch return self.degrade();
            if (became_named) namedPropertyChanged(root, key);
        }
    }

    fn unregister(self: *Maps, facts: Facts, member: Link, root: *NodeBase) void {
        if (self.degraded) return;
        for (distinctKeys(facts)) |key| {
            if (key.len == 0) continue;
            const kinds = self.kindsWithKey(facts, key);
            if (kinds.count() == 0) continue;
            const stopped_named = self.remove(kinds, key, member);
            if (self.degraded) return;
            if (stopped_named) namedPropertyChanged(root, key);
        }
    }

    /// Degraded maps rebuilt from a walk of `root`'s tree; false when that
    /// fails too (they stay degraded).
    fn rebuild(self: *Maps, root: *NodeBase) bool {
        if (!self.degraded) return true;
        if (self.ended) return false;
        self.degraded = false;
        var at = root.firstChild();
        while (at) |node| : (at = nextInTree(node, root)) {
            const facts = factsOf(node) orelse continue;
            if (!facts.hasKeys()) continue;
            self.register(facts, Link.to(node.instance()), root);
            if (self.degraded) return false;
        }
        return true;
    }

    fn entryOf(self: *Maps, kind: Kind, key: []const u8) ?*Entry {
        if (self.totals.get(kind) == 0) return null;
        const slot = self.map.getPtr(key) orelse return null;
        const entry = slot.getPtr(kind);
        return if (entry.count == 0) null else entry;
    }
};

fn slotIsEmpty(slot: *const Slot) bool {
    for (std.enums.values(Kind)) |kind| if (slot.get(kind).count != 0) return false;
    return true;
}

fn sameLink(a: Link, b: Link) bool {
    return a.instance == b.instance and a.generation == b.generation;
}

// =============================================================================
// The owners' accessors
// =============================================================================

pub const Implementation = struct {
    document: ?*const fn (document: *runtime.Instance) ?*Maps = null,
    shadow_root: ?*const fn (shadow_root: *runtime.Instance) ?*Maps = null,
};

// process-wide: two immutable function pointers Document and ShadowRoot install once at process start (crane.Process); each reads only the object it is given, so one serves every Browser and thread
var implementation: Hook(Implementation) = .init(.{});

/// Called by Document's installHooks, once, at process start: `of` is the
/// document's maps, or null for an object that is no Document.
pub fn installDocument(of: *const fn (document: *runtime.Instance) ?*Maps) void {
    implementation.installField("document", of);
}

/// Called by ShadowRoot's installHooks, once, at process start: `of` is the
/// shadow root's maps, or null for a DocumentFragment that is no ShadowRoot.
pub fn installShadowRoot(of: *const fn (shadow_root: *runtime.Instance) ?*Maps) void {
    implementation.installField("shadow_root", of);
}

/// The maps of the tree scope whose root is `root`: a Document's or a
/// ShadowRoot's, else null (a tree rooted at an element or a plain
/// DocumentFragment is no tree scope's).
fn mapsOfRoot(root: *NodeBase) ?*Maps {
    const instance = instanceOf(root) orelse return null;
    const maps = switch (root.node_type) {
        NodeBase.DOCUMENT_NODE => (implementation.read().document orelse return null)(instance),
        NodeBase.DOCUMENT_FRAGMENT_NODE => (implementation.read().shadow_root orelse return null)(instance),
        else => return null,
    } orelse return null;
    return if (maps.ended) null else maps;
}

fn rootOf(node: *NodeBase) *NodeBase {
    var at = node;
    while (at.parent_node) |parent| at = parent;
    return at;
}

/// The node after `node` in `root`'s light tree, in tree order (preorder);
/// null past the end.
fn nextInTree(node: *NodeBase, root: *NodeBase) ?*NodeBase {
    if (node.firstChild()) |child| return child;
    var at = node;
    while (at != root) {
        if (at.next_sibling) |sibling| return sibling;
        at = at.parent_node orelse return null;
    }
    return null;
}

/// The scope of a subtree's new or old parent, found once, and only when the
/// subtree has an element with a key: most inserted nodes have none.
const LazyScope = struct {
    parent: *NodeBase,
    found: bool = false,
    maps: ?*Maps = null,
    /// The scope's root, once `get` found it.
    root: *NodeBase = undefined,

    fn get(self: *LazyScope) ?*Maps {
        if (!self.found) {
            self.found = true;
            self.root = rootOf(self.parent);
            self.maps = mapsOfRoot(self.root);
        }
        const maps = self.maps orelse return null;
        return if (maps.degraded) null else maps;
    }
};

// =============================================================================
// The mutation hooks (src/dom/mutation.zig)
// =============================================================================

/// DOM insert step 7, at the link: `node` was just linked under `parent`.
/// Its light subtree's elements join `parent`'s tree scope.
pub fn inserted(node: *NodeBase, parent: *NodeBase) void {
    var scope: LazyScope = .{ .parent = parent };
    var at: ?*NodeBase = node;
    while (at) |current| : (at = nextInTree(current, node)) {
        const facts = factsOf(current) orelse continue;
        if (!facts.hasKeys()) continue;
        const maps = scope.get() orelse return;
        maps.register(facts, Link.to(current.instance()), scope.root);
    }
}

/// DOM remove step 7, at the unlink: `node` was just unlinked from
/// `old_parent`. Its light subtree's elements leave `old_parent`'s scope.
pub fn removed(node: *NodeBase, old_parent: *NodeBase) void {
    var scope: LazyScope = .{ .parent = old_parent };
    var at: ?*NodeBase = node;
    while (at) |current| : (at = nextInTree(current, node)) {
        const facts = factsOf(current) orelse continue;
        if (!facts.hasKeys()) continue;
        const maps = scope.get() orelse return;
        maps.unregister(facts, Link.to(current.instance()), scope.root);
    }
}

/// DOM move steps 13-20, once `node` is linked under `new_parent`: its light
/// subtree's elements leave `old_parent`'s scope and join `new_parent`'s -
/// the same one, often, and the move still forgets their order. Not yet
/// reached: nothing calls mutation.move (moveBefore removes and inserts, so
/// it reaches `removed` and `inserted`), and mutation.move has never
/// compiled (docs/lessons/testing-a-hook-in-a-function-nothing-calls-has-never-compiled.md).
pub fn moved(node: *NodeBase, old_parent: *NodeBase, new_parent: *NodeBase) void {
    var old_scope: LazyScope = .{ .parent = old_parent };
    var new_scope: LazyScope = .{ .parent = new_parent };
    var at: ?*NodeBase = node;
    while (at) |current| : (at = nextInTree(current, node)) {
        const facts = factsOf(current) orelse continue;
        if (!facts.hasKeys()) continue;
        const member = Link.to(current.instance());
        if (old_scope.get()) |maps| maps.unregister(facts, member, old_scope.root);
        if (new_scope.get()) |maps| maps.register(facts, member, new_scope.root);
    }
}

// =============================================================================
// The attribute change hooks (Element's attribute change steps)
// =============================================================================

/// An element's registration, between `beginChange` and `endChange`.
pub const Change = struct {
    maps: *Maps,
    member: Link,
    /// The tree scope's root.
    root: *NodeBase,
};

/// What changed, for `beginChange`: the element's ID or its name attribute,
/// and the value it had.
pub const OldName = union(enum) {
    /// Its ID changed from this value ("" for none); its name attribute
    /// stands. The ID is read from the attribute list (lane nd2 N3:
    /// ElementData.idValue), which already holds the new value when the
    /// change steps run - so the old one is passed, as the name's is.
    id_was: []const u8,
    /// Its name attribute changed from this value ("" for none).
    was: []const u8,
};

/// Before `element`'s ID changes, or after its name attribute did: take it
/// out of its tree scope's maps as they hold it - its current ID, and
/// `old_name` or its current name. Null when it is in no tree scope. `data`
/// is the element's own (Element passes it: no lookup).
pub fn beginChange(element: *runtime.Instance, data: element_data.View, old_name: OldName) ?Change {
    var facts = factsOfData(data);
    switch (old_name) {
        .id_was => |value| facts.id = value,
        // No kind reads the name of an element of no named type.
        .was => |value| {
            if (facts.named_type == .other) return null;
            facts.name = value;
        },
    }
    const node = instance_bridge.getNodeBase(element) orelse return null;
    // A parentless element is its own tree's root, no tree scope: the
    // parser's and createElement's attributes, set before insertion.
    if (node.parent_node == null) return null;
    const root = rootOf(node);
    const maps = mapsOfRoot(root) orelse return null;
    if (maps.degraded) return null;
    const member = Link.to(element);
    if (facts.hasKeys()) maps.unregister(facts, member, root);
    return .{ .maps = maps, .member = member, .root = root };
}

/// After `element`'s ID or name changed: put it back as it is now.
pub fn endChange(data: element_data.View, change: ?Change) void {
    const taken = change orelse return;
    if (taken.maps.degraded) return;
    const facts = factsOfData(data);
    if (facts.hasKeys()) taken.maps.register(facts, taken.member, taken.root);
}

// =============================================================================
// The engine's view of a document's named properties
// =============================================================================

/// `key` became, or stopped being, one of the supported property names of
/// the document whose tree `root` is (HTML 3.1.7): its `document_named`
/// entry gained its first element or lost its last. The engine keeps a named
/// property that shadows one of the document's built-ins as an own property
/// of its wrappers (engine.documentNamedPropertyChanged; lane docfast1,
/// GitHub #559) and is told here, as Blink's HTMLDocument::AddNamedItem and
/// RemoveNamedItem tell LocalWindowProxy and Gecko's Document::AddToNameTable
/// and RemoveFromNameTable bump the generation its ICs guard. A shadow root's
/// scope keeps no named kinds, so only a document's root is ever told.
fn namedPropertyChanged(root: *NodeBase, key: []const u8) void {
    if (root.node_type != NodeBase.DOCUMENT_NODE) return;
    const document = instanceOf(root) orelse return;
    engine.documentNamedPropertyChanged(document, key) catch |err| {
        // Only memory: the shadow of a built-in's name could not be made or
        // taken away on one of the document's wrappers.
        log.warn("the engine could not follow document named property \"{s}\": {s}", .{ key, @errorName(err) });
    };
}

/// Whether `document`'s tree may have a named element (HTML 3.1.7): false
/// only when its maps are exact and hold no `document_named` key - most
/// documents - so a caller that would ask about every name it knows
/// (the engine making a document's wrapper) asks nothing.
pub fn mayHaveNamedElements(document: *runtime.Instance) bool {
    const root = instance_bridge.getNodeBase(document) orelse return false;
    if (root.parent_node != null) return false;
    const maps = mapsOfRoot(root) orelse return true;
    if (maps.degraded) return true;
    return maps.totals.get(.document_named) != 0;
}

// =============================================================================
// The readers
// =============================================================================

/// The maps of `scope_root`'s tree scope - a Document's or a ShadowRoot's -
/// rebuilt first if they were degraded; null when it is no tree scope's root
/// or they are still degraded (the caller walks), with `root` its node.
fn readableMaps(scope_root: *runtime.Instance) ?struct { maps: *Maps, root: *NodeBase } {
    const root = instance_bridge.getNodeBase(scope_root) orelse return null;
    if (root.parent_node != null) return null;
    const maps = mapsOfRoot(root) orelse return null;
    if (!maps.rebuild(root)) return null;
    return .{ .maps = maps, .root = root };
}

/// The first element of `root`'s light tree, in tree order, with `key` as a
/// `kind`; with `after` set, the first one after `after` instead.
fn findFrom(root: *NodeBase, start: ?*NodeBase, kind: Kind, key: []const u8) ?*NodeBase {
    var at = if (start) |node| nextInTree(node, root) else root.firstChild();
    while (at) |node| : (at = nextInTree(node, root)) {
        const facts = factsOf(node) orelse continue;
        if (hasKey(facts, kind, key)) return node;
    }
    return null;
}

/// What a reader is told about one key: how many elements have it (2 meaning
/// "two or more" when the maps could not be read and the tree was walked),
/// and the first of them in tree order - always for getElementById, and for
/// a named reader only when there is exactly one (several make a
/// collection, which finds its own order).
pub const Answer = struct {
    count: u32 = 0,
    first: ?*runtime.Instance = null,
};

/// The answer for (`kind`, `key`) in `root`'s maps: the remembered first, or
/// a walk to it (with `first_of_several` unset, none when there are several).
/// Null when the maps were found inexact (the caller walks).
fn answerFrom(maps: *Maps, root: *NodeBase, kind: Kind, key: []const u8, first_of_several: bool) ?Answer {
    const entry = maps.entryOf(kind, key) orelse return .{};
    if (entry.count > 1 and !first_of_several) return .{ .count = entry.count };
    if (entry.first) |link| {
        if (link.get()) |element| return .{ .count = entry.count, .first = element };
        maps.inexact("a remembered element is gone", key);
        return null;
    }
    const found = findFrom(root, null, kind, key) orelse {
        maps.inexact("no element has a kept key", key);
        return null;
    };
    const element = found.instance();
    entry.first = Link.to(element);
    return .{ .count = entry.count, .first = element };
}

/// The answer from a walk of `root`'s tree, counting to two.
fn walkAnswer(root: *NodeBase, kind: Kind, key: []const u8) Answer {
    const first = findFrom(root, null, kind, key) orelse return .{};
    const second = findFrom(root, first, kind, key);
    return .{ .count = if (second == null) 1 else 2, .first = instanceOf(first) };
}

/// getElementById's answer for `scope_root`'s tree scope.
pub const ById = union(enum) {
    /// No maps answer for this root - a plain DocumentFragment, or maps that
    /// could not be rebuilt: walk the tree.
    unindexed,
    found: ?*runtime.Instance,
};

/// DOM 4.2.4 getElementById for a Document or a ShadowRoot: "the first
/// element, in tree order, within this's descendants, whose ID is
/// elementId". `id` is not empty.
pub fn elementById(scope_root: *runtime.Instance, id: []const u8) ById {
    const readable = readableMaps(scope_root) orelse return .unindexed;
    const answer = answerFrom(readable.maps, readable.root, .id, id, true) orelse return .{ .found = walkAnswer(readable.root, .id, id).first };
    return .{ .found = answer.first };
}

/// What a selector query's ID path (dom.selector_matching `IdPlan`, lane
/// perf2) reads of one ID in a tree scope: how many of its elements have the
/// ID, the first in tree order, and - asked for, with several - all of them
/// in tree order (Blink's TreeScope GetAllElementsById), borrowed until the
/// maps next change.
pub const IdElements = struct {
    count: u32 = 0,
    first: ?*runtime.Instance = null,
    ordered: []const Link = &.{},
};

/// `IdElements` for `id` in the tree scope whose root is `root` (a
/// Document's or a ShadowRoot's). Null when `root` is no tree scope's root
/// or its maps cannot answer exactly (degraded, or found inexact on the
/// way): the caller walks the tree, as every reader does.
pub fn idElements(root: *NodeBase, id: []const u8, all: bool) ?IdElements {
    if (root.parent_node != null or id.len == 0) return null;
    const maps = mapsOfRoot(root) orelse return null;
    if (!maps.rebuild(root)) return null;
    const entry = maps.entryOf(.id, id) orelse return .{};
    if (all and entry.count > 1) {
        const list = orderedFrom(maps, root, .id, id) orelse return null;
        return .{ .count = @intCast(list.len), .first = list[0].get(), .ordered = list };
    }
    const answer = answerFrom(maps, root, .id, id, true) orelse return null;
    return .{ .count = answer.count, .first = answer.first };
}

/// The named elements (`.document`) or named-object elements (`.window`) of
/// `document`'s tree named `name`: how many, and the element when there is
/// exactly one.
pub fn named(document: *runtime.Instance, kind: NamedKind, name: []const u8) Answer {
    if (name.len == 0) return .{};
    const root = instance_bridge.getNodeBase(document) orelse return .{};
    const map_kind = kind.kind() orelse {
        // `.all`: a walk, counting to two.
        const first = findAllFrom(root, null, name) orelse return .{};
        const second = findAllFrom(root, first, name);
        return .{ .count = if (second == null) 1 else 2, .first = instanceOf(first) };
    };
    const readable = readableMaps(document) orelse return walkAnswer(root, map_kind, name);
    return answerFrom(readable.maps, readable.root, map_kind, name, false) orelse walkAnswer(readable.root, map_kind, name);
}

/// Whether `name` is one of `document`'s named elements' (or its Window's
/// named-object elements') names: WebIDL's "is P a supported property
/// name?", for one P.
pub fn isNamed(document: *runtime.Instance, kind: NamedKind, name: []const u8) bool {
    if (name.len == 0) return false;
    const root = instance_bridge.getNodeBase(document) orelse return false;
    const map_kind = kind.kind() orelse return findAllFrom(root, null, name) != null;
    const readable = readableMaps(document) orelse return findFrom(root, null, map_kind, name) != null;
    return readable.maps.entryOf(map_kind, name) != null;
}

/// Add each of `document`'s elements named `name` as a `kind`, in tree
/// order, with `add(context, element)`: a named-property collection's
/// contents. From the maps' ordered list, built once per change of the
/// name's elements; from a walk when the maps cannot be read.
pub fn collectNamed(
    document: *runtime.Instance,
    kind: NamedKind,
    name: []const u8,
    context: anytype,
    comptime add: anytype,
) !void {
    if (name.len == 0) return;
    const root = instance_bridge.getNodeBase(document) orelse return;
    const map_kind = kind.kind() orelse {
        // `.all`: a walk.
        var at = findAllFrom(root, null, name);
        while (at) |node| : (at = findAllFrom(root, node, name)) try add(context, node.instance());
        return;
    };
    if (readableMaps(document)) |readable| {
        if (orderedFrom(readable.maps, readable.root, map_kind, name)) |list| {
            for (list) |link| try add(context, link.get().?);
            return;
        }
    }
    var at = findFrom(root, null, map_kind, name);
    while (at) |node| : (at = findFrom(root, node, map_kind, name)) try add(context, node.instance());
}

/// The entry's elements in tree order (Blink GetAllElementsById): kept,
/// built by a walk from its first, or null when it cannot be built (no
/// memory, or the maps were found inexact) and the caller walks. Borrowed
/// until the maps next change.
fn orderedFrom(maps: *Maps, root: *NodeBase, kind: Kind, key: []const u8) ?[]const Link {
    const entry = maps.entryOf(kind, key) orelse return &.{};
    if (entry.ordered) |list| {
        for (list) |link| if (link.get() == null) {
            maps.inexact("a remembered element is gone", key);
            return null;
        };
        return list;
    }
    const list = maps.allocator.alloc(Link, entry.count) catch return null;
    // From the first when it is known (Blink starts its walk there too):
    // nothing before it has the key.
    const known_first: ?*NodeBase = if (entry.first) |link| (if (link.get()) |element| instance_bridge.getNodeBase(element) else null) else null;
    var filled: usize = 0;
    var at = known_first orelse findFrom(root, null, kind, key);
    while (at) |node| : (at = findFrom(root, node, kind, key)) {
        if (filled == list.len) break;
        list[filled] = Link.to(node.instance());
        filled += 1;
    }
    // Fewer elements than the count, or more (the loop stopped on one):
    // the maps are not exact.
    if (filled != list.len or at != null) {
        maps.allocator.free(list);
        maps.inexact("the tree's elements do not match a kept count", key);
        return null;
    }
    entry.ordered = list;
    entry.first = list[0];
    return list;
}

/// HTML 3.1.7 a Document's supported property names (`.document`), or the
/// element-contributed part of a Window's (`.window`): for each element of
/// `document`'s tree in tree order, its ID and then its name when they make
/// it a named element, later duplicates ignored. Owned by `allocator`. A
/// walk - only enumeration asks - and none when the maps hold no name.
pub fn supportedNames(document: *runtime.Instance, kind: NamedKind, allocator: std.mem.Allocator) ![]runtime.DOMString {
    const root = instance_bridge.getNodeBase(document) orelse return &.{};
    const map_kind = kind.kind();
    if (map_kind) |k| {
        if (readableMaps(document)) |readable| {
            if (readable.maps.totals.get(k) == 0) return &.{};
        }
    }
    var names: std.ArrayList(runtime.DOMString) = .empty;
    errdefer {
        for (names.items) |*name| name.deinit(allocator);
        names.deinit(allocator);
    }
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    defer seen.deinit(allocator);
    var at = root.firstChild();
    while (at) |node| : (at = nextInTree(node, root)) {
        const keys = if (map_kind) |k| keysOf(factsOf(node) orelse continue, k) else allKeysOf(node) orelse continue;
        for (keys) |key| {
            if (key.len == 0) continue;
            const gop = try seen.getOrPut(allocator, key);
            if (gop.found_existing) continue;
            // The set borrows the element's own string: nothing runs script
            // during the walk, so none changes before it ends.
            var copy = try runtime.DOMString.initDupe(allocator, key);
            errdefer copy.deinit(allocator);
            try names.append(allocator, copy);
        }
    }
    return names.toOwnedSlice(allocator);
}

// =============================================================================
// The named-property collections a document keeps (weakly)
// =============================================================================

fn documentMaps(document: *runtime.Instance) ?*Maps {
    const maps = (implementation.read().document orelse return null)(document) orelse return null;
    return if (maps.ended) null else maps;
}

/// The collection `document`'s `kind` named getter made for `name` before,
/// while its wrapper lives; null for none (a gone one's link is dropped).
pub fn cachedCollection(document: *runtime.Instance, kind: NamedKind, name: []const u8) ?*runtime.Instance {
    const maps = documentMaps(document) orelse return null;
    const collections = maps.collections.getPtr(name) orelse return null;
    const slot = collections.of(kind);
    if (slot.*) |link| {
        if (link.get()) |collection| return collection;
        slot.* = null;
    }
    if (!collections.live()) {
        const owned = maps.collections.getKey(name).?;
        _ = maps.collections.remove(name);
        maps.allocator.free(owned);
    }
    return null;
}

/// Remember `collection` as `document`'s `kind` named collection for `name`.
/// When the cache has grown to its sweep size, the names whose collections
/// are all gone go first, and the next sweep waits for twice what stays
/// (never under 16). Out of memory, it is not remembered: the next read
/// makes another.
pub fn rememberCollection(document: *runtime.Instance, kind: NamedKind, name: []const u8, collection: *runtime.Instance) void {
    const maps = documentMaps(document) orelse return;
    if (maps.collections.count() >= maps.sweep_at) sweepCollections(maps);
    const gop = maps.collections.getOrPut(maps.allocator, name) catch return;
    if (!gop.found_existing) {
        gop.key_ptr.* = maps.allocator.dupe(u8, name) catch {
            maps.collections.removeByPtr(gop.key_ptr);
            return;
        };
        gop.value_ptr.* = .{};
    }
    gop.value_ptr.of(kind).* = Link.to(collection);
}

fn sweepCollections(maps: *Maps) void {
    var gone: std.ArrayList([]const u8) = .empty;
    defer gone.deinit(maps.allocator);
    var it = maps.collections.iterator();
    while (it.next()) |kv| {
        if (!kv.value_ptr.live()) gone.append(maps.allocator, kv.key_ptr.*) catch break;
    }
    for (gone.items) |name| {
        _ = maps.collections.remove(name);
        maps.allocator.free(name);
    }
    maps.sweep_at = @max(16, 2 * maps.collections.count());
}

/// HTML 3.1.7 / 7.2.2.3 step 4: the live named-property collection of
/// `document` for `name` - the one made before, while its wrapper lives,
/// else a new one, remembered. The caller hands it to script, whose wrapper
/// then owns it (or, natively, frees it itself).
pub fn namedCollection(document: *runtime.Instance, kind: NamedKind, name: []const u8) !*runtime.Instance {
    if (cachedCollection(document, kind, name)) |collection| return collection;
    const interfaces = @import("interfaces");
    const allocator = if (documentMaps(document)) |maps| maps.allocator else document.ctx.allocator;
    const collection = try interfaces.HTMLCollection.init(allocator, document.ctx);
    errdefer interfaces.HTMLCollection.deinit(collection);
    try live_collections.namedItems(collection, document, kind, name);
    rememberCollection(document, kind, name, collection);
    return collection;
}

/// How many names `document`'s collection cache holds (tests).
pub fn cachedCollectionNames(document: *runtime.Instance) usize {
    const maps = documentMaps(document) orelse return 0;
    return maps.collections.count();
}

// =============================================================================
// The getElementsBy* lists and the parsed selectors a document keeps (lane perf2)
// =============================================================================

/// Which of DOM's and HTML's lists by argument a kept list is: Blink's
/// CollectionType / NodeListType in NodeListsNodeData's key.
pub const ListKind = enum(u8) {
    /// getElementsByClassName (Blink kClassCollectionType).
    class_names,
    /// getElementsByTagName (kTagCollectionType).
    qualified_name,
    /// getElementsByTagNameNS (kTagCollectionNSType).
    namespace_local_name,
    /// getElementsByName (kNameNodeListType): a NodeList.
    elements_by_name,
};

/// A kept list's key: its kind, its root (by link: an address reissued to
/// another node is another key) and its argument. Blink's
/// NodeListsNodeData keys (type, name) on the root node itself; a document
/// keeps every root's here, under its current node document (so a root
/// adopted elsewhere starts over there, as DOM's "as long as root's node
/// document's type has not changed" allows).
pub const ListKey = struct {
    kind: ListKind,
    root: *runtime.Instance,
    root_generation: u64,
    /// getElementsByTagNameNS's namespace after DOM 4.2.6 step 1 ("" is
    /// null): `namespace` is meaningful only with `has_namespace`.
    has_namespace: bool = false,
    namespace: []const u8 = "",
    name: []const u8,
};

const ListKeyContext = struct {
    /// The fixed-size fields folded into the seed, then one pass of Wyhash
    /// over the name (and one over the namespace, when there is one). Every
    /// getElementsBy* call hashes its key (`cachedList`): the streaming
    /// hasher this replaced fed each field through its 48-byte buffer, a
    /// copy and an update per field and a final, about 450 of the 6,200
    /// instructions of a getElementsByName iteration (Linux, main e23fab0d3;
    /// lane gebn1, GitHub #595). Each string's one-shot hash takes its
    /// length, so ("ab", "c") and ("a", "bc") stay apart; `eql` decides.
    pub fn hash(_: ListKeyContext, key: ListKey) u64 {
        const fixed: u64 = @intFromPtr(key.root) ^ (key.root_generation *% 0x9E3779B97F4A7C15) ^
            (@as(u64, @backingInt(key.kind)) << 56) ^ (@as(u64, @intFromBool(key.has_namespace)) << 48);
        const of_name = std.hash.Wyhash.hash(fixed, key.name);
        return if (key.namespace.len == 0) of_name else std.hash.Wyhash.hash(of_name, key.namespace);
    }

    pub fn eql(_: ListKeyContext, a: ListKey, b: ListKey) bool {
        return a.kind == b.kind and a.root == b.root and a.root_generation == b.root_generation and
            a.has_namespace == b.has_namespace and std.mem.eql(u8, a.namespace, b.namespace) and
            std.mem.eql(u8, a.name, b.name);
    }
};

/// A document's query caches (`Maps.query_caches`).
pub const QueryCaches = struct {
    /// The getElementsBy* lists by root and argument, each by link: a WEAK
    /// cache, as Blink's NodeListsNodeData (WeakMember) and Gecko's
    /// nsContentList hashtables are. The wrapper cache owns a list; a link
    /// that no longer reads its list (collected, its slot freed) answers
    /// nothing and is dropped. Keys own their strings.
    // tombstones: written only when script asks for a (root, argument) whose list is gone or was never made, and swept only past twice what stayed (`lists_sweep_at`)
    lists: std.HashMapUnmanaged(ListKey, Link, ListKeyContext, std.hash_map.default_max_load_percentage) = .empty,
    /// The size at which keeping a list first sweeps out the gone ones.
    lists_sweep_at: u32 = 16,
    /// The parsed selectors, by their text: Blink's SelectorQueryCache.
    selectors: @import("selector").SelectorQueryCache,
    /// The query index at the tree version it was built at (dom.query_index;
    /// lane qperf1): read only at that version.
    index: query_index.Slot = .{},
    /// The image maps (dom.image_maps; GitHub #624).
    image_maps: image_maps.Slot = .{},

    fn deinit(self: *QueryCaches, allocator: std.mem.Allocator) void {
        var keys = self.lists.keyIterator();
        while (keys.next()) |key| freeKeyStrings(allocator, key.*);
        self.lists.deinit(allocator);
        self.selectors.deinit();
        self.index.deinit();
        self.image_maps.deinit();
    }
};

fn freeKeyStrings(allocator: std.mem.Allocator, key: ListKey) void {
    allocator.free(key.name);
    if (key.namespace.len != 0) allocator.free(key.namespace);
}

/// `document`'s query caches, made on first use; null for no live document
/// (or one whose teardown began), or out of memory: the caller does without.
fn queryCaches(document: *runtime.Instance) ?*QueryCaches {
    const maps = documentMaps(document) orelse return null;
    if (maps.query_caches) |caches| return caches;
    const caches = maps.allocator.create(QueryCaches) catch return null;
    caches.* = .{ .selectors = .init(maps.allocator) };
    maps.query_caches = caches;
    return caches;
}

/// The list `document` keeps for `key`, while it lives; null for none (a
/// gone one's entry is dropped). `document` is the root's node document.
pub fn cachedList(document: *runtime.Instance, key: ListKey) ?*runtime.Instance {
    const maps = documentMaps(document) orelse return null;
    const caches = maps.query_caches orelse return null;
    const entry = caches.lists.getEntry(key) orelse return null;
    if (entry.value_ptr.get()) |list| return list;
    const owned = entry.key_ptr.*;
    caches.lists.removeByPtr(entry.key_ptr);
    freeKeyStrings(maps.allocator, owned);
    return null;
}

/// Keep `list` as `document`'s list for `key`. When the cache has grown to
/// its sweep size, the gone lists (and those of gone roots) go first, and
/// the next sweep waits for twice what stays (never under 16). Out of
/// memory, it is not kept: the next call makes another.
pub fn rememberList(document: *runtime.Instance, key: ListKey, list: *runtime.Instance) void {
    const caches = queryCaches(document) orelse return;
    const allocator = documentMaps(document).?.allocator;
    if (caches.lists.count() >= caches.lists_sweep_at) sweepLists(caches, allocator);
    const gop = caches.lists.getOrPut(allocator, key) catch return;
    if (!gop.found_existing) {
        const name = allocator.dupe(u8, key.name) catch {
            caches.lists.removeByPtr(gop.key_ptr);
            return;
        };
        const namespace: []const u8 = if (key.namespace.len == 0) "" else allocator.dupe(u8, key.namespace) catch {
            allocator.free(name);
            caches.lists.removeByPtr(gop.key_ptr);
            return;
        };
        gop.key_ptr.* = key;
        gop.key_ptr.name = name;
        gop.key_ptr.namespace = namespace;
    }
    gop.value_ptr.* = Link.to(list);
}

fn sweepLists(caches: *QueryCaches, allocator: std.mem.Allocator) void {
    var gone: std.ArrayList(ListKey) = .empty;
    defer gone.deinit(allocator);
    var it = caches.lists.iterator();
    while (it.next()) |kv| {
        const root_live = runtime.SlabAllocator.generationOf(kv.key_ptr.root) == kv.key_ptr.root_generation;
        if (!root_live or kv.value_ptr.get() == null) gone.append(allocator, kv.key_ptr.*) catch break;
    }
    for (gone.items) |key| {
        _ = caches.lists.remove(key);
        freeKeyStrings(allocator, key);
    }
    caches.lists_sweep_at = @max(16, 2 * caches.lists.count());
}

/// How many getElementsBy* lists `document` keeps (tests).
pub fn cachedLiveCollections(document: *runtime.Instance) usize {
    const maps = documentMaps(document) orelse return 0;
    const caches = maps.query_caches orelse return 0;
    return caches.lists.count();
}

/// `document`'s parsed-selector cache, made on first use; null when it has
/// none to give (the caller parses for the one call).
pub fn selectorCache(document: *runtime.Instance) ?*@import("selector").SelectorQueryCache {
    const caches = queryCaches(document) orelse return null;
    return &caches.selectors;
}

/// `document`'s query index at its current tree version (dom.query_index):
/// the lists queries have asked for at this version - made empty on the
/// first ask - or null with no live document, no version, or no memory.
/// Borrowed until the tree next changes; the caller runs no script while it
/// reads it.
pub fn queryIndex(document: *runtime.Instance) ?*query_index.Index {
    const version = live_collections.treeVersion(document) orelse return null;
    const caches = queryCaches(document) orelse return null;
    const maps = documentMaps(document) orelse return null;
    return caches.index.current(maps.allocator, runtime.BrowserScope.ofInstance(document), version);
}

/// `document`'s image maps at its current tree version (dom.image_maps;
/// GitHub #624), made by one walk on the first question at a version; null
/// with no live document, no version or no memory (the caller walks
/// itself). Borrowed until the tree next changes: the caller runs no script
/// while it reads it.
pub fn imageMaps(document: *runtime.Instance) ?*image_maps.Index {
    const version = live_collections.treeVersion(document) orelse return null;
    const caches = queryCaches(document) orelse return null;
    const maps = documentMaps(document) orelse return null;
    return caches.image_maps.current(maps.allocator, version, document);
}

/// A walk of `document`'s tree for an image-map question (Debug counts:
/// dom.image_maps).
pub fn noteImageMapWalk(document: *runtime.Instance) void {
    if (builtin.mode != .debug) return;
    const caches = queryCaches(document) orelse return;
    caches.image_maps.noteWalk();
}

/// `document`'s image-map counts (Debug; tests).
pub fn imageMapCounts(document: *runtime.Instance) image_maps.Counts {
    const maps = documentMaps(document) orelse return .{};
    const caches = maps.query_caches orelse return .{};
    return caches.image_maps.countsNow();
}

/// Whether `document`'s query index holds a list now, at any version
/// (tests).
pub fn hasQueryIndex(document: *runtime.Instance) bool {
    return queryIndexStats(document).lists > 0;
}

/// What `document`'s query index holds now (tests).
pub fn queryIndexStats(document: *runtime.Instance) query_index.Stats {
    const maps = documentMaps(document) orelse return .{};
    const caches = maps.query_caches orelse return .{};
    const index = caches.index.index orelse return .{};
    return index.stats();
}

/// How many parsed selectors `document` keeps (tests).
pub fn cachedSelectors(document: *runtime.Instance) usize {
    const maps = documentMaps(document) orelse return 0;
    const caches = maps.query_caches orelse return 0;
    return caches.selectors.count();
}

// =============================================================================
// What tests read
// =============================================================================

/// How `scope_root`'s maps stand, for tests: null when it is no tree scope's
/// root.
pub const Inspection = struct {
    degraded: bool,
    keys: usize,
    count: u32,
    first_known: bool,
};

pub fn inspect(scope_root: *runtime.Instance, kind: Kind, key: []const u8) ?Inspection {
    const root = instance_bridge.getNodeBase(scope_root) orelse return null;
    const maps = mapsOfRoot(root) orelse return null;
    const entry: ?*Entry = if (maps.degraded) null else maps.entryOf(kind, key);
    return .{
        .degraded = maps.degraded,
        .keys = maps.map.count() - maps.empty_slots,
        .count = if (entry) |e| e.count else 0,
        .first_known = if (entry) |e| e.first != null else false,
    };
}

/// How `scope_root`'s key map stands as a hash table, for tests: its slot
/// counts and the mean slots a miss walks (infra.tombstones); null when it
/// is no tree scope's root.
pub const TableInspection = struct {
    slots: tombstones.SlotCounts,
    mean_miss: usize,
};

pub fn inspectTable(scope_root: *runtime.Instance) ?TableInspection {
    const root = instance_bridge.getNodeBase(scope_root) orelse return null;
    const maps = mapsOfRoot(root) orelse return null;
    return .{ .slots = tombstones.slotCounts(&maps.map), .mean_miss = tombstones.meanMissProbe(&maps.map) };
}

/// Make `scope_root`'s maps - still empty - allocate from `allocator`, so a
/// test can fail their allocations alone.
pub fn useAllocatorForTest(scope_root: *runtime.Instance, allocator: std.mem.Allocator) void {
    const root = instance_bridge.getNodeBase(scope_root) orelse return;
    const maps = mapsOfRoot(root) orelse return;
    invariant.assert(maps.map.count() == 0 and maps.collections.count() == 0 and maps.query_caches == null, @src());
    maps.map.deinit(maps.allocator);
    maps.map = .empty;
    maps.collections.deinit(maps.allocator);
    maps.collections = .empty;
    maps.allocator = allocator;
}

/// The elements `scope_root`'s tree scope has with `key` as a `kind`, in
/// tree order, as the maps answer (rebuilding or walking as readers do);
/// owned by `allocator`. For tests comparing the maps with a walk.
pub fn elementsFor(scope_root: *runtime.Instance, kind: Kind, key: []const u8, allocator: std.mem.Allocator) ![]*runtime.Instance {
    var list: std.ArrayList(*runtime.Instance) = .empty;
    errdefer list.deinit(allocator);
    const root = instance_bridge.getNodeBase(scope_root) orelse return list.toOwnedSlice(allocator);
    if (readableMaps(scope_root)) |readable| {
        if (orderedFrom(readable.maps, readable.root, kind, key)) |links| {
            for (links) |link| try list.append(allocator, link.get().?);
            return list.toOwnedSlice(allocator);
        }
    }
    var at = findFrom(root, null, kind, key);
    while (at) |node| : (at = findFrom(root, node, kind, key)) try list.append(allocator, node.instance());
    return list.toOwnedSlice(allocator);
}

test "keysOf follows HTML's named element and named object rules" {
    const img: Facts = .{ .named_type = .img, .id = "i", .name = "n" };
    try std.testing.expectEqualStrings("i", keysOf(img, .document_named)[0]);
    try std.testing.expectEqualStrings("n", keysOf(img, .document_named)[1]);
    // An img's ID names it only while it has a non-empty name.
    const nameless_img: Facts = .{ .named_type = .img, .id = "i", .name = "" };
    try std.testing.expectEqualStrings("", keysOf(nameless_img, .document_named)[0]);
    try std.testing.expectEqualStrings("i", keysOf(nameless_img, .window_named)[0]);
    // An iframe is a named element by name, but a Window's named object only
    // by ID (its name is its navigable's target name's business).
    const iframe: Facts = .{ .named_type = .iframe, .id = "i", .name = "n" };
    try std.testing.expectEqualStrings("", keysOf(iframe, .document_named)[0]);
    try std.testing.expectEqualStrings("n", keysOf(iframe, .document_named)[1]);
    try std.testing.expectEqualStrings("i", keysOf(iframe, .window_named)[0]);
    try std.testing.expectEqualStrings("", keysOf(iframe, .window_named)[1]);
    // A div is named by nothing in a document, by its ID in a window.
    const div: Facts = .{ .named_type = .other, .id = "d", .name = "" };
    try std.testing.expectEqualStrings("", keysOf(div, .document_named)[0]);
    try std.testing.expectEqualStrings("d", keysOf(div, .window_named)[0]);
    // An ID equal to the name registers once.
    const object: Facts = .{ .named_type = .object, .id = "same", .name = "same" };
    try std.testing.expectEqualStrings("same", keysOf(object, .document_named)[0]);
    try std.testing.expectEqualStrings("", keysOf(object, .document_named)[1]);
}

test "a kept list's key hashes each of its parts: kind, root, generation, namespace and name" {
    const context: ListKeyContext = .{};
    // Two roots by address only: a key's root is never read through.
    const a: *runtime.Instance = @ptrFromInt(0x10000);
    const b: *runtime.Instance = @ptrFromInt(0x20000);
    const base: ListKey = .{ .kind = .elements_by_name, .root = a, .root_generation = 7, .name = "f1" };
    const same: ListKey = .{ .kind = .elements_by_name, .root = a, .root_generation = 7, .name = "f1" };
    try std.testing.expectEqual(context.hash(base), context.hash(same));
    try std.testing.expect(context.eql(base, same));
    const others = [_]ListKey{
        .{ .kind = .class_names, .root = a, .root_generation = 7, .name = "f1" },
        .{ .kind = .elements_by_name, .root = b, .root_generation = 7, .name = "f1" },
        .{ .kind = .elements_by_name, .root = a, .root_generation = 8, .name = "f1" },
        .{ .kind = .elements_by_name, .root = a, .root_generation = 7, .name = "f2" },
        .{ .kind = .elements_by_name, .root = a, .root_generation = 7, .name = "f1", .has_namespace = true },
        .{ .kind = .namespace_local_name, .root = a, .root_generation = 7, .name = "f1", .has_namespace = true, .namespace = "urn:x" },
    };
    for (others) |other| {
        try std.testing.expect(context.hash(other) != context.hash(base));
        try std.testing.expect(!context.eql(other, base));
    }
    // A split moved between the namespace and the name is another key.
    const ab_c: ListKey = .{ .kind = .namespace_local_name, .root = a, .root_generation = 7, .has_namespace = true, .namespace = "ab", .name = "c" };
    const a_bc: ListKey = .{ .kind = .namespace_local_name, .root = a, .root_generation = 7, .has_namespace = true, .namespace = "a", .name = "bc" };
    try std.testing.expect(context.hash(ab_c) != context.hash(a_bc));
    try std.testing.expect(!context.eql(ab_c, a_bc));
}
