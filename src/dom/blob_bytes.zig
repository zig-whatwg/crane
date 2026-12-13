//! A Blob's bytes and data, for the specifications that read them without a
//! stream.
//!
//! Fetch's "extract a body" takes a Blob's data for a Request or Response
//! body, HTML's multipart/form-data encoding reads a File entry's bytes, and
//! `fetch()` uploads them. No IDL member hands them over synchronously
//! (`bytes()` and `arrayBuffer()` are promises), and those callers may not
//! reach into Blob's impl - so Blob installs the step here, the shape of
//! `fetch_objects.zig`.
//!
//! A Blob may be backed either by in-memory bytes or lazily by file parts
//! (`file.BlobData`, Blink's BlobData / FileStreamReader model). Consumers
//! read through `materialize` (fallible: `NotFoundError` / `NotReadableError`
//! / `OutOfMemory`) or keep a reference via `dataOf` (`BlobData.retain`).
//!
//! Spec: https://w3c.github.io/FileAPI/#blob-section
//!
//! A File's `createFileFromData` and `webkitRelativePath` have their own slots
//! here, File's steps: HTML file selection creates lazy file-backed Files
//! without eager disk reads (html/file_selection.zig; Blink's
//! File::CreateForUserProvidedFile / File::CreateWithRelativePath).
//!
//! lint-impls: hook for Blob, File
const std = @import("std");
const invariant = @import("invariant");
const process_start = @import("process_start.zig");
const Hook = @import("hook.zig").Hook;

const runtime = @import("runtime");
const interfaces = @import("interfaces");
const engine = @import("engine");
const file = @import("file");

pub const BlobData = file.BlobData;
pub const FileBacking = file.FileBacking;
pub const FileSourceOps = file.FileSourceOps;
pub const FileReadError = file.FileReadError;
pub const MaterializedBytes = file.MaterializedBytes;
pub const ReadMode = file.ReadMode;

/// The readers of a file-backed Blob, by how the user's rulings have them
/// read a file changed since its selection (`readModeFor`).
pub const Reader = enum {
    /// FileReader and FileReaderSync.
    file_reader,
    /// text(), bytes(), arrayBuffer(), stream(), and a Request's or
    /// Response's body read by script.
    blob_read,
    /// Structured serialization outside IndexedDB (history state, a
    /// Notification's data, ...), a blob: URL's fetch, WebSocket send(),
    /// createImageBitmap.
    other,
    /// A form submission's, fetch()'s, XMLHttpRequest's and sendBeacon's or
    /// a keepalive fetch's request body.
    upload,
    /// IndexedDB's record storage (IDB 6.1 "store a record" step 4).
    indexeddb_store,
};

/// THE ONE SWITCH for a file changed since its selection: how `reader`
/// reads it. The user's ruling blobsrc2-9 (2026-11-29): uploads and
/// IndexedDB's store read the file as it now is - its new bytes, no error -
/// and every other reader keeps the snapshot check (File API 7.1,
/// SnapshotState: NotReadableError). It deviates from the File API's
/// snapshot text, which every read follows; the browsers' majority does not
/// for those two:
/// - uploads, Chrome + Firefox: lane blobsrc2's probe (chat.local, 2026-11-29
///   2:33 PM UTC, Chrome 157.0.8103.78, Firefox 159.0.1) - a form submission
///   of a rewritten file sent its new bytes in both, XHR its new bytes in
///   Chrome (Firefox's fetch/XHR the snapshot's length of them); Chrome's
///   upload checks a modification time only once a snapshot was captured
///   (File::LastModifiedTime -> CaptureSnapshotIfNeeded,
///   third_party/blink/renderer/core/fileapi/file.cc; chromium 1fa7bf144c),
///   and Gecko's FSMultipartFormData::AddNameBlobPair checks none
///   (dom/html/HTMLFormSubmission.cpp, firefox 46b47ff24a). WebKit checks
///   the time and cuts the body short (FormDataStreamCFNet.mm
///   advanceCurrentStream, 7b383b2a63).
/// - IndexedDB, Firefox + Safari: Firefox 159 stored a rewritten file's new
///   bytes (the probe); Gecko's ObjectStoreAddOrPutRequestOp copies the
///   file as it is (dom/indexedDB/ActorsParent.cpp), WebKit's
///   populateBlobsForFileWriting passes only its path
///   (Source/WebCore/Modules/indexeddb, BlobRegistryImpl.cpp); Chrome checks
///   the size and aborts the transaction with DataError (content/browser/
///   indexed_db/instance/leveldb/backing_store.cc WriteNewBlobs).
pub fn readModeFor(reader: Reader) ReadMode {
    return switch (reader) {
        .upload, .indexeddb_store => .as_is,
        .file_reader, .blob_read, .other => .snapshot,
    };
}

