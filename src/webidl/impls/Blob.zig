//! Implementation for Blob interface
//!
//! W3C File API: https://www.w3.org/TR/FileAPI/#blob-section
//!
//! A Blob represents immutable raw binary data. This implementation
//! wires the WebIDL interface to the internal BlobData storage and
//! the W3C File API algorithms.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const file = @import("file");
const Blob = interfaces.Blob;

const engine = @import("engine");
const encoding = @import("encoding");
const webidl = @import("webidl");

// The byte stream "get stream" returns.
const dom = @import("dom");
const js = @import("dom").streams_js;
const srd = @import("dom").streams_readable;

pub const State = Blob.State;

pub const ImplError = error{
    NotImplemented,
    InvalidState,
    OutOfMemory,
};

/// Internal state for Blob implementation
///
/// Holds the BlobData pointer which stores the actual bytes and MIME type.
/// This follows the InternalState pattern used by ReadableStream and other impls.
pub const InternalState = struct {
    /// The internal blob data (bytes + type)
    blob_data: *file.BlobData,
    /// Allocator for memory management
    allocator: std.mem.Allocator,

    pub fn deinit(self: *InternalState) void {
        self.blob_data.deinit();
        // Don't destroy self here - let the caller handle it
    }
};

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    // Fetch, FormData's encoding and fetch()'s upload read a Blob's data
    // through this hook.
    @import("dom").blob_bytes.install(.{
        .set_bytes = &setBytes,
        .set_bytes_exact_type = &setBytesExactType,
        .set_data = &setData,
        .set_exact_type = &setExactType,
        .data_of = &dataOf,
    });
}

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    const instance = try runtime.Instance.init(allocator, StateType, vtable, ctx);
    return instance;
}

/// dom.blob_bytes: this Blob's data, shared (a blob URL entry or composite
/// Blob keeps it via retain).
fn dataOf(instance: *runtime.Instance) ?*file.BlobData {
    const internal = getInternal(instance) orelse return null;
    return internal.blob_data;
}

/// dom.blob_bytes: give a new Blob ownership of `blob_data` on success.
fn setData(instance: *runtime.Instance, blob_data: *file.BlobData) anyerror!void {
    try setBlobData(instance, instance.ctx.allocator, blob_data);
}

/// dom.blob_bytes: give a new Blob a copy of `bytes`, and `mime_type` as its
/// type (BlobData lowercases it, or drops one with a character outside
/// U+0020-U+007E).
fn setBytes(instance: *runtime.Instance, bytes: []const u8, mime_type: []const u8) anyerror!void {
    const allocator = instance.ctx.allocator;
    const blob_data = try file.BlobData.init(allocator, bytes, mime_type);
    errdefer blob_data.deinit();
    try setBlobData(instance, allocator, blob_data);
}

/// XHR's already-serialized MIME type does not use Blob constructor steps.
fn setBytesExactType(instance: *runtime.Instance, bytes: []const u8, mime_type: []const u8) anyerror!void {
    const allocator = instance.ctx.allocator;
    const blob_data = try file.BlobData.initWithType(allocator, bytes, mime_type);
    errdefer blob_data.deinit();
    try setBlobData(instance, allocator, blob_data);
}

/// HTML create-an-entry preserves the type before exposing the fresh File.
/// Blob URL entries may share data across agents: refuse shared data.
fn setExactType(instance: *runtime.Instance, serialized_type: []const u8) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidState;
    const data = internal.blob_data;
    if (data.ref_count.load(.acquire) != 1) return error.InvalidState;
    if (std.mem.eql(u8, data.mime_type, serialized_type)) return;
    const owned_type = try data.allocator.dupe(u8, serialized_type);
    data.allocator.free(data.mime_type);
    data.mime_type = owned_type;
}

// ============================================================================
// Serializable objects (HTML 2.7.1; File API: Blob is [Serializable])
// ============================================================================

const serialized_format_inline: u32 = 0;
const serialized_format_attachment: u32 = 1;

fn releaseBlobDataAttachment(ptr: *anyopaque) void {
    const data: *file.BlobData = @ptrCast(@alignCast(ptr));
    data.deinit();
}

