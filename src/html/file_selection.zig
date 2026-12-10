//! The File Upload state's selection (HTML 4.10.5.1.18), for files a HOST
//! chooses by path: a remote end's DOM.setFileInputFiles, as Blink's
//! FileInputType::SetFilesFromPaths / SetFilesFromDirectory /
//! SetFilesAndDispatchEvents (third_party/blink/renderer/core/html/forms/
//! file_input_type.cc, Chrome 157.0.8103.78). Two halves:
//!
//! - The File for a chosen file: the platform's PickedFile (protocol 6.10.3
//!   `userFile` / `userDirectory`), wrapped lazily in a file-backed
//!   `file.BlobData` holding its `FileToken` + snapshot (`size` + `mtime`)
//!   with ZERO eager reads at selection time. Reads happen lazily through
//!   `readPickedFile`, failing with `NotFoundError` if deleted and
//!   `NotReadableError` if modified since the snapshot; the `FileToken` is
//!   released via `releasePickedFile` when the last reference to the backing
//!   drops (thread-safe, from any thread).
//! - The selection applied to the input: its files set (the `files`
//!   setter's "update the selected files"), then trusted `input` and
//!   `change` events - or `cancel` when the selection is the one it had.
//!
//! The platform answers through Replies that may come from any thread; Blink
//! runs DOM.setFileInputFiles synchronously, so this waits for each answer
//! WITHOUT running the agent's tasks (protocol section 4, "Synchronous spec
//! steps over asynchronous platforms"; the shape of execcommand/
//! clipboard_platform.zig's ReadRequest).

const std = @import("std");
const runtime = @import("runtime");
const platform = @import("platform");
const interfaces = @import("interfaces");
const engine = @import("engine");
const dom = @import("dom");
const blob_bytes = dom.blob_bytes;
const platform_state = @import("platform_state.zig");
const form_associated = @import("form_associated.zig");

// ---------------------------------------------------------------------------
// The type of a chosen file
// ---------------------------------------------------------------------------

// The extension tables below are copied from Chromium:
//   https://chromium.googlesource.com/chromium/src, net/base/mime_util.cc,
//   tag 157.0.8103.78 (commit 4b3d0dabb8250b6f152d2d85d79e7706e309d087):
//   kPrimaryMappings and kSecondaryMappings, in their order.
//   Copyright 2012 The Chromium Authors
//   Use of this source code is governed by a BSD-style license that can be
//   found in the LICENSE file. (BSD-3-Clause; THIRD_PARTY_NOTICES.md, text C.)
// Blink's File::CreateForUserProvidedFile takes a chosen file's type from its
// name (GetContentTypeFromFileName, kWellKnownContentTypes ->
// MIMETypeRegistry::GetWellKnownMIMETypeForExtension ->
// net::GetWellKnownMimeTypeFromExtension): these two tables only, never the
// OS's, the first match winning; "" when none matches.
const Mapping = struct { mime_type: []const u8, extensions: []const u8 };

