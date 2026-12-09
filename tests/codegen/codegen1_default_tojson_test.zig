//! WebIDL 3.7.7.1.1, the default toJSON steps, generated (lane codegen1,
//! ruling codegen1-1). For an interface that declares `[Default] object
//! toJSON()`, codegen writes `default_to_json`: every attribute "collect
//! attribute values of an inheritance stack" reads, in its order, each with
//! the generated interface whose getter runs it. The binding runs the steps
//! over that list, reading each value through the attribute's own getter
//! path (WebKit CodeGeneratorJS.pm GenerateDefaultToJSONOperationDefinition,
//! Gecko Codegen.py CGDefaultToJSONMethod / CGCollectJSONAttributesMethod),
//! so no impl writes a toJSON and no ToJSON record exists.
//!
//! - "collect attribute values" step 1: only an interface that DECLARES a
//!   [Default] toJSON contributes - DigitalCredential's parent Credential
//!   declares none, so its id and type are not collected (Chrome's
//!   DigitalCredential::toJSON gives {protocol, data} too).
//! - The stack is popped from the oldest ancestor: PerformanceEntry's
//!   attributes come first, then LargestContentfulPaint's own, then the
//!   members its mixin gives it. A redeclared attribute (`id`) is read
//!   again, as the spec runs both getters; the map keeps its first position.
//! - Step 1.3: only a JSON type (an `Element?`, an `any` is not).
//! - Exposure is the binding's, per realm: the list keeps an attribute
//!   exposed in fewer globals than its interface (Performance.timing) and
//!   the generated Meta.exposed_members says where.

const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

fn contains(haystack: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, haystack, needle) != null;
}

const Generated = struct {
    tmp: testing.TmpDir,
    root: [:0]u8,

    fn init() !Generated {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        const root = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
        errdefer testing.allocator.free(root);
        var config = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = root };
        defer config.deinit();
        try codegen.processSources(testing.allocator, &.{"tests/codegen/fixtures/codegen1_default_tojson"}, &config);
        return .{ .tmp = tmp, .root = root };
    }

    fn deinit(self: *Generated) void {
        testing.allocator.free(self.root);
        self.tmp.cleanup();
    }

    fn fileIn(self: *Generated, dir: []const u8, name: []const u8) ![]u8 {
        const path = try std.fmt.allocPrint(testing.allocator, "{s}/{s}/{s}.zig", .{ self.root, dir, name });
        defer testing.allocator.free(path);
        return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(1024 * 1024));
    }
};

/// The `default_to_json` list of a generated interface, from its opening
/// line to its closing one.
fn defaultToJsonList(source: []const u8) ?[]const u8 {
    const open = "    pub const default_to_json = webidl.exposure.rows(.{\n";
    const start = std.mem.indexOf(u8, source, open) orelse return null;
    const end = std.mem.indexOfPos(u8, source, start, "\n    });\n") orelse return null;
    return source[start + open.len .. end + 1];
}

fn expectList(source: []const u8, expected: []const u8) !void {
    const list = defaultToJsonList(source) orelse {
        std.debug.print("no default_to_json list in the generated interface\n", .{});
        return error.TestExpectedEqual;
    };
    try testing.expectEqualStrings(expected, list);
}

test "an interface whose parent declares no [Default] toJSON collects only its own attributes" {
    var out = try Generated.init();
    defer out.deinit();
    const source = try out.fileIn("interfaces", "DigitalCredential");
    defer testing.allocator.free(source);
    try expectList(source,
        \\        .{ @import("interfaces").DigitalCredential.implemented.get_protocol, .{ "protocol", @import("interfaces").DigitalCredential, "get_protocol" } },
        \\        .{ @import("interfaces").DigitalCredential.implemented.get_data, .{ "data", @import("interfaces").DigitalCredential, "get_data" } },
        \\
    );
}

test "the inheritance stack is popped oldest first, a mixin's members after the interface's own, non-JSON types left out" {
    var out = try Generated.init();
    defer out.deinit();
    const source = try out.fileIn("interfaces", "LargestContentfulPaint");
    defer testing.allocator.free(source);
    try expectList(source,
        \\        .{ @import("interfaces").PerformanceEntry.implemented.get_id, .{ "id", @import("interfaces").PerformanceEntry, "get_id" } },
        \\        .{ @import("interfaces").PerformanceEntry.implemented.get_name, .{ "name", @import("interfaces").PerformanceEntry, "get_name" } },
        \\        .{ @import("interfaces").PerformanceEntry.implemented.get_startTime, .{ "startTime", @import("interfaces").PerformanceEntry, "get_startTime" } },
        \\        .{ @import("interfaces").LargestContentfulPaint.implemented.get_id, .{ "id", @import("interfaces").LargestContentfulPaint, "get_id" } },
        \\        .{ @import("interfaces").LargestContentfulPaint.implemented.get_renderTime, .{ "renderTime", @import("interfaces").LargestContentfulPaint, "get_renderTime" } },
        \\        .{ @import("interfaces").LargestContentfulPaint.implemented.get_paintTime, .{ "paintTime", @import("interfaces").LargestContentfulPaint, "get_paintTime" } },
        \\        .{ @import("interfaces").LargestContentfulPaint.implemented.get_presentationTime, .{ "presentationTime", @import("interfaces").LargestContentfulPaint, "get_presentationTime" } },
        \\
    );
}

test "an attribute exposed in fewer globals is listed; the binding checks Meta.exposed_members" {
    var out = try Generated.init();
    defer out.deinit();
    const source = try out.fileIn("interfaces", "Performance");
    defer testing.allocator.free(source);
    try expectList(source,
        \\        .{ @import("interfaces").Performance.implemented.get_timeOrigin, .{ "timeOrigin", @import("interfaces").Performance, "get_timeOrigin" } },
        \\        .{ @import("interfaces").Performance.implemented.get_timing, .{ "timing", @import("interfaces").Performance, "get_timing" } },
        \\
    );
    try testing.expect(contains(source, ".{ \"timing\", .{\"Window\"} },"));
}

test "a [Default] toJSON has no ToJSON record, no delegate, no vtable entry; Meta.methods still installs it" {
    var out = try Generated.init();
    defer out.deinit();
    inline for (.{ "DigitalCredential", "LargestContentfulPaint", "Performance", "PerformanceEntry" }) |name| {
        const source = try out.fileIn("interfaces", name);
        defer testing.allocator.free(source);
        try testing.expect(!contains(source, "ToJSON = struct"));
        try testing.expect(!contains(source, "pub fn call_toJSON"));
        try testing.expect(!contains(source, ".call_toJSON = &call_toJSON"));
        try testing.expect(contains(source, ".{ \"toJSON\", \"call_toJSON\", 0 },"));
    }
}

test "an interface that declares no toJSON gets no list (PerformanceMark inherits PerformanceEntry's operation)" {
    var out = try Generated.init();
    defer out.deinit();
    const source = try out.fileIn("interfaces", "PerformanceMark");
    defer testing.allocator.free(source);
    try testing.expect(defaultToJsonList(source) == null);
}

test "an impl stub of a [Default] toJSON interface has no call_toJSON to write" {
    var out = try Generated.init();
    defer out.deinit();
    const source = try out.fileIn("impls_tmp", "DigitalCredential");
    defer testing.allocator.free(source);
    try testing.expect(contains(source, "pub fn get_protocol"));
    try testing.expect(!contains(source, "call_toJSON"));
}
