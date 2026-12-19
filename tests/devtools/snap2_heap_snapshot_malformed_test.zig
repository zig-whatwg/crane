//! GitHub #639: the MCP server loads a .heapsnapshot file the caller names
//! (heap_snapshot.Cache.getOrLoad) and reads its meta `node_types` with
//! std.json's scanner. Between two items it peeked the next token and, for
//! anything but `]` or `[`, called `skipValue()`: std.json's
//! peekNextTokenType reports a `}` there, or the end of a truncated file, as
//! a closing token without checking it, and Scanner.skipValue of a closing
//! token is unreachable - a panic. A file cut off inside node_types (an
//! interrupted write) or closing it with `}` must answer "Failed to parse
//! heap snapshot", as any other malformed file does.

const std = @import("std");
const testing = std.testing;
const devtools = @import("devtools");
const McpServer = devtools.mcp.server.McpServer;
const browser_mod = @import("browser");
const replay = @import("cdpr_replay.zig");

fn callTool(server: *McpServer, arena: std.mem.Allocator, name: []const u8, args: []const u8) !struct { text: []const u8, is_error: bool } {
    const params = try std.fmt.allocPrint(arena, "{{\"name\":{f},\"arguments\":{s}}}", .{ std.json.fmt(name, .{}), args });
    const req = try std.fmt.allocPrint(arena, "{{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{s}}}", .{params});
    const raw = (try server.handle(arena, req)) orelse return error.NoResponse;
    const parsed = try std.json.parseFromSliceLeaky(std.json.Value, arena, raw, .{});
    const res = parsed.object.get("result") orelse return error.RpcError;
    const is_err = if (res.object.get("isError")) |v| v == .bool and v.bool else false;
    const text = res.object.get("content").?.array.items[0].object.get("text").?.string;
    return .{ .text = text, .is_error = is_err };
}

const head =
    \\{"snapshot":{"meta":{"node_fields":["type","name","id","self_size","edge_count"],
    \\"node_types":[["hidden","array","string","object"],"string","number"
;

test "a heap snapshot file cut off inside node_types, or closing it with '}', fails to parse instead of panicking" {
    var gpa = replay.LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();

    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    // Cut off after an item; and an item list closed by the wrong bracket.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "truncated.heapsnapshot", .data = head });
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "misbracketed.heapsnapshot", .data = head ++ "},\"node_count\":0}}" });
    const dir_path = try tmp.dir.realPathFileAlloc(testing.io, ".", allocator);
    defer allocator.free(dir_path);

    var host = try browser_mod.BrowserHost.start(allocator, .{});
    defer host.stop();
    const dt = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer dt.stop();
    const roots = [_][]const u8{dir_path};
    const srv = try McpServer.createWith(allocator, dt, .{ .filesystem_roots = &roots, .memory_debugging = true });
    defer srv.destroy();

    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    for ([_][]const u8{ "truncated", "misbracketed" }) |name| {
        const path = try std.fmt.allocPrint(arena, "{s}/{s}.heapsnapshot", .{ dir_path, name });
        const summary = try callTool(srv, arena, "get_heapsnapshot_summary", try std.fmt.allocPrint(arena, "{{\"filePath\":{f}}}", .{std.json.fmt(path, .{})}));
        try testing.expect(summary.is_error);
        try testing.expect(std.mem.indexOf(u8, summary.text, "Failed to parse heap snapshot") != null);
    }
}

test "the loader's other skips follow a key: a file cut off after a key's colon, or with '}' for its value, fails to parse" {
    // heap_snapshot.zig skips an unknown key's value at the top, in the
    // snapshot header and in its meta: after a key the scanner checks the
    // colon and refuses a closing bracket, so these are parse errors, not
    // the closing-token skip of #639.
    var gpa = replay.LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();

    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const files = [_]struct { []const u8, []const u8 }{
        .{ "top-cut", "{\"x\":" },
        .{ "top-close", "{\"x\":}" },
        .{ "header-cut", "{\"snapshot\":{\"x\":" },
        .{ "header-close", "{\"snapshot\":{\"x\":]}" },
        .{ "meta-cut", "{\"snapshot\":{\"meta\":{\"x\":" },
        .{ "meta-close", "{\"snapshot\":{\"meta\":{\"x\":}}}" },
    };
    for (files) |file| {
        const sub_path = try std.fmt.allocPrint(allocator, "{s}.heapsnapshot", .{file[0]});
        defer allocator.free(sub_path);
        try tmp.dir.writeFile(testing.io, .{ .sub_path = sub_path, .data = file[1] });
    }
    const dir_path = try tmp.dir.realPathFileAlloc(testing.io, ".", allocator);
    defer allocator.free(dir_path);

    var host = try browser_mod.BrowserHost.start(allocator, .{});
    defer host.stop();
    const dt = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer dt.stop();
    const roots = [_][]const u8{dir_path};
    const srv = try McpServer.createWith(allocator, dt, .{ .filesystem_roots = &roots, .memory_debugging = true });
    defer srv.destroy();

    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    for (files) |file| {
        const path = try std.fmt.allocPrint(arena, "{s}/{s}.heapsnapshot", .{ dir_path, file[0] });
        const summary = try callTool(srv, arena, "get_heapsnapshot_summary", try std.fmt.allocPrint(arena, "{{\"filePath\":{f}}}", .{std.json.fmt(path, .{})}));
        try testing.expect(summary.is_error);
        try testing.expect(std.mem.indexOf(u8, summary.text, "Failed to parse heap snapshot") != null);
    }
}
