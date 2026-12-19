//! CDP's message envelope: what a client sends, and the responses, errors
//! and events Crane sends back.
//!
//! The rules are Chromium's crdtp dispatcher's (third_party/inspector_protocol/
//! crdtp/dispatch.cc, BSD-3: `Dispatchable`, `CreateErrorResponse`,
//! `CreateErrorNotification`) and DevToolsSession's routing
//! (content/browser/devtools/devtools_session.cc): a command is a JSON object
//! with an integer "id", a string "method", an optional object "params" and,
//! in flat mode, a string "sessionId"; a response carries the same id and the
//! session id last; error codes are JSON-RPC 2.0's.

const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const json = std.json;

/// JSON-RPC 2.0 error codes as crdtp's DispatchCode uses them.
pub const Code = enum(i32) {
    parse_error = -32700,
    invalid_request = -32600,
    method_not_found = -32601,
    invalid_params = -32602,
    internal_error = -32603,
    server_error = -32000,
    /// DevToolsSession: a sessionId that names no session.
    session_not_found = -32001,
};

/// A parsed command. Every slice points into the arena it was parsed with.
pub const Command = struct {
    id: i64,
    method: []const u8,
    /// The params object, or an empty object when the message had none.
    params: json.Value,
    /// Empty for the browser session (no "sessionId").
    session_id: []const u8,
    /// The message as it arrived (for V8's inspector, which parses its own).
    raw: []const u8,
};

pub const ParseFailure = struct {
    code: Code,
    message: []const u8,
    /// The id, when the message had a usable one: the error is its response.
    id: ?i64 = null,
    session_id: []const u8 = "",
};

pub const Parsed = union(enum) {
    command: Command,
    failure: ParseFailure,
};

/// Parse one message (crdtp Dispatchable's checks, in its order).
pub fn parse(arena: Allocator, raw: []const u8) Allocator.Error!Parsed {
    const root = json.parseFromSliceLeaky(json.Value, arena, raw, .{}) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return .{ .failure = .{ .code = .parse_error, .message = "Message must be a valid JSON" } },
    };
    const object = switch (root) {
        .object => |o| o,
        else => return .{ .failure = .{ .code = .invalid_request, .message = "Message must be an object" } },
    };
    const session_id: []const u8 = if (object.get("sessionId")) |s| switch (s) {
        .string => |text| text,
        else => return .{ .failure = .{ .code = .invalid_request, .message = "Message may have string 'sessionId' property" } },
    } else "";
    const id: i64 = if (object.get("id")) |v| switch (v) {
        .integer => |n| n,
        else => return .{ .failure = .{ .code = .invalid_request, .message = "Message must have integer 'id' property", .session_id = session_id } },
    } else return .{ .failure = .{ .code = .invalid_request, .message = "Message must have integer 'id' property", .session_id = session_id } };
    const method: []const u8 = if (object.get("method")) |v| switch (v) {
        .string => |text| text,
        else => return .{ .failure = .{ .code = .invalid_request, .message = "Message must have string 'method' property", .id = id, .session_id = session_id } },
    } else return .{ .failure = .{ .code = .invalid_request, .message = "Message must have string 'method' property", .id = id, .session_id = session_id } };
    // "params": an object, absent, or null - crdtp's Dispatchable::
    // MaybeParseParams takes a CBOR null as no params (Chrome answered
    // Vitest's `"params":null` HeapProfiler.collectGarbage, cdp1-evidence
    // vue-e2e-browser.protocol.log); anything else is refused.
    const params: json.Value = if (object.get("params")) |v| switch (v) {
        .object => v,
        .null => .{ .object = .empty },
        else => return .{ .failure = .{ .code = .invalid_request, .message = "Message has property 'params' but it is not an object", .id = id, .session_id = session_id } },
    } else .{ .object = .empty };
    return .{ .command = .{ .id = id, .method = method, .params = params, .session_id = session_id, .raw = raw } };
}

const stringify_options: json.Stringify.Options = .{ .emit_null_optional_fields = false };

fn writeSessionTail(w: *std.Io.Writer, session_id: []const u8) std.Io.Writer.Error!void {
    if (session_id.len != 0) {
        try w.writeAll(",\"sessionId\":");
        try json.Stringify.encodeJsonString(session_id, .{}, w);
    }
    try w.writeAll("}");
}

/// `{"id":<id>,"result":<result>,"sessionId":...}`. OWNED by the caller.
///
/// Written by `Compiled` (GitHub #618): std.json.Stringify's bytes with
/// `stringify_options`, specialized per type at compile time - but for a
/// non-finite number, which is null as Chrome writes it (GitHub #629,
/// `Compiled.number`). Debug builds also write the answer with
/// std.json.Stringify and check the two are the same bytes, each
/// non-finite number's Stringify spelling read as that null
/// (`Compiled.crossCheck`), so every command a test sends checks it.
pub fn encodeResult(allocator: Allocator, id: i64, result: anytype, session_id: []const u8) Allocator.Error![]u8 {
    var c: Compiled = .{ .allocator = allocator };
    defer c.deinit();
    try c.bytes("{\"id\":");
    try c.write(id);
    try c.bytes(",\"result\":");
    try c.write(result);
    try c.sessionTail(session_id);
    if (builtin.mode == .debug) try c.crossCheck(try encodeResultStringify(allocator, id, result, session_id));
    return c.out.toOwnedSlice(allocator);
}

