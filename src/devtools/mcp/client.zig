//! The MCP server's CDP client (design tmp/plans/mcp1-design.md 2.1): CDP
//! commands sent over an in-process session link (`Server.openLocal`) to
//! Crane's own devtools server, answered by the same handlers every client
//! reaches. Used by one thread - the MCP server's - which blocks in `call`
//! while the devtools and Browser threads work; events that come meanwhile
//! go to the sink as they arrive, so the server's records (pages, console,
//! network, dialogs) are current whenever a tool reads them.

const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const LocalLink = @import("../server.zig").LocalLink;
const SessionLink = @import("../outbound.zig").SessionLink;
const platform = @import("platform");

/// A command's answer: the whole message, parsed. `deinit` frees it.
pub const Response = struct {
    parsed: std.json.Parsed(std.json.Value),

    pub fn deinit(self: *Response) void {
        self.parsed.deinit();
    }

    /// The `result` object, or null for an error answer.
    pub fn result(self: *const Response) ?std.json.Value {
        return self.parsed.value.object.get("result");
    }

    /// The error's message, or null for a result.
    pub fn errorMessage(self: *const Response) ?[]const u8 {
        const e = self.parsed.value.object.get("error") orelse return null;
        if (e != .object) return "error";
        const m = e.object.get("message") orelse return "error";
        return if (m == .string) m.string else "error";
    }
};

/// A command's answer kept as its text (`callText`), for a caller that reads
/// it with a reader of its own. `deinit` frees it.
pub const TextResponse = struct {
    allocator: Allocator,
    text: []u8,

    pub fn deinit(self: *TextResponse) void {
        self.allocator.free(self.text);
    }
};

/// Where events go: `method` and `params` are borrowed for the call;
/// `session_id` is empty for the browser session's.
pub const EventSink = struct {
    context: *anyopaque,
    on_event: *const fn (context: *anyopaque, method: []const u8, params: std.json.Value, session_id: []const u8) void,
};

