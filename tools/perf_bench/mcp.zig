//! A minimal client of Crane's MCP server (GitHub #557): one `tools/call`
//! per HTTP request, in the MCP's stateless 2026-07-28 era over Streamable
//! HTTP (src/devtools/mcp/http.zig) - a POST to /mcp on loopback with the
//! bearer token, the protocol version in its header and its `_meta`, and the
//! method and tool name in `Mcp-Method` and `Mcp-Name`. The runner's `mcp`
//! pages drive a Crane build through it (runner.zig `McpLink`): the real path
//! an agent's get_page_markdown takes, timed as a workload.
//!
//! The bearer token is the runner's, made per launch from the operating
//! system's entropy (`newToken`, never a seeded generator) and handed to the
//! crane in CRANE_MCP_TOKEN, its documented variable (GitHub #110): the crane
//! then prints only where it came from, so the token reaches no log. Nothing
//! here writes it anywhere but the request's Authorization header.

const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;

/// The stateless era: no initialize, no session id (http.zig `is_modern`).
pub const protocol_version = "2026-07-28";

/// The variable the crane reads its MCP server's token from
/// (tools/browser_cli.zig `mcp_token_variable`).
pub const token_variable = "CRANE_MCP_TOKEN";

/// 256 bits, as the crane's own per-start token.
pub const token_bytes = 32;
pub const Token = [token_bytes * 2]u8;

/// A fresh token: `token_bytes` of the operating system's entropy
/// (Io.randomSecure: a syscall each time, no stored generator state), in
/// lowercase hex.
pub fn newToken(io: Io) Io.RandomSecureError!Token {
    var raw: [token_bytes]u8 = undefined;
    try io.randomSecure(&raw);
    return std.fmt.bytesToHex(raw, .lower);
}

/// An MCP tool's name as Crane's tools are named (`get_page_markdown`):
/// lowercase letters, digits and `_`, at most 64. Anything else is refused
/// before a request is made - the name goes into the `Mcp-Name` header.
pub fn isToolName(name: []const u8) bool {
    if (name.len == 0 or name.len > 64) return false;
    for (name) |c| if (!((c >= 'a' and c <= 'z') or std.ascii.isDigit(c) or c == '_')) return false;
    return true;
}

pub const CallError = error{
    /// The tool's name is not one `isToolName` takes.
    BadToolName,
    /// Not an HTTP 200 with a JSON body that is a JSON-RPC answer.
    BadResponse,
    /// HTTP 401: the server refused the token.
    Unauthorized,
    /// HTTP 429: the server's rate limit (http.zig: 600 requests a token in
    /// 10 s, 120 a connection).
    RateLimited,
    /// A JSON-RPC error, or a tool result with `isError`.
    ToolFailed,
};

/// The most a response may be: a page's Markdown, JSON-escaped.
pub const max_response = 64 * 1024 * 1024;

/// A tools/call's answer: its result's first content item's text, and
/// whether the result is the tool's own error (`isError`, or a JSON-RPC
/// error, whose message is then the text) - an argument the tool refused, a
/// page it could not reach.
pub const Answer = struct {
    text: []const u8,
    tool_error: bool = false,
};

/// One `tools/call` of `tool` with `arguments` (a JSON object's text) on the
/// MCP server at 127.0.0.1:`port`; its answer, in `arena`. In the stateless
/// era a page tool names its page (`pageId`, list_pages' number): no session
/// has a selected one.
pub fn callTool(arena: Allocator, io: Io, port: u16, token: []const u8, id: u32, tool: []const u8, arguments: []const u8) !Answer {
    if (!isToolName(tool)) return error.BadToolName;
    const body = try requestBody(arena, id, tool, arguments);
    const address: Io.net.IpAddress = .{ .ip4 = Io.net.Ip4Address.loopback(port) };
    const stream = try address.connect(io, .{ .mode = .stream });
    defer stream.close(io);
    var in_buf: [64 * 1024]u8 = undefined;
    var out_buf: [4096]u8 = undefined;
    var reader = stream.reader(io, &in_buf);
    var writer = stream.writer(io, &out_buf);
    const w = &writer.interface;
    try w.print("POST /mcp HTTP/1.1\r\nHost: 127.0.0.1:{d}\r\nAuthorization: Bearer {s}\r\nAccept: application/json, text/event-stream\r\nContent-Type: application/json\r\nMCP-Protocol-Version: {s}\r\nMcp-Method: tools/call\r\nMcp-Name: {s}\r\nContent-Length: {d}\r\nConnection: close\r\n\r\n", .{ port, token, protocol_version, tool, body.len });
    try w.writeAll(body);
    try w.flush();
    const response = try readResponse(arena, &reader.interface);
    return answerOf(arena, response, id);
}

