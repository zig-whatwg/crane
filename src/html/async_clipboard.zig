//! Clipboard API and events 7 "Asynchronous Clipboard API" and 9 "Permissions
//! API Integration" (specs/w3c/clipboard-apis.md): navigator.clipboard's
//! read(), readText(), write() and writeText(), and ClipboardItem's
//! constructor, types, getType() and supports() - the steps the Clipboard and
//! ClipboardItem impls run, here because both reach them (AGENTS.md "The
//! impls boundary", rule 3). The clipboard itself is the platform's, through
//! the protocol only (execcommand/clipboard_platform.zig, docs/
//! platform-protocol.md 6.10.6): kit/memory_clipboard per Browser on every
//! built-in platform (D2), a host's own clipboard if it supplies one.
//!
//! Where the browsers differ from the spec text, or from each other, this
//! follows [ruling clip1-1] (the integrator, 2026-12-05; golden rule 2 per
//! mechanism) - each deviation is stated at its step with the engine code
//! read: Chromium c58e29b17d (third_party/blink/renderer/modules/clipboard/
//! clipboard_promise.cc, clipboard_item.cc), Gecko e3e659aa94
//! (mozilla-firefox/firefox dom/events/Clipboard.cpp, ClipboardItem.cpp,
//! widget/nsBaseClipboard.cpp), WebKit 7d7bc4b122 (Source/WebCore/Modules/
//! async-clipboard/Clipboard.cpp, ClipboardItem.cpp,
//! ClipboardItemBindingsDataSource.cpp), and wpt.fyi's stable runs at WPT
//! 76f161bdd1 (2026-12-04): Chrome 158 run 5104375509549056, Firefox 161 run
//! 4826600915599360, Safari 27.2 run 5112669024288768.
//!
//! The asynchronous shape (contract section 4): a write does not wait for the
//! platform - Blink resolves once its CommitWrite is sent (clipboard_promise.cc
//! HandleWriteTextWithPermission), as clipboard_platform.write already does
//! for execCommand. A read takes a Reply whose deliver or drop copies what it
//! keeps and posts to the reading realm's event loop (its TaskSink; on the
//! agent's own thread directly, as kit/memory_clipboard answers inside the
//! call); there the Window is checked by its slab generation - the shape of
//! geolocation's PlatformReplyCtx - before a global task on the clipboard task
//! source settles the promise, whose capability that task owns, as
//! Permissions.query's QueryTask does. getType's stale check (7.2.3 step
//! 8.1.1) is a synchronous step, so it reads the clipboard with section 4's
//! pause (clipboard_platform.read).
//!
//! lint-impls: hook for ClipboardItem

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const engine = @import("engine");
const dom = @import("dom");
const platform = @import("platform");
const mimesniff = @import("mimesniff");
const platform_state = @import("platform_state.zig");
const user_activation = @import("user_activation.zig");
const clipboard_platform = @import("execcommand/clipboard_platform.zig");
const platform_reply_link = @import("platform_reply_link.zig");
const sanitizer = @import("sanitizer.zig");
const dom_parser = @import("dom_parser.zig");
const serialization = @import("serialization.zig");

const Allocator = std.mem.Allocator;
const Instance = runtime.Instance;
const JSValue = runtime.JSValue;
const Hook = dom.Hook;
const Part = clipboard_platform.Part;
const log = std.log.scoped(.async_clipboard);

// ============================================================================
// The clipboard's format names (Appendix A)
// ============================================================================

// "os specific well-known format" and "well-known mime type from os specific
// format" on Linux, ChromeOS and Android: the MIME types themselves - the
// names kit/memory_clipboard keeps, and those execCommand's copy writes.
const text_plain = "text/plain";
const text_html = "text/html";
const image_png = "image/png";
const image_svg = "image/svg+xml";

/// "os specific custom map name" on Linux.
const custom_map_name = "application/web;type=\"custom/formatmap\"";
/// "os specific custom name" on Linux, to which a web custom format's index
/// is appended. The spec text leaves the parameter's quoted string open;
/// Blink closes it (ui/base/clipboard/clipboard_constants.cc
/// kWebClipboardFormatPrefix, with the index and a closing quote).
const custom_name_prefix = "application/web;type=\"custom/format";

/// "write web custom formats" step 4.6: at most 100 (Blink's
/// kMaxRegisteredFormats, Gecko's kMaxCustomFormats).
const max_custom_formats = 100;

/// "os specific well-known format" given a MIME type's essence: the
/// platform's name for it, or null when it has none (a custom format).
fn wellKnownFormat(essence: []const u8) ?[]const u8 {
    inline for (.{ text_plain, text_html, image_png, image_svg }) |known| {
        if (std.mem.eql(u8, essence, known)) return known;
    }
    return null;
}

/// "well-known mime type from os specific format": the MIME type of a
/// platform format name, or null.
fn wellKnownMimeType(name: []const u8) ?[]const u8 {
    return wellKnownFormat(name);
}

// ============================================================================
// MIME types
// ============================================================================

/// A parsed MIME type, serialized (MIME Sniffing 4.6). OWNED.
const Mime = struct {
    serialized: []u8,
    /// The essence's length: `serialized[0..essence_len]` is "type/subtype".
    essence_len: usize,
    has_parameters: bool,

    fn essence(self: Mime) []const u8 {
        return self.serialized[0..self.essence_len];
    }

    fn deinit(self: Mime, allocator: Allocator) void {
        allocator.free(self.serialized);
    }
};

/// MIME Sniffing "parse a MIME type" given `input`, serialized; null on
/// failure.
fn parseMime(allocator: Allocator, input: []const u8) error{OutOfMemory}!?Mime {
    var parsed = (mimesniff.parseMimeType(allocator, input) catch return error.OutOfMemory) orelse return null;
    defer parsed.deinit();
    const serialized = mimesniff.serializeMimeTypeToBytes(allocator, parsed) catch return error.OutOfMemory;
    return .{
        .serialized = @constCast(serialized),
        // The essence's type and subtype are tokens: the first ';' ends it.
        .essence_len = std.mem.indexOfScalar(u8, serialized, ';') orelse serialized.len,
        .has_parameters = parsed.parameters.entries.items().len > 0,
    };
}

const web_prefix = "web ";

// ============================================================================
// Clipboard items (7.2)
// ============================================================================

/// [PresentationStyle] (7.2).
pub const PresentationStyle = enum { unspecified, @"inline", attachment };

/// A representation (7.2): a MIME type, an isCustom flag and data.
pub const Representation = struct {
    /// [MIME type], serialized, without "web " - or, for a key that is no
    /// MIME type, the key itself ([ruling clip1-1] R10, below). OWNED.
    mime_type: []u8,
    /// [isCustom]: a web custom format.
    is_custom: bool,
    /// [data]: the representation's promise, traced from its ClipboardItem;
    /// null for a ClipboardItem read() made, whose data waits on the system
    /// clipboard until getType() asks (7.3.1 step 4.6.2.5's note).
    data: ?engine.TracedValueHold = null,
};

/// getType's "representations with resolvers" entry: a key and the promise
/// the first call for it returned.
const Resolver = struct {
    key: []u8,
    promise: engine.TracedValueHold,
};

/// A ClipboardItem object's state (7.2): its clipboard item (the
/// representations and presentation style), its types array, its clipboard
/// change count at read, its unsanitized MIME types and its representations
/// with resolvers. Owned by the ClipboardItem; every engine value it keeps is
/// traced from that object (`trace`).
pub const Item = struct {
    allocator: Allocator,
    presentation_style: PresentationStyle = .unspecified,
    representations: std.ArrayListUnmanaged(Representation) = .empty,
    /// The types array: a FrozenArray<DOMString>, the same object each time.
    types_array: ?engine.TracedValueHold = null,
    /// "clipboard change count at read": null for a constructed item.
    change_count_at_read: ?u64 = null,
    /// A read() item's "originating system clipboard item": its index among
    /// the items that read delivered.
    originating_item: usize = 0,
    /// Its unsanitized MIME types hold text/html (the only optional
    /// unsanitized data type).
    unsanitized_html: bool = false,
    resolvers: std.ArrayListUnmanaged(Resolver) = .empty,

    pub fn init(allocator: Allocator) Item {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Item) void {
        for (self.representations.items) |representation| {
            self.allocator.free(representation.mime_type);
            if (representation.data) |data| data.release();
        }
        self.representations.deinit(self.allocator);
        if (self.types_array) |array| array.release();
        self.types_array = null;
        for (self.resolvers.items) |resolver| {
            self.allocator.free(resolver.key);
            resolver.promise.release();
        }
        self.resolvers.deinit(self.allocator);
    }

    /// The ClipboardItem's VTable.trace_held_nodes: every value it keeps.
    pub fn trace(self: *const Item, tracer: *engine.Tracer) void {
        for (self.representations.items) |representation| {
            if (representation.data) |data| data.trace(tracer);
        }
        if (self.types_array) |array| array.trace(tracer);
        for (self.resolvers.items) |resolver| resolver.promise.trace(tracer);
    }
};

/// What ClipboardItem supplies: read() makes ClipboardItems (7.2 "create a
/// ClipboardItem object") and write() reads their clipboard items - steps
/// with no IDL member.
pub const ItemSteps = struct {
    /// A new ClipboardItem in `realm` with an empty clipboard item.
    create: *const fn (realm: runtime.Context) anyerror!*Instance,
    /// The clipboard item of `object`, or null when it is no ClipboardItem.
    itemOf: *const fn (object: *Instance) ?*Item,
};

var item_steps: Hook(?ItemSteps) = .init(null);

/// Called by ClipboardItem's installHooks, once, at process start.
pub fn installItemSteps(steps: ItemSteps) void {
    item_steps.install(steps);
}

