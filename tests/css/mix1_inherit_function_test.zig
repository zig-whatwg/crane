//! CSS Values 5 §8.6: inherit(), an arbitrary substitution function that
//! resolves to the parent's computed value of a custom property, or its
//! fallback - and inside a custom function, to the parent stack frame's
//! value (CSS Mixins 1 §3.1: "inherit ... Resolves like an inherit()
//! function").
const std = @import("std");
const css = @import("css");
const testing = std.testing;
const Allocator = std.mem.Allocator;
const DeclarationBlock = css.declarations.DeclarationBlock;
const Definition = css.custom_functions.Definition;

test "inherit() is an arbitrary substitution function with var()'s argument grammar" {
    try testing.expect(css.substitution.mentionsFunction("inherit(--x)"));
    try testing.expect(css.substitution.mentionsFunction("calc(1px + INHERIT(--x, 2px))"));
    for ([_][]const u8{ "inherit(--x)", "inherit(--x,)", "inherit(--x, 1px)", "inherit(--x, a, b)", "inherit(x)", "inherit({--x})" }) |text| {
        try testing.expect(try css.substitution.validate(testing.allocator, text));
    }
    for ([_][]const u8{ "inherit()", "inherit( )", "inherit(,)", "inherit(--x, !)", "inherit(--x !)" }) |text| {
        try testing.expect(!try css.substitution.validate(testing.allocator, text));
    }
}

const Fixture = struct {
    entries: std.ArrayList(Entry) = .empty,

    const Entry = struct { definition: *Definition, block: DeclarationBlock };

    fn deinit(self: *Fixture) void {
        for (self.entries.items) |*entry| {
            entry.block.deinit();
            entry.definition.unref();
        }
        self.entries.deinit(testing.allocator);
    }

    fn add(self: *Fixture, prelude: []const u8, body: []const u8) !void {
        const options: css.properties.ParseOptions = .{ .allocator = testing.allocator };
        const definition = (try Definition.parse(options, prelude)) orelse return error.InvalidPrelude;
        errdefer definition.unref();
        var block = try DeclarationBlock.parseInContext(options, body, .function);
        errdefer block.deinit();
        try self.entries.append(testing.allocator, .{ .definition = definition, .block = block });
    }

    fn find(context: *anyopaque, allocator: Allocator, _: u64, name: []const u8) Allocator.Error!?css.custom_functions.Function {
        const self: *Fixture = @ptrCast(@alignCast(context));
        for (self.entries.items) |*entry| if (std.mem.eql(u8, entry.definition.name, name)) {
            const body = try allocator.alloc(*const DeclarationBlock, 1);
            body[0] = &entry.block;
            return .{ .definition = entry.definition, .body = body };
        };
        return null;
    }

    fn style(self: *Fixture, parent: ?*const css.cascade.ComputedStyle, text: []const u8) !*css.cascade.ComputedStyle {
        var block = try DeclarationBlock.parse(.{ .allocator = testing.allocator }, text);
        defer block.deinit();
        return css.cascade.cascade(.{
            .allocator = testing.allocator,
            .parent = parent,
            .is_root = parent == null,
            .custom_functions = .{ .context = self, .find = find },
        }, &.{.{ .block = &block, .source = .{ .origin = .author } }});
    }
};

fn expectCustom(style: *const css.cascade.ComputedStyle, name: []const u8, expected: ?[]const u8) !void {
    const value = style.customValue(name);
    if (expected) |text| {
        const got = value orelse {
            std.debug.print("{s}: expected '{s}', got the guaranteed-invalid value\n", .{ name, text });
            return error.TestExpectedEqual;
        };
        try testing.expectEqualStrings(text, got.bytes);
    } else if (value) |got| {
        std.debug.print("{s}: expected the guaranteed-invalid value, got '{s}'\n", .{ name, got.bytes });
        return error.TestExpectedEqual;
    }
}

test "inherit() reads the parent's computed value, else its fallback, else the guaranteed-invalid value" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    const parent = try fixture.style(null, "--x: PARENT; --w: 10px");
    defer parent.destroy();
    const child = try fixture.style(parent, "--x: CHILD; --a: inherit(--x); --b: inherit(--missing, FALLBACK); --c: inherit(--missing); --d: [inherit(--missing,)]; --e: inherit(x, BAD-NAME); width: inherit(--w)");
    defer child.destroy();
    try expectCustom(child, "--a", "PARENT");
    try expectCustom(child, "--b", "FALLBACK");
    try expectCustom(child, "--c", null);
    try expectCustom(child, "--d", "[]");
    try expectCustom(child, "--e", "BAD-NAME");
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    try child.serializeResolved(.width, &out, testing.allocator);
    try testing.expectEqualStrings("10px", out.items);
}

test "inherit() at the root reads the initial value" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    const root = try fixture.style(null, "--x: ROOT; --a: inherit(--x, NONE)");
    defer root.destroy();
    try expectCustom(root, "--a", "NONE");
}

test "inherit() in a custom function refers to the parent stack frame" {
    var fixture: Fixture = .{};
    defer fixture.deinit();
    try fixture.add("--f()", "--x: LOCAL; result: inherit(--x)");
    try fixture.add("--outer()", "--x: OUTER; result: --inner()");
    try fixture.add("--inner()", "--x: INNER; result: inherit(--x)");
    try fixture.add("--invalid()", "result: inherit(--nothing, FALLBACK)");
    const style = try fixture.style(null, "--x: ELEMENT; --a: --f(); --b: --outer(); --c: --invalid()");
    defer style.destroy();
    try expectCustom(style, "--a", "ELEMENT");
    try expectCustom(style, "--b", "OUTER");
    try expectCustom(style, "--c", "FALLBACK");
}