pub const Steps = struct {
    /// Give `blob` - new, from `interfaces.Blob.init`, with no data yet - a
    /// copy of `bytes`, and `mime_type` as its type (as the File API's
    /// constructors take one: lowercased, or empty when it cannot be one).
    set_bytes: *const fn (blob: *runtime.Instance, bytes: []const u8, mime_type: []const u8) anyerror!void,
    /// A specification-created Blob's type is already serialized: preserve
    /// it verbatim as a DOMString in UTF-8, without constructor normalization.
    set_bytes_exact_type: *const fn (blob: *runtime.Instance, bytes: []const u8, mime_type: []const u8) anyerror!void,
    /// Give `blob` - new, with no data yet - ownership of `blob_data` on
    /// success (caller retains ownership on error).
    set_data: *const fn (blob: *runtime.Instance, blob_data: *file.BlobData) anyerror!void,
    /// Restore a specification-computed type before exposing a fresh File.
    /// Refuses shared data and preserves the old type on allocation failure.
    set_exact_type: *const fn (blob: *runtime.Instance, serialized_type: []const u8) anyerror!void,
    /// `blob`'s data itself, SHARED - its parts and type, as a blob URL entry
    /// or composite Blob keeps them (File API 8.3.1: the entry's object is the
    /// Blob) - or null when `blob` has no Blob state.
    data_of: *const fn (blob: *runtime.Instance) ?*file.BlobData,
};

var steps: Hook(?Steps) = .init(null);

/// Called by Blob's installHooks, once, at process start (process_start.zig).
pub fn install(s: Steps) void {
    steps.install(s);
}

/// File's steps (see the file comment).
pub const FileSteps = struct {
    /// Set `file`'s webkitRelativePath to a copy of `path`. `file` is a new
    /// File, made by its constructor and not yet given to script.
    set_relative_path: *const fn (file: *runtime.Instance, path: []const u8) anyerror!void,
    /// Create an unwrapped File of `ctx` taking ownership of `blob_data` on
    /// success (on error the caller still owns `blob_data`), with `name`,
    /// optional `last_modified_ms` (null = now), and `relative_path`.
    create_file_from_data: *const fn (
        ctx: runtime.Context,
        blob_data: *file.BlobData,
        name: []const u8,
        last_modified_ms: ?i64,
        relative_path: []const u8,
    ) anyerror!*runtime.Instance,
};

var file_steps: Hook(?FileSteps) = .init(null);

/// Called by File's installHooks, once, at process start.
pub fn installFile(s: FileSteps) void {
    file_steps.install(s);
}

/// Give `file` - new, from File's constructor - the relative path `path`
/// (File and Directory Entries API, webkitRelativePath).
pub fn setRelativePath(file_instance: *runtime.Instance, path: []const u8) !void {
    const s = file_steps.get() orelse return error.NotSupported;
    try s.set_relative_path(file_instance, path);
}

