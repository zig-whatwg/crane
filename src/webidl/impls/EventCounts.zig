//! Event Timing: `interface EventCounts { readonly maplike<DOMString, unsigned long long>; }`.
//!
//! A Window's eventCounts (Event Timing 3.2) as `performance.eventCounts`
//! returns it ([SameObject], 2.3): dom.event_timing keeps the counts and
//! makes this object at its first read (`create`, which this impl installs
//! in dom.performance_timeline), with an entry for each event type it
//! counts, and sets an entry each time a count goes up (`set`). Script reads
//! the map only (readonly maplike).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const webidl = @import("webidl");
const performance_timeline = @import("dom").performance_timeline;

pub const State = interfaces.EventCounts.State;

pub const InternalState = struct {
    entries: webidl.maplike.MapEntries([]const u8, u64),
};

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    performance_timeline.installEventCounts(.{ .create = &create, .set = &set });
}

/// A new EventCounts in `realm` whose map is `names[i]` -> `counts[i]`, in
/// that order (Event Timing 3.2: "initialized to a map containing 0s for all
/// event types that the user agent supports").
fn create(realm: runtime.Context, names: []const []const u8, counts: []const u64) anyerror!*runtime.Instance {
    const instance = try interfaces.EventCounts.init(realm.allocator, realm);
    errdefer runtime.Instance.deinit(instance);
    const entries = maplikeEntries(instance) orelse return error.InvalidStateError;
    for (names, counts) |name, count| try entries.set(name, count);
    return instance;
}

/// map[name] = value: a key keeps its place (Infra "set").
fn set(instance: *runtime.Instance, name: []const u8, value: u64) void {
    const entries = maplikeEntries(instance) orelse return;
    entries.set(name, value) catch {};
}

pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = args;
    const internal = try allocator.create(InternalState);
    internal.* = .{ .entries = .init(allocator) };
    instance.getState(StateType).own._internal = internal;
}

pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return;
    state.own._internal = null;
    const allocator = internal.entries.allocator;
    internal.entries.deinit();
    allocator.destroy(internal);
}

pub fn maplikeEntries(instance: *runtime.Instance) ?*webidl.maplike.MapEntries([]const u8, u64) {
    const state = instance.stateAs(State) orelse return null;
    const internal = state.own._internal orelse return null;
    return &internal.entries;
}
