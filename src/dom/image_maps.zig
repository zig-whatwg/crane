//! A document's image maps (GitHub #624): which <map> an <img>'s usemap
//! names, and which image uses an <area>'s map - asked by the accessibility
//! tree (an area's hidden checks, accessibility.imageForArea) and by focus
//! (an area's focusability, html focus.isImageMapAreaFocusable), each time
//! for every area of the page. Each question used to walk the document from
//! its root, once for the images and once more per image for its map, so a
//! tree of a page whose map came late cost areas times nodes: 100 areas
//! after 10,000 paragraphs tripled getFullAXTree.
//!
//! VALID AT ONE TREE VERSION, as the query index is (dom.query_index; lane
//! qperf1): the first question at a version walks the document's light tree
//! once and keeps its maps' keys and its images with a usemap hash-name, in
//! tree order, each with its map; every question at that version reads them;
//! any mutation moves the version (refcount.treeVersion: an insertion, a
//! removal, an attribute change) and the next question walks again. The
//! elements are kept as bare pointers and read only at the version they were
//! found at: a node is freed only after the removal that moved the version.
//! Nothing holds them, so the index keeps no node alive.
//!
//! How the engines answer it - none walks the document per area:
//! - Blink: HTMLAreaElement::ImageElement (core/html/html_area_element.cc)
//!   takes the nearest ancestor <map>; HTMLMapElement::ImageElement
//!   (html_map_element.cc) iterates the document's images() collection,
//!   cached between mutations, for the first <img> whose usemap matches the
//!   map's name or id (MatchesUseMap).
//! - WebKit: HTMLMapElement::imageElement asks TreeScope::imageElementByUsemap
//!   (Source/WebCore/dom/TreeScope.cpp), an index of images by usemap name -
//!   and of maps by name and id, a TreeScopeOrderedMap - kept on every
//!   insertion, removal and name, id or usemap change (addImageMap,
//!   addImageElementByUsemap).
//! - Gecko: the other way round. nsImageLoadingContent::FindImageMap
//!   (dom/base/nsImageLoadingContent.cpp) searches Document::ImageMapList, a
//!   cached live list of the document's maps, for an image's map, and the
//!   accessibility tree makes an area's accessible a child of its image's
//!   (accessible/html/HTMLImageMapAccessible.cpp): no area looks for its
//!   image.
//! Crane makes the index again at a new version instead of keeping it on
//! every mutation as WebKit does: an image-map question is rare next to a
//! mutation (only areas ask, and only a tree build or a focus check), and
//! upkeep in the mutation steps is a cost every page pays - the query
//! index's ruling turned down per-mutation upkeep that cost 1.5-8.5% on the
//! DOM mutation rows ([ruling qperf1-13]). Blink's cached collection is the
//! same trade.
//!
//! The rule (HTML 2.3.9, "rules for parsing a hash-name reference", as
//! Crane applies it): an image's map is the first <map> in tree order whose
//! id or name attribute is the part of the image's usemap after its first
//! "#", when that part is not empty. Attributes are the null-namespace ones
//! the spec's "has an id attribute" means (focus read them by qualified
//! name before the index: an attribute set in a namespace with no prefix
//! counted there).
//!
//! A Document's tree only: an area in a shadow tree or a detached tree asks
//! with its callers' own walk (rare; the query index too covers only the
//! document's light tree).
//!
//! Debug builds count the whole-tree walks image-map questions make and the
//! questions the index answers, per document (`Counts`).

const std = @import("std");
const builtin = @import("builtin");
const runtime = @import("runtime");
const NodeBase = @import("node_base.zig").NodeBase;
const element_data = @import("element_data.zig");
const bridge = @import("instance_bridge.zig");
const Instance = runtime.Instance;

const html_namespace = "http://www.w3.org/1999/xhtml";

/// Debug builds: the walks of a document's tree image-map questions made,
/// and the questions the index answered.
pub const Counts = struct {
    walks: usize = 0,
    lookups: usize = 0,
};

/// `element`'s attribute `name` in no namespace - what the spec's "has a
/// name attribute" means - or null.
pub fn attribute(element: *Instance, name: []const u8) ?[]const u8 {
    const data = element_data.of(element) orelse return null;
    return if (data.findAttribute(null, name)) |a| a.value else null;
}

/// The part of `usemap` after its first "#", or null when it has none or
/// it is empty (a hash-name reference that names nothing).
pub fn hashName(usemap: []const u8) ?[]const u8 {
    const hash = std.mem.indexOfScalar(u8, usemap, '#') orelse return null;
    const name = usemap[hash + 1 ..];
    return if (name.len == 0) null else name;
}

