//! Implementation for PerformanceEventTiming interface
//!
//! Spec: https://w3c.github.io/event-timing/#sec-performance-event-timing
//!
//! An entry has no constructor: Event Timing's processing model makes one
//! per considered event (§3.7 "initialize event timing", dom.event_timing)
//! through `dom.performance_timeline.createEventTiming`, which this impl
//! installs, and a copy for "first-input" (§3.9). Its Event Timing fields
//! are a `dom.event_timing.Record` the processing model writes after the
//! entry is made (processingEnd, interactionId, the duration); its
//! eventTarget (§3.8 step 6) is a WEAK reference, with the targetSelector of
//! step 7: an entry - buffered for the page's life, as first-input is - never
//! keeps its target alive. All three engines hold it weakly: Blink
//! PerformanceEventTiming's `WeakMember<Node> target_`
//! (third_party/blink/renderer/core/timing/performance_event_timing.h,
//! chromium main dd1400e7357), Gecko's `nsWeakPtr mTarget`
//! (dom/performance/PerformanceEventTiming.h, mozilla-firefox/firefox main
//! 2026-11-29), WebKit's `WeakPtr<EventTarget> m_target`
//! (Source/WebCore/page/PerformanceEventTiming.h, WebKit main 7b383b2a637d);
//! read, not copied.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const dom = @import("dom");
const performance_timeline = dom.performance_timeline;
const event_timing = dom.event_timing;
const WeakNode = dom.refcount.WeakRef(dom.NodeBase);
const PerformanceEventTiming = interfaces.PerformanceEventTiming;

pub const State = PerformanceEventTiming.State;

pub const ImplError = error{
    NotImplemented,
    OutOfMemory,
};

/// What an entry is made with (`interfaces.PerformanceEventTiming.initWith`):
/// its Event Timing fields.
pub const construction_args = .{"record"};

pub const InternalState = struct {
    record: event_timing.Record,
    /// eventTarget (§2.1), weak; null until §3.8 step 6.
    target: ?WeakNode = null,
    /// targetSelector (§3.8 step 7), OWNED by the Browser's general
    /// allocator; empty until then.
    target_selector: []u8 = &.{},
    allocator: std.mem.Allocator,
};

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    performance_timeline.installEventTimings(.{
        .create = &create,
        .record = &recordOf,
        .set_target = &setTarget,
        .copy = &copy,
    });
}

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// The entry's own construction (`construction_args`).
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    const internal = try allocator.create(InternalState);
    internal.* = .{ .record = if (@hasField(@TypeOf(args), "record")) args.record else .{ .processing_start = 0, .cancelable = false, .interaction_id = 0 }, .allocator = allocator };
    instance.getState(State).own._internal = internal;
}

/// The entry's own teardown: the selector goes (the eventTarget is weak).
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return;
    if (internal.target_selector.len > 0) internal.allocator.free(internal.target_selector);
    internal.allocator.destroy(internal);
    state.own._internal = null;
}

/// §3.7 steps 2-8: a new PerformanceEventTiming of `realm` - the event's
/// relevant realm - its PerformanceEntry part initialized (name the event's
/// type, startTime its timeStamp, the duration unset).
fn create(realm: runtime.Context, init: performance_timeline.EventTimingInit) anyerror!*runtime.Instance {
    const instance = try PerformanceEventTiming.initWith(realm.allocator, realm, .{ .record = event_timing.Record{
        .processing_start = init.processing_start,
        .cancelable = init.cancelable,
        .interaction_id = init.interaction_id,
    } });
    errdefer runtime.Instance.deinit(instance);
    try performance_timeline.initializeEntry(instance, init.start_time, init.entry_type, init.name, 0);
    return instance;
}

