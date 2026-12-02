//! Lane mcp4 batch E2 ([ruling mcp4-14]): the heap snapshot tools'
//! structuredContent under --experimentalStructuredContent, as
//! chrome-devtools-mcp v1.13.0's McpResponse.format builds it from its
//! #heapSnapshotOptions block (src/McpResponse.ts): heapSnapshot.stats /
//! staticData, heapSnapshot.aggregateStats + heapSnapshotAggregates,
//! heapSnapshotNodes, heapSnapshotRetainingPaths, heapSnapshotDominators,
//! heapSnapshot.classDiffStats + heapSnapshotClassDiffs,
//! heapSnapshotDuplicateStrings, heapSnapshotObjectDetails,
//! heapSnapshotContextAnalysis, each list with its pagination - and the
//! heap text is the response's section, not the tool's `message`. The
//! differential's "structured: memory: ..." cases compare every member.

const std = @import("std");
const testing = std.testing;
const devtools = @import("devtools");
const McpServer = devtools.mcp.server.McpServer;
const browser_mod = @import("browser");
const replay = @import("cdpr_replay.zig");

fn structured(server: *McpServer, arena: std.mem.Allocator, name: []const u8, args: []const u8) !std.json.ObjectMap {
    const req = try std.fmt.allocPrint(arena, "{{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{{\"name\":{f},\"arguments\":{s}}}}}", .{ std.json.fmt(name, .{}), args });
    const raw = (try server.handle(arena, req)) orelse return error.NoResponse;
    const parsed = try std.json.parseFromSliceLeaky(std.json.Value, arena, raw, .{});
    const result = parsed.object.get("result").?.object;
    const value = result.get("structuredContent") orelse {
        std.log.err("{s}: no structuredContent", .{name});
        return error.TestUnexpectedResult;
    };
    return value.object;
}

fn expectMembers(o: std.json.ObjectMap, names: []const []const u8) !void {
    for (names) |n| if (o.get(n) == null) {
        std.log.err("missing member {s}", .{n});
        return error.TestUnexpectedResult;
    };
    // The heap text is a section of its own: the tool wrote no lines.
    try testing.expect(o.get("message") == null);
}

test "heap snapshot tools' structuredContent members, each with its pagination" {
    var gpa = replay.LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();

    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    for ([_][]const u8{ "sample.heapsnapshot", "sample_v2.heapsnapshot" }) |name| {
        const path = try std.fmt.allocPrint(allocator, "tools/mcp_diff/fixtures/{s}", .{name});
        defer allocator.free(path);
        const bytes = try std.Io.Dir.cwd().readFileAlloc(testing.io, path, allocator, .limited(1 << 20));
        defer allocator.free(bytes);
        try tmp.dir.writeFile(testing.io, .{ .sub_path = name, .data = bytes });
    }
    const dir_path = try tmp.dir.realPathFileAlloc(testing.io, ".", allocator);
    defer allocator.free(dir_path);

    var host = try browser_mod.BrowserHost.start(allocator, .{});
    defer host.stop();
    const dt = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer dt.stop();
    const roots = [_][]const u8{dir_path};
    const srv = try McpServer.createWith(allocator, dt, .{ .filesystem_roots = &roots, .memory_debugging = true, .experimental_structured_content = true });
    defer srv.destroy();

    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const v1 = try std.fmt.allocPrint(a, "{s}/sample.heapsnapshot", .{dir_path});
    const v2 = try std.fmt.allocPrint(a, "{s}/sample_v2.heapsnapshot", .{dir_path});
    const f1 = try std.fmt.allocPrint(a, "{f}", .{std.json.fmt(v1, .{})});
    const f2 = try std.fmt.allocPrint(a, "{f}", .{std.json.fmt(v2, .{})});

    const summary = try structured(srv, a, "get_heapsnapshot_summary", try std.fmt.allocPrint(a, "{{\"filePath\":{s}}}", .{f1}));
    try expectMembers(summary, &.{"heapSnapshot"});
    const heap = summary.get("heapSnapshot").?.object;
    try testing.expect(heap.get("stats") != null and heap.get("staticData") != null);

    const details = try structured(srv, a, "get_heapsnapshot_details", try std.fmt.allocPrint(a, "{{\"filePath\":{s}}}", .{f1}));
    try expectMembers(details, &.{ "heapSnapshot", "heapSnapshotAggregates", "pagination" });
    const aggregate = details.get("heapSnapshotAggregates").?.array.items[0].object;
    for ([_][]const u8{ "id", "className", "count", "selfSize", "retainedSize" }) |k| try testing.expect(aggregate.get(k) != null);
    try testing.expect(details.get("heapSnapshot").?.object.get("aggregateStats") != null);

    try expectMembers(try structured(srv, a, "get_heapsnapshot_class_nodes", try std.fmt.allocPrint(a, "{{\"filePath\":{s},\"id\":3}}", .{f1})), &.{ "heapSnapshotNodes", "pagination" });
    try expectMembers(try structured(srv, a, "get_heapsnapshot_object_details", try std.fmt.allocPrint(a, "{{\"filePath\":{s},\"nodeId\":25}}", .{f1})), &.{"heapSnapshotObjectDetails"});
    try expectMembers(try structured(srv, a, "get_heapsnapshot_retainers", try std.fmt.allocPrint(a, "{{\"filePath\":{s},\"nodeId\":25}}", .{f1})), &.{ "heapSnapshotNodes", "pagination" });
    try expectMembers(try structured(srv, a, "get_heapsnapshot_dominators", try std.fmt.allocPrint(a, "{{\"filePath\":{s},\"nodeId\":39}}", .{f1})), &.{"heapSnapshotDominators"});
    const paths = try structured(srv, a, "get_heapsnapshot_retaining_paths", try std.fmt.allocPrint(a, "{{\"filePath\":{s},\"nodeId\":81}}", .{f2}));
    try expectMembers(paths, &.{"heapSnapshotRetainingPaths"});
    try testing.expect(paths.get("heapSnapshotRetainingPaths").?.object.get("limitsReached") != null);
    try expectMembers(try structured(srv, a, "get_heapsnapshot_duplicate_strings", try std.fmt.allocPrint(a, "{{\"filePath\":{s}}}", .{f2})), &.{ "heapSnapshotDuplicateStrings", "pagination" });
    const diff = try structured(srv, a, "compare_heapsnapshots", try std.fmt.allocPrint(a, "{{\"baseFilePath\":{s},\"currentFilePath\":{s}}}", .{ f1, f2 }));
    try expectMembers(diff, &.{ "heapSnapshot", "heapSnapshotClassDiffs", "pagination" });
    try testing.expect(diff.get("heapSnapshot").?.object.get("classDiffStats") != null);
    try expectMembers(try structured(srv, a, "compare_heapsnapshots", try std.fmt.allocPrint(a, "{{\"baseFilePath\":{s},\"currentFilePath\":{s},\"classIndex\":0}}", .{ f1, f2 })), &.{ "heapSnapshotDetailedClassDiff", "pagination" });
    const contexts = try structured(srv, a, "analyze_heapsnapshot_contexts", try std.fmt.allocPrint(a, "{{\"filePath\":{s}}}", .{f2}));
    try expectMembers(contexts, &.{ "heapSnapshotContextAnalysis", "pagination" });
    try testing.expect(contexts.get("heapSnapshotContextAnalysis").?.object.get("scriptsWithoutScopes") != null);
}
