//! Nullable non-null defaults require absence to remain distinct from null.
const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

test "dictionary presence rule: a nullable member keeps its presence unless its default is null (WebIDL 3.2.18; lane codegen1 N2)" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(root);
    var config = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = root };
    defer config.deinit();
    try codegen.processSources(testing.allocator, &.{"tests/codegen/fixtures/sanitizer_presence"}, &config);
    const expected = .{
        .{ "PresenceRule", "const webidl = @import(\"webidl\");" },
        .{ "PresenceRule", "withDefault: webidl.Opt(?runtime.DOMString) = .notPassed()," },
        .{ "PresenceRule", "withoutDefault: webidl.Opt(?runtime.DOMString) = .notPassed()," },
        .{ "PresenceRule", "nullDefault: ?runtime.DOMString = null," },
        .{ "PresenceRule", "nonnullableDefault: ?runtime.DOMString = null," },
        .{ "PresenceRule", "requiredNullable: runtime.DOMString," },
        .{ "ShadowRootInit", "customElementRegistry: webidl.Opt(?runtime.JSValue) = .notPassed()," },
    };
    inline for (expected) |entry| {
        const path = try std.fs.path.join(testing.allocator, &.{ root, "dictionaries/" ++ entry[0] ++ ".zig" });
        defer testing.allocator.free(path);
        const output = try std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(65536));
        defer testing.allocator.free(output);
        try testing.expect(std.mem.indexOf(u8, output, entry[1]) != null);
    }
    const path = try std.fs.path.join(testing.allocator, &.{ root, "dictionaries/NoPresence.zig" });
    defer testing.allocator.free(path);
    const output = try std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(65536));
    defer testing.allocator.free(output);
    // No import of the webidl module (`const webidl_dictionary`, the
    // dictionary marker every generated dictionary carries, is no import).
    try testing.expect(std.mem.indexOf(u8, output, "const webidl = @import") == null);
    try testing.expect(std.mem.indexOf(u8, output, "webidl.Opt") == null);
}
