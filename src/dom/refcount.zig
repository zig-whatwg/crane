//! Reference counting for DOM nodes: the types (lane rc12, step 2 of
//! docs/refcount-design.md; decisions in docs/refcount-decisions.md).
//!
//! The counts - the tree links (step 3), the wrapper's reference (step 4),
//! the holders' references (step 5) - DECIDE every free of a node since step
//! 7 (lane refcount9's 7a, docs/refcount9-design.md B1-B2;
//! dom.refcount_teardown): a tree is freed only once its total is zero, in
//! every agent made with a deferred teardown queue - every production agent
//! (Browser.zig, html/worker_host.zig), and since the wrapper redesign's P2 in
//! every agent: the V8 adapter frees no node, and gives an agent made without
//! a queue (a test's own) one of its own. Since step 7b (lane rc7b, design B4)
//! that holds at a realm's end too: the end lets go of the references the
//! realm itself holds - its Window's on its document, its documents' queued
//! tasks, its close watchers, its parsers, its fetches - and the counts decide
//! the rest, so a node another realm still holds outlives its realm, in its
//! whole tree, as in WebKit and Blink. The one free made whatever the counts
//! say is the Browser's final sweep (dom.teardown_sweeps), after its agent's
//! last drain; the holders' generation and teardown-begun checks
//! (`node_holds.Hold`) stay for it. Lane wr1 batch 2:
//! tests/v8/wr1_counted_hold_test.zig, node_wrapper_inline_test.zig; lane
//! rc7b: tests/v8/rc7b_realm_end_test.zig.
//!
//! What a node count is, from WebKit (Source/WebCore/dom/Node.h, NodeInlines.h):
//! `NodeBase.rc` holds the count of `Ref`s in units of `NodeBase.rc_one` with
//! bit 0 as the parent bit; a node is born with one reference. Counts are
//! non-atomic: nodes belong to one agent and one thread (design section 4).
//!
//! What differs from WebKit is decision D1: the TREE is the unit. A node in a
//! tree has no count of its own to keep itself alive; a tree is alive while any
//! node in it is held, and a held node is one whose count is not zero.
//! `NodeBase.subtree_holds` counts the held nodes of a node's host-including
//! subtree, itself included, so the root's total says whether any node holds the
//! tree. When it reaches zero the whole tree is garbage and the root goes to the
//! agent's deferred teardown queue (`Ledger.on_garbage`), never freed inline
//! (D8).
//!
//! Four types carry ownership (as `engine.Owned` does at the engine seam,
//! docs/engine-protocol.md section 2):
//!   * `Ref(T)`: one counted reference. It ends with exactly one `release` (or
//!     `take`). `?Ref(T)` is WebKit's RefPtr.
//!   * `GCReachableRef(T)`: a `Ref` that also keeps the node's wrapper
//!     reachable by script, for holders that hand the node to script later
//!     while no wrapper of their own reaches it (WebKit GCReachableRef.h). The
//!     engine reads `Ledger.gcReachable`.
//!   * `WeakRef(T)`: a raw pointer plus the slab generation; `get` is null once
//!     the node was freed or its tree is garbage. Generation checks remain in
//!     Crane only as the implementation of weak references.
//!   * `Ledger`: the agent's books. It is the agent's, not a global: one per
//!     agent, owned by whoever owns the agent.
//!
//! Zig has no destructors and copies `Ref` values, so a value-side flag cannot
//! catch two releases. In Debug builds every `Ref` carries an id the ledger
//! issued, and a second release of the same id is a violation; outstanding ids
//! at `Ledger.finish` are leaks. Violations are fatal in unit tests and
//! logged and counted elsewhere (decision D9: "logged and counted like crashes"
//! in WPT sweeps, so a sweep's report can show them).

const std = @import("std");
const builtin = @import("builtin");
const runtime = @import("runtime");
const engine = @import("engine");
const NodeBase = @import("node_base.zig").NodeBase;
const interfaces = @import("interfaces");
const instance_bridge = @import("instance_bridge.zig");
const Hook = @import("hook.zig").Hook;
const shadow_hosts = @import("shadow_hosts.zig");
const template_contents = @import("template_contents.zig");
const refcount_audit = @import("refcount_audit.zig");
const refcount_teardown = @import("refcount_teardown.zig");
const wrapper_tracing = @import("wrapper_tracing.zig");
const dying_trees = @import("dying_trees.zig");

const log = std.log.scoped(.refcount);

/// The Debug bookkeeping (ids, entries, stacks) exists only in Debug builds.
/// Everything else - underflow, ref on a garbage node, the thread check in
/// Debug - works in every mode.
pub const tracking = builtin.mode == .debug;

/// What a violation does.
pub const Mode = enum {
    /// Panic at the violation: unit tests.
    fatal,
    /// Log it, count it in `Ledger.violations`, and make the operation a
    /// no-op: WPT sweeps, where a violation is reported like a crash.
    log,
};

pub const Kind = enum { ref, gc_reachable_ref };

/// A trees whose total reached zero: the root, flagged `garbage`. The sink
/// queues it for teardown between tasks (defertd's `DeferredTeardown`); it
/// must not free anything, and must not run script.
pub const GarbageSink = struct {
    context: ?*anyopaque = null,
    push: *const fn (context: ?*anyopaque, root: *NodeBase) void,
};

/// The parent of a parentless node that is a shadow root or a template's
/// contents: its host. Null for any other root. The chain of a node's
/// host-including ancestors is parent, else host (design section 1.4).
pub const HostOf = *const fn (root: *NodeBase) ?*NodeBase;

/// Told when a node's GC-reachable count goes between zero and not zero, so the
/// engine can keep or release the node's wrapper (the counted
/// `keepPlatformObjectAlive` of design section 2.3).
pub const GcReachableObserver = struct {
    context: ?*anyopaque = null,
    changed: *const fn (context: ?*anyopaque, node: *NodeBase, reachable: bool) void,
};

pub const Options = struct {
    /// Defaults to `.fatal` in a test binary and `.log` otherwise.
    mode: Mode = if (builtin.is_test) .fatal else .log,
    /// Capture the acquisition stack of every `Ref` so a leak report can print
    /// it (WebKit `trackForDebugging`; the design's `-Drefcount-trace`, as a
    /// runtime option: the host that makes the agent decides). Debug builds only.
    trace: bool = false,
    on_garbage: ?GarbageSink = null,
    host_of: ?HostOf = null,
    gc_reachable_observer: ?GcReachableObserver = null,
    /// Where `.log` mode's messages go; null logs them as errors through
    /// `std.log` (scope `.refcount`). A unit test that provokes a violation
    /// passes a quiet reporter: an error log fails a test.
    report: ?*const fn (message: []const u8) void = null,
};

const trace_depth = 12;

const Entry = struct {
    node: *NodeBase,
    kind: Kind,
    addresses: [trace_depth]usize = @as([trace_depth]usize, @splat(0)),
    address_count: usize = 0,
};

pub const Ledger = struct {
    gpa: std.mem.Allocator,
    options: Options,
    /// The thread of the agent that owns this ledger and every node counted in it.
    thread: std.Thread.Id,
    /// Violations seen (in `.log` mode; in `.fatal` mode the first one panics).
    violations: u64 = 0,
    /// A garbage tree that a re-check found held again (design 1.4 step 2).
    resurrections: u64 = 0,
    finished: bool = false,
    /// Debug: ids issued, and the references outstanding.
    next_id: if (tracking) u64 else void = if (tracking) 1 else {},
    entries: if (tracking) std.AutoHashMapUnmanaged(u64, Entry) else void = if (tracking) .empty else {},
    /// The counted set of GC-reachable nodes (WebKit's `GCReachableRefMap` is a
    /// `HashCountedSet`).
    gc_reachable: std.AutoHashMapUnmanaged(*NodeBase, u32) = .empty,

    pub fn init(gpa: std.mem.Allocator, options: Options) Ledger {
        return .{ .gpa = gpa, .options = options, .thread = std.Thread.getCurrentId() };
    }

    /// Ends the books: returns the number of references still outstanding
    /// (leaks, each logged with its acquisition stack when tracing; Debug builds
    /// only, 0 elsewhere) and frees the ledger. A leak is a violation: fatal in
    /// `.fatal` mode.
    pub fn finish(self: *Ledger) usize {
        if (self.finished) return 0;
        self.finished = true;
        var leaks: usize = 0;
        if (tracking) {
            var it = self.entries.iterator();
            while (it.next()) |item| {
                leaks += 1;
                self.logEntry("leaked reference", item.value_ptr.*);
            }
            self.entries.deinit(self.gpa);
        }
        self.gc_reachable.deinit(self.gpa);
        if (leaks > 0) self.violation("{d} counted reference(s) outstanding at the end of the agent", .{leaks});
        return leaks;
    }

    /// Counted references not yet released (Debug builds; 0 elsewhere).
    pub fn outstanding(self: *const Ledger) usize {
        if (!tracking) return 0;
        return self.entries.count();
    }

    /// Whether any `GCReachableRef` holds `node`: the engine keeps such a
    /// node's wrapper reachable (WebKit `GCReachableRefMap::contains`).
    pub fn gcReachable(self: *const Ledger, node: *NodeBase) bool {
        return self.gc_reachable.contains(node);
    }

    fn violation(self: *Ledger, comptime fmt: []const u8, args: anytype) void {
        self.violations += 1;
        switch (self.options.mode) {
            .fatal => std.debug.panic("refcount: " ++ fmt, args),
            .log => self.say("refcount: " ++ fmt, args),
        }
    }

    /// One line to `options.report`, or to the error log.
    fn say(self: *Ledger, comptime fmt: []const u8, args: anytype) void {
        if (self.options.report) |report| {
            var buffer: [512]u8 = undefined;
            const message = std.fmt.bufPrint(&buffer, fmt, args) catch buffer[0..];
            report(message);
        } else {
            log.err(fmt, args);
        }
    }

    fn logEntry(self: *Ledger, what: []const u8, entry: Entry) void {
        self.say("{s}: node {*} ({s})", .{ what, entry.node, @tagName(entry.kind) });
        if (entry.address_count > 0) {
            self.say("  acquired at (resolve with atos):", .{});
            for (entry.addresses[0..entry.address_count]) |address| self.say("    0x{x}", .{address});
        }
    }

    fn checkThread(self: *Ledger) void {
        if (!tracking) return;
        if (std.Thread.getCurrentId() != self.thread) {
            self.violation("a reference was taken or released on a thread other than its agent's", .{});
        }
    }

    // ---- Debug ids ------------------------------------------------------

    fn issue(self: *Ledger, node: *NodeBase, kind: Kind, first_address: usize) if (tracking) u64 else void {
        if (!tracking) return;
        const id = self.next_id;
        self.next_id += 1;
        var entry: Entry = .{ .node = node, .kind = kind };
        if (self.options.trace) {
            var buffer: [trace_depth]usize = undefined;
            const trace = std.debug.captureCurrentStackTrace(.{ .first_address = first_address }, &buffer);
            const n = @min(trace.return_addresses.len, trace_depth);
            @memcpy(entry.addresses[0..n], trace.return_addresses[0..n]);
            entry.address_count = n;
        }
        self.entries.put(self.gpa, id, entry) catch @panic("refcount ledger: out of memory");
        return id;
    }

    /// Ends `id`'s entry. False when it was not outstanding: a second release
    /// of one reference (already reported).
    fn retire(self: *Ledger, id: if (tracking) u64 else void, node: *NodeBase) bool {
        if (!tracking) return true;
        if (id == 0) {
            self.violation("released a Ref that was moved out or never acquired (node {*})", .{node});
            return false;
        }
        const removed = self.entries.fetchRemove(id) orelse {
            self.violation("a Ref was released twice (id {d}, node {*})", .{ id, node });
            return false;
        };
        if (removed.value.node != node) {
            self.violation("a Ref's id {d} belongs to node {*}, released on node {*}", .{ id, removed.value.node, node });
            return false;
        }
        return true;
    }
};