const primary_mappings = [_]Mapping{
    .{ .mime_type = "video/webm", .extensions = "webm" },
    .{ .mime_type = "audio/mpeg", .extensions = "mp3" },
    .{ .mime_type = "application/wasm", .extensions = "wasm" },
    .{ .mime_type = "application/x-chrome-extension", .extensions = "crx" },
    .{ .mime_type = "application/xhtml+xml", .extensions = "xhtml,xht,xhtm" },
    .{ .mime_type = "audio/flac", .extensions = "flac" },
    .{ .mime_type = "audio/matroska", .extensions = "mka" },
    .{ .mime_type = "audio/mp3", .extensions = "mp3" },
    .{ .mime_type = "audio/ogg", .extensions = "ogg,oga,opus" },
    .{ .mime_type = "audio/wav", .extensions = "wav" },
    .{ .mime_type = "audio/webm", .extensions = "webm" },
    .{ .mime_type = "audio/x-m4a", .extensions = "m4a" },
    .{ .mime_type = "image/avif", .extensions = "avif" },
    .{ .mime_type = "image/gif", .extensions = "gif" },
    .{ .mime_type = "image/jpeg", .extensions = "jpeg,jpg,jpe" },
    .{ .mime_type = "image/jxl", .extensions = "jxl" },
    .{ .mime_type = "image/png", .extensions = "png" },
    .{ .mime_type = "image/apng", .extensions = "png,apng" },
    .{ .mime_type = "image/svg+xml", .extensions = "svg,svgz" },
    .{ .mime_type = "image/webp", .extensions = "webp" },
    .{ .mime_type = "multipart/related", .extensions = "mht,mhtml" },
    .{ .mime_type = "text/css", .extensions = "css" },
    .{ .mime_type = "text/html", .extensions = "html,htm,shtml,shtm" },
    .{ .mime_type = "text/javascript", .extensions = "js,mjs" },
    .{ .mime_type = "text/xml", .extensions = "xml" },
    .{ .mime_type = "video/matroska", .extensions = "mkv" },
    .{ .mime_type = "video/mp4", .extensions = "mp4,m4v" },
    .{ .mime_type = "video/ogg", .extensions = "ogv,ogm" },
    .{ .mime_type = "text/csv", .extensions = "csv" },
};