/// The new ClipboardItem constructor steps (7.2) for `object` - this - whose
/// clipboard item is `item`. `items` is the record<DOMString,
/// ClipboardItemData> argument as the binding passed it, unconverted.
pub fn construct(object: *Instance, item: *Item, items: JSValue, presentation_style: PresentationStyle) !void {
    const realm = object.ctx;
    const allocator = item.allocator;
    // WebIDL 3.2.25, the record conversion: "If Type(O) is not Object, throw
    // a TypeError"; each own enumerable string key, its value got and
    // converted to Promise<(DOMString or Blob)> - "a promise resolved with"
    // it (3.2.23). EnumerableOwnProperties asks every key's descriptor before
    // the first Get; only a Proxy could tell.
    if (engine.typeOf(realm, items) != .object) return error.TypeError;
    const keys = try engine.enumerableOwnPropertyKeys(realm, items, allocator);
    defer {
        for (keys) |key| allocator.free(key);
        allocator.free(keys);
    }
    var promises: std.ArrayListUnmanaged(engine.Owned) = .empty;
    defer {
        for (promises.items) |promise| promise.release();
        promises.deinit(allocator);
    }
    for (keys) |key| {
        const value = try engine.getProperty(realm, items, key);
        defer value.release();
        const promise = try engine.createResolvedPromise(realm, value.borrow());
        errdefer promise.release();
        try promises.append(allocator, promise);
    }
    // 1. "If items is empty, then throw a TypeError."
    if (keys.len == 0) return error.TypeError;
    // 2-4. The presentation style (the dictionary member's default is
    // "unspecified") on a new clipboard item.
    item.presentation_style = presentation_style;
    // 5. "Let types be a list of DOMString."
    var type_list: std.ArrayListUnmanaged([]u8) = .empty;
    defer {
        for (type_list.items) |name| allocator.free(name);
        type_list.deinit(allocator);
    }
    // 6. For each (key, value) in items:
    for (keys, promises.items) |key, promise| {
        // 6.2-6.4. A "web " prefix makes a web custom format.
        const is_custom = std.mem.startsWith(u8, key, web_prefix);
        const rest = if (is_custom) key[web_prefix.len..] else key;
        // 6.5-6.6. "Let mimeType be the result of parsing a MIME type given
        // key. If mimeType is failure, then throw a TypeError." [ruling
        // clip1-1] R10, golden rule 2 with no newer spec (the step predates
        // w3c/clipboard-apis #175): Chrome and Safari keep a key that is no
        // MIME type (Blink clipboard_item.cc Create, WebKit ClipboardItem.cpp
        // create; wpt.fyi clipboard-item.https.html "ClipboardItem() fails
        // with invalid type string": Chrome and Safari FAIL, Firefox PASS),
        // so the key stands as its own type and no write accepts it.
        const parsed = try parseMime(allocator, rest);
        const mime_type = if (parsed) |mime| mime.serialized else try allocator.dupe(u8, rest);
        var mime_owned = true;
        defer if (mime_owned) allocator.free(mime_type);
        // 6.7. The same type with the same isCustom twice: a TypeError.
        for (item.representations.items) |existing| {
            if (existing.is_custom == is_custom and std.mem.eql(u8, existing.mime_type, mime_type)) return error.TypeError;
        }
        // 6.8-6.10. The representation, its data the value's promise.
        const data = try engine.keepValueTracedFor(object, realm, promise.borrow());
        item.representations.append(allocator, .{ .mime_type = mime_type, .is_custom = is_custom, .data = data }) catch |err| {
            data.release();
            return err;
        };
        mime_owned = false;
        // 6.11-6.13. Its serialization, "web " first for a custom format.
        const name = if (is_custom) try std.mem.concat(allocator, u8, &.{ web_prefix, mime_type }) else try allocator.dupe(u8, mime_type);
        type_list.append(allocator, name) catch |err| {
            allocator.free(name);
            return err;
        };
    }
    // 7. The types array: a frozen array of types.
    try setTypes(object, item, type_list.items);
}

/// Set `item`'s types array to a frozen array of `names`.
fn setTypes(object: *Instance, item: *Item, names: []const []const u8) !void {
    const realm = object.ctx;
    const values = try item.allocator.alloc(JSValue, names.len);
    defer item.allocator.free(values);
    for (names, values) |name, *value| value.* = JSValue.fromStringRef(name);
    const array = try engine.createFrozenArray(realm, values);
    defer array.release();
    const held = try engine.keepValueTracedFor(object, realm, array.borrow());
    if (item.types_array) |previous| previous.release();
    item.types_array = held;
}

/// 7.2.2 "The types getter steps are to return this's types array."
pub fn types(object: *Instance, item: *Item) !JSValue {
    const array = item.types_array orelse return JSValue.jsUndefined;
    return (try engine.retainValue(object.ctx, array.value())).take();
}

/// 7.2.4 supports(type): whether `type` is a mandatory or optional data
/// type. Golden rule 2's newer-spec case ([ruling clip1-1] R9): text/uri-list
/// and image/svg+xml joined the optional types in w3c/clipboard-apis #192
/// (2023-09; image/svg+xml written by #216, 2024-06), which Safari (uri-list)
/// and Chrome (svg) ship. A web custom format is "web " and a MIME type with
/// no parameters - Blink clipboard_item.cc supports and Gecko
/// ClipboardItem.cpp Supports both refuse "web foo/bar;foo=1", and the spec's
/// own types are matched exactly ("text/plain;foo=1" is none of them).
pub fn supports(allocator: Allocator, type_name: []const u8) !bool {
    // 1. The mandatory and optional data types.
    inline for (.{ text_plain, text_html, image_png, "text/uri-list", image_svg }) |known| {
        if (std.mem.eql(u8, type_name, known)) return true;
    }
    if (!std.mem.startsWith(u8, type_name, web_prefix)) return false;
    const mime = (try parseMime(allocator, type_name[web_prefix.len..])) orelse return false;
    defer mime.deinit(allocator);
    return !mime.has_parameters;
}

/// 7.2.3 getType(type) of `object`, whose clipboard item is `item`.
pub fn getType(object: *Instance, item: *Item, type_arg: []const u8) !JSValue {
    // 1. "Let realm be this's relevant realm."
    const realm = object.ctx;
    const allocator = item.allocator;
    // 2-3. A "web " prefix asks for a web custom format.
    const is_custom = std.mem.startsWith(u8, type_arg, web_prefix);
    const rest = if (is_custom) type_arg[web_prefix.len..] else type_arg;
    // 4-5. "If mimeType is failure, then throw a TypeError" - [ruling
    // clip1-1] R10: Chrome and Safari answer NotFoundError (Blink
    // clipboard_item.cc getType, WebKit ClipboardItemBindingsDataSource.cpp
    // getType find no such type), Firefox throws; no newer spec - the
    // majority.
    const mime = (try parseMime(allocator, rest)) orelse return rejectedNow(realm, "NotFoundError", "The type was not found");
    defer mime.deinit(allocator);
    // 6-7. The item's representations; p, a new promise in realm.
    var capability = try engine.createPromise(realm);
    var capability_owned = true;
    defer if (capability_owned) engine.releasePromiseCapability(&capability);
    const promise = try engine.retainValue(realm, capability.promiseValue() orelse return error.InvalidStateError);
    var promise_owned = true;
    defer if (promise_owned) promise.release();
    // 8. The representation of mimeType and isCustom.
    for (item.representations.items) |representation| {
        if (representation.is_custom != is_custom or !std.mem.eql(u8, representation.mime_type, mime.serialized)) continue;
        if (item.change_count_at_read) |count_at_read| {
            // 8.1.1-8.1.2: an item read() made.
            capability_owned = false;
            promise_owned = false;
            return getReadType(object, item, count_at_read, mime, is_custom, capability, promise);
        }
        // 8.1.3-8.1.4: react to the representation's data.
        const data = representation.data orelse break;
        const reaction = try allocator.create(TypeReaction);
        reaction.* = .{
            .allocator = allocator,
            .realm = realm,
            .capability = capability,
            .blob_type = undefined,
        };
        // A DOMString's Blob takes the type as getType was asked for it,
        // "web " included for a custom format - spec text: "mimeType,
        // serialized", without it. All three browsers keep the prefix
        // (wpt.fyi clipboard-item.https.html "getType(DOMString web custom
        // format type) converts DOMString to Blob": PASS in Chrome, Firefox
        // and Safari), golden rule 2.
        reaction.blob_type = (if (is_custom) std.mem.concat(allocator, u8, &.{ web_prefix, mime.serialized }) else allocator.dupe(u8, mime.serialized)) catch |err| {
            allocator.destroy(reaction);
            return err;
        };
        capability_owned = false;
        engine.reactToPromise(realm, data.value(), &TypeReaction.steps, reaction) catch |err| {
            capability_owned = true;
            reaction.capability_moved = true;
            reaction.destroy();
            return err;
        };
        // 8.1.5. "Return p."
        promise_owned = false;
        return promise.take();
    }
    // 9-10. No such representation: NotFoundError.
    try rejectWith(&capability, realm, "NotFoundError", "The type was not found");
    promise_owned = false;
    return promise.take();
}

