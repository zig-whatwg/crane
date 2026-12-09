//! A member Crane does not implement yet is picked up by the bindings the
//! moment it is implemented - never left ignored (GH #216; the user,
//! 2026-12-08: "when we continue to backfill these unimplemented apis they
//! will be picked up by the bindings at that point and not continued to be
//! ignored").
//!
//! Its impl function is a whole-body NotImplemented stub, so codegen writes
//! `false` for it and the member is not exposed. Writing the body is half of
//! implementing it; the other half is regenerating
//! (`zig build codegen -- --dest-root src/webidl/`) and committing both.
//! A commit that forgets the regeneration fails `zig build codegen-check`
//! (part of `zig build test`), which names the file and prints that command.
const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

const sources = [_][]const u8{"tests/codegen/fixtures/expose1_backfill"};

const stub_body =
    \\const runtime = @import("runtime");
    \\
    \\pub fn get_size(instance: *runtime.Instance) anyerror!i32 {
    \\    _ = instance;
    \\    return error.NotImplemented;
    \\}
    \\
;

const real_body =
    \\const runtime = @import("runtime");
    \\
    \\pub fn get_size(instance: *runtime.Instance) anyerror!i32 {
    \\    _ = instance;
    \\    return 42;
    \\}
    \\
;

fn generate(root: []const u8) !void {
    var config = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = root };
    defer config.deinit();
    try codegen.processSources(testing.allocator, &sources, &config);
}

fn generated(root: []const u8) ![]u8 {
    const path = try std.fmt.allocPrint(testing.allocator, "{s}/interfaces/Gadget.zig", .{root});
    defer testing.allocator.free(path);
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(1024 * 1024));
}

fn expectIn(haystack: []const u8, needle: []const u8) !void {
    if (std.mem.indexOf(u8, haystack, needle) != null) return;
    std.debug.print("expected in the generated file:\n{s}\n", .{needle});
    return error.TestExpectedEqual;
}

test "a stub's member is hidden; once implemented, codegen-check refuses the old tables until they are regenerated, and then it is exposed" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.createDirPath(testing.io, "tree/impls");
    const root = try tmp.dir.realPathFileAlloc(testing.io, "tree", testing.allocator);
    defer testing.allocator.free(root);
    const scratch = try std.fmt.allocPrint(testing.allocator, "{s}/../scratch", .{root});
    defer testing.allocator.free(scratch);

    // 1. The impl function is a stub: the member is not implemented.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "tree/impls/Gadget.zig", .data = stub_body });
    try generate(root);
    {
        const out = try generated(root);
        defer testing.allocator.free(out);
        try expectIn(out, ".get_size = false, // GadgetImpl.get_size is a NotImplemented stub");
    }
    {
        var report = try codegen.drift.check(testing.allocator, testing.io, &sources, root, scratch);
        defer report.deinit(testing.allocator);
        try testing.expect(report.clean());
    }

    // 2. Its body is written, and the tables are not regenerated:
    // codegen-check fails, naming the file, and its message says how.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "tree/impls/Gadget.zig", .data = real_body });
    {
        var report = try codegen.drift.check(testing.allocator, testing.io, &sources, root, scratch);
        defer report.deinit(testing.allocator);
        try testing.expect(!report.clean());
        try testing.expectEqual(@as(usize, 1), report.entries.items.len);
        try testing.expectEqual(codegen.drift.Kind.differs, report.entries.items[0].kind);
        try testing.expectEqualStrings("interfaces/Gadget.zig", report.entries.items[0].path);
    }
    try testing.expect(std.mem.indexOf(u8, codegen.drift.regenerate_message, "zig build codegen -- --dest-root src/webidl/") != null);

    // 3. Regenerated: the member is implemented, and the check is clean.
    try generate(root);
    {
        const out = try generated(root);
        defer testing.allocator.free(out);
        try expectIn(out, ".get_size = @hasDecl(GadgetImpl, \"get_size\"),");
    }
    {
        var report = try codegen.drift.check(testing.allocator, testing.io, &sources, root, scratch);
        defer report.deinit(testing.allocator);
        try testing.expect(report.clean());
    }
}
