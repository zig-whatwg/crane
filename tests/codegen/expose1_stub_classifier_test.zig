//! Codegen's stub classifier (GH #216, src/webidl/codegen/stubs.zig): a
//! member whose impl function is a whole-body NotImplemented stub is NOT
//! implemented, so it is not exposed - the stub stays in the source, and the
//! generated tables say `false` for it until someone writes its body and
//! regenerates (tests/codegen/expose1_backfill_test.zig).
//!
//! A whole-body stub: a container-level `pub fn` whose name the binding map
//! reads (`call_`, `get_`, `set_`, static ones included) and whose body,
//! after `_ = <expr>;` discards and comments, is only
//! `return error.NotImplemented;`. Anything else - a NotImplemented on one
//! branch, a placeholder value, a private function, a helper's name - is not
//! one.
const std = @import("std");
const codegen = @import("codegen");
const stubs = codegen.stubs;
const testing = std.testing;

const source =
    \\const runtime = @import("runtime");
    \\
    \\pub fn get_a(instance: *runtime.Instance) anyerror!u32 {
    \\    _ = instance;
    \\    return error.NotImplemented;
    \\}
    \\
    \\/// A doc comment, and comments and discards in the body.
    \\pub fn call_b(instance: *runtime.Instance, x: u32, y: u32) anyerror!void {
    \\    // TODO: the spec's steps
    \\    _ = instance;
    \\    _ = x;
    \\    _ = &y;
    \\    return error.NotImplemented;
    \\}
    \\
    \\pub fn set_c(instance: *runtime.Instance, value: u32) anyerror!void {
    \\    _ = instance;
    \\    if (value == 0) return error.NotImplemented;
    \\}
    \\
    \\pub fn get_d(instance: *runtime.Instance) anyerror!?u32 {
    \\    _ = instance;
    \\    return null;
    \\}
    \\
    \\fn get_e() anyerror!void {
    \\    return error.NotImplemented;
    \\}
    \\
    \\pub fn helper(instance: *runtime.Instance) anyerror!void {
    \\    _ = instance;
    \\    return error.NotImplemented;
    \\}
    \\
    \\pub fn call_static_f(instance: *runtime.Instance) anyerror!void {
    \\    _ = instance;
    \\    return error.NotImplemented;
    \\}
    \\
    \\pub fn get_static_g(ctx: runtime.Context) anyerror!u32 {
    \\    _ = ctx;
    \\    return error.NotImplemented;
    \\}
    \\
    \\pub fn call_h(instance: *runtime.Instance) anyerror!void {
    \\    _ = instance;
    \\    std.log.debug("not yet", .{});
    \\    return error.NotImplemented;
    \\}
    \\
    \\pub fn call_i(instance: *runtime.Instance) anyerror!void {
    \\    return error.NotImplemented;
    \\}
    \\
    \\pub fn call_j(instance: *runtime.Instance) anyerror!void {
    \\    _ = instance;
    \\    return error.NotSupportedError;
    \\}
    \\
    \\pub fn call_constructor(instance: *runtime.Instance) !void {
    \\    _ = instance;
    \\    return error.NotImplemented;
    \\}
    \\
    \\pub fn call_k__1(instance: *runtime.Instance, how: runtime.DOMString) anyerror!void {
    \\    _ = instance;
    \\    _ = how;
    \\    return error.NotImplemented;
    \\}
    \\
    \\const Nested = struct {
    \\    pub fn get_l(instance: *runtime.Instance) anyerror!u32 {
    \\        _ = instance;
    \\        return error.NotImplemented;
    \\    }
    \\};
    \\
;

test "whole-body NotImplemented stubs with API names are found, and nothing else" {
    var found = try stubs.classify(testing.allocator, source);
    defer found.deinit(testing.allocator);
    for ([_][]const u8{ "get_a", "call_b", "call_static_f", "get_static_g", "call_i", "call_constructor", "call_k__1" }) |name| {
        testing.expect(found.contains(name)) catch |err| {
            std.debug.print("expected a stub: {s}\n", .{name});
            return err;
        };
    }
    // A NotImplemented on one branch, a placeholder value, a private
    // function, a helper's name, another statement beside the return,
    // another error, a nested declaration.
    for ([_][]const u8{ "set_c", "get_d", "get_e", "helper", "call_h", "call_j", "get_l", "Nested" }) |name| {
        testing.expect(!found.contains(name)) catch |err| {
            std.debug.print("not a stub: {s}\n", .{name});
            return err;
        };
    }
    try testing.expectEqual(@as(usize, 7), found.count());
}

test "a source with no stub, and one that does not parse, have none" {
    var none = try stubs.classify(testing.allocator, "pub fn get_x(i: u32) u32 {\n    return i;\n}\n");
    defer none.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 0), none.count());
    var broken = try stubs.classify(testing.allocator, "pub fn get_x( {\n");
    defer broken.deinit(testing.allocator);
    try testing.expectEqual(@as(usize, 0), broken.count());
}

test "the index reads an impl's file once by its generated alias, and a missing impl has no stubs" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "Gadget.zig", .data = source });
    const dir = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(dir);

    var index = stubs.Index.init(testing.allocator, testing.io, dir);
    defer index.deinit();
    // An interface's or mixin's impl alias (`GadgetImpl`), a namespace's
    // (`Gadget_impl`).
    try testing.expect(try index.isStub("GadgetImpl", "get_a"));
    try testing.expect(try index.isStub("Gadget_impl", "call_b"));
    try testing.expect(!try index.isStub("GadgetImpl", "get_d"));
    try testing.expect(!try index.isStub("GadgetImpl", "get_nothing"));
    try testing.expect(!try index.isStub("NopeImpl", "get_a"));
}