/// getType's reaction to a constructed item's representation (7.2.3 step
/// 8.1.4): it owns p's capability.
const TypeReaction = struct {
    allocator: Allocator,
    realm: runtime.Context,
    capability: engine.PromiseCapability,
    /// The Blob type for a DOMString value. OWNED.
    blob_type: []u8,
    /// The capability went back to the caller (a failed reactToPromise).
    capability_moved: bool = false,

    const steps: engine.PromiseReactionSteps = .{ .fulfilled = fulfilled, .rejected = rejected, .dropped = dropped };

    fn fulfilled(data: ?*anyopaque, value: JSValue) void {
        const self: *TypeReaction = @ptrCast(@alignCast(data.?));
        defer self.destroy();
        // 8.1.4.1.2. A Blob resolves p itself.
        if (blobOf(self.realm, value) != null) {
            engine.resolvePromise(&self.capability, value) catch {};
            return;
        }
        // 8.1.4.1.1. A DOMString: its UTF-8 bytes in a Blob of the type.
        const text = engine.convertToDOMString(self.realm, value, self.allocator) catch {
            rejectWith(&self.capability, self.realm, "NotFoundError", "The representation's data is not a DOMString or Blob") catch {};
            return;
        };
        defer self.allocator.free(text);
        const blob = dom.blob_bytes.createWithType(self.realm, text, self.blob_type) catch return;
        engine.resolvePromise(&self.capability, JSValue.fromInstance(blob)) catch {};
    }

    fn rejected(data: ?*anyopaque, reason: JSValue) void {
        _ = reason;
        const self: *TypeReaction = @ptrCast(@alignCast(data.?));
        defer self.destroy();
        // 8.1.4.2. NotFoundError. [ruling clip1-1] R9: the browsers all
        // differ (Blink keeps the reason, Gecko DataError, WebKit
        // AbortError) - the spec.
        rejectWith(&self.capability, self.realm, "NotFoundError", "The representation's data was rejected") catch {};
    }

    fn dropped(data: ?*anyopaque) void {
        const self: *TypeReaction = @ptrCast(@alignCast(data.?));
        self.destroy();
    }

    fn destroy(self: *TypeReaction) void {
        if (!self.capability_moved) engine.releasePromiseCapability(&self.capability);
        self.allocator.free(self.blob_type);
        self.allocator.destroy(self);
    }
};

/// 7.2.3 steps 8.1.1-8.1.2 for an item read() made, with p's `capability`
/// (taken) and `promise` (taken): the stale check, the cached promise, the
/// system clipboard's data.
fn getReadType(object: *Instance, item: *Item, count_at_read: u64, mime: Mime, is_custom: bool, capability_in: engine.PromiseCapability, promise: engine.Owned) !JSValue {
    const realm = object.ctx;
    const allocator = item.allocator;
    var capability = capability_in;
    var capability_owned = true;
    defer if (capability_owned) engine.releasePromiseCapability(&capability);
    errdefer promise.release();
    // 8.1.1. "If ... the current clipboard change count is not equal to
    // this's clipboard change count at read, then reject p with an
    // InvalidStateError" - a synchronous step over the asynchronous
    // platform: read the clipboard now, pausing (contract section 4), and
    // keep what it holds for 8.1.2.4's read, which it makes.
    var contents = (try clipboard_platform.read(realm, allocator, false, &.{})) orelse {
        try rejectWith(&capability, realm, "InvalidStateError", "The clipboard cannot be read");
        return promise.take();
    };
    defer contents.deinit();
    if (contents.change_count != count_at_read) {
        try rejectWith(&capability, realm, "InvalidStateError", "Clipboard data has changed");
        return promise.take();
    }
    // 8.1.2.1. The key: mimeType's essence, "web " first when isCustom.
    const key = if (is_custom) try std.mem.concat(allocator, u8, &.{ web_prefix, mime.essence() }) else try allocator.dupe(u8, mime.essence());
    var key_owned = true;
    defer if (key_owned) allocator.free(key);
    // 8.1.2.2. A promise for the key already: that one.
    for (item.resolvers.items) |resolver| {
        if (!std.mem.eql(u8, resolver.key, key)) continue;
        const cached = try engine.retainValue(realm, resolver.promise.value());
        promise.release();
        return cached.take();
    }
    // 8.1.2.3. "Set this's representations with resolvers[key] to p."
    const held = try engine.keepValueTracedFor(object, realm, promise.borrow());
    item.resolvers.append(allocator, .{ .key = key, .promise = held }) catch |err| {
        held.release();
        return err;
    };
    key_owned = false;
    // 8.1.2.4. In parallel - the read made above: the representation's data
    // from the originating system clipboard item, in a global task on the
    // clipboard task source.
    const task = try SettleTask.create(allocator, object, capability);
    capability_owned = false;
    task.payload = settleReadType(realm, allocator, &contents, item, mime, is_custom) catch |err| {
        task.destroy();
        return err;
    };
    task.queue(.clipboard);
    return promise.take();
}

/// 7.2.3 step 8.1.2.4's steps 3-10 over the clipboard's `contents`: the
/// Blob's bytes and type, or the rejection.
fn settleReadType(realm: runtime.Context, allocator: Allocator, contents: *const clipboard_platform.Contents, item: *const Item, mime: Mime, is_custom: bool) !Payload {
    // 3-4. The platform's name for the format: a custom format's from the
    // custom map, a well-known one's from its MIME type.
    var map_name: ?[]u8 = null;
    defer if (map_name) |name| allocator.free(name);
    const format_name: []const u8 = if (is_custom) blk: {
        // 3.1-3.5. The map representation, its JSON, the type's name.
        const map = findPart(contents, item.originating_item, custom_map_name) orelse return Payload.rejection("NotFoundError", "The type was not found");
        map_name = (try customFormatName(allocator, map, mime.serialized)) orelse return Payload.rejection("NotFoundError", "The type was not found");
        break :blk map_name.?;
    } else wellKnownFormat(mime.essence()) orelse return Payload.rejection("NotFoundError", "The type was not found");
    // 5. The system clipboard representation of that name.
    const raw = findPart(contents, item.originating_item, format_name) orelse return Payload.rejection("NotFoundError", "The type was not found");
    // 6-9. A copy, sanitized unless it is image/png or text/html asked
    // unsanitized. [ruling clip1-1] R7: Blink sanitizes text/html at read
    // (clipboard_promise.cc, unless formats.unsanitized names it); with
    // Gecko and WebKit sanitizing at write, read data is never script's
    // unsanitized markup.
    const sanitize = !is_custom and std.mem.eql(u8, mime.essence(), text_html) and !item.unsanitized_html;
    const clean = if (sanitize) try sanitizedMarkupBytes(realm, allocator, raw) else try allocator.dupe(u8, raw);
    errdefer allocator.free(clean);
    // 10-11. A Blob of that type and data resolves p.
    const blob_type = if (is_custom) try std.mem.concat(allocator, u8, &.{ web_prefix, mime.serialized }) else try allocator.dupe(u8, mime.serialized);
    return .{ .blob = .{ .bytes = clean, .mime = blob_type } };
}

fn findPart(contents: *const clipboard_platform.Contents, item_index: usize, name: []const u8) ?[]const u8 {
    for (contents.parts.items) |part| {
        if (part.item == item_index and std.mem.eql(u8, part.mime_type, name)) return part.data;
    }
    return null;
}

/// The platform name the custom format map `map` (JSON) gives `mime_type`
/// (serialized), OWNED; null when it gives none.
fn customFormatName(allocator: Allocator, map: []const u8, mime_type: []const u8) !?[]u8 {
    var parsed = std.json.parseFromSlice(std.json.Value, allocator, map, .{}) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return null,
    };
    defer parsed.deinit();
    if (parsed.value != .object) return null;
    const value = parsed.value.object.get(mime_type) orelse return null;
    if (value != .string) return null;
    return try allocator.dupe(u8, value.string);
}

// ============================================================================
// The checks (9, and [ruling clip1-1] R1-R3, R12)
// ============================================================================

/// The clipboard permission state the Browser's store holds for this
/// realm's permission key, which the Clipboard impl reads (the permissions
/// module is not the html module's to import).
pub const PermissionState = enum { granted, denied, prompt };

const Precondition = enum { ok, no_activation, detached };

/// Whether `clipboard`'s relevant global may use the clipboard now.
///
/// - Its associated Document must be fully active ([ruling clip1-1] R12):
///   Firefox (Clipboard.cpp WriteText: "Unable to get global.") and Safari
///   (Clipboard.cpp: no frame, NotAllowedError) reject in a detached
///   document - Chrome returns no promise at all (clipboard_promise.cc
///   CreateForRead/CreateForWrite, !ContextIsValid) - and the spec's own
///   check, transient activation, can never hold there.
/// - It must have transient activation, which nothing consumes ([ruling
///   clip1-1] R2): Firefox requires it for reads (Clipboard::ReadHelper,
///   WindowContext::HasValidTransientUserGestureActivation) and writes
///   (Clipboard::Write/WriteText, nsContentUtils::IsCutCopyAllowed), Safari
///   for both (Clipboard.cpp readText/read, documentHasTransientActivation;
///   writes shouldProceedWithClipboardWrite, ClipboardAccessPolicy
///   RequiresUserGesture). Chrome asks a permission instead, auto-granted
///   only for a write with a gesture (permission_utils.cc
///   PermissionDescriptorInfoToPermissionType, CLIPBOARD_SANITIZED_WRITE).
///   That is 9.1.1 step 2 and 9.2.1 steps 3-5 with the user agent's policy
///   "{ clipboard-write, allowWithoutGesture: true } is always denied" (9).
/// - No document-focus check ([ruling clip1-1] R1): Chrome alone makes one up
///   front (clipboard_promise.cc RejectIfDocumentNotFocused); Firefox and
///   Safari do not (no newer spec - the majority over 11.2's "must not be
///   available unless ... has focus").
fn preconditions(clipboard: *Instance) Precondition {
    const window = user_activation.windowOfRealm(clipboard.ctx) orelse return .detached;
    const document = interfaces.Window.get_document(window) catch return .detached;
    if (!dom.document_activity.fullyActive(document, runtime.SlabAllocator.generationOf(document))) return .detached;
    if (!user_activation.hasTransientActivation(window)) return .no_activation;
    return .ok;
}

/// A promise of `clipboard`'s realm settled by a precondition that failed,
/// or null when they hold. A detached document's promise is rejected now -
/// a global task naming its Window would never run.
fn failedPrecondition(clipboard: *Instance, comptime what: []const u8) !?JSValue {
    switch (preconditions(clipboard)) {
        .ok => return null,
        .detached => return try rejectedNow(clipboard.ctx, "NotAllowedError", "The document is not fully active"),
        // 9.1.1 / 9.2.1 false: "queue a global task on the permission task
        // source ... to reject p with NotAllowedError". The messages are
        // Firefox's (Clipboard.cpp).
        .no_activation => return try rejectedInTask(clipboard, .permissions, "NotAllowedError", "Clipboard " ++ what ++ " was blocked due to lack of user activation."),
    }
}

