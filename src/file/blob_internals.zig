//! W3C File API - Blob Internal Data Structure
//!
//! This module implements the internal storage structure for Blob objects.
//! A Blob represents immutable raw binary data, stored either directly in
//! memory (the fast path for in-memory Blobs) or as a list of parts that may
//! reference file-backed sources (Blink's BlobData / BlobDataHandle +
//! storage/browser/blob FileStreamReader model).
//!
//! Spec: https://www.w3.org/TR/FileAPI/#blob-section
//!
//! ## Blob Internal Slots
//!
//! Each Blob has these internal slots:
//! - [[BlobData]]: A byte sequence (in-memory or lazily read from file parts)
//! - [[Size]]: The size of the byte sequence (known up front from snapshot)
//! - [[Type]]: A MIME type string (constructor input is lowercased ASCII)
//!
//! ## Thread Safety
//!
//! Both `BlobData` and `FileBacking` use atomic reference counting: a BlobData
//! may be retained by a Blob URL entry or structured clone and dropped from
//! another thread (page thread, worker thread, or Browser teardown). When the
//! last reference to a `FileBacking` drops, its `release` operation releases
//! the underlying platform `FileToken`.

const std = @import("std");
const invariant = @import("invariant");

/// Failure reading a file-backed Blob part.
///
/// File API §7.1:
/// - `NotFoundError`: the backing file could not be found on disk at read time.
/// - `NotReadableError`: the backing file's snapshot state (size or mtime)
///   changed since selection, or the file could not be read.
pub const FileReadError = error{
    NotFoundError,
    NotReadableError,
    OutOfMemory,
};

/// How a file-backed part is read: `snapshot`, only while its file is the one
/// that was chosen (File API 7.1: a changed snapshot state is
/// NotReadableError), or `as_is`, the file as it now is - for the readers
/// that upload or store a changed file's new bytes (the user's ruling
/// blobsrc2-9; dom.blob_bytes.readModeFor decides which reader reads how).
pub const ReadMode = enum { snapshot, as_is };

/// Platform-neutral operations for a file-backed Blob source, modeled on
/// `url.BlobURLEntry.Operations` so `file` stays independent of `platform`.
pub const FileSourceOps = struct {
    /// Read up to `length` bytes at `offset`, checking the file's snapshot
    /// (size + mtime). A `length` of 0 still validates existence and snapshot
    /// state and returns an empty slice on success. Caller owns the returned
    /// slice (freed with `allocator`).
    read: *const fn (ctx: *anyopaque, offset: u64, length: u32, allocator: std.mem.Allocator) FileReadError![]u8,
    /// The same read with no snapshot check: up to `length` bytes at
    /// `offset` of the file as it now is (fewer at its end), NotFoundError
    /// when it is gone. Null for a source with nothing to check: `read`
    /// answers `ReadMode.as_is` too.
    read_as_is: ?*const fn (ctx: *anyopaque, offset: u64, length: u32, allocator: std.mem.Allocator) FileReadError![]u8 = null,
    /// The same reads straight into `dest`: up to `dest.len` bytes at
    /// `offset`, `mode`'s way, the count read (fewer at the file's end; an
    /// empty `dest` still checks the file). No allocation of the source's
    /// own and no second copy - a large read's cost is the file's bytes once
    /// (lane blobsrc2, finding 3b). Null: `read`, then a copy.
    read_into: ?*const fn (ctx: *anyopaque, offset: u64, dest: []u8, mode: ReadMode) FileReadError!usize = null,
    /// Release the backing token / context when the last reference drops.
    /// Must be thread-safe (may run from any thread of the Browser).
    release: *const fn (ctx: *anyopaque) void,
};

