//! CSS Mixins 1 §2.1: the @function rule's prelude - the function token's
//! dashed name, the <function-parameter> list (types, defaults), and the
//! optional `returns <css-type>` - and its CSSOM serialization (§7.1).
//! The valid and invalid preludes are css/css-mixins/functions/
//! at-function-parsing.html's, whose Chrome result is 93 of 93.
const std = @import("std");
const css = @import("css");
const testing = std.testing;
const functions = css.custom_functions;

fn parse(text: []const u8) !?*functions.Definition {
    return functions.Definition.parse(.{ .allocator = testing.allocator }, text);
}

fn expectValid(text: []const u8) !void {
    const definition = (try parse(text)) orelse {
        std.debug.print("expected a valid prelude: {s}\n", .{text});
        return error.ExpectedValid;
    };
    definition.unref();
}

fn expectInvalid(text: []const u8) !void {
    if (try parse(text)) |definition| {
        definition.unref();
        std.debug.print("expected an invalid prelude: {s}\n", .{text});
        return error.ExpectedInvalid;
    }
}

test "at-function-parsing: every valid prelude parses" {
    const valid = [_][]const u8{
        "--foo()",                                     "--foo( )",
        "--foo(--x)",                                  "--foo( --x )",
        "--foo(--x auto)",                             "--foo(--x <angle>)",
        "--foo(--x <color>)",                          "--foo(--x <custom-ident>)",
        "--foo(--x <image>)",                          "--foo(--x <integer>)",
        "--foo(--x <length>)",                         "--foo(--x <length-percentage>)",
        "--foo(--x <number>)",                         "--foo(--x <percentage>)",
        "--foo(--x <resolution>)",                     "--foo(--x <string>)",
        "--foo(--x <time>)",                           "--foo(--x <url>)",
        "--foo(--x <transform-function>)",             "--foo(--x <transform-list>)",
        "--foo(--x type(auto))",                       "--foo(--x type(<length>))",
        "--foo(--x type(<length> | auto))",            "--foo(--x type(none | auto))",
        "--foo(--x type(*))",                          "--foo(--x, --y)",
        "--foo(--x, --y, --z)",                        "--foo(--x <length>, --y, --z)",
        "--foo(--x, --y <number>, --z <angle>)",       "--foo(--x : 10px)",
        "--foo(--x type(*): 10px)",                    "--foo(--x <length>: 10px)",
        "--foo(--x <length>: 10px, --y)",              "--foo(--x, --y <length>: 10px)",
        "--foo(--x type(<length> | auto): auto)",      "--foo(--x type(<length> | auto) : auto)",
        "--foo(--x:1px, --y, --z:2px)",                "--foo(--x: var(--y, 10px))",
        "--foo(--x <color>: rgb(1, 2, 3))",            "--foo(--x: var(--y, 10px), --z: 2px)",
        "--foo(--x <length>: clamp(1px, 2px, 3px))",   "--foo(--x: {1px, 2px})",
        "--foo(--x: --bar(1px, 2px))",                 "--foo(--x <length>#)",
        "--foo(--x <length>+)",                        "--foo(--x type(<length>+))",
        "--foo(--x <transform-function>#)",            "--foo(--x <transform-function>+)",
        "--foo(--x) returns type(*)",                  "--foo(--x) returns <length>",
        "--foo(--x) returns <length>+",                "--foo(--x) returns type(<length>)",
        "--foo(--x) returns type(<length> | auto)",    "--foo(--x) returns type(foo | bar)",
        // §2.1: "an empty default value (like `@function --x(--arg:)`) is
        // perfectly valid", and "A final trailing comma is allowed after
        // the arguments".
        "--foo(--x:)",                                 "--foo(--x, --y,)",
        "--foo(/* a */ --x /* b */ <length> /* c */)",
    };
    for (valid) |text| try expectValid(text);
}

test "at-function-parsing: every invalid prelude is rejected" {
    const invalid = [_][]const u8{
        "--foo ()",                             "--foo (--x)",
        "--foo(--x: 10px !important)",          "--foo(--x <length>: 10deg)",
        "--foo(--x <angle>: 10px)",             "--foo(--x <color>: 10px)",
        "--foo(--x type(<color>+): red 5)",     "--foo(--x type(auto | none): thing)",
        "--foo(--x <transform-list>#)",         "--foo(--x <transform-list>+)",
        "--foo(--x *)",                         "--foo(--x !)",
        "--foo(--x 50px)",                      "--foo(--x <length> | auto)",
        "--foo(--x none | auto)",               "--foo(--x <dino>)",
        "--foo(!)",                             "--foo(--x: !)",
        "--foo(--x type(!))",                   "--foo(,)",
        "--foo(,,,)",                           "--foo(--x, ;)",
        "--foo(;)",                             "--foo(])",
        "--foo(, --x])",                        "--foo(--x) !",
        "--foo(--x) ! <length>",                "--foo(--x) returns <length>!",
        "--foo(--x) length",                    "--foo(--x) returns",
        "--foo(--x) returns ",                  "--foo(--x) returns *",
        "--foo(--x) returns <transform-list>#", "--foo(--x) returns <transform-list>+",
        "--foo(--x) returns auto | none",       "--foo(--x): <length>",
        "--foo(--x): length",                   "--foo(--x) returneth <length>",
        // §2.1.1: the function token's name must start with two dashes.
        "foo(--x)",                             "-foo()",
        // §2.1.1: "If the function parameters contain the same
        // <custom-property-name> more than once, then the @function rule
        // is invalid."
        "--foo(--x, --x)",                      "--foo(--x <length>, --y, --x: 1px)",
        // A parameter name is a <custom-property-name>.
        "--foo(x)",                             "--foo(--)",
        "--foo(--x, , --y)",                    "",
    };
    for (invalid) |text| try expectInvalid(text);
}