const secondary_mappings = [_]Mapping{
    .{ .mime_type = "image/x-icon", .extensions = "ico" },
    .{ .mime_type = "application/epub+zip", .extensions = "epub" },
    .{ .mime_type = "application/font-woff", .extensions = "woff" },
    .{ .mime_type = "application/gzip", .extensions = "gz,tgz" },
    .{ .mime_type = "application/javascript", .extensions = "js" },
    .{ .mime_type = "application/json", .extensions = "json" },
    .{ .mime_type = "application/msword", .extensions = "doc,dot" },
    .{ .mime_type = "application/octet-stream", .extensions = "bin,exe,com" },
    .{ .mime_type = "application/pdf", .extensions = "pdf" },
    .{ .mime_type = "application/pkcs7-mime", .extensions = "p7m,p7c,p7z" },
    .{ .mime_type = "application/pkcs7-signature", .extensions = "p7s" },
    .{ .mime_type = "application/postscript", .extensions = "ps,eps,ai" },
    .{ .mime_type = "application/rdf+xml", .extensions = "rdf" },
    .{ .mime_type = "application/rss+xml", .extensions = "rss" },
    .{ .mime_type = "application/rtf", .extensions = "rtf" },
    .{ .mime_type = "application/vnd.android.package-archive", .extensions = "apk" },
    .{ .mime_type = "application/vnd.mozilla.xul+xml", .extensions = "xul" },
    .{ .mime_type = "application/vnd.ms-excel", .extensions = "xls" },
    .{ .mime_type = "application/vnd.ms-powerpoint", .extensions = "ppt" },
    .{ .mime_type = "application/vnd.openxmlformats-officedocument.presentationml.presentation", .extensions = "pptx" },
    .{ .mime_type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", .extensions = "xlsx" },
    .{ .mime_type = "application/vnd.openxmlformats-officedocument.wordprocessingml.document", .extensions = "docx" },
    .{ .mime_type = "application/x-gzip", .extensions = "gz,tgz" },
    .{ .mime_type = "application/x-mpegurl", .extensions = "m3u8" },
    .{ .mime_type = "application/x-shockwave-flash", .extensions = "swf,swl" },
    .{ .mime_type = "application/x-tar", .extensions = "tar" },
    .{ .mime_type = "application/x-x509-ca-cert", .extensions = "cer,crt" },
    .{ .mime_type = "application/zip", .extensions = "zip" },
    .{ .mime_type = "audio/webm", .extensions = "weba" },
    .{ .mime_type = "image/bmp", .extensions = "bmp" },
    .{ .mime_type = "image/jpeg", .extensions = "jfif,pjpeg,pjp" },
    .{ .mime_type = "image/tiff", .extensions = "tiff,tif" },
    .{ .mime_type = "image/vnd.microsoft.icon", .extensions = "ico" },
    .{ .mime_type = "image/x-png", .extensions = "png" },
    .{ .mime_type = "image/x-xbitmap", .extensions = "xbm" },
    .{ .mime_type = "message/rfc822", .extensions = "eml" },
    .{ .mime_type = "text/calendar", .extensions = "ics" },
    .{ .mime_type = "text/html", .extensions = "ehtml" },
    .{ .mime_type = "text/markdown", .extensions = "md" },
    .{ .mime_type = "text/plain", .extensions = "txt,text" },
    .{ .mime_type = "text/vtt", .extensions = "vtt" },
    .{ .mime_type = "text/x-sh", .extensions = "sh" },
    .{ .mime_type = "text/xml", .extensions = "xsl,xbl,xslt" },
    .{ .mime_type = "video/mpeg", .extensions = "mpeg,mpg,mpe" },
};
// (End of the copied tables.)

fn findMimeType(mappings: []const Mapping, extension: []const u8) ?[]const u8 {
    for (mappings) |mapping| {
        var it = std.mem.splitScalar(u8, mapping.extensions, ',');
        while (it.next()) |candidate| {
            if (std.ascii.eqlIgnoreCase(candidate, extension)) return mapping.mime_type;
        }
    }
    return null;
}

/// A chosen file's type from its name: the extension after the last '.',
/// through Chrome's well-known tables; "" when there is none.
pub fn wellKnownTypeForName(name: []const u8) []const u8 {
    const dot = std.mem.lastIndexOfScalar(u8, name, '.') orelse return "";
    const extension = name[dot + 1 ..];
    return findMimeType(&primary_mappings, extension) orelse findMimeType(&secondary_mappings, extension) orelse "";
}

// ---------------------------------------------------------------------------
// Waiting for the platform
// ---------------------------------------------------------------------------

fn futexWake(word: *std.atomic.Value(u32)) void {
    std.Io.Threaded.global_single_threaded.io().futexWake(u32, &word.raw, 1);
}

fn futexWait(word: *std.atomic.Value(u32), expected: u32) void {
    std.Io.Threaded.global_single_threaded.io().futexWaitTimeout(u32, &word.raw, expected, .none) catch {};
}

/// A chosen file, copied out of the platform's borrowed PickedFile.
const Picked = struct {
    token: platform.FileToken,
    name: []u8,
    mime_type: []u8,
    relative_path: []u8,
    size: u64,
    modified_ns: i64,

    fn copy(allocator: std.mem.Allocator, value: *const platform.PickedFile) error{OutOfMemory}!Picked {
        const name = try allocator.dupe(u8, value.name.slice());
        errdefer allocator.free(name);
        const mime_type = try allocator.dupe(u8, value.mime_type.slice());
        errdefer allocator.free(mime_type);
        const relative_path = try allocator.dupe(u8, value.relative_path.slice());
        return .{ .token = value.token, .name = name, .mime_type = mime_type, .relative_path = relative_path, .size = value.size, .modified_ns = value.last_modified.ns_since_epoch };
    }

    fn deinit(self: *Picked, allocator: std.mem.Allocator) void {
        allocator.free(self.name);
        allocator.free(self.mime_type);
        allocator.free(self.relative_path);
    }
};

/// One synchronous platform request whose answer is a `T`, kept as `Kept`
/// (`copy`, from any thread; `free` frees one never taken). Two references -
/// the caller's and the Reply's - and a futex word, as clipboard_platform's
/// ReadRequest.
fn Request(comptime T: type, comptime Kept: type, comptime copy: fn (std.mem.Allocator, *const T) error{OutOfMemory}!Kept, comptime free: fn (std.mem.Allocator, *Kept) void) type {
    return struct {
        allocator: std.mem.Allocator,
        refs: std.atomic.Value(u32) = .init(2),
        state: std.atomic.Value(u32) = .init(pending),
        kept: ?Kept = null,

        const Self = @This();
        const pending: u32 = 0;
        const delivered: u32 = 1;
        const dropped: u32 = 2;

        fn create(allocator: std.mem.Allocator) error{OutOfMemory}!*Self {
            const self = try allocator.create(Self);
            self.* = .{ .allocator = allocator };
            return self;
        }

        fn reply(self: *Self) platform.Reply(T) {
            return .{ .context = self, .deliver = &deliver, .drop = &drop };
        }

        fn deliver(context: *anyopaque, value: *const T) callconv(.c) void {
            const self: *Self = @ptrCast(@alignCast(context));
            // The value is borrowed for the call: copy what is kept.
            self.kept = copy(self.allocator, value) catch null;
            self.finish(if (self.kept != null) delivered else dropped);
        }

        fn drop(context: *anyopaque) callconv(.c) void {
            const self: *Self = @ptrCast(@alignCast(context));
            self.finish(dropped);
        }

        fn finish(self: *Self, state: u32) void {
            self.state.store(state, .release);
            futexWake(&self.state);
            self.release();
        }

        /// The answer, now the caller's (null: dropped). Waits for it.
        fn take(self: *Self) ?Kept {
            while (true) {
                const state = self.state.load(.acquire);
                if (state != pending) break;
                futexWait(&self.state, pending);
            }
            const kept = self.kept;
            self.kept = null;
            return kept;
        }

        fn release(self: *Self) void {
            if (self.refs.fetchSub(1, .acq_rel) != 1) return;
            if (self.kept) |*kept| free(self.allocator, kept);
            self.allocator.destroy(self);
        }
    };
}

fn copyPicked(allocator: std.mem.Allocator, value: *const platform.PickedFile) error{OutOfMemory}!Picked {
    return Picked.copy(allocator, value);
}

fn freePicked(allocator: std.mem.Allocator, kept: *Picked) void {
    kept.deinit(allocator);
}

fn copyPickedList(allocator: std.mem.Allocator, value: *const platform.PickedFiles) error{OutOfMemory}![]Picked {
    const out = try allocator.alloc(Picked, value.len);
    var done: usize = 0;
    errdefer {
        for (out[0..done]) |*picked| picked.deinit(allocator);
        allocator.free(out);
    }
    for (value.ptr[0..value.len], out) |*source, *target| {
        target.* = try Picked.copy(allocator, source);
        done += 1;
    }
    return out;
}

fn freePickedList(allocator: std.mem.Allocator, kept: *[]Picked) void {
    for (kept.*) |*picked| picked.deinit(allocator);
    allocator.free(kept.*);
}

const ReadAnswer = struct {
    status: platform.PickedFileReadStatus,
    bytes: []u8,
};

fn copyReadAnswer(allocator: std.mem.Allocator, value: *const platform.PickedFileRead) error{OutOfMemory}!ReadAnswer {
    if (value.status != .ok) return .{ .status = value.status, .bytes = "" };
    return .{ .status = .ok, .bytes = try allocator.dupe(u8, value.bytes.slice()) };
}

fn freeReadAnswer(allocator: std.mem.Allocator, kept: *ReadAnswer) void {
    if (kept.bytes.len > 0) allocator.free(kept.bytes);
}

/// One synchronous `readPickedFile` whose bytes go straight into the
/// caller's `dest` as they are delivered (borrowed for the reply: copied
/// once, here) - `Request`'s two references and futex word, with no answer
/// of its own to allocate. `dest` is written only before `take` returns: the
/// reply is delivered or dropped once, and `take` waits for it.
const ReadIntoRequest = struct {
    allocator: std.mem.Allocator,
    dest: []u8,
    refs: std.atomic.Value(u32) = .init(2),
    state: std.atomic.Value(u32) = .init(pending),
    status: platform.PickedFileReadStatus = .not_readable,
    len: usize = 0,

    const pending: u32 = 0;
    const delivered: u32 = 1;
    const dropped: u32 = 2;

    const Answer = struct { status: platform.PickedFileReadStatus, len: usize };

    fn create(allocator: std.mem.Allocator, dest: []u8) error{OutOfMemory}!*ReadIntoRequest {
        const self = try allocator.create(ReadIntoRequest);
        self.* = .{ .allocator = allocator, .dest = dest };
        return self;
    }

    fn reply(self: *ReadIntoRequest) platform.Reply(platform.PickedFileRead) {
        return .{ .context = self, .deliver = &deliver, .drop = &drop };
    }

    fn deliver(context: *anyopaque, value: *const platform.PickedFileRead) callconv(.c) void {
        const self: *ReadIntoRequest = @ptrCast(@alignCast(context));
        self.status = value.status;
        if (value.status == .ok) {
            const bytes = value.bytes.slice();
            // More than was asked for is not an answer to this read.
            if (bytes.len > self.dest.len) {
                self.status = .not_readable;
            } else {
                @memcpy(self.dest[0..bytes.len], bytes);
                self.len = bytes.len;
            }
        }
        self.finish(delivered);
    }

    fn drop(context: *anyopaque) callconv(.c) void {
        const self: *ReadIntoRequest = @ptrCast(@alignCast(context));
        self.finish(dropped);
    }

    fn finish(self: *ReadIntoRequest, state: u32) void {
        self.state.store(state, .release);
        futexWake(&self.state);
        self.release();
    }

    /// The answer (null: dropped). Waits for it.
    fn take(self: *ReadIntoRequest) ?Answer {
        while (true) {
            const state = self.state.load(.acquire);
            if (state != pending) break;
            futexWait(&self.state, pending);
        }
        if (self.state.load(.acquire) == dropped) return null;
        return .{ .status = self.status, .len = self.len };
    }

    fn release(self: *ReadIntoRequest) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        self.allocator.destroy(self);
    }
};

