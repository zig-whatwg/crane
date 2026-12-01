//! Fetch "extract a body" (§5.2 BodyInit unions), for the Request and
//! Response constructors.
//!
//! The binding has already sorted a BodyInit by what the value is (WebIDL
//! §3.2.24, `conv.convertBodyInit`); this takes each kind's bytes and type:
//!
//!   ReadableStream   the stream itself is the body; no type
//!   Blob             its bytes; its type, if not empty
//!   BufferSource     a copy of its bytes; no type
//!   FormData         its multipart/form-data encoding; multipart/form-data
//!                    with the boundary
//!   URLSearchParams  its application/x-www-form-urlencoded serialization
//!   USVString        its UTF-8 encoding; text/plain;charset=UTF-8
//!
//! Every kind but a stream becomes a body of bytes here - the spec's stream
//! of them is made when script asks for it (`Response.body`), from those
//! bytes, which is the same stream: nothing can read or disturb it before.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const fetch = @import("fetch");
const blob_bytes = @import("dom").blob_bytes;
const srd = @import("dom").streams_readable;
const js = @import("dom").streams_js;
const engine = @import("engine");
const encoding = @import("encoding");
const xhr = @import("xhr");
const form_parser = @import("form_parser");
const same_object = @import("dom").same_object;
const BodyPipe = fetch.internal.BodyPipe;

pub const Error = error{ TypeError, OutOfMemory };

/// An abort's reason, held for a body that fails with it - what
/// body_pipe.Failure's opaque `reason` is when fetch() is aborted: the value
/// and its realm, released with the body's source (`release`).
pub const AbortReason = struct {
    /// Owned.
    value: js.Value,
    allocator: std.mem.Allocator,

    /// Hold `reason` (BORROWED) in `realm`; null when it cannot be held.
    pub fn create(realm: runtime.Context, reason: runtime.JSValue) ?*AbortReason {
        const held = engine.retainValue(realm, reason) catch return null;
        const self = realm.allocator.create(AbortReason) catch {
            held.release();
            return null;
        };
        self.* = .{ .value = .{ .value = held.take(), .realm = realm }, .allocator = realm.allocator };
        return self;
    }

    /// body_pipe.Failure's `release_reason`.
    pub fn release(reason: *anyopaque) void {
        const self: *AbortReason = @ptrCast(@alignCast(reason));
        js.dispose(self.value);
        self.allocator.destroy(self);
    }
};

/// A body with type: the body, and the value for Content-Type, if any.
pub const Extracted = struct {
    allocator: std.mem.Allocator,
    /// The body's bytes, for every kind but a ReadableStream. Owned until
    /// taken.
    body: ?*fetch.internal.Body = null,
    /// The ReadableStream object given as the body: the body's stream IS
    /// this object. Not owned - the caller's wrapper holds it.
    stream: ?*runtime.Instance = null,
    /// The body's type, owned, or null.
    content_type: ?[]u8 = null,

    pub fn deinit(self: *Extracted) void {
        if (self.body) |b| b.deinit();
        if (self.content_type) |t| self.allocator.free(t);
        self.* = undefined;
    }

    /// The body, which is the caller's from here.
    pub fn takeBody(self: *Extracted) ?*fetch.internal.Body {
        const b = self.body;
        self.body = null;
        return b;
    }
};

/// Install scheme fetch "blob"'s resolver: the File API's blob URL store,
/// which is the file module's, so fetch reaches it only through this.
/// fetch() and XMLHttpRequest's send() call it before they fetch; it is
/// idempotent.
pub fn installBlobURLResolver() void {
    fetch.algorithms.scheme_fetch.installBlobResolver(&resolveBlobURL);
}

/// "Obtain a blob object" for scheme fetch: the blob `url` names in `store` -
/// the request's client's Browser's blob URL store - if its entry is live
/// and `access` may obtain it (File API 8.3.2: an environment whose storage
/// key equals the entry's, or a top-level navigation or self-fetch), copied
/// - its bytes and type.
fn resolveBlobURL(store: *anyopaque, allocator: std.mem.Allocator, url: []const u8, access: fetch.algorithms.scheme_fetch.BlobAccess) error{OutOfMemory}!?fetch.algorithms.scheme_fetch.ResolvedBlob {
    const BlobURLStore = @import("file").BlobURLStore;
    const blob_url_store: *BlobURLStore = @ptrCast(@alignCast(store));
    const data = blob_url_store.resolve(url, switch (access) {
        .environment => |key| BlobURLStore.Access{ .environment = key },
        .top_level_navigation => .top_level_navigation,
        .top_level_self_fetch => .top_level_self_fetch,
    }) orelse return null;
    // The store hands out a reference of our own: a revoke on another thread
    // cannot free the data while it is materialized.
    defer data.deinit();
    const bytes = data.materialize(allocator) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        error.NotFoundError, error.NotReadableError => null,
    };
    errdefer allocator.free(bytes);
    return .{ .bytes = bytes, .content_type = try allocator.dupe(u8, data.mime_type) };
}

fn retainBlobLazy(ctx: *anyopaque) void {
    const data: *@import("file").BlobData = @ptrCast(@alignCast(ctx));
    _ = data.retain();
}

fn releaseBlobLazy(ctx: *anyopaque) void {
    const data: *@import("file").BlobData = @ptrCast(@alignCast(ctx));
    data.deinit();
}

fn readBlobLazy(ctx: *anyopaque, allocator: std.mem.Allocator) fetch.internal.Body.LazySource.ReadError![]u8 {
    const data: *@import("file").BlobData = @ptrCast(@alignCast(ctx));
    return data.materialize(allocator);
}

/// An upload's whole body, its files read as they now are
/// (dom.blob_bytes.readModeFor(.upload)).
fn readBlobLazyAsIs(ctx: *anyopaque, allocator: std.mem.Allocator) fetch.internal.Body.LazySource.ReadError![]u8 {
    const data: *@import("file").BlobData = @ptrCast(@alignCast(ctx));
    return data.readAll(allocator, .as_is);
}

/// The file.BlobData a lazy body source reads - every lazy body source is
/// one (a file-backed Blob's, or a FormData's composite) - BORROWED; null for
/// a source of another kind.
pub fn lazyBlobData(lazy: fetch.internal.Body.LazySource) ?*@import("file").BlobData {
    if (lazy.ops != &blob_lazy_ops) return null;
    return @ptrCast(@alignCast(lazy.ctx));
}

const blob_lazy_ops: fetch.internal.Body.LazySource.Ops = .{
    .retain = &retainBlobLazy,
    .release = &releaseBlobLazy,
    .read = &readBlobLazy,
    .read_as_is = &readBlobLazyAsIs,
};

fn blobLazySource(data: *@import("file").BlobData) fetch.internal.Body.LazySource {
    return .{ .ctx = data.retain(), .ops = &blob_lazy_ops };
}

/// Fetch "extract a body" from `object`, with `keepalive` (default false).
pub fn extract(allocator: std.mem.Allocator, object: typedefs.BodyInit, keepalive: bool) Error!Extracted {
    var result: Extracted = .{ .allocator = allocator };
    errdefer result.deinit();
    switch (object) {
        // ReadableStream: if keepalive is true, throw a TypeError; if object
        // is disturbed or locked, throw a TypeError. The body's stream is
        // object.
        .readable_stream => |stream| {
            if (keepalive) return error.TypeError;
            const slots = srd.streamOf(stream) orelse return error.TypeError;
            if (slots.disturbed or srd.isLocked(slots)) return error.TypeError;
            result.stream = stream;
            result.body = try fetch.internal.Body.fromSource(allocator, .none, null);
        },
        .xmlhttp_request_body_init => |inner| switch (inner) {
            // Blob: source is object, length its size, type its type if not
            // empty. File-backed Blobs stay lazy until the body is read.
            .blob => |blob| {
                if (blob_bytes.dataOf(blob)) |data| {
                    if (data.memoryBytes()) |bytes| {
                        result.body = try fetch.internal.Body.fromBytes(allocator, bytes);
                    } else {
                        const lazy = blobLazySource(data);
                        errdefer lazy.release();
                        result.body = try fetch.internal.Body.fromLazy(allocator, .{ .blob = blob }, lazy, data.size());
                    }
                } else {
                    result.body = try fetch.internal.Body.fromBytes(allocator, &.{});
                }
                var blob_type = interfaces.Blob.get_type(blob) catch return error.OutOfMemory;
                defer blob_type.deinit(blob.ctx.allocator);
                const type_bytes = blob_type.asSlice();
                if (type_bytes.len > 0) result.content_type = try allocator.dupe(u8, type_bytes);
            },
            // BufferSource: source is a copy of the bytes held by object. The
            // binding copied them (convertBodyInit); this is the copy the
            // body keeps.
            .buffer_source => |source| {
                const bytes = source.asBytes() catch &[_]u8{};
                result.body = try fetch.internal.Body.fromBytes(allocator, bytes);
            },
            // FormData: its multipart/form-data encoding, and that type with
            // the boundary the encoding used.
            .form_data => |form| {
                result = try extractFormData(allocator, form, encoding.UTF_8);
            },
            // URLSearchParams: the application/x-www-form-urlencoded
            // serializer over its list.
            .urlsearch_params => |params| {
                const serialized = interfaces.URLSearchParams.serialize(params) catch return error.OutOfMemory;
                defer if (serialized.len > 0) params.ctx.allocator.free(serialized);
                result.body = try fetch.internal.Body.fromBytes(allocator, serialized);
                result.content_type = try allocator.dupe(u8, "application/x-www-form-urlencoded;charset=UTF-8");
            },
            // Scalar value string: its UTF-8 encoding.
            .usvstring => |text| {
                result.body = try fetch.internal.Body.fromBytes(allocator, text);
                result.content_type = try allocator.dupe(u8, "text/plain;charset=UTF-8");
            },
        },
    }
    return result;
}

