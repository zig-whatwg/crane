//! A script value as the host API hands it out: WebDriver BiDi's
//! `script.RemoteValue` (specs/w3c/webdriver-bidi.md, "script.RemoteValue",
//! and its "serialize as a remote value" algorithm), as JSON text, with the
//! ownership type "none": no handles - a host that keeps objects across
//! calls uses a protocol that does (CDP's Runtime domain, through the
//! engine's inspector) - and no `sharedId` for a node, which needs a BiDi
//! session ("get shared id for a node") that the host API's evaluate has
//! not. Every production step 6 names is made, each with its value where
//! the spec gives one, and an object met twice in one result carries an
//! `internalId` ("set internal ids if needed"). GitHub #536.
//!
//! Read on the Browser's thread, in `realm` (the value's), through the engine
//! protocol only. Reading an object's properties runs its getters, as BiDi's
//! serialization does ("Get"); nothing else of the page runs: a Map's and a
//! Set's contents, a Date's ISO string and a node's children, attributes and
//! shadow root are read without the page's methods.
//!
//! What Chrome and Firefox send, read for #536:
//! - Chrome: chromium-bidi (src/bidiMapper/modules/script/Realm.ts,
//!   serializeForBiDi) passes through CDP's deep serialization - V8's
//!   src/inspector/v8-deep-serializer.cc SerializeV8Object (IsArray, IsRegExp,
//!   IsDate, IsMap, IsSet, IsWeakMap, IsWeakSet, IsNativeError, IsProxy,
//!   IsPromise, IsTypedArray, IsArrayBuffer, IsFunction, IsGeneratorObject)
//!   and Blink's ThreadDebuggerCommonImpl::deepSerialize for nodes, windows,
//!   node lists and HTML collections (third_party/blink/renderer/core/
//!   inspector/thread_debugger_common_impl.cc); duplicates become
//!   `internalId` from V8's weakLocalObjectReference.
//! - Firefox: remote/webdriver-bidi/RemoteValue.sys.mjs serialize(), by
//!   ChromeUtils.getClassName, lazy.error.isError and Cu.isProxy, with
//!   serializeNode and setInternalIdsIfNeeded.
//! Both send the same productions as the spec for every kind here; where they
//! differ (an invalid Date, a Proxy of an Array) see `writeDate` and
//! engine.objectKind.
//!
//! Crane's own bound beside the spec's depths: at most `max_items` items of
//! one array, list or mapping.

const std = @import("std");
const invariant = @import("invariant");
const engine = @import("engine");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dom = @import("dom");
const platform = @import("platform");

/// BiDi's script.SerializationOptions includeShadowTree.
pub const ShadowTree = enum { none, open, all };

pub const Options = struct {
    /// BiDi's maxObjectDepth: how deep arrays, maps, sets and objects are
    /// serialized - 0 gives each as its type alone.
    max_depth: u32 = 1,
    /// BiDi's maxDomDepth: how deep a node's children are serialized - 0,
    /// BiDi's default, gives none.
    max_dom_depth: u32 = 0,
    /// BiDi's includeShadowTree: whose shadow roots' children are serialized.
    include_shadow_tree: ShadowTree = .none,
    /// At most this many items of one array, list or mapping.
    max_items: usize = 100,
};

/// `value`, read in `realm`, as a RemoteValue's JSON text. OWNED by
/// `allocator`.
pub fn serialize(allocator: std.mem.Allocator, realm: runtime.Context, value: runtime.JSValue, options: Options) ![]u8 {
    var serializer: Serializer = .{ .allocator = allocator, .realm = realm, .max_items = options.max_items, .out = .init(allocator) };
    defer serializer.deinit();
    try serializer.serializeValue(value, .{ .object = options.max_depth, .dom = options.max_dom_depth, .shadow = options.include_shadow_tree });
    return serializer.finish();
}