const FileRequest = Request(platform.PickedFile, Picked, copyPicked, freePicked);
const DirectoryRequest = Request(platform.PickedFiles, []Picked, copyPickedList, freePickedList);
const ReadRequest = Request(platform.PickedFileRead, ReadAnswer, copyReadAnswer, freeReadAnswer);

fn userFile(allocator: std.mem.Allocator, browser: *platform.BrowserPlatform, path: []const u8) error{OutOfMemory}!?Picked {
    const request = try FileRequest.create(allocator);
    defer request.release();
    platform.userFile(browser, platform.Str.from(path), request.reply());
    return request.take();
}

fn userDirectory(allocator: std.mem.Allocator, browser: *platform.BrowserPlatform, path: []const u8) error{OutOfMemory}!?[]Picked {
    const request = try DirectoryRequest.create(allocator);
    defer request.release();
    platform.userDirectory(browser, platform.Str.from(path), request.reply());
    return request.take();
}

// ---------------------------------------------------------------------------
// File-backed BlobData sources (Blink FileStreamReader / FileToken model)
// ---------------------------------------------------------------------------

/// Owns a platform `FileToken` until the last `file.FileBacking` reference
/// drops (from any thread), releasing it via `platform.releasePickedFile`.
///
/// Its token is the store platform's (platform_state.storeOf) and its memory
/// the Profile's when the page's Browser shares a Profile (lane conc1 B5a,
/// [ruling conc1-31]): the File's data may then reach another Browser of
/// the Profile - in a BroadcastChannel message, a blob URL's entry - and be
/// read there after this Browser ended, as Chromium keeps a chosen file's
/// blob item in the browser context's BlobStorageContext, not in the
/// renderer that chose it (BlobRegistryImpl::Register, file.BlobData.
/// copyForRegistry). A Browser with no Profile keeps both, as before.
const PlatformFileBacking = struct {
    allocator: std.mem.Allocator,
    browser: *platform.BrowserPlatform,
    token: platform.FileToken,

    const ops: blob_bytes.FileSourceOps = .{
        .read = &read,
        .read_as_is = &readAsIs,
        .read_into = &readInto,
        .release = &release,
    };

    fn read(ctx: *anyopaque, offset: u64, length: u32, allocator: std.mem.Allocator) blob_bytes.FileReadError![]u8 {
        return readPicked(ctx, offset, length, .snapshot, allocator);
    }

    /// The file as it now is, for an upload or IndexedDB's store
    /// (dom.blob_bytes.readModeFor; the user's ruling blobsrc2-9).
    fn readAsIs(ctx: *anyopaque, offset: u64, length: u32, allocator: std.mem.Allocator) blob_bytes.FileReadError![]u8 {
        return readPicked(ctx, offset, length, .unchecked, allocator);
    }

    fn readPicked(ctx: *anyopaque, offset: u64, length: u32, mode: platform.PickedFileReadMode, allocator: std.mem.Allocator) blob_bytes.FileReadError![]u8 {
        const self: *PlatformFileBacking = @ptrCast(@alignCast(ctx));
        const request = try ReadRequest.create(allocator);
        defer request.release();
        platform.readPickedFile(self.browser, self.token, offset, length, mode, request.reply());
        const answer = request.take() orelse return error.NotReadableError;
        return switch (answer.status) {
            .ok => if (answer.bytes.len == 0) try allocator.alloc(u8, 0) else answer.bytes,
            .not_found => error.NotFoundError,
            .not_readable => error.NotReadableError,
        };
    }

    /// A read straight into `dest`: the platform's bytes, borrowed for its
    /// reply, are copied once, into their place (lane blobsrc2, finding 3b:
    /// a chunked read of a large file no longer copies each chunk twice).
    fn readInto(ctx: *anyopaque, offset: u64, dest: []u8, mode: blob_bytes.ReadMode) blob_bytes.FileReadError!usize {
        const self: *PlatformFileBacking = @ptrCast(@alignCast(ctx));
        const request = try ReadIntoRequest.create(self.allocator, dest);
        defer request.release();
        const length: u32 = @intCast(@min(dest.len, std.math.maxInt(u32)));
        platform.readPickedFile(self.browser, self.token, offset, length, switch (mode) {
            .snapshot => .snapshot,
            .as_is => .unchecked,
        }, request.reply());
        const answer = request.take() orelse return error.NotReadableError;
        return switch (answer.status) {
            .ok => answer.len,
            .not_found => error.NotFoundError,
            .not_readable => error.NotReadableError,
        };
    }

    fn release(ctx: *anyopaque) void {
        const self: *PlatformFileBacking = @ptrCast(@alignCast(ctx));
        platform.releasePickedFile(self.browser, self.token);
        self.allocator.destroy(self);
    }
};