/// File API, Blob's serialization steps, given `value` and `serialized`:
///
/// 1. Set serialized.[[SnapshotState]] to value's snapshot state.
/// 2. Set serialized.[[ByteSequence]] to value's underlying byte sequence.
///
/// When `value` is backed by a file source and `serialized` carries an
/// attachment sidecar (`structuredClone`, `postMessage`, `BroadcastChannel`,
/// Workers, IDB synchronous clone, session history and navigation API
/// state, Notification data, User Timing's detail, a clone across worlds),
/// we retain the thread-safe `*file.BlobData` handle directly into
/// `SerializedAttachments` (Blink's `BlobDataHandle` sidecar) with zero disk
/// I/O at clone time. For in-memory Blobs or a record that holds its own
/// bytes (`structuredSerializeForStorage`, IndexedDB's record storage, where
/// no sidecar is attached), bytes are materialized inline — returning
/// `NotFoundError` / `NotReadableError` if a file-backed Blob's disk
/// snapshot cannot be read.
///
/// Deviation: the record also carries the Blob's type, which File API's
/// steps leave out. Without it a clone's `type` would be "", where every
/// engine keeps it (Blink's WriteDOMObject writes it) and WPT's
/// structured-clone battery asserts it (compare_Blob). Filed upstream as
/// w3c/FileAPI#226.
pub fn serializationSteps(value: *runtime.Instance, serialized: *runtime.SerializationRecord) !void {
    const internal = getInternal(value);
    if (internal) |i| {
        if (!i.blob_data.isMemoryOnly() and serialized.supportsAttachments()) {
            const retained = i.blob_data.retain();
            errdefer retained.deinit();
            const index = try serialized.addAttachment(runtime.SerializedAttachments.blob_tag, retained, &releaseBlobDataAttachment);
            try serialized.writeUint32(serialized_format_attachment);
            try serialized.writeUint32(index);
            return;
        }
        var bytes = try i.blob_data.readBytes(value.ctx.allocator);
        defer bytes.deinit();
        try serialized.writeUint32(serialized_format_inline);
        try serialized.writeString(i.blob_data.getType());
        try serialized.writeBytes(bytes.slice);
    } else {
        try serialized.writeUint32(serialized_format_inline);
        try serialized.writeString("");
        try serialized.writeBytes("");
    }
}

/// File API, Blob's deserialization steps, given `serialized` and `value`:
///
/// 1. Set value's snapshot state to serialized.[[SnapshotState]].
/// 2. Set value's underlying byte sequence to serialized.[[ByteSequence]].
///
/// (and its type, which the serialization steps above add). File-backed
/// attachments retain the shared thread-safe `BlobData`; inline records copy
/// the bytes into a fresh in-memory `BlobData` of `value`'s realm.
pub fn deserializationSteps(serialized: *runtime.DeserializationRecord, value: *runtime.Instance, target_realm: runtime.Context) !void {
    _ = target_realm;
    if (serialized.version == .legacy) return deserializeLegacy(serialized, value);
    const format = try serialized.readUint32();
    switch (format) {
        serialized_format_inline => {
            const mime_type = try serialized.readString();
            const bytes = try serialized.readBytes();
            try setBytesExactType(value, bytes, mime_type);
        },
        serialized_format_attachment => {
            const index = try serialized.readUint32();
            const raw = try serialized.readAttachment(index, runtime.SerializedAttachments.blob_tag);
            const blob_data: *file.BlobData = @ptrCast(@alignCast(raw));
            const retained = blob_data.retain();
            errdefer retained.deinit();
            try setData(value, retained);
        },
        else => return error.DataCloneError,
    }
}

/// The layouts a record of `RecordVersion.legacy` (record format 1, every
/// build before 2026-11-29) may hold for a Blob, or for the Blob part of a
/// File (lane blobsrc2, ruling blobsrc2-4):
/// - `before_blobsrc1`: type, bytes - and a File's name, lastModified;
/// - `blobsrc1` (2026-11-26 on, lane blobsrc1, which changed them under the
///   same record format): a format word (always inline in a stored record),
///   type, bytes - and a File's name, lastModified, webkitRelativePath.
/// Strings and byte sequences are a u64 length and their bytes, so the two
/// differ in their first eight bytes unless the type is empty; the layout is
/// the one that reads the record's fields EXACTLY to their end, the older
/// first.
const LegacyLayout = enum { before_blobsrc1, blobsrc1 };

fn legacyLayout(fields: []const u8, is_file: bool) ?LegacyLayout {
    inline for (.{ LegacyLayout.before_blobsrc1, LegacyLayout.blobsrc1 }) |layout| {
        if (readsExactly(fields, layout, is_file)) return layout;
    }
    return null;
}

fn readsExactly(fields: []const u8, layout: LegacyLayout, is_file: bool) bool {
    var record: runtime.DeserializationRecord = .{ .bytes = fields };
    if (layout == .blobsrc1) {
        const format = record.readUint32() catch return false;
        if (format != serialized_format_inline) return false;
    }
    _ = record.readString() catch return false;
    _ = record.readBytes() catch return false;
    if (is_file) {
        _ = record.readString() catch return false;
        _ = record.readInt64() catch return false;
        if (layout == .blobsrc1) _ = record.readString() catch return false;
    }
    return record.position == fields.len;
}

/// Blob's deserialization steps for a legacy record: its type and bytes,
/// in whichever of the layouts it holds. File's steps read the rest.
fn deserializeLegacy(serialized: *runtime.DeserializationRecord, value: *runtime.Instance) !void {
    const is_file = std.mem.eql(u8, value.vtable.name, "File");
    const layout = legacyLayout(serialized.remaining(), is_file) orelse return error.DataCloneError;
    if (layout == .blobsrc1) _ = try serialized.readUint32();
    const mime_type = try serialized.readString();
    const bytes = try serialized.readBytes();
    try setBytesExactType(value, bytes, mime_type);
}