/// A number's RemoteValue: BiDi's special numbers are strings.
pub fn writeNumber(out: *std.Io.Writer, number: f64) !void {
    if (std.math.isNan(number)) return out.writeAll("{\"type\":\"number\",\"value\":\"NaN\"}");
    if (std.math.isInf(number)) return out.writeAll(if (number > 0) "{\"type\":\"number\",\"value\":\"Infinity\"}" else "{\"type\":\"number\",\"value\":\"-Infinity\"}");
    if (number == 0 and std.math.signbit(number)) return out.writeAll("{\"type\":\"number\",\"value\":\"-0\"}");
    try out.writeAll("{\"type\":\"number\",\"value\":");
    try writeJsonNumber(out, number);
    try out.writeByte('}');
}

/// A finite number as JSON: an integer without a fraction.
fn writeJsonNumber(out: *std.Io.Writer, number: f64) !void {
    if (number == @trunc(number) and @abs(number) < 9007199254740992.0) {
        try out.print("{d}", .{@as(i64, @intFromFloat(number))});
    } else {
        try out.print("{d}", .{number});
    }
}

/// The serialization options a value is serialized with, as the spec's
/// clones decrement them.
const Depths = struct {
    object: u32,
    dom: u32,
    shadow: ShadowTree,

    fn childObject(self: Depths) Depths {
        var child = self;
        child.object -|= 1;
        return child;
    }

    fn childDom(self: Depths) Depths {
        var child = self;
        child.dom -|= 1;
        return child;
    }
};

