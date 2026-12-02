//! An MCP server run as a child process and spoken to over stdio, as an MCP
//! client does (the stdio transport: newline-delimited JSON-RPC on the
//! child's stdin and stdout; its stderr to a log file): requests wait for
//! the answer with their id, up to a deadline; notifications and the
//! server's own requests in between are skipped - but roots/list, which a
//! client that advertised roots answers with them (`roots_json`). The child
//! runs in a process group of its own, ended with it - a browser it started
//! goes too.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;

pub const Server = struct {
    gpa: Allocator,
    io: Io,
    child: std.process.Child,
    pid: i32,
    stdin: ?Io.File,
    buffer: Io.File.MultiReader.Buffer(1) = undefined,
    reader: Io.File.MultiReader = undefined,
    next_id: u64 = 1,
    ended: bool = false,
    /// The client's roots (a JSON array of {uri, name}), the answer to the
    /// server's roots/list; null: the client offers none.
    roots_json: ?[]const u8 = null,
    /// roots/list requests answered.
    roots_answered: u32 = 0,

    /// Spawn `argv` with its stderr to `stderr_path`.
    pub fn start(gpa: Allocator, io: Io, argv: []const []const u8, stderr_path: []const u8) !*Server {
        const log = try Io.Dir.cwd().createFile(io, stderr_path, .{});
        defer log.close(io);
        const self = try gpa.create(Server);
        errdefer gpa.destroy(self);
        self.* = .{
            .gpa = gpa,
            .io = io,
            .child = try std.process.spawn(io, .{
                .argv = argv,
                .stdin = .pipe,
                .stdout = .pipe,
                .stderr = .{ .file = log },
                .pgid = 0,
            }),
            .pid = undefined,
            .stdin = null,
        };
        self.pid = self.child.id.?;
        self.stdin = self.child.stdin.?;
        self.child.stdin = null;
        self.reader.init(gpa, io, self.buffer.toStreams(), &.{self.child.stdout.?});
        return self;
    }

    /// End the child (its stdin closed, then its group terminated) and free.
    pub fn stop(self: *Server) void {
        if (self.stdin) |f| f.close(self.io);
        self.stdin = null;
        std.posix.kill(-self.pid, .TERM) catch {};
        std.posix.kill(self.pid, .TERM) catch {};
        self.reader.deinit();
        _ = self.child.wait(self.io) catch {};
        // Whatever of the group outlived the TERM.
        std.posix.kill(-self.pid, .KILL) catch {};
        self.gpa.destroy(self);
    }

    fn writeLine(self: *Server, text: []const u8) !void {
        const f = self.stdin orelse return error.Closed;
        try f.writeStreamingAll(self.io, text);
        try f.writeStreamingAll(self.io, "\n");
    }

    pub fn notify(self: *Server, arena: Allocator, method: []const u8, params_json: ?[]const u8) !void {
        const line = if (params_json) |p|
            try std.fmt.allocPrint(arena, "{{\"jsonrpc\":\"2.0\",\"method\":{f},\"params\":{s}}}", .{ std.json.fmt(method, .{}), p })
        else
            try std.fmt.allocPrint(arena, "{{\"jsonrpc\":\"2.0\",\"method\":{f}}}", .{std.json.fmt(method, .{})});
        try self.writeLine(line);
    }

    /// Send a request and wait (up to `timeout_ms`) for its answer: the whole
    /// message, parsed into `arena`.
    pub fn request(self: *Server, arena: Allocator, method: []const u8, params_json: []const u8, timeout_ms: u64) !std.json.Value {
        const id = self.next_id;
        self.next_id += 1;
        try self.writeLine(try std.fmt.allocPrint(arena, "{{\"jsonrpc\":\"2.0\",\"id\":{d},\"method\":{f},\"params\":{s}}}", .{ id, std.json.fmt(method, .{}), params_json }));
        const began = Io.Timestamp.now(self.io, .awake);
        while (true) {
            const r = self.reader.reader(0);
            if (std.mem.indexOfScalar(u8, r.buffered(), '\n')) |end| {
                const line = try arena.dupe(u8, r.buffered()[0..end]);
                r.toss(end + 1);
                const message = std.json.parseFromSliceLeaky(std.json.Value, arena, line, .{}) catch continue;
                if (message != .object) continue;
                const got = message.object.get("id") orelse continue;
                // The server's own requests (ping, roots) carry ids too: an
                // answer has a result or an error.
                if (message.object.get("method")) |asked| {
                    if (rootsAnswer(arena, asked, got, self.roots_json) catch null) |answer| {
                        try self.writeLine(answer);
                        self.roots_answered += 1;
                    }
                    continue;
                }
                if (got == .integer and got.integer == @as(i64, @intCast(id))) return message;
                continue;
            }
            const elapsed: u64 = @intCast(@max(0, began.durationTo(Io.Timestamp.now(self.io, .awake)).toMilliseconds()));
            if (elapsed >= timeout_ms) return error.Timeout;
            const left: i64 = @intCast(timeout_ms - elapsed);
            self.reader.fill(4096, .{ .duration = .{ .raw = .fromMilliseconds(left), .clock = .awake } }) catch |err| switch (err) {
                error.Timeout => return error.Timeout,
                else => return error.ServerEnded,
            };
        }
    }
};