/// HTML multipart form submission carries its selected encoding. Fetch's
/// BodyInit extraction calls this with UTF-8; file bytes are never transcoded.
/// When any entry is file-backed, returns a lazy Body so files are read only
/// when the body is consumed or transmitted.
pub fn extractFormData(allocator: std.mem.Allocator, form: *runtime.Instance, enc: *const encoding.Encoding) Error!Extracted {
    var result: Extracted = .{ .allocator = allocator };
    errdefer result.deinit();
    const boundary = multipartBoundary();
    if (formHasFileBackedEntry(form)) {
        const lazy_form = try encodeMultipartLazy(allocator, form, &boundary, enc);
        errdefer lazy_form.source.release();
        result.body = try fetch.internal.Body.fromLazy(allocator, .{ .form_data = form }, lazy_form.source, lazy_form.total_size);
    } else {
        const encoded = try encodeMultipart(allocator, form, &boundary, enc);
        defer allocator.free(encoded);
        result.body = try fetch.internal.Body.fromBytes(allocator, encoded);
    }
    result.content_type = try std.fmt.allocPrint(allocator, "multipart/form-data; boundary={s}", .{&boundary});
    return result;
}

// =============================================================================
// The Body mixin (§5.3), for Request and Response
// =============================================================================

pub const Method = enum { array_buffer, blob, bytes, form_data, json, text };

/// What the Body mixin's steps need of a Request or Response object.
///
/// A body is bytes, or a pipe the network fills (a response fetch() made),
/// or a ReadableStream script gave it; its stream - Fetch's "body's
/// stream" - is made when script first asks (`bodyStream`), from the pipe
/// or the bytes, since nothing can read or disturb it before. From then on
/// everything goes through the stream.
pub const Owner = struct {
    instance: *runtime.Instance,
    /// This object's body's stream, once made: the [SameObject] `body`
    /// (the generated state's `body`).
    stream: *?*runtime.Instance,
    /// Keeps that stream's wrapper for as long as this object's - an edge
    /// (same_object.Traced): `stream` is a pointer V8 cannot see.
    pin: *same_object.Traced,
    /// This object's body; null for a null body.
    body: ?*fetch.internal.Body,
    kind: *const Kind,

    pub const Kind = struct {
        /// The Owner of `instance`, asked again when a read finishes.
        of: *const fn (instance: *runtime.Instance) ?Owner,
        /// blob()'s and formData()'s steps on the body's `bytes`, the ones
        /// that need the object: the Blob of its MIME type, or the FormData
        /// its Content-Type says how to parse - error.TypeError when that
        /// fails, or no type says how. A new platform object of the object's
        /// relevant realm.
        package: *const fn (instance: *runtime.Instance, method: Method, bytes: []const u8) anyerror!*runtime.Instance,
        /// A reason consuming the body rejects with before anything else
        /// is looked at, owned - a Response's followed signal's abort
        /// reason.
        rejection: ?*const fn (instance: *runtime.Instance, realm: js.Realm) ?js.Value = null,
        /// Told of a stream just made for the body.
        made: ?*const fn (instance: *runtime.Instance, stream: *runtime.Instance) void = null,
    };
};

/// The `body` getter: this's body's stream, or null for a null body.
///
/// A body still arriving streams from its pipe; a body that is bytes becomes
/// a stream of them - a pipe that has already ended. Either way the stream
/// takes the bytes over.
pub fn bodyStream(o: Owner) !?*runtime.Instance {
    return bodyStreamReading(o, blob_bytes.readModeFor(.blob_read));
}

/// The body's stream, for fetch() to send (Request's bodyStreamToSend): a
/// body made from a file-backed Blob reads its file as it now is
/// (dom.blob_bytes.readModeFor(.upload), the user's ruling blobsrc2-9). A
/// stream script already made keeps the way it was made.
pub fn uploadBodyStream(o: Owner) !?*runtime.Instance {
    return bodyStreamReading(o, blob_bytes.readModeFor(.upload));
}

fn bodyStreamReading(o: Owner, mode: blob_bytes.ReadMode) !?*runtime.Instance {
    if (o.stream.*) |stream| return stream;
    const body = o.body orelse return null;
    const stream = if (body.lazy) |lazy| blk: {
        break :blk try LazyStream.create(o.instance.ctx, lazy, mode);
    } else blk: {
        const pipe = if (body.pipe) |p| p else pipe_blk: {
            const source = try fetch.internal.PipeSource.create(body.allocator);
            const p = source.branch() catch |err| {
                source.finish();
                return err;
            };
            source.push(body.data.items);
            source.finish();
            break :pipe_blk p;
        };
        body.pipe = null;
        break :blk try PipeStream.create(o.instance.ctx, pipe);
    };

    // The edge first (lane traceerr1): a body that named a stream it does
    // not keep would read it after a collection freed it.
    try o.pin.hold(o.instance, stream);
    o.stream.* = stream;
    if (o.kind.made) |made| made(o.instance, stream);
    return stream;
}

/// Fetch §5.3 textStream(), steps 2–6, after the caller's unusable check.
pub fn textStream(o: Owner) !*runtime.Instance {
    // 2–3. A body's stream, or a fresh, closed default stream for null.
    const stream = (try bodyStream(o)) orelse {
        // Streams §9.1 "set up": absent algorithms return undefined from
        // start, resolved promises from pull/cancel, and a size of one.
        const Empty = struct {
            fn start(_: ?*anyopaque, realm: js.Realm, _: *runtime.Instance) js.Error!js.Completion {
                return .{ .normal = try realm.undefinedValue() };
            }
            fn pull(_: ?*anyopaque, realm: js.Realm, _: *runtime.Instance) js.Error!js.Value {
                return realm.promiseResolvedWithUndefined();
            }
            fn cancel(_: ?*anyopaque, realm: js.Realm, _: *runtime.Instance, _: js.Value) js.Error!js.Value {
                return realm.promiseResolvedWithUndefined();
            }
            fn deinit(_: ?*anyopaque, _: std.mem.Allocator) void {}

            const vtable: srd.Source.VTable = .{ .start = start, .pull = pull, .cancel = cancel, .deinit = deinit };
        };
        const realm = try js.Realm.of(o.instance);
        // 2.1–2.2. Set up in this's relevant realm.
        const empty = try srd.createReadableStream(realm, o.instance.ctx, .{ .ctx = null, .vtable = &Empty.vtable }, 1, .one);
        // 2.3–2.4. Streams "close" clears controller algorithms too. It
        // leaves the stream undisturbed, unlike cancelling it.
        srd.defaultControllerClose(realm, srd.streamOf(empty).?.controller.?);
        return empty;
    };
    // 4–6. UTF-8 regardless of Content-Type or charset, in the owner realm.
    return @import("dom").text_stream.decode(o.instance.ctx, stream);
}

/// The `bodyUsed` getter: this's body is non-null and its stream is
/// disturbed. A body whose stream was never made cannot have been.
pub fn bodyUsed(o: Owner) bool {
    const stream = o.stream.* orelse return false;
    const slots = srd.streamOf(stream) orelse return false;
    return slots.disturbed;
}

/// "Unusable": this's body is non-null and its stream is disturbed or
/// locked.
pub fn isUnusable(o: Owner) bool {
    const stream = o.stream.* orelse return false;
    const slots = srd.streamOf(stream) orelse return false;
    return slots.disturbed or srd.isLocked(slots);
}

/// "Clone a body", for `clone` - which has cloned the body itself (a pipe
/// still arriving is teed there): a stream already made is teed too, this
/// body reading the first branch and the clone the second.
pub fn cloneStream(o: Owner, clone: Owner) !void {
    const stream = o.stream.* orelse return;
    const realm = try js.Realm.of(o.instance);
    // Fetch "clone a body" calls Streams' external-spec tee wrapper,
    // which passes cloneForBranch2 = true (unlike ReadableStream.tee()).
    const branches = try srd.tee(realm, stream, true);
    // Each edge before its pointer (lane traceerr1).
    try o.pin.hold(o.instance, branches[0]);
    o.stream.* = branches[0];
    try clone.pin.hold(clone.instance, branches[1]);
    clone.stream.* = branches[1];
}

/// Streams "create a proxy" for `input`'s body, as `target`'s body's
/// stream (the Request constructor's step 41.2). The proxy is `input`'s
/// stream piped through an identity transform, so from here `input`'s body
/// is locked, and disturbed (ReadableStreamPipeTo step 11 disturbs the
/// source at once). A tee stands in for the pipe: the first branch is
/// `target`'s stream, the second is cancelled - nobody reads it - and the
/// source is marked disturbed as the pipe would.
pub fn proxyInto(input: Owner, target: Owner) !void {
    const input_body = input.body orelse return;
    const stream = (try bodyStream(input)) orelse return;
    const realm = try js.Realm.of(input.instance);
    if (input_body.source != .none) {
        // A body of bytes: `target` has its own copy of them (the request
        // copy carried them), so nothing need flow through a pipe. `input`'s
        // stream is locked and disturbed, as piping it would leave it.
        // The stream keeps its reader (a traced edge), and `input` its stream.
        _ = try srd.acquireDefaultReader(realm, stream);
        if (srd.streamOf(stream)) |slots| slots.disturbed = true;
        return;
    }
    const branches = try srd.tee(realm, stream, false);
    if (srd.streamOf(stream)) |slots| slots.disturbed = true;
    // The edge before the pointer (lane traceerr1).
    try target.pin.hold(target.instance, branches[0]);
    target.stream.* = branches[0];
    const reason = try realm.undefinedValue();
    defer js.dispose(reason);
    const cancelled = srd.cancel(realm, branches[1], reason) catch return;
    js.dispose(cancelled);
}