// ============================================================================
// The count word
// ============================================================================

/// The number of references held on `node` (WebKit `Node::refCount`), not
/// counting the parent bit.
pub fn count(node: *const NodeBase) u32 {
    return node.rc / NodeBase.rc_one;
}

/// Whether `node` has a parent, as the parent bit says. Step 3 keeps the bit in
/// step with `parent_node`; until then it is false.
pub fn hasParentBit(node: *const NodeBase) bool {
    return node.rc & NodeBase.rc_parent_bit != 0;
}

/// Sets the parent bit (WebKit `Node::setParentNode`): the one write of it.
pub fn setParentBit(node: *NodeBase, has_parent: bool) void {
    node.rc = (node.rc & ~NodeBase.rc_parent_bit) | @intFromBool(has_parent);
}

/// Whether `node` is held: its count is not zero.
pub fn isHeld(node: *const NodeBase) bool {
    return count(node) != 0;
}

/// The host-including parent: the parent, else the host of a shadow root or a
/// template's contents, else null. A ledger's `host_of` (hand-linked trees in
/// tests) answers first; in the DOM a parentless node with a live host is
/// flagged `hosted`, and only those pay the host lookup.
fn up(ledger: ?*const Ledger, node: *NodeBase) ?*NodeBase {
    if (node.parent_node) |parent| return parent;
    if (ledger) |books| if (books.options.host_of) |host_of| return host_of(node);
    if (!node.rc_flags.hosted) return null;
    return hostOf(node);
}

/// The live host of a `hosted` node, through the hook modules that own the
/// two links (dom.template_contents answers for shadow roots too).
fn hostOf(node: *NodeBase) ?*NodeBase {
    // Null for a node already released (a teardown walks up from a node
    // whose hosted root went first).
    const instance = node.registeredInstance() orelse return null;
    const host = template_contents.host(instance) orelse return null;
    return instance_bridge.getNodeBaseUnaudited(host);
}

/// `node`'s host-including parent - its parent, else the live host of a
/// shadow root or a template's contents (`hosted`), else null: the climb of
/// dom.wrapper_tracing's walk, read-only and allocation-free.
pub fn hostIncludingParent(node: *NodeBase) ?*NodeBase {
    return up(null, node);
}

/// The root of `node`'s host-including tree.
pub fn root(ledger: ?*const Ledger, node: *NodeBase) *NodeBase {
    var current = node;
    while (up(ledger, current)) |next| current = next;
    return current;
}

/// Adds `delta` to `subtree_holds` of `start` and of each of its host-including
/// ancestors, and returns the root reached. The walk is O(depth). A total that
/// would leave 0..u32 max is a violation (and the walk stops: the counts are
/// already wrong).
fn walkAdd(ledger: ?*Ledger, start: *NodeBase, delta: i64) *NodeBase {
    var current = start;
    while (true) {
        const next_total = @as(i64, current.subtree_holds) + delta;
        if (next_total < 0 or next_total > std.math.maxInt(u32)) {
            violate(ledger, "subtree_holds of node {*} would become {d}", .{ current, next_total });
            return current;
        }
        current.subtree_holds = @intCast(next_total);
        current = up(ledger, current) orelse {
            // A tree the counts called garbage, held again before its
            // teardown slice, is a resurrection (step 7: the flag goes, and
            // the slice keeps the tree).
            if (delta > 0 and current.rc_flags.garbage) refcount_teardown.resurrect(current);
            return current;
        };
    }
}

/// A violation: the ledger's (fatal or logged), or - for the tree links, which
/// run in production with no ledger yet - an error log, which fails a unit
/// test and is counted in a WPT run's output.
fn violate(ledger: ?*Ledger, comptime fmt: []const u8, args: anytype) void {
    if (ledger) |books| return books.violation(fmt, args);
    log.err("refcount: " ++ fmt, args);
}

/// A tree whose root's total is zero is garbage: flag the root and hand it to
/// the sink, once (a flagged root is queued already).
fn settleRoot(ledger: *Ledger, tree_root: *NodeBase) void {
    if (tree_root.subtree_holds != 0) return;
    if (tree_root.parent_node != null) return;
    if (tree_root.rc_flags.hosted) return;
    if (tree_root.rc_flags.garbage) return;
    tree_root.rc_flags.garbage = true;
    if (ledger.options.on_garbage) |sink| sink.push(sink.context, tree_root);
}

// ============================================================================
// ref, deref, moves
// ============================================================================

fn refusedOn(ledger: *Ledger, node: *NodeBase, what: []const u8) bool {
    if (node.rc_flags.garbage) {
        ledger.violation("{s} on node {*}, the root of a garbage tree", .{ what, node });
        return true;
    }
    if (node.rc_flags.destroying) {
        ledger.violation("{s} on node {*} during its teardown", .{ what, node });
        return true;
    }
    return false;
}

/// Takes one reference on `node` (WebKit `Node::ref`). A count going from zero
/// to one makes the node a hold: `subtree_holds` rises along its
/// host-including ancestors. The caller wraps the result in a `Ref`.
pub fn ref(ledger: *Ledger, node: *NodeBase) void {
    ledger.checkThread();
    if (refusedOn(ledger, node, "ref")) return;
    if (node.rc > std.math.maxInt(u32) - NodeBase.rc_one) {
        ledger.violation("the reference count of node {*} overflowed", .{node});
        return;
    }
    const was_held = isHeld(node);
    node.rc += NodeBase.rc_one;
    if (!was_held) adjustForeign(walkAdd(ledger, node, 1), 1);
}

/// Drops one reference (WebKit `Node::deref`). Underflow is a violation. The
/// count reaching zero ends a hold: `subtree_holds` falls along the
/// host-including ancestors, and a root whose total reaches zero is garbage and
/// goes to the sink. Nothing is freed here.
pub fn deref(ledger: *Ledger, node: *NodeBase) void {
    ledger.checkThread();
    if (!isHeld(node)) {
        ledger.violation("deref of node {*} whose count is zero", .{node});
        return;
    }
    node.rc -= NodeBase.rc_one;
    if (isHeld(node)) return;
    const tree_root = walkAdd(ledger, node, -1);
    adjustForeign(tree_root, -1);
    settleRoot(ledger, tree_root);
}

/// A subtree moved: its `subtree_holds` leaves `from`'s chain and joins `to`'s
/// (insertion: `from` null; removal: `to` null; a move: both). The caller has
/// already linked or unlinked the subtree's root (and set the parent bit).
///
/// A subtree that holds nothing - the parse and innerHTML case - changes no
/// chain's total, and costs nothing; removed (`to` null) it is a tree nothing
/// holds, so it is garbage at once (design 5.2, "Remove a subtree": this frees
/// innerHTML garbage). A chain whose root's total falls to zero is garbage.
pub fn moveHolds(ledger: *Ledger, subtree_root: *NodeBase, from: ?*NodeBase, to: ?*NodeBase) void {
    ledger.checkThread();
    const holds = subtree_root.subtree_holds;
    if (holds == 0) {
        if (to == null) settleRoot(ledger, subtree_root);
        return;
    }
    const delta: i64 = holds;
    if (from) |old| settleRoot(ledger, walkAdd(ledger, old, -delta));
    if (to) |new| _ = walkAdd(ledger, new, delta);
}

/// A garbage root's re-check at slice time (design 1.4 step 2): whether it is
/// still garbage. A root that is no longer parentless or whose total is not zero
/// is a resurrection: the flag is cleared and the root dropped from the queue; a
/// bug in Debug unless `allowed` (a caller on the allowlist).
pub fn recheck(ledger: *Ledger, garbage_root: *NodeBase, allowed: bool) bool {
    if (garbage_root.parent_node == null and garbage_root.subtree_holds == 0) return true;
    garbage_root.rc_flags.garbage = false;
    ledger.resurrections += 1;
    if (tracking and !allowed) ledger.violation("garbage tree {*} was held again before its teardown", .{garbage_root});
    return false;
}

/// Marks `node` as being torn down: a `Ref` or `ref` on it is a violation from
/// here on (WebKit `applyRefDuringDestructionCheck`).
pub fn beginDestroy(node: *NodeBase) void {
    node.rc_flags.destroying = true;
}

// ============================================================================
// The Document's two counts (decision D6, design 1.5)
// ============================================================================

