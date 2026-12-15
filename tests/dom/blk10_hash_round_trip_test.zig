//! CSS Syntax 3 §9: serialized component values must "round-trip" with
//! parsing, and "a <hash-token> with the "unrestricted" type flag may not
//! need as much escaping as the same token with the "id" type flag". The
//! style sheet parser serializes a rule's prelude before the selector parser
//! reads it; an "unrestricted" hash serialized as an identifier ("#1" as
//! "#\31 ") came back as an "id" hash, so the rule `#1 { }` - no
//! <id-selector> (Selectors 4 §6.7: its value "must be an identifier") -
//! held as `#\31 { }` and styled id="1" (css/css-syntax/
//! ident-three-code-points.html: Chrome, Firefox and Safari pass all eight
//! subtests on wpt.fyi 2358bd4835). The same serializer gives a custom
//! property's value and an @supports prelude their text: Chrome 157, Firefox
//! 161 and Safari 27.0 all answer "#1" there, not "#\31 " (lane blk10's
//! probe, 2026-12-14; crane/blk10-hash-round-trip.html).
const std = @import("std");
const css = @import("dom").style.css;
const selector = @import("selector");

fn serialized(a: std.mem.Allocator, input: []const u8) ![]u8 {
    return css.rules.serializeComponentValues(a, input);
}

fn check(a: std.mem.Allocator, input: []const u8, expected: []const u8) !void {
    const actual = try serialized(a, input);
    defer a.free(actual);
    try std.testing.expectEqualStrings(expected, actual);
}

fn cases(a: std.mem.Allocator) !void {
    // "unrestricted": a digit, or "-" and a digit, first - as written.
    try check(a, "#1", "#1");
    try check(a, "#-2", "#-2");
    try check(a, "#1a-b", "#1a-b");
    // "id": unchanged, CSSOM "serialize an identifier".
    try check(a, "#a", "#a");
    try check(a, "#-b", "#-b");
    try check(a, "#--3", "#--3");
    try check(a, "#---4", "#---4");
    try check(a, "#\\31 x", "#\\31 x");
}

test "blk10 a hash token round-trips with its own type flag" {
    try cases(std.testing.allocator);
}

test "blk10 hash round trip unwinds every allocation failure" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, cases, .{});
}

test "blk10 a reserialized unrestricted hash is still no id selector, an id hash still one" {
    const a = std.testing.allocator;
    inline for (.{ "#1", "#-2" }) |input| {
        const text = try serialized(a, input);
        defer a.free(text);
        try std.testing.expectError(error.InvalidSelector, selector.parse(a, text));
    }
    inline for (.{ "#--3", "#a", "#\\31 x" }) |input| {
        const text = try serialized(a, input);
        defer a.free(text);
        var list = try selector.parse(a, text);
        list.deinit();
    }
}
