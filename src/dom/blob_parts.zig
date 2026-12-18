//! FileAPI "process blob parts" for a `sequence<BlobPart>` the binding has
//! converted: the first step of both the Blob and the File constructor. A
//! shared step, so it lives here rather than in Blob's impl (AGENTS.md, the
//! impls boundary rule 3; impls batch 7). It retains a Blob part's
//! `BlobData` through Blob's own step (dom.blob_bytes), so file-backed parts
//! stay lazy without disk I/O at construction time.
//!
//! The binding converted the parts in their place in the argument list
//! (GitHub #505): before the constructor's later arguments, and each part
//! before the next. A BufferSource part is a reference to its object (WebIDL
//! 3.2.26), so its bytes are copied here, when the steps run - after every
//! argument has converted - as "process blob parts" step 1.2 says ("the
//! result of getting a copy of the bytes held by the buffer source"). A
//! later argument's getter or a later part's toString that writes to or
//! detaches an earlier part's buffer changes the Blob's bytes, in Chrome,
//! Firefox and Safari alike (tests/html/seq1_blob_parts_order_test.zig).
//!
//! Spec: https://w3c.github.io/FileAPI/#process-blob-parts

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const typedefs = @import("typedefs");
const interfaces = @import("interfaces");
const file = @import("file");
const blob_bytes = @import("blob_bytes.zig");

/// The `endings` member of BlobPropertyBag, as "process blob parts" takes it.
pub const Endings = file.algorithms.Endings;

/// One converted element of a `sequence<BlobPart>`, as the Blob and File
/// constructors take their parts - for a caller outside the generated layer
/// that builds the parts itself (WebDriver's file upload): a buffer source
/// made in Zig holds its own bytes, which "process blob parts" copies.
pub const Part = typedefs.BlobPart;

/// FileAPI "process blob parts" for the converted `sequence<BlobPart>`
/// `parts` (null: none passed), returning a new `*file.BlobData` with
/// `mime_type` (constructor-normalized).
///
/// File-backed Blob parts are retained lazily in a `.parts` `BlobData` (Blink
/// `BlobData` parts model, zero disk reads at construction); pure in-memory
/// inputs stay on the `.memory` fast path.
pub fn processToData(realm: runtime.Context, parts: ?[]const typedefs.BlobPart, endings: Endings, mime_type: []const u8) !*file.BlobData {
    const items = parts orelse return file.BlobData.init(realm.allocator, "", mime_type);
    var taken: TakenParts = .{ .allocator = realm.allocator };
    defer taken.deinit();
    try taken.parts.ensureTotalCapacity(realm.allocator, items.len);
    // Step 2: for each element in parts - its bytes, now.
    for (items) |item| taken.parts.appendAssumeCapacity(try takePart(realm, item, realm.allocator));
    return file.algorithms.processBlobPartsToData(realm.allocator, taken.parts.items, .{ .endings = endings }, mime_type);
}

/// The parts' bytes, as "process blob parts" takes them: buffer and string
/// parts copied, Blob parts retaining their `*file.BlobData`. OWNED.
const TakenParts = struct {
    allocator: std.mem.Allocator,
    parts: std.ArrayListUnmanaged(file.algorithms.BlobPart) = .empty,

    fn deinit(self: *TakenParts) void {
        for (self.parts.items) |part| switch (part) {
            .blob => |data| @constCast(data).deinit(),
            .buffer => |bytes| self.allocator.free(bytes),
            .string => |text| self.allocator.free(text),
        };
        self.parts.deinit(self.allocator);
    }
};

/// One part, by its arm. OWNED by `allocator` (or a retained `*BlobData`).
fn takePart(realm: runtime.Context, item: typedefs.BlobPart, allocator: std.mem.Allocator) !file.algorithms.BlobPart {
    switch (item) {
        // Step 2.3: a Blob - its bytes (retained, so a file-backed Blob stays
        // lazy). The binding converted it to a platform object implementing
        // Blob (its arm's interface).
        .blob => |object| {
            if (object.stateAs(interfaces.Blob.State) != null) {
                if (blob_bytes.dataOf(object)) |data| return .{ .blob = data.retain() };
            }
            return .{ .buffer = try allocator.alloc(u8, 0) };
        },
        // Step 2.2: a BufferSource - "a copy of the bytes held by the buffer
        // source", taken now: empty for a buffer detached since. A value an
        // internal caller made in Zig (FormData's entry list, a WebSocket
        // message) holds its bytes itself.
        .buffer_source => |source| {
            if (source.jsValue(runtime.JSValue)) |value| {
                return .{ .buffer = (try engine.getCopyOfBufferSourceBytes(realm, value, allocator)) orelse return error.TypeError };
            }
            return .{ .buffer = try allocator.dupe(u8, try source.asBytes()) };
        },
        // Step 2.1: a USVString, as UTF-8 (the impl's endings step follows).
        .usvstring => |text| return .{ .string = try allocator.dupe(u8, text) },
    }
}
