//! `engine.structuredSerializeForStorageWithAttachments` (lane blobsrc1's
//! operation, reviewed by lane blobsrc2): HTML StructuredSerializeForStorage
//! with forStorage true - SharedArrayBuffer and WebAssembly.Module throw
//! DataCloneError at once - whose [Serializable] platform objects may put an
//! engine-neutral handle in the result's sidecar instead of their bytes. A
//! file-backed Blob or File puts its retained `file.BlobData` there and is
//! not read: IndexedDB's "clone a value" (IDB 5.11 step 3) runs this in
//! add()/put()/update(), and no browser reads the file there (Chromium's
//! V8ScriptValueSerializer::WriteFile records the file's size and time;
//! Gecko's WriteBlob its size; WebKit writes the blob in putOrAddOnServer).
//!
//! Values come as the binding hands them over (lesson
//! architecture-a-spec-operation-must-accept-the-bindings-value-forms.md):
//! inline primitives, a bare platform object (`.instance`) and engine
//! handles for objects that contain one.
//!
//! Also the inline operation's contract for the same Blob: it reads the
//! file, and a failed read is the Blob's serialization steps failing - a
//! DataCloneError thrown - never `OperationFailed`, which the protocol keeps
//! for the engine itself failing (ruling blobsrc2-1, fix b1).

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const dom = @import("dom");
const Page = @import("urlpattern_realm.zig").Page;

const blob_bytes = dom.blob_bytes;

/// A file-backed source the test controls: its bytes, whether it is gone
/// from disk, and how often it was read.
const FakeFile = struct {
    bytes: []const u8,
    gone: bool = false,
    reads: u32 = 0,
    released: u32 = 0,

    const ops: blob_bytes.FileSourceOps = .{ .read = &read, .release = &release };

    fn read(ctx: *anyopaque, offset: u64, length: u32, allocator: std.mem.Allocator) blob_bytes.FileReadError![]u8 {
        const self: *FakeFile = @ptrCast(@alignCast(ctx));
        self.reads += 1;
        if (self.gone) return error.NotFoundError;
        const start: usize = @intCast(@min(offset, self.bytes.len));
        const n = @min(@as(usize, length), self.bytes.len - start);
        return allocator.dupe(u8, self.bytes[start..][0..n]);
    }

    fn release(ctx: *anyopaque) void {
        const self: *FakeFile = @ptrCast(@alignCast(ctx));
        self.released += 1;
    }
};

/// A File of `realm` backed by `fake`, as file selection makes one
/// (html/file_selection.zig fileOfPicked): its snapshot is the fake's size.
/// Returns the File and its data (shared, for the refcount checks).
fn fileBackedFile(realm: runtime.Context, fake: *FakeFile, name: []const u8, relative_path: []const u8) !struct { *runtime.Instance, *blob_bytes.BlobData } {
    const backing = try blob_bytes.FileBacking.init(realm.allocator, fake, &FakeFile.ops, fake.bytes.len, 1_700_000_000_000_000_000);
    defer backing.release();
    const data = try blob_bytes.BlobData.initFile(realm.allocator, backing, "text/plain");
    errdefer data.deinit();
    const file = try blob_bytes.createFileFromData(realm, data, name, 1_700_000_000_000, relative_path);
    return .{ file, data };
}

fn evaluate(realm: runtime.Context, source: []const u8) !engine.Owned {
    const Reports = struct {
        count: usize = 0,
        fn report(host: ?*anyopaque, _: *const engine.ErrorInfo) void {
            const self: *@This() = @ptrCast(@alignCast(host.?));
            self.count += 1;
        }
    };
    var reports: Reports = .{};
    const result = try engine.evaluateClassicScript(realm, .{ .utf8 = source }, "", null, .{ .host = &reports, .report = Reports.report });
    errdefer result.release();
    try testing.expectEqual(@as(usize, 0), reports.count);
    return result;
}

fn refs(data: *blob_bytes.BlobData) u32 {
    return @intCast(data.ref_count.load(.acquire));
}

fn attachmentCount(serialized: *const engine.SerializedForStorage) usize {
    const attachments = serialized.attachments orelse return 0;
    return attachments.items.items.len;
}

