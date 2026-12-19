//! A document's image maps (GitHub #624): which <map> an <img>'s usemap
//! names and which image uses an <area>'s map, asked by the accessibility
//! tree (an area's hidden checks, accessibility.imageForArea) and by focus
//! (an area's focusability, html focus.isImageMapAreaFocusable).
//!
//! Debug builds count the whole-tree walks those questions make and the
//! questions themselves, per document (`Counts`, in the document's query
//! caches: tree_ordered_map.imageMapCounts).

const std = @import("std");
const builtin = @import("builtin");

/// Debug builds: the walks of a document's tree image-map questions made,
/// and the questions.
pub const Counts = struct {
    walks: usize = 0,
    lookups: usize = 0,
};

/// The image maps' place in a document's query caches (tree_ordered_map
/// QueryCaches).
pub const Slot = struct {
    counts: if (builtin.mode == .debug) Counts else void = if (builtin.mode == .debug) .{} else {},

    pub fn deinit(self: *Slot) void {
        self.* = undefined;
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
