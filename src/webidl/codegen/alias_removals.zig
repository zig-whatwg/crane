//! Which [LegacyWindowAlias] names codegen leaves out.
//!
//! A legacy window alias all three browsers decline, where a newer
//! specification of the aliased name agrees with them (golden rule 2), each
//! entry with its evidence; codegen fails on an entry that matches no alias
//! of the interface it names (ir.zig `removeWindowAliases`), so a snapshot
//! that drops the alias drops its entry too.
//!
//! specs/idl is a pinned webref snapshot, never edited (specs/idl/WEBREF.md);
//! this table is the codegen means to apply golden rule 2 to one name of an
//! interface's [LegacyWindowAlias]. Keep it to aliases: it is no general
//! override.

const std = @import("std");

pub const Removal = struct {
    /// The interface whose [LegacyWindowAlias] lists the name.
    interface: []const u8,
    alias: []const u8,
    /// The browsers' evidence and the spec issue.
    reason: []const u8,
};

const svg_geometry = "Geometry Interfaces 1 aliases SVGPoint, SVGRect and SVGMatrix to DOMPoint, DOMRect and DOMMatrix " ++
    "(w3c/fxtf-drafts#163, 2017); SVG 2 reverted its side of that aliasing (w3c/svgwg#706, resolved 2019-10; " ++
    "w3c/svgwg#1143, merged 2026-06-29), and no engine ever shipped it: Gecko dom/webidl/SVGRect.webidl, " ++
    "SVGPoint.webidl and SVGMatrix.webidl, Blink core/svg/svg_rect.idl (ImplementedAs=SVGRectTearOff) and its " ++
    "siblings, WebKit Source/WebCore/svg/SVGRect.idl and its siblings each define the name as an interface of its own " ++
    "with float attributes, which specs/supplementary/svg-geometry-interfaces.idl restates. css/geometry/idlharness's " ++
    "three \"legacy window alias\" subtests fail in Chrome, Firefox and Safari (their expectation files). Removal " ++
    "proposed upstream as w3c/fxtf-drafts#623. Ruling svgtyped1-2 accepts the two subtests this takes from Crane";

pub const table = [_]Removal{
    .{ .interface = "DOMPoint", .alias = "SVGPoint", .reason = svg_geometry },
    .{ .interface = "DOMRect", .alias = "SVGRect", .reason = svg_geometry },
    .{ .interface = "DOMMatrix", .alias = "SVGMatrix", .reason = svg_geometry },
};

/// Whether `entries` removes `alias` from `interface`'s [LegacyWindowAlias].
pub fn indexOf(entries: []const Removal, interface: []const u8, alias: []const u8) ?usize {
    for (entries, 0..) |entry, i| {
        if (std.mem.eql(u8, entry.interface, interface) and std.mem.eql(u8, entry.alias, alias)) return i;
    }
    return null;
}

test "the table names each alias once, with a reason" {
    for (table, 0..) |entry, i| {
        try std.testing.expect(entry.reason.len > 0);
        for (table[i + 1 ..]) |other| {
            try std.testing.expect(!(std.mem.eql(u8, entry.interface, other.interface) and std.mem.eql(u8, entry.alias, other.alias)));
        }
    }
    try std.testing.expectEqual(@as(?usize, 2), indexOf(&table, "DOMMatrix", "SVGMatrix"));
    try std.testing.expectEqual(@as(?usize, null), indexOf(&table, "DOMMatrix", "WebKitCSSMatrix"));
    try std.testing.expectEqual(@as(?usize, null), indexOf(&table, "URL", "webkitURL"));
}