/// What a Document counts beside its own node (design 1.5). They live in the
/// Document's state, not in NodeBase; the Document impl hands them out
/// through `installDocument`.
pub const DocumentCounts = struct {
    /// The nodes whose node document this is, the document itself excluded:
    /// up at a node's first node document and at adoption in, down at its
    /// free and at adoption out (WebKit `Document::m_referencingNodeCount`).
    /// The document's storage may go only at zero; step 7 makes its free wait
    /// for it (this step keeps it, and frees nothing differently).
    referencing_nodes: u32 = 0,
    /// The holds in this document's detached trees: the sum of the totals of
    /// every parentless, unhosted node of it other than itself (a node
    /// flagged `foreign`). A document's tree is garbage only when its own
    /// total and this are both zero: a held detached node keeps its
    /// document's tree (Blink; decision D6).
    foreign_holds: u32 = 0,
    /// The detached trees of this document not freed yet, held or not: its
    /// parentless, unhosted nodes other than itself (the nodes flagged
    /// `foreign`). A garbage document is FREED only once this is zero: a
    /// detached tree's teardown reads its node document (an element's own
    /// teardown steps: dom.document_rendering.unblock), so the document goes
    /// after the last of them (`documentWaitsForTrees`, `foreignRootLeft`).
    /// Its garbage moment does not move - a held detached tree keeps it
    /// (`foreign_holds`, decision D6), an unheld one is garbage itself and
    /// already queued - so what the collector predicts dead and what the
    /// queue takes stay one (dom.dying_trees). WebKit deletes a Document
    /// only once no node references it (Source/WebCore/dom/Document.h,
    /// Document::decrementReferencingNodeCount; Node.cpp, Node::~Node: "This
    /// may destroy the document"). Crane counts the trees' roots, not their
    /// nodes: a tree's nodes go with its root's teardown, the root last
    /// (dom.tree_teardown). The deferred teardown queue freed a garbage
    /// document before a detached tree of it that went garbage at the same
    /// moment, and the tree's teardown read the freed document (lane
    /// docfree1).
    foreign_roots: u32 = 0,
    /// The document's garbage teardown found detached trees of it still to
    /// be freed and left the queue (`documentWaitsForTrees`): the last of
    /// them queues it again (`foreignRootLeft`).
    awaiting_trees: bool = false,
    /// The DOM tree version (Blink `Document::dom_tree_version_`, WebKit
    /// `Document::m_domTreeVersion`): it moves on every mutation of a node of
    /// this document, its detached trees included - every insert, remove,
    /// replace and move, adoption into and out of it, every attribute set or
    /// removal, every character data change - and on two changes of form
    /// association that are not mutations (`formAssociationChanged`: a
    /// parser association recorded, a form-associated custom element's
    /// upgrade), and on nothing else. A free is not a mutation: a node is freed only once nothing can reach its tree -
    /// after the removal that moved the version, in a garbage detached tree,
    /// or in its document's teardown, which takes these counts first. A live
    /// collection caches its walk under it and walks again once it has moved
    /// (Blink's InvalidateNodeListCaches); an XPath iterator is invalid once
    /// it has moved (Blink and WebKit `XPathResult::invalidIteratorState`).
    ///
    /// Beside it, in the same word (Document's state stays in its 2,048-byte
    /// allocation class), the RENDERING WATCH (dom.update_the_rendering):
    /// while set, the next move asks the document's event loop for a
    /// rendering opportunity, once, and clears it - an element is focused,
    /// and any mutation may make it unfocusable (update the rendering step
    /// 17, the focus fixup), which re-arms it. And the LAYOUT WATCH: set once
    /// the platform's layout laid the document out (a geometry read,
    /// html.layout_reads), every move from then on is reported to it as it
    /// happens - the node whose children, data or attributes moved it
    /// (dom.layout_source.changed; protocol 6.9 invalidateLayout; GitHub
    /// #547) - so it lays out what changed, not the whole document.
    version: Version = .{},

    pub const Version = packed struct(u64) {
        tree: u62 = 0,
        rendering_watch: bool = false,
        layout_watch: bool = false,
    };
};

/// What moved a document's tree version: the node, whose document a
/// rendering watch asks a frame of.
const Mutated = union(enum) { instance: *runtime.Instance, node: *NodeBase };

fn bumpTreeVersion(counts: *DocumentCounts, mutated: Mutated, layout: LayoutChange) void {
    counts.version.tree +%= 1;
    if (counts.version.layout_watch) layoutChanged(mutated, layout);
    if (!counts.version.rendering_watch) return;
    counts.version.rendering_watch = false;
    renderingWatchFired(mutated);
}

/// `bumpTreeVersion` for an insertion (`.inserted`) or a removal
/// (`.removed`) of `child` under `parent`: the layout is told both (GitHub
/// #584: it attaches or detaches the child's boxes, not its parent's level).
fn bumpTreeVersionChild(counts: *DocumentCounts, parent: *NodeBase, child: *NodeBase, layout: LayoutChange) void {
    counts.version.tree +%= 1;
    if (counts.version.layout_watch) layoutChildChanged(parent, child, layout);
    if (!counts.version.rendering_watch) return;
    counts.version.rendering_watch = false;
    renderingWatchFired(.{ .node = parent });
}

noinline fn layoutChildChanged(parent: *NodeBase, child: *NodeBase, reason: LayoutChange) void {
    @import("layout_source.zig").childChanged(parent, child, reason);
}

/// What a tree version move is to the platform's layout.
const LayoutChange = @import("platform").InvalidationReason;

/// A laid-out document's tree version moved: its layout is told what moved
/// it (`DocumentCounts.version.layout_watch`).
noinline fn layoutChanged(mutated: Mutated, reason: LayoutChange) void {
    const instance: *runtime.Instance = switch (mutated) {
        .instance => |node_instance| node_instance,
        .node => |node| node.registeredInstance() orelse return,
    };
    @import("layout_source.zig").changed(instance, reason);
}

/// Start reporting `document`'s mutations to the platform's layout
/// (`DocumentCounts.version.layout_watch`): html.layout_reads', before the
/// read that lays it out. Stays set for the document's life.
pub fn watchLayout(document: *runtime.Instance) void {
    const counts = documentCounts(document) orelse return;
    if (!counts.version.layout_watch) counts.version.layout_watch = true;
}

/// Whether `document`'s mutations are reported to the platform's layout.
pub fn layoutWatched(document: *runtime.Instance) bool {
    const counts = documentCounts(document) orelse return false;
    return counts.version.layout_watch;
}

/// A watched document mutated: its node's document asks for a frame.
noinline fn renderingWatchFired(mutated: Mutated) void {
    const instance: *runtime.Instance = switch (mutated) {
        .instance => |node_instance| node_instance,
        .node => |node| node.registeredInstance() orelse return,
    };
    // A Document's ownerDocument is null: the node is its own document.
    const document = (interfaces.Node.get_ownerDocument(instance) catch return) orelse instance;
    @import("update_the_rendering.zig").requestFrame(document);
}

/// Start (`on`) or stop watching `document`'s rendering
/// (`DocumentCounts.version.rendering_watch`). dom.update_the_rendering's.
pub fn watchRendering(document: *runtime.Instance, on: bool) void {
    const counts = documentCounts(document) orelse return;
    counts.version.rendering_watch = on;
}

/// `document`'s DOM tree version (see `DocumentCounts.version`), or
/// null for an instance that is not a live Document. A cache keyed on it is
/// valid while the number is unchanged.
pub fn treeVersion(document: *runtime.Instance) ?u64 {
    const counts = documentCounts(document) orelse return null;
    return counts.version.tree;
}

/// An attribute of `element` was set, changed or removed (DOM "handle
/// attribute changes"): its node document's tree version moves.
pub fn attributeChanged(element: *runtime.Instance) void {
    const accessor = hooks.read().node_document_counts orelse return;
    if (accessor(element)) |counts| bumpTreeVersion(counts, .{ .instance = element }, .attribute);
}

/// `node`'s data changed (DOM "replace data", steps 5-7): its node
/// document's tree version moves, whether or not `node` has a parent - as
/// Blink's CharacterData::SetDataAndUpdate and WebKit's
/// CharacterData::notifyParentAfterChange move theirs. A live collection of
/// elements does not read data, but an XPath iterator's nodes may.
pub fn characterDataChanged(node: *runtime.Instance) void {
    const accessor = hooks.read().node_document_counts orelse return;
    if (accessor(node)) |counts| bumpTreeVersion(counts, .{ .instance = node }, .text);
}

/// Which form owns `element`, or whether it is listed at all, changed without
/// a tree mutation: the parser recorded its form association (HTML "create
/// an element for a token" step 15 - after insertion when the inert parser
/// converts a whole tree), or a form-associated custom element's upgrade
/// made it listed (HTML "upgrade an element" steps 11-12). Its node
/// document's tree version moves, so a cache of form membership keyed on the
/// version - a form's elements collection, its named properties - reads the
/// tree again. Blink's HTMLFormElement::Associate and Disassociate invalidate
/// the form's listed elements and collections the same way.
pub fn formAssociationChanged(element: *runtime.Instance) void {
    const accessor = hooks.read().node_document_counts orelse return;
    if (accessor(element)) |counts| bumpTreeVersion(counts, .{ .instance = element }, .attribute);
}

/// What the owners supply: the Document impl its counts, the Node impl the
/// counts of a node's live node document (it keeps the document's slab
/// generation beside the pointer, so a document freed under its node reads
/// as none, without the ownerDocument getter's warning).
pub const Hooks = struct {
    document_counts: ?*const fn (document: *runtime.Instance) ?*DocumentCounts = null,
    node_document_counts: ?*const fn (node: *runtime.Instance) ?*DocumentCounts = null,
    /// The Node impl's: `list`, `node`'s childNodes list, is being freed.
    child_nodes_freed: ?*const fn (node: *runtime.Instance, list: *runtime.Instance) void = null,
};

// process-wide: the Document and Node impls' accessors for the counts - the same functions for every Browser, installed only at process start (process_start.zig)
var hooks: Hook(Hooks) = .init(.{});

/// Called by Document's and Node's installHooks, once each, at process
/// start; each installs only its own entry. The wrapper link's two hooks
/// (runtime.lifetime) are this module's own and go in with them.
///
/// Installing what is installed writes nothing (`merged`, and Hook.install
/// compares): a test start's re-install while another Browser's thread
/// reads the hooks is then no data race (ThreadSanitizer, the many-Browsers
/// variant: lane tsanfix1's instances_isolation, parser_stable_activity,
/// rf_url_accessors, script_delivery_drop and parser_loader_ownership).
pub fn install(owned: Hooks) void {
    const current = hooks.get();
    // Through install even when nothing changes: the slot refuses a write
    // outside the process start either way.
    hooks.install(merged(current, owned) orelse current);
    runtime.lifetime.install(.{
        .acquire = wrapperAcquire,
        .release = wrapperRelease,
        .slot_of = wrapperSlotOf,
        .target_of_slot = wrapperTargetOfSlot,
        // The wrapper redesign's P5: the walk the engine's collector runs
        // from a reachable or kept node (dom.wrapper_tracing).
        .trace_tree = wrapper_tracing.traceTree,
        // Refcount step 8: a node that keeps values for script gets a
        // wrapper young-generation collections keep (wrapperKeepsValues).
        .keeps_values = wrapperKeepsValues,
        // Lane dm2, batch B: which trees die with the wrappers a full
        // collection found dead, asked at the end of its marking
        // (dom.dying_trees).
        .dying_with = dying_trees.dyingWith,
    });
}

