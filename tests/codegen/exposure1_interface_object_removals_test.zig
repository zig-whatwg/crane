//! Interface objects left out of a global
//! (src/webidl/codegen/interface_object_removals.zig, #30): codegen writes
//! each listed interface's `Meta.no_interface_object_in`, which the bindings
//! subtract from the globals that get its interface object - the interface
//! stays exposed, so its members work on the instances other members hand
//! out ([LegacyNoInterfaceObject]'s shape). An entry naming a global the
//! interface is not exposed in, or an interface that already has
//! [LegacyNoInterfaceObject], is stale: codegen stops.
//!
//! The table is empty by the user's ruling of 2026-12-09 ("restore": every
//! interface object it left off is back); an entry is added only with the
//! user's explicit approval for that interface. The writer reads the live
//! table, so while it is empty the path that writes
//! `Meta.no_interface_object_in` is untested here: the fixture's interfaces
//! (named in the table before 2026-12-09) are checked to have none. The
//! stale-entry check is tested on entries of its own below.

const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;
const removals = codegen.interface_object_removals;

fn contains(haystack: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, haystack, needle) != null;
}

fn readGenerated(root: []const u8, sub_path: []const u8) ![]u8 {
    const path = try std.fs.path.join(testing.allocator, &.{ root, sub_path });
    defer testing.allocator.free(path);
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(1 << 20));
}

test "with the table empty, no interface's Meta names a global with no interface object" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.createDirPath(testing.io, "out");
    const root = try tmp.dir.realPathFileAlloc(testing.io, "out", testing.allocator);
    defer testing.allocator.free(root);

    var cfg = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = root };
    defer cfg.deinit();
    try codegen.processSources(testing.allocator, &.{"tests/codegen/fixtures/exposure1_interface_objects"}, &cfg);

    // CSSRGB (every global) and USB (SharedWorker, ServiceWorker) were in
    // the table until 2026-12-09; their interface objects are back.
    const rgb = try readGenerated(root, "interfaces/CSSRGB.zig");
    defer testing.allocator.free(rgb);
    try testing.expect(!contains(rgb, "no_interface_object_in"));
    try testing.expect(contains(rgb, "\"Window\", \"Worker\", \"PaintWorklet\", \"LayoutWorklet\""));

    const usb = try readGenerated(root, "interfaces/USB.zig");
    defer testing.allocator.free(usb);
    try testing.expect(!contains(usb, "no_interface_object_in"));

    const kept = try readGenerated(root, "interfaces/Exposure1Kept.zig");
    defer testing.allocator.free(kept);
    try testing.expect(!contains(kept, "no_interface_object_in"));
}

test "an entry is stale when a global it names does not expose the interface, or the IDL already has no interface object" {
    const usb: removals.Removal = .{ .interface = "USB", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = "test" };
    try testing.expectEqual(@as(?[]const u8, null), removals.problem(usb, &.{ "Worker", "Window" }, false));
    try testing.expect(removals.problem(usb, &.{ "DedicatedWorker", "Window" }, false) != null);
    try testing.expect(removals.problem(usb, &.{"*"}, false) == null);

    const every: removals.Removal = .{ .interface = "CSSRGB", .globals = null, .reason = "test" };
    try testing.expectEqual(@as(?[]const u8, null), removals.problem(every, &.{ "Window", "Worker" }, false));
    // [LegacyNoInterfaceObject] already says it: the entry adds nothing.
    try testing.expect(removals.problem(every, &.{"Window"}, true) != null);
    // An interface with no [Exposed] has no global to leave.
    try testing.expect(removals.problem(every, &.{}, false) != null);
}

test "the live table is empty: the user's ruling of 2026-12-09 restored every interface object it left off" {
    try testing.expectEqual(@as(usize, 0), removals.table.len);
    try testing.expect(removals.find(&removals.table, "CSSRGB") == null);
    try testing.expect(removals.find(&removals.table, "CSSFontFeatureValuesMap") == null);
    try testing.expect(removals.find(&removals.table, "HTMLPortalElement") == null);
}
