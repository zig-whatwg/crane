//! The user agent style sheet: HTML's chapter 15 "Rendering" CSS
//! (html.css) followed by SVG 2 §6.8's user agent rules as the browsers
//! apply them (svg.css), its presentational hints (html-hints.css, entering the
//! cascade at the author presentational hint origin with zero specificity,
//! Cascade 5 6.5) and its quirks-mode rules (html-quirks.css).
//!
//! Parsed once, when the process starts (crane.Process, ruling Q2), into
//! rule sets every Browser and thread reads and nothing writes - Stylo
//! shares its UA cascade data across documents the same way
//! (UA_CASCADE_DATA_CACHE, style/stylist.rs). A value a declaration of it
//! holds as text is made immortal (uncounted), so threads copying it into
//! computed styles never touch a count. Freed when the process ends.
//!
//! Left out of HTML's CSS, stated: the ISO-8859-8 bidi-override block (it
//! depends on the document's encoding) and 15.7.4's examples. The select
//! element's base-appearance blocks (15.5.16) are written as Blink and WebKit
//! write them, with the UA-only -internal-auto-base() (css.substitution) and
//! :-internal-list-box (selector parser), which this sheet's `.user_agent`
//! parse alone accepts; their calc-size() min sizes are left out until
//! Crane parses calc-size().
//! A fourth sheet, fullscreen.css: Fullscreen 5.2's user-agent rules, which
//! the style engine matches only while a document has a fullscreen element
//! (as Blink's EnsureDefaultStyleSheetForFullscreen and WebKit add theirs on
//! demand), after html.css and before html-quirks.css.
//! Changed, stated in html.css: the link colors are LinkText, VisitedText and
//! ActiveText rather than their light hex values, as in all three browsers
//! (an anchor's color follows the element color scheme; whatwg/html#12761).
//!
//! Spec: https://html.spec.whatwg.org/multipage/rendering.html#the-css-user-agent-style-sheet-and-presentational-hints

const std = @import("std");
const css = @import("css");
const sheet = @import("sheet.zig");
const style_rules = @import("rules.zig");

const Contents = sheet.Contents;

pub const html_css = @embedFile("html.css");
/// SVG 2 §6.8's user agent style sheet, as the browsers apply it (svg.css
/// says which rules and why).
pub const svg_css = @embedFile("svg.css");
pub const hints_css = @embedFile("html-hints.css");
pub const quirks_css = @embedFile("html-quirks.css");
pub const fullscreen_css = @embedFile("fullscreen.css");

pub const Sheets = struct {
    rules: *Contents,
    hints: *Contents,
    quirks: *Contents,
    /// Fullscreen 5.2's rules (fullscreen.css), matched only for a document
    /// that has a fullscreen element.
    fullscreen: *Contents,
};

/// The process's allocator for the UA sheets (malloc: thread-safe).
// direct-allocator: process-wide UA stylesheet built once at crane.Process.init before any Browser exists
const allocator = std.heap.c_allocator;

// process-wide: the UA style sheet's rule sets, built once at process start (crane.Process.init) before any Browser exists and never written after; every Browser and thread only reads them, and their text values are immortal
var built: ?Sheets = null;

/// Parse the UA sheets (Process.init). Idempotent.
pub fn build() void {
    if (built != null) return;
    built = buildWith(allocator) catch null;
}

/// Free them (Process.deinit).
pub fn release() void {
    const s = built orelse return;
    destroySheets(s);
    built = null;
}

/// The UA sheets; null before the process started.
pub fn get() ?*const Sheets {
    if (built) |*s| return s;
    return null;
}

pub fn buildWith(a: std.mem.Allocator) std.mem.Allocator.Error!Sheets {
    const rules = try parseRules(a);
    errdefer destroyContents(rules);
    const hints = try Contents.parse(a, hints_css, .{ .user_agent = true });
    errdefer destroyContents(hints);
    const quirks = try Contents.parse(a, quirks_css, .{});
    errdefer destroyContents(quirks);
    const fullscreen = try Contents.parse(a, fullscreen_css, .{ .user_agent = true });
    errdefer destroyContents(fullscreen);
    for ([_]*Contents{ rules, hints, quirks, fullscreen }) |c| makeImmortal(c);
    return .{ .rules = rules, .hints = hints, .quirks = quirks, .fullscreen = fullscreen };
}

/// The UA rules: html.css, then SVG 2's svg.css, as one rule set in that
/// order of appearance (Blink and WebKit add their svg.css after html.css).
/// Each text is a sheet of its own for its @namespace rules - a sheet's
/// namespace prefixes and default namespace are its own (CSS Namespaces 3
/// §2) - so each is parsed alone and the two rule lists are compiled as one.
fn parseRules(a: std.mem.Allocator) std.mem.Allocator.Error!*Contents {
    var tree: std.ArrayList(*sheet.Rule) = .empty;
    var tree_owned = true;
    defer if (tree_owned) {
        for (tree.items) |r| r.unref();
        tree.deinit(a);
    };
    for ([_][]const u8{ html_css, svg_css }) |text| {
        var part: std.ArrayList(*sheet.Rule) = .empty;
        defer {
            for (part.items) |r| r.unref();
            part.deinit(a);
        }
        try style_rules.parseSheet(.{ .parse = .{ .allocator = a, .user_agent = true } }, text, &part, null);
        try tree.ensureUnusedCapacity(a, part.items.len);
        // The tree takes each rule's reference; `part` keeps none.
        tree.appendSliceAssumeCapacity(part.items);
        part.clearRetainingCapacity();
    }
    const contents = try Contents.compile(a, tree.items);
    contents.owned_tree = tree;
    tree_owned = false;
    return contents;
}