/// Backing for a path that did not exist when passed to DOM.setFileInputFiles:
/// size is 0 (matching Blink's File::CreateForUserProvidedFile), and any read
/// fails with `NotFoundError`. Holds no `FileToken`.
const missing_sentinel: u8 = 0;
const missing_file_ops: blob_bytes.FileSourceOps = .{
    .read = &readMissing,
    .release = &releaseMissing,
};

fn readMissing(_: *anyopaque, _: u64, _: u32, _: std.mem.Allocator) blob_bytes.FileReadError![]u8 {
    return error.NotFoundError;
}

fn releaseMissing(_: *anyopaque) void {}

// ---------------------------------------------------------------------------
// The Files
// ---------------------------------------------------------------------------

/// The lazy file-backed File for `picked`: takes ownership of `picked.token`
/// (releasing it on any error before the File takes ownership, or when the
/// File's last BlobData reference drops). Does NOT read bytes at selection.
/// `browser` holds the token and `sources` is the memory of its backing
/// (`setFilesFromPaths`); the File and its BlobData are `allocator`'s, the
/// realm's.
fn fileOfPicked(realm: runtime.Context, allocator: std.mem.Allocator, sources: std.mem.Allocator, browser: *platform.BrowserPlatform, picked: *const Picked) !*runtime.Instance {
    var token_owned = true;
    errdefer if (token_owned) platform.releasePickedFile(browser, picked.token);

    const backing_ctx = try sources.create(PlatformFileBacking);
    backing_ctx.* = .{
        .allocator = sources,
        .browser = browser,
        .token = picked.token,
    };
    const backing = blob_bytes.FileBacking.init(sources, backing_ctx, &PlatformFileBacking.ops, picked.size, picked.modified_ns) catch |err| {
        sources.destroy(backing_ctx);
        return err;
    };
    // `backing` now owns `backing_ctx` and `picked.token`.
    token_owned = false;
    defer backing.release();

    const mime_type = if (picked.mime_type.len != 0) picked.mime_type else wellKnownTypeForName(picked.name);
    const blob_data = try blob_bytes.BlobData.initFile(allocator, backing, mime_type);
    errdefer blob_data.deinit();

    return blob_bytes.createFileFromData(
        realm,
        blob_data,
        picked.name,
        @divFloor(picked.modified_ns, std.time.ns_per_ms),
        picked.relative_path,
    );
}

