//! member_overrides.zig and member_removals.zig are codegen inputs a run
//! takes through CodegenConfig (lane webref1, ruling webref1-2), defaulting
//! to the live tables. A snapshot update empties the live tables of what
//! webref has since gained - @webref/idl@3.86.0 left member_removals.zig with
//! no entry at all - so the paths are held by fixtures with tables of their
//! own, never by whichever entries specs/supplementary needs today.

const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

const removals_fixture = "tests/codegen/fixtures/webref1_member_removals/webref";

fn contains(haystack: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, haystack, needle) != null;
}

/// MessagePort.onclose, as member_removals.zig listed it from whatwg/html#13016
/// (2026-10) until @webref/idl@3.86.0 dropped the member.
const onclose_removed = [_]codegen.member_removals.Removal{
    .{ .interface = "MessagePort", .member = "onclose", .reason = "fixture: whatwg/html#13016 removed the close event" },
};

const Generated = struct {
    tmp: testing.TmpDir,
    root: [:0]u8,

    fn init(removals: []const codegen.member_removals.Removal) !Generated {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        const root = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
        errdefer testing.allocator.free(root);
        var cfg = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = root, .member_removals = removals };
        defer cfg.deinit();
        try codegen.processSources(testing.allocator, &.{removals_fixture}, &cfg);
        return .{ .tmp = tmp, .root = root };
    }

    fn deinit(self: *Generated) void {
        testing.allocator.free(self.root);
        self.tmp.cleanup();
    }

    fn read(self: *const Generated, sub_path: []const u8) ![]u8 {
        const path = try std.fs.path.join(testing.allocator, &.{ self.root, sub_path });
        defer testing.allocator.free(path);
        return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(1024 * 1024));
    }
};

test "a config with no table entries generates the member" {
    var out = try Generated.init(&.{});
    defer out.deinit();
    const text = try out.read("interfaces/MessagePort.zig");
    defer testing.allocator.free(text);
    try testing.expect(contains(text, "get_onclose"));
    try testing.expect(contains(text, "set_onclose"));
}

test "a member the config's removal table lists is left out; the others stay" {
    var out = try Generated.init(&onclose_removed);
    defer out.deinit();
    const text = try out.read("interfaces/MessagePort.zig");
    defer testing.allocator.free(text);
    try testing.expect(!contains(text, "onclose"));
    try testing.expect(contains(text, "call_close"));
    try testing.expect(contains(text, "call_start"));
}

test "a removal entry whose member the IDL no longer declares stops codegen" {
    const stale = [_]codegen.member_removals.Removal{
        .{ .interface = "MessagePort", .member = "onclosed", .reason = "fixture: no such member" },
    };
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(root);
    var cfg = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = root, .member_removals = &stale };
    defer cfg.deinit();
    try testing.expectError(error.StaleMemberRemoval, codegen.processSources(testing.allocator, &.{removals_fixture}, &cfg));
}

test "a config defaults to the live tables" {
    var cfg = codegen.config.CodegenConfig{ .allocator = testing.allocator };
    defer cfg.deinit();
    try testing.expectEqual(codegen.member_overrides.table.len, cfg.member_overrides.len);
    try testing.expectEqual(codegen.member_removals.table.len, cfg.member_removals.len);
    for (codegen.member_overrides.table, cfg.member_overrides) |live, configured| {
        try testing.expectEqualStrings(live.interface, configured.interface);
        try testing.expectEqualStrings(live.member, configured.member);
        try testing.expectEqualStrings(live.file, configured.file);
    }
}