/// §3.9's "a copy of timingEntry" with entryType `entry_type`: the same
/// times, fields, eventTarget and targetSelector.
fn copy(entry: *runtime.Instance, entry_type: performance_timeline.EntryType) anyerror!*runtime.Instance {
    const internal = getInternal(entry) orelse return error.InvalidStateError;
    const data = performance_timeline.dataOf(entry) orelse return error.InvalidStateError;
    const realm = entry.ctx;
    const instance = try PerformanceEventTiming.initWith(realm.allocator, realm, .{ .record = internal.record });
    errdefer runtime.Instance.deinit(instance);
    try performance_timeline.initializeEntry(instance, data.start_time, entry_type, data.name, 0);
    performance_timeline.setEntryDuration(instance, internal.record.duration);
    const copied = getInternal(instance) orelse return error.InvalidStateError;
    copied.target = internal.target;
    if (internal.target_selector.len > 0) copied.target_selector = try copied.allocator.dupe(u8, internal.target_selector);
    return instance;
}

fn recordOf(entry: *runtime.Instance) ?*event_timing.Record {
    const internal = getInternal(entry) orelse return null;
    return &internal.record;
}

/// §3.8 steps 6-7: eventTarget (a weak reference to the Node) and
/// targetSelector (copied).
fn setTarget(entry: *runtime.Instance, target: *runtime.Instance, selector: []const u8) anyerror!void {
    const internal = getInternal(entry) orelse return error.InvalidStateError;
    const copied = try internal.allocator.dupe(u8, selector);
    if (internal.target_selector.len > 0) internal.allocator.free(internal.target_selector);
    internal.target_selector = copied;
    internal.target = if (dom.instance_bridge.getNodeBase(@ptrCast(target))) |base| WeakNode.of(base) else null;
}

fn internalOf(instance: *runtime.Instance) !*InternalState {
    return getInternal(instance) orelse error.InvalidStateError;
}

/// Getter for processingStart
pub fn get_processingStart(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try internalOf(instance)).record.processing_start;
}

/// Getter for processingEnd
pub fn get_processingEnd(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try internalOf(instance)).record.processing_end;
}

/// Getter for cancelable
pub fn get_cancelable(instance: *runtime.Instance) anyerror!bool {
    return (try internalOf(instance)).record.cancelable;
}

/// Getter for target (§2.1): 1. null unless eventTarget is exposed for
/// paint timing given null; 2. eventTarget.
pub fn get_target(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = try internalOf(instance);
    const weak = internal.target orelse return null;
    // A target gone since (the weak reference's generation moved on) is
    // null, as Blink's cleared WeakMember is.
    const base = weak.get(null) orelse return null;
    const target = base.instance();
    if (!event_timing.exposedForPaintTiming(target)) return null;
    return target;
}

/// Getter for targetSelector
pub fn get_targetSelector(instance: *runtime.Instance) anyerror!runtime.DOMString {
    // The entry's own string, which the binding copies into script.
    return runtime.DOMString.initInterned((try internalOf(instance)).target_selector);
}

/// Getter for interactionId
pub fn get_interactionId(instance: *runtime.Instance) anyerror!u64 {
    return (try internalOf(instance)).record.interaction_id;
}

/// Operation: toJSON - WebIDL's default toJSON steps: PerformanceEntry's
/// attributes, then this interface's JSON-typed ones (target, a Node with
/// no toJSON, is not one: WebIDL 3.7.7.1.1 step 1.3).
pub fn call_toJSON(instance: *runtime.Instance) anyerror!interfaces.PerformanceEventTiming.PerformanceEventTimingToJSON {
    const internal = try internalOf(instance);
    const data = performance_timeline.dataOf(instance) orelse return error.InvalidStateError;
    return .{
        .id = data.id,
        .name = runtime.DOMString.initInterned(data.name),
        .entryType = runtime.DOMString.initInterned(data.entry_type.name()),
        .startTime = data.start_time,
        .duration = data.duration(),
        .navigationId = data.navigation_id,
        .processingStart = internal.record.processing_start,
        .processingEnd = internal.record.processing_end,
        .cancelable = internal.record.cancelable,
        .targetSelector = runtime.DOMString.initInterned(internal.target_selector),
        .interactionId = internal.record.interaction_id,
    };
}