/// `current` with `owned`'s non-null entries, or null when that changes
/// nothing - the install then writes nothing.
fn merged(current: Hooks, owned: Hooks) ?Hooks {
    var next = current;
    inline for (@typeInfo(Hooks).@"struct".field_names) |field_name| {
        if (@field(owned, field_name)) |accessor| @field(next, field_name) = accessor;
    }
    return if (std.meta.eql(next, current)) null else next;
}

test "installing the counts' accessors already installed writes nothing; a new one is a write" {
    const T = struct {
        fn counts(_: *runtime.Instance) ?*DocumentCounts {
            return null;
        }
        fn nodeCounts(_: *runtime.Instance) ?*DocumentCounts {
            return null;
        }
    };
    const installed: Hooks = .{ .document_counts = &T.counts, .node_document_counts = &T.nodeCounts };
    // A test start's re-install: Document's entry, then Node's, again.
    try std.testing.expect(merged(installed, .{ .document_counts = &T.counts }) == null);
    try std.testing.expect(merged(installed, .{ .node_document_counts = &T.nodeCounts }) == null);
    // The process start's first install of an entry.
    const first = merged(.{}, .{ .document_counts = &T.counts }) orelse return error.TestExpectedWrite;
    try std.testing.expect(first.document_counts == &T.counts);
    try std.testing.expect(first.node_document_counts == null);
}

// ============================================================================
// The wrapper link (design 2.1, section 7 step 4): a node's wrapper owns one
// reference. The adapter takes it when it caches the wrapper and releases it
// when the wrapper is finalized, through runtime.lifetime, which reaches these
// two. No ledger is wired to the agent (the references are `ref`/`deref`
// without one); since step 7 a release that leaves a tree with no hold queues
// it (`lowered` -> dom.refcount_teardown.settle).
// ============================================================================

/// runtime.lifetime's acquire hook: `instance` (a node: its VTable is
/// counted) got a wrapper, which takes one reference on its NodeBase - the
/// target the adapter keeps beside the wrapper. A node's first wrapper adopts
/// the reference the node was born with when its creator still offers it
/// (refcount7): WebKit's binding moves the created `Ref` into the new wrapper
/// (bindings/js/JSDOMWrapperCache.h `createWrapper`, reached from
/// `toJSNewlyCreated`), so a node script made counts its wrapper's alone.
pub fn wrapperAcquire(instance: *runtime.Instance) ?*anyopaque {
    const node = instance_bridge.getNodeBase(instance) orelse return null;
    if (node.rc_flags.creator) {
        // Adopted: the count already holds it.
        node.rc_flags.creator = false;
        return node;
    }
    wrapperRef(node);
    return node;
}

/// runtime.lifetime's release hook: the wrapper that took a reference on
/// `target` (what `wrapperAcquire` answered) lets it go.
pub fn wrapperRelease(target: *anyopaque) void {
    wrapperDeref(@ptrCast(@alignCast(target)));
}

/// runtime.lifetime's slotOf hook: the engine's wrapper slot of `target`
/// (what `wrapperAcquire` answers: a NodeBase) - NodeBase.wrapper, which the
/// adapter reads and writes through this and never by name (the wrapper
/// redesign's P1, tmp/redesign/wrapper-redesign-design.md section 3.3).
pub fn wrapperSlotOf(target: *anyopaque) *engine.NodeWrapperSlot {
    const node: *NodeBase = @ptrCast(@alignCast(target));
    return &node.wrapper;
}

/// runtime.lifetime's keeps_values hook: whether the node keeps values for
/// script that the walk traces from it - its event listener list was made,
/// or an observer is registered on it (dom.wrapper_tracing.
/// noteNodeHoldsValues; `traces_held.values`, never cleared). The engine asks
/// where it wraps the node.
pub fn wrapperKeepsValues(target: *anyopaque) bool {
    const node: *NodeBase = @ptrCast(@alignCast(target));
    return node.traces_held.values;
}

/// runtime.lifetime's targetOfSlot hook: the node whose wrapper slot `slot`
/// is - `wrapperSlotOf`'s inverse (the wrapper redesign's P4: V8's node
/// anchor holds the slot, tmp/redesign/wrapper-redesign-design.md 4.1).
pub fn wrapperTargetOfSlot(slot: *engine.NodeWrapperSlot) *anyopaque {
    const node: *NodeBase = @fieldParentPtr("wrapper", slot);
    return node;
}

/// A wrapper's reference on `node` (`ref` without a ledger): a count going
/// from zero to one makes the node a hold along its host-including chain.
pub fn wrapperRef(node: *NodeBase) void {
    unledgeredRef(node, "a wrapper");
}

/// A wrapper's reference on `node` ends (`deref` without a ledger): the count
/// reaching zero ends the hold along the host-including chain, and a root
/// whose total reaches zero is flagged and queued on its agent's deferred
/// teardown queue (refcount step 7) - never freed here.
pub fn wrapperDeref(node: *NodeBase) void {
    unledgeredDeref(node, "a wrapper");
}

// ============================================================================
// Holders' references (design section 7, step 5): a holder that is not the
// tree - a MutationRecord, a static NodeList, a live collection - takes one
// reference on each node it holds, for as long as it holds it (WebKit's
// ChildListRecord keeps `Ref<ContainerNode> m_target`, StaticNodeList a
// `Vector<Ref<Node>>`, a collection `Ref<ContainerNode> m_ownerNode`).
// No ledger is wired to the agent yet, so these are `ref` and `deref` without
// one, as the wrapper's are. They decide frees since step 7: a node a holder
// counts outlives its wrapper's collection (tests/v8/wr1_counted_hold_test.zig).
// A holder still keeps its old net - a node freed under it is FORGOTTEN,
// never released (dom.node_holds) - for the free made whatever the counts say
// (a forced realm end's coordinated teardown; see the file's header).
// ============================================================================

/// A holder's reference on `node` (`ref` without a ledger).
pub fn holderRef(node: *NodeBase) void {
    unledgeredRef(node, "a holder");
}

/// A holder's reference on `node` ends (`deref` without a ledger).
pub fn holderDeref(node: *NodeBase) void {
    unledgeredDeref(node, "a holder");
}

/// Whether the counts free `document` - a Document whose holder has just
/// let it go (`holderDeref`) - by themselves: it is queued as garbage
/// already, or something still holds it or a tree of it (its wrapper, a
/// holder, a node of its tree, a held detached tree - decision D6), whose
/// end queues it. False where the counts cannot free it: its realm has no
/// deferred teardown queue (an engine-less realm), or the queue is closed
/// (its agent ending) - the holder then frees it itself, as before the
/// counts decided (the realm's or the Browser's end).
pub fn countsFreeDocument(document: *NodeBase) bool {
    const instance = document.registeredInstance() orelse return false;
    const queue = refcount_teardown.queueOf(instance) orelse return false;
    if (queue.closed) return false;
    if (document.rc_flags.garbage) return true;
    if (document.subtree_holds != 0) return true;
    const counts = countsOfDocumentNode(document) orelse return false;
    return counts.foreign_holds != 0;
}

/// `ref` without a ledger, for the references production takes before step 7
/// wires one to the agent: a violation is an error log naming `who`.
fn unledgeredRef(node: *NodeBase, comptime who: []const u8) void {
    refcount_audit.checkRead(node, .reference, @returnAddress());
    // A reference on a garbage tree's root is a resurrection (the walk below
    // reaches the flagged root and clears it): counted, never refused - a
    // refused reference would leave a holder the slice then frees under.
    if (node.rc_flags.destroying) {
        violate(null, who ++ " took a reference on node {*} during its teardown", .{node});
        return;
    }
    if (node.rc > std.math.maxInt(u32) - NodeBase.rc_one) {
        violate(null, "the reference count of node {*} overflowed", .{node});
        return;
    }
    const was_held = isHeld(node);
    node.rc += NodeBase.rc_one;
    if (!was_held) adjustForeign(walkAdd(null, node, 1), 1);
}

/// `deref` without a ledger (see `unledgeredRef`).
fn unledgeredDeref(node: *NodeBase, comptime who: []const u8) void {
    if (!isHeld(node)) {
        violate(null, who ++ " released node {*}, whose count is zero", .{node});
        return;
    }
    node.rc -= NodeBase.rc_one;
    // A Document whose last reference from outside its own pending work went
    // (its wrapper's, a holder's, its creator's; a Window holds its document
    // counted): its parser detaches and, unobserved, its lifecycle tasks drop
    // (refcount_teardown.documentDereffed, WebKit's removedLastRef).
    if (node.node_type == NodeBase.DOCUMENT_NODE) refcount_teardown.documentDereffed(node);
    if (isHeld(node)) return;
    const tree_root = walkAdd(null, node, -1);
    adjustForeign(tree_root, -1);
    lowered(tree_root);
}

// ---- The garbage moments (step 7: counts decide, dom.refcount_teardown) -----

/// `tree_root`'s total was lowered: when that left it garbage, it is flagged
/// and queued for teardown (never freed here: decision D8).
fn lowered(tree_root: *NodeBase) void {
    // Still held, linked or hosted, or queued already: field tests only (the
    // common case - a removal of a held subtree, a deref that is not the last).
    if (tree_root.subtree_holds != 0 or tree_root.parent_node != null or tree_root.rc_flags.hosted or tree_root.rc_flags.garbage) return;
    refcount_teardown.settle(tree_root, if (tree_root.node_type == NodeBase.DOCUMENT_NODE) documentForeignHolds(tree_root) else null);
}

/// The foreign holds of `node`'s node document fell: the document may be
/// garbage now (decision D6: its tree waits for them).
fn documentLowered(node: *NodeBase) void {
    lowered(node.documentBase() orelse return);
}

/// `node`'s node document's NodeBase while that document is alive (the
/// Node impl's generation check answers counts for it), else null; a
/// Document is its own. Diagnostics only (refcount_audit's report URLs).
pub fn liveNodeDocument(node: *NodeBase) ?*NodeBase {
    if (node.node_type == NodeBase.DOCUMENT_NODE) return node;
    _ = countsOfNodeDocument(node) orelse return null;
    return node.documentBase();
}

/// The foreign holds of `document` (a Document's NodeBase), or null when it
/// has no counts.
pub fn documentForeignHolds(document: *NodeBase) ?u32 {
    const counts = countsOfDocumentNode(document) orelse return null;
    return counts.foreign_holds;
}

