//! Implementation for PerformanceScriptTiming interface
//!
//! Spec: https://w3c.github.io/long-animation-frames/#performancescripttiming
//!
//! An entry has no constructor: a PerformanceLongAnimationFrameTiming's
//! `scripts` getter makes one per script timing info of its frame (Long
//! Animation Frames §2.1), through `dom.performance_timeline.
//! createScriptTiming`, which this impl installs. Its times are taken then,
//! relative to its relevant global's time origin (fixed by then); its window
//! stays a link the slab's generation checks - the spec's WeakRef.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dom = @import("dom");
const performance_timeline = dom.performance_timeline;
const frame_timing = dom.frame_timing;
const PerformanceScriptTiming = interfaces.PerformanceScriptTiming;

pub const State = PerformanceScriptTiming.State;

pub const ImplError = error{
    NotImplemented,
};

/// The entry's script timing info - its attribution's strings OWNED - with
/// its times relative to this's relevant global, and its window attribution.
pub const InternalState = struct {
    allocator: std.mem.Allocator,
    info: frame_timing.ScriptTimingInfo,
    start_time: f64,
    duration: f64,
    execution_start: f64,
    window_attribution: enums.ScriptWindowAttribution,
    /// The invoker getter's string, made once (OWNED): a pure function of
    /// the timing info, which does not change.
    invoker: []u8,
};

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    performance_timeline.installScriptTimings(.{ .create = &create });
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

/// Deinitialize instance: its timing info's strings, then PerformanceEntry's
/// part.
pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        internal.info.deinit(internal.allocator);
        internal.allocator.free(internal.invoker);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
    interfaces.PerformanceEntry.deinit(instance);
    // GC layer handles slab freeing - do NOT call runtime.Instance.deinit()
}

fn attributionValue(name: []const u8) enums.ScriptWindowAttribution {
    for (enums.ScriptWindowAttribution.idl_values, 0..) |value, i| {
        if (std.mem.eql(u8, value, name)) return @fromBackingInt(@intCast(i));
    }
    return ._other_;
}

/// Long Animation Frames §2.1, the scripts getter's step 3.2: a new
/// PerformanceScriptTiming in `realm` whose timing info is `opaque_script`
/// (a dom.frame_timing.ScriptTimingInfo, copied) and whose window
/// attribution is `window_attribution`.
fn create(realm: runtime.Context, opaque_script: *const anyopaque, window_attribution: []const u8) anyerror!*runtime.Instance {
    const script: *const frame_timing.ScriptTimingInfo = @ptrCast(@alignCast(opaque_script));
    const allocator = realm.allocator;
    const instance = try init(allocator, State, &PerformanceScriptTiming.vtable, realm);
    errdefer runtime.Instance.deinit(instance);

    var info = script.*;
    info.attribution = .{
        .source_char_position = script.attribution.source_char_position,
        .source_line = script.attribution.source_line,
        .source_column = script.attribution.source_column,
    };
    errdefer info.attribution.deinit(allocator);
    inline for (.{ "invoker_name", "source_url", "source_function_name", "event_type", "event_target_element_id", "event_target_element_src_attribute" }) |field| {
        @field(info.attribution, field) = try frame_timing.Attribution.dupe(allocator, @field(script.attribution, field));
    }

    // startTime: the relative high resolution time of the start time;
    // duration: from startTime to the relative end time; executionStart: 0
    // for an execution start time of 0, else its relative time.
    const start_time = frame_timing.relativeTimeMs(realm, script.start_ns);
    const duration = @max(0.0, frame_timing.relativeTimeMs(realm, script.end_ns) - start_time);
    const execution_start = if (script.execution_start_ns == 0) 0 else frame_timing.relativeTimeMs(realm, script.execution_start_ns);

    const invoker = try invokerOf(allocator, &info);
    errdefer allocator.free(invoker);
    const internal = try allocator.create(InternalState);
    internal.* = .{
        .allocator = allocator,
        .info = info,
        .start_time = start_time,
        .duration = duration,
        .execution_start = execution_start,
        .window_attribution = attributionValue(window_attribution),
        .invoker = invoker,
    };
    instance.getState(State).own._internal = internal;
    // Its PerformanceEntry part: name and entryType "script". A script entry
    // is in no timeline's buffer: it is its frame's.
    try performance_timeline.initializeEntry(instance, start_time, .@"long-animation-frame", "script", start_time + duration);
    return instance;
}

fn stateOf(instance: *runtime.Instance) !*InternalState {
    const state = instance.stateAs(State) orelse return error.InvalidStateError;
    return state.own._internal orelse error.InvalidStateError;
}

/// Getter for startTime
pub fn get_startTime(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).start_time;
}

/// Getter for duration
pub fn get_duration(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).duration;
}

/// Getter for name: "script".
pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return runtime.DOMString.initInterned("script");
}

/// Getter for entryType: "script".
pub fn get_entryType(instance: *runtime.Instance) anyerror!runtime.DOMString {
    _ = instance;
    return runtime.DOMString.initInterned("script");
}

/// Getter for invokerType
pub fn get_invokerType(instance: *runtime.Instance) anyerror!enums.ScriptInvokerType {
    return switch ((try stateOf(instance)).info.invoker_type) {
        .classic_script => ._classic_script_,
        .module_script => ._module_script_,
        .event_listener => ._event_listener_,
        .user_callback => ._user_callback_,
        .resolve_promise => ._resolve_promise_,
        .reject_promise => ._reject_promise_,
    };
}

