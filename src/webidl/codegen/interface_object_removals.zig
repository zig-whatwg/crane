//! Which interface objects codegen leaves off which globals.
//!
//! THE TABLE IS EMPTY by the user's ruling of 2026-12-09 ("restore"): the
//! 150 interfaces lane exposure1 listed here on 2026-12-03 (285fdd40f, #30)
//! have their interface objects back on every global their [Exposed] names.
//! An entry may be added ONLY with the user's explicit approval for that
//! interface.
//!
//! The mechanism stays. An entry leaves the interface exposed in WebIDL's
//! sense - its members work on any instance another member hands out - but
//! the global has no property for its interface object, which is the shape
//! of [LegacyNoInterfaceObject] (WebIDL 3.4.5), given per global. Codegen
//! writes `Meta.no_interface_object_in` for each listed interface
//! (writer.zig), the bindings subtract those globals from the globals its
//! interface object goes on (src/runtime/engines/v8/interface_bindings.zig
//! `interfaceObjectExposure`), and codegen stops on a stale entry: one that
//! names a global the interface's [Exposed] does not cover, or an interface
//! that is [LegacyNoInterfaceObject] already (ir.zig
//! `checkInterfaceObjectRemovals`). [LegacyNoInterfaceObject] itself is the
//! WebIDL spec, honoured without an entry here.
//!
//! specs/idl is a pinned webref snapshot, never edited (specs/idl/WEBREF.md);
//! this table is the codegen means to change an interface's exposure, the
//! way include_removals.zig is for an `includes` line and alias_removals.zig
//! for a [LegacyWindowAlias] name. An entry names the user's approval (its
//! date) and the browsers' evidence in `reason`.

const std = @import("std");

pub const Removal = struct {
    /// The interface whose interface object is left off.
    interface: []const u8,
    /// The globals it is left off, by their [Exposed] names (Window,
    /// DedicatedWorker, SharedWorker, ServiceWorker ...); null for every
    /// global the interface is exposed in, worklets included.
    globals: ?[]const []const u8,
    /// The user's approval (its date) and the browsers' evidence.
    reason: []const u8,
};

/// Empty: the user's ruling of 2026-12-09. Add an entry only with the
/// user's explicit approval for that interface.
pub const table = [_]Removal{};

/// The entry for `interface` in `entries`, if any.
pub fn find(entries: []const Removal, interface: []const u8) ?Removal {
    for (entries) |entry| {
        if (std.mem.eql(u8, entry.interface, interface)) return entry;
    }
    return null;
}

/// Whether [Exposed] identifier `exposed` covers global `global`: the same
/// name, `*` (every global), or Worker / Worklet for each of their kinds.
fn covers(exposed: []const u8, global: []const u8) bool {
    if (std.mem.eql(u8, exposed, "*") or std.mem.eql(u8, exposed, global)) return true;
    const workers = [_][]const u8{ "DedicatedWorker", "SharedWorker", "ServiceWorker" };
    const worklets = [_][]const u8{ "PaintWorklet", "LayoutWorklet", "AnimationWorklet", "AudioWorklet" };
    const kinds: []const []const u8 = if (std.mem.eql(u8, exposed, "Worker")) &workers else if (std.mem.eql(u8, exposed, "Worklet")) &worklets else return false;
    for (kinds) |kind| if (std.mem.eql(u8, kind, global)) return true;
    return false;
}

/// What makes `entry` stale for an interface whose [Exposed] names
/// `exposed` (and which is [LegacyNoInterfaceObject] when `no_interface_object`),
/// or null when it is not.
pub fn problem(entry: Removal, exposed: []const []const u8, no_interface_object: bool) ?[]const u8 {
    if (no_interface_object) return "the interface is [LegacyNoInterfaceObject] already";
    if (exposed.len == 0) return "the interface has no [Exposed]";
    const globals = entry.globals orelse return null;
    if (globals.len == 0) return "the entry names no global (null means every global)";
    for (globals) |global| {
        var covered = false;
        for (exposed) |name| {
            if (covers(name, global)) covered = true;
        }
        if (!covered) return "the interface is not exposed in a global the entry names";
    }
    return null;
}

test "the table is empty: the user's ruling of 2026-12-09 restored every interface object it left off" {
    try std.testing.expectEqual(@as(usize, 0), table.len);
    try std.testing.expect(find(&table, "CSSRGB") == null);
    try std.testing.expect(find(&table, "MathMLAnchorElement") == null);
}

test "a table's entries name each interface once, each with a reason" {
    const entries = [_]Removal{
        .{ .interface = "USB", .globals = &.{ "SharedWorker", "ServiceWorker" }, .reason = "test" },
        .{ .interface = "CSSRGB", .globals = null, .reason = "test" },
    };
    for (entries, 0..) |entry, i| {
        try std.testing.expect(entry.reason.len > 0);
        for (entries[i + 1 ..]) |other| try std.testing.expect(!std.mem.eql(u8, entry.interface, other.interface));
    }
    try std.testing.expect(find(&entries, "CSSRGB") != null);
    try std.testing.expect(find(&entries, "Exposure1Kept") == null);
}

test "Worker covers each worker kind, Worklet each worklet, * every global" {
    try std.testing.expect(covers("Worker", "SharedWorker"));
    try std.testing.expect(!covers("Worker", "Window"));
    try std.testing.expect(covers("Worklet", "PaintWorklet"));
    try std.testing.expect(covers("*", "ServiceWorker"));
    try std.testing.expect(!covers("DedicatedWorker", "SharedWorker"));
}