pub const Client = struct {
    allocator: Allocator,
    link: *LocalLink,
    next_id: i64 = 1,
    sink: ?EventSink = null,
    /// Debug builds: what the client did with the messages it took (GitHub
    /// #618's tests read it).
    counts: if (builtin.mode == .debug) Counts else void = if (builtin.mode == .debug) .{} else {},

    pub const Counts = struct {
        /// Bytes of messages parsed into std.json.Value.
        parsed_bytes: usize = 0,
        /// Answers kept as their text for the caller's own reader
        /// (`callText`), and their bytes.
        text_answers: usize = 0,
        text_answer_bytes: usize = 0,
        /// Of those, answers not in the id-first form, known by a parse.
        text_fallbacks: usize = 0,
    };

    pub const Error = error{ Timeout, Closed, OutOfMemory };

    /// Send `method` with `params_json` (an object's text; "{}" when none)
    /// on `session_id` (empty: the browser session) and wait up to
    /// `timeout_ms` of wall time for its answer, dispatching events as they
    /// come. The deadline is the clock's: events arriving never push it
    /// back (GH #120 - a page that logged at every timer turn kept a wait
    /// that counted only its quiet 10 ms slices from ever ending).
    pub fn call(self: *Client, method: []const u8, params_json: []const u8, session_id: []const u8, timeout_ms: u32) Error!Response {
        const id = try self.send(method, params_json, session_id);
        const deadline = Deadline.after(timeout_ms);
        while (deadline.leftNs()) |left_ns| {
            const text = self.link.receive(@min(left_ns, slice_ns)) orelse {
                if (self.link.closed) return error.Closed;
                continue;
            };
            if (try self.take(text, id)) |response| return response;
        }
        return error.Timeout;
    }

    /// Like `call` (the same deadline, events dispatched as they come), but
    /// the answer is kept as its text, never parsed here: for an answer the
    /// caller reads in one pass itself (take_snapshot's getFullAXTree, GitHub
    /// #618: parsing it into JSON values was three quarters of the
    /// snapshot's cost over the tree).
    pub fn callText(self: *Client, method: []const u8, params_json: []const u8, session_id: []const u8, timeout_ms: u32) Error!TextResponse {
        const id = try self.send(method, params_json, session_id);
        const deadline = Deadline.after(timeout_ms);
        while (deadline.leftNs()) |left_ns| {
            const text = self.link.receive(@min(left_ns, slice_ns)) orelse {
                if (self.link.closed) return error.Closed;
                continue;
            };
            if (try self.takeText(text, id)) |answer| return .{ .allocator = self.allocator, .text = answer };
        }
        return error.Timeout;
    }

    /// Like `call` (the same wall-clock deadline), but stops waiting
    /// immediately and returns `error.Aborted`
    /// once `abort.*` becomes true (e.g., an event such as
    /// `Page.javascriptDialogOpening` paused the Browser thread during an
    /// interactive action). Any reply that arrives later is ignored by `take`.
    pub fn callOrAbort(self: *Client, method: []const u8, params_json: []const u8, session_id: []const u8, timeout_ms: u32, abort: *const bool) (Error || error{Aborted})!Response {
        const id = try self.send(method, params_json, session_id);
        const deadline = Deadline.after(timeout_ms);
        while (deadline.leftNs()) |left_ns| {
            if (abort.*) return error.Aborted;
            const text = self.link.receive(@min(left_ns, slice_ns)) orelse {
                if (abort.*) return error.Aborted;
                if (self.link.closed) return error.Closed;
                continue;
            };
            if (try self.take(text, id)) |response| return response;
            if (abort.*) return error.Aborted;
        }
        return error.Timeout;
    }

    /// Send a command without waiting: its answer is dropped when it comes
    /// (Puppeteer's `void dialog.accept()`). Safe inside an event's
    /// dispatch, where a waiting `call` would take the answers of the call
    /// that dispatched it.
    pub fn post(self: *Client, method: []const u8, params_json: []const u8, session_id: []const u8) Error!void {
        _ = try self.send(method, params_json, session_id);
    }

    fn send(self: *Client, method: []const u8, params_json: []const u8, session_id: []const u8) Error!i64 {
        const id = self.next_id;
        self.next_id += 1;
        var out: std.Io.Writer.Allocating = .init(self.allocator);
        defer out.deinit();
        const w = &out.writer;
        w.print("{{\"id\":{d},\"method\":", .{id}) catch return error.OutOfMemory;
        std.json.Stringify.encodeJsonString(method, .{}, w) catch return error.OutOfMemory;
        w.writeAll(",\"params\":") catch return error.OutOfMemory;
        w.writeAll(params_json) catch return error.OutOfMemory;
        if (session_id.len != 0) {
            w.writeAll(",\"sessionId\":") catch return error.OutOfMemory;
            std.json.Stringify.encodeJsonString(session_id, .{}, w) catch return error.OutOfMemory;
        }
        w.writeAll("}") catch return error.OutOfMemory;
        self.link.send(out.written()) catch |err| return switch (err) {
            error.OutOfMemory => error.OutOfMemory,
            else => error.Closed,
        };
        return id;
    }

    /// Dispatch every message that is there or comes before `wait_ns` of
    /// wall time has passed since the call (0: only what is there now,
    /// `pumpQueued`), then return - also while messages keep coming, so a
    /// caller waiting on a condition or a deadline gets control back at least
    /// every `wait_ns`. Whether any came.
    pub fn pump(self: *Client, wait_ns: u64) Error!bool {
        if (wait_ns == 0) return self.pumpQueued();
        var any = false;
        const end_ns = nowNs() + wait_ns;
        var left_ns = wait_ns;
        while (self.link.receive(left_ns)) |text| {
            any = true;
            try self.dispatchStray(text);
            const now_ns = nowNs();
            if (now_ns >= end_ns) break;
            left_ns = end_ns - now_ns;
        }
        return any;
    }

    /// pump(0): what is there now, and no more - what an earlier, time-bound
    /// pump left taken (LocalLink.pending), then the server's whole queue as
    /// one receive takes it into `pending` once those are dispatched. Not
    /// "until nothing is left": events that come faster than this thread
    /// dispatches them (a page logging at every timer turn, under
    /// ThreadSanitizer and a leak-checking allocator) would keep a tool
    /// call's opening pump from ever ending (GH #120).
    fn pumpQueued(self: *Client) Error!bool {
        var any = false;
        var left = self.link.pending.items.len;
        var took = false;
        while (true) {
            if (left == 0) {
                if (took) break;
                took = true;
                const text = self.link.receive(0) orelse break;
                any = true;
                try self.dispatchStray(text);
                left = self.link.pending.items.len;
                continue;
            }
            // A receive may skip what is no message: `left` bounds the loop
            // whatever it counts.
            const text = self.link.receive(0) orelse break;
            left -= 1;
            any = true;
            try self.dispatchStray(text);
        }
        return any;
    }

    /// An event to the sink, or an answer nobody waits for dropped.
    fn dispatchStray(self: *Client, text: []u8) Error!void {
        if (try self.take(text, null)) |r| {
            var stray = r;
            stray.deinit();
        }
    }

    /// Parse `text` (OWNED: freed here): the answer to `want` when it is
    /// that, else an event (to the sink) or a stray answer (dropped).
    fn take(self: *Client, text: []u8, want: ?i64) Error!?Response {
        defer self.allocator.free(text);
        const parsed = (try self.parse(text)) orelse return null;
        return self.route(parsed, want);
    }

    /// `text` (OWNED) when it is the answer to `want`, kept as text: an
    /// answer in the id-first form Crane's encoders and V8's inspector write
    /// (SessionLink.responseId) is known by its id without a parse. A
    /// message in any other form is parsed as `take` parses it, and kept
    /// when it is that answer after all; else it is an event (to the sink)
    /// or a stray answer (dropped), as in `take`.
    fn takeText(self: *Client, text: []u8, want: i64) Error!?[]u8 {
        if (SessionLink.responseId(text)) |id| {
            if (id != want) {
                // An answer nobody waits for, as `take` drops it.
                self.allocator.free(text);
                return null;
            }
            self.countText(text, false);
            return text;
        }
        const parsed = (self.parse(text) catch |err| {
            self.allocator.free(text);
            return err;
        }) orelse {
            self.allocator.free(text);
            return null;
        };
        if (self.route(parsed, want)) |answer| {
            var known = answer;
            known.deinit();
            self.countText(text, true);
            return text;
        }
        self.allocator.free(text);
        return null;
    }

    fn countText(self: *Client, text: []const u8, fallback: bool) void {
        if (builtin.mode != .debug) return;
        self.counts.text_answers += 1;
        self.counts.text_answer_bytes += text.len;
        if (fallback) self.counts.text_fallbacks += 1;
    }

    /// `text` (borrowed) as JSON values that own their bytes, or null when
    /// it is no JSON object.
    fn parse(self: *Client, text: []const u8) Error!?std.json.Parsed(std.json.Value) {
        if (builtin.mode == .debug) self.counts.parsed_bytes += text.len;
        const parsed = std.json.parseFromSlice(std.json.Value, self.allocator, text, .{}) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return null,
        };
        if (parsed.value != .object) {
            parsed.deinit();
            return null;
        }
        return parsed;
    }

    /// A parsed message (OWNED): the answer to `want` when it is that, else
    /// an event (to the sink) or a stray answer, both freed here.
    fn route(self: *Client, parsed: std.json.Parsed(std.json.Value), want: ?i64) ?Response {
        const object = parsed.value.object;
        if (object.get("id")) |id| {
            if (want != null and id == .integer and id.integer == want.?) return .{ .parsed = parsed };
            parsed.deinit();
            return null;
        }
        defer parsed.deinit();
        const method = object.get("method") orelse return null;
        if (method != .string) return null;
        const params: std.json.Value = object.get("params") orelse .{ .object = .empty };
        const session: []const u8 = if (object.get("sessionId")) |s| (if (s == .string) s.string else "") else "";
        if (self.sink) |sink| sink.on_event(sink.context, method.string, params, session);
        return null;
    }
};