/// The answer to a server's request when it is roots/list and the client
/// has roots; null otherwise.
pub fn rootsAnswer(arena: Allocator, method: std.json.Value, id: std.json.Value, roots_json: ?[]const u8) !?[]const u8 {
    const roots = roots_json orelse return null;
    if (method != .string or !std.mem.eql(u8, method.string, "roots/list")) return null;
    return try std.fmt.allocPrint(arena, "{{\"jsonrpc\":\"2.0\",\"id\":{f},\"result\":{{\"roots\":{s}}}}}", .{ std.json.fmt(id, .{}), roots });
}

test "roots/list is answered with the client's roots, by the request's own id; nothing else is" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const roots = "[{\"uri\":\"file:///w\",\"name\":\"w\"}]";
    try std.testing.expectEqualStrings("{\"jsonrpc\":\"2.0\",\"id\":0,\"result\":{\"roots\":[{\"uri\":\"file:///w\",\"name\":\"w\"}]}}", (try rootsAnswer(arena, .{ .string = "roots/list" }, .{ .integer = 0 }, roots)).?);
    try std.testing.expectEqual(@as(?[]const u8, null), try rootsAnswer(arena, .{ .string = "ping" }, .{ .integer = 1 }, roots));
    try std.testing.expectEqual(@as(?[]const u8, null), try rootsAnswer(arena, .{ .string = "roots/list" }, .{ .integer = 1 }, null));
}

/// One tools/call's answer, as compared.
pub const Answer = struct {
    /// The text items, joined by newlines; or the JSON-RPC error's message.
    text: []const u8,
    is_error: bool,
    /// Image items (a screenshot): counted, not compared.
    images: usize = 0,
    /// What the harness did to Chrome's answer before comparing it (its
    /// user-agent nodes set apart, user_agent.zig), or why it could not.
    note: []const u8 = "",
    /// The answer as the server gave it, when the text compared differs.
    raw: ?[]const u8 = null,
};

/// A tools/call answer message, read as compared.
pub fn answerOf(arena: Allocator, message: std.json.Value) !Answer {
    if (message.object.get("error")) |e| {
        const text = if (e == .object) (if (e.object.get("message")) |m| (if (m == .string) m.string else "") else "") else "";
        return .{ .text = try std.fmt.allocPrint(arena, "JSON-RPC error: {s}", .{text}), .is_error = true };
    }
    const result = (message.object.get("result") orelse return .{ .text = "(no result)", .is_error = true }).object;
    var texts: std.ArrayList([]const u8) = .empty;
    var images: usize = 0;
    if (result.get("content")) |content| if (content == .array) for (content.array.items) |item| {
        if (item != .object) continue;
        const kind = item.object.get("type") orelse continue;
        if (kind != .string) continue;
        if (std.mem.eql(u8, kind.string, "text")) {
            if (item.object.get("text")) |t| if (t == .string) try texts.append(arena, t.string);
        } else if (std.mem.eql(u8, kind.string, "image")) images += 1;
    };
    const is_error = if (result.get("isError")) |e| (e == .bool and e.bool) else false;
    // structuredContent (--experimentalStructuredContent; lane mcp4, batch
    // E): compared as text after the content, one member per line with the
    // object members sorted (JSON objects are unordered), so the masks and
    // normalisation that read lines read it too.
    if (result.get("structuredContent")) |structured| {
        var out: std.Io.Writer.Allocating = .init(arena);
        try out.writer.writeAll("## structuredContent\n");
        try writeCanonical(arena, &out.writer, structured, 0);
        try texts.append(arena, out.written());
    }
    return .{ .text = try std.mem.join(arena, "\n", texts.items), .is_error = is_error, .images = images };
}

