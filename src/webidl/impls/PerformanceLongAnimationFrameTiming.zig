//! Implementation for PerformanceLongAnimationFrameTiming interface
//!
//! Spec: https://w3c.github.io/long-animation-frames/#performancelonganimationframetiming
//!
//! An entry has no constructor: Long Animation Frames §3.2.1 "queue a long
//! animation frame entry" makes one (dom.frame_timing) through
//! `dom.performance_timeline.createLongAnimationFrame`, which this impl
//! installs. Its getters are pure functions of its frame timing info, its
//! paint timing info and its relevant global's time origin - all fixed when
//! it is made - so they are taken then, as relative times; its scripts keep
//! their timing infos for the PerformanceScriptTiming entries its `scripts`
//! getter makes.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const engine = @import("engine");
const dom = @import("dom");
const performance_timeline = dom.performance_timeline;
const frame_timing = dom.frame_timing;
const PerformanceLongAnimationFrameTiming = interfaces.PerformanceLongAnimationFrameTiming;

pub const State = PerformanceLongAnimationFrameTiming.State;

pub const ImplError = error{
    NotImplemented,
};

/// The entry's timing info, as its getters answer it (relative times, ms),
/// and its scripts' timing infos (OWNED copies).
pub const InternalState = struct {
    allocator: std.mem.Allocator,
    start_time: f64,
    duration: f64,
    render_start: f64,
    style_and_layout_start: f64,
    style_duration: f64,
    layout_duration: f64,
    blocking_duration: f64,
    first_ui_event_timestamp: f64,
    paint_time: f64,
    presentation_time: ?f64,
    scripts: []frame_timing.ScriptTimingInfo,
};

/// The member the entry keeps its scripts array in: [SameObject], so one
/// array, made on the first read (engine.traceValue).
const scripts_slot: engine.TracedSlot = .{ .name = "scripts" };

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    performance_timeline.installLongAnimationFrames(.{ .create = &create, .paint_timing_info = &paintTimesOf });
}

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    return runtime.Instance.init(allocator, StateType, vtable, ctx);
}

/// Deinitialize instance: its scripts, the array's waiting edge (an entry
/// freed unwrapped), then PerformanceEntry's part.
pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        for (internal.scripts) |*script| script.deinit(internal.allocator);
        if (internal.scripts.len > 0) internal.allocator.free(internal.scripts);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
    engine.forgetTracedChild(instance, scripts_slot);
    interfaces.PerformanceEntry.deinit(instance);
    // GC layer handles slab freeing - do NOT call runtime.Instance.deinit()
}

/// A copy of `script` whose strings are `allocator`'s.
fn copyScript(allocator: std.mem.Allocator, script: *const frame_timing.ScriptTimingInfo) !frame_timing.ScriptTimingInfo {
    var copy = script.*;
    copy.attribution = .{
        .source_char_position = script.attribution.source_char_position,
        .source_line = script.attribution.source_line,
        .source_column = script.attribution.source_column,
    };
    errdefer copy.attribution.deinit(allocator);
    inline for (.{ "invoker_name", "source_url", "source_function_name", "event_type", "event_target_element_id", "event_target_element_src_attribute" }) |field| {
        @field(copy.attribution, field) = try frame_timing.Attribution.dupe(allocator, @field(script.attribution, field));
    }
    return copy;
}

/// Long Animation Frames §3.2.1 "queue a long animation frame entry" step 2:
/// a new PerformanceLongAnimationFrameTiming in `realm` whose timing info and
/// paint timing info are `opaque_frame`'s (a dom.frame_timing.CompletedFrame).
fn create(realm: runtime.Context, opaque_frame: *const anyopaque) anyerror!*runtime.Instance {
    const frame: *const frame_timing.CompletedFrame = @ptrCast(@alignCast(opaque_frame));
    const allocator = realm.allocator;
    const instance = try init(allocator, State, &PerformanceLongAnimationFrameTiming.vtable, realm);
    errdefer runtime.Instance.deinit(instance);

    // §2.1's getters, each given this's relevant global (`realm`'s).
    // startTime: the relative high resolution time of the start time.
    const start_time = frame_timing.relativeTimeMs(realm, frame.start_time_ns);
    // PaintTimingMixin: paintTime is the paint timing info's rendering
    // update end time (0 for a new paint timing info: no rendering update);
    // presentationTime its implementation-defined presentation time - none
    // here, Crane has no compositor (frame_timing.PaintTimingInfo).
    const paint_time = frame.paint.rendering_update_end_time;
    // duration: 1. to paintTime when it is not 0; 2. else to the relative end
    // time.
    const duration = if (paint_time != 0) paint_time - start_time else frame_timing.relativeTimeMs(realm, frame.end_time_ns) - start_time;
    // renderStart and styleAndLayoutStart: 0 for a 0 time.
    const render_start = if (frame.update_the_rendering_start_time_ns == 0) 0 else frame_timing.relativeTimeMs(realm, frame.update_the_rendering_start_time_ns);
    const style_and_layout_start = if (frame.style_and_layout_start_time_ns == 0) 0 else frame_timing.relativeTimeMs(realm, frame.style_and_layout_start_time_ns);
    // firstUIEventTimestamp: 1-2. 0 when null; 3. its relative high
    // resolution coarse time.
    const first_ui_event_timestamp: f64 = if (frame.first_ui_event_timestamp_ms) |moment| performance_timeline.relativeCoarseTime(realm, moment) orelse 0 else 0;

    const scripts = try allocator.alloc(frame_timing.ScriptTimingInfo, frame.scripts.len);
    var copied: usize = 0;
    errdefer {
        for (scripts[0..copied]) |*script| script.deinit(allocator);
        allocator.free(scripts);
    }
    for (frame.scripts, 0..) |*script, i| {
        scripts[i] = try copyScript(allocator, script);
        copied += 1;
    }

    const internal = try allocator.create(InternalState);
    internal.* = .{
        .allocator = allocator,
        .start_time = start_time,
        .duration = @max(0.0, duration),
        .render_start = render_start,
        .style_and_layout_start = style_and_layout_start,
        .style_duration = frame.style_duration_ms,
        .layout_duration = frame.layout_duration_ms,
        .blocking_duration = frame.blocking_duration_ms,
        .first_ui_event_timestamp = first_ui_event_timestamp,
        .paint_time = paint_time,
        .presentation_time = frame.paint.presentation_time,
        .scripts = scripts,
    };
    instance.getState(State).own._internal = internal;
    // Its PerformanceEntry part: name and entryType "long-animation-frame".
    try performance_timeline.initializeEntry(instance, start_time, .@"long-animation-frame", "long-animation-frame", start_time + internal.duration);
    return instance;
}