/// The JSON-RPC request of one stateless call (http.zig checks `Mcp-Name`
/// against `params.name` and the version against `_meta`).
pub fn requestBody(arena: Allocator, id: u32, tool: []const u8, arguments: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena, "{{\"jsonrpc\":\"2.0\",\"id\":{d},\"method\":\"tools/call\",\"params\":{{\"name\":\"{s}\",\"arguments\":{s},\"_meta\":{{\"io.modelcontextprotocol/protocolVersion\":\"{s}\",\"io.modelcontextprotocol/clientCapabilities\":{{}}}}}}}}", .{ id, tool, arguments, protocol_version });
}

/// An HTTP response's JSON body: a 200 whose body is Content-Length bytes,
/// or everything to the end of the connection.
fn readResponse(arena: Allocator, r: *Io.Reader) ![]const u8 {
    var all: std.ArrayList(u8) = .empty;
    var head_end: ?usize = null;
    var length: ?usize = null;
    while (true) {
        try all.appendSlice(arena, r.buffered());
        r.tossBuffered();
        if (head_end == null) if (std.mem.indexOf(u8, all.items, "\r\n\r\n")) |at| {
            head_end = at + 4;
            const head = all.items[0..at];
            if (std.mem.startsWith(u8, head, "HTTP/1.1 401")) return error.Unauthorized;
            if (std.mem.startsWith(u8, head, "HTTP/1.1 429")) return error.RateLimited;
            if (!std.mem.startsWith(u8, head, "HTTP/1.1 200")) return error.BadResponse;
            if (!headerIs(head, "content-type", "application/json")) return error.BadResponse;
            length = contentLength(head);
        };
        if (head_end) |start| if (length) |n| if (all.items.len - start >= n) return all.items[start..][0..n];
        if (all.items.len > max_response) return error.BadResponse;
        r.fillMore() catch |err| switch (err) {
            error.EndOfStream => {
                const start = head_end orelse return error.BadResponse;
                if (length != null) return error.BadResponse;
                return all.items[start..];
            },
            else => return err,
        };
    }
}

fn headerValue(head: []const u8, name: []const u8) ?[]const u8 {
    var lines = std.mem.splitSequence(u8, head, "\r\n");
    _ = lines.next();
    while (lines.next()) |line| {
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        if (!std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " \t"), name)) continue;
        return std.mem.trim(u8, line[colon + 1 ..], " \t");
    }
    return null;
}

/// Whether header `name`'s media type (before any parameter) is `value`.
fn headerIs(head: []const u8, name: []const u8, value: []const u8) bool {
    const v = headerValue(head, name) orelse return false;
    const essence = std.mem.trim(u8, v[0 .. std.mem.indexOfScalar(u8, v, ';') orelse v.len], " \t");
    return std.ascii.eqlIgnoreCase(essence, value);
}

fn contentLength(head: []const u8) ?usize {
    const v = headerValue(head, "content-length") orelse return null;
    return std.fmt.parseInt(usize, v, 10) catch null;
}