/// Whether `document`, a garbage Document whose teardown slice has come,
/// must wait: detached trees of it are still to be freed (`foreign_roots`),
/// whose teardown reads it. Then it is marked to be queued again when the
/// last of them goes (`foreignRootLeft`), and its slice frees nothing.
pub fn documentWaitsForTrees(document: *NodeBase) bool {
    const counts = countsOfDocumentNode(document) orelse return false;
    if (counts.foreign_roots == 0) return false;
    counts.awaiting_trees = true;
    return true;
}

/// A node became a detached root of its document (flagged `foreign`; the
/// document's counts are `counts`): the document's free waits for it.
fn foreignRootJoined(counts: ?*DocumentCounts) void {
    if (counts) |c| addTo(&c.foreign_roots, 1, "foreign_roots");
}

/// A node is no longer a detached root of the document whose counts are
/// `counts` and whose NodeBase is `document` (linked, hosted, adopted out or
/// freed). The last of them gone, a garbage document waiting for them is
/// queued again (`documentWaitsForTrees`).
fn foreignRootLeft(counts: ?*DocumentCounts, document: ?*NodeBase) void {
    const c = counts orelse return;
    addTo(&c.foreign_roots, -1, "foreign_roots");
    if (c.foreign_roots != 0 or !c.awaiting_trees) return;
    c.awaiting_trees = false;
    if (document) |d| refcount_teardown.queueWaitingDocument(d);
}

// ============================================================================
// The creator's reference (refcount7; design 1.2, "the creator of a node
// until it hands the node on"). A node is born with one reference, its
// creator's (`rc_one`), flagged `RcFlags.creator` while the creator still has
// it to offer. WebKit's create functions return `Ref<T>` (Document::
// createTextNode returns `Text::create(...)`): the binding moves it into the
// new wrapper (bindings/js/JSDOMWrapperCache.h `createWrapper`, reached from
// `toJSNewlyCreated`: "domObject is moved into the wrapper, which keeps it
// alive"), and a native creator's `Ref` ends at its scope once the parent bit
// keeps the node. Blink has no such reference: `MakeGarbageCollected` objects
// live while traced (core/dom/text.cc `Text::Create`). Here the creator's
// reference is handed on in one of four ways:
//   * the node's first wrapper adopts it (`wrapperAcquire`): every node a
//     script-facing creator returns - Document's create methods, the
//     constructors, cloneNode/importNode, createContextualFragment, a custom
//     element's construction - is wrapped as it is returned;
//   * the node's first insertion ends it (`linkChild`, `hostAttached`): every
//     node a native creator builds into a tree - the fragment parser,
//     DOMParser, cloning's descendants, createHTMLDocument's elements, a
//     shadow root, a template's contents;
//   * a creator that hands its reference on itself claims it at creation
//     (`claimCreatorReference`): the HTML parser (decision D-A);
//   * a creator that drops its node unwrapped and uninserted frees it
//     (`dom.node_creation.destroyUninserted`: the old net, until step 7 makes
//     that a release, `releaseCreatorReference`).
// A Document is born offering its reference too (step 5i, lane refcount8):
// the holder it is made for takes it over (`takeOverCreatorReference`), or
// its first wrapper does.
// ============================================================================

/// A holder that would take a reference on `node` takes its creator's over
/// instead, when the creator still offers it (the HTML parser's structures,
/// decision D-A): true when it did - the count is unchanged, the claimer
/// holds it now; false when something took it first (a custom element
/// constructor's wrapper can), and the claimer takes its own.
pub fn claimCreatorReference(node: *NodeBase) bool {
    if (!node.rc_flags.creator) return false;
    node.rc_flags.creator = false;
    return true;
}

/// A Document's creator hands the document to script (DOMParser,
/// DOMImplementation, `new Document()`, parseHTMLUnsafe, XHR's response
/// document): its first wrapper takes its born reference over. Nothing to
/// do since refcount step 5i (lane refcount8): a Document is born offering
/// its reference like every node, and the holder a document is made for
/// takes it over itself (`takeOverCreatorReference`: a Window, a template's
/// owner document's holder, an SVG resource). Kept so the creators' hand-offs
/// stay named where they happen.
pub fn offerDocument(document: *runtime.Instance) void {
    _ = document;
}

/// A holder that keeps `node` for as long as it lives - a Window its
/// associated Document, a document its template contents owner document,
/// an SVG resource its parsed document - takes its counted reference and
/// ends the creator's, if the creator still offers it (refcount step 5i):
/// the count stays one per holder, whoever wrapped the node first. The
/// caller has taken its own reference (`holderRef`, a node_holds hold).
pub fn takeOverCreatorReference(node: *NodeBase) void {
    releaseCreatorReference(node);
}

/// The creator drops `node` neither wrapped nor inserted: its born reference
/// ends, if it still has it. Nothing is freed here (shadow mode: the
/// creator's `dom.node_creation.destroyUninserted` frees it; step 7 makes
/// this the free's cause).
pub fn releaseCreatorReference(node: *NodeBase) void {
    if (!node.rc_flags.creator) return;
    node.rc_flags.creator = false;
    unledgeredDeref(node, "a creator");
}

/// `node`, a root about to be linked under a parent or a host, has its
/// creator's reference still: the tree takes it over, so it ends now (the
/// parent bit, or the hosted link, keeps the node). O(1): only the node's
/// own total moves (and, a detached root of its document, its document's
/// foreign holds) - the link then carries what is left. Never garbage: the
/// node is being linked.
fn endCreatorReferenceForLink(node: *NodeBase) void {
    if (!node.rc_flags.creator) return;
    node.rc_flags.creator = false;
    dropRootReferenceForLink(node, "a creator's reference");
}

/// `node`, a root about to be linked, lets go of one reference the link
/// takes over (the creator's, a remover's): O(1), only the node's own total
/// and - a detached root of its document - its document's foreign holds
/// move; the link then carries what is left. Never garbage: the node is
/// being linked.
fn dropRootReferenceForLink(node: *NodeBase, comptime what: []const u8) void {
    if (node.rc < NodeBase.rc_one) {
        violate(null, "node {*} gave up " ++ what ++ " it does not hold", .{node});
        return;
    }
    node.rc -= NodeBase.rc_one;
    if (isHeld(node)) return;
    if (node.subtree_holds == 0) {
        violate(null, "subtree_holds of node {*} would become -1", .{node});
        return;
    }
    node.subtree_holds -= 1;
    adjustForeign(node, -1);
}

/// The nodes of `tree_root`'s host-including tree whose born reference is
/// still their creator's: all of them, and those it alone holds (count 1).
/// CRANE_REFCOUNT_CHECK's census at a document's free (Document.deinitOwn).
pub const CreatorCensus = struct { holding: u64 = 0, alone: u64 = 0 };

pub fn creatorCensus(tree_root: *NodeBase) CreatorCensus {
    var census: CreatorCensus = .{};
    addCreatorCensus(tree_root, &census);
    return census;
}

/// Iterative over the tree (a deep tree must not overflow the stack);
/// recursive only into hosted roots, which nest as shallowly as shadow trees
/// and templates do.
fn addCreatorCensus(tree_root: *NodeBase, census: *CreatorCensus) void {
    var node: *NodeBase = tree_root;
    while (true) {
        if (node.rc_flags.creator) {
            census.holding += 1;
            if (count(node) == 1) census.alone += 1;
        }
        var hosted: [2]?*NodeBase = undefined;
        for (hostedRootsOf(node, &hosted)) |maybe| if (maybe) |hosted_root| addCreatorCensus(hosted_root, census);
        node = nextInTree(tree_root, node) orelse return;
    }
}

/// The node after `node` in tree order within `tree_root`'s tree (not into
/// hosted roots), or null at the end.
pub fn nextInTree(tree_root: *NodeBase, node: *NodeBase) ?*NodeBase {
    if (node.firstChild()) |child| return child;
    var current = node;
    while (current != tree_root) {
        if (current.next_sibling) |sibling| return sibling;
        current = current.parent_node orelse return null;
    }
    return null;
}

/// `list`, the childNodes list of `node` (live, and holding `node`), is
/// being freed: `node`'s caches of it let it go. A node's caches of its
/// collections are RAW - the list holds the node, never the reverse (design
/// section 3, "node -> childNodes list -> node"), so no cycle - and must not
/// outlive the list: the next read makes a new one.
pub fn childNodesFreed(node: *runtime.Instance, list: *runtime.Instance) void {
    const accessor = hooks.read().child_nodes_freed orelse return;
    accessor(node, list);
}

/// `document`'s counts, or null for an instance that is not a live Document
/// (or before the Document impl installed its hook).
pub fn documentCounts(document: *runtime.Instance) ?*DocumentCounts {
    const accessor = hooks.read().document_counts orelse return null;
    return accessor(document);
}

/// The counts of the Document whose own node `document` is. The caller knows
/// it is alive: it is a root it just walked to, or a node in its tree.
fn countsOfDocumentNode(document: *NodeBase) ?*DocumentCounts {
    return documentCounts(document.registeredInstance() orelse return null);
}

/// The counts of `node`'s node document, through the Node impl's accessor,
/// which answers none for a document freed under its node (the slab
/// generation it keeps; lane ownerdoc) rather than read freed memory.
fn countsOfNodeDocument(node: *NodeBase) ?*DocumentCounts {
    if (node.node_type == NodeBase.DOCUMENT_NODE) return countsOfDocumentNode(node);
    const instance = node.registeredInstance() orelse return null;
    const accessor = hooks.read().node_document_counts orelse return null;
    return accessor(instance);
}

fn addTo(field: *u32, delta: i64, what: []const u8) void {
    const next = @as(i64, field.*) + delta;
    if (next < 0 or next > std.math.maxInt(u32)) {
        violate(null, "a document's {s} would become {d}", .{ what, next });
        return;
    }
    field.* = @intCast(next);
}

/// `tree_root`'s total changed by `delta`: when it is a detached root, its
/// document's foreign holds change with it.
fn adjustForeign(tree_root: *NodeBase, delta: i64) void {
    if (delta == 0 or !tree_root.rc_flags.foreign) return;
    const document = countsOfNodeDocument(tree_root) orelse return;
    addTo(&document.foreign_holds, delta, "foreign_holds");
    if (delta < 0) documentLowered(tree_root);
}

/// Whether `node` may be a detached root that counts in its document: not a
/// Document, and named by one.
fn countsAsForeign(node: *const NodeBase) bool {
    return node.node_type != NodeBase.DOCUMENT_NODE and node.documentKey() != 0;
}

// ============================================================================
// Tree links (design section 7, step 3): every parent and host link, with the
// holds it moves. SHADOW MODE: no ledger, no garbage sink - the counts are
// kept and checked, and decide nothing until step 7.
// ============================================================================