/// Read every byte of a request body's stream, for fetch() to send them:
/// Fetch's "transmit request body" reads the stream chunk by chunk, and
/// each chunk must be a Uint8Array.
///
/// Deviation: HTTP-network fetch would stream the bytes onto the wire as
/// they are read; here they are all read first and sent as one body, since
/// the network layer takes a body of bytes.
///
/// Every chunk is read from the last one's chunk steps (Streams "read
/// loop"), so a pending read is the only state: the stream's teardown drops
/// it (`drop`), which ends this too.
pub const ReadAll = struct {
    allocator: std.mem.Allocator,
    realm: js.Realm,
    reader: *runtime.Instance,
    /// The reader - and through its edge the stream - until the read ends:
    /// fetch() reads a request's body after script may have dropped every
    /// reference to it.
    reader_hold: js.Hold,
    bytes: std.ArrayListUnmanaged(u8) = .empty,
    context: *anyopaque,
    done: *const fn (context: *anyopaque, bytes: []const u8) void,
    /// The read failed - an errored stream, a chunk that is not a
    /// Uint8Array - or was dropped (the realm went). `e` is borrowed, null
    /// for a drop.
    failed: *const fn (context: *anyopaque, e: ?js.Value) void,
    /// `cancel` ran: nothing is reported, and this ends at the next step.
    cancelled: bool = false,

    const vtable = srd.ReadRequest.VTable{ .chunk = chunk, .close = close, .err = fail, .drop = drop };

    /// Acquire a reader for `stream`, to read it all from `begin` - kept
    /// apart so the caller can hold the pointer before a stream that has
    /// every chunk already reports, and frees this, inside the first read.
    pub fn start(
        allocator: std.mem.Allocator,
        realm: js.Realm,
        stream: *runtime.Instance,
        context: *anyopaque,
        done: *const fn (context: *anyopaque, bytes: []const u8) void,
        failed: *const fn (context: *anyopaque, e: ?js.Value) void,
    ) !*ReadAll {
        const reader = try srd.acquireDefaultReader(realm, stream);
        const reader_hold = try js.Hold.take(reader);
        const self = allocator.create(ReadAll) catch |err| {
            reader_hold.give();
            return err;
        };
        self.* = .{ .allocator = allocator, .realm = realm, .reader = reader, .reader_hold = reader_hold, .context = context, .done = done, .failed = failed };
        return self;
    }

    /// Start reading. `done` or `failed` may run before this returns.
    pub fn begin(self: *ReadAll) void {
        self.readNext();
    }

    /// Cancel the stream with `reason` - fetch()'s abort steps' "cancel
    /// request's body with error" - through the reader that holds it.
    /// Nothing more is reported; this frees itself.
    pub fn cancel(self: *ReadAll, reason: js.Value) void {
        self.cancelled = true;
        const realm = self.realm;
        const reader = srd.readerOf(self.reader) orelse return;
        // The pending read's close steps run inside, and free this.
        const promise = srd.readerGenericCancel(realm, reader, reason) catch return;
        js.dispose(promise);
    }

    fn readNext(self: *ReadAll) void {
        const reader = srd.readerOf(self.reader) orelse return self.fail2(null);
        srd.defaultReaderRead(self.realm, reader, .{ .ctx = self, .vtable = &vtable });
    }

    fn chunk(ctx: *anyopaque, realm: js.Realm, value: js.Value) void {
        const self: *ReadAll = @ptrCast(@alignCast(ctx));
        if (self.cancelled) return self.destroy();
        const info = js.describeView(value) orelse return self.typeError(realm);
        if (info.kind != .uint8) return self.typeError(realm);
        const buffer = js.viewBuffer(value) catch return self.typeError(realm);
        defer js.dispose(buffer);
        const all = js.bufferBytes(buffer) orelse return self.typeError(realm);
        self.bytes.appendSlice(self.allocator, all[info.byte_offset..][0..info.byte_length]) catch return self.fail2(null);
        self.readNext();
    }

    fn close(ctx: *anyopaque, realm: js.Realm) void {
        _ = realm;
        const self: *ReadAll = @ptrCast(@alignCast(ctx));
        if (!self.cancelled) self.done(self.context, self.bytes.items);
        self.destroy();
    }

    fn fail(ctx: *anyopaque, realm: js.Realm, e: js.Value) void {
        _ = realm;
        const self: *ReadAll = @ptrCast(@alignCast(ctx));
        self.fail2(e);
    }

    fn drop(ctx: *anyopaque) void {
        const self: *ReadAll = @ptrCast(@alignCast(ctx));
        self.fail2(null);
    }

    /// A chunk that is not a Uint8Array: the fetch fails, and the stream is
    /// cancelled with the TypeError - nothing will read it again, and a pipe
    /// feeding it (pipeThrough) must hear so, or it waits forever.
    fn typeError(self: *ReadAll, realm: js.Realm) void {
        const e = realm.typeError("a request body chunk is not a Uint8Array") catch return self.fail2(null);
        defer js.dispose(e);
        if (!self.cancelled) self.failed(self.context, e);
        self.cancelled = true;
        if (srd.readerOf(self.reader)) |reader| {
            if (srd.readerGenericCancel(realm, reader, e)) |promise| js.dispose(promise) else |_| {}
        }
        self.destroy();
    }

    fn fail2(self: *ReadAll, e: ?js.Value) void {
        if (!self.cancelled) self.failed(self.context, e);
        self.destroy();
    }

    fn destroy(self: *ReadAll) void {
        const hold = self.reader_hold;
        self.bytes.deinit(self.allocator);
        self.allocator.destroy(self);
        hold.give();
    }
};

/// fetch()'s request body read from its ReadableStream as it comes, into a
/// pipe the request's body reads (Fetch "transmit request body": each chunk
/// read is a Uint8Array, and goes on as it is read) - for a request a
/// service worker is asked to handle, whose fetch event sees the body as a
/// stream while the page still writes it (HTTP fetch step 3.2 tees it:
/// service_worker_fetch.Upload). ReadAll reads one whole first, for a request
/// sent straight to the network.
///
/// The pipe's source has this as its producer: when its last reader goes -
/// the request's own branch (HTTP fetch step 3.5.4 cancels it once the
/// worker responds) and the worker's - the stream is cancelled, with
/// undefined, in a task of the realm (`sourceGone`): a tee's source is
/// cancelled when both its branches are, and the branches' reasons - one of
/// them a value of the worker's realm - do not cross threads. Fetch's abort
/// steps cancel it with their reason (`cancel`).
pub const UploadPump = struct {
    allocator: std.mem.Allocator,
    realm: js.Realm,
    reader: *runtime.Instance,
    /// The reader - and through its edge the stream - until this ends:
    /// fetch() reads a request's body after script may have dropped every
    /// reference to it.
    reader_hold: js.Hold,
    /// The pipe's source, while it has a reader and the body has not ended.
    source: ?*fetch.internal.PipeSource,
    /// Told when this is gone; null once its owner let go (`cancel`).
    owner: ?Listener,
    /// The read loop is over: closed, errored, dropped, or stopped once
    /// nobody read the pipe.
    read_over: bool = false,
    /// The task that cancels the stream is queued (`sourceGone`).
    task_queued: bool = false,

    pub const Listener = struct {
        context: *anyopaque,
        ended: *const fn (context: *anyopaque) void,
    };

    pub const Started = struct {
        pump: *UploadPump,
        /// The request body's reader end. OWNED by the caller.
        pipe: *BodyPipe,
    };

    const vtable = srd.ReadRequest.VTable{ .chunk = chunk, .close = close, .err = fail, .drop = drop };

    /// Acquire a reader for `stream` and make the pipe its chunks go into;
    /// reading starts at `begin`, once the caller holds both.
    pub fn start(allocator: std.mem.Allocator, realm: js.Realm, stream: *runtime.Instance, owner: Listener) !Started {
        const reader = try srd.acquireDefaultReader(realm, stream);
        const reader_hold = try js.Hold.take(reader);
        errdefer reader_hold.give();
        const self = try allocator.create(UploadPump);
        errdefer allocator.destroy(self);
        const source = try fetch.internal.PipeSource.create(allocator);
        const pipe = source.branch() catch |err| {
            source.fail(.{ .kind = .network });
            return err;
        };
        // No pause: the stream is read as fast as it gives chunks, as
        // ReadAll reads it.
        source.producer = .{ .context = self, .cancel = sourceGone };
        self.* = .{ .allocator = allocator, .realm = realm, .reader = reader, .reader_hold = reader_hold, .source = source, .owner = owner };
        return .{ .pump = self, .pipe = pipe };
    }

    /// Start reading. The body may end before this returns.
    pub fn begin(self: *UploadPump) void {
        self.readNext();
    }

    /// Fetch's abort steps: "cancel request's body with error" - the stream
    /// is cancelled with `reason` now, through the reader that holds it, and
    /// the pipe's readers see the body fail. The owner hears nothing more.
    pub fn cancel(self: *UploadPump, reason: js.Value) void {
        self.owner = null;
        self.dropSource(.aborted);
        if (self.read_over) return;
        const reader = srd.readerOf(self.reader) orelse return;
        // The pending read's close steps run inside, and end this.
        const promise = srd.readerGenericCancel(self.realm, reader, reason) catch return;
        js.dispose(promise);
    }

    fn dropSource(self: *UploadPump, kind: fetch.internal.body_pipe.Failure.Kind) void {
        const source = self.source orelse return;
        self.source = null;
        source.fail(.{ .kind = kind });
    }

    fn readNext(self: *UploadPump) void {
        const reader = srd.readerOf(self.reader) orelse {
            self.dropSource(.network);
            return self.endRead();
        };
        srd.defaultReaderRead(self.realm, reader, .{ .ctx = self, .vtable = &vtable });
    }

    fn chunk(ctx: *anyopaque, realm: js.Realm, value: js.Value) void {
        const self: *UploadPump = @ptrCast(@alignCast(ctx));
        // Nobody reads the pipe any more: no further read; the queued task
        // cancels the stream.
        const source = self.source orelse return self.endRead();
        const info = js.describeView(value) orelse return self.typeError(realm);
        if (info.kind != .uint8) return self.typeError(realm);
        const buffer = js.viewBuffer(value) catch return self.typeError(realm);
        defer js.dispose(buffer);
        const all = js.bufferBytes(buffer) orelse return self.typeError(realm);
        source.push(all[info.byte_offset..][0..info.byte_length]);
        self.readNext();
    }

    fn close(ctx: *anyopaque, realm: js.Realm) void {
        _ = realm;
        const self: *UploadPump = @ptrCast(@alignCast(ctx));
        if (self.source) |source| {
            self.source = null;
            source.finish();
        }
        self.endRead();
    }

    fn fail(ctx: *anyopaque, realm: js.Realm, e: js.Value) void {
        _ = realm;
        _ = e;
        const self: *UploadPump = @ptrCast(@alignCast(ctx));
        self.dropSource(.network);
        self.endRead();
    }

    fn drop(ctx: *anyopaque) void {
        const self: *UploadPump = @ptrCast(@alignCast(ctx));
        self.dropSource(.network);
        self.endRead();
    }

    /// A chunk that is not a Uint8Array: the body fails, and the stream is
    /// cancelled with the TypeError - nothing will read it again (ReadAll's
    /// typeError).
    fn typeError(self: *UploadPump, realm: js.Realm) void {
        self.dropSource(.network);
        if (realm.typeError("a request body chunk is not a Uint8Array")) |e| {
            defer js.dispose(e);
            if (srd.readerOf(self.reader)) |reader| {
                if (srd.readerGenericCancel(realm, reader, e)) |promise| js.dispose(promise) else |_| {}
            }
        } else |_| {}
        self.endRead();
    }

    fn endRead(self: *UploadPump) void {
        if (self.read_over) return;
        self.read_over = true;
        if (!self.task_queued) self.destroy();
    }

    /// The pipe's source has no reader left (its producer's cancel): the
    /// stream is cancelled from a task of its realm - this runs inside fetch
    /// and the network step, where no script may run.
    fn sourceGone(context: *anyopaque) void {
        const self: *UploadPump = @ptrCast(@alignCast(context));
        self.source = null;
        if (self.task_queued) return;
        const ctx = self.realm.ctx;
        if (ctx.getOptionalEventLoop()) |loop| {
            self.task_queued = true;
            const window: ?*runtime.Instance = if (ctx.isWindow()) blk: {
                const record = ctx.getRealm() orelse break :blk null;
                break :blk @ptrCast(@alignCast(record.global_object orelse break :blk null));
            } else null;
            loop.queueTask(.{
                .callback = cancelTask,
                .context = self,
                .drop = cancelTaskDropped,
                .document = window,
                .document_generation = if (window) |w| runtime.SlabAllocator.generationOf(w) else 0,
                .source = .internal,
            });
            return;
        }
        // A bare realm with no loop (a unit test's): in its turn now.
        self.task_queued = true;
        cancelTask(self);
    }

    fn cancelTask(context: ?*anyopaque) void {
        const self: *UploadPump = @ptrCast(@alignCast(context.?));
        engine.runTaskInRealm(self.realm.ctx, cancelSteps, self) catch {};
        self.task_queued = false;
        self.read_over = true;
        self.destroy();
    }

    /// "Cancel request's body with undefined", in the realm: a pending read
    /// ends with it (its close steps), and the stream's cancel algorithm
    /// runs.
    fn cancelSteps(data: ?*anyopaque) void {
        const self: *UploadPump = @ptrCast(@alignCast(data.?));
        const reader = srd.readerOf(self.reader) orelse return;
        const reason = self.realm.undefinedValue() catch return;
        defer js.dispose(reason);
        const promise = srd.readerGenericCancel(self.realm, reader, reason) catch return;
        js.dispose(promise);
    }

    /// The loop is going: the task never runs, and its stream is torn down
    /// with it.
    fn cancelTaskDropped(context: ?*anyopaque) void {
        const self: *UploadPump = @ptrCast(@alignCast(context.?));
        self.task_queued = false;
        if (self.read_over) self.destroy();
    }

    fn destroy(self: *UploadPump) void {
        const owner = self.owner;
        const hold = self.reader_hold;
        self.allocator.destroy(self);
        hold.give();
        if (owner) |o| o.ended(o.context);
    }
};

