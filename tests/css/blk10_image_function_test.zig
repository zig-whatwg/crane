//! image()'s acceptance inventory (Q168's condition, [ruling blk10-4]).
//!
//! Images 4 §2.5 defines image( <color> ); Images 5 §2.1 the full
//!   image() = image( <image-tags>? [ <image-src>? , <color>? ]! )
//!   <image-tags> = [ ltr | rtl ]    <image-src> = [ <url> | <string> ]
//! Before, any image(...) that was not a sole color reached the legacy raw
//! leaf and parsed, so image(), image(none), image(red, blue) and
//! image(notacolor) held (css/css-images/parsing/image-function-invalid.html
//! 1/5). Now only image()'s grammar reaches that leaf; every form the grammar
//! accepts keeps its old value.
//!
//! The table lists every image() form of the image() tests in css/css-images
//! and css/css-content and of Crane's own tests (its WPT files and its Zig
//! fixtures), with each form's verdict:
//! - `old`: Crane before this change (the red run of this file shows exactly
//!   the rows where `old` differs from `now` failing);
//! - `browsers`: Chrome 157 (headless), Firefox 161 (headless) and Safari
//!   27.0, which agree on every row (lane blk10's probe, 2026-12-14:
//!   setProperty() then getPropertyValue(), and CSS.supports(); the page and
//!   results are in the lane's evidence, probe-image-function/). They ship
//!   Images 4's image(<color>) only, and reject Images 5's other forms;
//! - `spec`: Images 5 §2.1's grammar (Images 4's image(<color>) is in it);
//! - `now`: what Crane does now - Images 5, as Q168 keeps it.
//! A row flips (old != now) only where the spec makes the form invalid, and
//! there all three browsers reject it too.
const std = @import("std");
const css = @import("css");
const testing = std.testing;

const Verdict = enum { accept, reject };

const Row = struct {
    property: []const u8,
    input: []const u8,
    old: Verdict,
    browsers: Verdict,
    spec: Verdict,
    now: Verdict,
    quirks: bool = false,
};