/// encodeResult as std.json.Stringify writes it: the Debug cross-check's
/// reference.
fn encodeResultStringify(allocator: Allocator, id: i64, result: anytype, session_id: []const u8) Allocator.Error![]u8 {
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    const w = &out.writer;
    w.print("{{\"id\":{d},\"result\":", .{id}) catch return error.OutOfMemory;
    json.Stringify.value(result, stringify_options, w) catch return error.OutOfMemory;
    writeSessionTail(w, session_id) catch return error.OutOfMemory;
    return out.toOwnedSlice();
}

/// Debug: `compiled` must be `reference`, byte for byte; a difference is a
/// bug in `Compiled`, reported with the first differing offset and the 64
/// bytes before and after it in each.
fn reportDifference(compiled: []const u8, reference: []const u8) void {
    if (std.mem.eql(u8, compiled, reference)) return;
    const at = std.mem.indexOfDiff(u8, compiled, reference) orelse 0;
    const from = at -| 64;
    std.debug.panic("json_rpc.Compiled wrote {d} bytes where std.json.Stringify wrote {d} (a non-finite number read as null); first difference at byte {d}\n compiled:  ...{s}[{s}]\n reference: ...{s}[{s}]", .{
        compiled.len,                                                     reference.len,                                                 at,
        compiled[from..@min(at, compiled.len)],                           compiled[@min(at, compiled.len)..@min(at + 64, compiled.len)], reference[from..@min(at, reference.len)],
        reference[@min(at, reference.len)..@min(at + 64, reference.len)],
    });
}

