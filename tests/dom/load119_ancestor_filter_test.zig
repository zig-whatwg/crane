//! GitHub #119 ([ruling load119-34], (iv)): which names a style rule's
//! ancestor filter hashes (dom.style.ancestor_filter): its ancestor
//! compounds' ids, classes and type names - never a sibling compound's or
//! one inside :is(), :not() or :has() - and none for a selector whose
//! ancestors are not the element's tree's alone (Blink's
//! CollectDescendantSelectorIdentifierHashes).
const std = @import("std");
const selector = @import("selector");
const dom = @import("dom");
const Hashes = dom.style.ancestor_filter.Hashes;

test "a selector's hashes are its ancestor compounds' names, never a sibling's or an argument's" {
    const allocator = std.testing.allocator;
    const cases = [_]struct { text: []const u8, len: u8 }{
        .{ .text = ".a .b", .len = 1 },
        .{ .text = "div > #x .y.z p", .len = 4 },
        .{ .text = ".s + .t", .len = 0 },
        .{ .text = ".a .s + .t", .len = 1 },
        .{ .text = ":is(.a) .b", .len = 0 },
        .{ .text = ":not(.a) .b", .len = 0 },
        .{ .text = ":host .b", .len = 0 },
        .{ .text = ".a ::slotted(.b)", .len = 0 },
        .{ .text = ".a:has(.c) .b", .len = 1 },
        .{ .text = ".b", .len = 0 },
    };
    for (cases) |case| {
        var list = try selector.parse(allocator, case.text);
        defer list.deinit();
        const hashes = Hashes.ofComplex(&list.selectors[0]);
        if (hashes.len != case.len) std.debug.print("{s}: {d} hashes, expected {d}\n", .{ case.text, hashes.len, case.len });
        try std.testing.expectEqual(case.len, hashes.len);
    }
}