/// A thread-safe, reference-counted handle to a file-backed source (a
/// `platform.FileToken` plus its snapshot metadata). Shared by the original
/// `File`, any `slice()` of it, any `new Blob([file, ...])` referencing it,
/// and any structured clone / Blob URL entry holding it.
pub const FileBacking = struct {
    allocator: std.mem.Allocator,
    ctx: *anyopaque,
    ops: *const FileSourceOps,
    snapshot_size: u64,
    snapshot_modified_ns: i64,
    ref_count: std.atomic.Value(u32) = .init(1),

    /// Create a new FileBacking with ref_count = 1. Takes ownership of `ctx`
    /// on success; on allocation failure the caller still owns `ctx`.
    pub fn init(
        allocator: std.mem.Allocator,
        ctx: *anyopaque,
        ops: *const FileSourceOps,
        snapshot_size: u64,
        snapshot_modified_ns: i64,
    ) error{OutOfMemory}!*FileBacking {
        const self = try allocator.create(FileBacking);
        self.* = .{
            .allocator = allocator,
            .ctx = ctx,
            .ops = ops,
            .snapshot_size = snapshot_size,
            .snapshot_modified_ns = snapshot_modified_ns,
        };
        return self;
    }

    pub fn retain(self: *FileBacking) *FileBacking {
        _ = self.ref_count.fetchAdd(1, .monotonic);
        return self;
    }

    /// Up to `length` bytes at `offset`, read `mode`'s way (`ReadMode`).
    /// Caller owns the result (freed with `allocator`).
    pub fn read(self: *const FileBacking, offset: u64, length: u32, mode: ReadMode, allocator: std.mem.Allocator) FileReadError![]u8 {
        if (mode == .as_is) if (self.ops.read_as_is) |read_as_is| return read_as_is(self.ctx, offset, length, allocator);
        return self.ops.read(self.ctx, offset, length, allocator);
    }

    /// Up to `dest.len` bytes at `offset`, read `mode`'s way into `dest`:
    /// the count read. Through the source's `read_into` when it has one,
    /// else `read` and a copy (`allocator` for that read only).
    pub fn readInto(self: *const FileBacking, offset: u64, dest: []u8, mode: ReadMode, allocator: std.mem.Allocator) FileReadError!usize {
        if (self.ops.read_into) |read_into| return read_into(self.ctx, offset, dest, mode);
        const bytes = try self.read(offset, @intCast(@min(dest.len, std.math.maxInt(u32))), mode, allocator);
        defer allocator.free(bytes);
        const n = @min(bytes.len, dest.len);
        @memcpy(dest[0..n], bytes[0..n]);
        return n;
    }

    pub fn release(self: *FileBacking) void {
        const previous = self.ref_count.fetchSub(1, .release);
        invariant.assert(previous > 0, @src());
        if (previous != 1) return;
        _ = self.ref_count.load(.acquire);
        const allocator = self.allocator;
        self.ops.release(self.ctx);
        allocator.destroy(self);
    }
};

/// A byte range within a `FileBacking`.
pub const FileSlice = struct {
    backing: *FileBacking,
    offset: u64,
    length: u64,
};

/// One piece of a composite or file-backed `BlobData`.
pub const Part = union(enum) {
    /// Owned by the enclosing `BlobData.allocator` when `len > 0`.
    bytes: []const u8,
    /// Retained `*FileBacking` plus range.
    file: FileSlice,
};

/// Bytes materialized from a `BlobData`: borrowed with zero copy for an
/// in-memory `BlobData`, or owned (freed on `deinit`) for a file-backed one.
pub const MaterializedBytes = struct {
    slice: []const u8,
    allocator: ?std.mem.Allocator = null,

    pub fn deinit(self: *MaterializedBytes) void {
        if (self.allocator) |allocator| {
            if (self.slice.len > 0) allocator.free(@constCast(self.slice));
        }
        self.* = .{ .slice = "" };
    }

    /// Return an owned copy in `allocator` (moves without copying when already
    /// owned by `allocator`, and clears `self`).
    pub fn intoOwned(self: *MaterializedBytes, allocator: std.mem.Allocator) error{OutOfMemory}![]u8 {
        if (self.allocator) |_| {
            const owned: []u8 = @constCast(self.slice);
            self.* = .{ .slice = "" };
            return owned;
        }
        const copy = try allocator.dupe(u8, self.slice);
        self.* = .{ .slice = "" };
        return copy;
    }
};

/// Chunk size per `FileSourceOps.read` call when materializing a file range.
const file_read_chunk: u32 = 1 << 20;

