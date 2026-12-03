//! SVG 2 uses SVGRect, SVGMatrix and SVGPoint as types, and since
//! w3c/svgwg#1143 means SVG's own interfaces by them, not Geometry
//! Interfaces 1's legacy window aliases of DOMRect, DOMMatrix and DOMPoint;
//! all three browsers ship them so (ruling svgtyped1-2). Codegen reads them
//! from specs/supplementary/svg-geometry-interfaces.idl, and
//! src/webidl/codegen/alias_removals.zig leaves the three names out of the
//! geometry interfaces' [LegacyWindowAlias] - DOMMatrix keeping
//! WebKitCSSMatrix, in WebIDL's single-identifier form. Lane svgtyped1, #96.

const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

fn contains(haystack: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, haystack, needle) != null;
}

fn readGenerated(root: []const u8, sub_path: []const u8) ![]u8 {
    const path = try std.fs.path.join(testing.allocator, &.{ root, sub_path });
    defer testing.allocator.free(path);
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(1 << 20));
}

test "SVGRect, SVGMatrix and SVGPoint are interfaces of their own, and the geometry aliases of their names are gone" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    // The supplementary source is the committed file itself, alone in a
    // directory of its own, so the test pins what codegen actually reads.
    try tmp.dir.createDirPath(testing.io, "supplementary");
    const idl = try std.Io.Dir.cwd().readFileAlloc(testing.io, "specs/supplementary/svg-geometry-interfaces.idl", testing.allocator, .limited(1 << 16));
    defer testing.allocator.free(idl);
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "supplementary/svg-geometry-interfaces.idl", .data = idl });
    try tmp.dir.createDirPath(testing.io, "out");
    const supplementary = try tmp.dir.realPathFileAlloc(testing.io, "supplementary", testing.allocator);
    defer testing.allocator.free(supplementary);
    const root = try tmp.dir.realPathFileAlloc(testing.io, "out", testing.allocator);
    defer testing.allocator.free(root);

    var cfg = codegen.config.CodegenConfig{ .allocator = testing.allocator, .dest_root = root };
    defer cfg.deinit();
    try codegen.processSources(testing.allocator, &.{ "tests/codegen/fixtures/svg_geometry_aliases", supplementary }, &cfg);

    // The members SVG types with them return those interfaces' objects.
    const graphics = try readGenerated(root, "impls_tmp/SVGGraphicsElement.zig");
    defer testing.allocator.free(graphics);
    try testing.expect(contains(graphics, "pub fn call_getBBox(instance: *runtime.Instance) anyerror!*runtime.Instance"));
    try testing.expect(contains(graphics, "pub fn call_getCTM(instance: *runtime.Instance) anyerror!?*runtime.Instance"));
    const svg = try readGenerated(root, "impls_tmp/SVGSVGElement.zig");
    defer testing.allocator.free(svg);
    try testing.expect(contains(svg, "pub fn call_createSVGRect(instance: *runtime.Instance) anyerror!*runtime.Instance"));
    try testing.expect(!contains(svg, "runtime.JSValue"));

    // Each is an interface with float attributes.
    inline for (.{ "SVGRect", "SVGMatrix", "SVGPoint" }) |name| {
        const generated = try readGenerated(root, "interfaces/" ++ name ++ ".zig");
        defer testing.allocator.free(generated);
        try testing.expect(contains(generated, "pub const name = \"" ++ name ++ "\";"));
    }
    const rect = try readGenerated(root, "impls_tmp/SVGRect.zig");
    defer testing.allocator.free(rect);
    try testing.expect(contains(rect, "pub fn set_height(instance: *runtime.Instance, value: f32) anyerror!void"));

    // The geometry interfaces lose the three aliases; DOMMatrix keeps
    // WebKitCSSMatrix as a single identifier.
    const point = try readGenerated(root, "interfaces/DOMPoint.zig");
    defer testing.allocator.free(point);
    try testing.expect(!contains(point, "LegacyWindowAlias"));
    const dom_rect = try readGenerated(root, "interfaces/DOMRect.zig");
    defer testing.allocator.free(dom_rect);
    try testing.expect(!contains(dom_rect, "LegacyWindowAlias"));
    const matrix = try readGenerated(root, "interfaces/DOMMatrix.zig");
    defer testing.allocator.free(matrix);
    try testing.expect(contains(matrix, ".{ .name = \"LegacyWindowAlias\", .value = .{ .identifier = \"WebKitCSSMatrix\" } }"));
    try testing.expect(!contains(matrix, "SVGMatrix"));
}
