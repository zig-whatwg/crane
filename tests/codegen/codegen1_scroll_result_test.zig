//! CSSOM View's scroll methods return Promise<ScrollResult> (lane codegen1,
//! item 2, ruling codegen1-4): specs/supplementary/cssom-view-scroll-result.idl
//! restates ScrollResult and the 13 declarations the pinned webref snapshot
//! keeps as Promise<undefined>, and member_overrides.zig lets each replace
//! cssom-view.idl's - EVERY overload, the k-th replacing the k-th, whichever
//! file merges first (ir.zig mergeInterfacePartial). Before, an override
//! replaced only the first operation of its name: scroll(x, y) would have
//! taken scroll(options)'s place and left the old scroll(x, y) beside it.

const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

fn contains(haystack: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, haystack, needle) != null;
}

const Generated = struct {
    tmp: testing.TmpDir,
    root: [:0]u8,

    /// `fixture`/webref is webref's source, `fixture`/supplementary Crane's.
    fn init(comptime fixture: []const u8) !Generated {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        const root = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
        errdefer testing.allocator.free(root);
        var cfg = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = root };
        defer cfg.deinit();
        try codegen.processSources(testing.allocator, &.{ fixture ++ "/webref", fixture ++ "/supplementary" }, &cfg);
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

fn expectOverloads(text: []const u8, comptime name: []const u8) !void {
    // One declaration per overload, in the IDL's order: options first, then
    // (x, y) - and no third.
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, text, "pub fn call_" ++ name ++ "(instance: *runtime.Instance, options: webidl.Opt(ScrollToOptions))"));
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, text, "pub fn call_" ++ name ++ "__1(instance: *runtime.Instance, x: f64, y: f64)"));
    try testing.expect(!contains(text, "call_" ++ name ++ "__2"));
}

fn expectScrollMethods(comptime fixture: []const u8) !void {
    var out = try Generated.init(fixture);
    defer out.deinit();
    const window = try out.read("interfaces/Window.zig");
    defer testing.allocator.free(window);
    inline for (.{ "scroll", "scrollTo", "scrollBy" }) |name| try expectOverloads(window, name);
    const element = try out.read("interfaces/Element.zig");
    defer testing.allocator.free(element);
    inline for (.{ "scroll", "scrollTo", "scrollBy" }) |name| try expectOverloads(element, name);
    try testing.expectEqual(@as(usize, 1), std.mem.count(u8, element, "pub fn call_scrollIntoView("));
    const result = try out.read("dictionaries/ScrollResult.zig");
    defer testing.allocator.free(result);
    try testing.expect(contains(result, "interrupted: bool,"));
}

test "every overload of a scroll method is replaced, the replacing file merging first" {
    // cssom-view-scroll-result.idl sorts before cssom-view.idl, as in specs/.
    try expectScrollMethods("tests/codegen/fixtures/codegen1_scroll_result_a");
}

test "every overload of a scroll method is replaced, the replaced file merging first" {
    try expectScrollMethods("tests/codegen/fixtures/codegen1_scroll_result_b");
}