/// A JSON writer compiled per type (GitHub #618): it writes exactly what
/// std.json.Stringify writes with `stringify_options` (minified; a null
/// optional field left out), into one growing byte list. Stringify pays, on
/// every value, its punctuation state machine and a writer call per token,
/// and escapes every field name at run time: 114 M, 102 M and 58 M
/// instructions of the 309 M a getFullAXTree answer of the documentation
/// page cost. Here a struct field's `"name":` is one literal made at compile
/// time, punctuation is written as it is known, and a string is copied in
/// runs between the bytes Stringify escapes, with Stringify's own escapes.
/// What it does not specialize goes to Stringify for that value, so its
/// rules are std's: a type with its own jsonStringify, an untagged union, a
/// comptime_float, a value of a non-exhaustive enum with no name. Like
/// Stringify, a []const u8 that is not valid UTF-8 is an array of numbers.
/// One rule is not Stringify's: a NaN or an infinity is null, as Chrome's
/// CDP encoder writes it (`number`, GitHub #629).
pub const Compiled = struct {
    allocator: Allocator,
    out: std.ArrayList(u8) = .empty,
    /// Debug builds: the values handed to std.json.Stringify (`delegate`).
    handoffs: if (builtin.mode == .debug) usize else void = if (builtin.mode == .debug) 0 else {},
    /// Debug builds: where in `out` a non-finite number was written as null
    /// (`number`), for `crossCheck`.
    nonfinite: if (builtin.mode == .debug) std.ArrayList(usize) else void = if (builtin.mode == .debug) .empty else {},

    pub fn deinit(self: *Compiled) void {
        self.out.deinit(self.allocator);
        if (builtin.mode == .debug) self.nonfinite.deinit(self.allocator);
    }

    /// A message's end: `"sessionId"` when it has one, and its `}`.
    fn sessionTail(self: *Compiled, session_id: []const u8) Allocator.Error!void {
        if (session_id.len != 0) {
            try self.bytes(",\"sessionId\":");
            try self.escaped(session_id);
        }
        try self.byte('}');
    }

    /// Debug: what this wrote must be `reference` (OWNED: freed here), the
    /// same message as std.json.Stringify writes it, but where this wrote null
    /// for a non-finite number (`nonfinite`): there `reference` holds
    /// Stringify's spelling of it - `inf`, `-inf`, `"nan"` or `"-nan"` - read
    /// as that null. A difference is a bug in `Compiled`: a panic naming its
    /// first offset (`reportDifference`).
    fn crossCheck(self: *Compiled, reference: []u8) Allocator.Error!void {
        defer self.allocator.free(reference);
        const spellings = [_][]const u8{ "\"-nan\"", "\"nan\"", "-inf", "inf" };
        var expected: std.ArrayList(u8) = .empty;
        defer expected.deinit(self.allocator);
        var compiled_at: usize = 0;
        var reference_at: usize = 0;
        each: for (self.nonfinite.items) |at| {
            const run = at - compiled_at;
            if (reference_at + run > reference.len) break;
            try expected.appendSlice(self.allocator, reference[reference_at..][0..run]);
            reference_at += run;
            const spelling = for (spellings) |text| {
                if (std.mem.startsWith(u8, reference[reference_at..], text)) break text;
            } else break :each;
            try expected.appendSlice(self.allocator, "null");
            reference_at += spelling.len;
            compiled_at = at + "null".len;
        }
        try expected.appendSlice(self.allocator, reference[reference_at..]);
        reportDifference(self.out.items, expected.items);
    }

    pub fn bytes(self: *Compiled, text: []const u8) Allocator.Error!void {
        try self.out.appendSlice(self.allocator, text);
    }

    pub fn byte(self: *Compiled, c: u8) Allocator.Error!void {
        try self.out.append(self.allocator, c);
    }

    fn print(self: *Compiled, comptime format: []const u8, args: anytype) Allocator.Error!void {
        try self.out.print(self.allocator, format, args);
    }

    /// `value` as Stringify.write writes it.
    pub fn write(self: *Compiled, value: anytype) Allocator.Error!void {
        const T = @TypeOf(value);
        switch (@typeInfo(T)) {
            .int => try self.print("{}", .{value}),
            .comptime_int => try self.write(@as(std.math.IntFittingRange(value, value), value)),
            .float => try self.number(value),
            .bool => try self.bytes(if (value) "true" else "false"),
            .null => try self.bytes("null"),
            .optional => if (value) |payload| try self.write(payload) else try self.bytes("null"),
            .@"enum" => |info| {
                // hasdecl: T is a CDP answer's type or one inside it (the
                // generated protocol types, std.json.Value): a jsonStringify
                // there is pub, as std.json.Stringify's own probe needs.
                if (comptime std.meta.hasFn(T, "jsonStringify")) return self.delegate(value);
                if (info.mode == .nonexhaustive) return self.delegate(value);
                switch (value) {
                    inline else => |tag| try self.bytes(comptime quoted(@tagName(tag))),
                }
            },
            .enum_literal => try self.bytes(comptime quoted(@tagName(value))),
            .@"union" => |info| {
                if (T == json.Value) return self.jsonValue(value);
                // hasdecl: T is a CDP answer's type or one inside it (the
                // generated protocol types): a jsonStringify there is pub, as
                // std.json.Stringify's own probe needs.
                if (comptime std.meta.hasFn(T, "jsonStringify")) return self.delegate(value);
                if (info.tag_type == null) return self.delegate(value);
                // Stringify: an object of one field, the tag's; a void
                // payload is {}.
                switch (value) {
                    inline else => |payload, tag| {
                        try self.bytes(comptime "{" ++ quoted(@tagName(tag)) ++ ":");
                        if (@TypeOf(payload) == void) try self.bytes("{}") else try self.write(payload);
                        try self.byte('}');
                    },
                }
            },
            .@"struct" => |info| {
                // hasdecl: T is a CDP answer's type or one inside it (the
                // generated protocol types): a jsonStringify there is pub, as
                // std.json.Stringify's own probe needs.
                if (comptime std.meta.hasFn(T, "jsonStringify")) return self.delegate(value);
                if (info.is_tuple) {
                    // Stringify: an array of the fields, a void field and a
                    // null optional one left out.
                    try self.byte('[');
                    var first = true;
                    inline for (info.field_names, info.field_types) |name, F| {
                        if (F == void) continue;
                        const field = @field(value, name);
                        const present = if (@typeInfo(F) == .optional) field != null else true;
                        if (present) {
                            if (!first) try self.byte(',');
                            first = false;
                            try self.write(field);
                        }
                    }
                    return self.byte(']');
                }
                try self.byte('{');
                var first = true;
                inline for (info.field_names, info.field_types) |name, F| {
                    if (F == void) continue;
                    const key = comptime quoted(name) ++ ":";
                    const field = @field(value, name);
                    const present = if (@typeInfo(F) == .optional) field != null else true;
                    if (present) {
                        if (!first) try self.byte(',');
                        first = false;
                        try self.bytes(key);
                        try self.write(field);
                    }
                }
                try self.byte('}');
            },
            .error_set => try self.escaped(@errorName(value)),
            .pointer => |info| switch (info.size) {
                .one => switch (@typeInfo(info.child)) {
                    .array => try self.write(@as([]const std.meta.Elem(info.child), value)),
                    else => try self.write(value.*),
                },
                .many, .slice => {
                    const slice = if (info.size == .many) std.mem.span(value) else value;
                    if (info.child == u8 and std.unicode.utf8ValidateSlice(slice)) return self.escaped(slice);
                    try self.byte('[');
                    for (slice, 0..) |item, i| {
                        if (i != 0) try self.byte(',');
                        try self.write(item);
                    }
                    try self.byte(']');
                },
                else => return self.delegate(value),
            },
            .array => try self.write(&value),
            .vector => |info| {
                const array: [info.len]info.child = value;
                try self.write(&array);
            },
            else => return self.delegate(value),
        }
    }

    /// A float as std.json.Stringify writes it - an f64's digits when an f64
    /// holds it exactly, else quoted - but for a NaN or an infinity, which
    /// JSON has no number for: null, as Chrome's CDP encoder writes them
    /// (third_party/inspector_protocol/crdtp/json.cc, JSONEncoderHandler::
    /// HandleDouble: "JSON cannot represent NaN or Infinity. So, for
    /// compatibility, we behave like the JSON object in web browsers: emit
    /// 'null'"). Stringify writes an infinity bare (`inf`: not JSON, so a
    /// client cannot read the whole message) and a NaN as the string "nan"
    /// (GitHub #629). CDP is Chrome's protocol: its encoder decides.
    fn number(self: *Compiled, value: anytype) Allocator.Error!void {
        if (!std.math.isFinite(value)) {
            if (builtin.mode == .debug) try self.nonfinite.append(self.allocator, self.out.items.len);
            return self.bytes("null");
        }
        const wide: f64 = @floatCast(value);
        if (wide == value) try self.print("{}", .{wide}) else try self.print("\"{}\"", .{value});
    }

    /// std.json.Value.jsonStringify's rules: an object's keys are escaped
    /// with no UTF-8 check (Stringify.objectField), its strings checked.
    fn jsonValue(self: *Compiled, value: json.Value) Allocator.Error!void {
        switch (value) {
            .null => try self.bytes("null"),
            .bool => |b| try self.write(b),
            .integer => |i| try self.write(i),
            .float => |f| try self.write(f),
            .number_string => |text| try self.bytes(text),
            .string => |text| try self.write(text),
            .array => |array| try self.write(array.items),
            .object => |object| {
                try self.byte('{');
                var it = object.iterator();
                var first = true;
                while (it.next()) |entry| {
                    if (!first) try self.byte(',');
                    first = false;
                    try self.escaped(entry.key_ptr.*);
                    try self.byte(':');
                    try self.jsonValue(entry.value_ptr.*);
                }
                try self.byte('}');
            },
        }
    }

    /// `value` written by std.json.Stringify itself.
    fn delegate(self: *Compiled, value: anytype) Allocator.Error!void {
        if (builtin.mode == .debug) self.handoffs += 1;
        var w: std.Io.Writer.Allocating = .fromArrayList(self.allocator, &self.out);
        defer self.out = w.toArrayList();
        json.Stringify.value(value, stringify_options, &w.writer) catch return error.OutOfMemory;
    }

    /// `text` as Stringify.encodeJsonString writes it (no \u escape past
    /// ASCII: `escape_unicode` is off): its bytes copied in runs between the
    /// ones it escapes - below 0x20, '"' and '\' - found 16 at a time.
    pub fn escaped(self: *Compiled, text: []const u8) Allocator.Error!void {
        try self.out.ensureUnusedCapacity(self.allocator, text.len + 2);
        self.out.appendAssumeCapacity('"');
        var start: usize = 0;
        var i: usize = 0;
        while (i < text.len) {
            if (i + 16 <= text.len) {
                const V = @Vector(16, u8);
                const chunk: V = text[i..][0..16].*;
                const control = chunk < @as(V, @splat(0x20));
                const quote = chunk == @as(V, @splat('"'));
                const backslash = chunk == @as(V, @splat('\\'));
                if (!@reduce(.Or, control) and !@reduce(.Or, quote) and !@reduce(.Or, backslash)) {
                    i += 16;
                    continue;
                }
            }
            const c = text[i];
            if (c >= 0x20 and c != '"' and c != '\\') {
                i += 1;
                continue;
            }
            try self.bytes(text[start..i]);
            try self.bytes(escapeOf(c));
            i += 1;
            start = i;
        }
        try self.bytes(text[start..]);
        try self.byte('"');
    }
};

