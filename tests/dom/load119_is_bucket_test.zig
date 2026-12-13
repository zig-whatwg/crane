//! GitHub #119 ([rulings load119-38, load119-39] (iv-c)): a style rule
//! whose subject compound has no ID, class, attribute or type selector of
//! its own, but a top-level :is() or :where() whose every argument's
//! subject compound names one same key, is filed under that key, not with
//! the universal rules every element meets. nytimes.com's 311
//! `:is(.X_transparent:active, .X_transparent.active)` rules were 1.24M of
//! the 1.62M candidates of each whole-document walk on its saved copy
//! (wpt-results/lanes/load119/ivc-prediction).
//!
//! The design is the narrow case of Gecko's disjoint buckets (Stylo,
//! servo/components/style/selector_map.rs, find_bucket and
//! specific_bucket_for: a multi-argument :is()/:where() inserts the rule in
//! each argument's bucket, skipping a bucket equal to the last): when every
//! argument shares one key the rule lands in exactly one bucket, so no
//! element meets it twice. Blink buckets a single-argument :is()/:where()
//! only (rule_set.cc, ExtractBucketingValues: IsSingleComplexSelector).
//! Both read for the design; no code taken.
const std = @import("std");
const testing = std.testing;
const dom = @import("dom");
const Contents = dom.style.sheet.Contents;
const ElementKeys = dom.style.sheet.ElementKeys;

fn parse(text: []const u8) !*Contents {
    return Contents.parse(testing.allocator, text, .{});
}

fn has(map: anytype, key: []const u8, index: u32) bool {
    const list = map.get(key) orelse return false;
    return std.mem.indexOfScalar(u32, list.items, index) != null;
}

fn universalHas(contents: *const Contents, index: u32) bool {
    return std.mem.indexOfScalar(u32, contents.buckets.universal.items, index) != null;
}

test "an :is() or :where() whose arguments all name one key files its rule under that key" {
    const contents = try parse(
        \\:is(.x:active, .x.active) { color: red }
        \\:where(#a.b, #a:hover) { color: red }
        \\:is(div.a, div:hover) { color: red }
        \\:is([data-k="1"], [data-k="2"]) { color: red }
        \\:is(.p .x, .q > .x) { color: red }
        \\:is(:is(.x.a), .x:hover) { color: red }
        \\:link:is(.x, .x.y) { color: red }
    );
    defer contents.destroy();
    const b = &contents.buckets;
    try testing.expect(has(&b.class, "x", 0));
    try testing.expect(has(&b.id, "a", 1));
    try testing.expect(has(&b.tag, "div", 2));
    try testing.expect(has(&b.attribute, "data-k", 3));
    // Complex arguments: their subject compounds share the class.
    try testing.expect(has(&b.class, "x", 4));
    // A nested :is() gives its own shared key.
    try testing.expect(has(&b.class, "x", 5));
    // The key wins over the :link bucket: an element meets the rule only
    // with class x.
    try testing.expect(has(&b.class, "x", 6));
    try testing.expectEqual(@as(usize, 0), b.universal.items.len);
    try testing.expectEqual(@as(usize, 0), b.link.items.len);
}

test "an :is() with an argument that names no shared key keeps the universal bucket" {
    const contents = try parse(
        \\:is(.x, .y) { color: red }
        \\:is(.X, .x) { color: red }
        \\:is(.x, :hover) { color: red }
        \\:is(:focus, .a) { color: red }
        \\:not(.x) { color: red }
        \\:has(.x) { color: red }
        \\:is() { color: red }
    );
    defer contents.destroy();
    const b = &contents.buckets;
    // Class names compare case-sensitively in no-quirks mode: .X and .x
    // share nothing.
    for ([_]u32{ 0, 1, 2, 3, 4, 5, 6 }) |index| {
        if (!universalHas(contents, index)) std.debug.print("rule {d} is not universal\n", .{index});
        try testing.expect(universalHas(contents, index));
    }
    try testing.expect(b.class.get("x") == null);
}

test "a forgiving :is() argument that failed to parse does not keep its rule universal" {
    // Selectors 4 forgiving list: an argument that does not parse is
    // dropped, and matches nothing; the others still share .x.
    const contents = try parse(
        \\:is(.x:hover, :no-such-pseudo-class, .x.on) { color: red }
    );
    defer contents.destroy();
    try testing.expect(has(&contents.buckets.class, "x", 0));
    try testing.expect(!universalHas(contents, 0));
}

test "a nested rule's & is its parent's :is(), whose shared key files the rule" {
    // CSS Nesting 1: & is resolved to :is(<parent>) before rules are filed
    // (selector/nesting.zig), so `.card { &:hover {} }` is
    // `:is(.card):hover`, and `.a, .b { & .x {} }` keeps .x's own key.
    const contents = try parse(
        \\.card, .card.wide { color: red; &:hover { color: blue } }
    );
    defer contents.destroy();
    const b = &contents.buckets;
    var nested: ?u32 = null;
    for (contents.rules.items, 0..) |rule, i| {
        if (rule.complex.compound.simple_selectors.len != 0 and rule.complex.compound.simple_selectors[0] == .PseudoClass) nested = @intCast(i);
    }
    const index = nested orelse return error.NoNestedRule;
    try testing.expect(has(&b.class, "card", index));
    try testing.expect(!universalHas(contents, index));
}

test "a ::before rule whose :is() arguments share a key is filed with the generated rules of that key" {
    const contents = try parse(
        \\:is(.x, .x.y)::before { content: "x" }
    );
    defer contents.destroy();
    try testing.expect(has(&contents.buckets.generated.class, "x", 0));
    try testing.expectEqual(@as(usize, 0), contents.buckets.generated.universal.items.len);
}

test "an element meets an :is()-keyed rule only when it carries the key, and every quirks-mode class rule" {
    const contents = try parse(
        \\:is(.x:active, .x.active) { color: red }
        \\* { color: blue }
    );
    defer contents.destroy();
    var out: std.ArrayList(u32) = .empty;
    defer out.deinit(testing.allocator);
    const without: ElementKeys = .{ .id = "", .class_name = "y", .local_name_lower = "div", .attribute_names = &.{} };
    try contents.collectCandidates(without, null, false, &out, testing.allocator);
    try testing.expectEqualSlices(u32, &.{1}, out.items);
    out.clearRetainingCapacity();
    const with: ElementKeys = .{ .id = "", .class_name = "y x", .local_name_lower = "div", .attribute_names = &.{} };
    try contents.collectCandidates(with, null, false, &out, testing.allocator);
    try testing.expect(std.mem.indexOfScalar(u32, out.items, 0) != null);
    // Quirks mode: class names match ASCII case-insensitively, so every
    // class rule is a candidate.
    out.clearRetainingCapacity();
    const quirky: ElementKeys = .{ .id = "", .class_name = "X", .local_name_lower = "div", .attribute_names = &.{} };
    try contents.collectCandidates(quirky, null, true, &out, testing.allocator);
    try testing.expect(std.mem.indexOfScalar(u32, out.items, 0) != null);
}