/// Cancel `stream` with `reason` if it is readable and nobody holds it -
/// fetch()'s "abort the fetch() call" step 2, "cancel request's body with
/// error", before anything reads it.
pub fn cancelStream(realm: js.Realm, stream: *runtime.Instance, reason: js.Value) void {
    const slots = srd.streamOf(stream) orelse return;
    if (slots.state != .readable or srd.isLocked(slots)) return;
    const promise = srd.cancel(realm, stream, reason) catch return;
    js.dispose(promise);
}

/// Fetch "consume body": step 1's unusable check, then "fully read body" - a
/// reader takes every chunk - and the method's own steps on the bytes
/// (`settleWithBytes`).
pub fn consume(o: Owner, method: Method) anyerror!runtime.JSValue {
    const instance = o.instance;
    const realm = try js.Realm.of(instance);
    const deferred = try js.Deferred.init(realm);
    var deferred_taken = false;
    errdefer if (!deferred_taken) deferred.deinit();

    if (o.kind.rejection) |rejection| {
        if (rejection(instance, realm)) |reason| {
            defer js.dispose(reason);
            deferred.reject(realm, reason);
            deferred_taken = true;
            return finishReturn(deferred);
        }
    }

    // Step 1: If object is unusable, return a promise rejected with a
    // TypeError.
    if (isUnusable(o)) {
        const e = try realm.typeError("Body is unusable: it has been read or is locked");
        defer js.dispose(e);
        deferred.reject(realm, e);
        deferred_taken = true;
        return finishReturn(deferred);
    }

    const stream = (try bodyStream(o)) orelse {
        // Step 5: a null body reads as no bytes.
        try settleWithBytes(instance, o.kind, method, &.{}, realm, deferred);
        deferred_taken = true;
        return finishReturn(deferred);
    };
    // The read keeps the object (`keep`), the object its body's stream (its
    // traced `pin`), and the stream its reader (a traced edge): the reader
    // lives until the read ends.
    const reader = try srd.acquireDefaultReader(realm, stream);

    const read = try instance.ctx.allocator.create(FullRead);
    deferred_taken = true;
    read.* = .{
        .allocator = instance.ctx.allocator,
        .instance = instance,
        .method = method,
        .kind = o.kind,
        .realm = realm,
        .deferred = deferred,
        .reader = reader,
    };
    // The object is what the method's own steps read - its headers, for a
    // blob's type - so it lives until they have run.
    read.keep.hold(instance) catch |err| {
        read.destroy();
        return err;
    };
    // Taken first: a stream already closed settles, and frees, the read
    // before readNext returns.
    const promise = js.clone(deferred.promise) catch |err| {
        read.destroy();
        return err;
    };
    // The method's result is script's to keep; the read only settles it. Its
    // own hold on the promise was a root a read that never finishes - its
    // document destroyed mid-body - kept for the Browser's life, and its
    // realm with it (Deferred.handOver).
    read.deferred.handOver();
    read.readNext();
    return js.toReturnOwned(promise);
}

/// The promise of a Deferred settled already, as the method's return value:
/// ours to hand over, and its resolver let go.
fn finishReturn(deferred: js.Deferred) js.Error!runtime.JSValue {
    defer deferred.deinit();
    return js.toReturnOwned(try js.clone(deferred.promise));
}

/// Consume body step 5's successSteps on `bytes`, the whole of the body:
/// resolve the promise with the method's convertBytesToJSValue of them -
/// or, when that throws, errorSteps: reject it with the exception.
fn settleWithBytes(instance: *runtime.Instance, kind: *const Owner.Kind, method: Method, bytes: []const u8, realm: js.Realm, deferred: js.Deferred) !void {
    // The steps make their value - an ArrayBuffer, a Blob - in this's
    // relevant realm, which is not always the caller's (a method borrowed
    // from another window). A stream that has already ended reads to its
    // end inside the method call, before any microtask would enter it.
    var run: MethodSteps = .{ .instance = instance, .kind = kind, .method = method, .bytes = bytes, .realm = realm, .deferred = deferred };
    engine.runInRealm(instance.ctx, MethodSteps.steps, &run) catch {
        // The realm could not be entered (none behind it, or no handle
        // left): the steps still settle the promise, from the current realm -
        // the value lands in the wrong realm only for a method borrowed from
        // another window, which is better than a promise never settled.
        MethodSteps.steps(&run);
    };
}

/// successSteps, or errorSteps, and the settling of the promise, run in the
/// object's realm.
const MethodSteps = struct {
    instance: *runtime.Instance,
    kind: *const Owner.Kind,
    method: Method,
    bytes: []const u8,
    realm: js.Realm,
    deferred: js.Deferred,

    fn steps(data: ?*anyopaque) void {
        const self: *MethodSteps = @ptrCast(@alignCast(data.?));
        const realm = self.realm;
        var package: Package = .{ .instance = self.instance, .kind = self.kind, .method = self.method, .bytes = self.bytes };
        const thrown = engine.completionOf(realm.ctx, Package.steps, &package) catch |err| {
            // The engine failed, not the steps: the promise still settles.
            if (package.value) |value| value.release();
            const e = realm.typeError(@errorName(err)) catch return;
            defer js.dispose(e);
            self.deferred.reject(realm, e);
            return;
        };
        if (thrown) |exception| {
            // errorSteps: reject promise with the exception.
            defer exception.release();
            self.deferred.reject(realm, .{ .value = exception.value, .realm = realm.ctx });
            return;
        }
        // successSteps: resolve promise with the value.
        const value = package.value orelse return self.deferred.resolveUndefined(realm);
        defer value.release();
        self.deferred.resolve(realm, .{ .value = value.value, .realm = realm.ctx });
    }
};

/// Each method's convertBytesToJSValue, on the body's `bytes`, in the
/// object's relevant realm: the value (OWNED), or a thrown exception.
const Package = struct {
    instance: *runtime.Instance,
    kind: *const Owner.Kind,
    method: Method,
    bytes: []const u8,
    /// The value, OWNED, once made.
    value: ?engine.Owned = null,

    fn steps(data: ?*anyopaque) engine.Error!void {
        const self: *Package = @ptrCast(@alignCast(data.?));
        const realm = self.instance.ctx;
        self.value = switch (self.method) {
            // arrayBuffer(): "creating an ArrayBuffer from bytes in this's
            // relevant realm".
            .array_buffer => try engine.createArrayBuffer(realm, self.bytes),
            // bytes(): "creating a Uint8Array from bytes in this's relevant
            // realm".
            .bytes => blk: {
                const buffer = try engine.createArrayBuffer(realm, self.bytes);
                defer buffer.release();
                break :blk try engine.createArrayBufferView(realm, .uint8_array, buffer.value, 0, self.bytes.len);
            },
            // json(): "parse JSON from bytes" - a SyntaxError is thrown.
            .json => try engine.parseJsonToValue(realm, self.bytes),
            // text(): "UTF-8 decode".
            .text => blk: {
                const text = try utf8Decode(realm.allocator, self.bytes);
                defer realm.allocator.free(text);
                break :blk try engine.retainValue(realm, runtime.JSValue.fromStringRef(text));
            },
            // blob() and formData(): the object's own.
            .blob, .form_data => blk: {
                const object = self.kind.package(self.instance, self.method, self.bytes) catch |err| return switch (err) {
                    // formData()'s "throw a TypeError".
                    error.TypeError => error.TypeError,
                    error.OutOfMemory => error.OutOfMemory,
                    else => error.OperationFailed,
                };
                break :blk try engine.retainValue(realm, .{ .instance = object });
            },
        };
    }
};

