//! A member is exposed if and only if its impl function exists (GH #216;
//! src/webidl/AGENTS.md, "Names are the binding map"). The way to say "not
//! implemented" is to have no `call_`/`get_`/`set_` function - never a stub
//! that answers error.NotImplemented, which feature detection reads as
//! "supported" and every call then throws for. Chrome, Firefox and Safari
//! leave an unimplemented member off the object entirely (Blink
//! [RuntimeEnabled], Gecko [Pref], WebKit [EnabledBySetting]).
//!
//! So every generated module - an interface, a mixin's module, a namespace -
//! says, for each member function it binds, whether it has steps:
//! `pub const implemented = .{ .get_label = @hasDecl(GadgetImpl, "get_label"), ... }`.
//! A function whose steps the generated file writes itself (an event
//! handler's, a reflected attribute's, a [Replaceable] setter's) is `true`;
//! an included mixin's member is the mixin module's answer, so its impl is
//! named only where it always was. The Meta tables every consumer reads -
//! the template installation, the snapshot's external references, the
//! namespace binding - keep only implemented rows (`webidl.exposure`), the
//! vtable names an absent function as null, and each delegate's body refuses
//! to compile for an absent function, so Zig code cannot call one either.
//!
//! The binding side (an absent member is no property; an absent constructor
//! is "Illegal constructor") is tests/v8/expose1_absent_member_test.zig; the
//! filter itself is tests/webidl/expose1_exposure_test.zig.
const std = @import("std");
const codegen = @import("codegen");
const testing = std.testing;

fn contains(haystack: []const u8, needle: []const u8) bool {
    return std.mem.indexOf(u8, haystack, needle) != null;
}

/// `needle` is in `haystack`, or the test fails naming it.
fn expectIn(haystack: []const u8, needle: []const u8) !void {
    if (contains(haystack, needle)) return;
    std.debug.print("expected in the generated file:\n{s}\n", .{needle});
    return error.TestExpectedEqual;
}

/// The fixture generated into a temporary tree.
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
        try codegen.processSources(testing.allocator, &.{"tests/codegen/fixtures/expose1_implemented_members"}, &config);
        return .{ .tmp = tmp, .root = root };
    }

    fn deinit(self: *Generated) void {
        testing.allocator.free(self.root);
        self.tmp.cleanup();
    }

    /// The generated file `name` in `dir` (interfaces, mixins, namespaces); the caller frees it.
    fn file(self: *Generated, dir: []const u8, name: []const u8) ![]u8 {
        const path = try std.fmt.allocPrint(testing.allocator, "{s}/{s}/{s}.zig", .{ self.root, dir, name });
        defer testing.allocator.free(path);
        return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(1024 * 1024));
    }
};

test "an interface says which of its member functions are implemented" {
    var out = try Generated.init();
    defer out.deinit();
    const gadget = try out.file("interfaces", "Gadget");
    defer testing.allocator.free(gadget);

    try expectIn(gadget, "pub const implemented = .{");
    // The impl's own functions: its @hasDecl, evaluated where the impl is.
    try expectIn(gadget, ".get_label = @hasDecl(GadgetImpl, \"get_label\"),");
    try expectIn(gadget, ".set_label = @hasDecl(GadgetImpl, \"set_label\"),");
    try expectIn(gadget, ".get_size = @hasDecl(GadgetImpl, \"get_size\"),");
    try expectIn(gadget, ".call_spin = @hasDecl(GadgetImpl, \"call_spin\"),");
    try expectIn(gadget, ".call_static_reset = @hasDecl(GadgetImpl, \"call_static_reset\"),");
    try expectIn(gadget, ".get_static_count = @hasDecl(GadgetImpl, \"get_static_count\"),");
    try expectIn(gadget, ".serialize = @hasDecl(GadgetImpl, \"serialize\"),");
    try expectIn(gadget, ".call_constructor = @hasDecl(GadgetImpl, \"call_constructor\"),");
    // An overload set is bound as its first overload, which forwards: it is
    // exposed when the first overload is implemented, and a later overload
    // with no first one is a compile error (webidl.exposure.overloadSet).
    try expectIn(gadget, ".call_twist = webidl.exposure.overloadSet(\"Gadget\", \"twist\", .{ @hasDecl(GadgetImpl, \"call_twist\"), @hasDecl(GadgetImpl, \"call_twist__1\") }),");
    // An event handler's getter and setter are HTML's steps, which the
    // generated file writes itself: always implemented.
    try expectIn(gadget, ".get_onping = true,");
    try expectIn(gadget, ".set_onping = true,");
    // An included mixin's member is the mixin module's answer.
    try expectIn(gadget, ".get_depth = mixins.Pocket.implemented.get_depth,");
    try expectIn(gadget, ".get_lining = mixins.Pocket.implemented.get_lining,");
    try expectIn(gadget, ".set_lining = mixins.Pocket.implemented.set_lining,");
    try expectIn(gadget, ".call_empty = mixins.Pocket.implemented.call_empty,");
}

