//! An operation argument of a typedef'd sequence is the slice of its
//! converted elements, as a direct sequence argument is (lane clip1, GitHub
//! #125; GitHub #505).
//!
//! A typedef of a sequence - `typedef sequence<ClipboardItem>
//! ClipboardItems;` - kept its typedef's name, `typedefs.ClipboardItems`, a
//! Zig slice the binding took for a variadic: `navigator.clipboard.write([item])`
//! converted the Array as one ClipboardItem and rejected TypeError, `write([])`
//! too. clip1 mapped every sequence argument to runtime.JSValue for the impl
//! to convert. Since GitHub #505 the binding converts it, in argument order:
//! the delegate takes `[]const T`, and the `sequence_arguments` table tells
//! the binding the slice is a sequence, not a variadic
//! (tests/codegen/seq1_sequence_arguments_test.zig). The return side was
//! fixed on 2026-10-04 (typedef_sequence_return_test.zig).

const std = @import("std");
const codegen = @import("codegen");
const types = codegen.types;
const writer = codegen.writer;
const testing = std.testing;

fn contains(haystack: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, haystack, needle) != null;
}

/// The entries of `pub const sequence_arguments = .{ ... };` in `out`, or ""
/// when there is none (interface_arguments' entries start the same way).
fn sequenceTable(out: []const u8) []const u8 {
    const head = "pub const sequence_arguments = .{\n";
    const start = (std.mem.indexOf(u8, out, head) orelse return "") + head.len;
    const end = std.mem.indexOfPos(u8, out, start, "\n    };") orelse return "";
    return out[start..end];
}

test "a typedef'd sequence argument is a slice the binding converts, like a direct sequence argument" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const file = try codegen.idl_parser.Parser.parse(a,
        \\typedef sequence<ClipboardItem> ClipboardItems;
        \\typedef FrozenArray<ClipboardItem> FrozenItems;
        \\typedef double DOMHighResTimeStamp;
        \\interface ClipboardItem {};
        \\interface Clipboard {
        \\  Promise<undefined> write(ClipboardItems data);
        \\  undefined maybe(optional ClipboardItems data);
        \\  undefined nullable(ClipboardItems? data);
        \\  undefined frozen(FrozenItems data);
        \\  undefined direct(sequence<ClipboardItem> data);
        \\  undefined variadic(ClipboardItem... items);
        \\  undefined at(DOMHighResTimeStamp time);
        \\};
    );
    var model = try codegen.ir.IR.init(a);
    for (file.typedefs) |t| try model.addTypedef(t, "test.idl");
    for (file.interfaces) |iface| try model.addInterface(iface, "test.idl");

    var ops: std.ArrayList(types.Operation) = .empty;
    for (file.interfaces[1].members) |m| if (m.asOperation()) |o| try ops.append(a, o);

    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try writer.writeDelegateFunctions(&buffer.writer, "ClipboardImpl", &model.type_registry, &.{}, ops.items, ops.items, .{ .model = &model });
    const out = buffer.written();

    try testing.expect(contains(out, "pub fn call_write(instance: *runtime.Instance, data: []const *runtime.Instance) anyerror!runtime.JSValue"));
    try testing.expect(contains(out, "pub fn call_maybe(instance: *runtime.Instance, data: webidl.Opt([]const *runtime.Instance)) anyerror!void"));
    try testing.expect(contains(out, "pub fn call_nullable(instance: *runtime.Instance, data: ?[]const *runtime.Instance) anyerror!void"));
    // A FrozenArray is still the impl's to freeze: a runtime.JSValue.
    try testing.expect(contains(out, "pub fn call_frozen(instance: *runtime.Instance, data: runtime.JSValue) anyerror!void"));
    try testing.expect(contains(out, "pub fn call_direct(instance: *runtime.Instance, data: []const *runtime.Instance) anyerror!void"));
    try testing.expect(!contains(out, "ClipboardItems"));
    try testing.expect(!contains(out, "FrozenItems"));
    // Each sequence slice is marked a sequence for the binding - a typedef'd
    // one as a direct one - so it is never read as a variadic.
    const table = sequenceTable(out);
    inline for (.{ "call_write", "call_maybe", "call_nullable", "call_direct" }) |function| {
        try testing.expect(contains(table, ".{ \"" ++ function ++ "\", 0b1 },"));
    }
    try testing.expect(!contains(table, ".{ \"call_frozen\","));
    // A variadic of an interface stays a slice: the binding's variadic, with
    // no sequence bit.
    try testing.expect(contains(out, "pub fn call_variadic(instance: *runtime.Instance, items: []const *runtime.Instance) anyerror!void"));
    try testing.expect(!contains(table, ".{ \"call_variadic\","));
    // A typedef of a non-sequence keeps its typedef.
    try testing.expect(contains(out, "pub fn call_at(instance: *runtime.Instance, time: DOMHighResTimeStamp) anyerror!void"));
}