/// [ruling clip1-1] R3: who confirms a read. Firefox reads data written by
/// the reader's own origin without its paste prompt
/// (widget/nsBaseClipboard.cpp GetDataSnapshot: the data principal subsumed
/// by the requester's) and Safari likewise (UIProcess/mac/WebViewImpl.mm
/// requestDOMPasteAccess: PasteboardCustomData origin equal to the page's);
/// anything else - another origin's data, data from outside the Browser, an
/// empty clipboard - waits for that prompt, which no headless UI can show:
/// refused, as the permissions contract's prompt state is headless
/// (docs/platform-protocol.md 8). A clipboard-read permission the Browser's
/// store holds decides first - granted reads, denied refuses - as Chrome's
/// CLIPBOARD_READ_WRITE permission and Gecko's exact ALLOW/DENY do.
fn readAllowed(permission: PermissionState, data_origin: []const u8, reader_origin: []const u8) bool {
    return switch (permission) {
        .granted => true,
        .denied => false,
        // An opaque origin serializes as "null" and is same origin with no
        // other.
        .prompt => data_origin.len > 0 and !std.mem.eql(u8, data_origin, "null") and std.mem.eql(u8, data_origin, reader_origin),
    };
}

// ============================================================================
// writeText (7.3.4) and write (7.3.3)
// ============================================================================

/// 7.3.4 writeText(data) on `clipboard` (this).
pub fn writeText(clipboard: *Instance, data: []const u8) !JSValue {
    // 1-2 (the promise), 3.1-3.2: the write permission.
    if (try failedPrecondition(clipboard, "write")) |rejected| return rejected;
    // 3.3. A global task on the clipboard task source: write the text and
    // resolve p.
    const allocator = clipboard.ctx.allocator;
    var capability = try engine.createPromise(clipboard.ctx);
    errdefer engine.releasePromiseCapability(&capability);
    const promise = try engine.retainValue(clipboard.ctx, capability.promiseValue() orelse return error.InvalidStateError);
    errdefer promise.release();
    const text = try allocator.dupe(u8, data);
    errdefer allocator.free(text);
    const task = try SettleTask.create(allocator, clipboard, capability);
    task.payload = .{ .write_text = text };
    task.queue(.clipboard);
    return promise.take();
}

/// One representation write() takes from its ClipboardItem, with its data's
/// promise held until the task reacts to it.
const WriteEntry = struct {
    /// The representation's MIME type (serialized, no "web "). OWNED.
    mime_type: []u8,
    is_custom: bool,
    promise: ?engine.Owned,
    /// What the promise gave: the bytes to write. OWNED.
    bytes: ?[]u8 = null,
};

/// 7.3.3 write(data) on `clipboard` (this); `data` is the sequence the
/// argument converted to, each element still to be checked a ClipboardItem.
pub fn write(clipboard: *Instance, data: []const *Instance) !JSValue {
    const realm = clipboard.ctx;
    const allocator = realm.allocator;
    // WebIDL 3.2.15, the elements of sequence<ClipboardItem>: a value that
    // does not implement ClipboardItem is a TypeError - the argument's
    // conversion, before any step (a rejected promise: write returns one).
    const item_hooks = item_steps.get() orelse return error.NotSupported;
    for (data) |object| {
        if (item_hooks.itemOf(object) == null) return error.TypeError;
    }
    // 3.1-3.2: the write permission.
    if (try failedPrecondition(clipboard, "write")) |rejected| return rejected;
    // 3.3.3. More than one item where "the current operating system does not
    // support multiple native clipboard items": the spec writes data[0];
    // [ruling clip1-1] R5, Chrome and Firefox reject (clipboard_promise.cc
    // HandleWrite "Support for multiple ClipboardItems is not implemented.",
    // Clipboard.cpp Write) where Safari writes them all - the majority.
    if (data.len > 1) return rejectedInTask(clipboard, .clipboard, "NotAllowedError", "Support for multiple ClipboardItems is not implemented.");
    var capability = try engine.createPromise(realm);
    var capability_owned = true;
    defer if (capability_owned) engine.releasePromiseCapability(&capability);
    const promise = try engine.retainValue(realm, capability.promiseValue() orelse return error.InvalidStateError);
    errdefer promise.release();
    const job = try WriteJob.create(allocator, clipboard, capability);
    capability_owned = false;
    var job_owned = true;
    defer if (job_owned) job.release();
    if (data.len == 1) {
        const item = item_hooks.itemOf(data[0]) orelse return error.TypeError;
        job.presentation_style = item.presentation_style;
        // [ruling clip1-1] R5: the types write() takes, checked before any
        // item's promise settles (Blink HandleWriteWithPermission "Type X
        // not supported on write.", Gecko GetClipboardNativeItem; Safari
        // checks none): text/plain, text/html, image/png, image/svg+xml - a
        // newer spec's (#216), which Chrome ships - and up to 100 web custom
        // formats. The spec's text/uri-list is refused by Chrome and
        // Firefox: the majority.
        var custom: usize = 0;
        for (item.representations.items) |representation| {
            const allowed = if (representation.is_custom) blk: {
                custom += 1;
                const mime = (try parseMime(allocator, representation.mime_type)) orelse break :blk false;
                defer mime.deinit(allocator);
                break :blk custom <= max_custom_formats;
            } else wellKnownFormat(representation.mime_type) != null;
            if (!allowed) {
                job.fail("NotAllowedError", "The type is not supported on write.");
                return promise.take();
            }
            const held = representation.data orelse {
                job.fail("NotAllowedError", "The item has no data.");
                return promise.take();
            };
            const kept = try engine.retainValue(realm, held.value());
            errdefer kept.release();
            const mime_type = try allocator.dupe(u8, representation.mime_type);
            errdefer allocator.free(mime_type);
            try job.entries.append(allocator, .{ .mime_type = mime_type, .is_custom = representation.is_custom, .promise = kept });
        }
    }
    // 3.3. A global task on the clipboard task source runs the rest.
    job_owned = false;
    job.queueStart();
    return promise.take();
}

