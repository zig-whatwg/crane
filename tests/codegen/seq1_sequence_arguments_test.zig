//! A `sequence<T>` argument is converted by the binding, in argument order
//! (GitHub #505, lane seq1, [ruling seq1-1]).
//!
//! WebIDL converts a call's arguments one after another (3.7.x overload
//! resolution, steps 11 and 16), a sequence argument by "create a sequence
//! from an iterable" (3.2.21). Codegen typed every non-variadic sequence
//! argument as runtime.JSValue and left its conversion to the impl - after
//! the binding had converted every argument that follows it, so
//! `new Blob([{ toString() { throw e } }], { get type() { ... } })` ran the
//! options getter before throwing e (FileAPI/blob/Blob-constructor.any.html,
//! "Arguments should be evaluated from left to right").
//!
//! Now a sequence argument - direct or through a typedef, optional or
//! nullable, nested - is the slice of its converted elements, `[]const T`,
//! and codegen tells the binding which slice parameters are sequences rather
//! than variadics, as Blink, Gecko and WebKit read it from the IDL: the
//! `sequence_arguments` table (bit i for argument i) and, for a constructor,
//! `constructor_sequence_arguments`. A variadic `T...` stays a slice with no
//! bit; a FrozenArray argument stays a value the impl converts.

const std = @import("std");
const codegen = @import("codegen");
const types = codegen.types;
const writer = codegen.writer;
const testing = std.testing;

fn contains(haystack: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, haystack, needle) != null;
}

/// The entries of the table `pub const <name> = .{ ... };` in `out`, or ""
/// when there is none: the other argument tables have entries that start
/// the same way (`.{ "call_variadic", 0, "Thing" }` in interface_arguments).
fn tableOf(out: []const u8, comptime name: []const u8) []const u8 {
    const head = "pub const " ++ name ++ " = .{\n";
    const start = (std.mem.indexOf(u8, out, head) orelse return "") + head.len;
    const end = std.mem.indexOfPos(u8, out, start, "\n    };") orelse return "";
    return out[start..end];
}

const idl =
    \\typedef sequence<Thing> Things;
    \\typedef unsigned long GLenum;
    \\typedef FrozenArray<Thing> FrozenThings;
    \\interface Thing {};
    \\interface Seqs {
    \\  constructor(sequence<Thing> parts, optional DOMString label = "");
    \\  undefined direct(sequence<Thing> items, DOMString after);
    \\  undefined maybe(optional sequence<DOMString> names);
    \\  undefined nullable(sequence<Thing>? items);
    \\  undefined aliased(Things items);
    \\  undefined numbers(sequence<GLenum> values);
    \\  undefined nested(sequence<sequence<Thing>> rows);
    \\  undefined later(DOMString label, sequence<object> transfer);
    \\  undefined variadic(Thing... items);
    \\  undefined frozen(FrozenThings items);
    \\  undefined over(sequence<Thing> items);
    \\  undefined over(DOMString text);
    \\};
;

const Parsed = struct {
    arena: std.heap.ArenaAllocator,
    model: codegen.ir.IR,
    file: types.IDLFile,

    fn deinit(self: *Parsed) void {
        self.arena.deinit();
    }

    fn interface(self: *const Parsed) types.Interface {
        return self.file.interfaces[1];
    }
};

fn parse() !Parsed {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    errdefer arena.deinit();
    const file = try codegen.idl_parser.Parser.parse(arena.allocator(), idl);
    var model = try codegen.ir.IR.init(arena.allocator());
    for (file.typedefs) |t| try model.addTypedef(t, "test.idl");
    for (file.interfaces) |iface| try model.addInterface(iface, "test.idl");
    return .{ .arena = arena, .model = model, .file = file };
}

/// The delegate functions and argument tables codegen writes for Seqs. As
/// the pipeline passes them: the own operations hold only the first
/// operation of each name, and every overload is in `overload_ops`.
fn delegatesOf(p: *Parsed, buffer: *std.Io.Writer.Allocating) ![]const u8 {
    const a = p.arena.allocator();
    var own: std.ArrayList(types.Operation) = .empty;
    var all: std.ArrayList(types.Operation) = .empty;
    for (p.interface().members) |m| if (m.asOperation()) |o| {
        try all.append(a, o);
        const first = for (own.items) |seen| {
            if (std.mem.eql(u8, seen.name orelse "", o.name orelse "")) break false;
        } else true;
        if (first) try own.append(a, o);
    };
    try writer.writeDelegateFunctions(&buffer.writer, "SeqsImpl", &p.model.type_registry, &.{}, own.items, all.items, .{ .model = &p.model });
    return buffer.written();
}