/// Stringify's escape of byte `c` (outputSpecialEscape): its short forms,
/// else \u00XX in lower case.
fn escapeOf(c: u8) []const u8 {
    const table = comptime blk: {
        const hex = "0123456789abcdef";
        var t: [0x20][]const u8 = undefined;
        for (0..0x20) |b| t[b] = "\\u00" ++ [_]u8{ hex[b >> 4], hex[b & 0xf] };
        t[0x08] = "\\b";
        t[0x0C] = "\\f";
        t['\n'] = "\\n";
        t['\r'] = "\\r";
        t['\t'] = "\\t";
        break :blk t;
    };
    return switch (c) {
        '"' => "\\\"",
        '\\' => "\\\\",
        else => table[c],
    };
}

/// `text` quoted and escaped as Stringify.encodeJsonString writes it, at
/// compile time (a field name, an enum's tag).
fn quoted(comptime text: []const u8) []const u8 {
    comptime {
        @setEvalBranchQuota(100_000);
        var out: []const u8 = "\"";
        for (text) |c| {
            out = out ++ if (c >= 0x20 and c != '"' and c != '\\') &[_]u8{c} else escapeOf(c);
        }
        return out ++ "\"";
    }
}

/// `{"id":<id>,"result":<json text>,...}` for a result already serialized.
pub fn encodeRawResult(allocator: Allocator, id: i64, result_json: []const u8, session_id: []const u8) Allocator.Error![]u8 {
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    const w = &out.writer;
    w.print("{{\"id\":{d},\"result\":", .{id}) catch return error.OutOfMemory;
    w.writeAll(result_json) catch return error.OutOfMemory;
    writeSessionTail(w, session_id) catch return error.OutOfMemory;
    return out.toOwnedSlice();
}

/// `{"id":<id>,"error":{"code":..,"message":..[,"data":..]},...}`; with no
/// id, crdtp's error notification (no "id"). OWNED by the caller.
pub fn encodeError(allocator: Allocator, id: ?i64, code: i32, message: []const u8, data: ?[]const u8, session_id: []const u8) Allocator.Error![]u8 {
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    writeError(&out.writer, id, code, message, data, session_id) catch return error.OutOfMemory;
    return out.toOwnedSlice();
}

fn writeError(w: *std.Io.Writer, id: ?i64, code: i32, message: []const u8, data: ?[]const u8, session_id: []const u8) std.Io.Writer.Error!void {
    if (id) |n| {
        try w.print("{{\"id\":{d},\"error\":{{\"code\":{d},\"message\":", .{ n, code });
    } else {
        try w.print("{{\"error\":{{\"code\":{d},\"message\":", .{code});
    }
    try json.Stringify.encodeJsonString(message, .{}, w);
    if (data) |d| {
        try w.writeAll(",\"data\":");
        try json.Stringify.encodeJsonString(d, .{}, w);
    }
    try w.writeAll("}");
    try writeSessionTail(w, session_id);
}