/// Insertion (DOM insert 7, append, the batch inserts): `node`, a root, is
/// linked under `parent`. Its holds leave its document's foreign holds and
/// join `parent`'s chain (and that chain's document's foreign holds, when it
/// ends at a detached root). The caller has linked the sibling and child
/// lists; this is the parent write.
pub fn linkChild(node: *NodeBase, parent: *NodeBase) void {
    if (node.parent_node != null) violate(null, "linkChild: node {*} already has a parent", .{node});
    if (node.rc_flags.hosted) violate(null, "linkChild: node {*} is a shadow root or template contents", .{node});
    // The tree takes the node over: its creator's reference ends (refcount7),
    // and so does the hold its remover kept it by across a move (refcount8).
    endCreatorReferenceForLink(node);
    endRemovalHoldForLink(node);
    refcount_audit.checkRead(node, .reinsertion, @returnAddress());
    refcount_audit.checkRead(parent, .reinsertion, @returnAddress());
    if (node.rc_flags.garbage) refcount_teardown.resurrect(node);
    const holds = node.subtree_holds;
    const was_foreign = node.rc_flags.foreign;
    node.rc_flags.foreign = false;
    node.setParent(parent);
    const delta: i64 = holds;
    // Nothing held in the subtree: no walk to the root (refcount step 7's
    // prerequisite (e)) - the tree version's counts are the parent's node
    // document's either way.
    const reached: ?*NodeBase = if (holds != 0) walkAdd(null, parent, delta) else null;
    const document = if (reached) |r| countsAt(parent, r) else countsOfParent(parent);
    if (document) |counts| bumpTreeVersionChild(counts, parent, node, .inserted);
    // No longer a detached root of its document.
    const own_counts = if (!was_foreign) null else if (sameNodeDocument(node, parent)) document else countsOfNodeDocument(node);
    if (was_foreign) foreignRootLeft(own_counts, node.documentBase());
    const tree_root = reached orelse return;
    // Within one document's detached trees, a move changes nothing there.
    if (was_foreign and tree_root.rc_flags.foreign and node.documentKey() == tree_root.documentKey()) return;
    if (was_foreign) {
        if (own_counts) |counts| addTo(&counts.foreign_holds, -delta, "foreign_holds");
        documentLowered(node);
    }
    adjustForeign(tree_root, delta);
}

/// Removal (DOM remove 7): `node` leaves its parent and is the root of a
/// detached tree of its document from here on. Its holds leave the old
/// parent's chain and count in its document's foreign holds.
pub fn unlinkChild(node: *NodeBase) void {
    unlink(node, false);
}

/// `unlinkChild` by a remover that keeps `node` across the steps that follow
/// the removal - the removing steps, transient observers and the mutation
/// record (DOM remove 11-16), and for a move the insertion that links it
/// again: WebKit's ContainerNode::removeChild keeps `Ref protectedOldChild`,
/// insertBefore the NodeVector of Ref<Node> collectChildrenAndRemoveFromOldParent
/// returns (refcount step 7's prerequisites (b) and (b2), lane refcount8).
/// One counted reference, taken AT the unlink - O(1): the node is a root by
/// then, so only its own total and its document's foreign holds move - so
/// the removed tree's total never passes through zero while the remover
/// still works on it. Ended by the node's next link (`linkChild`, O(1)
/// before its walk) or by the remover (`endRemovalHold`).
pub fn unlinkChildHeld(node: *NodeBase) void {
    unlink(node, true);
}

/// A remover's hold on `node` (`unlinkChildHeld`) ends, if its next link did
/// not end it first: O(1) while the node is still a root, and the moment its
/// tree may be garbage.
pub fn endRemovalHold(node: *NodeBase) void {
    if (!node.rc_flags.removal_held) return;
    node.rc_flags.removal_held = false;
    holderDeref(node);
}

/// `linkChild`'s end of a remover's hold: the link takes the node over.
fn endRemovalHoldForLink(node: *NodeBase) void {
    if (!node.rc_flags.removal_held) return;
    node.rc_flags.removal_held = false;
    dropRootReferenceForLink(node, "a remover's hold");
}

/// The remover's hold on `node`, a root just unlinked (`unlinkChildHeld`).
fn holdRemovedRoot(node: *NodeBase) void {
    if (node.rc_flags.removal_held) {
        violate(null, "node {*} already carries a remover's hold", .{node});
        return;
    }
    node.rc_flags.removal_held = true;
    holderRef(node);
}

fn unlink(node: *NodeBase, held: bool) void {
    const parent = node.parent_node orelse {
        violate(null, "unlinkChild: node {*} has no parent", .{node});
        return;
    };
    const holds = node.subtree_holds;
    node.setParent(null);
    const foreign = countsAsForeign(node);
    node.rc_flags.foreign = foreign;
    const delta: i64 = holds;
    // Nothing held in the subtree: no walk (as linkChild).
    const reached: ?*NodeBase = if (holds != 0) walkAdd(null, parent, -delta) else null;
    const document = if (reached) |r| countsAt(parent, r) else countsOfParent(parent);
    // A detached tree of its document from here on: the document waits for
    // it (`foreign_roots`), held or not.
    const own_counts: ?*DocumentCounts = if (!foreign) null else if (sameNodeDocument(node, parent)) document else countsOfNodeDocument(node);
    if (foreign) foreignRootJoined(own_counts);
    // The removed subtree, and the tree it left, may be garbage (step 7).
    defer {
        lowered(node);
        if (reached) |r| lowered(r);
    }
    // A remover's hold goes on once the node's own holds are counted where
    // they now belong, and before the audit looks at it (defers run last
    // first).
    defer if (held) holdRemovedRoot(node);
    if (document) |counts| bumpTreeVersionChild(counts, parent, node, .removed);
    const tree_root = reached orelse return;
    if (foreign and tree_root.rc_flags.foreign and node.documentKey() == tree_root.documentKey()) return;
    adjustForeign(tree_root, -delta);
    if (!foreign) return;
    if (own_counts) |counts| addTo(&counts.foreign_holds, delta, "foreign_holds");
}

/// Move (DOM move 19-20): `node`, still linked to its old parent, goes under
/// `new_parent` in the same tree (move requires one shadow-including root).
/// The new chain gains first, so no total passes through zero on the way.
pub fn moveChild(node: *NodeBase, new_parent: *NodeBase) void {
    const old_parent = node.parent_node orelse {
        violate(null, "moveChild: node {*} has no parent", .{node});
        return;
    };
    refcount_audit.checkRead(node, .reinsertion, @returnAddress());
    refcount_audit.checkRead(new_parent, .reinsertion, @returnAddress());
    node.setParent(new_parent);
    const holds = node.subtree_holds;
    const delta: i64 = holds;
    const moves = holds != 0 and old_parent != new_parent;
    const reached: ?*NodeBase = if (moves) walkAdd(null, new_parent, delta) else null;
    const counts_at = if (reached) |r| countsAt(new_parent, r) else countsOfParent(new_parent);
    if (counts_at) |counts| {
        bumpTreeVersion(counts, .{ .node = new_parent }, .tree);
        // The old parent's children changed too (a move is one version move).
        if (counts.version.layout_watch and old_parent != new_parent) layoutChanged(.{ .node = old_parent }, .tree);
    }
    const new_root = reached orelse return;
    const old_root = walkAdd(null, old_parent, -delta);
    if (new_root != old_root) {
        adjustForeign(new_root, delta);
        adjustForeign(old_root, -delta);
    }
}

/// The counts of `parent`'s node document - a Document's own - with no walk
/// to the root (refcount step 7's prerequisite (e), lane refcount8): a
/// connected parent's node document is its root, alive while it is; a
/// detached one's is read through the Node impl's generation-checked
/// accessor (a document freed under its node answers none).
fn countsOfParent(parent: *NodeBase) ?*DocumentCounts {
    if (parent.node_type == NodeBase.DOCUMENT_NODE) return countsOfDocumentNode(parent);
    if (parent.is_connected) if (parent.documentBase()) |document| return countsOfDocumentNode(document);
    return countsOfNodeDocument(parent);
}

/// The counts of `parent`'s node document, where `tree_root` is the root of
/// `parent`'s host-including tree: one lookup when that root is the document
/// itself (the common case), else through the Node impl's accessor.
fn countsAt(parent: *NodeBase, tree_root: *NodeBase) ?*DocumentCounts {
    if (parent.node_type == NodeBase.DOCUMENT_NODE) return countsOfDocumentNode(parent);
    if (isNodeDocumentOf(parent, tree_root)) return countsOfDocumentNode(tree_root);
    return countsOfNodeDocument(parent);
}

/// Whether `node`'s node document is `parent`'s (key compares only: nothing
/// is read through either node's document word).
fn sameNodeDocument(node: *const NodeBase, parent: *const NodeBase) bool {
    const parents: usize = if (parent.node_type == NodeBase.DOCUMENT_NODE) parent.keyAsDocument() else parent.documentKey();
    return node.documentKey() == parents;
}

/// A dying tree's teardown unlinks a child (dom.tree_teardown): the pointer
/// and the bit only. The tree's holds stay on its root, which takes them out
/// of its document's foreign holds when it is freed itself (`nodeFreed`).
pub fn unlinkForTeardown(node: *NodeBase) void {
    node.setParent(null);
}

/// A shadow root is attached to `host`, or a template's contents get their
/// template (`root` is parentless): its holds join the host's chain.
pub fn hostAttached(hosted_root: *NodeBase, host: *NodeBase) void {
    if (hosted_root.parent_node != null) violate(null, "hostAttached: node {*} has a parent", .{hosted_root});
    // The host takes it over: its creator's reference ends (refcount7).
    endCreatorReferenceForLink(hosted_root);
    refcount_audit.checkRead(hosted_root, .reinsertion, @returnAddress());
    refcount_audit.checkRead(host, .reinsertion, @returnAddress());
    if (hosted_root.rc_flags.garbage) refcount_teardown.resurrect(hosted_root);
    const holds = hosted_root.subtree_holds;
    const was_foreign = hosted_root.rc_flags.foreign;
    hosted_root.rc_flags.foreign = false;
    hosted_root.rc_flags.hosted = true;
    // A shadow root attached: the host's flat-tree children are its own now
    // (no tree version moves; a laid-out document's layout is told).
    if (host.registeredInstance()) |host_instance| @import("layout_source.zig").changed(host_instance, .tree);
    const own_counts = if (was_foreign) countsOfNodeDocument(hosted_root) else null;
    // No longer a detached root of its document.
    if (was_foreign) foreignRootLeft(own_counts, hosted_root.documentBase());
    if (holds == 0) return;
    const delta: i64 = holds;
    if (own_counts) |counts| {
        addTo(&counts.foreign_holds, -delta, "foreign_holds");
        documentLowered(hosted_root);
    }
    adjustForeign(walkAdd(null, host, delta), delta);
}

