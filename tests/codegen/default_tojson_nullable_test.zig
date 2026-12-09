//! A [Default] toJSON collects a nullable attribute, and an interface with
//! no attribute still gets its (empty) list.
//!
//! WebIDL's default toJSON steps (3.7.7.1.1) set map[id] to every JSON-typed
//! attribute's value and then CreateDataProperty every entry - null
//! included. Since lane codegen1 the binding reads each value through the
//! attribute's own getter (interface.zig `defaultToJson`), so a null is the
//! null the getter reads; codegen's part is to list the attribute, its
//! nullable type a JSON type when its inner type is one.
//! tests/v8/codegen1_default_tojson_test.zig and
//! tests/wpt/crane/codegen1-default-tojson.any.js pin the null property.

const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

fn contains(haystack: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, haystack, needle) != null;
}

test "the default toJSON list keeps a nullable attribute" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const file = try codegen.idl_parser.Parser.parse(a,
        \\typedef double DOMHighResTimeStamp;
        \\interface NotRestoredReasons { [Default] object toJSON(); };
        \\interface Timing {
        \\  readonly attribute DOMHighResTimeStamp start;
        \\  readonly attribute NotRestoredReasons? notRestoredReasons;
        \\  readonly attribute NotRestoredReasons reasons;
        \\  readonly attribute DOMString? label;
        \\  readonly attribute unsigned short? code;
        \\  [Default] object toJSON();
        \\};
    );
    var model = try codegen.ir.IR.init(a);
    for (file.typedefs) |t| try model.addTypedef(t, "test.idl");
    for (file.interfaces) |iface| try model.addInterface(iface, "test.idl");

    const attrs = try codegen.ir.collectToJSONAttributes(a, "Timing", &model);
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try codegen.writer.writeDefaultToJSON(&buffer.writer, attrs);
    const out = buffer.written();

    try testing.expect(contains(out, "        .{ @import(\"interfaces\").Timing.implemented.get_start, .{ \"start\", @import(\"interfaces\").Timing, \"get_start\" } },\n"));
    try testing.expect(contains(out, "        .{ @import(\"interfaces\").Timing.implemented.get_notRestoredReasons, .{ \"notRestoredReasons\", @import(\"interfaces\").Timing, \"get_notRestoredReasons\" } },\n"));
    try testing.expect(contains(out, "        .{ @import(\"interfaces\").Timing.implemented.get_reasons, .{ \"reasons\", @import(\"interfaces\").Timing, \"get_reasons\" } },\n"));
    try testing.expect(contains(out, "        .{ @import(\"interfaces\").Timing.implemented.get_label, .{ \"label\", @import(\"interfaces\").Timing, \"get_label\" } },\n"));
    try testing.expect(contains(out, "        .{ @import(\"interfaces\").Timing.implemented.get_code, .{ \"code\", @import(\"interfaces\").Timing, \"get_code\" } },\n"));
}

test "an interface with no attribute and a [Default] toJSON gets an empty list" {
    // An interface like the browsers' ReportBody (Crane's until lane rep2
    // made it the Reporting spec's dictionary): WebIDL's default toJSON steps
    // collect no attribute and return an object with no member.
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const file = try codegen.idl_parser.Parser.parse(a,
        \\interface ReportBody { [Default] object toJSON(); };
    );
    var model = try codegen.ir.IR.init(a);
    for (file.interfaces) |iface| try model.addInterface(iface, "test.idl");

    const attrs = try codegen.ir.collectToJSONAttributes(a, "ReportBody", &model);
    try testing.expectEqual(@as(usize, 0), attrs.len);
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try codegen.writer.writeDefaultToJSON(&buffer.writer, attrs);
    try testing.expect(contains(buffer.written(), "    pub const default_to_json = .{};\n"));
}