/// write()'s steps from its clipboard task on (7.3.3 step 3.3): it reacts to
/// every representation's promise, then writes. Every reaction holds a
/// reference, and so does the task; the last frees the job, releasing p's
/// capability. One thread - the agent's - touches it.
const WriteJob = struct {
    allocator: Allocator,
    clipboard: *Instance,
    clipboard_generation: u64,
    realm: runtime.Context,
    window: ?*Instance,
    window_generation: u64,
    capability: engine.PromiseCapability,
    presentation_style: PresentationStyle = .unspecified,
    entries: std.ArrayListUnmanaged(WriteEntry) = .empty,
    /// One per reaction, pointing back here.
    slots: []Slot = &.{},
    refs: usize = 1,
    pending: usize = 0,
    settled: bool = false,

    const Slot = struct { job: *WriteJob, index: usize };

    fn create(allocator: Allocator, clipboard: *Instance, capability: engine.PromiseCapability) !*WriteJob {
        const self = try allocator.create(WriteJob);
        const window = user_activation.windowOfRealm(clipboard.ctx);
        self.* = .{
            .allocator = allocator,
            .clipboard = clipboard,
            .clipboard_generation = runtime.SlabAllocator.generationOf(clipboard),
            .realm = clipboard.ctx,
            .window = window,
            .window_generation = if (window) |w| runtime.SlabAllocator.generationOf(w) else 0,
            .capability = capability,
        };
        return self;
    }

    fn release(self: *WriteJob) void {
        self.refs -= 1;
        if (self.refs > 0) return;
        for (self.entries.items) |entry| {
            self.allocator.free(entry.mime_type);
            if (entry.promise) |promise| promise.release();
            if (entry.bytes) |bytes| self.allocator.free(bytes);
        }
        self.entries.deinit(self.allocator);
        self.allocator.free(self.slots);
        engine.releasePromiseCapability(&self.capability);
        self.allocator.destroy(self);
    }

    /// Reject p, once.
    fn fail(self: *WriteJob, comptime name: []const u8, comptime message: []const u8) void {
        if (self.settled) return;
        self.settled = true;
        rejectWith(&self.capability, self.realm, name, message) catch {};
    }

    fn queueStart(self: *WriteJob) void {
        const window = self.window orelse return self.release();
        runtime.global_tasks.queueGlobalTask(window, .clipboard, start, self, drop) catch start(self);
    }

    fn drop(data: ?*anyopaque) void {
        const self: *WriteJob = @ptrCast(@alignCast(data.?));
        self.release();
    }

    fn start(data: ?*anyopaque) void {
        const self: *WriteJob = @ptrCast(@alignCast(data.?));
        defer self.release();
        if (self.settled or !self.realm.hasEngine()) return;
        engine.runTaskInRealm(self.realm, startSteps, self) catch {};
    }

    /// 7.3.3 step 3.3.4.1: react to each representation's data.
    fn startSteps(data: ?*anyopaque) void {
        const self: *WriteJob = @ptrCast(@alignCast(data.?));
        if (self.entries.items.len == 0) {
            // No item: nothing to write; resolve p (3.3.5).
            self.finish();
            return;
        }
        self.slots = self.allocator.alloc(Slot, self.entries.items.len) catch return self.fail("NotAllowedError", "Out of memory.");
        self.pending = self.entries.items.len;
        for (self.entries.items, self.slots, 0..) |*entry, *slot, index| {
            slot.* = .{ .job = self, .index = index };
            const promise = entry.promise orelse continue;
            self.refs += 1;
            engine.reactToPromise(self.realm, promise.borrow(), &reaction_steps, slot) catch {
                self.refs -= 1;
                self.fail("NotAllowedError", "The item's data cannot be read.");
            };
            // The reaction holds what it needs; the promise lives on in the
            // item, or settles before anything collects it.
            promise.release();
            entry.promise = null;
        }
    }

    const reaction_steps: engine.PromiseReactionSteps = .{ .fulfilled = fulfilled, .rejected = rejected, .dropped = dropped };

    fn fulfilled(data: ?*anyopaque, value: JSValue) void {
        const slot: *Slot = @ptrCast(@alignCast(data.?));
        const self = slot.job;
        defer self.release();
        if (self.settled) return;
        const entry = &self.entries.items[slot.index];
        entry.bytes = self.bytesOf(entry, value) catch |err| {
            if (err == error.TypeMismatch) return self.fail("NotAllowedError", "The Blob's type is not the item's type.");
            return self.fail("NotAllowedError", "The item's data cannot be read.");
        };
        self.pending -= 1;
        if (self.pending == 0) self.finish();
    }

    /// 7.3.3 steps 3.3.4.1.2.1: a DOMString's UTF-8 bytes, or a Blob's -
    /// whose type must be empty or contain the item's ([ruling clip1-1] R5:
    /// Blink clipboard_promise.cc WriteClipboardItemData rejects a Blob type
    /// not containing it; Gecko Clipboard.cpp GetNativeEntry an unequal,
    /// non-empty one; WebKit checks none - the majority, case by case).
    fn bytesOf(self: *WriteJob, entry: *const WriteEntry, value: JSValue) ![]u8 {
        if (blobOf(self.realm, value)) |blob| {
            const blob_data = dom.blob_bytes.dataOf(blob) orelse return error.NotABlob;
            if (blob_data.mime_type.len > 0 and !containsIgnoreCase(blob_data.mime_type, entry.mime_type)) return error.TypeMismatch;
            var bytes = (try dom.blob_bytes.materialize(blob, self.allocator)) orelse return error.NotABlob;
            return bytes.intoOwned(self.allocator);
        }
        return engine.convertToDOMString(self.realm, value, self.allocator);
    }

    fn rejected(data: ?*anyopaque, reason: JSValue) void {
        _ = reason;
        const slot: *Slot = @ptrCast(@alignCast(data.?));
        const self = slot.job;
        defer self.release();
        // 3.3.4.1.2.2. NotAllowedError. [ruling clip1-1] R5: the browsers all
        // differ (Blink the item's reason, Gecko DataError, WebKit
        // NotAllowedError) - the spec.
        self.fail("NotAllowedError", "The item's data was rejected.");
    }

    fn dropped(data: ?*anyopaque) void {
        const slot: *Slot = @ptrCast(@alignCast(data.?));
        slot.job.release();
    }

    /// 7.3.3 steps 3.3.4.2-3.3.5: the optionally sanitized copies, then
    /// "write blobs and option to the clipboard", then resolve p.
    fn finish(self: *WriteJob) void {
        if (self.settled) return;
        if (self.entries.items.len == 0) {
            // 3.3.3-3.3.4: an empty dataList writes nothing.
            self.settled = true;
            engine.resolvePromise(&self.capability, JSValue.jsUndefined) catch {};
            return;
        }
        var arena = std.heap.ArenaAllocator.init(self.allocator);
        defer arena.deinit();
        const parts = self.cleanParts(arena.allocator()) catch |err| {
            // 7.3.3 step 3.3.4.2.4 says NotAllowedError for a sanitization
            // that did not complete; a PNG that does not decode is DataError
            // in Chrome and Firefox ([ruling clip1-4]; clipboard_promise.cc
            // "Failed to read or decode ClipboardItemData", Gecko's image
            // decode; wpt.fyi async-write-image-read-image.https.html "Verify
            // write error on malformed data" at 2358bd4835: Chrome 157 run
            // 4786307730243584 PASS, Firefox 160 run 4877168468033536 PASS,
            // Safari 27.2 run 6479119966273536 NotAllowedError) - golden rule
            // 2, the majority, for a DOMString payload too (Firefox alone
            // type-checks that one first, with TypeError).
            if (err == error.ImageNotDecoded) return self.fail("DataError", "The image could not be decoded.");
            return self.fail("NotAllowedError", "Out of memory.");
        };
        // A Window gone since: the write still reaches its Browser's
        // clipboard through the realm, as Blink's commits once sent.
        _ = clipboard_platform.write(self.realm, self.allocator, true, parts) catch return self.fail("NotAllowedError", "Out of memory.");
        self.settled = true;
        engine.resolvePromise(&self.capability, JSValue.jsUndefined) catch {};
    }

    /// The parts to write: each representation's clean copy under its
    /// platform name (Appendix A "write blobs and option to the clipboard"
    /// and "write web custom formats"), the custom format map last. The
    /// presentation style has no place on a MIME-named clipboard.
    fn cleanParts(self: *WriteJob, arena: Allocator) ![]const Part {
        var parts: std.ArrayListUnmanaged(Part) = .empty;
        var map: std.ArrayListUnmanaged(u8) = .empty;
        var custom_index: usize = 0;
        for (self.entries.items) |entry| {
            const bytes = entry.bytes orelse continue;
            if (entry.is_custom) {
                // "write web custom formats" 4.1-4.5: the indexed name, the
                // map entry (type -> name), the item under that name.
                const name = try std.fmt.allocPrint(arena, "{s}{d}\"", .{ custom_name_prefix, custom_index });
                custom_index += 1;
                try map.append(arena, if (map.items.len == 0) '{' else ',');
                try appendJsonString(arena, &map, entry.mime_type);
                try map.append(arena, ':');
                try appendJsonString(arena, &map, name);
                try parts.append(arena, .{ .mime_type = name, .data = bytes });
                continue;
            }
            const format = wellKnownFormat(entry.mime_type) orelse continue;
            // 3.3.4.2.3-3.3.4.2.4. The optionally sanitized copy.
            const clean: []const u8 = if (std.mem.eql(u8, format, text_html))
                // [ruling clip1-1] R7: Gecko (nsIParserUtils::Sanitize) and
                // WebKit (ClipboardItemBindingsDataSource.cpp
                // sanitizeDataIfNeeded) sanitize markup at write.
                try sanitizedMarkupBytes(self.realm, arena, bytes)
            else if (std.mem.eql(u8, format, image_png))
                // [ruling clip1-1] R6: all three decode a PNG at write and
                // refuse one that does not decode (DataError, as Chrome and
                // Firefox; a DOMString for image/png is decoded like any
                // bytes, as Chrome and Safari do); it is written transcoded
                // (10.3).
                try transcodePng(arena, bytes)
            else
                // [ruling clip1-1] R5: text/plain's bytes as given - Chrome
                // and Safari; Firefox UTF-8 decodes them (Appendix A step
                // 2.3), no newer spec.
                bytes;
            try parts.append(arena, .{ .mime_type = format, .data = clean });
        }
        if (map.items.len > 0) {
            try map.append(arena, '}');
            try parts.append(arena, .{ .mime_type = custom_map_name, .data = map.items });
        }
        return parts.items;
    }
};

/// `text` as a JSON string literal, appended to `out`.
fn appendJsonString(arena: Allocator, out: *std.ArrayListUnmanaged(u8), text: []const u8) !void {
    try out.append(arena, '"');
    for (text) |c| switch (c) {
        '"' => try out.appendSlice(arena, "\\\""),
        '\\' => try out.appendSlice(arena, "\\\\"),
        0...0x1f => try out.print(arena, "\\u{x:0>4}", .{c}),
        else => try out.append(arena, c),
    };
    try out.append(arena, '"');
}

// ============================================================================
// readText (7.3.2) and read (7.3.1)
// ============================================================================

/// 7.3.2 readText() on `clipboard` (this), with the clipboard-read
/// permission state the Browser's store holds.
pub fn readText(clipboard: *Instance, permission: PermissionState) !JSValue {
    // 3.1-3.2: the read permission.
    if (try failedPrecondition(clipboard, "read request")) |rejected| return rejected;
    return startRead(clipboard, .text, false, permission);
}

/// 7.3.1 read(formats) on `clipboard` (this): `unsanitized` is
/// formats["unsanitized"], or null when formats is empty.
pub fn read(clipboard: *Instance, unsanitized: ?[]const runtime.DOMString, permission: PermissionState) !JSValue {
    // 3. "If formats is not empty": each format must be an optional
    // unsanitized data type - text/html, the only one.
    var unsanitized_html = false;
    if (unsanitized) |formats| {
        for (formats) |format| {
            if (!std.mem.eql(u8, format.asSlice(), text_html)) return rejectedInTask(clipboard, .clipboard, "NotAllowedError", "The format is not an optional unsanitized data type.");
            unsanitized_html = true;
        }
    }
    // 4.1-4.2: the read permission.
    if (try failedPrecondition(clipboard, "read request")) |rejected| return rejected;
    return startRead(clipboard, .items, unsanitized_html, permission);
}

const ReadKind = enum { text, items };

fn startRead(clipboard: *Instance, kind: ReadKind, unsanitized_html: bool, permission: PermissionState) !JSValue {
    const realm = clipboard.ctx;
    const allocator = realm.allocator;
    var capability = try engine.createPromise(realm);
    var capability_owned = true;
    defer if (capability_owned) engine.releasePromiseCapability(&capability);
    const promise = try engine.retainValue(realm, capability.promiseValue() orelse return error.InvalidStateError);
    errdefer promise.release();
    // The protocol's unsupported path (6.10.6): "read and write reject with
    // NotAllowedError".
    const browser = (if (platform.capabilities.clipboard == .unsupported) null else platform_state.of(realm)) orelse {
        try rejectWith(&capability, realm, "NotAllowedError", "There is no clipboard to read.");
        return promise.take();
    };
    var parts = (try platform_state.requester(realm, true)) orelse {
        try rejectWith(&capability, realm, "NotAllowedError", "There is no clipboard to read.");
        return promise.take();
    };
    defer parts.deinit();
    const window = user_activation.windowOfRealm(realm) orelse return error.InvalidStateError;
    const op = try allocator.create(ReadOp);
    op.* = .{
        .allocator = allocator,
        .realm = realm,
        .window = window,
        .window_generation = runtime.SlabAllocator.generationOf(window),
        .capability = capability,
        .kind = kind,
        .unsanitized_html = unsanitized_html,
        .permission = permission,
        .reader_origin = &.{},
        .agent_thread = std.Thread.getCurrentId(),
        .sink = if (realm.task_sink) |sink| sink.retain() else null,
        .contents = .init(allocator),
    };
    capability_owned = false;
    op.reader_origin = allocator.dupe(u8, parts.origin) catch |err| {
        op.destroy();
        return err;
    };
    // 3.3 / 4.3: "Let data be a copy of the system clipboard data", in
    // parallel - the platform's, answered through the Reply.
    const requester = parts.requester();
    if (comptime platform.capabilities.clipboard != .unsupported) {
        // The read does not wait for the platform, which may answer after
        // this Browser's end (protocol section 4; GH #396): the Reply's
        // context is a link the Browser's `PlatformReads` owns.
        const scope = realm.browserScope() orelse {
            op.destroy();
            return error.InvalidStateError;
        };
        const reads = scope.of(PlatformReads) catch |err| {
            op.destroy();
            return err;
        };
        const link = ReadLink.create(scope.host_allocator, reads, op, completeRead, letGoRead) catch |err| {
            op.destroy();
            return err;
        };
        reads.outstanding.add(reads.allocator, link) catch |err| {
            // Never handed out: the owner lets go (the op with it), then the
            // Reply's reference goes.
            link.detach();
            const unused = link.reply();
            unused.drop(unused.context);
            return err;
        };
        platform.readClipboard(browser, &requester, &.{}, link.reply());
    }
    return promise.take();
}

