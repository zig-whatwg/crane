//! GH #218, [ruling frame1-1]: a child navigable's cross-document navigation
//! commits from its own response's task - beside its traversable's session
//! history traversal queue, not as a "finalize a cross-document navigation"
//! item on it - while that queue holds nothing but OTHER frames' finalizes
//! (apply_history_step.commitsBesideQueue). The browsers commit each frame's
//! navigation apart from the other frames' (Chromium's RendererDidNavigate,
//! Gecko's SessionHistoryCommit; WebKit's queue carries traversals only);
//! whatever the browsers order against a commit keeps it on the queue:
//!
//! - a traversal, a reload, an update for navigable creation/destruction;
//! - synchronous navigation steps ("finalize a same-document navigation");
//! - a finalize of the same navigable, of an ancestor or of a descendant.
//!
//! A top-level traversable's navigation always takes the queue.
//!
//! No event loop runs here: the queue's service task cannot be queued, so
//! every appended item stays queued, as the predicate reads it.

const std = @import("std");
const testing = std.testing;
const html_core = @import("html_core");
const BrowsingContext = html_core.window.BrowsingContext;
const Navigables = html_core.window.Navigables;
const apply_history_step = html_core.navigation.apply_history_step;

/// A traversable with two frames, the first with a frame of its own.
const Tree = struct {
    navigables: *Navigables,
    top: *BrowsingContext,
    frame: *BrowsingContext,
    grandchild: *BrowsingContext,
    sibling: *BrowsingContext,

    fn init(navigables: *Navigables) !Tree {
        const top = try BrowsingContext.initTopLevel(testing.allocator, navigables);
        errdefer top.deinit();
        const frame = try BrowsingContext.initChild(testing.allocator, top);
        errdefer frame.deinit();
        const grandchild = try BrowsingContext.initChild(testing.allocator, frame);
        errdefer grandchild.deinit();
        const sibling = try BrowsingContext.initChild(testing.allocator, top);
        return .{ .navigables = navigables, .top = top, .frame = frame, .grandchild = grandchild, .sibling = sibling };
    }

    /// Children first; the traversable last, which destroys what its queue
    /// still holds.
    fn deinit(self: Tree) void {
        self.grandchild.deinit();
        self.frame.deinit();
        self.sibling.deinit();
        self.top.deinit();
    }

    fn queued(self: Tree) usize {
        const queue = self.top.traversal_queue orelse return 0;
        return queue.items.items.len;
    }
};

test "a child navigable commits beside an empty queue; a top-level traversable never does" {
    var navigables = Navigables.init(testing.allocator);
    defer navigables.deinit();
    const tree = try Tree.init(&navigables);
    defer tree.deinit();

    try testing.expect(apply_history_step.commitsBesideQueue(tree.frame));
    try testing.expect(apply_history_step.commitsBesideQueue(tree.grandchild));
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.top));
}

test "another frame's finalize queued does not hold a frame's commit" {
    var navigables = Navigables.init(testing.allocator);
    defer navigables.deinit();
    const tree = try Tree.init(&navigables);
    defer tree.deinit();

    try testing.expect(apply_history_step.finalizeCrossDocument(tree.sibling, testing.allocator, 1));
    try testing.expectEqual(@as(usize, 1), tree.queued());
    // The sibling's line is neither the frame's nor its frame's.
    try testing.expect(apply_history_step.commitsBesideQueue(tree.frame));
    try testing.expect(apply_history_step.commitsBesideQueue(tree.grandchild));
    // The sibling's own next navigation waits behind its first.
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.sibling));
}

test "a finalize of the same navigable, an ancestor or a descendant keeps a frame's commit on the queue" {
    var navigables = Navigables.init(testing.allocator);
    defer navigables.deinit();
    const tree = try Tree.init(&navigables);
    defer tree.deinit();

    // The frame's earlier navigation, waiting its turn.
    try testing.expect(apply_history_step.finalizeCrossDocument(tree.frame, testing.allocator, 1));
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.frame));
    // Its descendant, whose document the frame's commit unloads.
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.grandchild));
    // A frame of another line is not held.
    try testing.expect(apply_history_step.commitsBesideQueue(tree.sibling));
}

test "a descendant's finalize queued keeps its ancestor frame's commit on the queue" {
    var navigables = Navigables.init(testing.allocator);
    defer navigables.deinit();
    const tree = try Tree.init(&navigables);
    defer tree.deinit();

    try testing.expect(apply_history_step.finalizeCrossDocument(tree.grandchild, testing.allocator, 1));
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.frame));
    try testing.expect(apply_history_step.commitsBesideQueue(tree.sibling));
}

test "a traversal queued keeps every frame's commit on the queue" {
    var navigables = Navigables.init(testing.allocator);
    defer navigables.deinit();
    const tree = try Tree.init(&navigables);
    defer tree.deinit();

    apply_history_step.traverse(tree.top, testing.allocator, .{ .delta = -1 }, .{});
    try testing.expectEqual(@as(usize, 1), tree.queued());
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.frame));
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.sibling));
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.grandchild));
}

test "a reload queued keeps every frame's commit on the queue" {
    var navigables = Navigables.init(testing.allocator);
    defer navigables.deinit();
    const tree = try Tree.init(&navigables);
    defer tree.deinit();

    apply_history_step.reload(tree.sibling, testing.allocator, 1, .reload);
    try testing.expectEqual(@as(usize, 1), tree.queued());
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.frame));
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.sibling));
}

test "an update for navigable creation or destruction queued keeps a frame's commit on the queue" {
    var navigables = Navigables.init(testing.allocator);
    defer navigables.deinit();
    const tree = try Tree.init(&navigables);
    defer tree.deinit();

    apply_history_step.updateForNavigableCreationDestruction(tree.top);
    try testing.expectEqual(@as(usize, 1), tree.queued());
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.frame));
}

test "synchronous navigation steps queued keep a frame's commit on the queue, whichever navigable they target" {
    var navigables = Navigables.init(testing.allocator);
    defer navigables.deinit();
    const tree = try Tree.init(&navigables);
    defer tree.deinit();

    // The traversable's history.pushState(), say: its finalize waits.
    apply_history_step.finalizeSameDocument(tree.sibling, testing.allocator, .{ .entry = 1, .replaces = null });
    try testing.expectEqual(@as(usize, 1), tree.queued());
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.frame));
}

test "anything else queued behind other frames' finalizes still holds a frame's commit" {
    var navigables = Navigables.init(testing.allocator);
    defer navigables.deinit();
    const tree = try Tree.init(&navigables);
    defer tree.deinit();

    try testing.expect(apply_history_step.finalizeCrossDocument(tree.sibling, testing.allocator, 1));
    try testing.expect(apply_history_step.commitsBesideQueue(tree.frame));
    apply_history_step.traverse(tree.top, testing.allocator, .{ .delta = -1 }, .{});
    try testing.expectEqual(@as(usize, 2), tree.queued());
    try testing.expect(!apply_history_step.commitsBesideQueue(tree.frame));
}
