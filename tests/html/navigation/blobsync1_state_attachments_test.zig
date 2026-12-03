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
//! Engine-free: the sidecar's one attachment counts its releases, as a
//! BlobData's last reference releases its file.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const joint = @import("html_core").navigation.joint_history;

const top: u64 = 1;

/// A sidecar's attachment whose releases are counted.
const Counted = struct {
    released: u32 = 0,

    fn release(ptr: *anyopaque) void {
        const self: *Counted = @ptrCast(@alignCast(ptr));
        self.released += 1;
    }

    /// A serialized state whose record names this attachment: one reference
    /// to a new sidecar, which holds it.
    fn state(self: *Counted, bytes: []const u8) !joint.SerializedState {
        const attachments = try runtime.SerializedAttachments.create(testing.allocator);
        errdefer attachments.release();
        _ = try attachments.append(runtime.SerializedAttachments.blob_tag, self, &release);
        return .{ .attached = .{ .bytes = try testing.allocator.dupe(u8, bytes), .attachments = attachments } };
    }
};

test "a copy of a state shares its sidecar, and each copy lets its own reference go" {
    var file: Counted = .{};
    var state = try file.state("record");
    var copy = try state.clone(testing.allocator);
    try testing.expect(copy.attached.attachments == state.attached.attachments);
    try testing.expect(copy.attached.bytes.ptr != state.attached.bytes.ptr);
    try testing.expectEqualSlices(u8, "record", copy.attached.bytes);
    copy.deinit(testing.allocator);
    try testing.expectEqual(@as(u32, 0), file.released);
    state.deinit(testing.allocator);
    try testing.expectEqual(@as(u32, 1), file.released);
}

test "an entry keeps its state's sidecar until replaceState replaces the entry" {
    var first: Counted = .{};
    var second: Counted = .{};
    var h = joint.JointHistory.init(testing.allocator);
    try h.addInitialEntry(top, "http://x.test/", null, "http://x.test");
    try h.commitSameDocument(top, "http://x.test/#1", try first.state("one"), .push, null);
    try testing.expectEqual(@as(u32, 0), first.released);
    try testing.expectEqualSlices(u8, "one", h.currentEntry(top).?.state.attached.bytes);
    // replaceState: a new entry in the replaced one's place.
    try h.commitSameDocument(top, "http://x.test/#1", try second.state("two"), .replace, null);
    try testing.expectEqual(@as(u32, 1), first.released);
    try testing.expectEqual(@as(u32, 0), second.released);
    try testing.expectEqualSlices(u8, "two", h.currentEntry(top).?.state.attached.bytes);
    // The traversable's end.
    h.deinit();
    try testing.expectEqual(@as(u32, 1), first.released);
    try testing.expectEqual(@as(u32, 1), second.released);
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
    try testing.expectEqual(@as(u32, 1), pruned.released);
    try testing.expectEqual(@as(u32, 0), kept.released);
    h.deinit();
    try testing.expectEqual(@as(u32, 1), kept.released);
}

test "navigation API state: updateCurrentEntry's new state lets the old one's sidecar go" {
    var old: Counted = .{};
    var new: Counted = .{};
    var h = joint.JointHistory.init(testing.allocator);
    try h.addInitialEntry(top, "http://x.test/", null, "http://x.test");
    try h.setCurrentApiState(top, try old.state("old"));
    try testing.expectEqual(@as(u32, 0), old.released);
    try h.setCurrentApiState(top, try new.state("new"));
    try testing.expectEqual(@as(u32, 1), old.released);
    // A same-document push with no state of its own carries the active
    // entry's navigation API state: a copy, sharing the sidecar.
    try h.commitSameDocument(top, "http://x.test/#2", .null, .push, null);
    const current = h.currentEntry(top).?;
    try testing.expectEqualSlices(u8, "new", current.api_state.attached.bytes);
    h.deinit();
    try testing.expectEqual(@as(u32, 1), new.released);
}