/// A read's platform Reply (platform_reply_link.zig), owned by the Browser's
/// `PlatformReads`.
const ReadLink = platform_reply_link.Link(platform.ClipboardItems, *ReadOp);

/// The Browser's clipboard reads the platform has not answered: an op (in
/// the Browser's heap) goes with its answer's hop, or at the Browser's end,
/// whichever is first; an answer after the end only frees its link.
pub const PlatformReads = struct {
    allocator: Allocator,
    outstanding: platform_reply_link.Outstanding(ReadLink) = .{},

    pub fn init(allocator: Allocator) PlatformReads {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *PlatformReads) void {
        self.outstanding.detachAll(self.allocator);
    }
};

/// The platform answered while the Browser lives: the copy and the hop to
/// the agent (`ReadOp.deliver`'s and `dropReply`'s steps).
fn completeRead(owner: *anyopaque, link: *ReadLink, value: ?*const platform.ClipboardItems) bool {
    const reads: *PlatformReads = @ptrCast(@alignCast(owner));
    const op = link.data;
    if (value) |items| op.delivered = op.contents.copyFrom(items);
    const removed = reads.outstanding.remove(link);
    op.hop();
    return removed;
}

/// The Browser ends with the read still out: the op goes now.
fn letGoRead(op: **ReadOp) void {
    op.*.destroy();
}

/// One asynchronous clipboard read (see the file comment). The Reply's
/// deliver or drop runs on any thread and only fills `contents` and hops;
/// everything else is the agent's.
const ReadOp = struct {
    allocator: Allocator,
    realm: runtime.Context,
    window: *Instance,
    window_generation: u64,
    capability: engine.PromiseCapability,
    kind: ReadKind,
    unsanitized_html: bool,
    permission: PermissionState,
    /// The reader's origin, serialized. OWNED.
    reader_origin: []u8,
    agent_thread: std.Thread.Id,
    /// The reading realm's loop's sink, held until the answer is posted.
    sink: ?*runtime.TaskSink,
    contents: clipboard_platform.Contents,
    delivered: bool = false,

    /// To the agent: directly on its own thread (kit/memory_clipboard
    /// answers inside the call), else as a task through its sink - whose
    /// post takes the op even when it drops it (the loop has ended).
    fn hop(self: *ReadOp) void {
        if (std.Thread.getCurrentId() == self.agent_thread) return self.onAgent();
        const sink = self.sink orelse return self.destroy();
        self.sink = null;
        defer sink.release();
        _ = sink.post(.{ .run = onAgentTask, .drop = dropOp, .data = self, .source = .clipboard });
    }

    fn onAgentTask(data: ?*anyopaque) void {
        const self: *ReadOp = @ptrCast(@alignCast(data.?));
        self.onAgent();
    }

    /// On the agent's thread: the Window must still be the one that asked
    /// (its slab generation) and its realm live; then the global task on the
    /// clipboard task source (7.3.1 step 4.9, 7.3.2 step 3.4).
    fn onAgent(self: *ReadOp) void {
        if (runtime.SlabAllocator.generationOf(self.window) != self.window_generation or !self.realm.hasEngine()) return self.destroy();
        runtime.global_tasks.queueGlobalTask(self.window, .clipboard, runSteps, self, dropOp) catch runSteps(self);
    }

    fn dropOp(data: ?*anyopaque) void {
        const self: *ReadOp = @ptrCast(@alignCast(data.?));
        self.destroy();
    }

    fn runSteps(data: ?*anyopaque) void {
        const self: *ReadOp = @ptrCast(@alignCast(data.?));
        defer self.destroy();
        if (!self.realm.hasEngine()) return;
        engine.runTaskInRealm(self.realm, steps, self) catch {};
    }

    fn steps(data: ?*anyopaque) void {
        const self: *ReadOp = @ptrCast(@alignCast(data.?));
        // The platform dropped the read: the spec's failure path.
        if (!self.delivered) return rejectWith(&self.capability, self.realm, "NotAllowedError", "The clipboard could not be read.") catch {};
        // 9.1.1 and [ruling clip1-1] R3 (readAllowed).
        if (!readAllowed(self.permission, self.contents.origin, self.reader_origin)) {
            return rejectWith(&self.capability, self.realm, "NotAllowedError", "Clipboard read was blocked: the paste prompt cannot be shown.") catch {};
        }
        switch (self.kind) {
            .text => self.resolveText(),
            .items => self.resolveItems() catch |err| {
                log.debug("read(): {}", .{err});
                rejectWith(&self.capability, self.realm, "NotAllowedError", "The clipboard could not be read.") catch {};
            },
        }
    }

    /// 7.3.2 step 3.4: the first text/plain representation's data, UTF-8
    /// decoded. [ruling clip1-1] R4: with none, all three browsers resolve ""
    /// (Blink clipboard_promise.cc HandleReadTextWithPermission, Gecko
    /// Clipboard.cpp ClipboardGetCallbackForReadText, WebKit Clipboard.cpp
    /// readText) where the spec rejects NotFoundError - no newer spec.
    fn resolveText(self: *ReadOp) void {
        for (self.contents.parts.items) |part| {
            const mime = wellKnownMimeType(part.mime_type) orelse continue;
            if (!std.mem.eql(u8, mime, text_plain)) continue;
            const text = utf8Decode(self.allocator, part.data) catch return;
            defer self.allocator.free(text);
            engine.resolvePromise(&self.capability, JSValue.fromStringRef(text)) catch {};
            return;
        }
        engine.resolvePromise(&self.capability, JSValue.fromStringRef("")) catch {};
    }

    /// 7.3.1 steps 4.5-4.9: a ClipboardItem for each system clipboard item
    /// with a representation of a known type, its data left on the system
    /// clipboard until getType().
    fn resolveItems(self: *ReadOp) !void {
        const item_hooks = item_steps.get() orelse return error.NotSupported;
        var made: std.ArrayListUnmanaged(*Instance) = .empty;
        defer made.deinit(self.allocator);
        // A failure frees the items no wrapper took.
        errdefer for (made.items) |object| object.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(object));
        var index: usize = 0;
        while (index < self.contents.items) : (index += 1) {
            if (try self.makeItem(item_hooks, index)) |object| {
                made.append(self.allocator, object) catch |err| {
                    object.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(object));
                    return err;
                };
            }
        }
        // 4.9.3. "Resolve p with clipboardItems." [ruling clip1-1] R8: an
        // empty clipboard is [] (Firefox, Safari; Chrome one empty item).
        const sequence = try engine.createSequenceOfPlatformObjects(self.realm, made.items);
        defer sequence.release();
        made.clearRetainingCapacity();
        engine.resolvePromise(&self.capability, sequence.borrow()) catch {};
    }

    /// The ClipboardItem for system clipboard item `index`, or null when it
    /// has no representation of a known type (4.6.3).
    fn makeItem(self: *ReadOp, item_hooks: ItemSteps, index: usize) !?*Instance {
        var names: std.ArrayListUnmanaged([]const u8) = .empty;
        defer names.deinit(self.allocator);
        var customs: std.ArrayListUnmanaged([]u8) = .empty;
        defer {
            for (customs.items) |name| self.allocator.free(name);
            customs.deinit(self.allocator);
        }
        for (self.contents.parts.items) |part| {
            if (part.item != index) continue;
            // 4.6.2.1-4.6.2.2. The well-known MIME type of the format name.
            if (wellKnownMimeType(part.mime_type)) |mime| {
                try names.append(self.allocator, mime);
            } else if (std.mem.eql(u8, part.mime_type, custom_map_name)) {
                // 4.7.2, "read web custom format": each key of the map.
                try self.customTypes(part.data, &customs);
            }
        }
        if (names.items.len == 0 and customs.items.len == 0) return null;
        // 4.9.2.1. "create a ClipboardItem object" in realm.
        const object = try item_hooks.create(self.realm);
        errdefer object.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(object));
        const item = item_hooks.itemOf(object) orelse return error.InvalidStateError;
        // 4.9.2.2-4.9.2.4. Its change count at read, originating item and
        // unsanitized types.
        item.change_count_at_read = self.contents.change_count;
        item.originating_item = index;
        item.unsanitized_html = self.unsanitized_html;
        var type_names: std.ArrayListUnmanaged([]const u8) = .empty;
        defer type_names.deinit(self.allocator);
        var prefixed: std.ArrayListUnmanaged([]u8) = .empty;
        defer {
            for (prefixed.items) |name| self.allocator.free(name);
            prefixed.deinit(self.allocator);
        }
        for (names.items) |mime| {
            const mime_type = try self.allocator.dupe(u8, mime);
            item.representations.append(self.allocator, .{ .mime_type = mime_type, .is_custom = false }) catch |err| {
                self.allocator.free(mime_type);
                return err;
            };
            try type_names.append(self.allocator, mime);
        }
        for (customs.items) |mime| {
            const mime_type = try self.allocator.dupe(u8, mime);
            item.representations.append(self.allocator, .{ .mime_type = mime_type, .is_custom = true }) catch |err| {
                self.allocator.free(mime_type);
                return err;
            };
            const name = try std.mem.concat(self.allocator, u8, &.{ web_prefix, mime });
            prefixed.append(self.allocator, name) catch |err| {
                self.allocator.free(name);
                return err;
            };
            try type_names.append(self.allocator, name);
        }
        try setTypes(object, item, type_names.items);
        return object;
    }

    /// "read web custom format" step 5: the MIME types the map names, each
    /// parsed and serialized (a key that does not parse is skipped).
    fn customTypes(self: *ReadOp, map: []const u8, out: *std.ArrayListUnmanaged([]u8)) !void {
        var parsed = std.json.parseFromSlice(std.json.Value, self.allocator, map, .{}) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return,
        };
        defer parsed.deinit();
        if (parsed.value != .object) return;
        var entries = parsed.value.object.iterator();
        while (entries.next()) |entry| {
            const mime = (try parseMime(self.allocator, entry.key_ptr.*)) orelse continue;
            out.append(self.allocator, mime.serialized) catch |err| {
                mime.deinit(self.allocator);
                return err;
            };
        }
    }

    fn destroy(self: *ReadOp) void {
        if (self.sink) |sink| sink.release();
        engine.releasePromiseCapability(&self.capability);
        self.contents.deinit();
        self.allocator.free(self.reader_origin);
        self.allocator.destroy(self);
    }
};