/// Internal data storage for a Blob object.
///
/// Per W3C File API spec, a Blob has:
/// - An associated byte sequence (immutable; in-memory or file-backed parts)
/// - A size (derived from byte sequence length or file snapshot)
/// - A type (constructors normalize it; other specifications may set it)
pub const BlobData = struct {
    pub const Storage = union(enum) {
        /// Fast path for in-memory Blobs: no parts array, zero extra indirection.
        memory: struct {
            bytes: []const u8,
            owns_bytes: bool,
        },
        /// Blink-style parts list for file-backed Files, their slices, and
        /// composite Blobs (`new Blob([file, "tail"])`).
        parts: struct {
            items: []Part,
            total_size: u64,
        },
    };

    /// Underlying byte storage (in-memory or lazy parts).
    storage: Storage,

    /// The MIME type as a UTF-8 DOMString. Constructors normalize it to
    /// lowercase ASCII or empty; specification-created types are preserved.
    mime_type: []const u8,

    /// Memory allocator for cleanup
    allocator: std.mem.Allocator,

    /// The references held on this data: the Blob object's (the one `init`
    /// makes), and one for each blob URL entry, composite Blob, or structured
    /// clone that names it. Atomic: holders may live on different threads
    /// (docs/instances.md).
    ref_count: std.atomic.Value(u32) = .init(1),

    /// The copy of this data a shared blob URL store keeps (a Profile's,
    /// lane conc1 B5a), in that store's memory: made at this blob's first
    /// registration there and named by every later one, so all of its URLs
    /// share one copy, as Chrome's BlobURLStoreImpl::Register hands the blob
    /// to BlobUrlRegistry::AddUrlMapping and copies no bytes
    /// (storage/browser/blob/blob_url_store_impl.cc; GH #413, lane conc1).
    /// This blob holds one reference, released by its last `deinit`; each
    /// store entry naming the copy holds its own, so the copy outlives this
    /// blob while a URL still names it ([ruling conc1-57]: a blob URL keeps
    /// its blob's data reachable). Set once, by compare-and-swap: two
    /// threads holding this data may register it at once.
    registry_copy: std.atomic.Value(?*BlobData) = .init(null),

    /// Initialize a new in-memory BlobData with the given bytes and MIME type.
    ///
    /// The bytes are copied, and the MIME type is validated and normalized.
    /// Invalid MIME type characters result in an empty type string.
    pub fn init(allocator: std.mem.Allocator, bytes: []const u8, mime_type: []const u8) !*BlobData {
        const self = try allocator.create(BlobData);
        errdefer allocator.destroy(self);

        const owned_bytes = try allocator.dupe(u8, bytes);
        errdefer allocator.free(owned_bytes);

        const normalized_type = try normalizeMimeType(allocator, mime_type);

        self.* = .{
            .storage = .{ .memory = .{ .bytes = owned_bytes, .owns_bytes = true } },
            .mime_type = normalized_type,
            .allocator = allocator,
        };

        return self;
    }

    /// A specification-created in-memory Blob whose type is already serialized.
    /// Unlike the public constructor, this preserves the given DOMString
    /// (UTF-8), including MIME parameter-value case. The caller validates it.
    pub fn initWithType(allocator: std.mem.Allocator, bytes: []const u8, mime_type: []const u8) !*BlobData {
        const self = try allocator.create(BlobData);
        errdefer allocator.destroy(self);
        const owned_bytes = try allocator.dupe(u8, bytes);
        errdefer allocator.free(owned_bytes);
        const owned_type = if (mime_type.len > 0) try allocator.dupe(u8, mime_type) else "";
        self.* = .{
            .storage = .{ .memory = .{ .bytes = owned_bytes, .owns_bytes = true } },
            .mime_type = owned_type,
            .allocator = allocator,
        };
        return self;
    }

    /// Initialize a BlobData that borrows bytes from another source.
    pub fn initBorrowed(allocator: std.mem.Allocator, bytes: []const u8, mime_type: []const u8) !*BlobData {
        const self = try allocator.create(BlobData);
        errdefer allocator.destroy(self);

        const normalized_type = try normalizeMimeType(allocator, mime_type);

        self.* = .{
            .storage = .{ .memory = .{ .bytes = bytes, .owns_bytes = false } },
            .mime_type = normalized_type,
            .allocator = allocator,
        };

        return self;
    }

    /// Initialize a file-backed BlobData referencing the full snapshot of
    /// `backing` (retains `backing`). Does NOT read the file.
    pub fn initFile(allocator: std.mem.Allocator, backing: *FileBacking, mime_type: []const u8) !*BlobData {
        const self = try allocator.create(BlobData);
        errdefer allocator.destroy(self);

        const items = try allocator.alloc(Part, 1);
        errdefer allocator.free(items);

        const normalized_type = try normalizeMimeType(allocator, mime_type);

        items[0] = .{
            .file = .{
                .backing = backing.retain(),
                .offset = 0,
                .length = backing.snapshot_size,
            },
        };
        self.* = .{
            .storage = .{ .parts = .{ .items = items, .total_size = backing.snapshot_size } },
            .mime_type = normalized_type,
            .allocator = allocator,
        };
        return self;
    }

    /// Initialize a parts-backed BlobData from an owned `items` slice (in
    /// `allocator`, with each `.bytes` owned by `allocator` and each
    /// `.file.backing` already retained). Takes ownership of `items` ONLY on
    /// success.
    pub fn initParts(allocator: std.mem.Allocator, items: []Part, total_size: u64, mime_type: []const u8) !*BlobData {
        const self = try allocator.create(BlobData);
        errdefer allocator.destroy(self);

        const normalized_type = try normalizeMimeType(allocator, mime_type);

        self.* = .{
            .storage = .{ .parts = .{ .items = items, .total_size = total_size } },
            .mime_type = normalized_type,
            .allocator = allocator,
        };
        return self;
    }

    /// A copy of this BlobData for a registry whose memory is `allocator`:
    /// a Profile's, which every Browser of it reaches and which outlives
    /// each of them (lane conc1 B5a; tmp/plans/conc1-design.md section 12).
    /// What the Browsers of a Profile share - a Blob in a BroadcastChannel
    /// message, a blob URL's entry - must not be one Browser's memory, which
    /// ends with that Browser while another still holds the data.
    ///
    /// Its bytes are copied, its type kept exactly (it was made already);
    /// its file parts share their `FileBacking`, which is the registry's
    /// already - in `allocator`, its token the registry's store platform's:
    /// html/file_selection registers the files a Profile's page chooses with
    /// the Profile [ruling conc1-31]. Nothing is read. Chromium's model: a
    /// Blob's data is the browser context's, never its renderer's -
    /// BlobRegistryImpl::Register builds it, file items and all
    /// (ResolvedAllBlobDependencies: AppendFile with the path, range and
    /// expected modification time), in the BlobStorageContext that
    /// ChromeBlobStorageContext::GetFor keeps per BrowserContext
    /// (storage/browser/blob/blob_registry_impl.cc; content/browser/
    /// blob_storage/chrome_blob_storage_context.cc; chromium main
    /// 2026-12-09, read, not copied).
    ///
    /// The copy is the caller's: one reference (`deinit` drops it).
    pub fn copyForRegistry(self: *const BlobData, allocator: std.mem.Allocator) error{OutOfMemory}!*BlobData {
        switch (self.storage) {
            .memory => |mem| return initWithType(allocator, mem.bytes, self.mime_type),
            .parts => |parts| {
                const items = try allocator.alloc(Part, parts.items.len);
                var made: usize = 0;
                errdefer {
                    for (items[0..made]) |part| switch (part) {
                        .bytes => |b| if (b.len > 0) allocator.free(@constCast(b)),
                        .file => |f| f.backing.release(),
                    };
                    allocator.free(items);
                }
                for (parts.items) |part| {
                    items[made] = switch (part) {
                        .bytes => |b| .{ .bytes = if (b.len > 0) try allocator.dupe(u8, b) else "" },
                        .file => |f| shared: {
                            // The registry's backing (above): shared, never
                            // copied - its token is the registry's to read.
                            invariant.assert(f.backing.allocator.ptr == allocator.ptr, @src());
                            break :shared .{ .file = .{ .backing = f.backing.retain(), .offset = f.offset, .length = f.length } };
                        },
                    };
                    made += 1;
                }
                const mime_type = if (self.mime_type.len > 0) try allocator.dupe(u8, self.mime_type) else "";
                errdefer if (mime_type.len > 0) allocator.free(mime_type);
                const copy = try allocator.create(BlobData);
                copy.* = .{
                    .storage = .{ .parts = .{ .items = items, .total_size = parts.total_size } },
                    .mime_type = mime_type,
                    .allocator = allocator,
                };
                return copy;
            },
        }
    }

    /// The data a shared blob URL store whose memory is `allocator` keeps
    /// for this blob, with one reference for the caller (`deinit`): this
    /// blob itself when its data is already that memory (a blob a page
    /// received from another Browser of the Profile is); else its
    /// `registry_copy` - the one an earlier registration made, or made now
    /// with `copyForRegistry` (GH #413). A blob registered in a store of
    /// other memory than its registry copy's gets a copy of its own.
    pub fn forRegistry(self: *BlobData, allocator: std.mem.Allocator) error{OutOfMemory}!*BlobData {
        if (sameAllocator(self.allocator, allocator)) return self.retain();
        if (self.registry_copy.load(.acquire)) |kept| {
            if (sameAllocator(kept.allocator, allocator)) return kept.retain();
            return self.copyForRegistry(allocator);
        }
        // The caller's reference, then this blob's.
        const made = try self.copyForRegistry(allocator);
        _ = made.retain();
        if (self.registry_copy.cmpxchgStrong(null, made, .acq_rel, .acquire)) |current| {
            // Another thread's registration kept its copy first: this one
            // goes, both references with it.
            made.deinit();
            made.deinit();
            const kept = current.?;
            if (sameAllocator(kept.allocator, allocator)) return kept.retain();
            return self.copyForRegistry(allocator);
        }
        return made;
    }

    /// Whether `a` and `b` are one allocator value (the same context and
    /// functions): memory one makes, the other may keep and free.
    fn sameAllocator(a: std.mem.Allocator, b: std.mem.Allocator) bool {
        return a.ptr == b.ptr and a.vtable == b.vtable;
    }

    /// Take another reference: the data stays until each holder has called
    /// `deinit`. Returns `self`, for the holder to keep.
    pub fn retain(self: *BlobData) *BlobData {
        _ = self.ref_count.fetchAdd(1, .monotonic);
        return self;
    }

    /// Drop one reference; the last one frees the data and releases any
    /// retained `FileBacking` tokens.
    pub fn deinit(self: *BlobData) void {
        const previous = self.ref_count.fetchSub(1, .release);
        invariant.assert(previous > 0, @src());
        if (previous != 1) return;
        _ = self.ref_count.load(.acquire);
        // This blob's reference to its registry copy; the store's entries
        // keep theirs.
        if (self.registry_copy.load(.acquire)) |kept| kept.deinit();
        switch (self.storage) {
            .memory => |mem| {
                if (mem.owns_bytes) {
                    self.allocator.free(@constCast(mem.bytes));
                }
            },
            .parts => |parts| {
                for (parts.items) |part| switch (part) {
                    .bytes => |b| if (b.len > 0) self.allocator.free(@constCast(b)),
                    .file => |f| f.backing.release(),
                };
                self.allocator.free(parts.items);
            },
        }
        if (self.mime_type.len > 0) {
            self.allocator.free(@constCast(self.mime_type));
        }
        self.allocator.destroy(self);
    }

    /// True if all bytes are already in memory (no file-backed parts).
    pub fn isMemoryOnly(self: *const BlobData) bool {
        return self.storage == .memory;
    }

    /// Borrowed in-memory bytes when `isMemoryOnly()`, or null when backed by
    /// file parts.
    pub fn memoryBytes(self: *const BlobData) ?[]const u8 {
        return switch (self.storage) {
            .memory => |mem| mem.bytes,
            .parts => null,
        };
    }

    /// Get the size of the blob in bytes without reading disk.
    /// Per spec: "The size attribute must return the total number of bytes"
    pub fn size(self: *const BlobData) u64 {
        return switch (self.storage) {
            .memory => |mem| mem.bytes.len,
            .parts => |parts| parts.total_size,
        };
    }

    /// Get the MIME type of the blob.
    /// Per spec: "The type attribute must return the MIME type of the Blob"
    /// Returns empty string if type is unknown or invalid.
    pub fn getType(self: *const BlobData) []const u8 {
        return self.mime_type;
    }

    /// Where a chunked read of a BlobData is (`pieceAt`): a part, and an
    /// offset in it. A memory-only BlobData is one part.
    pub const Cursor = struct {
        part: usize = 0,
        offset: u64 = 0,
    };

    /// What a chunked read reads next.
    pub const Piece = struct {
        /// The cursor this piece is at: the one asked for, past the parts
        /// already read to their end. A reader moves to it, then past what
        /// it read (`offset += n`), or - after a probe - to the next part.
        at: Cursor,
        what: union(enum) {
            /// In-memory bytes, BORROWED: valid while the BlobData lives.
            bytes: []const u8,
            /// A range of a file part, read through `backing.read`. A
            /// `length` of 0 is a probe of a 0-byte file part: its file must
            /// still be there and unchanged (File API 7.1), as `materialize`
            /// checks every part's. `open_ended` (ReadMode.as_is, a part that
            /// is its whole file): the file is read to its current end, past
            /// the size it was chosen with - a read that gives fewer bytes
            /// than it asked for ends the part.
            file: struct { backing: *FileBacking, offset: u64, length: u32, open_ended: bool = false },
            /// Every byte was read.
            end,
        },
    };

    /// The next read of a chunked read at `cursor`, of at most `max_len`
    /// bytes (FileAPI "get stream" step 3.1, "reading a chunk from blob" -
    /// the spec leaves the chunk's size to the implementation), read
    /// `mode`'s way: `as_is` reads a part that is its whole file to the
    /// file's current end (`open_ended`), and a part sliced from a file
    /// within the slice, as far as the file still reaches.
    pub fn pieceAt(self: *const BlobData, cursor: Cursor, max_len: u32, mode: ReadMode) Piece {
        var at = cursor;
        switch (self.storage) {
            .memory => |mem| {
                if (at.part == 0 and at.offset < mem.bytes.len) {
                    const start: usize = @intCast(at.offset);
                    return .{ .at = at, .what = .{ .bytes = mem.bytes[start..][0..@min(mem.bytes.len - start, max_len)] } };
                }
                return .{ .at = .{ .part = 1 }, .what = .end };
            },
            .parts => |parts| {
                while (at.part < parts.items.len) {
                    switch (parts.items[at.part]) {
                        .bytes => |b| if (at.offset < b.len) {
                            const start: usize = @intCast(at.offset);
                            return .{ .at = at, .what = .{ .bytes = b[start..][0..@min(b.len - start, max_len)] } };
                        },
                        .file => |f| {
                            if (mode == .as_is and f.offset == 0 and f.length == f.backing.snapshot_size) return .{ .at = at, .what = .{ .file = .{
                                .backing = f.backing,
                                .offset = at.offset,
                                .length = max_len,
                                .open_ended = true,
                            } } };
                            if (f.length == 0) return .{ .at = at, .what = .{ .file = .{ .backing = f.backing, .offset = f.offset, .length = 0 } } };
                            if (at.offset < f.length) return .{ .at = at, .what = .{ .file = .{
                                .backing = f.backing,
                                .offset = f.offset + at.offset,
                                .length = @intCast(@min(f.length - at.offset, max_len)),
                            } } };
                        },
                    }
                    at = .{ .part = at.part + 1 };
                }
                return .{ .at = at, .what = .end };
            },
        }
    }

    /// Every byte of this BlobData, read `mode`'s way (`ReadMode`): for
    /// `snapshot`, `materialize`; for `as_is`, each file part as its file now
    /// is (`pieceAt`), so the result's length is the files' current one.
    /// OWNED by `allocator`.
    pub fn readAll(self: *const BlobData, allocator: std.mem.Allocator, mode: ReadMode) FileReadError![]u8 {
        if (mode == .snapshot) return self.materialize(allocator);
        var out: std.ArrayListUnmanaged(u8) = .empty;
        errdefer out.deinit(allocator);
        var cursor: Cursor = .{};
        while (true) {
            const piece = self.pieceAt(cursor, file_read_chunk, .as_is);
            cursor = piece.at;
            switch (piece.what) {
                .end => return out.toOwnedSlice(allocator),
                .bytes => |bytes| {
                    try out.appendSlice(allocator, bytes);
                    cursor.offset += bytes.len;
                },
                .file => |range| {
                    const bytes = try range.backing.read(range.offset, range.length, .as_is, allocator);
                    defer allocator.free(bytes);
                    try out.appendSlice(allocator, bytes);
                    if (range.length == 0 or bytes.len < range.length) {
                        // The part's file ends here (or the part is empty).
                        cursor = .{ .part = cursor.part + 1 };
                    } else cursor.offset += bytes.len;
                },
            }
        }
    }

    /// Read all bytes of this BlobData. Borrows with zero allocation when
    /// memory-only; reads and verifies snapshots when file-backed.
    pub fn readBytes(self: *const BlobData, allocator: std.mem.Allocator) FileReadError!MaterializedBytes {
        switch (self.storage) {
            .memory => |mem| return .{ .slice = mem.bytes, .allocator = null },
            .parts => {
                const owned = try self.materialize(allocator);
                return .{ .slice = owned, .allocator = allocator };
            },
        }
    }

    /// Materialize the full byte sequence into a newly allocated buffer owned
    /// by `allocator`. Checks file existence and snapshot state for every file
    /// part (including 0-byte files).
    pub fn materialize(self: *const BlobData, allocator: std.mem.Allocator) FileReadError![]u8 {
        switch (self.storage) {
            .memory => |mem| return allocator.dupe(u8, mem.bytes),
            .parts => |parts| {
                const total = std.math.cast(usize, parts.total_size) orelse return error.OutOfMemory;
                const out = try allocator.alloc(u8, total);
                errdefer allocator.free(out);
                var cursor: usize = 0;
                for (parts.items) |part| switch (part) {
                    .bytes => |b| {
                        @memcpy(out[cursor..][0..b.len], b);
                        cursor += b.len;
                    },
                    .file => |f| {
                        try readFileSliceInto(allocator, f.backing, f.offset, f.length, out[cursor..][0..@intCast(f.length)]);
                        cursor += @intCast(f.length);
                    },
                };
                return out;
            },
        }
    }

    /// Read up to `max_len` bytes starting at `offset` (for streaming pulls).
    /// When `offset == 0` and `size() == 0` on a file-backed blob, still
    /// validates any 0-byte file part's snapshot so reading a deleted or
    /// modified 0-byte file fails with `NotFoundError` / `NotReadableError`.
    pub fn readRange(self: *const BlobData, allocator: std.mem.Allocator, offset: u64, max_len: usize) FileReadError![]u8 {
        switch (self.storage) {
            .memory => |mem| {
                if (offset >= mem.bytes.len or max_len == 0) return allocator.alloc(u8, 0);
                const start: usize = @intCast(offset);
                const take = @min(max_len, mem.bytes.len - start);
                return allocator.dupe(u8, mem.bytes[start..][0..take]);
            },
            .parts => |parts| {
                if (parts.total_size == 0) {
                    if (offset == 0) {
                        for (parts.items) |part| switch (part) {
                            .bytes => {},
                            .file => |f| {
                                const probe = try f.backing.ops.read(f.backing.ctx, f.offset, 0, allocator);
                                allocator.free(probe);
                            },
                        };
                    }
                    return allocator.alloc(u8, 0);
                }
                if (offset >= parts.total_size or max_len == 0) return allocator.alloc(u8, 0);
                const available = parts.total_size - offset;
                const want: usize = @intCast(@min(@as(u64, max_len), available));
                const out = try allocator.alloc(u8, want);
                errdefer allocator.free(out);

                var skip: u64 = offset;
                var written: usize = 0;
                for (parts.items) |part| {
                    if (written == want) break;
                    const part_len: u64 = switch (part) {
                        .bytes => |b| b.len,
                        .file => |f| f.length,
                    };
                    if (skip >= part_len) {
                        // Even if a zero-length file part sits at our exact
                        // position, probe it when starting at offset 0.
                        if (part_len == 0 and offset == 0 and written == 0) {
                            if (part == .file) {
                                const probe = try part.file.backing.ops.read(part.file.backing.ctx, part.file.offset, 0, allocator);
                                allocator.free(probe);
                            }
                        }
                        skip -= part_len;
                        continue;
                    }
                    const avail_in_part = part_len - skip;
                    const take: usize = @intCast(@min(avail_in_part, @as(u64, want - written)));
                    switch (part) {
                        .bytes => |b| {
                            const start: usize = @intCast(skip);
                            @memcpy(out[written..][0..take], b[start..][0..take]);
                        },
                        .file => |f| {
                            try readFileSliceInto(allocator, f.backing, f.offset + skip, take, out[written..][0..take]);
                        },
                    }
                    written += take;
                    skip = 0;
                }
                return out;
            },
        }
    }

    fn readFileSliceInto(
        allocator: std.mem.Allocator,
        backing: *FileBacking,
        start_offset: u64,
        length: u64,
        dest: []u8,
    ) FileReadError!void {
        if (length == 0) {
            // Still validate file existence and snapshot state for 0-byte files.
            _ = try backing.readInto(start_offset, dest[0..0], .snapshot, allocator);
            return;
        }
        // A chunk at a time, each read straight into its place in `dest`
        // (`readInto`: no chunk of the source's own to copy).
        var done: usize = 0;
        const total: usize = @intCast(length);
        while (done < total) {
            const want = @min(total - done, file_read_chunk);
            const got = try backing.readInto(start_offset + done, dest[done..][0..want], .snapshot, allocator);
            if (got == 0) return error.NotReadableError;
            done += got;
        }
    }

    /// Normalize a MIME type string per W3C File API spec.
    ///
    /// Per spec §3.1:
    /// - If type contains characters outside U+0020-U+007E, return empty string
    /// - Convert to ASCII lowercase
    fn normalizeMimeType(allocator: std.mem.Allocator, mime_type: []const u8) ![]const u8 {
        if (mime_type.len == 0) {
            return "";
        }

        for (mime_type) |c| {
            if (c < 0x20 or c > 0x7E) {
                return "";
            }
        }

        const normalized = try allocator.alloc(u8, mime_type.len);
        for (mime_type, 0..) |c, i| {
            normalized[i] = std.ascii.toLower(c);
        }

        return normalized;
    }
};

