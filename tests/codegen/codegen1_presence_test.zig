//! A nullable dictionary member with no default keeps its presence (lane
//! codegen1, queue 44 N2, ruling codegen1-3).
//!
//! WebIDL 3.2.18 (JavaScript to dictionary): for each member, "if
//! jsMemberValue is not undefined", set dict[key] to its IDL value - so
//! `{ body: null }` has `body`, present and null, where `{}` has none. An
//! algorithm that asks whether the member "exists" sees the difference
//! (Fetch's Request constructor step 13, "If init is not empty"; a returned
//! Report's body: dictionary to JavaScript defines a present member, null
//! included). A plain `?T = null` cannot tell the two apart, so every
//! optional nullable member with no default is `webidl.Opt(?T)`. A member
//! whose default is null stays `?T = null` (absent is the default null), and
//! one with a non-null default kept its presence already.

const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

fn generated(allocator: std.mem.Allocator, name: []const u8) ![]u8 {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(testing.io, ".", allocator);
    defer allocator.free(root);
    var config = codegen.config.CodegenConfig{ .allocator = allocator, .dest_root = root };
    defer config.deinit();
    try codegen.processSources(allocator, &.{"tests/codegen/fixtures/codegen1_presence"}, &config);
    const file = try std.fmt.allocPrint(allocator, "dictionaries/{s}.zig", .{name});
    defer allocator.free(file);
    const path = try std.fs.path.join(allocator, &.{ root, file });
    defer allocator.free(path);
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, allocator, .limited(65536));
}

fn contains(haystack: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, haystack, needle) != null;
}

test "a nullable member with no default keeps its presence" {
    const output = try generated(testing.allocator, "Report");
    defer testing.allocator.free(output);
    try testing.expect(contains(output, "body: webidl.Opt(?*runtime.Instance) = .notPassed(),"));
    try testing.expect(contains(output, "const webidl = @import(\"webidl\");"));
}

test "a null default, a non-null default, a required and a non-nullable member" {
    const output = try generated(testing.allocator, "WithDefaults");
    defer testing.allocator.free(output);
    try testing.expect(contains(output, "noDefault: webidl.Opt(?i32) = .notPassed(),"));
    try testing.expect(contains(output, "nullDefault: ?i32 = null,"));
    try testing.expect(contains(output, "numberDefault: webidl.Opt(?i32) = .notPassed(),"));
    try testing.expect(!contains(output, "requiredValue: webidl.Opt"));
    try testing.expect(contains(output, "plain: ?i32 = null,"));
}