// ============================================================================
// Settling a promise in a global task
// ============================================================================

/// What a SettleTask does with p.
const Payload = union(enum) {
    reject: struct { name: []const u8, message: []const u8 },
    /// writeText's: write the text, then resolve p (7.3.4 step 3.3). OWNED.
    write_text: []u8,
    /// getType's: resolve p with a new Blob of `bytes` and type `mime`.
    /// OWNED.
    blob: struct { bytes: []u8, mime: []u8 },

    fn rejection(comptime name: []const u8, comptime message: []const u8) Payload {
        return .{ .reject = .{ .name = name, .message = message } };
    }
};

/// A global task that settles p, owning its capability: run in the realm,
/// or dropped with the Window's document, releasing it either way.
const SettleTask = struct {
    allocator: Allocator,
    realm: runtime.Context,
    window: ?*Instance,
    capability: engine.PromiseCapability,
    payload: Payload = Payload.rejection("NotAllowedError", ""),

    fn create(allocator: Allocator, object: *Instance, capability: engine.PromiseCapability) !*SettleTask {
        const self = try allocator.create(SettleTask);
        self.* = .{ .allocator = allocator, .realm = object.ctx, .window = user_activation.windowOfRealm(object.ctx), .capability = capability };
        return self;
    }

    fn queue(self: *SettleTask, source: runtime.global_tasks.Source) void {
        const window = self.window orelse return self.run();
        runtime.global_tasks.queueGlobalTask(window, source, runTask, self, dropTask) catch self.run();
    }

    fn runTask(data: ?*anyopaque) void {
        const self: *SettleTask = @ptrCast(@alignCast(data.?));
        self.run();
    }

    fn dropTask(data: ?*anyopaque) void {
        const self: *SettleTask = @ptrCast(@alignCast(data.?));
        self.destroy();
    }

    fn run(self: *SettleTask) void {
        defer self.destroy();
        if (!self.realm.hasEngine()) return;
        engine.runTaskInRealm(self.realm, steps, self) catch {};
    }

    fn steps(data: ?*anyopaque) void {
        const self: *SettleTask = @ptrCast(@alignCast(data.?));
        switch (self.payload) {
            .reject => |r| rejectWith(&self.capability, self.realm, r.name, r.message) catch {},
            .write_text => |text| {
                // 7.3.4 steps 3.3.1-3.3.6: a text/plain;charset=utf-8 Blob
                // of the UTF-8 text, written as the platform's text/plain
                // ("os specific well-known format" of its essence).
                const parts = [_]Part{.{ .mime_type = text_plain, .data = text }};
                _ = clipboard_platform.write(self.realm, self.allocator, true, &parts) catch {
                    rejectWith(&self.capability, self.realm, "NotAllowedError", "Out of memory.") catch {};
                    return;
                };
                engine.resolvePromise(&self.capability, JSValue.jsUndefined) catch {};
            },
            .blob => |b| {
                const blob = dom.blob_bytes.createWithType(self.realm, b.bytes, b.mime) catch return;
                engine.resolvePromise(&self.capability, JSValue.fromInstance(blob)) catch {};
            },
        }
    }

    fn destroy(self: *SettleTask) void {
        switch (self.payload) {
            .reject => {},
            .write_text => |text| self.allocator.free(text),
            .blob => |b| {
                self.allocator.free(b.bytes);
                self.allocator.free(b.mime);
            },
        }
        engine.releasePromiseCapability(&self.capability);
        self.allocator.destroy(self);
    }
};

/// A new promise of `object`'s realm, rejected with a DOMException `name` in
/// a global task on `source`.
fn rejectedInTask(object: *Instance, source: runtime.global_tasks.Source, comptime name: []const u8, comptime message: []const u8) !JSValue {
    const realm = object.ctx;
    var capability = try engine.createPromise(realm);
    errdefer engine.releasePromiseCapability(&capability);
    const promise = try engine.retainValue(realm, capability.promiseValue() orelse return error.InvalidStateError);
    errdefer promise.release();
    const task = try SettleTask.create(realm.allocator, object, capability);
    task.payload = Payload.rejection(name, message);
    task.queue(source);
    return promise.take();
}

/// A promise of `realm` rejected now with a DOMException `name`.
fn rejectedNow(realm: runtime.Context, name: []const u8, message: []const u8) !JSValue {
    const reason = try engine.createDOMException(realm, name, message);
    defer reason.release();
    return (try engine.createRejectedPromise(realm, reason.borrow())).take();
}

fn rejectWith(capability: *engine.PromiseCapability, realm: runtime.Context, name: []const u8, message: []const u8) !void {
    const reason = try engine.createDOMException(realm, name, message);
    defer reason.release();
    try engine.rejectPromise(capability, reason.borrow());
}

/// `value` as a Blob (a File too), or null.
fn blobOf(realm: runtime.Context, value: JSValue) ?*Instance {
    const object = engine.convertToPlatformObject(realm, value) orelse return null;
    return if (dom.blob_bytes.dataOf(object) != null) object else null;
}

/// Encoding "UTF-8 decode": a leading BOM stripped, each invalid sequence
/// U+FFFD - std.unicode.fmtUtf8 is the Encoding standard's UTF-8 decoder
/// (maximal subparts). OWNED.
fn utf8Decode(allocator: Allocator, bytes: []const u8) ![]u8 {
    const input = if (std.mem.startsWith(u8, bytes, "\xEF\xBB\xBF")) bytes[3..] else bytes;
    return std.fmt.allocPrint(allocator, "{f}", .{std.unicode.fmtUtf8(input)});
}

/// Whether `haystack` contains `needle`, ASCII case-insensitively.
fn containsIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    if (needle.len > haystack.len) return false;
    var start: usize = 0;
    while (start + needle.len <= haystack.len) : (start += 1) {
        if (std.ascii.eqlIgnoreCase(haystack[start..][0..needle.len], needle)) return true;
    }
    return false;
}

// ============================================================================
// Sanitizing (10, and [ruling clip1-1] R6-R7)
// ============================================================================

/// Blink's "strictly processed markup" (third_party/blink/renderer/core/
/// editing/serializers/serialization.cc CreateStrictlyProcessedMarkupWithContext,
/// Chromium c58e29b17d), which the Async Clipboard API's text/html read runs
/// (modules/clipboard/clipboard_reader.cc ClipboardHtmlReader::OnRead):
/// parse, sanitize and serialize again and again until the markup stops
/// changing, at most `kMaxSanitizationIterations` (16) times, and give back
/// the empty string when it never settles ("Sanitization succeeds only if the
/// markup can stabilize"). The loop is what defeats mutation XSS - markup whose
/// serialization parses into another tree (async-navigator-clipboard-read-
/// sanitize.https.html's `<math><mtext></form><form><mglyph><xmp>...`): the
/// markup a page parses is then a tree a pass sanitized.
///
/// Golden rule 2, [ruling clip1-1] R7 and [ruling clip1-6]: the three
/// browsers differ. Gecko (parser/html/nsParserUtils.cpp SanitizeWith,
/// nsTreeSanitizer, from dom/events/Clipboard.cpp SanitizeNativeEntry at
/// write) and WebKit (editing/markup.cpp sanitizeMarkup,
/// sanitizedMarkupForFragmentInDocument) make one pass, Blink loops: the
/// pass count has a majority (one pass), but what a pass removes has none -
/// an allowlist tree sanitizer, a visual-appearance serializer and Blink's
/// scripting strip - so the per-mechanism majorities add up to no one
/// browser's behaviour. The spec leaves sanitization to the user agent
/// (specs/w3c/clipboard-apis.md 6.6 and the write steps' "MAY sanitize
/// cleanData"). Blink's is the only mechanism that settles mutation XSS, so
/// Crane follows it with its constants. Deviation: Blink's style
/// sanitization (stylesheets turned into inline styles through layout,
/// CreateMarkup's SetIsForMarkupSanitization) needs a renderer, so a <style>
/// element is kept as it is (CSS runs no script). OWNED by `allocator`; the
/// empty string when the markup never settled. Runs on the agent's thread (it
/// builds DOM in `realm`, in inert documents: nothing loads or runs).
pub fn strictlyProcessedMarkup(realm: runtime.Context, allocator: Allocator, raw_markup: []const u8, max_iterations: usize) ![]u8 {
    if (raw_markup.len == 0) return allocator.dupe(u8, "");
    // "Iterate on parsing, sanitization and serialization until the markup
    // is stable, or if we have exceeded the maximum allowed number of
    // iterations."
    var last: ?[]u8 = null;
    defer if (last) |held| allocator.free(held);
    var markup = try allocator.dupe(u8, raw_markup);
    var iteration: usize = 0;
    while (iteration < max_iterations and (last == null or !std.mem.eql(u8, last.?, markup))) : (iteration += 1) {
        if (last) |held| allocator.free(held);
        last = markup;
        markup = try strictlyProcessedPass(realm, allocator, last.?);
    }
    // "Sanitization succeeds only if the markup can stabilize."
    if (last != null and std.mem.eql(u8, last.?, markup)) return markup;
    allocator.free(markup);
    return allocator.dupe(u8, "");
}