/// What a serialization that fails gives: the error the operation returned
/// and, caught (engine.completionOf), the thrown value's `name`.
const Thrown = struct {
    realm: runtime.Context,
    value: runtime.JSValue,
    with_attachments: bool,
    /// The operation's own error, before completionOf looks at what is
    /// pending: a step's failure is a throw (ExceptionPending), never the
    /// engine failing (OperationFailed).
    returned: ?engine.Error = null,

    fn run(data: ?*anyopaque) engine.Error!void {
        const self: *@This() = @ptrCast(@alignCast(data.?));
        self.serialize() catch |err| {
            self.returned = err;
            return err;
        };
    }

    fn serialize(self: *@This()) engine.Error!void {
        if (self.with_attachments) {
            var serialized = try engine.structuredSerializeForStorageWithAttachments(self.realm, self.value, testing.allocator);
            serialized.deinit(testing.allocator);
        } else {
            const bytes = try engine.structuredSerializeForStorage(self.realm, self.value, testing.allocator);
            testing.allocator.free(bytes);
        }
    }

    /// The thrown value's name; fails when the operation returned
    /// OperationFailed.
    fn name(realm: runtime.Context, value: runtime.JSValue, with_attachments: bool) ![]u8 {
        var thrown: Thrown = .{ .realm = realm, .value = value, .with_attachments = with_attachments };
        const completion = (try engine.completionOf(realm, Thrown.run, &thrown)) orelse return error.TestExpectedError;
        defer completion.release();
        try testing.expect(thrown.returned != null);
        try testing.expect(thrown.returned.? != error.OperationFailed);
        const got = try engine.getProperty(realm, completion.value, "name");
        defer got.release();
        return engine.convertToDOMString(realm, got.value, testing.allocator);
    }
};

test "a file-backed File is kept as a handle in the sidecar, its file not read, and comes back whole" {
    var fake: FakeFile = .{ .bytes = "file-bytes" };
    const page = try Page.open();
    defer page.close();
    const made = try fileBackedFile(page.realm, &fake, "leaf.txt", "dir/leaf.txt");
    const file, const data = made;
    try testing.expectEqual(@as(u32, 1), refs(data));

    // Deleted after selection: the clone step must still succeed.
    fake.gone = true;
    var serialized = try engine.structuredSerializeForStorageWithAttachments(page.realm, .{ .instance = file }, testing.allocator);
    var serialized_live = true;
    defer if (serialized_live) serialized.deinit(testing.allocator);
    try testing.expectEqual(@as(u32, 0), fake.reads);
    try testing.expectEqual(@as(usize, 1), attachmentCount(&serialized));
    // The sidecar holds one reference of its own.
    try testing.expectEqual(@as(u32, 2), refs(data));

    // StructuredDeserialize with the sidecar BORROWED: a new File over the
    // same data, its name, lastModified and webkitRelativePath kept.
    const clone = try engine.structuredDeserializeWithOptions(page.realm, serialized.bytes, .{ .attachments = serialized.attachments });
    defer clone.release();
    const copy = engine.convertToPlatformObject(page.realm, clone.borrow()) orelse return error.NotAPlatformObject;
    try testing.expect(copy != file);
    try testing.expectEqualStrings("File", copy.vtable.name);
    var name = try interfaces.File.get_name(copy);
    defer name.deinit(page.realm.allocator);
    try testing.expectEqualStrings("leaf.txt", name.asSlice());
    try testing.expectEqual(@as(i64, 1_700_000_000_000), try interfaces.File.get_lastModified(copy));
    // A USVString getter's result is the binding's to free: a copy.
    const relative = try interfaces.File.get_webkitRelativePath(copy);
    defer if (relative.len > 0) copy.ctx.allocator.free(relative);
    try testing.expectEqualStrings("dir/leaf.txt", relative);
    try testing.expectEqual(@as(u64, 10), try interfaces.Blob.get_size(copy));
    try testing.expectEqual(@as(u32, 0), fake.reads);
    try testing.expectEqual(@as(u32, 3), refs(data));

    // deinit drops the sidecar's reference, and only that one.
    serialized.deinit(testing.allocator);
    serialized_live = false;
    try testing.expectEqual(@as(u32, 2), refs(data));
}