/// `{"method":"<E.method>","params":<params>,"sessionId":...}`. `E` is a
/// generated event (`protocol.Page.frameNavigated`). OWNED by the caller.
/// Written by `Compiled`, as `encodeResult` is (GitHub #618, #629).
pub fn encodeEvent(allocator: Allocator, comptime E: type, params: E.Params, session_id: []const u8) Allocator.Error![]u8 {
    var c: Compiled = .{ .allocator = allocator };
    defer c.deinit();
    try c.bytes("{\"method\":\"" ++ E.method ++ "\",\"params\":");
    try c.write(params);
    try c.sessionTail(session_id);
    if (builtin.mode == .debug) try c.crossCheck(try encodeEventStringify(allocator, E, params, session_id));
    return c.out.toOwnedSlice(allocator);
}

/// encodeEvent as std.json.Stringify writes it: the Debug cross-check's
/// reference.
fn encodeEventStringify(allocator: Allocator, comptime E: type, params: E.Params, session_id: []const u8) Allocator.Error![]u8 {
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    const w = &out.writer;
    w.writeAll("{\"method\":\"" ++ E.method ++ "\",\"params\":") catch return error.OutOfMemory;
    json.Stringify.value(params, stringify_options, w) catch return error.OutOfMemory;
    writeSessionTail(w, session_id) catch return error.OutOfMemory;
    return out.toOwnedSlice();
}

/// An event's params alone, encoded: what a worker's thread hands its page's
/// thread (worker_fetch_observer.zig), for `encodeRawEvent` there. OWNED by
/// the caller. Written by `Compiled`, as `encodeEvent` is.
pub fn encodeParams(allocator: Allocator, comptime E: type, params: E.Params) Allocator.Error![]u8 {
    var c: Compiled = .{ .allocator = allocator };
    defer c.deinit();
    try c.write(params);
    if (builtin.mode == .debug) try c.crossCheck(json.Stringify.valueAlloc(allocator, params, stringify_options) catch return error.OutOfMemory);
    return c.out.toOwnedSlice(allocator);
}

/// `{"method":"<method>","params":<params_json>,"sessionId":...}`, the params
/// already encoded (`encodeParams`). OWNED by the caller.
pub fn encodeRawEvent(allocator: Allocator, method: []const u8, params_json: []const u8, session_id: []const u8) Allocator.Error![]u8 {
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    const w = &out.writer;
    w.writeAll("{\"method\":\"") catch return error.OutOfMemory;
    w.writeAll(method) catch return error.OutOfMemory;
    w.writeAll("\",\"params\":") catch return error.OutOfMemory;
    w.writeAll(params_json) catch return error.OutOfMemory;
    writeSessionTail(w, session_id) catch return error.OutOfMemory;
    return out.toOwnedSlice();
}

/// A message V8's inspector made (`{"id":..,"result":..}` or an event), with
/// `"sessionId"` added at its end, as DevToolsSession::AppendSessionId does
/// for its renderer's messages. OWNED by the caller.
pub fn appendSessionId(allocator: Allocator, message: []const u8, session_id: []const u8) Allocator.Error![]u8 {
    const trimmed = std.mem.trimEnd(u8, message, " \t\r\n");
    if (session_id.len == 0 or trimmed.len == 0 or trimmed[trimmed.len - 1] != '}') return allocator.dupe(u8, message);
    var out: std.Io.Writer.Allocating = .init(allocator);
    errdefer out.deinit();
    out.writer.writeAll(trimmed[0 .. trimmed.len - 1]) catch return error.OutOfMemory;
    writeSessionTail(&out.writer, session_id) catch return error.OutOfMemory;
    return out.toOwnedSlice();
}

test "parse: a command with params and a session id" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const parsed = try parse(arena.allocator(), "{\"id\":7,\"method\":\"Page.navigate\",\"params\":{\"url\":\"about:blank\"},\"sessionId\":\"S1\"}");
    const cmd = parsed.command;
    try std.testing.expectEqual(@as(i64, 7), cmd.id);
    try std.testing.expectEqualStrings("Page.navigate", cmd.method);
    try std.testing.expectEqualStrings("S1", cmd.session_id);
    try std.testing.expectEqualStrings("about:blank", cmd.params.object.get("url").?.string);
}

test "parse: crdtp's errors for malformed messages" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectEqual(Code.parse_error, (try parse(a, "{nope")).failure.code);
    try std.testing.expectEqualStrings("Message must have integer 'id' property", (try parse(a, "{\"method\":\"X.y\"}")).failure.message);
    const no_method = (try parse(a, "{\"id\":3}")).failure;
    try std.testing.expectEqual(@as(?i64, 3), no_method.id);
    try std.testing.expectEqual(Code.invalid_request, (try parse(a, "{\"id\":1,\"method\":\"X.y\",\"params\":[]}")).failure.code);
}