/// Deinitialize instance - clean up owned resources only
/// NOTE: Do NOT call runtime.Instance.deinit() here!
/// The GC integration layer (gc_integration.onObjectFreed) handles:
/// 1. Calling this deinit function (via vtable.deinit)
/// 2. Freeing the Instance handle back to the SlabAllocator
/// Calling Instance.deinit from here would cause infinite recursion.
pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        internal.deinit();
        internal.allocator.destroy(internal);
    }
    // NOTE: Do NOT call runtime.Instance.deinit(instance) here!
    // The GC integration layer handles slab freeing after this returns.
}

/// Constructor implementation
///
/// Spec: https://www.w3.org/TR/FileAPI/#constructorBlob
///
/// Steps:
/// 1. If blobParts is empty or missing, create empty Blob
/// 2. Process blobParts using "process blob parts" algorithm
/// 3. Normalize type from options
/// 4. Return new Blob
pub fn call_constructor(instance: *runtime.Instance, blobParts: webidl.Opt(runtime.JSValue), options: webidl.Opt(dictionaries.BlobPropertyBag)) !void {
    const ctx = instance.ctx;
    // Determine if we have blob parts and what endings mode to use
    const endings_mode: file.algorithms.Endings = blk: {
        if (options.wasPassed()) {
            if (options.value.endings) |endings| {
                // endings is now an enum, check if it's "native"
                if (endings == ._native_) {
                    break :blk .native;
                }
            }
        }
        break :blk .transparent;
    };

    // File API Blob constructor steps 3.1-3.2: printable ASCII, lowercased.
    // Do not MIME-parse it: at wpt.fyi cc74d2669f, parsing.any.html's
    // Blob/File subset is 353/955 in Chrome, Firefox and Safari, with the
    // same status for every case. All three preserve non-MIME ASCII syntax.
    // https://wpt.fyi/results/mimesniff/mime-types/parsing.any.html?sha=cc74d2669f
    const mime_type: []const u8 = if (options.wasPassed() and options.value.type != null) options.value.type.?.asSlice() else "";

    // Process blob parts if provided. An optional argument that is
    // undefined is missing (WebIDL 3.7.x "overload resolution", step 12.1).
    const parts: ?runtime.JSValue = if (blobParts.wasPassed() and engine.typeOf(ctx, blobParts.value) != .undefined) blobParts.value else null;
    const blob_data = try @import("dom").blob_parts.processToData(ctx, parts, endings_mode, mime_type);
    errdefer blob_data.deinit();
    try setBlobData(instance, ctx.allocator, blob_data);
}

/// The `endings` member of BlobPropertyBag, as "process blob parts" takes it.
pub const Endings = file.algorithms.Endings;

/// Give `instance`'s Blob part its byte sequence, taking `blob_data` on
/// success. For a File that is the File's own Blob state: Instance.getState
/// finds an ancestor's state at its real offset.
pub fn setBlobData(instance: *runtime.Instance, allocator: std.mem.Allocator, blob_data: *file.BlobData) !void {
    const internal = try allocator.create(InternalState);
    internal.* = .{
        .blob_data = blob_data,
        .allocator = allocator,
    };
    instance.getState(State).own._internal = internal;
}

/// Create a Blob from raw bytes (internal helper)
///
/// This is used by other APIs (File, slice) that need to create Blobs
/// directly from bytes without going through the WebIDL constructor.
pub fn createFromBytes(allocator: std.mem.Allocator, ctx: runtime.Context, bytes: []const u8, mime_type: []const u8) !*runtime.Instance {
    const instance = try init(allocator, State, &Blob.vtable, ctx);
    // Until it is returned, the construction is the object's only owner: a
    // failed step frees it whole. Its own deinit is its destructor, not a
    // free, and left its slot in the slab (tests/v8/constructor_error_receiver_test.zig;
    // docs/lessons/architecture-an-interfaces-deinit-is-a-destructor-not-a-free.md).
    errdefer runtime.gc.releaseOwned(instance);

    const blob_data = try file.BlobData.init(allocator, bytes, mime_type);
    errdefer blob_data.deinit();
    try setBlobData(instance, allocator, blob_data);

    return instance;
}

/// Create a Blob from existing BlobData (internal helper)
///
/// Takes ownership of the BlobData - caller should NOT deinit it.
pub fn createFromBlobData(allocator: std.mem.Allocator, ctx: runtime.Context, blob_data: *file.BlobData) !*runtime.Instance {
    const instance = try init(allocator, State, &Blob.vtable, ctx);
    // Until it is returned, the construction is the object's only owner: a
    // failed step frees it whole. Its own deinit is its destructor, not a
    // free, and left its slot in the slab (tests/v8/constructor_error_receiver_test.zig;
    // docs/lessons/architecture-an-interfaces-deinit-is-a-destructor-not-a-free.md).
    errdefer runtime.gc.releaseOwned(instance);

    try setBlobData(instance, allocator, blob_data);

    return instance;
}