/// PaintTimingMixin's paint timing info of `entry`, when it is one of this
/// type's.
fn paintTimesOf(entry: *runtime.Instance) ?performance_timeline.PaintTimes {
    const internal = internalOf(entry) orelse return null;
    return .{ .paint_time = internal.paint_time, .presentation_time = internal.presentation_time };
}

fn internalOf(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

fn stateOf(instance: *runtime.Instance) !*InternalState {
    return internalOf(instance) orelse error.InvalidStateError;
}

/// Getter for startTime
pub fn get_startTime(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).start_time;
}

/// Getter for duration
pub fn get_duration(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).duration;
}

/// Getter for name: "long-animation-frame".
pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return runtime.DOMString.initInterned("long-animation-frame");
}

/// Getter for entryType: "long-animation-frame".
pub fn get_entryType(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return runtime.DOMString.initInterned("long-animation-frame");
}

/// Getter for renderStart
pub fn get_renderStart(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).render_start;
}

/// Getter for styleAndLayoutStart
pub fn get_styleAndLayoutStart(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).style_and_layout_start;
}

/// Getter for styleDuration: this's timing info's style duration.
pub fn get_styleDuration(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).style_duration;
}

/// Getter for layoutDuration: this's timing info's layout duration.
pub fn get_layoutDuration(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).layout_duration;
}

/// Getter for blockingDuration
pub fn get_blockingDuration(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).blocking_duration;
}

/// Getter for firstUIEventTimestamp
pub fn get_firstUIEventTimestamp(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).first_ui_event_timestamp;
}

/// Getter for scripts ([SameObject] FrozenArray<PerformanceScriptTiming>):
/// this's script entries (§2.1).
pub fn get_scripts(instance: *runtime.Instance) anyerror!runtime.JSValue {
    if (engine.tracedValue(instance, scripts_slot)) |kept| return kept.take();
    const state = try stateOf(instance);
    const realm = instance.ctx;
    // "Queue a long animation frame entry" steps 3-4 and 5's "creating a
    // frozen array from scripts" - made on the first read, with the window
    // attributions step 4.2 took when the entry was queued
    // (dom.frame_timing.ScriptTimingInfo.window_attribution).
    var values: std.ArrayListUnmanaged(runtime.JSValue) = .empty;
    defer values.deinit(state.allocator);
    var made: std.ArrayListUnmanaged(struct { instance: *runtime.Instance, generation: u64 }) = .empty;
    defer {
        // Each script entry is the array's once it is made; one the array
        // never took is ours to free.
        for (made.items) |m| m.instance.releaseIfUnwrapped(m.generation);
        made.deinit(state.allocator);
    }
    for (state.scripts) |*script| {
        // 4.2. A new PerformanceScriptTiming in the document's relevant
        // realm (this's), whose timing info is scriptInfo and whose window
        // attribution step 4.2 gave.
        const entry = try performance_timeline.createScriptTiming(realm, script, script.window_attribution.name());
        try made.append(state.allocator, .{ .instance = entry, .generation = runtime.SlabAllocator.generationOf(entry) });
        // 4.3. Append scriptEntry to scripts.
        try values.append(state.allocator, .{ .instance = entry });
    }
    // 5. The script entries: a frozen array of scripts, the same one from
    //    here on.
    const array = try engine.createFrozenArray(realm, values.items);
    defer array.release();
    try engine.traceValueChecked(instance, array.value, scripts_slot);
    const kept = engine.tracedValue(instance, scripts_slot) orelse return error.InvalidStateError;
    return kept.take();
}

/// Operation: toJSON - WebIDL's default toJSON steps over this interface's
/// attributes and its PerformanceEntry part's.
pub fn call_toJSON(instance: *runtime.Instance) anyerror!interfaces.PerformanceLongAnimationFrameTiming.PerformanceLongAnimationFrameTimingToJSON {
    const state = try stateOf(instance);
    const data = performance_timeline.dataOf(instance) orelse return error.InvalidStateError;
    return .{
        .id = data.id,
        .name = runtime.DOMString.initInterned("long-animation-frame"),
        .entryType = runtime.DOMString.initInterned("long-animation-frame"),
        .startTime = state.start_time,
        .duration = state.duration,
        .navigationId = data.navigation_id,
        .renderStart = state.render_start,
        .styleAndLayoutStart = state.style_and_layout_start,
        .styleDuration = state.style_duration,
        .layoutDuration = state.layout_duration,
        .blockingDuration = state.blocking_duration,
        .firstUIEventTimestamp = state.first_ui_event_timestamp,
        // The scripts array: a hold of its own, which the binding releases.
        .scripts = try get_scripts(instance),
        .paintTime = state.paint_time,
        .presentationTime = state.presentation_time,
    };
}
