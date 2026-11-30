//! The serialization records' sidecar (src/runtime/serialization_record.zig,
//! SerializedAttachments; lane blobsrc1, reviewed by lane blobsrc2): a
//! [Serializable] interface's steps may attach an owned handle to a
//! serialization that carries a sidecar, the sidecar is made only when one
//! is attached, each attachment is released exactly once with the sidecar's
//! last reference, and a record that names one the sidecar does not have -
//! or a serialization with no sidecar at all - is a DataCloneError, never a
//! crash (ruling blobsrc2-1, fix b2: addAttachment had `orelse unreachable`).

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const SerializationRecord = runtime.SerializationRecord;
const DeserializationRecord = runtime.DeserializationRecord;
const SerializedAttachments = runtime.SerializedAttachments;

const Handle = struct {
    released: u32 = 0,

    fn release(ptr: *anyopaque) void {
        const self: *Handle = @ptrCast(@alignCast(ptr));
        self.released += 1;
    }
};

test "a serialization with no sidecar refuses an attachment with DataCloneError" {
    var serialized = SerializationRecord.init(testing.allocator, true);
    defer serialized.deinit();
    var handle: Handle = .{};
    try testing.expect(!serialized.supportsAttachments());
    try testing.expectError(error.DataCloneError, serialized.addAttachment(SerializedAttachments.blob_tag, &handle, &Handle.release));
    // Refused: the caller still owns the handle.
    try testing.expectEqual(@as(u32, 0), handle.released);
}

test "the sidecar is made on the first attachment and releases each handle once, with its last reference" {
    var slot: ?*SerializedAttachments = null;
    var serialized = SerializationRecord.init(testing.allocator, false);
    defer serialized.deinit();
    serialized.attachments = .{ .allocator = testing.allocator, .slot = &slot };
    try testing.expect(serialized.supportsAttachments());
    try testing.expect(slot == null);

    var first: Handle = .{};
    var second: Handle = .{};
    try testing.expectEqual(@as(u32, 0), try serialized.addAttachment(SerializedAttachments.blob_tag, &first, &Handle.release));
    try testing.expectEqual(@as(u32, 1), try serialized.addAttachment(SerializedAttachments.blob_tag, &second, &Handle.release));
    const attachments = slot.?;

    // A second owner (a message delivered twice, say), then both let go.
    _ = attachments.retain();
    attachments.release();
    try testing.expectEqual(@as(u32, 0), first.released);
    attachments.release();
    try testing.expectEqual(@as(u32, 1), first.released);
    try testing.expectEqual(@as(u32, 1), second.released);
}

test "reading an attachment the sidecar lacks, or with the wrong tag, is a DataCloneError" {
    var slot: ?*SerializedAttachments = null;
    var serialized = SerializationRecord.init(testing.allocator, false);
    defer serialized.deinit();
    serialized.attachments = .{ .allocator = testing.allocator, .slot = &slot };
    var handle: Handle = .{};
    _ = try serialized.addAttachment(SerializedAttachments.blob_tag, &handle, &Handle.release);
    defer slot.?.release();

    const with: DeserializationRecord = .{ .bytes = "", .attachments = slot.? };
    try testing.expectEqual(@as(*anyopaque, &handle), try with.readAttachment(0, SerializedAttachments.blob_tag));
    try testing.expectError(error.DataCloneError, with.readAttachment(1, SerializedAttachments.blob_tag));
    try testing.expectError(error.DataCloneError, with.readAttachment(0, SerializedAttachments.blob_tag + 1));
    const without: DeserializationRecord = .{ .bytes = "" };
    try testing.expectError(error.DataCloneError, without.readAttachment(0, SerializedAttachments.blob_tag));
}
