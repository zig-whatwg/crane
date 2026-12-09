//! `webidl.exposure`: the Meta tables of a generated module keep only the
//! members whose function is implemented (GH #216; src/webidl/AGENTS.md,
//! "Names are the binding map"). A member is exposed if and only if its impl
//! function exists, in every build mode.
//!
//! The generated module says which functions are (`implemented`, a struct of
//! comptime bools keyed by function name); these filters take it and a table
//! in the shape every consumer already reads, and return the same rows, in
//! order, without the absent ones. What the codegen writes is pinned by
//! tests/codegen/expose1_implemented_members_test.zig, the binding's answer
//! by tests/v8/expose1_absent_member_test.zig.
const std = @import("std");
const testing = std.testing;
const exposure = @import("webidl").exposure;

const implemented = .{
    .get_present = true,
    .get_absent = false,
    .get_label = true,
    .set_label = true,
    .get_gone = false,
    .set_gone = false,
    .call_run = true,
    .call_missing = false,
    .call_static_make = true,
};

test "attributes keeps the rows whose getter is implemented, in order and as they were" {
    const kept = comptime exposure.attributes("Probe", implemented, .{
        .{ "present", "get_present", null },
        .{ "absent", "get_absent", null },
        .{ "label", "get_label", "set_label" },
        .{ "gone", "get_gone", "set_gone" },
    });
    try testing.expectEqual(2, kept.len);
    try testing.expectEqualStrings("present", kept[0][0]);
    try testing.expectEqualStrings("get_present", kept[0][1]);
    try testing.expect(@TypeOf(kept[0][2]) == @TypeOf(null));
    try testing.expectEqualStrings("label", kept[1][0]);
    const setter: ?[]const u8 = kept[1][2];
    try testing.expectEqualStrings("set_label", setter.?);
}

test "operations keeps the rows whose function is implemented, with their length" {
    const kept = comptime exposure.operations(implemented, .{
        .{ "run", "call_run", 0 },
        .{ "missing", "call_missing", 2 },
        .{ "make", "call_static_make", 1 },
    });
    try testing.expectEqual(2, kept.len);
    try testing.expectEqualStrings("run", kept[0][0]);
    try testing.expectEqualStrings("make", kept[1][0]);
    const length: c_int = kept[1][2];
    try testing.expectEqual(1, length);
}

test "an empty table, and a table with nothing implemented, are empty" {
    const empty = comptime exposure.attributes("Probe", implemented, .{});
    try testing.expectEqual(0, empty.len);
    const none = comptime exposure.operations(implemented, .{.{ "missing", "call_missing", 0 }});
    try testing.expectEqual(0, none.len);
}

test "rows keeps each row whose flag is true" {
    const kept = comptime exposure.rows(.{
        .{ true, .{ "x", "get_x" } },
        .{ false, .{ "y", "get_y" } },
        .{ true, "fixed" },
    });
    try testing.expectEqual(2, kept.len);
    try testing.expectEqualStrings("x", kept[0][0]);
    try testing.expectEqualStrings("fixed", kept[1]);
}

test "the kept table is read the way Meta's tables are: inline for, len and lookup at comptime" {
    const methods = comptime exposure.operations(implemented, .{
        .{ "run", "call_run", 0 },
        .{ "missing", "call_missing", 0 },
    });
    comptime var names: []const u8 = "";
    inline for (methods) |method| {
        names = names ++ method[0] ++ ":" ++ method[1] ++ (if (method.len >= 3) ";" else "");
    }
    try testing.expectEqualStrings("run:call_run;", names);
}

test "an overload set is exposed by its first overload" {
    try testing.expect(comptime exposure.overloadSet("Probe", "twist", .{ true, false }));
    try testing.expect(comptime exposure.overloadSet("Probe", "twist", .{ true, true }));
    try testing.expect(!comptime exposure.overloadSet("Probe", "twist", .{ false, false, false }));
    // A later overload with no first one is a compile error: the binding is
    // installed for the first overload, which forwards to the others.
    try testing.expectEqualStrings(
        "Probe.twist: a later overload is implemented but its first one, call_twist, is not - the binding is installed for the first overload, which forwards to the others",
        comptime exposure.overloadProblem("Probe", "twist", .{ false, true }).?,
    );
    try testing.expect(comptime exposure.overloadProblem("Probe", "twist", .{ true, false }) == null);
}

test "a writable attribute is implemented whole or not at all" {
    // Each is a decision - implement the other half, or delete this one too -
    // never a writable attribute made readonly in silence.
    try testing.expectEqualStrings(
        "Probe.label: a writable attribute with get_label and no set_label - implement the setter, or delete the getter too",
        comptime exposure.attributeProblem("Probe", "label", "get_label", "set_label", true, false).?,
    );
    try testing.expectEqualStrings(
        "Probe.label: a writable attribute with set_label and no get_label - implement the getter, or delete the setter too",
        comptime exposure.attributeProblem("Probe", "label", "get_label", "set_label", false, true).?,
    );
    try testing.expect(comptime exposure.attributeProblem("Probe", "label", "get_label", "set_label", true, true) == null);
    try testing.expect(comptime exposure.attributeProblem("Probe", "label", "get_label", "set_label", false, false) == null);
}