/// §2.2's invoker getter steps for `info`, switching on the invoker type:
/// OWNED by `allocator`.
fn invokerOf(allocator: std.mem.Allocator, info: *const frame_timing.ScriptTimingInfo) ![]u8 {
    const a = &info.attribution;
    return switch (info.invoker_type) {
        // "classic-script", "module-script": the source url.
        .classic_script, .module_script => try allocator.dupe(u8, a.source_url),
        // "event-listener": 1. targetName is the invoker name; 2. + "#" +
        // the element id when not empty, 3. otherwise + "[src=\"" + the src
        // attribute + "\"]" when not empty; 4. + ".on" + the event type.
        .event_listener => if (a.event_target_element_id.len > 0)
            try std.mem.concat(allocator, u8, &.{ a.invoker_name, "#", a.event_target_element_id, ".on", a.event_type })
        else if (a.event_target_element_src_attribute.len > 0)
            try std.mem.concat(allocator, u8, &.{ a.invoker_name, "[src=\"", a.event_target_element_src_attribute, "\"]", ".on", a.event_type })
        else
            try std.mem.concat(allocator, u8, &.{ a.invoker_name, ".on", a.event_type }),
        // "user-callback": the invoker name.
        .user_callback => try allocator.dupe(u8, a.invoker_name),
        // "resolve-promise", "reject-promise": the invoker name + "." +
        // "then" or "catch".
        .resolve_promise => try std.mem.concat(allocator, u8, &.{ a.invoker_name, ".then" }),
        .reject_promise => try std.mem.concat(allocator, u8, &.{ a.invoker_name, ".catch" }),
    };
}

/// Getter for invoker
pub fn get_invoker(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return runtime.DOMString.initInterned((try stateOf(instance)).invoker);
}

/// Getter for executionStart
pub fn get_executionStart(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).execution_start;
}

/// Getter for sourceURL
pub fn get_sourceURL(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return runtime.DOMString.initInterned((try stateOf(instance)).info.attribution.source_url);
}

/// Getter for sourceFunctionName
pub fn get_sourceFunctionName(instance: *runtime.Instance) anyerror!runtime.DOMString {
    return runtime.DOMString.initInterned((try stateOf(instance)).info.attribution.source_function_name);
}

/// Getter for sourceCharPosition
pub fn get_sourceCharPosition(instance: *runtime.Instance) anyerror!i64 {
    return (try stateOf(instance)).info.attribution.source_char_position;
}

/// Getter for sourceLine: this's timing info's source line number.
pub fn get_sourceLine(instance: *runtime.Instance) anyerror!i64 {
    return (try stateOf(instance)).info.attribution.source_line;
}

/// Getter for sourceColumn: this's timing info's source column number.
pub fn get_sourceColumn(instance: *runtime.Instance) anyerror!i64 {
    return (try stateOf(instance)).info.attribution.source_column;
}

/// Getter for pauseDuration
pub fn get_pauseDuration(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).info.pause_duration_ms;
}

/// Getter for forcedStyleAndLayoutDuration: the sum of the forced style and
/// forced layout durations.
pub fn get_forcedStyleAndLayoutDuration(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    const state = try stateOf(instance);
    return state.info.forced_style_duration_ms + state.info.forced_layout_duration_ms;
}

/// Getter for forcedStyleDuration: this's timing info's forced style
/// duration.
pub fn get_forcedStyleDuration(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).info.forced_style_duration_ms;
}

/// Getter for forcedLayoutDuration: this's timing info's forced layout
/// duration.
pub fn get_forcedLayoutDuration(instance: *runtime.Instance) anyerror!typedefs.DOMHighResTimeStamp {
    return (try stateOf(instance)).info.forced_layout_duration_ms;
}

/// Getter for window: 1. deref the timing info's window; 2. null when it is
/// gone or its associated Document is not fully active, else the window.
pub fn get_window(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const link = (try stateOf(instance)).info.window orelse return null;
    if (!frame_timing.windowFullyActive(link)) return null;
    return link.instance;
}

/// Getter for windowAttribution
pub fn get_windowAttribution(instance: *runtime.Instance) anyerror!enums.ScriptWindowAttribution {
    return (try stateOf(instance)).window_attribution;
}

/// Operation: toJSON - WebIDL's default toJSON steps over this interface's
/// attributes and its PerformanceEntry part's. `window` is no JSON type (an
/// interface with no toJSON), so it is not among them (3.7.7.1.1 "collect
/// attribute values" step 1.3), nor in the generated record.
pub fn call_toJSON(instance: *runtime.Instance) anyerror!interfaces.PerformanceScriptTiming.PerformanceScriptTimingToJSON {
    const state = try stateOf(instance);
    const data = performance_timeline.dataOf(instance) orelse return error.InvalidStateError;
    return .{
        .id = data.id,
        .name = runtime.DOMString.initInterned("script"),
        .entryType = runtime.DOMString.initInterned("script"),
        .startTime = state.start_time,
        .duration = state.duration,
        .navigationId = data.navigation_id,
        .invokerType = try get_invokerType(instance),
        .invoker = runtime.DOMString.initInterned(state.invoker),
        .executionStart = state.execution_start,
        .sourceURL = runtime.DOMString.initInterned(state.info.attribution.source_url),
        .sourceFunctionName = runtime.DOMString.initInterned(state.info.attribution.source_function_name),
        .sourceCharPosition = state.info.attribution.source_char_position,
        .sourceLine = state.info.attribution.source_line,
        .sourceColumn = state.info.attribution.source_column,
        .pauseDuration = state.info.pause_duration_ms,
        .forcedStyleAndLayoutDuration = state.info.forced_style_duration_ms + state.info.forced_layout_duration_ms,
        .forcedStyleDuration = state.info.forced_style_duration_ms,
        .forcedLayoutDuration = state.info.forced_layout_duration_ms,
        .windowAttribution = state.window_attribution,
    };
}