/// This Blob's state, or null when `instance` is not a Blob (a File is one):
/// the brand check, as ProcessingInstruction's and HTMLLinkElement's (lane
/// crash1 b2, the SAFETY item of perf3 D1). dom.blob_bytes promises null when
/// "`blob` is no Blob": its callers - blob parts, WebSocket.send, fetch bodies,
/// FileReader(Sync), URL.createObjectURL - hand it whatever object a union
/// conversion gave them. The unchecked cast this replaces
/// (InternalStateAccessor: `instance.getState(State)`) read another type's
/// State at this one's `own._internal` offset as a pointer.
pub fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// Getter for size
///
/// Spec: https://www.w3.org/TR/FileAPI/#dfn-size
/// Returns the size of the byte sequence in number of bytes.
pub fn get_size(instance: *runtime.Instance) anyerror!u64 {
    const internal = getInternal(instance) orelse return 0;
    return internal.blob_data.size();
}

/// Getter for type
///
/// Spec: https://www.w3.org/TR/FileAPI/#dfn-type
/// Returns ASCII-encoded string in lower case representing the media type.
pub fn get_type(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return runtime.DOMString.initEmpty();
    const type_str = internal.blob_data.getType();
    if (type_str.len == 0) {
        return runtime.DOMString.initEmpty();
    }
    return runtime.DOMString.initInterned(type_str);
}

/// Operation: slice
///
/// Spec: https://www.w3.org/TR/FileAPI/#slice-method-algo
/// Returns a new Blob object with bytes from start to end and optional contentType.
pub fn call_slice(instance: *runtime.Instance, start: webidl.Opt(i64), end: webidl.Opt(i64), contentType: webidl.Opt(runtime.DOMString)) anyerror!*runtime.Instance {
    const internal = getInternal(instance) orelse return error.InvalidState;
    const allocator = internal.allocator;
    const ctx = instance.ctx;

    // Get contentType as optional slice (unwrap Opt)
    const ct: ?[]const u8 = blk: {
        if (contentType.wasPassed()) {
            const slice = contentType.value.asSlice();
            if (slice.len > 0) {
                break :blk slice;
            }
        }
        break :blk null;
    };

    // Run slice blob algorithm - unwrap Opt for start/end
    const start_val: ?i64 = if (start.wasPassed()) start.value else null;
    const end_val: ?i64 = if (end.wasPassed()) end.value else null;
    const sliced_data = file.algorithms.sliceBlob(
        allocator,
        internal.blob_data,
        start_val,
        end_val,
        ct,
    ) catch {
        return error.OutOfMemory;
    };
    errdefer sliced_data.deinit();

    // Create new Blob instance with the sliced data
    return createFromBlobData(allocator, ctx, sliced_data) catch {
        return error.OutOfMemory;
    };
}

fn readErrorName(err: file.FileReadError) []const u8 {
    return switch (err) {
        error.NotFoundError => "NotFoundError",
        error.NotReadableError => "NotReadableError",
        error.OutOfMemory => "NotReadableError",
    };
}

fn readErrorMessage(err: file.FileReadError) []const u8 {
    return switch (err) {
        error.NotFoundError => "A requested file or directory could not be found at the time an operation was processed.",
        error.NotReadableError => "The requested file could not be read, typically due to permission problems that have occurred after a reference to a file was acquired.",
        error.OutOfMemory => "The blob could not be read.",
    };
}

/// The associated Document of `realm`'s global, when that is a Window: the
/// document of a global task given it (HTML 8.1.7.1). Null for a worker's.
fn blobDocumentOf(realm: runtime.Context) ?*runtime.Instance {
    const record = realm.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    if (global.stateAs(interfaces.Window.State) == null) return null;
    return interfaces.Window.get_document(global) catch null;
}

/// What text(), bytes() and arrayBuffer() make of the bytes "read all
/// bytes" gives (each method's step 4, "transforming promise").
const ReadAs = enum { text, bytes, array_buffer };