/// The File for the host's `path`: a lazy file-backed File for the platform's
/// picked file, or - a path that names none - a 0-byte File whose read fails
/// with `NotFoundError` (Blink's File::CreateForUserProvidedFile).
fn fileOfPath(realm: runtime.Context, allocator: std.mem.Allocator, sources: std.mem.Allocator, browser: *platform.BrowserPlatform, path: []const u8) !*runtime.Instance {
    var picked = (try userFile(allocator, browser, path)) orelse {
        const name = std.fs.path.basename(path);
        const backing = try blob_bytes.FileBacking.init(sources, @constCast(&missing_sentinel), &missing_file_ops, 0, 0);
        defer backing.release();
        const blob_data = try blob_bytes.BlobData.initFile(allocator, backing, wellKnownTypeForName(name));
        errdefer blob_data.deinit();
        return blob_bytes.createFileFromData(realm, blob_data, name, null, "");
    };
    defer picked.deinit(allocator);
    return fileOfPicked(realm, allocator, sources, browser, &picked);
}

// ---------------------------------------------------------------------------
// The selection
// ---------------------------------------------------------------------------

/// Blink's FileInputType::SetFilesFromPaths(paths) on `input` (an input in
/// the File Upload state): nothing for no paths; with webkitdirectory, the
/// files of the directory `paths[0]` (SetFilesFromDirectory); else a File
/// per path - only the first without `multiple` - then
/// SetFilesAndDispatchEvents.
pub fn setFilesFromPaths(input: *runtime.Instance, paths: []const []const u8) !void {
    if (paths.len == 0) return;
    const realm = input.ctx;
    // Files are made, and the list handed on, through the realm's engine.
    if (!realm.hasEngine()) return error.NoEngine;
    const allocator = realm.allocator;
    // Who keeps the chosen files: the store platform holds their tokens, and
    // the Profile's memory - or the Browser's, with no Profile - their
    // sources (`PlatformFileBacking`).
    const browser = platform_state.storeOf(realm) orelse return error.NoPlatform;
    const sources = dom.browser_state.profileAllocatorOf(realm) orelse allocator;
    const list = try interfaces.FileList.init(allocator, realm);
    const list_generation = runtime.SlabAllocator.generationOf(list);
    // Set as the input's files below, the list is the input's; otherwise
    // (an unchanged selection) it goes here.
    defer list.releaseIfUnwrapped(list_generation);

    if (try hasAttribute(input, "webkitdirectory")) {
        if (try userDirectory(allocator, browser, paths[0])) |found| {
            var files = found;
            defer freePickedList(allocator, &files);
            var consumed: usize = 0;
            errdefer for (files[consumed..]) |*remaining| platform.releasePickedFile(browser, remaining.token);
            for (files) |*picked| {
                // `fileOfPicked` always consumes (takes or releases) `picked.token`.
                consumed += 1;
                try appendFile(list, try fileOfPicked(realm, allocator, sources, browser, picked));
            }
        }
    } else {
        const count = if (try hasAttribute(input, "multiple")) paths.len else 1;
        for (paths[0..count]) |path| try appendFile(list, try fileOfPath(realm, allocator, sources, browser, path));
    }
    try setFilesAndDispatchEvents(input, list);
}

