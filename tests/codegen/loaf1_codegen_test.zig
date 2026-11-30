//! Lane loaf1's codegen:
//! - Every generated callback helper hands the engine the callback type's
//!   name - `return_options.identifier` for a callback function, its
//!   interface's name for a callback interface's `invoke_<op>`, the
//!   identifier argument of ToPromise - which Long Animation Frames records
//!   as a user callback's invoker name (HostHooks.
//!   recordTimingInfoForUserCallback; Blink's class_like_name_, one per
//!   callback type).
//! - WebIDL's default toJSON steps keep only JSON-typed attributes
//!   (3.7.7.1.1 "collect attribute values" step 1.3): an attribute whose
//!   type is no JSON type - `Window? window`, `Element? element`, `any` -
//!   is not in the ToJSON record.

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
        try codegen.processSources(testing.allocator, &.{"tests/codegen/fixtures/loaf1_codegen"}, &config);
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

test "a generated callback function's return_options name its callback type" {
    var out = try Generated.init();
    defer out.deinit();

    const frame = try out.fileIn("callbacks", "FrameCallback");
    defer testing.allocator.free(frame);
    try testing.expect(contains(frame, "pub const return_options: engine.ReturnOptions = .{ .identifier = \"FrameCallback\" };"));

    // With the return type's interface, the identifier comes after it.
    const make = try out.fileIn("callbacks", "MakeNode");
    defer testing.allocator.free(make);
    try testing.expect(contains(make, "pub const return_options: engine.ReturnOptions = .{ .interface = interfaces.Node, .identifier = \"MakeNode\" };"));
}

test "a generated Promise callback hands ToPromise its callback type, under both resolutions" {
    var out = try Generated.init();
    defer out.deinit();

    const ready = try out.fileIn("callbacks", "ReadyCallback");
    defer testing.allocator.free(ready);
    try testing.expect(contains(ready, "engine.invokeCallbackFunctionToPromise(.webidl, \"ReadyCallback\", realm, callback, this_arg, args)"));
    try testing.expect(contains(ready, "engine.invokeCallbackFunctionToPromise(.promise_resolve, \"ReadyCallback\", realm, callback, this_arg, args)"));
}

test "a generated callback interface's invoke_<op> names its interface" {
    var out = try Generated.init();
    defer out.deinit();

    const filter = try out.fileIn("interfaces", "Filter");
    defer testing.allocator.free(filter);
    try testing.expect(contains(filter, "engine.callUserObjectOperationAs(u16, .{ .identifier = \"Filter\" }, realm, callback, \"acceptNode\", this_arg, .{node}, behavior, allocator)"));
}

/// The attributes the default toJSON steps collect for `Timing`, by name.
fn collectedNames(a: std.mem.Allocator, source: []const u8) ![]const []const u8 {
    const file = try codegen.idl_parser.Parser.parse(a, source);
    var model = try codegen.ir.IR.init(a);
    for (file.typedefs) |t| try model.addTypedef(t, "test.idl");
    for (file.enums) |e| try model.addEnum(e, "test.idl");
    for (file.dictionaries) |d| try model.addDictionary(d, "test.idl");
    for (file.callbacks) |c| try model.addCallback(c, "test.idl");
    for (file.interfaces) |iface| try model.addInterface(iface, "test.idl");
    const attrs = try codegen.ir.collectToJSONAttributes(a, "Timing", &model);
    const names = try a.alloc([]const u8, attrs.len);
    for (attrs, names) |attr, *name| name.* = attr.name;
    return names;
}

fn expectNames(expected: []const []const u8, got: []const []const u8) !void {
    if (expected.len != got.len) {
        std.debug.print("expected {d} attributes, got {d}:", .{ expected.len, got.len });
        for (got) |name| std.debug.print(" {s}", .{name});
        std.debug.print("\n", .{});
        return error.TestExpectedEqual;
    }
    for (expected, got) |e, g| try testing.expectEqualStrings(e, g);
}

test "the default toJSON steps collect only attributes of a JSON type (WebIDL 3.7.7.1.1 collect attribute values step 1.3)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const names = try collectedNames(arena.allocator(),
        \\typedef double DOMHighResTimeStamp;
        \\typedef FrozenArray<Plain> PlainList;
        \\typedef unsigned long long EpochTimeStamp;
        \\enum Kind { "first", "second" };
        \\dictionary JsonOptions { DOMString label; sequence<long> counts; record<DOMString, double> weights; };
        \\dictionary MoreOptions : JsonOptions { boolean more; };
        \\dictionary AnyOptions { any value; };
        \\callback FrameCallback = undefined (DOMHighResTimeStamp time);
        \\interface Plain { readonly attribute long x; };
        \\interface Entry { readonly attribute DOMString name; [Default] object toJSON(); };
        \\interface Derived : Entry { readonly attribute long y; };
        \\interface Custom { object toJSON(); };
        \\interface Timing : Entry {
        \\  readonly attribute DOMHighResTimeStamp start;
        \\  readonly attribute EpochTimeStamp epoch;
        \\  readonly attribute boolean flag;
        \\  readonly attribute USVString url;
        \\  readonly attribute Kind kind;
        \\  readonly attribute (long or DOMString) either;
        \\  readonly attribute object data;
        \\  readonly attribute Derived derived;
        \\  readonly attribute Custom? custom;
        \\  readonly attribute FrozenArray<Derived> derivedList;
        \\  readonly attribute FrozenArray<MoreOptions> options;
        \\  readonly attribute FrozenArray<DOMString>? labels;
        \\  readonly attribute any anything;
        \\  readonly attribute Plain? plain;
        \\  readonly attribute PlainList plains;
        \\  readonly attribute FrozenArray<AnyOptions> anyOptions;
        \\  readonly attribute (long or Plain) mixed;
        \\  readonly attribute Promise<long> ready;
        \\  readonly attribute FrameCallback? onframe;
        \\  [Default] object toJSON();
        \\};
    );
    // Entry's name first (the inheritance stack's top), then Timing's JSON
    // types in order: numeric (and a typedef of one), boolean, string and
    // enumeration types, a union of JSON types, object, interfaces with a
    // toJSON of their own or an ancestor's ([Default] or not), frozen arrays
    // of JSON types (a dictionary whose members, inherited ones included,
    // are all JSON types), nullable JSON types. Left out: any, an interface
    // with no toJSON (as Window and Element are), a frozen array of one (by
    // typedef too), a dictionary with an `any` member, a union with a
    // non-JSON member, a promise, a callback function.
    try expectNames(&.{
        "name",
        "start",
        "epoch",
        "flag",
        "url",
        "kind",
        "either",
        "data",
        "derived",
        "custom",
        "derivedList",
        "options",
        "labels",
    }, names);
}