/// FileAPI text(), bytes() and arrayBuffer() steps 1-4: get stream, get a
/// reader, read all bytes - a new promise its success steps resolve once
/// the stream's chunks, enqueued by tasks on the file reading task source,
/// are read (Streams "read all bytes", WebIDL "resolve a promise") - and
/// transform it. Crane reads the blob's bytes in one task on the file
/// reading task source and resolves the promise the method returns with the
/// transformed value, as Blink does: Blob::text / arrayBuffer / bytes
/// resolve their ScriptPromiseResolver from the task its FileReaderLoader
/// completes in (third_party/blink/renderer/core/fileapi/blob.cc at
/// Chromium 0fcbac3e6eb0, BlobFileReaderClient::DidFinishLoading and
/// DidFail on the kFileReading task runner; BSD-3, reproduced, not
/// copied). So the promise is
/// pending when the method returns, settles in a later task, and its
/// resolution is a script entry point (Long Animation Frames "record timing
/// info for promise resolver"). A read error rejects it the same way.
fn readAllBytes(instance: *runtime.Instance, as: ReadAs) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidState;
    const realm = engine.currentRealm() orelse instance.ctx;
    var capability = try engine.createPromise(realm);
    errdefer engine.releasePromiseCapability(&capability);
    const promise = try engine.retainValue(realm, capability.promiseValue().?);
    errdefer promise.release();
    // The blob's realm's allocator: the task ends in that realm's task.
    const task = try instance.ctx.allocator.create(ReadTask);
    task.* = .{
        .allocator = instance.ctx.allocator,
        .realm = realm,
        .blob_realm = instance.ctx,
        .capability = capability,
        .blob_data = internal.blob_data.retain(),
        .as = as,
    };
    // A Blob with file parts is read a chunk per task (get stream step 3,
    // dom.blob_bytes.ChunkedRead): the loop runs its other tasks between
    // two chunks, where reading the whole file in one task held it for the
    // length of the file (lane blobsrc2, finding 3b). In-memory bytes are
    // all there: one task, as before.
    if (!task.blob_data.isMemoryOnly()) chunked: {
        const mode = dom.blob_bytes.readModeFor(.blob_read);
        // Read with its snapshot, the blob's bytes are its size: they go
        // straight into a buffer of that size (ChunkedRead.startInto), as
        // FileReader's do - no chunk copied, no buffer grown. A buffer that
        // cannot be had is the whole read's: one task, as before.
        if (mode == .snapshot) {
            const size = std.math.cast(usize, task.blob_data.size()) orelse break :chunked;
            const into = task.allocator.alloc(u8, size) catch break :chunked;
            if (dom.blob_bytes.ChunkedRead.startInto(instance.ctx, task.blob_data, dom.blob_bytes.read_all_chunk, task.chunkedClient(), into) catch null) |read| {
                task.chunked = read;
                task.into = into;
                task.reading_into = true;
                read.next();
                return promise.take();
            }
            task.allocator.free(into);
            break :chunked;
        }
        if (dom.blob_bytes.ChunkedRead.start(instance.ctx, task.blob_data, dom.blob_bytes.read_all_chunk, mode, task.chunkedClient()) catch null) |read| {
            task.chunked = read;
            read.next();
            return promise.take();
        }
    }
    task.enqueue();
    return promise.take();
}

