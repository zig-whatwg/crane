//! WebIDL [Exposed] on a stringifier: the exposure of `toString`.
//!
//! WebIDL 3.7.7.2 (Stringifiers): "If the interface has an exposed
//! stringifier, then there must exist a property" named "toString"; a
//! stringifier, like any other member, is exposed only where its [Exposed]
//! names the realm's global (WebIDL 3.3.7, "exposed"). Geometry Interfaces 1
//! §6 declares DOMMatrixReadOnly's `[Exposed=Window] stringifier;` inside an
//! interface exposed to Window and Worker, so a worker's DOMMatrix has no
//! toString of its own and String(matrix) is "[object DOMMatrix]"
//! (css/geometry/DOMMatrix-css-string.worker.html: Chrome, Firefox and Safari
//! pass all six subtests on wpt.fyi 2358bd4835). The codegen's member
//! exposure table (Meta.exposed_members) is keyed by JS name, and an
//! anonymous stringifier has no name: its [Exposed] belongs to "toString".
const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;
const types = codegen.types;

fn exposedMembers(a: std.mem.Allocator, idl: []const u8) ![]const u8 {
    const file = try codegen.idl_parser.Parser.parse(a, idl);
    const iface = file.interfaces[0];
    var attrs: std.ArrayList(types.Attribute) = .empty;
    var ops: std.ArrayList(types.Operation) = .empty;
    for (iface.members) |m| {
        if (m.attribute) |v| try attrs.append(a, v);
        if (m.operation) |v| try ops.append(a, v);
    }
    var out: std.Io.Writer.Allocating = .init(a);
    try codegen.writer.writeExposedMembers(&out.writer, attrs.items, ops.items, &.{});
    return out.written();
}

test "blk10 an anonymous stringifier's [Exposed] is toString's exposure" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const out = try exposedMembers(arena.allocator(),
        \\[Exposed=(Window,Worker)] interface Matrix {
        \\  readonly attribute double a;
        \\  [Exposed=Window] stringifier;
        \\};
    );
    try testing.expect(std.mem.indexOf(u8, out, "pub const exposed_members = .{") != null);
    try testing.expect(std.mem.indexOf(u8, out, ".{ \"toString\", .{ \"Window\"") != null);
}

test "blk10 a stringifier with no [Exposed] of its own adds no override" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const out = try exposedMembers(arena.allocator(),
        \\[Exposed=(Window,Worker)] interface Matrix {
        \\  readonly attribute double a;
        \\  stringifier;
        \\};
    );
    try testing.expectEqualStrings("", out);
}

test "blk10 a stringifier attribute's [Exposed] covers its name and toString" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const out = try exposedMembers(arena.allocator(),
        \\[Exposed=(Window,Worker)] interface Link {
        \\  [Exposed=Window] stringifier attribute USVString href;
        \\};
    );
    try testing.expect(std.mem.indexOf(u8, out, ".{ \"href\", .{ \"Window\"") != null);
    try testing.expect(std.mem.indexOf(u8, out, ".{ \"toString\", .{ \"Window\"") != null);
}

test "blk10 a named stringifier operation's [Exposed] covers its name and toString" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const out = try exposedMembers(arena.allocator(),
        \\[Exposed=(Window,Worker)] interface Named {
        \\  [Exposed=Window] stringifier DOMString describe();
        \\};
    );
    try testing.expect(std.mem.indexOf(u8, out, ".{ \"describe\", .{ \"Window\"") != null);
    try testing.expect(std.mem.indexOf(u8, out, ".{ \"toString\", .{ \"Window\"") != null);
}
