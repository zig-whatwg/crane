//! Codegen marks the TestUtils Standard's constructs as testing APIs (GitHub
//! #601, lane tu1; src/webidl/codegen/testing_specs.zig).
//!
//! The Standard's section 3: "The interfaces defined in this specification
//! must not be enabled in the default shipping configuration of user agents."
//! webref's testutils.idl carries no extended attribute that says so (Gecko
//! adds its own: [Pref="dom.testing.testutils.enabled"] in
//! dom/webidl/TestUtils.webidl), so codegen learns it from the file's spec and
//! writes `testing_only` into the namespace's Meta; the binding installs it
//! only where the realm's Browser enables the testing APIs.
const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

const testutils_idl =
    \\[Exposed=(Window,Worker)]
    \\namespace TestUtils {
    \\  [NewObject] Promise<undefined> gc();
    \\};
;

/// A model of `idl`'s definitions, each from `file`.
fn modelOf(a: std.mem.Allocator, idl: []const u8, file: []const u8) !codegen.ir.IR {
    const parsed = try codegen.idl_parser.Parser.parse(a, idl);
    var model = try codegen.ir.IR.init(a);
    for (parsed.namespaces) |ns| try model.addNamespace(ns, file);
    for (parsed.interfaces) |iface| try model.addInterface(iface, file);
    try model.finish();
    return model;
}

fn metaOf(a: std.mem.Allocator, model: *const codegen.ir.IR, name: []const u8) ![]const u8 {
    var out: std.Io.Writer.Allocating = .init(a);
    try codegen.generator.writeNamespaceTesting(&out.writer, model, name);
    return out.written();
}

test "tu1 the namespace testutils.idl defines is a testing API, and its Meta says so" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var model = try modelOf(a, testutils_idl, "testutils.idl");
    try model.checkTestingSpecs();
    try testing.expect(model.testingOnly("TestUtils"));
    try testing.expect(std.mem.indexOf(u8, try metaOf(a, &model, "TestUtils"), "pub const testing_only = true;") != null);
}

test "tu1 the same namespace from any other spec is no testing API, and its Meta has no mark" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var model = try modelOf(a, testutils_idl, "console.idl");
    try model.checkTestingSpecs();
    try testing.expect(!model.testingOnly("TestUtils"));
    try testing.expectEqualStrings("", try metaOf(a, &model, "TestUtils"));
}

test "tu1 another spec's partial of the testing namespace leaves it a testing API" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var model = try codegen.ir.IR.init(a);
    const base = try codegen.idl_parser.Parser.parse(a, testutils_idl);
    for (base.namespaces) |ns| try model.addNamespace(ns, "testutils.idl");
    const partial = try codegen.idl_parser.Parser.parse(a, "partial namespace TestUtils { undefined more(); };");
    for (partial.namespaces) |ns| try model.addNamespace(ns, "extra.idl");
    try model.finish();
    try model.checkTestingSpecs();
    try testing.expect(model.testingOnly("TestUtils"));
}

test "tu1 an interface a testing spec defines stops codegen: only namespaces are installed per realm" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var model = try modelOf(a, "[Exposed=Window] interface TestOnlyThing { };", "testutils.idl");
    try testing.expectError(error.TestingSpecDefinition, model.checkTestingSpecs());
}

test "tu1 a testing spec's partial of a shipping namespace stops codegen: it would ship a testing member" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var model = try codegen.ir.IR.init(a);
    const base = try codegen.idl_parser.Parser.parse(a, "[Exposed=(Window,Worker)] namespace console { undefined log(); };");
    for (base.namespaces) |ns| try model.addNamespace(ns, "console.idl");
    const partial = try codegen.idl_parser.Parser.parse(a, "partial namespace console { undefined collect(); };");
    for (partial.namespaces) |ns| try model.addNamespace(ns, "testutils.idl");
    try model.finish();
    try testing.expectError(error.TestingSpecDefinition, model.checkTestingSpecs());
}