/// One read of `readAllBytes`: the blob's data (a reference of its own) and
/// the promise to settle, from the call to its task's end.
const ReadTask = struct {
    allocator: std.mem.Allocator,
    /// The current realm of the call: the promise's.
    realm: runtime.Context,
    /// The blob's relevant realm: get stream's tasks are global tasks given
    /// its global object, run there; the stream's chunks, and the value
    /// made of them, are its.
    blob_realm: runtime.Context,
    capability: engine.PromiseCapability,
    blob_data: *file.BlobData,
    as: ReadAs,
    /// A Blob with file parts: its chunked read, and the bytes read so far
    /// ("read all bytes" - Streams "read-loop" appends each chunk). Owned.
    chunked: ?*dom.blob_bytes.ChunkedRead = null,
    bytes: std.ArrayListUnmanaged(u8) = .empty,
    /// A read with the snapshot: the buffer of the blob's size its chunks
    /// are read straight into (ChunkedRead.startInto), and how much of it
    /// they filled. Owned.
    into: []u8 = &.{},
    reading_into: bool = false,
    got: usize = 0,

    fn chunkedClient(self: *ReadTask) dom.blob_bytes.ChunkedRead.Client {
        return .{ .context = self, .chunk = onChunk, .end = onEnd, .failed = onFailed, .dropped = onDropped };
    }

    /// Streams "read-loop": a chunk's bytes appended, then the next read.
    fn onChunk(context: *anyopaque, chunk: []const u8) void {
        const self: *ReadTask = @ptrCast(@alignCast(context));
        // Read with the snapshot, the chunk is in its place in `into`.
        if (self.reading_into) {
            self.got += chunk.len;
        } else self.bytes.appendSlice(self.allocator, chunk) catch return onFailed(context, error.OutOfMemory);
        self.chunked.?.next();
    }

    /// The stream closed: read all bytes' success steps, then each
    /// method's transform (step 4), in the blob's relevant realm.
    fn onEnd(context: *anyopaque) void {
        const self: *ReadTask = @ptrCast(@alignCast(context));
        defer self.finishChunked();
        if (self.reading_into) {
            // Every byte of the snapshot, or it is not the file it was.
            if (self.got != self.into.len) return self.rejectWith(error.NotReadableError);
            return self.settle(self.into);
        }
        self.settle(self.bytes.items);
    }

    /// The stream errored: the promise is rejected with the error's
    /// DOMException (File API 7.1).
    fn onFailed(context: *anyopaque, err: file.FileReadError) void {
        const self: *ReadTask = @ptrCast(@alignCast(context));
        defer self.finishChunked();
        self.rejectWith(err);
    }

    /// The blob's realm's tasks no longer run: the read ends unheard.
    fn onDropped(context: *anyopaque) void {
        const self: *ReadTask = @ptrCast(@alignCast(context));
        self.finishChunked();
    }

    fn finishChunked(self: *ReadTask) void {
        if (self.chunked) |read| {
            self.chunked = null;
            read.cancel();
        }
        self.finish();
    }

    fn enqueue(self: *ReadTask) void {
        // A realm with no event loop (an engine-less test's) reads now.
        const loop = self.blob_realm.getOptionalEventLoop() orelse return run(self);
        // Get stream step 3.1.2: "queue a global task on the file reading
        // task source given blob's relevant global object" - the one task
        // here stands for every chunk's, and for the stream's close, after
        // which read all bytes' promise jobs resolve (the reader's reads).
        // A global task's document is that global's associated Document
        // (HTML 8.1.7.1), so the read is the blob's document's task: a
        // removed frame's text() called on the page's blob still reads, as
        // in Chrome, Firefox and Safari (FileAPI/Blob-methods-from-
        // detached-frame.html, 5/5 in each at wpt.fyi 67903cd58b) - the
        // current realm, the frame's, only owns the promise.
        const document = blobDocumentOf(self.blob_realm);
        loop.queueTask(.{
            .callback = run,
            .context = self,
            .drop = drop,
            .document = if (document) |d| @ptrCast(d) else null,
            .document_generation = if (document) |d| runtime.SlabAllocator.generationOf(d) else 0,
            .source = .file_reading,
        });
    }

    fn run(data: ?*anyopaque) void {
        const self: *ReadTask = @ptrCast(@alignCast(data.?));
        defer self.finish();
        // The global task runs in the blob's relevant realm (get stream
        // step 3.1.2): the stream's chunks are its, and so is the value made
        // of them. The promise, the current realm's, is settled from here -
        // also when that realm's document is no longer fully active (a
        // removed frame's method called on the page's blob).
        if (!self.blob_realm.hasEngine()) return;
        engine.runTaskInRealm(self.blob_realm, steps, self) catch {};
    }

    fn drop(data: ?*anyopaque) void {
        const self: *ReadTask = @ptrCast(@alignCast(data.?));
        self.finish();
    }

    fn steps(data: ?*anyopaque) void {
        const self: *ReadTask = @ptrCast(@alignCast(data.?));
        const realm = self.blob_realm;
        // A read error: the promise is rejected with the error's
        // DOMException (FileAPI "read operation" failure reasons).
        var materialized = self.blob_data.readBytes(realm.allocator) catch |err| return self.rejectWith(err);
        defer materialized.deinit();
        self.settle(materialized.slice);
    }

    /// Each method's step 4 on `bytes`, and the promise resolved with it.
    fn settle(self: *ReadTask, bytes: []const u8) void {
        const value = transform(self.blob_realm, self.as, bytes) catch {
            engine.rejectPromise(&self.capability, runtime.JSValue.fromStringRef("The blob could not be read.")) catch {};
            return;
        };
        defer value.release();
        engine.resolvePromise(&self.capability, value.value) catch {};
    }

    fn rejectWith(self: *ReadTask, err: file.FileReadError) void {
        const dom_err = engine.createDOMException(self.blob_realm, readErrorName(err), readErrorMessage(err)) catch return;
        defer dom_err.release();
        engine.rejectPromise(&self.capability, dom_err.value) catch {};
    }

    fn finish(self: *ReadTask) void {
        engine.releasePromiseCapability(&self.capability);
        self.bytes.deinit(self.allocator);
        if (self.into.len > 0) self.allocator.free(self.into);
        self.blob_data.deinit();
        self.allocator.destroy(self);
    }
};

/// Each method's step 4: the value its promise is transformed to, OWNED.
fn transform(realm: runtime.Context, as: ReadAs, bytes: []const u8) !engine.Owned {
    switch (as) {
        // text(): UTF-8 decode on its first argument.
        .text => {
            const text = try utf8Decode(realm.allocator, bytes);
            defer realm.allocator.free(text);
            return engine.retainValue(realm, runtime.JSValue.fromStringRef(text));
        },
        // bytes(): a new Uint8Array wrapping an ArrayBuffer containing its
        // first argument.
        .bytes => {
            const buffer = try engine.createArrayBuffer(realm, bytes);
            defer buffer.release();
            return engine.createArrayBufferView(realm, .uint8_array, buffer.value, 0, bytes.len);
        },
        // arrayBuffer(): a new ArrayBuffer whose contents are its first
        // argument.
        .array_buffer => return engine.createArrayBuffer(realm, bytes),
    }
}