test "parse: \"params\": null is a command with no params (crdtp MaybeParseParams)" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    // Vitest browser mode's cdp().send('HeapProfiler.collectGarbage') -
    // Playwright's CDPSession sends `"params":null` (190 times in
    // tmp/plans/cdp1-evidence/vue-e2e-browser.protocol.log); Chrome answers.
    const parsed = try parse(arena.allocator(), "{\"id\":50,\"method\":\"HeapProfiler.collectGarbage\",\"params\":null,\"sessionId\":\"S8\"}");
    const cmd = parsed.command;
    try std.testing.expectEqual(@as(i64, 50), cmd.id);
    try std.testing.expectEqualStrings("HeapProfiler.collectGarbage", cmd.method);
    try std.testing.expectEqualStrings("S8", cmd.session_id);
    try std.testing.expectEqual(@as(usize, 0), cmd.params.object.count());
    // Any other non-object is still refused.
    try std.testing.expectEqual(Code.invalid_request, (try parse(arena.allocator(), "{\"id\":1,\"method\":\"X.y\",\"params\":3}")).failure.code);
    try std.testing.expectEqual(Code.invalid_request, (try parse(arena.allocator(), "{\"id\":1,\"method\":\"X.y\",\"params\":\"{}\"}")).failure.code);
}

test "encode: result, error and an event, sessionId last" {
    const a = std.testing.allocator;
    const r = try encodeResult(a, 1, .{ .frameId = "F", .loaderId = @as(?[]const u8, null) }, "S");
    defer a.free(r);
    try std.testing.expectEqualStrings("{\"id\":1,\"result\":{\"frameId\":\"F\"},\"sessionId\":\"S\"}", r);
    const e = try encodeError(a, 2, -32601, "'Foo.bar' wasn't found", null, "");
    defer a.free(e);
    try std.testing.expectEqualStrings("{\"id\":2,\"error\":{\"code\":-32601,\"message\":\"'Foo.bar' wasn't found\"}}", e);
    const Ev = struct {
        pub const method = "Page.loadEventFired";
        pub const Params = struct { timestamp: f64 };
    };
    const ev = try encodeEvent(a, Ev, .{ .timestamp = 1.5 }, "S");
    defer a.free(ev);
    try std.testing.expectEqualStrings("{\"method\":\"Page.loadEventFired\",\"params\":{\"timestamp\":1.5},\"sessionId\":\"S\"}", ev);
    const v8 = try appendSessionId(a, "{\"id\":4,\"result\":{}}", "S");
    defer a.free(v8);
    try std.testing.expectEqualStrings("{\"id\":4,\"result\":{},\"sessionId\":\"S\"}", v8);
}

/// `value` written by `Compiled` and by std.json.Stringify: the same bytes.
fn expectSameEncoding(value: anytype) !void {
    const allocator = std.testing.allocator;
    var c: Compiled = .{ .allocator = allocator };
    defer c.deinit();
    try c.write(value);
    const reference = try json.Stringify.valueAlloc(allocator, value, stringify_options);
    defer allocator.free(reference);
    try std.testing.expectEqualStrings(reference, c.out.items);
}

const CompiledTest = struct {
    const Kind = enum { alpha, @"two words", @"a \"quoted\" tag\n" };
    const Open = enum(u8) { a, b, _ };
    const Inner = struct {
        name: []const u8,
        count: ?i64 = null,
        kind: Kind = .alpha,
    };
    const Outer = struct {
        id: []const u8,
        ignored: bool,
        nothing: void = {},
        nested: ?Inner = null,
        list: ?[]const Inner = null,
        ratio: ?f64 = null,
        small: ?f32 = null,
        value: ?json.Value = null,
        bytes: []const u8 = "",
        open: ?Open = null,
        ids: []const u32 = &.{},
        pair: [2]u8 = .{ 1, 2 },
        @"we\"ird\\key": u8 = 0,
    };
};

test "Compiled writes what std.json.Stringify writes: structs, optionals, enums, floats, integers, arrays and std.json.Value" {
    const T = CompiledTest;
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var object: json.ObjectMap = .empty;
    try object.put(arena, "plain", .{ .string = "v" });
    try object.put(arena, "bad \xff key", .{ .integer = -7 });
    try object.put(arena, "f", .{ .float = 0.1 });
    try object.put(arena, "n", .{ .number_string = "12345678901234567890123" });
    try object.put(arena, "bad value", .{ .string = "\xc3(" });
    var array: json.Array = .init(arena);
    try array.append(.null);
    try array.append(.{ .bool = true });
    try array.append(.{ .object = object });
    const cases = [_]T.Outer{
        .{ .id = "1", .ignored = false },
        .{ .id = "", .ignored = true, .nested = .{ .name = "x", .count = 3, .kind = .@"two words" } },
        .{ .id = "q\"b\\s\n", .ignored = false, .list = &.{ .{ .name = "a" }, .{ .name = "b", .kind = .@"a \"quoted\" tag\n" } } },
        .{ .id = "empty list", .ignored = false, .list = &.{} },
        .{ .id = "f", .ignored = false, .ratio = 0.5, .small = 1.25, .bytes = "\xff\xfe" },
        .{ .id = "big", .ignored = false, .ratio = 1e300, .small = -0.0 },
        .{ .id = "tiny", .ignored = false, .ratio = 5e-324 },
        .{ .id = "open", .ignored = false, .open = .b, .ids = &.{ 0, 4294967295 } },
        .{ .id = "unnamed", .ignored = false, .open = @as(T.Open, @fromBackingInt(@intCast(7))) },
        .{ .id = "value", .ignored = false, .value = .{ .array = array } },
        .{ .id = "string value", .ignored = false, .value = .{ .string = "s\u{1F600}" } },
        .{ .id = "null value", .ignored = false, .value = .null },
    };
    for (cases) |case| try expectSameEncoding(case);
    try expectSameEncoding(@as(i64, std.math.minInt(i64)));
    try expectSameEncoding(@as(u64, std.math.maxInt(u64)));
    try expectSameEncoding(@as(?bool, null));
    try expectSameEncoding(T.Kind.alpha);
    try expectSameEncoding(error.SomeError);
    try expectSameEncoding(@as([]const []const u8, &.{ "a", "\x00" }));
}