const Serializer = struct {
    allocator: std.mem.Allocator,
    realm: runtime.Context,
    max_items: usize,
    out: std.Io.Writer.Allocating,
    /// The serialization internal map: each object a production that sets
    /// internal ids was made for, held for the serialization's length (so an
    /// identity is never reused while it is compared).
    known: std.ArrayListUnmanaged(Known) = .empty,
    /// Where each such remote value's `internalId` goes, if its object turns
    /// out to be met twice: just after its `{"type":"..."`.
    marks: std.ArrayListUnmanaged(Mark) = .empty,

    const Known = struct {
        held: engine.Owned,
        /// The object's identity: a platform object's Instance, or the
        /// engine's identity hash (confirmed with SameValue).
        instance: ?*runtime.Instance,
        hash: u32,
        internal_id: ?[36]u8 = null,
    };

    const Mark = struct { offset: usize, known: usize };

    fn deinit(self: *Serializer) void {
        for (self.known.items) |known| known.held.release();
        self.known.deinit(self.allocator);
        self.marks.deinit(self.allocator);
        self.out.deinit();
    }

    fn writer(self: *Serializer) *std.Io.Writer {
        return &self.out.writer;
    }

    /// The JSON text, each internalId written in at its marks.
    fn finish(self: *Serializer) ![]u8 {
        var ids: usize = 0;
        for (self.marks.items) |mark| {
            if (self.known.items[mark.known].internal_id != null) ids += 1;
        }
        if (ids == 0) return self.out.toOwnedSlice();
        const field_prefix = ",\"internalId\":\"";
        const field_len = field_prefix.len + 36 + 1;
        const written = self.out.written();
        const result = try self.allocator.alloc(u8, written.len + ids * field_len);
        var from: usize = 0;
        var to: usize = 0;
        for (self.marks.items) |mark| {
            const id = self.known.items[mark.known].internal_id orelse continue;
            const chunk = written[from..mark.offset];
            @memcpy(result[to..][0..chunk.len], chunk);
            to += chunk.len;
            from = mark.offset;
            @memcpy(result[to..][0..field_prefix.len], field_prefix);
            to += field_prefix.len;
            @memcpy(result[to..][0..36], &id);
            to += 36;
            result[to] = '"';
            to += 1;
        }
        @memcpy(result[to..][0 .. written.len - from], written[from..]);
        invariant.assert(to + written.len - from == result.len, @src());
        return result;
    }

    /// The object `value` is, if the serialization internal map has it.
    fn find(self: *Serializer, value: runtime.JSValue) ?usize {
        const instance = engine.convertToPlatformObject(self.realm, value);
        const hash: u32 = if (instance == null) engine.identityHash(self.realm, value) catch return null else 0;
        for (self.known.items, 0..) |known, index| {
            if (instance) |i| {
                if (known.instance == i) return index;
            } else if (known.instance == null and known.hash == hash and engine.sameValue(self.realm, known.held.borrow(), value)) {
                return index;
            }
        }
        return null;
    }

    /// "Set internal ids if needed" given the remote value whose opening
    /// was just written and `value`: 1. a new object is entered in the map;
    /// 2. one already there gives its first remote value an internal id (a
    /// UUID) if it has none, and this one the same.
    fn setInternalIdsIfNeeded(self: *Serializer, value: runtime.JSValue) !void {
        const offset = self.out.written().len;
        if (self.find(value)) |index| {
            const known = &self.known.items[index];
            // 2.2.1: "the string representation of a UUID based on truly
            // random, or pseudo-random numbers".
            if (known.internal_id == null) known.internal_id = randomUuid();
            return self.marks.append(self.allocator, .{ .offset = offset, .known = index });
        }
        const instance = engine.convertToPlatformObject(self.realm, value);
        const hash: u32 = if (instance == null) engine.identityHash(self.realm, value) catch return else 0;
        // A platform object is held as its wrapper in its relevant realm.
        const held = try engine.retainValue(if (instance) |i| i.ctx else self.realm, value);
        errdefer held.release();
        try self.known.append(self.allocator, .{ .held = held, .instance = instance, .hash = hash });
        try self.marks.append(self.allocator, .{ .offset = offset, .known = self.known.items.len - 1 });
    }

    fn writeTyped(self: *Serializer, type_name: []const u8) !void {
        try self.writer().print("{{\"type\":\"{s}\"}}", .{type_name});
    }

    fn writeString(self: *Serializer, text: []const u8) !void {
        try self.writer().writeAll("{\"type\":\"string\",\"value\":");
        try std.json.Stringify.encodeJsonString(text, .{}, self.writer());
        try self.writer().writeByte('}');
    }

    /// "Serialize as a remote value" given `value` and the options `depths`.
    fn serializeValue(self: *Serializer, value: runtime.JSValue, depths: Depths) anyerror!void {
        const realm = self.realm;
        const out = self.writer();
        // Steps 1-2: "serialize primitive protocol value".
        switch (value) {
            .undefined => return self.writeTyped("undefined"),
            .null => return self.writeTyped("null"),
            .boolean => |b| return out.print("{{\"type\":\"boolean\",\"value\":{}}}", .{b}),
            .number => |n| return writeNumber(out, n),
            .string => |s| return self.writeString(s.data),
            .instance => |instance| {
                // Step 5, then a platform object's branch of step 6.
                const known = self.find(value) != null;
                return self.serializePlatformObject(value, instance, known, depths);
            },
            .handle => {},
        }
        switch (engine.typeOf(realm, value)) {
            .undefined => return self.writeTyped("undefined"),
            .null => return self.writeTyped("null"),
            .boolean => return out.print("{{\"type\":\"boolean\",\"value\":{}}}", .{engine.toBoolean(realm, value)}),
            .number => return writeNumber(out, engine.convertToUnrestrictedDouble(realm, value) catch std.math.nan(f64)),
            .string => {
                const text = try engine.convertToDOMString(realm, value, self.allocator);
                defer self.allocator.free(text);
                return self.writeString(text);
            },
            .bigint => {
                // The BigInt's ToString.
                const digits = engine.convertToDOMString(realm, value, self.allocator) catch return self.writeTyped("bigint");
                defer self.allocator.free(digits);
                try out.writeAll("{\"type\":\"bigint\",\"value\":");
                try std.json.Stringify.encodeJsonString(digits, .{}, out);
                return out.writeByte('}');
            },
            // Step 6, Type(value) is Symbol.
            .symbol => return self.writeTyped("symbol"),
            .object => {},
        }
        // Steps 3-4: the ownership type is "none" - no handle.
        // Step 5: "Let known object be true, if value is in the
        // serialization internal map".
        const known = self.find(value) != null;
        // Step 6, the internal-slot conditions in their order.
        switch (engine.objectKind(realm, value)) {
            .array => return self.serializeArrayLike("array", value, known, depths),
            .reg_exp => return self.serializeRegExp(value),
            .date => return self.writeDate(engine.thisTimeValue(realm, value) orelse std.math.nan(f64)),
            .map => return self.serializeCollection("map", value, known, depths),
            .set => return self.serializeCollection("set", value, known, depths),
            .weak_map => return self.writeTyped("weakmap"),
            .weak_set => return self.writeTyped("weakset"),
            .generator => return self.writeTyped("generator"),
            .@"error" => return self.writeTyped("error"),
            .proxy => return self.writeTyped("proxy"),
            .promise => return self.writeTyped("promise"),
            .typed_array => return self.writeTyped("typedarray"),
            .array_buffer => return self.writeTyped("arraybuffer"),
            .other => {},
        }
        if (engine.convertToPlatformObject(realm, value)) |instance| return self.serializePlatformObject(value, instance, known, depths);
        // IsCallable(value).
        if (engine.isCallable(realm, value)) return self.writeTyped("function");
        // Otherwise: script.ObjectRemoteValue, its value
        // EnumerableOwnPropertyNames(value, key+value) as a mapping.
        try out.writeAll("{\"type\":\"object\"");
        try self.setInternalIdsIfNeeded(value);
        if (!known and depths.object != 0) {
            const keys = try engine.enumerableOwnPropertyKeys(realm, value, self.allocator);
            defer {
                for (keys) |key| self.allocator.free(key);
                self.allocator.free(keys);
            }
            try out.writeAll(",\"value\":[");
            for (keys[0..@min(keys.len, self.max_items)], 0..) |key, i| {
                if (i > 0) try out.writeByte(',');
                try out.writeByte('[');
                try std.json.Stringify.encodeJsonString(key, .{}, out);
                try out.writeByte(',');
                const item = try engine.getProperty(realm, value, key);
                defer item.release();
                try self.serializeValue(item.borrow(), depths.childObject());
                try out.writeByte(']');
            }
            try out.writeByte(']');
        }
        try out.writeByte('}');
    }

    /// Step 6's platform-object conditions: a NodeList, an HTMLCollection, a
    /// Node, a WindowProxy, any other.
    fn serializePlatformObject(self: *Serializer, value: runtime.JSValue, instance: *runtime.Instance, known: bool, depths: Depths) anyerror!void {
        if (instance.implements(interfaces.NodeList.State)) return self.serializeArrayLike("nodelist", value, known, depths);
        if (instance.implements(interfaces.HTMLCollection.State)) return self.serializeArrayLike("htmlcollection", value, known, depths);
        if (instance.implements(interfaces.Node.State)) return self.serializeNode(instance, known, depths);
        if (std.mem.eql(u8, instance.vtable.name, "Window")) return self.writeWindow(instance);
        return self.writeTyped("object");
    }

    /// "Serialize an Array-like": its items through CreateArrayIterator -
    /// LengthOfArrayLike, then Get of each index.
    fn serializeArrayLike(self: *Serializer, type_name: []const u8, value: runtime.JSValue, known: bool, depths: Depths) anyerror!void {
        const realm = self.realm;
        const out = self.writer();
        // 1-2.
        try out.print("{{\"type\":\"{s}\"", .{type_name});
        try self.setInternalIdsIfNeeded(value);
        // 3. "If known object is false, and maxObjectDepth is not 0".
        if (!known and depths.object != 0) {
            const length_value = try engine.getProperty(realm, value, "length");
            defer length_value.release();
            const length_number = engine.convertToUnrestrictedDouble(realm, length_value.borrow()) catch 0;
            const length: usize = if (length_number > 0) @intFromFloat(@min(length_number, @as(f64, @floatFromInt(self.max_items)))) else 0;
            try out.writeAll(",\"value\":[");
            var index_buffer: [24]u8 = undefined;
            for (0..length) |index| {
                if (index > 0) try out.writeByte(',');
                const key = std.fmt.bufPrint(&index_buffer, "{d}", .{index}) catch |err| invariant.unexpected(err, @src());
                const item = try engine.getProperty(realm, value, key);
                defer item.release();
                try self.serializeValue(item.borrow(), depths.childObject());
            }
            try out.writeByte(']');
        }
        try out.writeByte('}');
    }

    /// IsRegExp: its pattern, ToString(Get(value, "source")), and flags,
    /// ToString(Get(value, "flags")).
    fn serializeRegExp(self: *Serializer, value: runtime.JSValue) anyerror!void {
        const out = self.writer();
        try out.writeAll("{\"type\":\"regexp\",\"value\":{\"pattern\":");
        try self.writeGotString(value, "source");
        try out.writeAll(",\"flags\":");
        try self.writeGotString(value, "flags");
        try out.writeAll("}}");
    }

    /// ToString(Get(value, name)) as a JSON string.
    fn writeGotString(self: *Serializer, value: runtime.JSValue, name: []const u8) !void {
        const got = try engine.getProperty(self.realm, value, name);
        defer got.release();
        const text = try engine.convertToDOMString(self.realm, got.borrow(), self.allocator);
        defer self.allocator.free(text);
        try std.json.Stringify.encodeJsonString(text, .{}, self.writer());
    }

    /// [[DateValue]]: "Call(Date.prototype.toISOString, value)" - the
    /// intrinsic, which is a function of the time value alone, so it is
    /// computed here (ECMAScript 21.4.4.36 and the Date Time String Format,
    /// 21.4.1.32) and no method the page replaced runs.
    ///
    /// Deviation (docs/deviations.md; w3c/webdriver-bidi#1237): the spec's
    /// next step asserts that toISOString did not throw, but it throws a
    /// RangeError for an invalid Date (21.4.4.36 step 4). Crane answers
    /// "Invalid Date", as Chrome does (V8 v8-deep-serializer.cc
    /// DescriptionForDate -> v8::Date::ToISOString, src/date/date.cc
    /// ToDateString: NaN is FormatDate("Invalid Date")); Firefox
    /// (RemoteValue.sys.mjs, value.toISOString() uncaught) fails the whole
    /// serialization. One invalid Date nested anywhere should not fail an
    /// evaluate; the text is what String(date) gives.
    fn writeDate(self: *Serializer, time_value: f64) !void {
        const out = self.writer();
        if (std.math.isNan(time_value)) return out.writeAll("{\"type\":\"date\",\"value\":\"Invalid Date\"}");
        var buffer: [32]u8 = undefined;
        try out.print("{{\"type\":\"date\",\"value\":\"{s}\"}}", .{isoDateString(time_value, &buffer)});
    }

    /// [[MapData]] or [[SetData]]: its entries "serialize as a mapping", its
    /// values "serialize as a list", read as CreateMapIterator and
    /// CreateSetIterator do (engine.collectionEntries).
    fn serializeCollection(self: *Serializer, type_name: []const u8, value: runtime.JSValue, known: bool, depths: Depths) anyerror!void {
        const realm = self.realm;
        const out = self.writer();
        const is_map = std.mem.eql(u8, type_name, "map");
        // 1-2.
        try out.print("{{\"type\":\"{s}\"", .{type_name});
        try self.setInternalIdsIfNeeded(value);
        // 3-5.
        if (!known and depths.object != 0) {
            const entries = try engine.collectionEntries(realm, value);
            defer entries.release();
            const length_value = try engine.getProperty(realm, entries.borrow(), "length");
            defer length_value.release();
            const length: usize = @intFromFloat(@max(0, engine.convertToUnrestrictedDouble(realm, length_value.borrow()) catch 0));
            const stride: usize = if (is_map) 2 else 1;
            const count = @min(length / stride, self.max_items);
            const child = depths.childObject();
            try out.writeAll(",\"value\":[");
            var index_buffer: [24]u8 = undefined;
            for (0..count) |item_index| {
                if (item_index > 0) try out.writeByte(',');
                const first = std.fmt.bufPrint(&index_buffer, "{d}", .{item_index * stride}) catch |err| invariant.unexpected(err, @src());
                const item = try engine.getProperty(realm, entries.borrow(), first);
                defer item.release();
                if (!is_map) {
                    try self.serializeValue(item.borrow(), child);
                    continue;
                }
                // "Serialize as a mapping" 7: a String key as itself,
                // any other key as a remote value; 8: the value.
                try out.writeByte('[');
                if (try self.stringOf(item.borrow())) |key| {
                    defer self.allocator.free(key);
                    try std.json.Stringify.encodeJsonString(key, .{}, out);
                } else try self.serializeValue(item.borrow(), child);
                try out.writeByte(',');
                const second = std.fmt.bufPrint(&index_buffer, "{d}", .{item_index * 2 + 1}) catch |err| invariant.unexpected(err, @src());
                const entry_value = try engine.getProperty(realm, entries.borrow(), second);
                defer entry_value.release();
                try self.serializeValue(entry_value.borrow(), child);
                try out.writeByte(']');
            }
            try out.writeByte(']');
        }
        try out.writeByte('}');
    }

    /// `value`'s text if Type(value) is String, OWNED; null otherwise.
    fn stringOf(self: *Serializer, value: runtime.JSValue) !?[]u8 {
        switch (value) {
            .string => |s| return try self.allocator.dupe(u8, s.data),
            .handle => {},
            else => return null,
        }
        if (engine.typeOf(self.realm, value) != .string) return null;
        return try engine.convertToDOMString(self.realm, value, self.allocator);
    }

    /// A Node: script.NodeRemoteValue, its value the node's properties
    /// (step 6, the Node branch).
    fn serializeNode(self: *Serializer, instance: *runtime.Instance, known: bool, depths: Depths) anyerror!void {
        const realm = self.realm;
        const out = self.writer();
        const value: runtime.JSValue = .{ .instance = instance };
        // 1-2: no sharedId without a session ("get shared id for a node").
        try out.writeAll("{\"type\":\"node\"");
        // 3.
        try self.setInternalIdsIfNeeded(value);
        // 5. "If known object is false".
        if (!known) {
            try out.writeAll(",\"value\":{");
            // 5.2: nodeType, Get(value, "nodeType").
            try out.writeAll("\"nodeType\":");
            {
                const node_type = try engine.getProperty(realm, value, "nodeType");
                defer node_type.release();
                try writeJsonNumber(out, engine.convertToUnrestrictedDouble(realm, node_type.borrow()) catch 0);
            }
            // 5.3-5.4: nodeValue, when not null.
            {
                const node_value = try engine.getProperty(realm, value, "nodeValue");
                defer node_value.release();
                if (!isNullish(realm, node_value.borrow())) {
                    try out.writeAll(",\"nodeValue\":");
                    try self.writeJsonStringOf(node_value.borrow());
                }
            }
            // 5.5: an Element's or Attr's localName and namespaceURI.
            const is_element = instance.implements(interfaces.Element.State);
            if (is_element or instance.implements(interfaces.Attr.State)) {
                try out.writeAll(",\"localName\":");
                {
                    const local_name = try engine.getProperty(realm, value, "localName");
                    defer local_name.release();
                    try self.writeJsonStringOrNull(local_name.borrow());
                }
                try out.writeAll(",\"namespaceURI\":");
                {
                    const namespace = try engine.getProperty(realm, value, "namespaceURI");
                    defer namespace.release();
                    try self.writeJsonStringOrNull(namespace.borrow());
                }
            }
            // 5.6-5.7: the size of its children.
            var child_count: usize = 0;
            var child = try interfaces.Node.get_firstChild(instance);
            while (child) |c| : (child = try interfaces.Node.get_nextSibling(c)) child_count += 1;
            try out.print(",\"childNodeCount\":{d}", .{child_count});
            // 5.8: its children, to maxDomDepth, a shadow root's only as
            // includeShadowTree says.
            const is_shadow_root = instance.implements(interfaces.ShadowRoot.State);
            const closed = is_shadow_root and (try interfaces.ShadowRoot.get_mode(instance)) == ._closed_;
            const no_children = depths.dom == 0 or
                (is_shadow_root and depths.shadow == .none) or
                (depths.shadow == .open and closed);
            if (!no_children) {
                // 5.9.
                try out.writeAll(",\"children\":[");
                var first = true;
                var each = try interfaces.Node.get_firstChild(instance);
                while (each) |c| : (each = try interfaces.Node.get_nextSibling(c)) {
                    if (!first) try out.writeByte(',');
                    first = false;
                    try self.serializeValue(.{ .instance = c }, depths.childDom());
                }
                try out.writeByte(']');
            }
            // 5.10: an Element's attributes and shadow root.
            if (is_element) {
                try out.writeAll(",\"attributes\":{");
                const attributes = try interfaces.Element.get_attributes(instance);
                const attribute_count = try interfaces.NamedNodeMap.get_length(attributes);
                var written: usize = 0;
                for (0..attribute_count) |index| {
                    const attr = (try interfaces.NamedNodeMap.call_item(attributes, @intCast(index))) orelse continue;
                    var name = try interfaces.Attr.get_name(attr);
                    defer name.deinit(attr.ctx.allocator);
                    var attr_value = try interfaces.Attr.get_value(attr);
                    defer attr_value.deinit(attr.ctx.allocator);
                    if (written > 0) try out.writeByte(',');
                    written += 1;
                    try std.json.Stringify.encodeJsonString(name.asSlice(), .{}, out);
                    try out.writeByte(':');
                    try std.json.Stringify.encodeJsonString(attr_value.asSlice(), .{}, out);
                }
                try out.writeAll("},\"shadowRoot\":");
                // 10.4-10.6: its shadow root - a closed one too (DOM's
                // concept, not the shadowRoot getter) - with the same
                // options, or null.
                if (dom.custom_elements.shadowRootOf(instance)) |shadow_root| {
                    try self.serializeValue(.{ .instance = shadow_root }, depths);
                } else try out.writeAll("null");
            }
            // 5.11: a ShadowRoot's mode.
            if (is_shadow_root) try out.print(",\"mode\":\"{s}\"", .{if (closed) "closed" else "open"});
            try out.writeByte('}');
        }
        try out.writeByte('}');
    }

    /// A WindowProxy: script.WindowProxyRemoteValue, its value the navigable
    /// id of the window's navigable (as the remote end's contexts name it:
    /// its id in decimal). A window with no navigable left has no context
    /// to name; its value is left out.
    fn writeWindow(self: *Serializer, window: *runtime.Instance) !void {
        const navigable = dom.browser_state.browsingContextOf(window) orelse return self.writeTyped("window");
        try self.writer().print("{{\"type\":\"window\",\"value\":{{\"context\":\"{d}\"}}}}", .{navigable.id});
    }

    fn writeJsonStringOf(self: *Serializer, value: runtime.JSValue) !void {
        const text = try engine.convertToDOMString(self.realm, value, self.allocator);
        defer self.allocator.free(text);
        try std.json.Stringify.encodeJsonString(text, .{}, self.writer());
    }

    fn writeJsonStringOrNull(self: *Serializer, value: runtime.JSValue) !void {
        if (isNullish(self.realm, value)) return self.writer().writeAll("null");
        try self.writeJsonStringOf(value);
    }
};

