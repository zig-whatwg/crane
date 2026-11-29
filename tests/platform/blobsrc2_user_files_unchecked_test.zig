//! readPickedFile's mode (lane blobsrc2, the user's ruling blobsrc2-9;
//! docs/platform-protocol.md 6.10.3): `.snapshot` reads a picked file only
//! while it is the file that was chosen - its size and modification time as
//! they were - and `.unchecked` reads it as it now is, for the consumers that
//! upload or store a changed file's new bytes (form submission, fetch(),
//! XMLHttpRequest, sendBeacon, IndexedDB). A file that is gone is
//! `.not_found` either way.

const std = @import("std");
const platform = @import("platform");
const testing = std.testing;

fn ignoreEvent(context: ?*anyopaque, event: *const platform.PlatformEvent) callconv(.c) void {
    _ = .{ context, event };
}

const no_events: platform.EventSink = .{ .context = null, .post = ignoreEvent };

const Picked = struct {
    token: ?platform.FileToken = null,
    size: u64 = 0,

    fn reply(self: *Picked) platform.Reply(platform.PickedFile) {
        return .{ .context = self, .deliver = &deliver, .drop = &drop };
    }
    fn deliver(context: *anyopaque, value: *const platform.PickedFile) callconv(.c) void {
        const self: *Picked = @ptrCast(@alignCast(context));
        self.token = value.token;
        self.size = value.size;
    }
    fn drop(_: *anyopaque) callconv(.c) void {}
};

/// One read's answer, copied ("Crane copies what it keeps").
const Read = struct {
    answered: bool = false,
    status: platform.PickedFileReadStatus = .ok,
    bytes: [64]u8 = undefined,
    len: usize = 0,

    fn reply(self: *Read) platform.Reply(platform.PickedFileRead) {
        return .{ .context = self, .deliver = &deliver, .drop = &drop };
    }
    fn deliver(context: *anyopaque, value: *const platform.PickedFileRead) callconv(.c) void {
        const self: *Read = @ptrCast(@alignCast(context));
        self.answered = true;
        self.status = value.status;
        const bytes = value.bytes.slice();
        @memcpy(self.bytes[0..bytes.len], bytes);
        self.len = bytes.len;
    }
    fn drop(context: *anyopaque) callconv(.c) void {
        const self: *Read = @ptrCast(@alignCast(context));
        self.answered = true;
        self.status = .not_readable;
    }
    fn text(self: *const Read) []const u8 {
        return self.bytes[0..self.len];
    }
};

test "a picked file changed since it was chosen: .snapshot answers not_readable, .unchecked its new bytes" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "f.txt", .data = "chosen" });
    var buffer: [std.fs.max_path_bytes]u8 = undefined;
    const path = buffer[0..try tmp.dir.realPathFile(testing.io, "f.txt", &buffer)];

    const browser = try platform.createBrowserPlatform(testing.allocator, &.{}, no_events);
    defer platform.destroyBrowserPlatform(browser);
    var picked: Picked = .{};
    platform.userFile(browser, platform.Str.from(path), picked.reply());
    const token = picked.token orelse return error.NotChosen;
    try testing.expectEqual(@as(u64, 6), picked.size);

    // Unchanged: both modes read it.
    var both: [2]Read = .{ .{}, .{} };
    platform.readPickedFile(browser, token, 0, 64, .snapshot, both[0].reply());
    platform.readPickedFile(browser, token, 0, 64, .unchecked, both[1].reply());
    for (&both) |*read| {
        try testing.expect(read.answered);
        try testing.expectEqual(platform.PickedFileReadStatus.ok, read.status);
        try testing.expectEqualStrings("chosen", read.text());
    }

    // Changed, longer: the snapshot read refuses it; the unchecked one
    // reads the file as it now is, past the size it was chosen with.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "f.txt", .data = "changed, and longer" });
    var snapshot: Read = .{};
    platform.readPickedFile(browser, token, 0, 64, .snapshot, snapshot.reply());
    try testing.expectEqual(platform.PickedFileReadStatus.not_readable, snapshot.status);
    var now_is: Read = .{};
    platform.readPickedFile(browser, token, 0, 64, .unchecked, now_is.reply());
    try testing.expectEqual(platform.PickedFileReadStatus.ok, now_is.status);
    try testing.expectEqualStrings("changed, and longer", now_is.text());
    var tail: Read = .{};
    platform.readPickedFile(browser, token, 9, 64, .unchecked, tail.reply());
    try testing.expectEqualStrings("and longer", tail.text());

    // Gone: not_found in either mode.
    try tmp.dir.deleteFile(testing.io, "f.txt");
    var gone: [2]Read = .{ .{}, .{} };
    platform.readPickedFile(browser, token, 0, 64, .snapshot, gone[0].reply());
    platform.readPickedFile(browser, token, 0, 64, .unchecked, gone[1].reply());
    for (&gone) |*read| try testing.expectEqual(platform.PickedFileReadStatus.not_found, read.status);
    platform.releasePickedFile(browser, token);
}