test "BlobData - basic initialization" {
    const allocator = std.testing.allocator;

    const blob = try BlobData.init(allocator, "Hello, World!", "text/plain");
    defer blob.deinit();

    try std.testing.expectEqualStrings("Hello, World!", blob.memoryBytes().?);
    try std.testing.expectEqual(@as(u64, 13), blob.size());
    try std.testing.expectEqualStrings("text/plain", blob.getType());
}

test "BlobData - MIME type normalization" {
    const allocator = std.testing.allocator;

    const blob = try BlobData.init(allocator, "test", "TEXT/PLAIN");
    defer blob.deinit();

    try std.testing.expectEqualStrings("text/plain", blob.getType());
}

test "BlobData - invalid MIME type characters" {
    const allocator = std.testing.allocator;

    const blob = try BlobData.init(allocator, "test", "text/plain\x00");
    defer blob.deinit();

    try std.testing.expectEqualStrings("", blob.getType());
}

test "BlobData - empty MIME type" {
    const allocator = std.testing.allocator;

    const blob = try BlobData.init(allocator, "test", "");
    defer blob.deinit();

    try std.testing.expectEqualStrings("", blob.getType());
}

test "BlobData - empty bytes" {
    const allocator = std.testing.allocator;

    const blob = try BlobData.init(allocator, "", "text/plain");
    defer blob.deinit();

    try std.testing.expectEqual(@as(u64, 0), blob.size());
}