test "the definition keeps the name, the parameters and the return type" {
    const definition = (try parse("--f5(--x type(<length> | auto): 10px, --y, --z: red) returns <length>+")) orelse return error.ExpectedValid;
    defer definition.unref();
    try testing.expectEqualStrings("--f5", definition.name);
    try testing.expectEqual(@as(usize, 3), definition.parameters.len);
    const expected = [_]struct { name: []const u8, type: []const u8, default: ?[]const u8 }{
        .{ .name = "--x", .type = "<length> | auto", .default = "10px" },
        .{ .name = "--y", .type = "*", .default = null },
        .{ .name = "--z", .type = "*", .default = "red" },
    };
    for (definition.parameters, expected) |*parameter, want| {
        try testing.expectEqualStrings(want.name, parameter.name);
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(testing.allocator);
        try functions.serializeSyntax(&parameter.type, &out, testing.allocator);
        try testing.expectEqualStrings(want.type, out.items);
        out.clearRetainingCapacity();
        if (want.default) |text| {
            try testing.expect(try parameter.serializeDefault(&out, testing.allocator));
            try testing.expectEqualStrings(text, out.items);
        } else try testing.expect(!try parameter.serializeDefault(&out, testing.allocator));
    }
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    try functions.serializeSyntax(&definition.return_type, &out, testing.allocator);
    try testing.expectEqualStrings("<length>+", out.items);
}

test "an untyped function returns the universal syntax, serialized as *" {
    const definition = (try parse("--f()")) orelse return error.ExpectedValid;
    defer definition.unref();
    try testing.expect(definition.return_type.universal);
    try testing.expectEqual(@as(usize, 0), definition.parameters.len);
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    try functions.serializeSyntax(&definition.return_type, &out, testing.allocator);
    try testing.expectEqualStrings("*", out.items);
}

test "the prelude serializes as CSSOM 'serialize a CSSFunctionRule' steps 1-5 say" {
    const cases = [_]struct { text: []const u8, expected: []const u8 }{
        .{ .text = "--empty()", .expected = "@function --empty()" },
        .{ .text = "--ret-length() returns <length>", .expected = "@function --ret-length() returns <length>" },
        .{ .text = "--ret-length-auto() returns type(<length> | auto)", .expected = "@function --ret-length-auto() returns type(<length> | auto)" },
        .{ .text = "--param-single(--x)", .expected = "@function --param-single(--x)" },
        .{ .text = "--param-typed(--x <length>)", .expected = "@function --param-typed(--x <length>)" },
        .{ .text = "--param-typed-default(--x <length>: 10px)", .expected = "@function --param-typed-default(--x <length>: 10px)" },
        .{ .text = "--param-default(--x: 10px)", .expected = "@function --param-default(--x: 10px)" },
        .{ .text = "--param-multi(--x, --y)", .expected = "@function --param-multi(--x, --y)" },
        .{ .text = "--param-multi-mixed(--x: 10px, --y, --z <length>)", .expected = "@function --param-multi-mixed(--x: 10px, --y, --z <length>)" },
        .{ .text = "--param-type-fn(--x type(<length>))", .expected = "@function --param-type-fn(--x <length>)" },
        .{ .text = "--param-type-fn-uni(--x type(*))", .expected = "@function --param-type-fn-uni(--x)" },
        .{ .text = "--ret-type-fn() returns type(*)", .expected = "@function --ret-type-fn()" },
        .{ .text = "--escaped-\\9 -tab(--param-\\9 -tab)", .expected = "@function --escaped-\\9 -tab(--param-\\9 -tab)" },
        .{ .text = "--identy(--a I\\ dent) returns type(I\\ dent)", .expected = "@function --identy(--a I\\ dent) returns I\\ dent" },
        .{ .text = "--spaced(  --x   <length>   :   10px  ,  --y  )", .expected = "@function --spaced(--x <length>: 10px, --y)" },
    };
    for (cases) |case| {
        const definition = (try parse(case.text)) orelse {
            std.debug.print("expected a valid prelude: {s}\n", .{case.text});
            return error.ExpectedValid;
        };
        defer definition.unref();
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(testing.allocator);
        try definition.serializePrelude(&out, testing.allocator);
        try testing.expectEqualStrings(case.expected, out.items);
    }
}

test "escapes in names decode" {
    const definition = (try parse("--escaped-\\9 -tab(--param-\\9 -tab)")) orelse return error.ExpectedValid;
    defer definition.unref();
    try testing.expectEqualStrings("--escaped-\t-tab", definition.name);
    try testing.expectEqualStrings("--param-\t-tab", definition.parameters[0].name);
}

test "a default with a substitution function is not checked against the type at parse time" {
    // §2.1: the default "must parse successfully according to that
    // parameter type's syntax" - a default with var() or a dashed function
    // is a pending value, valid at parse time like a registered custom
    // property's (Blink ConsumeFunctionParameters: !NeedsVariableResolution).
    try expectValid("--foo(--x <length>: var(--y))");
    try expectValid("--foo(--x <length>: --bar())");
    try expectValid("--foo(--x <length>: calc(var(--y) + 1px))");
    try expectInvalid("--foo(--x <length>: var(--y) !)");
}