/// The host of `hosted_root` - a shadow root - is being torn down. In the
/// counts' own teardown of a garbage tree (a deferred teardown slice, not a
/// realm's coordinated teardown), when nothing holds the hosted tree (its
/// total is zero: no wrapper, holder or other reference on any node of it,
/// so nothing can reach it) it is garbage with its host and goes with it:
/// the answer is true, and the caller frees it now, in the host's teardown.
/// WebKit's Element::~Element drops the host's reference to its shadow root
/// (Element.cpp, Element::removeShadowRoot), and an unreferenced shadow tree
/// dies there, with its host - before the document whose teardown frees the
/// host. Handed to the deferred teardown queue as a root of its own
/// instead, a Document's shadow trees were freed after the Document, and
/// their nodes' teardown read the freed document (lane docfree1).
/// Otherwise - held, or a host torn down outside the counts (a realm's end,
/// a native owner's teardown, which frees the shadow root on its own) - it
/// lives on as a detached root of its document (`hostGone`): false.
pub fn hostTornDown(hosted_root: *NodeBase) bool {
    if (!hosted_root.rc_flags.hosted) return false;
    if (hosted_root.subtree_holds == 0 and refcount_teardown.inCountsTeardown(hosted_root)) {
        // Unhosted, and never a detached root of its document: its free is
        // the host's teardown's next step.
        hosted_root.rc_flags.hosted = false;
        return true;
    }
    hostGone(hosted_root);
    return false;
}

/// The host of a shadow root or of a template's contents is torn down, and
/// `hosted_root` lives on as a detached root of its document. The host's
/// dying tree keeps its total until its root is freed (`nodeFreed` takes it
/// out there, this root's holds included), so nothing walks the host's
/// chain; this root's holds count in its document from now on.
pub fn hostGone(hosted_root: *NodeBase) void {
    if (!hosted_root.rc_flags.hosted) return;
    hosted_root.rc_flags.hosted = false;
    const foreign = countsAsForeign(hosted_root);
    hosted_root.rc_flags.foreign = foreign;
    // A hosted root whose host is gone is a root of its own now: garbage
    // when nothing holds it.
    defer lowered(hosted_root);
    if (!foreign) return;
    const own_counts = countsOfNodeDocument(hosted_root);
    // A detached tree of its document: the document waits for it.
    foreignRootJoined(own_counts);
    if (hosted_root.subtree_holds == 0) return;
    if (own_counts) |counts| addTo(&counts.foreign_holds, hosted_root.subtree_holds, "foreign_holds");
}

/// `node`'s node document changes from the one counted by `old` to the one
/// counted by `new` (a node's first document, and adopt): it moves its
/// reference, and - a detached root - its holds. Null counts are a document
/// already freed, or none.
///
/// Adoption moves both documents' tree versions. A node's first node
/// document - its creation, `old` null - moves none: making a node mutates
/// no tree, and neither Blink nor WebKit moves the version for it (only
/// their ChildrenChanged, attribute and character data paths do), so
/// `document.createElement()` between `evaluate()` and `iterateNext()`
/// leaves an XPath iterator valid. No cache can hold a node no tree has
/// held yet; its insertion moves the version.
///
/// A detached root moves from the old document's detached trees to the new
/// one's (`foreign_roots`); `old_document` is the old document's NodeBase
/// while it lives, queued again if its free was waiting for that tree.
pub fn nodeDocumentChanged(node: *NodeBase, old: ?*DocumentCounts, new: ?*DocumentCounts, old_document: ?*NodeBase) void {
    if (node.node_type == NodeBase.DOCUMENT_NODE) return;
    if (old) |counts| {
        addTo(&counts.referencing_nodes, -1, "referencing_nodes");
        bumpTreeVersion(counts, .{ .node = node }, .tree);
    }
    if (new) |counts| {
        addTo(&counts.referencing_nodes, 1, "referencing_nodes");
        if (old != null) bumpTreeVersion(counts, .{ .node = node }, .tree);
    }
    if (node.parent_node != null or node.rc_flags.hosted) return;
    const holds: i64 = node.subtree_holds;
    const was_foreign = node.rc_flags.foreign;
    if (was_foreign) if (old) |counts| {
        addTo(&counts.foreign_holds, -holds, "foreign_holds");
        foreignRootLeft(counts, old_document);
    };
    node.rc_flags.foreign = new != null;
    if (new) |counts| {
        addTo(&counts.foreign_holds, holds, "foreign_holds");
        foreignRootJoined(counts);
    }
}

/// `node` is freed, and `counts` are its node document's (null when that
/// document is gone): its reference ends, and a detached root's holds - its
/// whole tree's, which goes with it - leave the foreign holds. The tree
/// version stays: freeing a node no tree holds is not a mutation of the
/// document (neither Blink nor WebKit moves theirs when a node dies), and an
/// XPath iterator over the document must survive a collection of unrelated
/// garbage (crane/xp2-result-gc.html). Nothing a version-keyed cache
/// remembers is freed under it: see `live_collections.IndexCache.fresh`.
pub fn nodeFreed(node: *NodeBase, counts: ?*DocumentCounts) void {
    // The audit: a realm's teardown frees its nodes; its re-checks go first.
    if (refcount_audit.on() and runtime.cleanup_coordinator.isContextTearingDown()) refcount_audit.realmTearingDown(node);
    // A hosted root - a template's contents, a shadow root - freed while its
    // host lives (a realm's coordinated teardown frees what its wrapper cache
    // names, in the cache's order): its holds leave the host's chain with it,
    // or the host's tree would count them for good and never be garbage
    // (refcount step 7a; tests/html/template_content_lifetime_test.zig).
    if (node.rc_flags.hosted and node.parent_node == null) {
        node.rc_flags.hosted = false;
        if (node.subtree_holds != 0) if (hostOf(node)) |host| {
            const tree_root = walkAdd(null, host, -@as(i64, node.subtree_holds));
            adjustForeign(tree_root, -@as(i64, node.subtree_holds));
            lowered(tree_root);
        };
    }
    // A node freed while its creator still had its born reference to offer:
    // its creator neither handed it to a wrapper or a tree nor dropped it
    // through `dom.node_creation.destroyUninserted` - a silent drop, which
    // step 7's counts would never free (refcount7; for step 7's agent-end
    // assertion). A Document too, since step 5i: its holder or its first
    // wrapper takes its reference over, or its creator ends it.
    if (diagnosticsOn() and node.rc_flags.creator)
        log.warn("a node was freed holding its creator's reference (node type {d}, {s})", .{ node.node_type, if (node.parent_node == null) "a root" else "in a tree" });
    // A remover that never ended its hold (refcount8: unlinkChildHeld's
    // pairing) - the counts would keep the tree for good once they decide.
    if (diagnosticsOn() and node.rc_flags.removal_held)
        log.warn("a node was freed carrying a remover's hold (node type {d})", .{node.node_type});
    if (node.node_type == NodeBase.DOCUMENT_NODE) return;
    const document = counts orelse return;
    addTo(&document.referencing_nodes, -1, "referencing_nodes");
    const lowers = node.rc_flags.foreign and node.subtree_holds != 0;
    if (node.rc_flags.foreign) {
        addTo(&document.foreign_holds, -@as(i64, node.subtree_holds), "foreign_holds");
        // The document goes after the last tree that names it.
        foreignRootLeft(document, node.documentBase());
    }
    node.rc_flags.foreign = false;
    // The document's last foreign hold may have gone with this tree: its own
    // tree may be garbage now (decision D6), as a release of the hold would
    // have told it (adjustForeign).
    if (lowers) documentLowered(node);
}

/// Whether `tree_root` is `node`'s node document (a key compare: no read
/// through the node's document word).
fn isNodeDocumentOf(node: *const NodeBase, tree_root: *const NodeBase) bool {
    return tree_root.node_type == NodeBase.DOCUMENT_NODE and node.documentKey() == tree_root.keyAsDocument();
}

// ============================================================================
// Shadow-mode checks: the counts' invariants, after every mutation
// ============================================================================

// process-wide: a diagnostic switch, set once by the WPT runner from CRANE_REFCOUNT_CHECK before any page runs; it changes no behaviour, only whether mutations check the counts
var tree_checks_requested: bool = false;

/// Turn the after-mutation checks on outside unit tests (the WPT runner's
/// `CRANE_REFCOUNT_CHECK=1`).
pub fn enableTreeChecks() void {
    tree_checks_requested = true;
    log.warn("tree checks on: every mutation checks the reference counts (CRANE_REFCOUNT_CHECK)", .{});
}

/// Whether a runner asked for the checks: the counts' diagnostics (a node
/// that outlives its document's storage, a document's counts at its free)
/// are logged then, and only then - unit tests free documents before their
/// nodes on purpose.
pub fn diagnosticsOn() bool {
    return tree_checks_requested;
}

/// Whether mutations check the counts: always in unit tests, and when a
/// runner asked for it.
pub inline fn treeChecksOn() bool {
    return builtin.is_test or tree_checks_requested;
}

pub const CheckError = error{ ParentBitMismatch, SubtreeHoldsMismatch, FlagMismatch };

/// A node's children are summed only up to this many: the after-mutation
/// check stays O(depth x fan-out) on a wide tree (verifyTree has no limit).
const check_fanout = 256;

/// After a mutation at `node`: check `node` and every host-including
/// ancestor (each against its children's totals). A violation is logged as
/// an error, which fails a unit test and is counted in a WPT run.
pub fn checkAround(node: *NodeBase) void {
    var current: ?*NodeBase = node;
    while (current) |at| : (current = up(null, at)) {
        checkNode(at, check_fanout) catch |err| {
            log.err("refcount: {s} at node {*} ({s}) after a mutation", .{ @errorName(err), at, at.nodeName() });
            return;
        };
    }
}

/// Check every node of `tree_root`'s host-including subtree (tests).
pub fn verifyTree(tree_root: *NodeBase) CheckError!void {
    try checkNode(tree_root, std.math.maxInt(usize));
    var child = tree_root.firstChild();
    while (child) |at| : (child = at.next_sibling) try verifyTree(at);
    var hosted: [2]?*NodeBase = undefined;
    for (hostedRootsOf(tree_root, &hosted)) |maybe| if (maybe) |hosted_root| try verifyTree(hosted_root);
}

/// The shadow root and the template contents `node` hosts (read without the
/// audit's report: refcount's own walk).
pub const hostedRoots = hostedRootsOf;