fn appendFile(list: *runtime.Instance, file: *runtime.Instance) !void {
    const generation = runtime.SlabAllocator.generationOf(file);
    // The list keeps it from here (an edge, dom.file_lists.append).
    defer file.releaseIfUnwrapped(generation);
    try dom.file_lists.append(list, file);
}

fn hasAttribute(element: *runtime.Instance, comptime name: []const u8) !bool {
    return interfaces.Element.call_hasAttribute(element, runtime.DOMString.initInterned(name));
}

/// Blink's SetFilesAndDispatchEvents: the input's files become `list`, and
/// `input` then `change` are fired (bubbling; input composed too) - when the
/// selection changed (FileInputType::SetFiles: another length, or a file not
/// the same as the one at its index); otherwise `cancel` (bubbling).
fn setFilesAndDispatchEvents(input: *runtime.Instance, list: *runtime.Instance) !void {
    if (!try selectionChanged(input, list)) {
        try form_associated.fireSimpleEvent(input, "cancel", .{ .bubbles = true });
        return;
    }
    try interfaces.HTMLInputElement.set_files(input, list);
    try form_associated.fireSimpleEvent(input, "input", .{ .bubbles = true, .composed = true });
    try form_associated.fireSimpleEvent(input, "change", .{ .bubbles = true });
}