/// `value` as indented JSON with every object's members in key order.
pub fn writeCanonical(arena: Allocator, w: *std.Io.Writer, value: std.json.Value, depth: usize) !void {
    switch (value) {
        .object => |o| {
            if (o.count() == 0) return w.writeAll("{}");
            const keys = try arena.alloc([]const u8, o.count());
            for (o.keys(), keys) |k, *slot| slot.* = k;
            std.mem.sort([]const u8, keys, {}, struct {
                fn lessThan(_: void, a: []const u8, b: []const u8) bool {
                    return std.mem.lessThan(u8, a, b);
                }
            }.lessThan);
            try w.writeAll("{\n");
            for (keys, 0..) |k, i| {
                try w.splatByteAll(' ', (depth + 1) * 2);
                try w.print("{f}: ", .{std.json.fmt(k, .{})});
                try writeCanonical(arena, w, o.get(k).?, depth + 1);
                try w.writeAll(if (i + 1 < keys.len) ",\n" else "\n");
            }
            try w.splatByteAll(' ', depth * 2);
            try w.writeAll("}");
        },
        .array => |a| {
            if (a.items.len == 0) return w.writeAll("[]");
            try w.writeAll("[\n");
            for (a.items, 0..) |item, i| {
                try w.splatByteAll(' ', (depth + 1) * 2);
                try writeCanonical(arena, w, item, depth + 1);
                try w.writeAll(if (i + 1 < a.items.len) ",\n" else "\n");
            }
            try w.splatByteAll(' ', depth * 2);
            try w.writeAll("]");
        },
        else => try w.print("{f}", .{std.json.fmt(value, .{})}),
    }
}

test "a tools/call answer: its text items joined, isError, images counted; a JSON-RPC error as its message" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const ok = try std.json.parseFromSliceLeaky(std.json.Value, arena,
        \\{"jsonrpc":"2.0","id":3,"result":{"content":[{"type":"text","text":"a"},{"type":"image","data":"x","mimeType":"image/png"},{"type":"text","text":"b"}],"isError":true}}
    , .{});
    const a = try answerOf(arena, ok);
    try std.testing.expectEqualStrings("a\nb", a.text);
    try std.testing.expect(a.is_error);
    try std.testing.expectEqual(@as(usize, 1), a.images);
    const failed = try std.json.parseFromSliceLeaky(std.json.Value, arena,
        \\{"jsonrpc":"2.0","id":3,"error":{"code":-32602,"message":"Unknown tool: x"}}
    , .{});
    try std.testing.expectEqualStrings("JSON-RPC error: Unknown tool: x", (try answerOf(arena, failed)).text);
    // structuredContent after the text, members sorted, one per line.
    const structured = try std.json.parseFromSliceLeaky(std.json.Value, arena,
        \\{"jsonrpc":"2.0","id":4,"result":{"content":[{"type":"text","text":"t"}],"structuredContent":{"pages":[{"url":"u","id":1}],"message":"m","e":{}}}}
    , .{});
    try std.testing.expectEqualStrings(
        "t\n## structuredContent\n{\n  \"e\": {},\n  \"message\": \"m\",\n  \"pages\": [\n    {\n      \"id\": 1,\n      \"url\": \"u\"\n    }\n  ]\n}",
        (try answerOf(arena, structured)).text,
    );
}