/// Create a new unwrapped File backed by `blob_data` (taken on success).
pub fn createFileFromData(
    ctx: runtime.Context,
    blob_data: *file.BlobData,
    name: []const u8,
    last_modified_ms: ?i64,
    relative_path: []const u8,
) !*runtime.Instance {
    const s = file_steps.get() orelse return error.NotSupported;
    return s.create_file_from_data(ctx, blob_data, name, last_modified_ms, relative_path);
}

/// `blob`'s data, shared with it (see `Steps.data_of`): a blob URL entry or
/// composite Blob keeps it via `retain()`. Null when Blob has installed
/// nothing, or `blob` is no Blob.
pub fn dataOf(blob: *runtime.Instance) ?*file.BlobData {
    const s = steps.get() orelse return null;
    return s.data_of(blob);
}

/// Materialize `blob`'s bytes (borrowing with zero copy for in-memory Blobs;
/// synchronously reading & snapshot-checking file-backed parts). Caller MUST
/// call `deinit()` on the returned `MaterializedBytes`.
///
/// Returns `null` when `blob` is not a Blob (or Blob hooks are not installed).
pub fn materialize(blob: *runtime.Instance, allocator: std.mem.Allocator) file.FileReadError!?file.MaterializedBytes {
    const data = dataOf(blob) orelse return null;
    return try data.readBytes(allocator);
}

/// Give `blob` - new, made through its interface (a File's constructor makes
/// its Blob part this way), with no data yet - a copy of `bytes` and
/// `mime_type` as its type, as the File API's constructors take one.
pub fn setBytes(blob: *runtime.Instance, bytes: []const u8, mime_type: []const u8) !void {
    const s = steps.get() orelse return error.NotSupported;
    try s.set_bytes(blob, bytes, mime_type);
}

/// Give `blob` - new, with no data yet - ownership of `blob_data` on success.
pub fn setData(blob: *runtime.Instance, blob_data: *file.BlobData) !void {
    const s = steps.get() orelse return error.NotSupported;
    try s.set_data(blob, blob_data);
}

/// A new Blob of `ctx` "representing" `bytes` (copied), with type
/// `mime_type` - XHR's blob response, which no IDL member makes. Unwrapped:
/// the caller wraps or holds it. Making one through Blob's interface installs
/// Blob's steps, so this works before any other Blob exists.
pub fn create(ctx: runtime.Context, bytes: []const u8, mime_type: []const u8) !*runtime.Instance {
    const blob = try interfaces.Blob.init(ctx.allocator, ctx);
    const generation = runtime.SlabAllocator.generationOf(blob);
    errdefer blob.releaseIfUnwrapped(generation);
    const s = steps.get() orelse return error.NotSupported;
    try s.set_bytes(blob, bytes, mime_type);
    return blob;
}

/// XHR response step 6: a new Blob with its type set to the serialized final
/// MIME type, already decoded to UTF-8. The caller wraps or holds the result.
pub fn createWithType(ctx: runtime.Context, bytes: []const u8, mime_type: []const u8) !*runtime.Instance {
    const blob = try interfaces.Blob.init(ctx.allocator, ctx);
    const generation = runtime.SlabAllocator.generationOf(blob);
    errdefer blob.releaseIfUnwrapped(generation);
    const s = steps.get() orelse return error.NotSupported;
    try s.set_bytes_exact_type(blob, bytes, mime_type);
    return blob;
}

/// HTML create-an-entry: preserve the source type on a fresh, unwrapped File
/// whose constructor made its BlobData. Never use this on exposed/shared data.
pub fn setExactType(blob: *runtime.Instance, serialized_type: []const u8) !void {
    const s = steps.get() orelse return error.NotSupported;
    try s.set_exact_type(blob, serialized_type);
}