test "a sequence argument is the slice of its converted elements, direct, optional, nullable, through a typedef or nested" {
    var p = try parse();
    defer p.deinit();
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    const out = try delegatesOf(&p, &buffer);

    try testing.expect(contains(out, "pub fn call_direct(instance: *runtime.Instance, items: []const *runtime.Instance, after: runtime.DOMString) anyerror!void"));
    try testing.expect(contains(out, "pub fn call_maybe(instance: *runtime.Instance, names: webidl.Opt([]const runtime.DOMString)) anyerror!void"));
    try testing.expect(contains(out, "pub fn call_nullable(instance: *runtime.Instance, items: ?[]const *runtime.Instance) anyerror!void"));
    try testing.expect(contains(out, "pub fn call_aliased(instance: *runtime.Instance, items: []const *runtime.Instance) anyerror!void"));
    try testing.expect(contains(out, "pub fn call_numbers(instance: *runtime.Instance, values: []const GLenum) anyerror!void"));
    try testing.expect(contains(out, "pub fn call_nested(instance: *runtime.Instance, rows: []const []const *runtime.Instance) anyerror!void"));
    try testing.expect(contains(out, "pub fn call_later(instance: *runtime.Instance, label: runtime.DOMString, transfer: []const runtime.JSValue) anyerror!void"));
    try testing.expect(contains(out, "pub fn call_over(instance: *runtime.Instance, items: []const *runtime.Instance) anyerror!void"));
    // A variadic stays the binding's variadic; a FrozenArray the impl's.
    try testing.expect(contains(out, "pub fn call_variadic(instance: *runtime.Instance, items: []const *runtime.Instance) anyerror!void"));
    try testing.expect(contains(out, "pub fn call_frozen(instance: *runtime.Instance, items: runtime.JSValue) anyerror!void"));
}

test "the binding learns which slice parameters are sequences from sequence_arguments, never a variadic's" {
    var p = try parse();
    defer p.deinit();
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    const out = try delegatesOf(&p, &buffer);

    const table = tableOf(out, "sequence_arguments");
    try testing.expect(table.len != 0);
    inline for (.{ "call_direct", "call_maybe", "call_nullable", "call_aliased", "call_numbers", "call_nested", "call_over" }) |function| {
        try testing.expect(contains(table, ".{ \"" ++ function ++ "\", 0b1 },"));
    }
    try testing.expect(contains(table, ".{ \"call_later\", 0b10 },"));
    try testing.expect(!contains(table, ".{ \"call_variadic\","));
    try testing.expect(!contains(table, ".{ \"call_frozen\","));
    try testing.expect(!contains(table, ".{ \"call_over__1\","));
}

test "a constructor's sequence argument is a slice, and constructor_sequence_arguments names it" {
    var p = try parse();
    defer p.deinit();
    var constructor: ?types.Constructor = null;
    for (p.interface().members) |m| if (m.asConstructor()) |c| {
        constructor = c;
    };
    var buffer: std.Io.Writer.Allocating = .init(testing.allocator);
    defer buffer.deinit();
    try writer.writeConstructor(&buffer.writer, "SeqsImpl", constructor.?, &p.model.type_registry);
    const out = buffer.written();

    try testing.expect(contains(out, "pub fn call_constructor(ctx: runtime.Context, parts: []const *runtime.Instance, label: webidl.Opt(runtime.DOMString))"));
    try testing.expect(contains(out, "pub const constructor_sequence_arguments: u32 = 0b1;"));
}

// Ruling seq1-2: console.table(tabularData, properties) keeps `optional any
// properties`, which specs/supplementary/console-webcompat.idl restates over
// the Console Standard's `optional sequence<DOMString> properties` - a
// namespace member member_overrides.zig names, replaced in its place as an
// interface's is, never added as an overload.
test "a supplementary file replaces a namespace's member that member_overrides names" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const base = try codegen.idl_parser.Parser.parse(a,
        \\namespace console {
        \\  undefined log(any... data);
        \\  undefined table(optional any tabularData, optional sequence<DOMString> properties);
        \\};
    );
    const restated = try codegen.idl_parser.Parser.parse(a,
        \\partial namespace console {
        \\  undefined table(optional any tabularData, optional any properties);
        \\};
    );
    var model = try codegen.ir.IR.init(a);
    model.overrides = &.{.{ .interface = "console", .member = "table", .file = "console-webcompat.idl", .reason = "test" }};
    try model.markSupplementary("console-webcompat.idl");
    for (base.namespaces) |n| try model.addNamespace(n, "console.idl");
    for (restated.namespaces) |n| try model.addNamespace(n, "console-webcompat.idl");

    const console = model.namespaces.get("console").?;
    var tables: usize = 0;
    for (console.members) |member| {
        const op = member.asOperation() orelse continue;
        if (!std.mem.eql(u8, op.name orelse "", "table")) continue;
        tables += 1;
        try testing.expectEqualStrings("any", op.arguments[1].idlType.type);
        try testing.expect(sequenceArgument(op.arguments[1], &model) == null);
    }
    try testing.expectEqual(@as(usize, 1), tables);
}

fn sequenceArgument(arg: types.Argument, model: *const codegen.ir.IR) ?types.IDLType {
    return writer.sequenceArgumentElement(arg, &model.type_registry);
}