test "the binding's value forms: inline primitives, a bare platform object and handles that contain one" {
    var fake: FakeFile = .{ .bytes = "abc" };
    const page = try Page.open();
    defer page.close();
    const made = try fileBackedFile(page.realm, &fake, "a.txt", "");
    const file, _ = made;

    // Inline primitives (HTML StructuredSerializeInternal step 4): bytes,
    // and no sidecar made.
    for ([_]runtime.JSValue{ .{ .number = 42 }, .jsNull, .jsUndefined, runtime.JSValue.fromBoolean(true) }) |value| {
        var serialized = try engine.structuredSerializeForStorageWithAttachments(page.realm, value, testing.allocator);
        defer serialized.deinit(testing.allocator);
        try testing.expect(serialized.bytes.len > 0);
        try testing.expectEqual(@as(usize, 0), attachmentCount(&serialized));
    }

    // An object holding the File and an in-memory Blob: one attachment (the
    // File's); the memory Blob is written inline.
    const holder = try evaluate(page.realm, "({ blob: new Blob(['inline']), n: 1 })");
    defer holder.release();
    try engine.setProperty(page.realm, holder.value, "file", .{ .instance = file });
    var serialized = try engine.structuredSerializeForStorageWithAttachments(page.realm, holder.value, testing.allocator);
    defer serialized.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 1), attachmentCount(&serialized));
    try testing.expectEqual(@as(u32, 0), fake.reads);

    // A memory Blob alone: inline, no sidecar.
    const memory = try evaluate(page.realm, "new Blob(['m'], { type: 'a/b' })");
    defer memory.release();
    var inline_only = try engine.structuredSerializeForStorageWithAttachments(page.realm, memory.value, testing.allocator);
    defer inline_only.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 0), attachmentCount(&inline_only));
}

test "forStorage still refuses shared memory and WebAssembly modules, at any depth" {
    const page = try Page.open();
    defer page.close();
    for ([_][]const u8{
        "new SharedArrayBuffer(4)",
        "({ nested: [{ view: new Uint8Array(new SharedArrayBuffer(4)) }] })",
        "new WebAssembly.Module(new Uint8Array([0, 97, 115, 109, 1, 0, 0, 0]))",
    }) |source| {
        const input = try evaluate(page.realm, source);
        defer input.release();
        const name = try Thrown.name(page.realm, input.value, true);
        defer testing.allocator.free(name);
        try testing.expectEqualStrings("DataCloneError", name);
    }
}

test "a record that refers to its sidecar is a DataCloneError without it" {
    var fake: FakeFile = .{ .bytes = "abc" };
    const page = try Page.open();
    defer page.close();
    const made = try fileBackedFile(page.realm, &fake, "a.txt", "");
    const file, _ = made;
    var serialized = try engine.structuredSerializeForStorageWithAttachments(page.realm, .{ .instance = file }, testing.allocator);
    defer serialized.deinit(testing.allocator);
    try testing.expectError(error.DataCloneError, engine.structuredDeserializeWithOptions(page.realm, serialized.bytes, .{}));
}

test "the inline operation reads a file-backed Blob, and a failed read is the steps' DataCloneError, not OperationFailed" {
    var fake: FakeFile = .{ .bytes = "inline-bytes" };
    const page = try Page.open();
    defer page.close();
    const made = try fileBackedFile(page.realm, &fake, "a.txt", "");
    const file, _ = made;

    // Readable: its bytes are copied into the record, which needs no sidecar.
    const bytes = try engine.structuredSerializeForStorage(page.realm, .{ .instance = file }, testing.allocator);
    defer testing.allocator.free(bytes);
    try testing.expect(fake.reads > 0);
    const clone = try engine.structuredDeserialize(page.realm, bytes);
    defer clone.release();
    const copy = engine.convertToPlatformObject(page.realm, clone.borrow()) orelse return error.NotAPlatformObject;
    try testing.expectEqual(@as(u64, 12), try interfaces.Blob.get_size(copy));

    // Gone: the Blob's serialization steps fail, which is a DataCloneError
    // thrown (serializable_objects.zig throwStepFailure) - the engine did
    // not fail.
    fake.gone = true;
    const name = try Thrown.name(page.realm, .{ .instance = file }, false);
    defer testing.allocator.free(name);
    try testing.expectEqualStrings("DataCloneError", name);
}