/// The longest single wait on the link: a call checks its deadline (and
/// callOrAbort its abort flag) at least this often.
const slice_ns: u64 = 10 * std.time.ns_per_ms;

/// The monotonic clock, in ns (the platform's).
fn nowNs() u64 {
    return platform.monotonicNow().ns;
}

/// A wall-clock deadline `ms` from now.
pub const Deadline = struct {
    end_ns: u64,

    pub fn after(ms: u32) Deadline {
        return .{ .end_ns = nowNs() + @as(u64, ms) * std.time.ns_per_ms };
    }

    /// The time left, or null once it has passed.
    pub fn leftNs(self: Deadline) ?u64 {
        const now_ns = nowNs();
        return if (now_ns < self.end_ns) self.end_ns - now_ns else null;
    }

    /// The time left in whole ms (0 once it has passed), for a wait that
    /// takes a timeout in ms.
    pub fn leftMs(self: Deadline) u32 {
        const left_ns = self.leftNs() orelse return 0;
        return @intCast(@min(std.math.divCeil(u64, left_ns, std.time.ns_per_ms) catch unreachable, std.math.maxInt(u32)));
    }
};

/// `value` as JSON text (a string's quoted form), in `arena`.
pub fn jsonText(arena: Allocator, value: anytype) Allocator.Error![]u8 {
    return std.json.Stringify.valueAlloc(arena, value, .{ .emit_null_optional_fields = false });
}