test "Compiled writes a tagged union, a tuple and a vector as std.json.Stringify does, and hands none of them to it" {
    const Pick = union(enum) { number: i64, text: []const u8, none, inner: CompiledTest.Inner };
    const Tuple = struct { u8, []const u8, ?f64, void, ?f64, Pick };
    const values = .{
        Pick{ .number = -3 },
        Pick{ .text = "t\"\n" },
        Pick{ .none = {} },
        Pick{ .inner = .{ .name = "n", .count = 2 } },
        Tuple{ 1, "two", null, {}, 2.5, .{ .none = {} } },
        @as(@Vector(3, u8), .{ 1, 2, 3 }),
        [_]Pick{ .{ .number = 1 }, .{ .text = "" } },
    };
    inline for (values) |value| {
        try expectSameEncoding(value);
        if (builtin.mode == .debug) {
            var c: Compiled = .{ .allocator = std.testing.allocator };
            defer c.deinit();
            try c.write(value);
            try std.testing.expectEqual(@as(usize, 0), c.handoffs);
        }
    }
}

test "Compiled writes what std.json.Stringify writes: random strings of control bytes, quotes, backslashes, invalid UTF-8 and astral characters (seed 0x5eed0618)" {
    var prng = std.Random.DefaultPrng.init(0x5eed0618);
    const random = prng.random();
    const pieces = [_][]const u8{
        "a",        "Z",         " ",    "\"",   "\\",           "/",        "\x00",             "\x01", "\x1f", "\x7f", "\n", "\t", "\x08", "\x0c", "\r",
        "\xc3\xa9", "\u{1F600}", "\xff", "\xc3", "\xed\xa0\x80", "\xf0\x9f", "0123456789abcdef",
    };
    const allocator = std.testing.allocator;
    var text: std.ArrayList(u8) = .empty;
    defer text.deinit(allocator);
    for (0..4000) |_| {
        text.clearRetainingCapacity();
        const count = random.uintLessThan(usize, 48);
        for (0..count) |_| try text.appendSlice(allocator, pieces[random.uintLessThan(usize, pieces.len)]);
        // As a string (or, invalid UTF-8, an array of numbers), as a struct's
        // field, and as an object key and value of a std.json.Value.
        try expectSameEncoding(text.items);
        try expectSameEncoding(CompiledTest.Inner{ .name = text.items });
        var object: json.ObjectMap = .empty;
        defer object.deinit(allocator);
        try object.put(allocator, text.items, .{ .string = text.items });
        try expectSameEncoding(json.Value{ .object = object });
    }
}

test "encodeResult: the whole message as std.json.Stringify writes it, sessionId last" {
    const allocator = std.testing.allocator;
    const result: CompiledTest.Outer = .{ .id = "r", .ignored = true, .nested = .{ .name = "n\"" } };
    const compiled = try encodeResult(allocator, 42, result, "S\"1");
    defer allocator.free(compiled);
    const reference = try encodeResultStringify(allocator, 42, result, "S\"1");
    defer allocator.free(reference);
    try std.testing.expectEqualStrings(reference, compiled);
    const Empty = struct {};
    const bare = try encodeResult(allocator, -1, Empty{}, "");
    defer allocator.free(bare);
    try std.testing.expectEqualStrings("{\"id\":-1,\"result\":{}}", bare);
}