/// formData()'s parse of `bytes` by the object's Content-Type:
/// multipart/form-data with its parsed boundary, or
/// application/x-www-form-urlencoded. `mime_type` is borrowed from Fetch's
/// "get the MIME type" result. OWNED result; unsupported/missing types and
/// malformed multipart bodies throw TypeError, including an empty body.
///
/// Spec: https://fetch.spec.whatwg.org/#dom-body-formdata
/// wpt.fyi cc74d2669f: request-consume-empty.any.html and
/// response-consume-empty.any.html each pass 13/14 in Chrome/Firefox/Safari;
/// all three formData empty-body cases pass in all three browsers.
/// https://wpt.fyi/results/fetch/api/response/response-consume-empty.any.html?sha=cc74d2669f
pub fn parseFormData(allocator: std.mem.Allocator, mime_type: ?*const @import("mimesniff").MimeType, bytes: []const u8) !*xhr.form_data.FormData {
    // Body formData steps 1-3: dispatch on the extracted MIME essence.
    const mime = mime_type orelse return error.TypeError;
    const essence = try fetch.internal.mime.essenceBytes(allocator, mime.*);
    defer allocator.free(essence);
    const multipart = std.mem.eql(u8, essence, "multipart/form-data");
    if (!multipart and !std.mem.eql(u8, essence, "application/x-www-form-urlencoded")) return error.TypeError;

    const form_data = try xhr.form_data.FormData.init(allocator);
    errdefer form_data.deinit();
    if (multipart) {
        // Step 2, multipart branch: MIME parsing keeps the first boundary,
        // removes HTTP quoted-string escapes and preserves its case.
        const index = fetch.internal.mime.parameterIndex(mime.*, "boundary") orelse return error.TypeError;
        const boundary = try @import("infra").bytes.isomorphicEncode(allocator, mime.parameters.entries.items()[index].value);
        defer allocator.free(boundary);
        // RFC 2046 section 5.1.1 requires a nonempty boundary. MIME parsing
        // accepts an empty quoted parameter, but it is not a delimiter.
        // Blink Body::formData likewise rejects before starting its loader:
        // https://github.com/chromium/chromium/blob/main/third_party/blink/renderer/core/fetch/body.cc
        if (boundary.len == 0) return error.TypeError;
        const entries = xhr.multipart_parser.parseMultipartFormData(allocator, bytes, boundary) catch return error.TypeError;
        defer {
            for (entries) |*entry| entry.deinit(allocator);
            allocator.free(entries);
        }
        for (entries) |entry| switch (entry.value) {
            .string => |text| try form_data.appendString(entry.name, text),
            .file => |f| try form_data.appendFile(entry.name, f, entry.filename),
            .blob_instance => |ptr| try form_data.appendBlobInstance(entry.name, ptr, entry.filename),
        };
        return form_data;
    }
    const tuples = form_parser.parse(allocator, bytes) catch return error.TypeError;
    defer {
        for (tuples) |tuple| tuple.deinit(allocator);
        allocator.free(tuples);
    }
    for (tuples) |tuple| try form_data.appendString(tuple.name, tuple.value);
    return form_data;
}

/// Encoding "UTF-8 decode" of `bytes` - a leading BOM stripped, each invalid
/// sequence U+FFFD - held as UTF-8, as the engine takes a string. OWNED.
fn utf8Decode(allocator: std.mem.Allocator, bytes: []const u8) error{OutOfMemory}![]u8 {
    const code_units = encoding.utf8Decode(allocator, bytes) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        // Only the fatal error mode reports one.
        error.InvalidUtf8Sequence => unreachable,
    };
    defer allocator.free(code_units);
    // A decoder's output is scalar values: no surrogate is unpaired.
    return std.unicode.utf16LeToUtf8Alloc(allocator, code_units) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => unreachable,
    };
}

/// Fetch "fully read body" through the body's stream: read every chunk,
/// then run the method's steps. Streams "read-loop": each chunk step reads
/// again - from a microtask, so a queue of many chunks is not a deep stack.
const FullRead = struct {
    allocator: std.mem.Allocator,
    instance: *runtime.Instance,
    method: Method,
    kind: *const Owner.Kind,
    realm: js.Realm,
    deferred: js.Deferred,
    reader: *runtime.Instance,
    bytes: std.ArrayListUnmanaged(u8) = .empty,
    keep: same_object.Pin = .{},

    const vtable = srd.ReadRequest.VTable{ .chunk = chunk, .close = close, .err = fail, .drop = drop };

    fn readNext(self: *FullRead) void {
        const reader = srd.readerOf(self.reader) orelse return self.finishWithTypeError("the body's reader is gone");
        srd.defaultReaderRead(self.realm, reader, .{ .ctx = self, .vtable = &vtable });
    }

    fn chunk(ctx: *anyopaque, realm: js.Realm, value: js.Value) void {
        const self: *FullRead = @ptrCast(@alignCast(ctx));
        _ = realm;
        // "If chunk is not a Uint8Array object, reject with a TypeError."
        const info = js.describeView(value) orelse return self.finishWithTypeError("a body chunk is not a Uint8Array");
        if (info.kind != .uint8) return self.finishWithTypeError("a body chunk is not a Uint8Array");
        const buffer = js.viewBuffer(value) catch return self.finishWithTypeError("a body chunk has no buffer");
        defer js.dispose(buffer);
        const all = js.bufferBytes(buffer) orelse return self.finishWithTypeError("a body chunk's buffer is detached");
        self.bytes.appendSlice(self.allocator, all[info.byte_offset..][0..info.byte_length]) catch return self.finishWithTypeError("out of memory");
        // The next read, from a microtask - one whose dropped end frees the
        // read when it never runs (js.queueMicrotask): the agent's queue
        // discarded by a terminated checkpoint, or the realm's end. Without
        // it the read, its Deferred and its bytes leaked (lane leaks1: the
        // WPT runner's three empty-stack reports).
        js.queueMicrotask(self.realm, FullRead, self, readNext, destroy);
    }

    fn close(ctx: *anyopaque, realm: js.Realm) void {
        const self: *FullRead = @ptrCast(@alignCast(ctx));
        settleWithBytes(self.instance, self.kind, self.method, self.bytes.items, realm, self.deferred) catch {};
        self.destroy();
    }

    fn fail(ctx: *anyopaque, realm: js.Realm, e: js.Value) void {
        const self: *FullRead = @ptrCast(@alignCast(ctx));
        self.deferred.reject(realm, e);
        self.destroy();
    }

    fn drop(ctx: *anyopaque) void {
        const self: *FullRead = @ptrCast(@alignCast(ctx));
        self.destroy();
    }

    fn finishWithTypeError(self: *FullRead, message: []const u8) void {
        const e = self.realm.typeError(message) catch return self.destroy();
        defer js.dispose(e);
        self.deferred.reject(self.realm, e);
        self.destroy();
    }

    fn destroy(self: *FullRead) void {
        self.keep.release();
        self.deferred.deinit();
        self.bytes.deinit(self.allocator);
        self.allocator.destroy(self);
    }
};