/// A serialization's sidecar `attachments`, as a registry the Browsers of a
/// Profile share carries it (lane conc1 B5a): a new sidecar in `allocator` -
/// the Profile's (browser_state.profileAllocatorOf) - whose every Blob
/// attachment is a copy of its data there (`file.BlobData.copyForRegistry`:
/// bytes copied, file parts the Profile's already). The sender's sidecar and
/// data are its Browser's memory, which ends with that Browser while a
/// delivery queued to another Browser, or the Blob deserialized there, still
/// holds them [ruling conc1-31]. Reads nothing. One reference, the caller's.
/// An attachment of any other kind is one no Profile can hold:
/// DataCloneError (Blob's serialization steps attach nothing else).
///
/// `allocator` may be a Browser's cache of the Profile's heap (a channel's,
/// port_channels.allocatorFor; GH #413): the sidecar and the copies take its
/// engine's own allocator, the one the Profile's registries and file
/// backings are made with, which `copyForRegistry` and the shared blob URL
/// store compare by identity ([ruling conc1-61]).
pub fn attachmentsForProfile(attachments: *const runtime.SerializedAttachments, given: std.mem.Allocator) (error{ OutOfMemory, DataCloneError })!*runtime.SerializedAttachments {
    const allocator = if (runtime.heap.general.engineOf(given)) |heap_engine| runtime.heap.general.allocatorOf(heap_engine) else given;
    const copied = try runtime.SerializedAttachments.create(allocator);
    errdefer copied.release();
    for (attachments.items.items) |entry| {
        if (entry.tag != runtime.SerializedAttachments.blob_tag) return error.DataCloneError;
        const data: *const file.BlobData = @ptrCast(@alignCast(entry.ptr));
        const copy = try data.copyForRegistry(allocator);
        _ = copied.append(entry.tag, copy, &releaseBlobData) catch |err| {
            copy.deinit();
            return err;
        };
    }
    return copied;
}

fn releaseBlobData(ptr: *anyopaque) void {
    const data: *file.BlobData = @ptrCast(@alignCast(ptr));
    data.deinit();
}

// ============================================================================
// Reading a Blob a chunk at a time, each chunk in a task of its own
// ============================================================================

/// The most a chunked read reads at once for a reader of every byte - a
/// FileReader, text()/bytes()/arrayBuffer(), an upload: the 1 MiB
/// file.BlobData reads a file part in.
pub const read_all_chunk: u32 = 1 << 20;
/// A stream's: the 64 KiB Blob.stream() enqueues of an in-memory Blob.
pub const stream_chunk: u32 = 64 * 1024;