pub fn destroySheets(s: Sheets) void {
    destroyContents(s.rules);
    destroyContents(s.hints);
    destroyContents(s.quirks);
    destroyContents(s.fullscreen);
}

/// Every text value is uncounted from now on; `destroyContents` frees them.
fn makeImmortal(c: *Contents) void {
    for (c.style_rules.items) |rule| {
        // Contents.style_rules contains declaration-bearing rules. Skip a
        // future unknown kind instead of dereferencing its absent block.
        const block = rule.block() orelse {
            std.debug.assert(false);
            continue;
        };
        var it = block.typed();
        while (it.next()) |d| switch (d.value) {
            // An -internal-auto-base() declaration's parsed arguments too
            // (css.pending_values.Pending.AutoBase; its last unref frees them).
            .value => |v| if (v == .pending) v.pending.makeImmortal() else if (v.sharedText()) |t| t.makeImmortal(),
            .css_wide => {},
        };
    }
}

fn destroyContents(c: *Contents) void {
    // An immortal text value is not freed by its block's release: free each
    // one once - a shorthand shares one value among its longhands - and
    // leave the declarations holding none.
    var seen: std.AutoHashMapUnmanaged(*css.style_values.SharedText, void) = .empty;
    defer seen.deinit(allocator);
    for (c.style_rules.items) |rule| {
        // Contents.style_rules contains declaration-bearing rules. Skip a
        // future unknown kind instead of dereferencing its absent block.
        const block = rule.block() orelse {
            std.debug.assert(false);
            continue;
        };
        for (block.entries.items) |*e| switch (e.*) {
            .typed => |*d| switch (d.value) {
                .value => |v| if (v.sharedText()) |t| {
                    d.value = .{ .value = css.style_values.Value.kw(.none) };
                    const slot = seen.getOrPut(allocator, t) catch continue;
                    if (!slot.found_existing) t.destroyImmortal();
                },
                .css_wide => {},
            },
            .unparsed, .custom => {},
        };
    }
    c.destroy();
}

test "the UA sheets parse with HTML namespace constraints on every selector" {
    const s = try buildWith(std.testing.allocator);
    defer destroySheets(s);
    // Namespaces are resolved per selector, not through a whole-sheet flag.
    for ([_]*Contents{ s.rules, s.hints, s.quirks, s.fullscreen }) |contents| {
        try std.testing.expect(!contents.html_only);
        for (contents.rules.items) |rule| {
            var constrained = false;
            for (rule.complex.compound.simple_selectors) |simple| {
                if (simple == .NamespaceURI) {
                    // HTML's rules are HTML's; Fullscreen 5.2's also name an
                    // SVG svg and a MathML math (html.css says why).
                    const uri = simple.NamespaceURI.uri;
                    try std.testing.expect(std.mem.eql(u8, uri, "http://www.w3.org/1999/xhtml") or
                        std.mem.eql(u8, uri, "http://www.w3.org/2000/svg") or
                        std.mem.eql(u8, uri, "http://www.w3.org/1998/Math/MathML"));
                    constrained = true;
                }
            }
            try std.testing.expect(constrained);
        }
    }
    try std.testing.expect(s.rules.rules.items.len > 100);
    try std.testing.expect(s.rules.buckets.tag.get("div") != null);
    try std.testing.expect(s.rules.buckets.attribute.get("hidden") != null);
    try std.testing.expect(s.quirks.rules.items.len > 0);
}

// RED first (ci1-svg-presentation.html, lane conf3): the UA rules had no SVG
// rules, so a nested svg element computed overflow visible.
test "the UA rules hold SVG 2's user agent rules, in the SVG namespace" {
    const s = try buildWith(std.testing.allocator);
    defer destroySheets(s);
    const svg_ns = "http://www.w3.org/2000/svg";
    // svg:not(:root), symbol, image, marker, pattern, foreignObject and
    // text are filed by their SVG element names (keys lowercased).
    for ([_][]const u8{ "svg", "symbol", "image", "marker", "pattern", "foreignobject", "text", "tspan", "textpath" }) |name| {
        const list = s.rules.buckets.tag.get(name) orelse return error.TestExpectedEqual;
        var in_svg = false;
        for (list.items) |index| {
            for (s.rules.rules.items[index].complex.compound.simple_selectors) |simple| {
                if (simple == .NamespaceURI and std.mem.eql(u8, simple.NamespaceURI.uri, svg_ns)) in_svg = true;
            }
        }
        try std.testing.expect(in_svg);
    }
}

// RED first: before nesting, the declaration run after the child is lost.
test "nested UA declaration blocks immortalize and free their shared text once" {
    const a = std.testing.allocator;
    const contents = try Contents.parse(a, "article { color-scheme: light; & .child { color-scheme: dark; } color-scheme: light dark; }", .{});
    defer destroyContents(contents);
    // destroyContents expects the same immortal ownership policy even if
    // one of the following assertions fails.
    makeImmortal(contents);
    try std.testing.expectEqual(@as(usize, 3), contents.style_rules.items.len);
    const nested = contents.style_rules.items[2];
    try std.testing.expectEqualStrings("nested_declarations", @tagName(nested.kind()));
    var iterator = nested.block().?.typed();
    var checked = false;
    while (iterator.next()) |declaration| switch (declaration.value) {
        .value => |value| if (value.sharedText()) |text| {
            try std.testing.expectEqual(std.math.maxInt(u32), text.refs);
            try std.testing.expectEqualStrings("light dark", text.bytes);
            checked = true;
        },
        .css_wide => {},
    };
    try std.testing.expect(checked);
}