/// Underlying byte source for a body made from a file-backed Blob or a
/// FormData with file-backed Files (its lazy source is a file.BlobData,
/// `blob_lazy_ops`): FileAPI "get stream" - each pull reads one chunk in a
/// task of its own (dom.blob_bytes.ChunkedRead), enqueues it and settles the
/// pull; the end closes the stream; a failed read errors it with the
/// failure's DOMException (File API 7.1). The loop runs its other tasks
/// between two chunks, where the first pull read the whole file in one
/// (lane blobsrc2, finding 3b). A realm with no event loop reads the whole
/// source at the first pull, as before.
const LazyStream = struct {
    allocator: std.mem.Allocator,
    ctx: runtime.Context,
    lazy: ?fetch.internal.Body.LazySource,
    /// How its file parts are read (dom.blob_bytes.readModeFor).
    mode: blob_bytes.ReadMode,
    /// The chunked read, from the first pull to the end.
    chunked: ?*blob_bytes.ChunkedRead = null,
    /// The controller, from start until deinit.
    controller: ?*runtime.Instance = null,
    /// The pull a chunk is being read for.
    pending_pull: ?js.Deferred = null,
    /// The controller, held while a chunk is being read for it: a stream
    /// script reaches only through a pending read() must not be collected
    /// under the read (PipeStream's `network_hold`).
    read_hold: ?js.Hold = null,
    /// A realm with no loop: the whole source, read at the first pull.
    bytes: ?[]u8 = null,
    position: usize = 0,
    done: bool = false,
    detached: bool = false,
    busy: u32 = 0,

    const chunk_size: usize = 64 * 1024;
    const vtable = srd.Source.VTable{ .start = start, .pull = pull, .cancel = cancel, .deinit = deinitSource };

    fn create(ctx: runtime.Context, lazy: fetch.internal.Body.LazySource, mode: blob_bytes.ReadMode) !*runtime.Instance {
        const realm = try js.Realm.ofContext(ctx);
        const allocator = ctx.allocator;
        const self = try allocator.create(LazyStream);
        self.* = .{ .allocator = allocator, .ctx = ctx, .lazy = lazy.retain(), .mode = mode };
        self.busy += 1;
        const stream = srd.createReadableByteStream(realm, ctx, .{ .ctx = self, .vtable = &vtable });
        self.busy -= 1;
        if (stream) |st| return st else |err| {
            self.detached = true;
            self.freeIfDone();
            return err;
        }
    }

    fn start(ctx: ?*anyopaque, realm: js.Realm, controller: *runtime.Instance) js.Error!js.Completion {
        const self: *LazyStream = @ptrCast(@alignCast(ctx.?));
        self.controller = controller;
        return .{ .normal = try realm.undefinedValue() };
    }

    fn pull(ctx: ?*anyopaque, realm: js.Realm, controller: *runtime.Instance) js.Error!js.Value {
        const self: *LazyStream = @ptrCast(@alignCast(ctx.?));
        self.controller = controller;
        self.busy += 1;
        defer {
            self.busy -= 1;
            self.freeIfDone();
        }
        if (self.done) return realm.promiseResolvedWithUndefined();
        if (self.bytes == null and self.chunked == null) {
            const lazy = self.lazy orelse {
                self.done = true;
                try srd.byteControllerClose(realm, controller);
                return realm.promiseResolvedWithUndefined();
            };
            // Every lazy body source is a BlobData (blob_lazy_ops): read it
            // a chunk per task.
            if (lazy.ops == &blob_lazy_ops) {
                const data: *@import("file").BlobData = @ptrCast(@alignCast(lazy.ctx));
                self.chunked = blob_bytes.ChunkedRead.start(self.ctx, data, blob_bytes.read_all_chunk, self.mode, self.client()) catch return error.OutOfMemory;
            }
            if (self.chunked == null) {
                self.lazy = null;
                defer lazy.release();
                self.bytes = lazy.readAs(self.allocator, self.mode == .as_is) catch |err| {
                    self.done = true;
                    if (err == error.OutOfMemory) return error.OutOfMemory;
                    self.errorWith(realm, controller, err);
                    return realm.promiseResolvedWithUndefined();
                };
            }
        }
        if (self.chunked) |read| {
            // One chunk read in a task of its own; this pull waits for it -
            // holding the controller (lane traceerr1: or the pull fails).
            if (self.read_hold == null) self.read_hold = try js.Hold.take(controller);
            var d = try js.Deferred.init(realm);
            const promise = js.clone(d.promise) catch |err| {
                d.deinit();
                return err;
            };
            d.handOver();
            self.pending_pull = d;
            read.next();
            return promise;
        }

        const bytes = self.bytes.?;
        if (self.position < bytes.len) {
            const chunk = bytes[self.position..][0..@min(chunk_size, bytes.len - self.position)];
            self.position += chunk.len;
            try enqueueBytes(realm, controller, chunk);
        }
        if (!self.detached and self.position >= bytes.len) {
            self.done = true;
            try srd.byteControllerClose(realm, controller);
        }
        return realm.promiseResolvedWithUndefined();
    }

    fn enqueueBytes(realm: js.Realm, controller: *runtime.Instance, chunk: []const u8) js.Error!void {
        const buffer = js.allocateBufferIn(realm, chunk.len) orelse return error.V8Failure;
        defer js.dispose(buffer);
        if (js.bufferBytes(buffer)) |dest| @memcpy(dest[0..chunk.len], chunk);
        const view = try js.newView(.uint8, buffer, 0, chunk.len);
        defer js.dispose(view);
        try srd.byteControllerEnqueue(realm, controller, view);
    }

    /// Error the stream with the read failure's DOMException.
    fn errorWith(self: *LazyStream, realm: js.Realm, controller: *runtime.Instance, err: @import("file").FileReadError) void {
        _ = self;
        const name: []const u8 = if (err == error.NotFoundError) "NotFoundError" else "NotReadableError";
        const msg: []const u8 = if (err == error.NotFoundError)
            "A requested file or directory could not be found at the time an operation was processed."
        else
            "The requested file could not be read.";
        const dom_err = engine.createDOMException(realm.ctx, name, msg) catch return;
        defer dom_err.release();
        const reason = realm.fromRuntime(dom_err.value) catch return;
        defer js.dispose(reason);
        srd.byteControllerError(realm, controller, reason);
    }

    fn client(self: *LazyStream) blob_bytes.ChunkedRead.Client {
        return .{ .context = self, .chunk = onChunk, .end = onEnd, .failed = onFailed, .dropped = onDropped };
    }

    /// The pull waiting on the read is settled; the controller is let go.
    fn settlePull(self: *LazyStream, realm: js.Realm) void {
        if (self.pending_pull) |d| {
            self.pending_pull = null;
            d.resolveUndefined(realm);
            d.deinit();
        }
        if (self.read_hold) |hold| {
            self.read_hold = null;
            hold.give();
        }
    }

    fn endRead(self: *LazyStream) void {
        if (self.chunked) |read| {
            self.chunked = null;
            read.cancel();
        }
        if (self.lazy) |lazy| {
            self.lazy = null;
            lazy.release();
        }
    }

    fn onChunk(context: *anyopaque, chunk: []const u8) void {
        const self: *LazyStream = @ptrCast(@alignCast(context));
        self.busy += 1;
        defer {
            self.busy -= 1;
            self.freeIfDone();
        }
        const realm = js.Realm.ofContext(self.ctx) catch return;
        if (self.controller) |controller| if (!self.detached) enqueueBytes(realm, controller, chunk) catch {};
        self.settlePull(realm);
    }

    fn onEnd(context: *anyopaque) void {
        const self: *LazyStream = @ptrCast(@alignCast(context));
        self.busy += 1;
        defer {
            self.busy -= 1;
            self.freeIfDone();
        }
        self.done = true;
        self.endRead();
        const realm = js.Realm.ofContext(self.ctx) catch return;
        if (self.controller) |controller| if (!self.detached) srd.byteControllerClose(realm, controller) catch {};
        self.settlePull(realm);
    }

    fn onFailed(context: *anyopaque, err: @import("file").FileReadError) void {
        const self: *LazyStream = @ptrCast(@alignCast(context));
        self.busy += 1;
        defer {
            self.busy -= 1;
            self.freeIfDone();
        }
        self.done = true;
        self.endRead();
        const realm = js.Realm.ofContext(self.ctx) catch return;
        if (self.controller) |controller| if (!self.detached) self.errorWith(realm, controller, err);
        self.settlePull(realm);
    }

    /// The realm's tasks no longer run: the pull is never settled; what it
    /// holds goes.
    fn onDropped(context: *anyopaque) void {
        const self: *LazyStream = @ptrCast(@alignCast(context));
        self.done = true;
        self.endRead();
        if (self.pending_pull) |d| {
            self.pending_pull = null;
            d.deinit();
        }
        if (self.read_hold) |hold| {
            self.read_hold = null;
            hold.give();
        }
        self.freeIfDone();
    }

    fn cancel(ctx: ?*anyopaque, realm: js.Realm, _: *runtime.Instance, _: js.Value) js.Error!js.Value {
        const self: *LazyStream = @ptrCast(@alignCast(ctx.?));
        self.done = true;
        self.endRead();
        self.settlePull(realm);
        return realm.promiseResolvedWithUndefined();
    }

    fn deinitSource(ctx: ?*anyopaque, _: std.mem.Allocator) void {
        const self: *LazyStream = @ptrCast(@alignCast(ctx.?));
        self.detached = true;
        self.endRead();
        if (self.pending_pull) |d| {
            self.pending_pull = null;
            d.deinit();
        }
        if (self.read_hold) |hold| {
            self.read_hold = null;
            hold.give();
        }
        self.freeIfDone();
    }

    fn freeIfDone(self: *LazyStream) void {
        if (!self.detached or self.busy > 0) return;
        self.endRead();
        if (self.bytes) |b| self.allocator.free(b);
        self.allocator.destroy(self);
    }
};