/// FileAPI "get stream" step 3 for data with file parts: read `data` one
/// chunk at a time, each read and its step - the client's chunk, end or
/// failure step - in a task on the file reading task source of `realm`'s
/// event loop, the task of its global's associated Document for a window
/// ("queue a global task on the file reading task source given blob's
/// relevant global object", step 3.1.2; HTML 8.1.7.1). The loop runs its
/// other tasks between two chunks, where a read of the whole file in one
/// task held it for the length of the file (lane blobsrc2, finding 3b). A
/// 0-byte file part is read too, for its snapshot check (File API 7.1), and
/// is no chunk.
///
/// The read itself - the platform's pread of up to one chunk - still runs
/// on the loop's thread: answered from another thread, it could reach a
/// loop that has ended while its realm's objects still wait on it, and
/// Crane has no teardown for in-flight reads yet. Reading off the loop's
/// thread, with that teardown, is queue row 72 (ruling blobsrc2-8). A chunk
/// bounds what the loop waits for.
///
/// One chunk at a time: the client asks for the next (`next`) - a stream's
/// pull does, and a reader of every chunk asks from its chunk step, which is
/// the spec's "while not all bytes of blob have been read" loop. Blink's
/// FileReaderLoader reads the blob registry's data pipe as it becomes
/// readable and hands each piece to its client before it reads on
/// (third_party/blink/renderer/core/fileapi/file_reader_loader.cc,
/// OnDataPipeReadable: BeginReadData, client_->DidReceiveData, EndReadData;
/// Chromium main 2026-11-29, BSD-3; reproduced, not copied).
///
/// Lifetime: the owner's reference and the queued task's, on the loop's
/// thread. `cancel` ends the owner's: no client step runs after it.
pub const ChunkedRead = struct {
    allocator: std.mem.Allocator,
    realm: runtime.Context,
    /// A reference of our own.
    data: *file.BlobData,
    cursor: file.BlobData.Cursor = .{},
    chunk_size: u32,
    /// How its file parts are read (`readModeFor`).
    mode: ReadMode,
    client: Client,
    refs: u32 = 1,
    cancelled: bool = false,
    queued: bool = false,
    done: bool = false,
    /// `startInto`'s buffer, the client's, sized to the data: each chunk is
    /// read straight into its place, and the client is given that place.
    into: ?[]u8 = null,
    filled: usize = 0,

    pub const Client = struct {
        context: *anyopaque,
        /// A chunk, BORROWED for the call, in a task in the realm. The
        /// client asks for the next one (`next`) when it wants it.
        chunk: *const fn (context: *anyopaque, bytes: []const u8) void,
        /// Every byte was read, in a task in the realm.
        end: *const fn (context: *anyopaque) void,
        /// A chunk could not be read (File API 7.1: NotFoundError,
        /// NotReadableError), in a task in the realm. The read is done.
        failed: *const fn (context: *anyopaque, err: file.FileReadError) void,
        /// The realm's tasks will not run: its document was destroyed (HTML
        /// "destroy a document"), or its loop is ending. The read ends
        /// unheard; the client lets go of what it holds - on the loop's
        /// thread, as a dropped task does.
        dropped: *const fn (context: *anyopaque) void,
    };

    /// A chunked read of `data` (retained) for `realm`'s event loop. Null
    /// when the realm has no loop to queue its tasks on (an engine-less
    /// test's): the caller reads as before. Nothing is read until `next`.
    pub fn start(realm: runtime.Context, data: *file.BlobData, chunk_size: u32, mode: ReadMode, client: Client) error{OutOfMemory}!?*ChunkedRead {
        if (realm.getOptionalEventLoop() == null) return null;
        const self = try realm.allocator.create(ChunkedRead);
        self.* = .{
            .allocator = realm.allocator,
            .realm = realm,
            .data = data.retain(),
            .chunk_size = chunk_size,
            .mode = mode,
            .client = client,
        };
        return self;
    }

    /// A chunked read of `data` read with its snapshot (`ReadMode.snapshot`,
    /// so `data.size()` bytes) straight into `into`, the caller's buffer of
    /// exactly that size: no chunk is copied, and no buffer grows - the bytes
    /// are read once, into their place (lane blobsrc2, finding 3b; Blink's
    /// FileReaderLoader reads into an ArrayBufferBuilder it sizes from the
    /// blob's length up front, FileReaderLoader::OnStartLoading). Each
    /// `Client.chunk` is the slice of `into` the chunk filled.
    pub fn startInto(realm: runtime.Context, data: *file.BlobData, chunk_size: u32, client: Client, into: []u8) error{OutOfMemory}!?*ChunkedRead {
        invariant.assert(into.len == data.size(), @src());
        const self = (try start(realm, data, chunk_size, .snapshot, client)) orelse return null;
        self.into = into;
        return self;
    }

    /// The owner lets go: no client step runs again.
    pub fn cancel(self: *ChunkedRead) void {
        self.cancelled = true;
        self.release();
    }

    fn release(self: *ChunkedRead) void {
        self.refs -= 1;
        if (self.refs != 0) return;
        self.data.deinit();
        self.allocator.destroy(self);
    }

    /// Queue the task that reads the next chunk (step 3.1), unless one is
    /// queued or the read is over. The chunk's step runs in that task, never
    /// inside this call.
    pub fn next(self: *ChunkedRead) void {
        if (self.cancelled or self.done or self.queued) return;
        if (self.realm.getOptionalEventLoop() == null) return;
        self.queued = true;
        self.refs += 1;
        // A global task given the realm's global (runtime.global_tasks): a
        // Window's names the Window, whose associated Document when the task
        // runs is its document (HTML 8.1.7.1) - dropped with it, and timed
        // as its task.
        runtime.global_tasks.queueRealmGlobalTask(self.realm, .file_reading, run, self, drop) catch drop(self);
    }

    fn run(data: ?*anyopaque) void {
        const self: *ChunkedRead = @ptrCast(@alignCast(data.?));
        defer self.release();
        self.queued = false;
        if (self.cancelled) return;
        if (!self.realm.hasEngine()) return self.client.dropped(self.client.context);
        engine.runTaskInRealm(self.realm, readStep, self) catch {};
    }

    fn drop(data: ?*anyopaque) void {
        const self: *ChunkedRead = @ptrCast(@alignCast(data.?));
        defer self.release();
        self.queued = false;
        if (!self.cancelled) self.client.dropped(self.client.context);
    }

    /// Step 3.1.1 - "the byte sequence that results from reading a chunk
    /// from blob, or failure" - and 3.1.2's steps, for the client.
    fn readStep(data: ?*anyopaque) void {
        const self: *ChunkedRead = @ptrCast(@alignCast(data.?));
        const client = self.client;
        while (true) {
            const piece = self.data.pieceAt(self.cursor, self.chunk_size, self.mode);
            self.cursor = piece.at;
            switch (piece.what) {
                .end => {
                    self.done = true;
                    return client.end(client.context);
                },
                .bytes => |bytes| {
                    self.cursor.offset += bytes.len;
                    const into = self.into orelse return client.chunk(client.context, bytes);
                    // startInto: the bytes in their place.
                    if (bytes.len > into.len - self.filled) return self.fail(error.NotReadableError);
                    const dest = into[self.filled..][0..bytes.len];
                    @memcpy(dest, bytes);
                    self.filled += bytes.len;
                    return client.chunk(client.context, dest);
                },
                .file => |range| {
                    if (self.into) |into| {
                        // startInto: the range read straight into its place,
                        // with the snapshot. A data that gives more than its
                        // size is not the data it was (File API 7.1).
                        if (range.length > into.len - self.filled) return self.fail(error.NotReadableError);
                        const dest = into[self.filled..][0..range.length];
                        const got = range.backing.readInto(range.offset, dest, .snapshot, self.allocator) catch |err| return self.fail(err);
                        if (range.length == 0) {
                            // A 0-byte part that is still there: on to the next.
                            self.cursor = .{ .part = self.cursor.part + 1 };
                            continue;
                        }
                        // A file that gave nothing where its snapshot said
                        // it had bytes is not the file it was.
                        if (got == 0) return self.fail(error.NotReadableError);
                        self.filled += got;
                        self.cursor.offset += got;
                        return client.chunk(client.context, dest[0..got]);
                    }
                    const bytes = range.backing.read(range.offset, range.length, self.mode, self.allocator) catch |err| return self.fail(err);
                    defer self.allocator.free(bytes);
                    if (range.length == 0) {
                        // A 0-byte part that is still there: on to the next.
                        self.cursor = .{ .part = self.cursor.part + 1 };
                        continue;
                    }
                    if (bytes.len == 0) {
                        // Read as it now is, the part's file ends here.
                        if (self.mode == .as_is) {
                            self.cursor = .{ .part = self.cursor.part + 1 };
                            continue;
                        }
                        // A file that gave nothing where its snapshot said
                        // it had bytes is not the file it was.
                        return self.fail(error.NotReadableError);
                    }
                    if (self.mode == .as_is and bytes.len < range.length) {
                        self.cursor = .{ .part = self.cursor.part + 1 };
                    } else self.cursor.offset += bytes.len;
                    return client.chunk(client.context, bytes);
                },
            }
        }
    }

    /// The read is over with `err`: the client's failure step.
    fn fail(self: *ChunkedRead, err: file.FileReadError) void {
        self.done = true;
        self.client.failed(self.client.context, err);
    }
};