/// A document's image maps at one tree version.
pub const Index = struct {
    arena: std.heap.ArenaAllocator,
    version: u64,
    /// For each key - a map's id and its name - the first map in tree order
    /// that has it. Keys are copies, in the arena.
    maps: std.StringHashMapUnmanaged(*Instance) = .empty,
    /// The <img> elements with a usemap hash-name, in tree order, each with
    /// the map it names (null: none).
    images: []const Image = &.{},

    pub const Image = struct {
        element: *Instance,
        map: ?*Instance,
    };

    fn deinit(self: *Index) void {
        self.arena.deinit();
    }

    /// The first image, in tree order, whose map is `map`.
    pub fn imageOf(self: *const Index, map: *Instance) ?*Instance {
        for (self.images) |image| if (image.map == map) return image.element;
        return null;
    }

    /// The map a usemap hash-name names: the first map in tree order whose
    /// id or name it is.
    pub fn mapNamed(self: *const Index, name: []const u8) ?*Instance {
        return self.maps.get(name);
    }

    /// One walk of `document`'s light tree, in tree order.
    fn build(self: *Index, document: *Instance) error{OutOfMemory}!void {
        const allocator = self.arena.allocator();
        const root = bridge.getNodeBase(document) orelse return;
        const Pending = struct { element: *Instance, name: []const u8 };
        var images: std.ArrayList(Pending) = .empty;
        var at: ?*NodeBase = root;
        while (at) |node| : (at = following(node, root)) {
            const element = bridge.getInstanceTyped(Instance, node) orelse continue;
            const data = element_data.of(element) orelse continue;
            if (!std.mem.eql(u8, data.namespaceSlice() orelse "", html_namespace)) continue;
            const local = data.localName();
            if (std.mem.eql(u8, local, "map")) {
                for ([_][]const u8{ "id", "name" }) |key| {
                    const value = (data.findAttribute(null, key) orelse continue).value;
                    const entry = try self.maps.getOrPut(allocator, value);
                    if (entry.found_existing) continue;
                    entry.key_ptr.* = try allocator.dupe(u8, value);
                    entry.value_ptr.* = element;
                }
            } else if (std.mem.eql(u8, local, "img")) {
                const usemap = (data.findAttribute(null, "usemap") orelse continue).value;
                const name = hashName(usemap) orelse continue;
                try images.append(allocator, .{ .element = element, .name = try allocator.dupe(u8, name) });
            }
        }
        const resolved = try allocator.alloc(Image, images.items.len);
        for (images.items, resolved) |pending, *image| image.* = .{ .element = pending.element, .map = self.maps.get(pending.name) };
        self.images = resolved;
    }
};

/// The node after `node` in tree order within `root`'s light tree.
fn following(node: *NodeBase, root: *NodeBase) ?*NodeBase {
    if (node.firstChild()) |child| return child;
    var current = node;
    while (current != root) {
        if (current.next_sibling) |sibling| return sibling;
        current = current.parent_node orelse return null;
    }
    return null;
}

/// The image maps' place in a document's query caches (tree_ordered_map
/// QueryCaches): the index of the current tree version.
pub const Slot = struct {
    index: ?*Index = null,
    counts: if (builtin.mode == .debug) Counts else void = if (builtin.mode == .debug) .{} else {},

    pub fn deinit(self: *Slot) void {
        self.drop();
    }

    fn drop(self: *Slot) void {
        const index = self.index orelse return;
        const allocator = index.arena.child_allocator;
        index.deinit();
        allocator.destroy(index);
        self.index = null;
    }

    /// The index of `document` at `version`: made by one walk when the slot
    /// holds none of that version (a stale one is freed, never read), or
    /// null with no memory (the caller walks itself).
    pub fn current(self: *Slot, allocator: std.mem.Allocator, version: u64, document: *Instance) ?*Index {
        if (self.index) |index| {
            if (index.version == version) {
                if (builtin.mode == .debug) self.counts.lookups += 1;
                return index;
            }
            self.drop();
        }
        const index = allocator.create(Index) catch return null;
        index.* = .{ .arena = .init(allocator), .version = version };
        self.noteWalk();
        index.build(document) catch {
            index.deinit();
            allocator.destroy(index);
            return null;
        };
        self.index = index;
        if (builtin.mode == .debug) self.counts.lookups += 1;
        return index;
    }

    /// A walk of the document's tree for an image-map question (Debug).
    pub fn noteWalk(self: *Slot) void {
        if (builtin.mode == .debug) self.counts.walks += 1;
    }

    /// The counts so far (zero outside Debug).
    pub fn countsNow(self: *const Slot) Counts {
        return if (builtin.mode == .debug) self.counts else .{};
    }
};

test "hashName: the part after the first '#', never empty" {
    try std.testing.expectEqualStrings("m", hashName("#m").?);
    try std.testing.expectEqualStrings("m#n", hashName("page.html#m#n").?);
    try std.testing.expect(hashName("m") == null);
    try std.testing.expect(hashName("#") == null);
    try std.testing.expect(hashName("") == null);
}