/// Operation: text
///
/// Spec: https://www.w3.org/TR/FileAPI/#dom-blob-text
/// Returns a Promise that resolves with the blob contents as a UTF-8 string.
///
/// Algorithm:
/// 1. Let stream be the result of calling get stream on this.
/// 2. Let reader be the result of getting a reader from stream.
/// 3. Let promise be the result of reading all bytes from stream with reader.
/// 4. Return the result of transforming promise with UTF-8 decode.
pub fn call_text(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return readAllBytes(instance, .text);
}

/// Encoding "UTF-8 decode" of `bytes` - a leading BOM stripped, each invalid
/// sequence U+FFFD - held as UTF-8, as the engine takes a string. OWNED.
fn utf8Decode(allocator: std.mem.Allocator, bytes: []const u8) ![]u8 {
    const code_units = try encoding.utf8Decode(allocator, bytes);
    defer allocator.free(code_units);
    // A decoder's output is scalar values: no surrogate is unpaired.
    return std.unicode.utf16LeToUtf8Alloc(allocator, code_units) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => unreachable,
    };
}

/// Operation: stream
///
/// Spec: https://w3c.github.io/FileAPI/#stream-method-algo - "get stream":
/// a new ReadableStream set up with byte reading support, into which the
/// blob's bytes are enqueued as Uint8Arrays, and which is closed once all
/// of them have been.
///
/// The bytes are enqueued as the stream pulls, a chunk at a time, rather
/// than all at once in parallel: a Blob's data is in memory and never
/// changes, so reading it when asked is the same bytes in the same order,
/// and a stream nobody reads holds none of them.
pub fn call_stream(instance: *runtime.Instance) anyerror!*runtime.Instance {
    _ = getInternal(instance) orelse return error.InvalidState;
    const realm = try js.Realm.of(instance);
    return BlobStream.create(realm, instance);
}

/// The most "get stream" enqueues per pull.
const chunk_size: usize = 64 * 1024;

/// The underlying source of a Blob's stream. It reads the Blob's own bytes,
/// so the stream's controller keeps the Blob (a traced edge, `attach`) until
/// the stream is done with it - an edge, where a strong pin kept the Blob,
/// and its realm, as long as the source lived.
const BlobStream = struct {
    allocator: std.mem.Allocator,
    blob: *runtime.Instance,
    /// Bytes of the blob already enqueued.
    position: usize = 0,
    /// Every byte is enqueued, or the stream was cancelled: the blob is let
    /// go, and must not be read again.
    done: bool = false,
    /// The stream is done with this source (its algorithms were cleared).
    detached: bool = false,
    /// Calls into the stream under way from here: freeing waits for them.
    busy: u32 = 0,

    const vtable = srd.Source.VTable{ .start = start, .pull = pull, .cancel = cancel, .deinit = deinitSource, .attach = attach };

    /// The controller keeps the Blob its pulls read.
    fn attach(ctx: ?*anyopaque, controller: *runtime.Instance) error{OutOfMemory}!void {
        const self: *BlobStream = @ptrCast(@alignCast(ctx.?));
        // The setup fails when the edge could not be drawn (lane traceerr1).
        engine.traceChildChecked(controller, self.blob, js.slot.source) catch return error.OutOfMemory;
    }

    fn create(realm: js.Realm, blob: *runtime.Instance) !*runtime.Instance {
        const allocator = blob.ctx.allocator;
        const self = try allocator.create(BlobStream);
        self.* = .{ .allocator = allocator, .blob = blob };
        // A failed setup clears the source's algorithms, which must not free
        // it under this call.
        self.busy += 1;
        const stream = srd.createReadableByteStream(realm, blob.ctx, .{ .ctx = self, .vtable = &vtable });
        self.busy -= 1;
        if (stream) |st| return st else |err| {
            self.detached = true;
            self.freeIfDone();
            return err;
        }
    }

    fn start(_: ?*anyopaque, realm: js.Realm, _: *runtime.Instance) js.Error!js.Completion {
        return .{ .normal = try realm.undefinedValue() };
    }

    /// Enqueue the next chunk, and close the stream after the last (or error
    /// the stream with a DOMException if reading a file-backed source fails).
    fn pull(ctx: ?*anyopaque, realm: js.Realm, controller: *runtime.Instance) js.Error!js.Value {
        const self: *BlobStream = @ptrCast(@alignCast(ctx.?));
        self.busy += 1;
        defer {
            self.busy -= 1;
            self.freeIfDone();
        }
        if (self.done) return realm.promiseResolvedWithUndefined();
        const blob_data = if (getInternal(self.blob)) |internal| internal.blob_data else {
            self.done = true;
            engine.forgetTracedChild(controller, js.slot.source);
            try srd.byteControllerClose(realm, controller);
            return realm.promiseResolvedWithUndefined();
        };
        if (blob_data.memoryBytes()) |bytes| {
            if (self.position < bytes.len) {
                const chunk = bytes[self.position..][0..@min(chunk_size, bytes.len - self.position)];
                self.position += chunk.len;
                const buffer = js.allocateBufferIn(realm, chunk.len) orelse return error.V8Failure;
                defer js.dispose(buffer);
                if (js.bufferBytes(buffer)) |dest| @memcpy(dest[0..chunk.len], chunk);
                const view = try js.newView(.uint8, buffer, 0, chunk.len);
                defer js.dispose(view);
                try srd.byteControllerEnqueue(realm, controller, view);
            }
            if (!self.detached and self.position >= bytes.len) {
                self.done = true;
                engine.forgetTracedChild(controller, js.slot.source);
                try srd.byteControllerClose(realm, controller);
            }
            return realm.promiseResolvedWithUndefined();
        }

        // File-backed Blob: read one chunk lazily (and probe 0-byte files).
        // A chunk that cannot be read errors the stream with "a failure
        // reason" (get stream step 3.1.2.1) - a TypeError, as Chrome 157
        // ("network error") and Firefox 159 ("Error in input stream") error
        // it, where Safari 27.2 errors it with the NotFoundError /
        // NotReadableError DOMException (lane blobsrc2's probe, chat.local
        // 2026-11-29 2:33 PM UTC; the user's ruling blobsrc2-10). text(),
        // bytes() and arrayBuffer() keep the DOMException (ReadTask): the
        // Chrome + Safari majority.
        const chunk = blob_data.readRange(self.allocator, self.position, chunk_size) catch |err| {
            self.done = true;
            engine.forgetTracedChild(controller, js.slot.source);
            if (err == error.OutOfMemory) return error.OutOfMemory;
            const reason = realm.typeError(readErrorMessage(err)) catch return error.V8Failure;
            defer js.dispose(reason);
            srd.byteControllerError(realm, controller, reason);
            return realm.promiseResolvedWithUndefined();
        };
        defer self.allocator.free(chunk);

        if (chunk.len > 0) {
            self.position += chunk.len;
            const buffer = js.allocateBufferIn(realm, chunk.len) orelse return error.V8Failure;
            defer js.dispose(buffer);
            if (js.bufferBytes(buffer)) |dest| @memcpy(dest[0..chunk.len], chunk);
            const view = try js.newView(.uint8, buffer, 0, chunk.len);
            defer js.dispose(view);
            try srd.byteControllerEnqueue(realm, controller, view);
        }
        if (!self.detached and self.position >= blob_data.size()) {
            self.done = true;
            engine.forgetTracedChild(controller, js.slot.source);
            try srd.byteControllerClose(realm, controller);
        }
        return realm.promiseResolvedWithUndefined();
    }

    fn cancel(ctx: ?*anyopaque, realm: js.Realm, controller: *runtime.Instance, _: js.Value) js.Error!js.Value {
        const self: *BlobStream = @ptrCast(@alignCast(ctx.?));
        self.done = true;
        engine.forgetTracedChild(controller, js.slot.source);
        return realm.promiseResolvedWithUndefined();
    }

    fn deinitSource(ctx: ?*anyopaque, _: std.mem.Allocator) void {
        const self: *BlobStream = @ptrCast(@alignCast(ctx.?));
        self.detached = true;
        self.freeIfDone();
    }

    fn freeIfDone(self: *BlobStream) void {
        if (!self.detached or self.busy > 0) return;
        self.allocator.destroy(self);
    }
};