/// A file source for the tests below: its bytes, and whether it was let go.
const TestFile = struct {
    bytes: []const u8,
    released: std.atomic.Value(u32) = .init(0),

    const ops: FileSourceOps = .{ .read = &read, .release = &release };

    fn read(ctx: *anyopaque, offset: u64, length: u32, allocator: std.mem.Allocator) FileReadError![]u8 {
        const self: *TestFile = @ptrCast(@alignCast(ctx));
        const start: usize = @intCast(@min(offset, self.bytes.len));
        return allocator.dupe(u8, self.bytes[start..][0..@min(@as(usize, length), self.bytes.len - start)]);
    }

    fn release(ctx: *anyopaque) void {
        const self: *TestFile = @ptrCast(@alignCast(ctx));
        _ = self.released.fetchAdd(1, .acq_rel);
    }
};

test "BlobData - a copy for a registry is the registry's memory: the maker's allocator ends while the copy lives, and file parts share the registry's backing" {
    // The maker's own leak-checking allocator: everything of it is freed
    // before the copies are read (lane conc1 B5a).
    var maker_gpa: @import("root").poisoning.DebugAllocator(.{ .stack_trace_frames = 0 }) = .init;
    const registry = std.testing.allocator;
    var source: TestFile = .{ .bytes = "0123456789" };

    const memory_copy, const parts_copy = copies: {
        const maker = maker_gpa.allocator();
        const memory = try BlobData.initWithType(maker, "in memory", "Text/Plain;charset=UTF-8");
        defer memory.deinit();
        // A composite: bytes, a slice of the file, bytes (`new Blob(['<',
        // file.slice(2, 5), '>'])`); the backing is the registry's.
        const backing = try FileBacking.init(registry, &source, &TestFile.ops, 10, 1);
        defer backing.release();
        const items = try maker.alloc(Part, 3);
        items[0] = .{ .bytes = try maker.dupe(u8, "<") };
        items[1] = .{ .file = .{ .backing = backing.retain(), .offset = 2, .length = 3 } };
        items[2] = .{ .bytes = try maker.dupe(u8, ">") };
        const parts = try BlobData.initParts(maker, items, 5, "application/x-test");
        defer parts.deinit();
        break :copies .{ try memory.copyForRegistry(registry), try parts.copyForRegistry(registry) };
    };
    defer memory_copy.deinit();
    try std.testing.expect(maker_gpa.deinit() == .ok);

    // The memory copy keeps its exact type (specification-created types are
    // not normalized again).
    try std.testing.expectEqualStrings("in memory", memory_copy.memoryBytes().?);
    try std.testing.expectEqualStrings("Text/Plain;charset=UTF-8", memory_copy.getType());
    try std.testing.expectEqual(@as(u64, 5), parts_copy.size());
    try std.testing.expectEqualStrings("application/x-test", parts_copy.getType());
    const bytes = try parts_copy.materialize(registry);
    defer registry.free(bytes);
    try std.testing.expectEqualStrings("<234>", bytes);
    // The backing is shared: let go only with the last part holding it.
    try std.testing.expectEqual(@as(u32, 0), source.released.load(.acquire));
    parts_copy.deinit();
    try std.testing.expectEqual(@as(u32, 1), source.released.load(.acquire));
}