fn hostedRootsOf(node: *NodeBase, out: *[2]?*NodeBase) []?*NodeBase {
    out.* = .{ null, null };
    const instance = node.registeredInstance() orelse return out[0..0];
    if (node.is_shadow_host) {
        if (shadow_hosts.rootForHost(instance)) |shadow| out[0] = instance_bridge.getNodeBaseUnaudited(shadow);
    }
    if (instance.stateAs(interfaces.HTMLTemplateElement.State) != null) {
        if (template_contents.contentOf(instance)) |content| out[1] = instance_bridge.getNodeBaseUnaudited(content);
    }
    return out[0..2];
}

fn checkNode(node: *NodeBase, fanout: usize) CheckError!void {
    if (hasParentBit(node) != (node.parent_node != null)) return error.ParentBitMismatch;
    if (node.rc_flags.hosted and node.parent_node != null) return error.FlagMismatch;
    if (node.rc_flags.foreign and (node.parent_node != null or node.rc_flags.hosted or !countsAsForeign(node))) return error.FlagMismatch;
    // A detached root of a document is counted there - while it is
    // registered (a root already released by its teardown left the counts).
    if (node.registeredInstance() != null and node.parent_node == null and !node.rc_flags.hosted and countsAsForeign(node) and !node.rc_flags.foreign) return error.FlagMismatch;
    // A node with more children than `fanout` is not checked (a bounded
    // walk of its links: a node keeps no child list).
    {
        var children_seen: usize = 0;
        var walked = node.firstChild();
        while (walked) |at| : (walked = at.next_sibling) {
            children_seen += 1;
            if (children_seen > fanout) return;
        }
    }
    var total: u64 = @intFromBool(isHeld(node));
    var child = node.firstChild();
    while (child) |at| : (child = at.next_sibling) total += at.subtree_holds;
    var hosted: [2]?*NodeBase = undefined;
    for (hostedRootsOf(node, &hosted)) |maybe| if (maybe) |hosted_root| {
        if (!hosted_root.rc_flags.hosted) return error.FlagMismatch;
        total += hosted_root.subtree_holds;
    };
    if (total != node.subtree_holds) return error.SubtreeHoldsMismatch;
}

// ============================================================================
// Ref, GCReachableRef, WeakRef
// ============================================================================

/// The one counted type. `Ref(T)` and its siblings took any struct whose
/// first field was a NodeBase and cast to it - the shape of the WithBase node
/// types, which lane wb1 retired: a platform node's NodeBase is a field of
/// its State block, never the start of a struct. The parameter stays so the
/// call sites read as before (`Ref(NodeBase)`); anything else is refused.
pub const counts_only_node_base = true;

fn nodeBaseOf(comptime T: type, ptr: *T) *NodeBase {
    comptime assertNodeLike(T);
    return ptr;
}

fn assertNodeLike(comptime T: type) void {
    if (T != NodeBase) @compileError("Ref(" ++ @typeName(T) ++ "): the counted type is NodeBase");
}

/// One counted reference to a node (WebKit `Ref<T>`/`RefPtr<T>`; `?Ref(T)` is
/// the RefPtr). It ends with exactly one `release` or `take`; Zig copies it, so
/// a copy that outlives a release is a bug the ledger finds in Debug.
pub fn Ref(comptime T: type) type {
    comptime assertNodeLike(T);
    return struct {
        const Self = @This();

        ptr: *T,
        id: if (tracking) u64 else void,

        /// Adopts the reference `ptr` was born with (WebKit `adoptRef`): the
        /// count is unchanged. Exactly one adoption per node birth.
        pub fn adopt(ledger: *Ledger, ptr: *T) Self {
            ledger.checkThread();
            return .{ .ptr = ptr, .id = ledger.issue(nodeBaseOf(T, ptr), .ref, @returnAddress()) };
        }

        /// Takes a new reference to `ptr`.
        pub fn retain(ledger: *Ledger, ptr: *T) Self {
            ref(ledger, nodeBaseOf(T, ptr));
            return .{ .ptr = ptr, .id = ledger.issue(nodeBaseOf(T, ptr), .ref, @returnAddress()) };
        }

        /// Another reference to the same node.
        pub fn clone(self: Self, ledger: *Ledger) Self {
            return retain(ledger, self.ptr);
        }

        pub fn get(self: Self) *T {
            return self.ptr;
        }

        /// Ends this reference. `self` must not be used afterwards.
        pub fn release(self: *Self, ledger: *Ledger) void {
            const node = nodeBaseOf(T, self.ptr);
            const live = ledger.retire(self.id, node);
            if (tracking) self.id = 0;
            if (live) deref(ledger, node);
        }

        /// Hands the reference to code that holds it without a `Ref`: the
        /// ledger forgets it, the count is unchanged, and the caller owns
        /// ending it with `deref`.
        pub fn take(self: *Self, ledger: *Ledger) *T {
            const node = nodeBaseOf(T, self.ptr);
            _ = ledger.retire(self.id, node);
            if (tracking) self.id = 0;
            return self.ptr;
        }
    };
}

/// A `Ref` that also keeps the node's wrapper reachable by script
/// (WebKit `GCReachableRef<T>`): for tasks, pending mutation targets and
/// custom element reaction queues, holders that will hand the node to script
/// while no wrapper of their own reaches it. The node joins the ledger's
/// counted GC-reachable set, which the engine reads.
pub fn GCReachableRef(comptime T: type) type {
    return struct {
        const Self = @This();

        ref: Ref(T),

        pub fn retain(ledger: *Ledger, ptr: *T) error{OutOfMemory}!Self {
            const node = nodeBaseOf(T, ptr);
            const slot = try ledger.gc_reachable.getOrPut(ledger.gpa, node);
            const first = !slot.found_existing;
            if (first) slot.value_ptr.* = 0;
            const held = Ref(T).retain(ledger, ptr);
            // The ledger's entry kind says what to report on a leak.
            if (tracking) if (ledger.entries.getPtr(held.id)) |entry| {
                entry.kind = .gc_reachable_ref;
            };
            slot.value_ptr.* += 1;
            if (first) if (ledger.options.gc_reachable_observer) |observer| observer.changed(observer.context, node, true);
            return .{ .ref = held };
        }

        pub fn get(self: Self) *T {
            return self.ref.ptr;
        }

        pub fn release(self: *Self, ledger: *Ledger) void {
            const node = nodeBaseOf(T, self.ref.ptr);
            if (ledger.gc_reachable.getPtr(node)) |held| {
                held.* -= 1;
                if (held.* == 0) {
                    _ = ledger.gc_reachable.remove(node);
                    if (ledger.options.gc_reachable_observer) |observer| observer.changed(observer.context, node, false);
                }
            } else {
                ledger.violation("a GCReachableRef released on node {*}, which is in no GC-reachable set", .{node});
            }
            self.ref.release(ledger);
        }
    };
}

/// Whether a weak reference reads a node of a GARBAGE tree as gone (design
/// 1.4, "weak references see garbage at once": WebKit's WeakPtr is null from
/// the deletion on). True since step 7 (lane refcount9): a tree whose total
/// reaches zero is flagged and queued for teardown, and nothing may hand its
/// nodes out again before its slice frees them.
pub const weak_refs_see_garbage = true;

/// Whether `node`'s tree is garbage: its root is flagged. A connected node's
/// root is its node document, read in O(1); a detached node walks to its
/// root (O(depth)).
pub fn inGarbageTree(node: *NodeBase) bool {
    if (node.rc_flags.garbage) return true;
    if (node.is_connected and node.node_type != NodeBase.DOCUMENT_NODE) {
        if (node.documentBase()) |document| {
            if (document.node_type == NodeBase.DOCUMENT_NODE and document.parent_node == null) return document.rc_flags.garbage;
        }
    }
    return root(null, node).rc_flags.garbage;
}

/// A registry's weak link - a raw pointer plus the slab generation it was
/// taken at, never counted (design 1.3: a node kept alive by its own
/// registration would be a cycle with no external owner) - still names its
/// object: `instance` is the one taken at `generation`, and not a node of a
/// garbage tree. The step-5i registries read their links through this: a
/// document's focused area and target element, a style sheet load's element
/// and document, a form's named-element cache and past names.
pub fn weakLinkLive(instance: *const runtime.Instance, generation: u64) bool {
    if (runtime.SlabAllocator.generationOf(instance) != generation) return false;
    if (comptime !weak_refs_see_garbage) return true;
    // Through the bridge, which forgets a node in Node.deinit before its
    // NodeBase goes: a teardown can leave the slot's generation live
    // (docs/lessons/debugging-a-nodes-slab-generation-can-outlive-its-nodebase.md).
    const opaque_instance: *anyopaque = @ptrCast(@constCast(instance));
    const node = instance_bridge.getNodeBaseUnaudited(opaque_instance) orelse return true;
    return !inGarbageTree(node);
}

/// A weak reference: a raw pointer plus the slab generation of the node's
/// Instance when it was taken. `get` is null once the node was freed (or its
/// slot reissued) and - once weak references see garbage
/// (`weak_refs_see_garbage`) - for a node in a garbage tree. A registry that
/// must not keep its node alive uses this where it cannot unregister at the
/// node's removal (design 1.3).
pub fn WeakRef(comptime T: type) type {
    comptime assertNodeLike(T);
    return struct {
        const Self = @This();

        ptr: *T,
        instance: *const runtime.Instance,
        generation: u64,

        /// Null for a node already released by its teardown: it has no
        /// slot generation to compare.
        pub fn of(ptr: *T) ?Self {
            const instance: *const runtime.Instance = nodeBaseOf(T, ptr).registeredInstance() orelse return null;
            return .{ .ptr = ptr, .instance = instance, .generation = runtime.SlabAllocator.generationOf(instance) };
        }

        /// The node, or null when it is gone. O(depth) once weak references
        /// see garbage: the flag is on the tree's root. `ledger` is the
        /// agent's books (a test's hand-linked trees answer their hosts
        /// through it); production passes null until step 7 wires one.
        pub fn get(self: Self, ledger: ?*const Ledger) ?*T {
            if (runtime.SlabAllocator.generationOf(self.instance) != self.generation) return null;
            if (comptime weak_refs_see_garbage) {
                const node = nodeBaseOf(T, self.ptr);
                if (if (ledger != null) root(ledger, node).rc_flags.garbage else inGarbageTree(node)) return null;
            }
            return self.ptr;
        }
    };
}

// Tests: tests/dom/refcount_test.zig and its siblings (real nodes and the
// slab; the count word's own test moved there with lane wb1).