const rows = [_]Row{
    // Images 4 §2.5 sole color (Q168): the solid-color image, unchanged.
    .{ .property = "background-image", .input = "image(red)", .old = .accept, .browsers = .accept, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(transparent)", .old = .accept, .browsers = .accept, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(rgb(0 128 255))", .old = .accept, .browsers = .accept, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(currentcolor)", .old = .accept, .browsers = .accept, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(light-dark(black, white))", .old = .accept, .browsers = .accept, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(color-mix(in srgb, red, blue))", .old = .accept, .browsers = .accept, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(rgb(from red r g b))", .old = .accept, .browsers = .accept, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(rgba(0, 0, 255, 0.5)), linear-gradient(red, blue)", .old = .accept, .browsers = .accept, .spec = .accept, .now = .accept },
    // cross-fade() itself is unshipped in the three; its image() argument
    // follows the same grammar.
    .{ .property = "background-image", .input = "cross-fade(image(green), red)", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    // Images 5's source and direction forms: Q168 keeps them (the legacy
    // leaf), and image-function-valid.html asserts image(url(foo.png)).
    .{ .property = "background-image", .input = "image(url(foo.png))", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(\"support/1x1-green.png\")", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(\"green.png\", green)", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(ltr \"a.png\")", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(rtl url(a.png), red)", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    .{ .property = "background-image", .input = "image(ltr red)", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    // Syntax3 §5.5.10: EOF closes the function.
    .{ .property = "background-image", .input = "image(\"a.png\"", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    // Not image()'s grammar: the flips.
    .{ .property = "background-image", .input = "image()", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image(   )", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image(none)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image(red, blue)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image(notacolor)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image(rtl)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image(\"a.png\" red)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image(, red)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    // Images 3's source list (css-image-fallbacks-and-annotations003/004):
    // Images 4 and 5 take one source.
    .{ .property = "background-image", .input = "image(\"1x1-green.svg\", \"support/1x1-green.png\", \"support/1x1-green.gif\")", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image(\"a.png\", red, blue)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    // Color4 Appendix B: no quirky hex color inside a function, quirks mode
    // or not.
    .{ .property = "background-image", .input = "image(00ff00)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject, .quirks = true },
    // tests/css/at1_resource_positions_test.zig's fixtures ([ruling
    // blk10-8]): a string in no source position.
    .{ .property = "background-image", .input = "image(red, \"not-a-source\")", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image(ltr rtl \"not-a-source\")", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image(type(\"not-a-source\"), red)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image(url(one.png), \"not-a-source\")", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "background-image", .input = "image-set(image(\"one.png\", red) 1x, \"two.png\" 2x type(\"image/png\"))", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    // image() is no <color>.
    .{ .property = "background-color", .input = "image(red)", .old = .reject, .browsers = .reject, .spec = .reject, .now = .reject },
    // content: <image>, through generated_content.zig ([ruling blk10-6]).
    .{ .property = "content", .input = "image(red)", .old = .accept, .browsers = .accept, .spec = .accept, .now = .accept },
    .{ .property = "content", .input = "image(\"a.png\")", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    // Q232 (crane/ci1-content-image-fallback.html): EOF closes them.
    .{ .property = "content", .input = "image(\"a.png\"", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    .{ .property = "content", .input = "image(ltr \"a.png\"", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    .{ .property = "content", .input = "image(url(a.png))", .old = .accept, .browsers = .reject, .spec = .accept, .now = .accept },
    // Content's empty-body guard already refused these.
    .{ .property = "content", .input = "image()", .old = .reject, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "content", .input = "image(   )", .old = .reject, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "content", .input = "image(red, blue)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "content", .input = "image(none)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "content", .input = "image(notacolor)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "content", .input = "image(rtl)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
    .{ .property = "content", .input = "image(\"a.png\" red)", .old = .accept, .browsers = .reject, .spec = .reject, .now = .reject },
};

fn accepts(allocator: std.mem.Allocator, row: Row) !Verdict {
    var block = css.declarations.DeclarationBlock.init(allocator);
    defer block.deinit();
    const ok = try block.setProperty(.{ .allocator = allocator, .quirks = row.quirks }, row.property, row.input, "");
    return if (ok) .accept else .reject;
}

test "blk10 image() inventory: every form is accepted or rejected as `now` says" {
    var wrong: usize = 0;
    for (rows) |row| {
        const got = try accepts(testing.allocator, row);
        if (got != row.now) {
            wrong += 1;
            std.debug.print("{s}: {s}: got {s}, want {s} (old {s})\n", .{ row.property, row.input, @tagName(got), @tagName(row.now), @tagName(row.old) });
        }
    }
    try testing.expectEqual(@as(usize, 0), wrong);
}

test "blk10 image() inventory: a flip is only where the spec and all three browsers reject" {
    for (rows) |row| {
        if (row.old == row.now) continue;
        try testing.expectEqual(Verdict.reject, row.now);
        try testing.expectEqual(Verdict.reject, row.spec);
        try testing.expectEqual(Verdict.reject, row.browsers);
    }
    // And `now` is the spec's verdict on every row (Images 5, as Q168 keeps).
    for (rows) |row| try testing.expectEqual(row.spec, row.now);
}

test "blk10 image() inventory: the sole-color forms keep their value" {
    // image-function-valid.html's serializations, which Crane passes. (The
    // legacy leaf's source forms keep their text: that path is unchanged, and
    // its URL serialization is queued work, row 122 Q41.)
    const Case = struct { input: []const u8, specified: []const u8 };
    const cases = [_]Case{
        .{ .input = "image(red)", .specified = "image(red)" },
        .{ .input = "image(rgb(0 128 255))", .specified = "image(rgb(0, 128, 255))" },
    };
    for (cases) |case| {
        var block = css.declarations.DeclarationBlock.init(testing.allocator);
        defer block.deinit();
        try testing.expect(try block.setProperty(.{ .allocator = testing.allocator }, "background-image", case.input, ""));
        var text: std.ArrayList(u8) = .empty;
        defer text.deinit(testing.allocator);
        try block.getPropertyValue("background-image", &text);
        try testing.expectEqualStrings(case.specified, text.items);
    }
}

test "blk10 image() inventory: allocation failure unwinds" {
    try testing.checkAllAllocationFailures(testing.allocator, struct {
        fn run(allocator: std.mem.Allocator) !void {
            for (rows) |row| _ = try accepts(allocator, row);
        }
    }.run, .{});
}