test "the Meta tables keep only the implemented members" {
    var out = try Generated.init();
    defer out.deinit();
    const gadget = try out.file("interfaces", "Gadget");
    defer testing.allocator.free(gadget);

    try expectIn(gadget, "pub const properties = webidl.exposure.attributes(\"Gadget\", implemented, .{");
    try expectIn(gadget, "pub const eager_properties = webidl.exposure.attributes(\"Gadget\", implemented, .{");
    try expectIn(gadget, "pub const lazy_properties = webidl.exposure.attributes(\"Gadget\", implemented, .{");
    try expectIn(gadget, "pub const static_properties = webidl.exposure.attributes(\"Gadget\", implemented, .{");
    try expectIn(gadget, "pub const methods = webidl.exposure.operations(implemented, .{");
    try expectIn(gadget, "pub const static_methods = webidl.exposure.operations(implemented, .{");
    // The rows themselves are as before.
    try expectIn(gadget, ".{ \"label\", \"get_label\", \"set_label\" },");
    try expectIn(gadget, ".{ \"size\", \"get_size\", null },");
    try expectIn(gadget, ".{ \"spin\", \"call_spin\", 0 },");
    try expectIn(gadget, ".{ \"toString\", \"serialize\", 0 },");
    // No constructor function, no constructor: "Illegal constructor".
    try expectIn(gadget, "pub const has_constructor = implemented.call_constructor;");
    // The default toJSON steps read only exposed attributes.
    try expectIn(gadget, "pub const default_to_json = webidl.exposure.rows(.{");
    try expectIn(gadget, ".{ @import(\"interfaces\").Gadget.implemented.get_size, .{ \"size\", @import(\"interfaces\").Gadget, \"get_size\" } },");
}

test "the vtable names an absent function as null" {
    var out = try Generated.init();
    defer out.deinit();
    const gadget = try out.file("interfaces", "Gadget");
    defer testing.allocator.free(gadget);

    try expectIn(gadget, ".get_label = if (implemented.get_label) &get_label else null,");
    try expectIn(gadget, ".set_label = if (implemented.set_label) &set_label else null,");
    try expectIn(gadget, ".call_spin = if (implemented.call_spin) &call_spin else null,");
    try testing.expect(!contains(gadget, ".get_label = &get_label,"));
}

test "a delegate whose impl function is absent does not compile" {
    var out = try Generated.init();
    defer out.deinit();
    const gadget = try out.file("interfaces", "Gadget");
    defer testing.allocator.free(gadget);

    try expectIn(gadget, "if (comptime !implemented.get_label) @compileError(\"GadgetImpl declares no get_label: Gadget.label is not implemented\");");
    try expectIn(gadget, "if (comptime !implemented.set_label) @compileError(\"GadgetImpl declares no set_label: Gadget.label is not implemented\");");
    try expectIn(gadget, "if (comptime !implemented.call_spin) @compileError(\"GadgetImpl declares no call_spin: Gadget.spin is not implemented\");");
    try expectIn(gadget, "if (comptime !implemented.call_twist) @compileError(\"GadgetImpl declares no call_twist: Gadget.twist is not implemented\");");
    try expectIn(gadget, "if (comptime !implemented.call_static_reset) @compileError(\"GadgetImpl declares no call_static_reset: Gadget.reset is not implemented\");");
    try expectIn(gadget, "if (comptime !implemented.get_static_count) @compileError(\"GadgetImpl declares no get_static_count: Gadget.count is not implemented\");");
    try expectIn(gadget, "if (comptime !implemented.serialize) @compileError(\"GadgetImpl declares no serialize: Gadget.toString is not implemented\");");
    try expectIn(gadget, "if (comptime !implemented.call_constructor) @compileError(\"GadgetImpl declares no call_constructor: Gadget's constructor is not implemented\");");
    // HTML's steps need no gate.
    try testing.expect(!contains(gadget, "implemented.get_onping) @compileError"));
}

test "a mixin's module says which of its members are implemented, and gates them" {
    var out = try Generated.init();
    defer out.deinit();
    const pocket = try out.file("mixins", "Pocket");
    defer testing.allocator.free(pocket);

    try expectIn(pocket, "pub const implemented = .{");
    try expectIn(pocket, ".get_depth = @hasDecl(PocketImpl, \"get_depth\"),");
    try expectIn(pocket, ".get_lining = @hasDecl(PocketImpl, \"get_lining\"),");
    try expectIn(pocket, ".set_lining = @hasDecl(PocketImpl, \"set_lining\"),");
    try expectIn(pocket, ".call_empty = @hasDecl(PocketImpl, \"call_empty\"),");
    try expectIn(pocket, "if (comptime !implemented.get_depth) @compileError(\"PocketImpl declares no get_depth: Pocket.depth is not implemented\");");
    try expectIn(pocket, "if (comptime !implemented.call_empty) @compileError(\"PocketImpl declares no call_empty: Pocket.empty is not implemented\");");

    // The mixin's own interface file (its Meta) filters the same way.
    const pocket_interface = try out.file("interfaces", "Pocket");
    defer testing.allocator.free(pocket_interface);
    try expectIn(pocket_interface, "pub const implemented = .{");
    try expectIn(pocket_interface, "pub const properties = webidl.exposure.attributes(\"Pocket\", implemented, .{");
    try expectIn(pocket_interface, "pub const methods = webidl.exposure.operations(implemented, .{");
}

test "a namespace's operations are exposed only when implemented" {
    var out = try Generated.init();
    defer out.deinit();
    const toolbox = try out.file("namespaces", "Toolbox");
    defer testing.allocator.free(toolbox);

    try expectIn(toolbox, "pub const implemented = .{");
    try expectIn(toolbox, ".call_hammer = @hasDecl(Toolbox_impl, \"call_hammer\"),");
    try expectIn(toolbox, "pub const methods = webidl.exposure.operations(implemented, .{");
    try expectIn(toolbox, ".{ \"hammer\", \"call_hammer\", 1 },");
    try expectIn(toolbox, "if (comptime !implemented.call_hammer) @compileError(\"Toolbox_impl declares no call_hammer: Toolbox.hammer is not implemented\");");
}