/// Operation: bytes
///
/// Spec: https://www.w3.org/TR/FileAPI/#dom-blob-bytes
/// Returns a Promise that resolves with a Uint8Array of the blob contents.
///
/// Algorithm:
/// 1. Let stream be the result of calling get stream on this.
/// 2. Let reader be the result of getting a reader from stream.
/// 3. Let promise be the result of reading all bytes from stream with reader.
/// 4. Return the result of transforming promise to create Uint8Array from bytes.
pub fn call_bytes(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return readAllBytes(instance, .bytes);
}

/// Operation: arrayBuffer
///
/// Spec: https://www.w3.org/TR/FileAPI/#dom-blob-arraybuffer
/// Returns a Promise that resolves with an ArrayBuffer of the blob contents.
///
/// Algorithm:
/// 1. Let stream be the result of calling get stream on this.
/// 2. Let reader be the result of getting a reader from stream.
/// 3. Let promise be the result of reading all bytes from stream with reader.
/// 4. Return the result of transforming promise to create ArrayBuffer from bytes.
pub fn call_arrayBuffer(instance: *runtime.Instance) anyerror!runtime.JSValue {
    return readAllBytes(instance, .array_buffer);
}

// ============================================================================
// Tests
// ============================================================================

/// File API §3.3.6, textStream(). This newer specification is shipped by
/// Chrome; Firefox/Safari lag it (FileAPI PR 221, wpt.fyi cc74d2669f).
pub fn call_textStream(instance: *runtime.Instance) anyerror!*runtime.Instance {
    // 1. Get stream: the existing source pulls immutable bytes in chunks.
    const stream = try call_stream(instance);
    // 2–4. Decode in this's relevant realm, regardless of Blob.type.
    return @import("dom").text_stream.decode(instance.ctx, stream);
}