/// A tools/call answer to `id`: its first content item's text, and whether
/// it is the tool's error.
pub fn answerOf(arena: Allocator, body: []const u8, id: u32) !Answer {
    const parsed = std.json.parseFromSliceLeaky(std.json.Value, arena, body, .{}) catch return error.BadResponse;
    if (parsed != .object) return error.BadResponse;
    const answer_id = parsed.object.get("id") orelse return error.BadResponse;
    if (answer_id != .integer or answer_id.integer != id) return error.BadResponse;
    if (parsed.object.get("error")) |rpc_error| {
        const message = if (rpc_error == .object) rpc_error.object.get("message") else null;
        return .{ .text = if (message) |m| (if (m == .string) m.string else "") else "", .tool_error = true };
    }
    const result = parsed.object.get("result") orelse return error.BadResponse;
    if (result != .object) return error.BadResponse;
    const tool_error = if (result.object.get("isError")) |e| e == .bool and e.bool else false;
    const content = result.object.get("content") orelse return error.BadResponse;
    if (content != .array or content.array.items.len == 0) return error.BadResponse;
    const first = content.array.items[0];
    if (first != .object) return error.BadResponse;
    const text = first.object.get("text") orelse return error.BadResponse;
    if (text != .string) return error.BadResponse;
    return .{ .text = text.string, .tool_error = tool_error };
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "a token is 256 bits of entropy in lowercase hex, a new one each time" {
    const a = try newToken(testing.io);
    const b = try newToken(testing.io);
    try testing.expectEqual(@as(usize, 64), a.len);
    for (a) |c| try testing.expect(std.ascii.isDigit(c) or (c >= 'a' and c <= 'f'));
    try testing.expect(!std.mem.eql(u8, &a, &b));
}

test "the request body: a stateless tools/call naming its tool, its arguments and the 2026-07-28 era in _meta" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const body = try requestBody(arena.allocator(), 7, "get_page_markdown", "{\"mode\":\"full\"}");
    try testing.expectEqualStrings("{\"jsonrpc\":\"2.0\",\"id\":7,\"method\":\"tools/call\",\"params\":{\"name\":\"get_page_markdown\",\"arguments\":{\"mode\":\"full\"},\"_meta\":{\"io.modelcontextprotocol/protocolVersion\":\"2026-07-28\",\"io.modelcontextprotocol/clientCapabilities\":{}}}}", body);
    // It is JSON.
    _ = try std.json.parseFromSliceLeaky(std.json.Value, arena.allocator(), body, .{});
}

test "tool names: Crane's form only, so nothing reaches the Mcp-Name header but a name" {
    try testing.expect(isToolName("get_page_markdown"));
    try testing.expect(isToolName("list_page_links"));
    try testing.expect(!isToolName(""));
    try testing.expect(!isToolName("get_page_markdown\r\nX-Injected: 1"));
    try testing.expect(!isToolName("Get Page"));
    try testing.expectError(error.BadToolName, callTool(testing.allocator, testing.io, 1, "t", 1, "a b", "{}"));
}

test "an answer's text; a tool's error and a JSON-RPC error are the tool's errors, with their text; another id or no JSON fails" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const ok = try answerOf(a, "{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"content\":[{\"type\":\"text\",\"text\":\"# Title\\n\"}]}}", 3);
    try testing.expectEqualStrings("# Title\n", ok.text);
    try testing.expect(!ok.tool_error);
    // The tool's own error, as Crane's server answers a stateless page tool
    // called without its page.
    const refused = try answerOf(a, "{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"resultType\":\"complete\",\"content\":[{\"type\":\"text\",\"text\":\"Input validation error: Invalid arguments for tool get_page_markdown: pageId: Invalid input: expected number, received undefined\"}],\"isError\":true}}", 3);
    try testing.expect(refused.tool_error);
    try testing.expect(std.mem.startsWith(u8, refused.text, "Input validation error"));
    const rpc = try answerOf(a, "{\"jsonrpc\":\"2.0\",\"id\":3,\"error\":{\"code\":-32602,\"message\":\"Unknown tool\"}}", 3);
    try testing.expect(rpc.tool_error);
    try testing.expectEqualStrings("Unknown tool", rpc.text);
    try testing.expectError(error.BadResponse, answerOf(a, "{\"jsonrpc\":\"2.0\",\"id\":4,\"result\":{\"content\":[{\"type\":\"text\",\"text\":\"x\"}]}}", 3));
    try testing.expectError(error.BadResponse, answerOf(a, "not json", 3));
}