fn isNullish(realm: runtime.Context, value: runtime.JSValue) bool {
    return switch (value) {
        .null, .undefined => true,
        .handle => switch (engine.typeOf(realm, value)) {
            .null, .undefined => true,
            else => false,
        },
        else => false,
    };
}

/// A version 4 UUID, lowercase, from the platform's random bytes.
fn randomUuid() [36]u8 {
    var bytes: [16]u8 = undefined;
    platform.fillRandom(&bytes);
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    var out: [36]u8 = undefined;
    const hex = "0123456789abcdef";
    var o: usize = 0;
    for (bytes, 0..) |b, i| {
        if (i == 4 or i == 6 or i == 8 or i == 10) {
            out[o] = '-';
            o += 1;
        }
        out[o] = hex[b >> 4];
        out[o + 1] = hex[b & 0x0f];
        o += 2;
    }
    return out;
}

/// Date.prototype.toISOString of a finite time value (ECMAScript 21.4.4.36,
/// the Date Time String Format 21.4.1.32 with its expanded years 21.4.1.32.1):
/// YYYY-MM-DDTHH:mm:ss.sssZ, a year outside 0..9999 as +YYYYYY or -YYYYYY.
fn isoDateString(time_value: f64, buffer: *[32]u8) []const u8 {
    const ms_per_day: i64 = 86_400_000;
    const t: i64 = @intFromFloat(time_value);
    const day = @divFloor(t, ms_per_day);
    const time_in_day = @mod(t, ms_per_day);
    // Days to a civil date (proleptic Gregorian), Howard Hinnant's
    // civil_from_days, over 400-year eras.
    const z = day + 719_468;
    const era = @divFloor(z, 146_097);
    const doe = z - era * 146_097;
    const yoe = @divFloor(doe - @divFloor(doe, 1460) + @divFloor(doe, 36_524) - @divFloor(doe, 146_096), 365);
    const doy = doe - (365 * yoe + @divFloor(yoe, 4) - @divFloor(yoe, 100));
    const mp = @divFloor(5 * doy + 2, 153);
    const month_day = doy - @divFloor(153 * mp + 2, 5) + 1;
    const month = if (mp < 10) mp + 3 else mp - 9;
    const year = yoe + era * 400 + @as(i64, if (month <= 2) 1 else 0);
    const hours = @divFloor(time_in_day, 3_600_000);
    const minutes = @mod(@divFloor(time_in_day, 60_000), 60);
    const seconds = @mod(@divFloor(time_in_day, 1000), 60);
    const millis = @mod(time_in_day, 1000);
    const rest = std.fmt.bufPrint(buffer[7..], "-{d:0>2}-{d:0>2}T{d:0>2}:{d:0>2}:{d:0>2}.{d:0>3}Z", .{
        @as(u64, @intCast(month)), @as(u64, @intCast(month_day)), @as(u64, @intCast(hours)), @as(u64, @intCast(minutes)), @as(u64, @intCast(seconds)), @as(u64, @intCast(millis)),
    }) catch |err| invariant.unexpected(err, @src());
    const year_text = if (year >= 0 and year <= 9999)
        std.fmt.bufPrint(buffer[0..7], "{d:0>4}", .{@as(u64, @intCast(year))})
    else
        std.fmt.bufPrint(buffer[0..7], "{c}{d:0>6}", .{ @as(u8, if (year < 0) '-' else '+'), @abs(year) });
    const year_slice = year_text catch |err| invariant.unexpected(err, @src());
    // Join the year to the rest.
    std.mem.copyForwards(u8, buffer[year_slice.len..][0..rest.len], rest);
    return buffer[0 .. year_slice.len + rest.len];
}