test "a getFullAXTree answer is written with no value handed to std.json.Stringify, byte for byte as Stringify writes it" {
    if (builtin.mode != .debug) return error.SkipZigTest;
    const A = @import("protocol/root.zig").Accessibility;
    const allocator = std.testing.allocator;
    // Every field of the answer's types, each AXValue kind of value.
    const related = [_]A.AXRelatedNode{ .{ .backendDOMNodeId = 9, .idref = "x", .text = "t\"q" }, .{ .backendDOMNodeId = 10 } };
    const sources = [_]A.AXValueSource{
        .{ .type = .relatedElement, .attribute = "aria-labelledby" },
        .{ .type = .attribute, .attribute = "aria-label", .superseded = true, .attributeValue = .{ .type = .string, .value = .{ .string = "L" } } },
        .{ .type = .contents, .value = .{ .type = .computedString, .value = .{ .string = "Go \u{1F600}\n" } }, .nativeSource = .label, .nativeSourceValue = .{ .type = .nodeList, .relatedNodes = &related }, .invalid = false, .invalidReason = "none" },
    };
    const properties = [_]A.AXProperty{
        .{ .name = .focusable, .value = .{ .type = .booleanOrUndefined, .value = .{ .bool = true } } },
        .{ .name = .checked, .value = .{ .type = .tristate, .value = .{ .string = "mixed" } } },
        .{ .name = .level, .value = .{ .type = .integer, .value = .{ .integer = 2 } } },
        .{ .name = .valuemin, .value = .{ .type = .number, .value = .{ .float = 0.5 } } },
        .{ .name = .labelledby, .value = .{ .type = .nodeList, .relatedNodes = &related } },
        .{ .name = .hiddenRoot, .value = .{ .type = .valueUndefined, .value = .null } },
    };
    const nodes = [_]A.AXNode{
        .{ .nodeId = "1", .ignored = false, .role = .{ .type = .internalRole, .value = .{ .string = "RootWebArea" } }, .chromeRole = .{ .type = .internalRole, .value = .{ .integer = 144 } }, .name = .{ .type = .computedString, .value = .{ .string = "T" }, .sources = &sources }, .properties = &properties, .childIds = &.{ "2", "3" }, .backendDOMNodeId = 1, .frameId = "F" },
        .{ .nodeId = "2", .ignored = true, .ignoredReasons = &.{.{ .name = .uninteresting, .value = .{ .type = .boolean, .value = .{ .bool = true } } }}, .role = .{ .type = .role, .value = .{ .string = "none" } }, .parentId = "1", .childIds = &.{} },
        .{ .nodeId = "-3", .ignored = false, .role = .{ .type = .role, .value = .{ .string = "slider" } }, .description = .{ .type = .computedString, .value = .{ .string = "" } }, .value = .{ .type = .number, .value = .{ .float = 1e300 } }, .parentId = "1" },
    };
    const result: A.getFullAXTree.Result = .{ .nodes = &nodes };
    var c: Compiled = .{ .allocator = allocator };
    defer c.deinit();
    try c.write(result);
    const reference = try json.Stringify.valueAlloc(allocator, result, stringify_options);
    defer allocator.free(reference);
    try std.testing.expectEqualStrings(reference, c.out.items);
    if (c.handoffs != 0) std.debug.print("a getFullAXTree answer: {d} value(s) handed to std.json.Stringify\n", .{c.handoffs});
    try std.testing.expectEqual(@as(usize, 0), c.handoffs);
}

test "a non-finite number is null, as Chrome's CDP encoder writes it (crdtp HandleDouble): NaN and both infinities, of every float width, in a field, an array, a tuple, a tagged union and a std.json.Value" {
    // GitHub #629: std.json.Stringify writes an infinity bare (`inf`, not
    // JSON) and a NaN as the string "nan".
    const allocator = std.testing.allocator;
    const nan = std.math.nan(f64);
    const inf = std.math.inf(f64);
    const Choice = union(enum) { number: f64, none };
    const Fields = struct {
        a: f64,
        b: ?f64,
        c: f32,
        d: f16,
        e: []const f64,
        f: json.Value,
        g: struct { f64, u8 },
        h: Choice,
        i: Choice,
        name: []const u8,
    };
    const array = [_]f64{ -inf, 1.5, nan };
    var c: Compiled = .{ .allocator = allocator };
    defer c.deinit();
    try c.write(Fields{
        .a = nan,
        .b = -inf,
        .c = std.math.inf(f32),
        .d = -std.math.nan(f16),
        .e = &array,
        .f = .{ .float = inf },
        .g = .{ -nan, 7 },
        .h = .{ .number = inf },
        .i = .none,
        .name = "nan",
    });
    try std.testing.expectEqualStrings(
        "{\"a\":null,\"b\":null,\"c\":null,\"d\":null,\"e\":[null,1.5,null],\"f\":null,\"g\":[null,7],\"h\":{\"number\":null},\"i\":{\"none\":{}},\"name\":\"nan\"}",
        c.out.items,
    );
}

test "encodeResult, encodeEvent and encodeParams write a non-finite number as null, beside the same answer's other bytes as std.json.Stringify writes them" {
    const allocator = std.testing.allocator;
    const result = .{ .value = std.math.inf(f64), .text = "nan", .low = -std.math.inf(f64), .none = std.math.nan(f64), .one = @as(f64, 1) };
    const answer = try encodeResult(allocator, 9, result, "S");
    defer allocator.free(answer);
    try std.testing.expectEqualStrings("{\"id\":9,\"result\":{\"value\":null,\"text\":\"nan\",\"low\":null,\"none\":null,\"one\":1},\"sessionId\":\"S\"}", answer);
    const Ev = struct {
        pub const method = "Animation.animationUpdated";
        pub const Params = struct { currentTime: f64, playbackRate: ?f64 = null, name: []const u8 };
    };
    const event = try encodeEvent(allocator, Ev, .{ .currentTime = std.math.nan(f64), .playbackRate = -std.math.inf(f64), .name = "inf" }, "S");
    defer allocator.free(event);
    try std.testing.expectEqualStrings("{\"method\":\"Animation.animationUpdated\",\"params\":{\"currentTime\":null,\"playbackRate\":null,\"name\":\"inf\"},\"sessionId\":\"S\"}", event);
    const params = try encodeParams(allocator, Ev, .{ .currentTime = std.math.inf(f64), .name = "x" });
    defer allocator.free(params);
    try std.testing.expectEqualStrings("{\"currentTime\":null,\"name\":\"x\"}", params);
}
