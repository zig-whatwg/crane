//! A session history entry's serialized state with an attachments sidecar
//! (lane blobsync1): history.pushState/replaceState and the navigation API
//! serialize their state with StructuredSerializeForStorage's sidecar, so a
//! file-backed Blob or File in it is a handle - its retained file.BlobData -
//! not its bytes (navigation_entries.serialize). The entry owns one
//! reference to the sidecar and every copy of the state its own (clone); a
//! reference goes when its state does: the entry's state replaced, the entry
//! pruned, the traversable's session history ended. The sidecar is engine-
//! free, so an entry keeps it after its document and realm are gone.
//!
//! Engine-free: html_core holds the sidecar opaquely, through its retain
//! and release; here a counted stand-in, freed when its last reference
//! goes, as a runtime.SerializedAttachments releases its BlobData (and a
//! BlobData its file) then.

const std = @import("std");
const testing = std.testing;
const joint = @import("html_core").navigation.joint_history;

const top: u64 = 1;

/// A sidecar whose references are counted: `freed` once the last goes.
const Counted = struct {
    refs: u32 = 0,
    freed: u32 = 0,

    const sidecar: joint.SerializedState.Sidecar = .{ .retain = retain, .release = release };

    fn retain(ptr: *anyopaque) void {
        const self: *Counted = @ptrCast(@alignCast(ptr));
        self.refs += 1;
    }

    fn release(ptr: *anyopaque) void {
        const self: *Counted = @ptrCast(@alignCast(ptr));
        self.refs -= 1;
        if (self.refs == 0) self.freed += 1;
    }

    /// A serialized state with this sidecar: its one reference.
    fn state(self: *Counted, bytes: []const u8) !joint.SerializedState {
        const owned = try testing.allocator.dupe(u8, bytes);
        self.refs += 1;
        return .{ .attached = .{ .bytes = owned, .attachments = self, .sidecar = &sidecar } };
    }
};

test "a copy of a state shares its sidecar, and each copy lets its own reference go" {
    var file: Counted = .{};
    var state = try file.state("record");
    var copy = try state.clone(testing.allocator);
    try testing.expect(copy.attached.attachments == state.attached.attachments);
    try testing.expectEqual(@as(u32, 2), file.refs);
    try testing.expect(copy.attached.bytes.ptr != state.attached.bytes.ptr);
    try testing.expectEqualSlices(u8, "record", copy.attached.bytes);
    copy.deinit(testing.allocator);
    try testing.expectEqual(@as(u32, 0), file.freed);
    state.deinit(testing.allocator);
    try testing.expectEqual(@as(u32, 1), file.freed);
}

test "an entry keeps its state's sidecar until replaceState replaces the entry" {
    var first: Counted = .{};
    var second: Counted = .{};
    var h = joint.JointHistory.init(testing.allocator);
    try h.addInitialEntry(top, "http://x.test/", null, "http://x.test");
    try h.commitSameDocument(top, "http://x.test/#1", try first.state("one"), .push, null);
    try testing.expectEqual(@as(u32, 0), first.freed);
    try testing.expectEqualSlices(u8, "one", h.currentEntry(top).?.state.attached.bytes);
    // replaceState: a new entry in the replaced one's place.
    try h.commitSameDocument(top, "http://x.test/#1", try second.state("two"), .replace, null);
    try testing.expectEqual(@as(u32, 1), first.freed);
    try testing.expectEqual(@as(u32, 0), second.freed);
    try testing.expectEqualSlices(u8, "two", h.currentEntry(top).?.state.attached.bytes);
    // The traversable's end.
    h.deinit();
    try testing.expectEqual(@as(u32, 1), first.freed);
    try testing.expectEqual(@as(u32, 1), second.freed);
}

test "a push from an earlier step prunes the forward entries and their sidecars" {
    var kept: Counted = .{};
    var pruned: Counted = .{};
    var h = joint.JointHistory.init(testing.allocator);
    try h.addInitialEntry(top, "http://x.test/1", null, "http://x.test");
    try h.commitSameDocument(top, "http://x.test/1#a", try kept.state("a"), .push, null);
    try h.commitSameDocument(top, "http://x.test/1#b", try pruned.state("b"), .push, null);
    // Back one step, then a cross-document push: #b's entry is forward
    // history, cleared.
    h.current_step = h.stepByDelta(-1).?;
    try h.commitDocument(top, "http://x.test/2", null, "http://x.test", .push);
    try testing.expectEqual(@as(u32, 1), pruned.freed);
    try testing.expectEqual(@as(u32, 0), kept.freed);
    h.deinit();
    try testing.expectEqual(@as(u32, 1), kept.freed);
}

test "navigation API state: updateCurrentEntry's new state lets the old one's sidecar go" {
    var old: Counted = .{};
    var new: Counted = .{};
    var h = joint.JointHistory.init(testing.allocator);
    try h.addInitialEntry(top, "http://x.test/", null, "http://x.test");
    try h.setCurrentApiState(top, try old.state("old"));
    try testing.expectEqual(@as(u32, 0), old.freed);
    try h.setCurrentApiState(top, try new.state("new"));
    try testing.expectEqual(@as(u32, 1), old.freed);
    // A same-document push with no state of its own carries the active
    // entry's navigation API state: a copy, sharing the sidecar.
    try h.commitSameDocument(top, "http://x.test/#2", .null, .push, null);
    const current = h.currentEntry(top).?;
    try testing.expectEqualSlices(u8, "new", current.api_state.attached.bytes);
    h.deinit();
    try testing.expectEqual(@as(u32, 1), new.freed);
}
