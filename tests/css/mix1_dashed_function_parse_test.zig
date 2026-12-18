//! CSS Mixins 1 §3: a <dashed-function> is an arbitrary substitution
//! function, valid at parse time when its arguments match the argument
//! grammar. The cases are css/css-mixins/functions/dashed-function-parsing.html's
//! and dashed-function-named-arg.tentative.html's (Chrome 52/52 and 15/15).
const std = @import("std");
const css = @import("css");
const testing = std.testing;

fn expectValue(text: []const u8, valid: bool) !void {
    const got = try css.substitution.validate(testing.allocator, text);
    if (got != valid) {
        std.debug.print("{s}: expected {s}\n", .{ text, if (valid) "valid" else "invalid" });
        return error.UnexpectedValidity;
    }
}

test "a function token whose name starts with two dashes is an arbitrary substitution function" {
    try testing.expect(css.substitution.mentionsFunction("--func()"));
    try testing.expect(css.substitution.mentionsFunction("calc(1px + --f(2px))"));
    try testing.expect(css.substitution.mentionsFunction("--\\66 unc(1px)"));
    try testing.expect(!css.substitution.mentionsFunction("-func(1px)"));
    try testing.expect(!css.substitution.mentionsFunction("func(1px)"));
    try testing.expect(!css.substitution.mentionsFunction("--func"));
    // `--` alone is no <custom-property-name> (CSS Variables 1 §2), nor a
    // custom function's name.
    try testing.expect(!css.substitution.mentionsFunction("--(1px)"));
}

test "dashed-function-parsing: valid arguments" {
    for ([_][]const u8{
        "--func()",                    "--func(auto)",
        "--func(100px)",               "--func(#fff)",
        "--func(auto, 100px, #fff)",   "--func(auto ,100px ,#fff)",
        "--func(auto , 100px , #fff)", "--func(auto,100px,#fff)",
        "--func(\"thing\")",           "--func(var(--x))",
        "--func(var(--x, auto))",      "--func(--bar(), --baz(--fez()))",
        "--func({1}, 2)",              "--func({ 1}, 2)",
        "--func({1 }, 2)",             "--func({ 1 }, 2)",
        "--func({1},{2})",             "--func({1, 2, 3},{4})",
        "--func({,},{4})",             "--func({{}},{4})",
        "--func({[]},{4})",
    }) |text| try expectValue(text, true);
}

test "dashed-function-parsing: invalid arguments" {
    for ([_][]const u8{
        "--func(!)",                "--func( !)",
        "--func( ! )",              "--func(! )",
        "--func(})",                "--func(])",
        "--func(url(\\\n))",        "--func(red !important)",
        "--func({red !important})", "--func({red} !important)",
        "--func(123 {})",           "--func(1{})",
        "--func({}1)",              "--func( {}1)",
        "--func({}1 )",             "--func({} 1)",
        "--func(1, 2{})",           "--func(1,2{})",
        "--func(1,2{} )",           "--func(1, {}2)",
        "--func({})",               "--func(1, {})",
        "--func(1, { })",
    }) |text| try expectValue(text, false);
}

test "empty and trailing-comma arguments stay invalid (docs/deviations.md, csswg-drafts#14370)" {
    for ([_][]const u8{
        "--func(asdf,)", "--func(,)", "--func(, )", "--func( ,)", "--func( , )", "--func(a,,b)", "--func(a, ,b)",
    }) |text| try expectValue(text, false);
}

test "dashed-function-named-arg: an argument may not begin with <dashed-ident> :" {
    for ([_][]const u8{
        "--func(myident)",               "--func(--myident)",     "--func(--)",            "--func(50px --myident:)",
        "--func({--myident:})",          "--func({ --myident:})", "--func({--myident :})", "--func({--myident: })",
        "--func(10px, { --myident : })",
    }) |text| try expectValue(text, true);
    for ([_][]const u8{
        "--func(--myident:)",    "--func( --myident:)",        "--func(--myident :)", "--func(--myident: )",
        "--func( --myident : )", "--func(10px, --myident : )",
    }) |text| try expectValue(text, false);
}

test "a declaration with a dashed function is a pending value that keeps its text" {
    var block = try css.declarations.DeclarationBlock.parse(.{ .allocator = testing.allocator }, "top: --func(auto ,100px ,#fff); left: --f(!)");
    defer block.deinit();
    try testing.expectEqual(@as(usize, 1), block.length());
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    try block.getPropertyValue("top", &out);
    try testing.expectEqualStrings("--func(auto ,100px ,#fff)", out.items);
}