test "an answer kept as text: known by the id-first form without a parse, by a parse in any other form; other messages dispatched or dropped" {
    const testing = std.testing;
    const Events = struct {
        count: usize = 0,
        fn on(context: *anyopaque, method: []const u8, params: std.json.Value, session_id: []const u8) void {
            _ = params;
            _ = session_id;
            const self: *@This() = @ptrCast(@alignCast(context));
            if (std.mem.eql(u8, method, "Page.loadEventFired")) self.count += 1;
        }
    };
    var events: Events = .{};
    // takeText reads no link: the messages are handed to it as the link
    // would hand them.
    var client: Client = .{ .allocator = testing.allocator, .link = undefined, .sink = .{ .context = &events, .on_event = Events.on } };
    // Crane's form, the id first: kept with no parse.
    const first = (try client.takeText(try testing.allocator.dupe(u8, "{\"id\":7,\"result\":{\"nodes\":[]}}"), 7)).?;
    defer testing.allocator.free(first);
    try testing.expectEqualStrings("{\"id\":7,\"result\":{\"nodes\":[]}}", first);
    if (builtin.mode == .debug) try testing.expectEqual(@as(usize, 0), client.counts.parsed_bytes);
    // Any other form: known by a parse, kept whole.
    const last = (try client.takeText(try testing.allocator.dupe(u8, "{\"result\":{\"nodes\":[]},\"id\":8}"), 8)).?;
    defer testing.allocator.free(last);
    try testing.expectEqualStrings("{\"result\":{\"nodes\":[]},\"id\":8}", last);
    // Another command's answer, either form: dropped, as `take` drops it.
    try testing.expect((try client.takeText(try testing.allocator.dupe(u8, "{\"id\":3,\"result\":{}}"), 9)) == null);
    try testing.expect((try client.takeText(try testing.allocator.dupe(u8, "{\"result\":{},\"id\":3}"), 9)) == null);
    // An event: to the sink; text that is no JSON object: dropped.
    try testing.expect((try client.takeText(try testing.allocator.dupe(u8, "{\"method\":\"Page.loadEventFired\",\"params\":{}}"), 9)) == null);
    try testing.expectEqual(@as(usize, 1), events.count);
    try testing.expect((try client.takeText(try testing.allocator.dupe(u8, "[1,2]"), 9)) == null);
    if (builtin.mode == .debug) {
        try testing.expectEqual(@as(usize, 2), client.counts.text_answers);
        try testing.expectEqual(@as(usize, 1), client.counts.text_fallbacks);
    }
}
