//! Lane cdp2a (GitHub #504): a parse that asks for source ranges
//! (css.rules.parseStyleSheetSource, parseDeclarationListSource) records
//! where each rule's header, selectors and body, and each declaration,
//! stand in the text, and every comment - what Blink's CSSParserObserver
//! hears from its parser (third_party/blink/renderer/core/inspector/
//! inspector_css_parser_observer.cc at Chrome 157.0.8103.78) and DevTools'
//! CSS domain reports as ranges. Offsets are bytes into the text.

const std = @import("std");
const css = @import("css");
const testing = std.testing;
const R = css.rules.SourceRange;

fn expectRange(expected: R, actual: R) !void {
    try testing.expectEqual(expected.start, actual.start);
    try testing.expectEqual(expected.end, actual.end);
}

test "a style rule's header, its selectors split at top-level commas, its body, its declarations to their semicolon, and the text's comments" {
    const text = ".a, #x > p { color: red; /* padding: 1px; */ margin: 1px 2px !important; }\n@media (min-width: 1px) { .a { font-size: 12px } }";
    var rules = try css.rules.parseStyleSheetSource(testing.allocator, text);
    defer rules.deinit();
    try testing.expectEqual(@as(usize, 2), rules.items.len);

    const style = rules.items[0];
    try expectRange(.{ .start = 0, .end = 10 }, style.source.header);
    try testing.expectEqual(@as(usize, 2), style.source.selectors.len);
    try expectRange(.{ .start = 0, .end = 2 }, style.source.selectors[0]);
    try expectRange(.{ .start = 4, .end = 10 }, style.source.selectors[1]);
    // From after the "{" to the "}".
    try expectRange(.{ .start = 12, .end = 73 }, style.source.body);
    try testing.expectEqual(@as(usize, 2), style.declarations.len);
    try expectRange(.{ .start = 13, .end = 24 }, style.declarations[0].source);
    try testing.expectEqualStrings("color: red;", text[13..24]);
    try expectRange(.{ .start = 45, .end = 72 }, style.declarations[1].source);

    // An at-rule's header is its prelude, the whitespace before its "{"
    // left out; a declaration with no ";" ends at its last token.
    const media = rules.items[1];
    try expectRange(.{ .start = 82, .end = 98 }, media.source.header);
    try expectRange(.{ .start = 100, .end = 124 }, media.source.body);
    try testing.expectEqual(@as(usize, 1), media.children.len);
    const nested = media.children[0];
    try expectRange(.{ .start = 101, .end = 103 }, nested.source.header);
    try expectRange(.{ .start = 105, .end = 122 }, nested.source.body);
    try expectRange(.{ .start = 106, .end = 121 }, nested.declarations[0].source);

    try testing.expectEqual(@as(usize, 1), rules.comments.len);
    try expectRange(.{ .start = 25, .end = 44 }, rules.comments[0]);
}

test "a declaration run after a nested rule spans its first declaration to its last" {
    const text = ".n { color: red; & .m { color: green; } margin: 0; padding: 0 }";
    var rules = try css.rules.parseStyleSheetSource(testing.allocator, text);
    defer rules.deinit();
    const rule = rules.items[0];
    try testing.expectEqual(@as(usize, 2), rule.children.len);
    const run = rule.children[1];
    try testing.expectEqual(css.rules.Rule.Kind.declarations, run.kind);
    const start: u32 = @intCast(std.mem.indexOf(u8, text, "margin").?);
    const end: u32 = @intCast(std.mem.indexOf(u8, text, "padding: 0").? + "padding: 0".len);
    try expectRange(.{ .start = start, .end = end }, run.source.body);
    try expectRange(.{ .start = start, .end = start }, run.source.header);
}

test "a rewound declaration's comments are recorded once, and a parse that does not ask records nothing" {
    const text = "a { /* one */ b:hover { c: d } /* two */ }";
    var observed = try css.rules.parseStyleSheetSource(testing.allocator, text);
    defer observed.deinit();
    try testing.expectEqual(@as(usize, 2), observed.comments.len);
    try testing.expectEqualStrings("/* one */", text[observed.comments[0].start..observed.comments[0].end]);
    try testing.expectEqualStrings("/* two */", text[observed.comments[1].start..observed.comments[1].end]);

    var plain = try css.rules.parseStyleSheetContents(testing.allocator, text);
    defer plain.deinit();
    try testing.expectEqual(@as(usize, 0), plain.comments.len);
    try expectRange(.{}, plain.items[0].source.header);
}

test "a style attribute's declarations and comments (parseDeclarationListSource)" {
    const text = "color: purple; /* --x: 1; */ --w: 1";
    var list = try css.rules.parseDeclarationListSource(testing.allocator, text);
    defer list.deinit();
    try testing.expectEqual(@as(usize, 2), list.declarations.len);
    try expectRange(.{ .start = 0, .end = 14 }, list.declarations[0].source);
    try expectRange(.{ .start = 29, .end = 35 }, list.declarations[1].source);
    try testing.expectEqual(@as(usize, 1), list.comments.len);
    try expectRange(.{ .start = 15, .end = 28 }, list.comments[0]);
}

test "comments back to back, and one the end of the input cuts off, are each recorded" {
    // CSS Syntax 3 section 4.3.2 "consume comments": each `/*` through the
    // next `*/`, or to the end of the input.
    const text = "a{/*x*//*y*/color:red}/* open";
    var rules = try css.rules.parseStyleSheetSource(testing.allocator, text);
    defer rules.deinit();
    try testing.expectEqual(@as(usize, 3), rules.comments.len);
    try expectRange(.{ .start = 2, .end = 7 }, rules.comments[0]);
    try expectRange(.{ .start = 7, .end = 12 }, rules.comments[1]);
    try expectRange(.{ .start = 22, .end = text.len }, rules.comments[2]);
    try testing.expectEqual(@as(usize, 1), rules.items[0].declarations.len);
}