/// Whether `list` differs from `input`'s files. Blink's File::HasSameSource
/// compares the files' paths, which a File here does not keep: the name,
/// relative path, size and modification time stand for it.
fn selectionChanged(input: *runtime.Instance, list: *runtime.Instance) !bool {
    const current = (try interfaces.HTMLInputElement.get_files(input)) orelse return true;
    const count = try interfaces.FileList.get_length(list);
    if (count != try interfaces.FileList.get_length(current)) return true;
    for (0..count) |index| {
        const a = (try interfaces.FileList.call_item(list, @intCast(index))) orelse return true;
        const b = (try interfaces.FileList.call_item(current, @intCast(index))) orelse return true;
        if (!try sameFile(a, b)) return true;
    }
    return false;
}

fn sameFile(a: *runtime.Instance, b: *runtime.Instance) !bool {
    // File's name getter answers its own name, borrowed (interned).
    if (!std.mem.eql(u8, (try interfaces.File.get_name(a)).asSlice(), (try interfaces.File.get_name(b)).asSlice())) return false;
    // webkitRelativePath answers a copy the caller frees.
    const a_path = try interfaces.File.get_webkitRelativePath(a);
    defer a.ctx.allocator.free(a_path);
    const b_path = try interfaces.File.get_webkitRelativePath(b);
    defer b.ctx.allocator.free(b_path);
    if (!std.mem.eql(u8, a_path, b_path)) return false;
    if (try interfaces.File.get_lastModified(a) != try interfaces.File.get_lastModified(b)) return false;
    return try interfaces.Blob.get_size(a) == try interfaces.Blob.get_size(b);
}

test "a chosen file's type comes from Chrome's well-known tables, the first match winning, and is empty otherwise" {
    try std.testing.expectEqualStrings("image/png", wellKnownTypeForName("photo.PNG"));
    try std.testing.expectEqualStrings("text/javascript", wellKnownTypeForName("a.b.js"));
    try std.testing.expectEqualStrings("video/webm", wellKnownTypeForName("clip.webm"));
    try std.testing.expectEqualStrings("image/x-icon", wellKnownTypeForName("favicon.ico"));
    try std.testing.expectEqualStrings("text/markdown", wellKnownTypeForName("README.md"));
    try std.testing.expectEqualStrings("", wellKnownTypeForName("Makefile"));
    try std.testing.expectEqualStrings("", wellKnownTypeForName("data.unknownext"));
}