test "numbers serialize as BiDi's RemoteValue numbers, special values as strings" {
    const testing = std.testing;
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try writeNumber(&out.writer, 42);
    try writeNumber(&out.writer, -0.0);
    try writeNumber(&out.writer, std.math.nan(f64));
    try writeNumber(&out.writer, -std.math.inf(f64));
    try writeNumber(&out.writer, 1.5);
    try testing.expectEqualStrings(
        "{\"type\":\"number\",\"value\":42}{\"type\":\"number\",\"value\":\"-0\"}{\"type\":\"number\",\"value\":\"NaN\"}{\"type\":\"number\",\"value\":\"-Infinity\"}{\"type\":\"number\",\"value\":1.5}",
        out.written(),
    );
}

test "a time value's ISO string: four-digit years, expanded years, the edges of the time range" {
    const testing = std.testing;
    var buffer: [32]u8 = undefined;
    const cases = [_]struct { t: f64, iso: []const u8 }{
        .{ .t = 0, .iso = "1970-01-01T00:00:00.000Z" },
        .{ .t = -1, .iso = "1969-12-31T23:59:59.999Z" },
        .{ .t = 951_782_400_000, .iso = "2000-02-29T00:00:00.000Z" },
        .{ .t = 1_797_428_706_789, .iso = "2026-12-16T13:45:06.789Z" },
        .{ .t = 253_402_300_799_999, .iso = "9999-12-31T23:59:59.999Z" },
        .{ .t = 253_402_300_800_000, .iso = "+010000-01-01T00:00:00.000Z" },
        .{ .t = -62_167_219_200_000, .iso = "0000-01-01T00:00:00.000Z" },
        .{ .t = -62_167_219_200_001, .iso = "-000001-12-31T23:59:59.999Z" },
        .{ .t = 8.64e15, .iso = "+275760-09-13T00:00:00.000Z" },
        .{ .t = -8.64e15, .iso = "-271821-04-20T00:00:00.000Z" },
    };
    for (cases) |case| try testing.expectEqualStrings(case.iso, isoDateString(case.t, &buffer));
}