/// Crane's MCP server as the client meets it: one request a connection,
/// answered with `status` and `answer` (the request's id put in), keeping
/// the request's head and body.
const FakeServer = struct {
    listener: Io.net.Server,
    thread: std.Thread = undefined,
    status: std.http.Status = .ok,
    /// The result object's text.
    result: []const u8 = "{\"content\":[{\"type\":\"text\",\"text\":\"# Docs\\n\\nText.\\n\"}]}",
    head_buf: [2048]u8 = undefined,
    head_len: usize = 0,
    body_buf: [1024]u8 = undefined,
    body_len: usize = 0,

    fn port(self: *const FakeServer) u16 {
        return self.listener.socket.address.getPort();
    }

    fn serve(self: *FakeServer) void {
        const io = testing.io;
        const stream = self.listener.accept(io) catch return;
        defer stream.close(io);
        var in_buf: [8192]u8 = undefined;
        var out_buf: [8192]u8 = undefined;
        var reader = stream.reader(io, &in_buf);
        var writer = stream.writer(io, &out_buf);
        var http: std.http.Server = .init(&reader.interface, &writer.interface);
        var request = http.receiveHead() catch return;
        const head = request.head_buffer;
        @memcpy(self.head_buf[0..head.len], head);
        self.head_len = head.len;
        const length: usize = @intCast(request.head.content_length orelse 0);
        var body_reader_buf: [1024]u8 = undefined;
        const body = request.readerExpectNone(&body_reader_buf);
        body.readSliceAll(self.body_buf[0..length]) catch return;
        self.body_len = length;
        var answer_buf: [1024]u8 = undefined;
        const answer = std.fmt.bufPrint(&answer_buf, "{{\"jsonrpc\":\"2.0\",\"id\":5,\"result\":{s}}}", .{self.result}) catch return;
        request.respond(if (self.status == .ok) answer else "", .{ .status = self.status, .keep_alive = false, .extra_headers = &.{.{ .name = "content-type", .value = "application/json" }} }) catch return;
    }
};

test "a tools/call over HTTP: the bearer token, the era's headers and the body sent; the content's text returned" {
    const io = testing.io;
    const address: Io.net.IpAddress = .{ .ip4 = Io.net.Ip4Address.loopback(0) };
    var server: FakeServer = .{ .listener = try address.listen(io, .{ .reuse_address = true }) };
    defer server.listener.deinit(io);
    server.thread = try std.Thread.spawn(.{}, FakeServer.serve, .{&server});
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const answer = try callTool(arena.allocator(), io, server.port(), "abc123", 5, "get_page_markdown", "{}");
    server.thread.join();
    try testing.expectEqualStrings("# Docs\n\nText.\n", answer.text);
    try testing.expect(!answer.tool_error);
    const head = server.head_buf[0..server.head_len];
    try testing.expect(std.mem.startsWith(u8, head, "POST /mcp HTTP/1.1\r\n"));
    try testing.expect(std.mem.indexOf(u8, head, "\r\nAuthorization: Bearer abc123\r\n") != null);
    try testing.expect(std.mem.indexOf(u8, head, "\r\nMCP-Protocol-Version: 2026-07-28\r\n") != null);
    try testing.expect(std.mem.indexOf(u8, head, "\r\nMcp-Method: tools/call\r\n") != null);
    try testing.expect(std.mem.indexOf(u8, head, "\r\nMcp-Name: get_page_markdown\r\n") != null);
    try testing.expectEqualStrings(try requestBody(arena.allocator(), 5, "get_page_markdown", "{}"), server.body_buf[0..server.body_len]);
}

test "a tools/call the server refuses: 401 is Unauthorized, 429 RateLimited, any other status a bad response" {
    const io = testing.io;
    const address: Io.net.IpAddress = .{ .ip4 = Io.net.Ip4Address.loopback(0) };
    for ([_]struct { std.http.Status, anyerror }{ .{ .unauthorized, error.Unauthorized }, .{ .too_many_requests, error.RateLimited }, .{ .bad_request, error.BadResponse } }) |case| {
        var server: FakeServer = .{ .listener = try address.listen(io, .{ .reuse_address = true }), .status = case[0] };
        defer server.listener.deinit(io);
        server.thread = try std.Thread.spawn(.{}, FakeServer.serve, .{&server});
        var arena: std.heap.ArenaAllocator = .init(testing.allocator);
        defer arena.deinit();
        try testing.expectError(case[1], callTool(arena.allocator(), io, server.port(), "wrong", 5, "get_page_markdown", "{}"));
        server.thread.join();
    }
}