/// The underlying source of a body's stream: the body's pipe.
///
/// Fetch's HTTP-network fetch sets the stream up with byte reading support
/// and enqueues bytes as they arrive; here the bytes wait in the pipe until a
/// read asks for them (pull), so what nobody has read stays where a clone can
/// still tee it. The network's news - bytes, the end, a failure - comes as a
/// notification from the event loop's network step, and is acted on in a
/// task in the stream's realm: a pending read gets the bytes, the end closes
/// the stream, a failure errors it at once, read or not.
const PipeStream = struct {
    allocator: std.mem.Allocator,
    ctx: runtime.Context,
    /// The body's pipe, this source's from creation until cancel or
    /// deinit.
    pipe: ?*BodyPipe,
    /// The stream's controller, from start until deinit.
    controller: ?*runtime.Instance = null,
    /// The promise a pull is waiting on, while the pipe has nothing.
    pending_pull: ?js.Deferred = null,
    /// A task is queued to act on the pipe; it owns this until it runs.
    task_queued: bool = false,
    /// The stream is done with this source (its algorithms were cleared).
    detached: bool = false,
    /// Calls into the stream under way from here: freeing waits for them.
    busy: u32 = 0,
    /// The controller, held while the network can still deliver into it -
    /// the pipe attached and open (`syncHold`): a body script reaches only
    /// through a pending read() must not be collected under the bytes still
    /// arriving. Blink's BodyStreamBuffer keeps itself the same way
    /// (`keep_alive_ = this` from StartLoading to EndLoading).
    network_hold: ?js.Hold = null,

    const vtable = srd.Source.VTable{ .start = start, .pull = pull, .cancel = cancel, .deinit = deinitSource };

    /// Hold the controller exactly while the pipe can still bring news.
    fn syncHold(self: *PipeStream) void {
        const loading = !self.detached and self.controller != null and if (self.pipe) |p| p.state == .open else false;
        if (loading) {
            // A hold the engine could not take is taken at the next change
            // (lane traceerr1): until then the source's teardown, which a
            // collection runs, detaches it from the pipe.
            if (self.network_hold == null) self.network_hold = js.Hold.take(self.controller.?) catch null;
        } else if (self.network_hold) |hold| {
            self.network_hold = null;
            hold.give();
        }
    }

    /// CreateReadableByteStream over `pipe`, whose ownership passes in -
    /// on failure too.
    fn create(ctx: runtime.Context, pipe: *BodyPipe) !*runtime.Instance {
        const realm = js.Realm.ofContext(ctx) catch |err| {
            pipe.release();
            return err;
        };
        const self = ctx.allocator.create(PipeStream) catch |err| {
            pipe.release();
            return err;
        };
        self.* = .{ .allocator = ctx.allocator, .ctx = ctx, .pipe = pipe };
        pipe.consumer = .{ .context = self, .notify = notify };
        // Held while the stream is set up: a failed setup clears the
        // source's algorithms, which must not free it under this call.
        self.busy += 1;
        const stream = srd.createReadableByteStream(realm, ctx, .{ .ctx = self, .vtable = &vtable });
        if (stream) |_| {
            // A body that ended with nothing left to read, or failed, before
            // its stream was made: the stream is made in the state it would
            // have reached had it existed all along - closed (an empty queue
            // closes at once), or errored.
            if (self.controller) |controller| {
                if (pipe.state == .errored) {
                    self.errorStream(realm, controller, pipe);
                } else if (pipe.state == .closed and !pipe.hasBytes()) {
                    srd.byteControllerClose(realm, controller) catch {};
                }
            }
        } else |_| {}
        self.busy -= 1;
        if (stream) |s| {
            self.freeIfDone();
            return s;
        } else |err| {
            self.detached = true;
            self.releasePipe();
            self.freeIfDone();
            return err;
        }
    }

    fn start(ctx: ?*anyopaque, realm: js.Realm, controller: *runtime.Instance) js.Error!js.Completion {
        const self: *PipeStream = @ptrCast(@alignCast(ctx.?));
        self.controller = controller;
        self.syncHold();
        return .{ .normal = try realm.undefinedValue() };
    }

    fn pull(ctx: ?*anyopaque, realm: js.Realm, controller: *runtime.Instance) js.Error!js.Value {
        const self: *PipeStream = @ptrCast(@alignCast(ctx.?));
        self.controller = controller;
        self.busy += 1;
        const acted = self.deliver(realm);
        self.busy -= 1;
        if (acted or self.detached) {
            self.freeIfDone();
            return realm.promiseResolvedWithUndefined();
        }
        // Nothing yet: the pull waits for the network.
        var d = try js.Deferred.init(realm);
        const promise = js.clone(d.promise) catch |err| {
            d.deinit();
            return err;
        };
        // The stream's to keep; this only settles it. A pull the network
        // never answers - its document destroyed mid-body, whose tasks never
        // run - kept its promise, and its realm, for the Browser's life
        // (Deferred.handOver).
        d.handOver();
        self.pending_pull = d;
        return promise;
    }

    /// Act on what the pipe has: enqueue its bytes, close at its end, error
    /// on its failure. Returns whether there was anything to act on.
    fn deliver(self: *PipeStream, realm: js.Realm) bool {
        const pipe = self.pipe orelse return false;
        const controller = self.controller orelse return false;
        if (pipe.state == .errored) {
            self.errorStream(realm, controller, pipe);
            return true;
        }
        if (pipe.hasBytes()) {
            const bytes = pipe.take() catch return false;
            defer self.allocator.free(bytes);
            self.enqueue(realm, controller, bytes);
            if (self.detached) return true;
            if (pipe.state == .closed) srd.byteControllerClose(realm, controller) catch {};
            return true;
        }
        if (pipe.state == .closed) {
            srd.byteControllerClose(realm, controller) catch {};
            return true;
        }
        return false;
    }

    fn enqueue(self: *PipeStream, realm: js.Realm, controller: *runtime.Instance, bytes: []const u8) void {
        _ = self;
        const buffer = js.allocateBufferIn(realm, bytes.len) orelse return;
        defer js.dispose(buffer);
        if (js.bufferBytes(buffer)) |dest| @memcpy(dest[0..bytes.len], bytes);
        const view = js.newView(.uint8, buffer, 0, bytes.len) catch return;
        defer js.dispose(view);
        srd.byteControllerEnqueue(realm, controller, view) catch {};
    }

    /// Error the stream with the pipe's failure: an abort's reason, or a
    /// TypeError for a network error.
    fn errorStream(self: *PipeStream, realm: js.Realm, controller: *runtime.Instance, pipe: *BodyPipe) void {
        const failure = pipe.failure();
        if (failure.kind == .aborted) {
            if (failure.reason) |reason| {
                // Our own handle to it: erroring the controller clears the
                // stream's algorithms, which lets this source's pipe go -
                // and with the last reader, the source and the reason it
                // holds - before the error reaches the stream.
                const held: *const AbortReason = @ptrCast(@alignCast(reason));
                const e = js.clone(held.value) catch return;
                defer js.dispose(e);
                srd.byteControllerError(realm, controller, e);
                return;
            }
            // No reason given: an "AbortError" DOMException.
            const exception = engine.createDOMException(self.ctx, "AbortError", "The operation was aborted.") catch return;
            defer exception.release();
            const e = realm.fromRuntime(exception.value) catch return;
            defer js.dispose(e);
            srd.byteControllerError(realm, controller, e);
            return;
        }
        const e = realm.typeError("network error") catch return;
        defer js.dispose(e);
        srd.byteControllerError(realm, controller, e);
    }

    /// The pipe has news. Called from the event loop's network step, outside
    /// the realm: act on it in a task there.
    fn notify(context: *anyopaque) void {
        const self: *PipeStream = @ptrCast(@alignCast(context));
        if (self.task_queued or self.detached) return;
        // The realm's event loop - a window's, or a worker's own. A bare
        // realm with none (a unit test's) hears nothing.
        const loop = self.ctx.getOptionalEventLoop() orelse return;
        self.task_queued = true;
        // A global task of the realm's Window, in a window's realm: it waits
        // while the Window's document is not fully active - a page the
        // back/forward cache keeps, whose body failed when it was stored
        // (WindowOrWorkerGlobalScope FetchCall.storeInCache) - and is
        // dropped once that document is gone. A worker's task has no
        // document.
        const window = taskWindow(self.ctx);
        loop.queueTask(.{
            .callback = runTask,
            .context = self,
            .drop = dropTask,
            .document = window,
            .document_generation = if (window) |w| runtime.SlabAllocator.generationOf(w) else 0,
            .source = .networking,
        });
    }

    fn taskWindow(ctx: runtime.Context) ?*runtime.Instance {
        if (!ctx.isWindow()) return null;
        const record = ctx.getRealm() orelse return null;
        return @ptrCast(@alignCast(record.global_object orelse return null));
    }

    fn runTask(context: ?*anyopaque) void {
        const self: *PipeStream = @ptrCast(@alignCast(context.?));
        self.task_queued = false;
        if (self.detached or self.ctx.engine_ctx == null) return self.freeIfDone();
        // A task from the event loop, not from script: HTML "queue a global
        // task" - it runs in the realm, which ends it (a microtask
        // checkpoint; a worker's end of task).
        self.busy += 1;
        // An error means the steps never ran (the realm is gone): the news
        // has nobody to reach, and freeIfDone lets this go.
        engine.runTaskInRealm(self.ctx, taskSteps, self) catch {};
        self.busy -= 1;
        // The pipe's end delivered: nothing more will arrive.
        self.syncHold();
        self.freeIfDone();
    }

    /// The task's steps: act on the pipe's news.
    fn taskSteps(data: ?*anyopaque) void {
        const self: *PipeStream = @ptrCast(@alignCast(data.?));
        const realm = js.Realm.ofContext(self.ctx) catch return;
        const pipe = self.pipe orelse return;
        const controller = self.controller orelse return;
        if (pipe.state == .errored) {
            // Errored at once, read or not: an aborted body's stream
            // errors with the abort reason even while nobody reads.
            self.errorStream(realm, controller, pipe);
        } else if (pipe.state == .closed and !pipe.hasBytes() and self.pending_pull == null) {
            // Closed at once too, read or not, once nothing is left to
            // enqueue: the body's end closes its stream ("fully read",
            // Streams ReadableByteStreamControllerClose - with an empty
            // queue the stream closes now). A reader waiting on `closed`
            // with no read in flight - a service worker's body that ended
            // after its last chunk was read - hears it.
            srd.byteControllerClose(realm, controller) catch {};
        } else if (self.pending_pull != null) {
            if (self.deliver(realm)) {
                if (self.pending_pull) |d| {
                    self.pending_pull = null;
                    d.resolveUndefined(realm);
                    d.deinit();
                }
            }
        }
    }

    fn dropTask(context: ?*anyopaque) void {
        const self: *PipeStream = @ptrCast(@alignCast(context.?));
        self.task_queued = false;
        self.freeIfDone();
    }

    fn cancel(ctx: ?*anyopaque, realm: js.Realm, _: *runtime.Instance, _: js.Value) js.Error!js.Value {
        const self: *PipeStream = @ptrCast(@alignCast(ctx.?));
        // Nobody will read what is left: let the pipe go, which stops the
        // transfer if this was its last reader.
        self.releasePipe();
        return realm.promiseResolvedWithUndefined();
    }

    fn deinitSource(ctx: ?*anyopaque, allocator: std.mem.Allocator) void {
        _ = allocator;
        const self: *PipeStream = @ptrCast(@alignCast(ctx.?));
        self.detached = true;
        self.syncHold();
        self.controller = null;
        self.releasePipe();
        if (self.pending_pull) |d| {
            self.pending_pull = null;
            d.deinit();
        }
        self.freeIfDone();
    }

    fn releasePipe(self: *PipeStream) void {
        const pipe = self.pipe orelse return;
        self.pipe = null;
        pipe.consumer = null;
        pipe.release();
        self.syncHold();
    }

    fn freeIfDone(self: *PipeStream) void {
        if (!self.detached or self.task_queued or self.busy > 0) return;
        self.allocator.destroy(self);
    }
};

// =============================================================================
// multipart/form-data (HTML § 4.10.21.8)
// =============================================================================

const boundary_len = 38;

extern "c" fn getentropy(buf: [*]u8, len: usize) c_int;
/// The seed of the boundary's fallback generator, when getentropy fails:
/// a new one for every boundary.
// process-wide: a seed counter whose only property is that it differs between calls; written with an atomic fetch-add from every thread that encodes a form, it carries no state of any instance.
var boundary_counter: std.atomic.Value(u64) = .init(0);

/// A multipart/form-data boundary string: "----formdata-crane-" and 19
/// random alphanumerics. HTML leaves the string to the user agent; it must
/// not occur in the parts, which random bytes of this length do not.
fn multipartBoundary() [boundary_len]u8 {
    const prefix = "----formdata-crane-";
    const alphabet = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
    var out: [boundary_len]u8 = undefined;
    @memcpy(out[0..prefix.len], prefix);
    // getentropy(2): std.crypto.random needs an Io in Zig 0.16. A boundary
    // only has to be unlikely to occur in the parts, so the counter below
    // is enough if it fails.
    var random: [boundary_len - prefix.len]u8 = undefined;
    if (getentropy(&random, random.len) != 0) {
        const seed = boundary_counter.fetchAdd(0x9E3779B97F4A7C15, .monotonic) +% 0x9E3779B97F4A7C15;
        var fallback = std.Random.DefaultPrng.init(seed);
        fallback.random().bytes(&random);
    }
    for (out[prefix.len..], random) |*c, r| c.* = alphabet[r % alphabet.len];
    return out;
}