/// kMaxSanitizationIterations (serialization.cc, an anonymous-namespace
/// constant).
const max_sanitization_iterations = 16;

fn sanitizedMarkupBytes(realm: runtime.Context, allocator: Allocator, markup: []const u8) ![]u8 {
    return strictlyProcessedMarkup(realm, allocator, markup, max_sanitization_iterations);
}

/// One iteration of Blink's loop: the markup parsed with scripting and
/// plugin content disallowed (CreateFragmentFromMarkupWithContext with
/// kDisallowScriptingAndPluginContent: no script element - HTML or SVG - and
/// no object, applet or embed is built (html_tree_builder.cc,
/// PluginContentIsAllowed / ScriptingContentIsAllowed), and every scripting
/// attribute is stripped (element.cc Element::StripScriptingAttributes:
/// IsEventHandlerAttribute - an "on" name in no namespace -,
/// IsJavaScriptURLAttribute, IsHTMLContentAttribute - srcdoc -, an SVG
/// animation setting a javascript: URL); then StripBaseLinkAndMetaElements
/// and StripSvgUseNonLocalHrefs; then serialized (CreateMarkup). The parse is
/// Crane's inert document with the Sanitizer's filter holding those element
/// and javascript: URL rules; the walk after it strips the rest. OWNED.
fn strictlyProcessedPass(realm: runtime.Context, allocator: Allocator, markup: []const u8) ![]u8 {
    const realm_allocator = realm.allocator;
    var converted: sanitizer.Converted = .{ .arena = .init(realm_allocator), .value = .{ .dictionary = .{} } };
    defer converted.deinit();
    const arena = converted.arena.allocator();
    const html_names = [_][]const u8{ "script", "object", "applet", "embed", "base", "link", "meta" };
    const removed = try arena.alloc(sanitizer.Name, html_names.len + 1);
    for (html_names, removed[0..html_names.len]) |local, *name| name.* = .{ .local = local, .namespace = sanitizer.html_namespace };
    removed[html_names.len] = .{ .local = "script", .namespace = svg_namespace };
    converted.value = .{ .dictionary = .{ .remove_elements = removed, .comments = true, .javascript_urls = false } };
    var config = try sanitizer.Config.fromConverted(realm_allocator, realm, &converted, true);
    defer config.deinit();
    const filter: sanitizer.ParseFilter = .{ .data = &config.data, .allocator = realm_allocator };
    const document = dom_parser.parseHTML(realm_allocator, realm, markup, .{ .parser_sanitizer = filter.parserSanitizer() }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return allocator.dupe(u8, ""),
    };
    defer dom.node_creation.destroyUninserted(document);
    try sanitizer.sanitize(document, &config, false);
    try stripScriptingAttributesAndSvgUse(document);
    var serialized = try serialization.fragment(document, true);
    defer serialized.deinit(realm_allocator);
    return allocator.dupe(u8, serialized.asSlice());
}

const svg_namespace = "http://www.w3.org/2000/svg";
const xlink_namespace = "http://www.w3.org/1999/xlink";

/// What the Sanitizer's filter does not say of Blink's pass: every attribute
/// whose name begins "on" in no namespace (Element::IsEventHandlerAttribute),
/// srcdoc (IsHTMLContentAttribute), and an SVG <use> whose href is not a
/// same-document reference or is a data: URL (StripSvgUseNonLocalHrefs:
/// SVGURLReferenceResolver IsLocal / ProtocolIsData), through templates'
/// contents too.
fn stripScriptingAttributesAndSvgUse(parent: *Instance) !void {
    const base = dom.instance_bridge.getNodeBase(parent) orelse return;
    var child = base.firstChild();
    while (child) |current| {
        child = current.next_sibling;
        if (current.node_type != 1) continue;
        const element = dom.instance_bridge.getInstanceTyped(Instance, current) orelse continue;
        const names = dom.node_creation.elementNames(element) orelse continue;
        if (std.mem.eql(u8, names.local_name, "use") and names.namespace != null and std.mem.eql(u8, names.namespace.?, svg_namespace) and !useHrefIsLocal(element)) {
            try dom.mutation.remove(current, false);
            continue;
        }
        var index = dom.element_attributes.count(element);
        while (index > 0) {
            index -= 1;
            const attribute = dom.element_attributes.at(element, index) orelse continue;
            if (attribute.namespace != null) continue;
            if (std.mem.startsWith(u8, attribute.local_name, "on") or std.mem.eql(u8, attribute.local_name, "srcdoc")) {
                // The name is borrowed from the record the removal ends.
                const name = try parent.ctx.allocator.dupe(u8, attribute.local_name);
                defer parent.ctx.allocator.free(name);
                dom.element_attributes.remove(element, null, name);
            }
        }
        if (dom.template_contents.contentOf(element)) |contents| try stripScriptingAttributesAndSvgUse(contents);
        try stripScriptingAttributesAndSvgUse(element);
    }
}

/// Whether a <use>'s href (or xlink:href) names a fragment of its own
/// document and is no data: URL - Blink's IsLocal for an href resolved
/// against the staging document, whose own URL a fragment-only reference is.
fn useHrefIsLocal(element: *Instance) bool {
    var index: usize = 0;
    const count = dom.element_attributes.count(element);
    while (index < count) : (index += 1) {
        const attribute = dom.element_attributes.at(element, index) orelse continue;
        if (!std.mem.eql(u8, attribute.local_name, "href")) continue;
        const in_xlink = attribute.namespace != null and std.mem.eql(u8, attribute.namespace.?, xlink_namespace);
        if (attribute.namespace != null and !in_xlink) continue;
        const value = std.mem.trim(u8, attribute.value, " \t\n\r\x0c");
        if (std.ascii.startsWithIgnoreCase(value, "data:")) return false;
        return value.len == 0 or value[0] == '#';
    }
    return true;
}

/// A PNG decoded and encoded again - "transcoded to produce a safe version"
/// (10.3) - or ImageNotDecoded when it does not decode whole (7.3.3 step
/// 3.3.4.2.4: "If sanitization was attempted and was not successfully
/// completed"). Without a decoder or an encoder nothing is attempted.
fn transcodePng(allocator: Allocator, bytes: []const u8) ![]const u8 {
    if (comptime platform.capabilities.image_decoding == .unsupported or platform.capabilities.image_encoding == .unsupported) {
        return bytes;
    } else {
        return transcodeDecodablePng(allocator, bytes);
    }
}

fn transcodeDecodablePng(allocator: Allocator, bytes: []const u8) ![]const u8 {
    const decoded = platform.decodeImage(allocator, platform.Str.from(image_png), platform.Bytes.from(bytes), .{
        .max_dimension = std.math.maxInt(u16),
        .max_pixels = 1 << 26,
    }) catch |err| return if (err == error.OutOfMemory) error.OutOfMemory else error.ImageNotDecoded;
    defer allocator.free(decoded.pixels.slice());
    if (decoded.status != .complete) return error.ImageNotDecoded;
    const encoded = platform.encodeImage(allocator, platform.Str.from(image_png), .{
        .width = decoded.width,
        .height = decoded.height,
        .pixels = decoded.pixels,
    }, -1) catch |err| return if (err == error.OutOfMemory) error.OutOfMemory else error.ImageNotDecoded;
    return encoded.slice();
}

test "supports: the mandatory, optional and web custom types, exactly" {
    const allocator = std.testing.allocator;
    const cases = [_]struct { []const u8, bool }{
        .{ "text/plain", true },       .{ "text/html", true },         .{ "image/png", true },
        .{ "text/uri-list", true },    .{ "image/svg+xml", true },     .{ "web foo/bar", true },
        .{ "web text/html", true },    .{ "text/plain;foo=1", false }, .{ "web foo/bar;foo=1", false },
        .{ "web ", false },            .{ "web", false },              .{ "web foo", false },
        .{ "foo/bar", false },         .{ "weB text/html", false },    .{ " web text/html", false },
        .{ "not a/real type", false }, .{ "", false },                 .{ " ", false },
    };
    for (cases) |case| try std.testing.expectEqual(case[1], try supports(allocator, case[0]));
}

test "UTF-8 decode strips a BOM and replaces ill-formed sequences" {
    const allocator = std.testing.allocator;
    const plain = try utf8Decode(allocator, "\xEF\xBB\xBFh\xC3\xA9");
    defer allocator.free(plain);
    try std.testing.expectEqualStrings("h\u{e9}", plain);
    const broken = try utf8Decode(allocator, "a\xFFb\xE3\x83");
    defer allocator.free(broken);
    try std.testing.expectEqualStrings("a\u{FFFD}b\u{FFFD}", broken);
}

test "a read is allowed for this origin's data, or by the permission state" {
    try std.testing.expect(readAllowed(.prompt, "https://a.test", "https://a.test"));
    try std.testing.expect(!readAllowed(.prompt, "https://b.test", "https://a.test"));
    try std.testing.expect(!readAllowed(.prompt, "", ""));
    try std.testing.expect(!readAllowed(.prompt, "null", "null"));
    try std.testing.expect(readAllowed(.granted, "", "https://a.test"));
    try std.testing.expect(!readAllowed(.denied, "https://a.test", "https://a.test"));
}