fn formHasFileBackedEntry(form: *runtime.Instance) bool {
    const entries = interfaces.FormData.getEntriesForIterable(form) orelse return false;
    for (entries) |entry| {
        if (entry.value == .file) {
            if (blob_bytes.dataOf(entry.value.file)) |data| {
                if (!data.isMemoryOnly()) return true;
            }
        }
    }
    return false;
}

/// The multipart/form-data encoding algorithm over `form`'s entry list when
/// one of its Files is file-backed: the body as a composite file.BlobData -
/// the encoded headers, boundaries and in-memory values as bytes parts, each
/// file-backed File's parts as they are (file.algorithms.processBlobPartsToData,
/// as `new Blob([..., file, ...])` makes one) - read only when the body is
/// read or sent, through the same lazy source and chunked read a Blob body
/// has (lane blobsrc2). OWNED: one reference.
fn encodeMultipartLazy(allocator: std.mem.Allocator, form: *runtime.Instance, boundary: []const u8, enc: *const encoding.Encoding) Error!struct { source: fetch.internal.Body.LazySource, total_size: u64 } {
    const BlobPart = @import("file").algorithms.BlobPart;
    var parts: std.ArrayListUnmanaged(BlobPart) = .empty;
    // The encoded pieces, owned here until the BlobData copies them.
    var pieces: std.ArrayListUnmanaged([]u8) = .empty;
    defer {
        for (pieces.items) |piece| allocator.free(piece);
        pieces.deinit(allocator);
        parts.deinit(allocator);
    }
    var buf: std.ArrayListUnmanaged(u8) = .empty;
    defer buf.deinit(allocator);

    const entries = interfaces.FormData.getEntriesForIterable(form) orelse &.{};
    for (entries) |entry| {
        try buf.appendSlice(allocator, "--");
        try buf.appendSlice(allocator, boundary);
        try buf.appendSlice(allocator, "\r\nContent-Disposition: form-data; name=\"");
        try appendMultipartText(allocator, &buf, entry.name, enc, true, true);
        try buf.append(allocator, '"');
        switch (entry.value) {
            .usvstring => |value| {
                try buf.appendSlice(allocator, "\r\n\r\n");
                try appendMultipartText(allocator, &buf, value, enc, true, false);
            },
            .file => |blob| {
                try buf.appendSlice(allocator, "; filename=\"");
                if (blob.stateAs(interfaces.File.State) != null) {
                    var name = interfaces.File.get_name(blob) catch return error.OutOfMemory;
                    defer name.deinit(blob.ctx.allocator);
                    try appendMultipartText(allocator, &buf, name.asSlice(), enc, false, true);
                } else {
                    try buf.appendSlice(allocator, "blob");
                }
                try buf.appendSlice(allocator, "\"\r\nContent-Type: ");
                var blob_type = interfaces.Blob.get_type(blob) catch return error.OutOfMemory;
                defer blob_type.deinit(blob.ctx.allocator);
                const type_bytes = blob_type.asSlice();
                try buf.appendSlice(allocator, if (type_bytes.len > 0) type_bytes else "application/octet-stream");
                try buf.appendSlice(allocator, "\r\n\r\n");
                if (blob_bytes.dataOf(blob)) |data| {
                    if (data.memoryBytes()) |mem| {
                        try buf.appendSlice(allocator, mem);
                    } else {
                        try flushPiece(allocator, &buf, &pieces, &parts);
                        try parts.append(allocator, .{ .blob = data });
                    }
                }
            },
        }
        try buf.appendSlice(allocator, "\r\n");
    }
    try buf.appendSlice(allocator, "--");
    try buf.appendSlice(allocator, boundary);
    try buf.appendSlice(allocator, "--\r\n");
    try flushPiece(allocator, &buf, &pieces, &parts);

    const data = @import("file").algorithms.processBlobPartsToData(allocator, parts.items, .{ .endings = .transparent }, "") catch return error.OutOfMemory;
    return .{ .source = .{ .ctx = data, .ops = &blob_lazy_ops }, .total_size = data.size() };
}

/// The encoded bytes so far, as a part of their own.
fn flushPiece(allocator: std.mem.Allocator, buf: *std.ArrayListUnmanaged(u8), pieces: *std.ArrayListUnmanaged([]u8), parts: *std.ArrayListUnmanaged(@import("file").algorithms.BlobPart)) Error!void {
    if (buf.items.len == 0) return;
    try pieces.ensureUnusedCapacity(allocator, 1);
    try parts.ensureUnusedCapacity(allocator, 1);
    const piece = try buf.toOwnedSlice(allocator);
    pieces.appendAssumeCapacity(piece);
    parts.appendAssumeCapacity(.{ .buffer = piece });
}

/// The multipart/form-data encoding algorithm over `form`'s entry list, with
/// the selected encoding. Owned (HTML 4.10.22.8). Only called when all file
/// entries are in memory (`!formHasFileBackedEntry`).
fn encodeMultipart(allocator: std.mem.Allocator, form: *runtime.Instance, boundary: []const u8, enc: *const encoding.Encoding) Error![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    const entries = interfaces.FormData.getEntriesForIterable(form) orelse &.{};
    for (entries) |entry| {
        try out.appendSlice(allocator, "--");
        try out.appendSlice(allocator, boundary);
        try out.appendSlice(allocator, "\r\nContent-Disposition: form-data; name=\"");
        try appendMultipartText(allocator, &out, entry.name, enc, true, true);
        try out.append(allocator, '"');
        switch (entry.value) {
            .usvstring => |value| {
                try out.appendSlice(allocator, "\r\n\r\n");
                try appendMultipartText(allocator, &out, value, enc, true, false);
            },
            .file => |blob| {
                // A Blob in an entry list is a File named "blob" (XHR
                // "create an entry").
                try out.appendSlice(allocator, "; filename=\"");
                if (blob.stateAs(interfaces.File.State) != null) {
                    var name = interfaces.File.get_name(blob) catch return error.OutOfMemory;
                    defer name.deinit(blob.ctx.allocator);
                    // Filenames do not normalize CR/LF before escaping. All
                    // three engines pass 64/64 form-upload subtests at WPT
                    // 521d168d63 (2026-10-10); Blink FormDataEncoder's
                    // AddFilenameToMultiPartHeader uses kDoNotNormalizeCRLF.
                    // https://wpt.fyi/results/FileAPI/file?run_id=5071749074124800&run_id=5195569390944256&run_id=5823052670828544
                    // https://github.com/chromium/chromium/blob/main/third_party/blink/renderer/platform/network/form_data_encoder.cc
                    try appendMultipartText(allocator, &out, name.asSlice(), enc, false, true);
                } else {
                    try out.appendSlice(allocator, "blob");
                }
                try out.appendSlice(allocator, "\"\r\nContent-Type: ");
                var blob_type = interfaces.Blob.get_type(blob) catch return error.OutOfMemory;
                defer blob_type.deinit(blob.ctx.allocator);
                const type_bytes = blob_type.asSlice();
                try out.appendSlice(allocator, if (type_bytes.len > 0) type_bytes else "application/octet-stream");
                try out.appendSlice(allocator, "\r\n\r\n");
                if (blob_bytes.dataOf(blob)) |data| {
                    if (data.memoryBytes()) |mem| try out.appendSlice(allocator, mem);
                }
            },
        }
        try out.appendSlice(allocator, "\r\n");
    }
    // HTML 4.10.22.8 step 2: finish the multipart encoding even with no
    // entries, as Blink FormData::EncodeMultiPartFormData does.
    // At wpt.fyi cc74d2669f, Chrome/Firefox/Safari pass body/formdata 3/3
    // (including empty round trips), but request/response-consume-empty
    // only 13/14: each fails "Consume empty FormData ... body as text",
    // which wrongly expects zero bytes. Crane intentionally fails it too.
    // https://wpt.fyi/results/fetch/api/body/formdata.any.html?sha=cc74d2669f
    // https://wpt.fyi/results/fetch/api/response/response-consume-empty.any.html?sha=cc74d2669f
    // https://github.com/chromium/chromium/blob/main/third_party/blink/renderer/core/html/forms/form_data.cc
    try out.appendSlice(allocator, "--");
    try out.appendSlice(allocator, boundary);
    try out.appendSlice(allocator, "--\r\n");
    return out.toOwnedSlice(allocator);
}

/// HTML 4.10.22.8: normalize names/string values, encode (including numeric
/// character references for unencodable scalars), then escape header bytes.
/// A File's name is encoded and escaped without newline normalization.
fn appendMultipartText(allocator: std.mem.Allocator, out: *std.ArrayListUnmanaged(u8), text: []const u8, enc: *const encoding.Encoding, normalize: bool, escape: bool) Error!void {
    var normalized: std.ArrayListUnmanaged(u8) = .empty;
    defer normalized.deinit(allocator);
    if (normalize) try appendNormalizedNewlines(allocator, &normalized, text);
    const source = if (normalize) normalized.items else text;
    const encoded = if (enc == encoding.UTF_8) null else blk: {
        const units = std.unicode.utf8ToUtf16LeAlloc(allocator, source) catch return error.OutOfMemory;
        defer allocator.free(units);
        break :blk encoding.hooks.encode(allocator, units, enc) catch return error.OutOfMemory;
    };
    defer if (encoded) |bytes| allocator.free(bytes);
    const bytes = encoded orelse source;
    if (!escape) return out.appendSlice(allocator, bytes);
    for (bytes) |c| switch (c) {
        '\n' => try out.appendSlice(allocator, "%0A"),
        '\r' => try out.appendSlice(allocator, "%0D"),
        '"' => try out.appendSlice(allocator, "%22"),
        else => try out.append(allocator, c),
    };
}

/// Every CR not followed by LF, and every LF not preceded by CR, as CRLF.
fn appendNormalizedNewlines(allocator: std.mem.Allocator, out: *std.ArrayListUnmanaged(u8), text: []const u8) Error!void {
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        const c = text[i];
        if (c == '\r') {
            try out.appendSlice(allocator, "\r\n");
            if (i + 1 < text.len and text[i + 1] == '\n') i += 1;
        } else if (c == '\n') {
            try out.appendSlice(allocator, "\r\n");
        } else {
            try out.append(allocator, c);
        }
    }
}
