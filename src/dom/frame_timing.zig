//! HTML 8.1.7.3 steps 20 and 21: Long Animation Frames "record rendering time"
//! and Paint Timing "mark paint timing".
//!
//! Spec: https://w3c.github.io/long-animation-frames/#record-rendering-time
//! Spec: https://w3c.github.io/paint-timing/#mark-paint-timing
//!
//! Both steps share per-Browser lazy state (`State` on `BrowserScope`) and are
//! strictly read-only when no frame timing info is active (zero allocations and
//! zero clock reads on idle frames).
//!
//! Sub-steps that require a renderer (`needs-renderer`) or unexposed WebIDL:
//! - Paint Timing §5.3.2 steps 3–6 and 10.1–10.4 (`paintedImages`,
//!   `paintedTextNodes`, `first-paint`, `first-contentful-paint`, Largest
//!   Contentful Paint, Element Timing): require a renderer to compute paintable
//!   bounding rects (`getBoundingClientRect()` clipped to the scrolling area,
//!   Paint Timing §2), non-default background paint, and font block period for
//!   painted text. Per the integrator's ruling of 2026-11-18
//!   (`tools/wpt_gate_exemptions.txt`, `performance-timeline/getEntriesByName-sort.html`),
//!   `"paint"` stays out of `PerformanceObserver.supportedEntryTypes` and
//!   `PerformancePaintTiming` stays a stub until a renderer reports painted
//!   content.
//! - Long Animation Frames (`TODO(loaf)`): `recordRenderingTime` (step 20) and
//!   its handoff to `markPaintTiming` (step 21 steps 8–9, 10.5, 11) implement
//!   the full rendering-time algorithm without layout/geometry; full LoAF
//!   exposure to script awaits event-loop task/script entry-point capture and
//!   enabling `PerformanceLongAnimationFrameTiming` / `PerformanceScriptTiming`
//!   in V8 bindings and `PerformanceObserver.supportedEntryTypes`.

const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const platform = @import("platform");
const engine = @import("engine");
const same_object = @import("same_object.zig");
const navigable_container = @import("navigable_container.zig");
const document_activity = @import("document_activity.zig");
const document_origin = @import("document_origin.zig");
const origin_record = @import("origin_record.zig");
const global_settings = @import("global_settings.zig");
const performance_timeline = @import("performance_timeline.zig");
const update_the_rendering = @import("update_the_rendering.zig");
const agent_hosts = @import("agent_hosts.zig");

const Instance = runtime.Instance;

/// Long Animation Frames §2: threshold above which a frame is a long animation
/// frame (50 milliseconds).
pub const long_frame_threshold_ms: f64 = 50.0;

/// Paint Timing §3.1: `paint timing info` struct.
pub const PaintTimingInfo = struct {
    /// Rendering update end time (DOMHighResTimeStamp, ms).
    rendering_update_end_time: f64 = 0,
    /// Implementation-defined presentation time, or null when unsupported.
    /// Crane has no display compositor, so this is always null (Paint Timing
    /// §5.3.2 step 11).
    presentation_time: ?f64 = null,

    /// Paint Timing §3.1 "default paint timestamp".
    pub fn defaultPaintTimestamp(self: PaintTimingInfo) f64 {
        return self.presentation_time orelse self.rendering_update_end_time;
    }
};

/// Long Animation Frames §3.1: one style or layout period recorded outside
/// script execution.
pub const StyleOrLayoutKind = enum { style, layout };

pub const StyleAndLayoutPeriod = struct {
    kind: StyleOrLayoutKind,
    /// Coarsened timestamps in milliseconds.
    start_time_ms: f64,
    end_time_ms: f64,
};

/// Long Animation Frames §2.2: ScriptInvokerType.
pub const InvokerType = enum {
    classic_script,
    module_script,
    event_listener,
    user_callback,
    resolve_promise,
    reject_promise,

    /// The IDL enumeration value.
    pub fn name(self: InvokerType) []const u8 {
        return switch (self) {
            .classic_script => "classic-script",
            .module_script => "module-script",
            .event_listener => "event-listener",
            .user_callback => "user-callback",
            .resolve_promise => "resolve-promise",
            .reject_promise => "reject-promise",
        };
    }
};

/// Long Animation Frames §3.1: an item of a frame timing info's "style and
/// layout stack" - the style recalculations, layouts and scripts in
/// progress, innermost on top.
pub const StackItem = enum { style, layout, script };

/// The items of a script timing info that say where its script came from
/// (Long Animation Frames §3.1: invoker name, source url, source function
/// name, event type, event target element id and src attribute, source
/// character position, line and column). Strings OWNED by the frame's
/// allocator; the empty string and -1 are the spec's initial values.
pub const Attribution = struct {
    invoker_name: []const u8 = "",
    source_url: []const u8 = "",
    source_function_name: []const u8 = "",
    event_type: []const u8 = "",
    event_target_element_id: []const u8 = "",
    event_target_element_src_attribute: []const u8 = "",
    source_char_position: i64 = -1,
    source_line: i64 = -1,
    source_column: i64 = -1,

    pub fn deinit(self: *Attribution, allocator: Allocator) void {
        inline for (.{ "invoker_name", "source_url", "source_function_name", "event_type", "event_target_element_id", "event_target_element_src_attribute" }) |field| {
            const text = @field(self, field);
            if (text.len > 0) allocator.free(text);
        }
        self.* = .{};
    }

    /// A copy of `text` for one of the string items: "" stays unallocated.
    pub fn dupe(allocator: Allocator, text: []const u8) Allocator.Error![]const u8 {
        if (text.len == 0) return "";
        return allocator.dupe(u8, text);
    }
};

/// Long Animation Frames §3.1: "script timing info", as a frame keeps it.
/// Times are unsafe monotonic ns (0: the spec's initial 0); durations ms.
pub const ScriptTimingInfo = struct {
    invoker_type: InvokerType,
    start_ns: i64,
    end_ns: i64 = 0,
    execution_start_ns: i64,
    pause_duration_ms: f64 = 0,
    forced_style_duration_ms: f64 = 0,
    forced_layout_duration_ms: f64 = 0,
    /// "window": a WeakRef to the Window of the entry point's settings
    /// object - a link the slab's generation checks.
    window: ?same_object.Link = null,
    attribution: Attribution = .{},
    /// The window attribution "queue a long animation frame entry" step 4.2
    /// gave the script's entry, against the entry's relevant global: taken
    /// when the entry is queued.
    window_attribution: WindowAttribution = .other,

    pub fn deinit(self: *ScriptTimingInfo, allocator: Allocator) void {
        self.attribution.deinit(allocator);
    }
};

/// What an entry point was given for its "steps" (Long Animation Frames
/// §3.2.2), kept raw: the attribution they compute - nodeName, id, src, a
/// callback's source location - is taken only for a script that ends up
/// listed (over 5 ms), when it finishes, or when the entry point's
/// invocation returns with it still pending (`script_timing.leave`).
/// BORROWED for that invocation, which every one of these has: the host
/// makes the call itself. (A user callback reaches the host through the
/// engine's hook, which has no end: its attribution is taken at once, and
/// nothing of it is kept here.) Blink allocates a ScriptTimingInfo only for
/// a long script and names it in Did()
/// (third_party/blink/renderer/core/frame/animation_frame_timing_monitor.cc).
pub const Inputs = union(enum) {
    /// The attribution is taken already.
    none,
    /// A promise resolver: the promise's "invoker name when created" and the
    /// rest when created are their defaults (the integrator's ruling R1).
    promise,
    /// "Set source url for script block" given the script's exposed source
    /// URL (null for none) and its muted errors.
    script_block: struct { url: ?[]const u8, muted: bool },
    /// "Record timing info for user callback": the callback type's
    /// identifier (static) and F - taken as the entry point is made
    /// (`script_timing.createScriptEntryPoint`), never kept.
    callback: struct { identifier: []const u8, function: runtime.JSValue, realm: runtime.Context },
    /// "Record timing info for timer handler": repeat, and the handler when
    /// it is a Function.
    timer: struct { repeat: bool, function: ?runtime.JSValue, realm: runtime.Context },
    /// "Record timing info for event listener": the event, its
    /// currentTarget, and the listener's callback.
    event_listener: struct { event: *Instance, target: *Instance, callback: runtime.JSValue, realm: runtime.Context },
};

/// A frame timing info's "pending script": its script timing info, and the
/// inputs its attribution is taken from.
pub const PendingScript = struct {
    info: ScriptTimingInfo,
    inputs: Inputs,
    /// Bumped per pending script of the root: what a `script_timing.Entered`
    /// names, so a leave finds its own entry point's script and no later one.
    serial: u32 = 0,

    fn release(self: *PendingScript, allocator: Allocator) void {
        self.info.deinit(allocator);
    }
};

/// Long Animation Frames §3.1: `frame timing info` struct.
pub const FrameTimingInfo = struct {
    /// Unsafe monotonic timestamps (ns).
    start_time_ns: i64 = 0,
    current_task_start_time_ns: i64 = 0,
    /// A task's time is being recorded: "record task start time" set its
    /// current task start time and "record task end time" has not yet
    /// appended its duration. An input task begun inside such a task is
    /// that task's time already (script_timing.beginInputTask).
    task_open: bool = false,
    update_the_rendering_start_time_ns: i64 = 0,
    style_and_layout_start_time_ns: i64 = 0,
    end_time_ns: i64 = 0,
    /// Accumulated style and layout durations within the rendering update (ms).
    style_duration_ms: f64 = 0,
    layout_duration_ms: f64 = 0,
    cross_origin_isolated: bool = false,
    periods: std.ArrayListUnmanaged(StyleAndLayoutPeriod) = .empty,
    /// LoAF §3.1 "task durations", appended by "record task end time": each
    /// task's start and end, unsafe monotonic ns. The duration between their
    /// relative high resolution times (§3.2.1 steps 4-6) is a pure function
    /// of the two moments and the global's time origin, so it is taken when
    /// a reader needs it (`taskDurationMs`) - not per task, where nothing
    /// reads it.
    task_durations: std.ArrayListUnmanaged(TaskSpan) = .empty,
    /// "First ui event timestamp": a moment on the monotonic clock, ms (the
    /// event's settings' time origin plus its timeStamp); null for none.
    first_ui_event_timestamp_ms: ?f64 = null,
    /// "Style and layout stack".
    style_and_layout_stack: std.ArrayListUnmanaged(StackItem) = .empty,
    /// "Style and layout stack change time", kept unsafe (ns) and coarsened
    /// where a duration is taken from it: coarsening floors onto a fixed
    /// grid (hr_time/coarsen.zig), so the coarsened times are the spec's.
    style_and_layout_stack_change_ns: i64 = 0,
    /// "Scripts": the script timing infos over 5 ms, in the order they ended.
    scripts: std.ArrayListUnmanaged(ScriptTimingInfo) = .empty,
    /// "Pending script".
    pending_script: ?PendingScript = null,
    /// "Script initiated".
    script_initiated: bool = false,
    /// The root's rendering update is running (the rendering task's start
    /// to "mark paint timing"): Blink's State::kRenderingFrame
    /// (animation_frame_timing_monitor.cc), the phase in which a promise
    /// resolver opens no script entry point (dom.script_timing).
    in_rendering_update: bool = false,

    pub const TaskSpan = struct { start_ns: i64, end_ns: i64 };

    pub fn deinit(self: *FrameTimingInfo, allocator: Allocator) void {
        self.periods.deinit(allocator);
        self.task_durations.deinit(allocator);
        self.style_and_layout_stack.deinit(allocator);
        self.clearScripts(allocator);
        self.scripts.deinit(allocator);
    }

    /// The scripts and pending script freed; the lists keep their capacity.
    pub fn clearScripts(self: *FrameTimingInfo, allocator: Allocator) void {
        for (self.scripts.items) |*script| script.deinit(allocator);
        self.scripts.clearRetainingCapacity();
        if (self.pending_script) |*pending| pending.release(allocator);
        self.pending_script = null;
    }

    /// §3.2.1 steps 4-6 for task `i`: the duration between the relative high
    /// resolution times of its start and end, given `realm`'s global.
    pub fn taskDurationMs(self: *const FrameTimingInfo, realm: runtime.Context, i: usize) f64 {
        const span = self.task_durations.items[i];
        return @max(0.0, relativeMs(realm, span.end_ns) - relativeMs(realm, span.start_ns));
    }
};

/// Snapshot of a completed long animation frame handed out by step 20 (for
/// non-paint-timing-eligible documents) or step 21 (for paint-timing-eligible
/// documents). Retains no pointers into mutable lists.
pub const CompletedFrame = struct {
    document: same_object.Link,
    start_time_ns: i64,
    update_the_rendering_start_time_ns: i64,
    style_and_layout_start_time_ns: i64,
    end_time_ns: i64,
    style_duration_ms: f64,
    layout_duration_ms: f64,
    paint: PaintTimingInfo,
    /// The frame's "first ui event timestamp" (a monotonic moment, ms).
    first_ui_event_timestamp_ms: ?f64 = null,
    /// The blockingDuration getter's result for the document's global
    /// (Long Animation Frames §2.1), taken when the frame was queued: a pure
    /// function of the frame, its paint timing info and the global's time
    /// origin, which do not change after.
    blocking_duration_ms: f64 = 0,
    /// The frame's scripts, OWNED by the record (the frame's allocator).
    scripts: []ScriptTimingInfo = &.{},

    pub fn deinit(self: *CompletedFrame, allocator: Allocator) void {
        for (self.scripts) |*script| script.deinit(allocator);
        if (self.scripts.len > 0) allocator.free(self.scripts);
        self.scripts = &.{};
    }
};

/// A root's frame timing slot. The root's "current frame timing info" is
/// `info` while `live`, null otherwise: the slot outlives a frame, so a root
/// whose frames each end with their task (§3.2.1 step 8: a timer batch with
/// no rendering update coming) reuses one entry and its lists' capacity
/// rather than allocating and freeing them per task (lane loop1's cost pair:
/// timers.set-timeout-batch read 1.21x instructions with an entry per frame).
/// Blink keeps one AnimationFrameTimingMonitor per local root frame the same
/// way (third_party/blink/renderer/core/timing/animation_frame_timing_monitor.h).
const ActiveEntry = struct {
    root: same_object.Link,
    info: FrameTimingInfo,
    live: bool,
    /// root's relevant settings object's cross-origin isolated capability
    /// (§3.2.1 record task start time step 4), read once when the slot is
    /// made: a settings object's capability is fixed when it is created.
    cross_origin_isolated: bool,

    /// §3.2.1 record task start time step 4: a new frame timing info whose
    /// start time is `start_ns`. The lists keep their capacity.
    fn begin(self: *ActiveEntry, allocator: Allocator, start_ns: i64) void {
        var periods = self.info.periods;
        var task_durations = self.info.task_durations;
        var stack = self.info.style_and_layout_stack;
        periods.clearRetainingCapacity();
        task_durations.clearRetainingCapacity();
        stack.clearRetainingCapacity();
        // What a frame that ended unreported kept (its scripts, a pending
        // script the frame's end dropped) goes now.
        self.info.clearScripts(allocator);
        const scripts = self.info.scripts;
        self.info = .{
            .start_time_ns = start_ns,
            .current_task_start_time_ns = start_ns,
            .cross_origin_isolated = self.cross_origin_isolated,
            .periods = periods,
            .task_durations = task_durations,
            .style_and_layout_stack = stack,
            .scripts = scripts,
        };
        self.live = true;
    }
};

/// Per-Browser supplement holding active `current frame timing info` per
/// nearest same-origin root document and completed frame records. Created
/// lazily only when `recordTaskStartTime` is called.
pub const State = struct {
    allocator: Allocator,
    active: std.ArrayListUnmanaged(ActiveEntry) = .empty,
    /// Completed frames recorded by steps 20/21. Bounded so native/host
    /// recording cannot grow unbounded before LoAF PerformanceTimeline
    /// integration consumes it.
    completed: std.ArrayListUnmanaged(CompletedFrame) = .empty,
    /// The last pending script's serial (`nextScriptSerial`).
    script_serial: u32 = 0,
    /// The Browser's clock - its event loop's (update_the_rendering.
    /// loopClock), which its window realms' HR-Time reads - taken when the
    /// first frame timing info is made (`takeClock`). Every Long Animation
    /// Frames moment is on it: "the unsafe shared current time" is the
    /// relevant global's, and its relative times are made against a time
    /// origin on that clock (GH #573: the process clock was read instead,
    /// so on the testing platform's virtual clock an entry mixed two
    /// clocks and a frame was long only in real time). On darwin and linux
    /// it is the process clock.
    clock: platform.BrowserClock = .real,
    clock_taken: bool = false,

    const max_completed: usize = 64;

    pub fn init(allocator: Allocator) State {
        return .{ .allocator = allocator };
    }

    /// The Browser's clock, from `realm`'s event loop, once.
    fn takeClock(self: *State, realm: runtime.Context) void {
        if (self.clock_taken) return;
        self.clock = update_the_rendering.loopClock(realm);
        self.clock_taken = true;
    }

    /// The unsafe shared current time on the Browser's clock (ns).
    pub fn nowNs(self: *const State) i64 {
        return @intCast(self.clock.monotonicNow().ns);
    }

    pub fn deinit(self: *State) void {
        for (self.active.items) |*entry| entry.info.deinit(self.allocator);
        self.active.deinit(self.allocator);
        for (self.completed.items) |*frame| frame.deinit(self.allocator);
        self.completed.deinit(self.allocator);
    }

    /// The index of root's slot, live or not.
    fn findSlotIndex(self: *const State, root: *Instance) ?usize {
        const gen = runtime.SlabAllocator.generationOf(root);
        for (self.active.items, 0..) |entry, i| {
            if (entry.root.instance == root and entry.root.generation == gen) return i;
        }
        return null;
    }

    /// The index of root's slot when root's current frame timing info is
    /// non-null.
    fn findActiveIndex(self: *const State, root: *Instance) ?usize {
        const i = self.findSlotIndex(root) orelse return null;
        return if (self.active.items[i].live) i else null;
    }

    /// Set the slot's root's current frame timing info to null; the slot and
    /// its lists' capacity stay for the root's next frame.
    fn endFrame(self: *State, idx: usize) void {
        self.active.items[idx].live = false;
    }

    fn pruneDead(self: *State) void {
        var i: usize = 0;
        while (i < self.active.items.len) {
            if (!self.active.items[i].root.isLive()) {
                var removed = self.active.orderedRemove(i);
                removed.info.deinit(self.allocator);
            } else i += 1;
        }
    }

    fn pushCompleted(self: *State, entry: CompletedFrame) void {
        if (self.completed.items.len >= max_completed) {
            var oldest = self.completed.orderedRemove(0);
            oldest.deinit(self.allocator);
        }
        var kept = entry;
        self.completed.append(self.allocator, kept) catch kept.deinit(self.allocator);
    }
};

/// Long Animation Frames §3.2.1: "nearest same-origin root" for `document`.
/// Walks ancestor navigables from outermost down, returning the first ancestor
/// active document that is same-origin and shares `document`'s relevant agent,
/// or `document` itself if none matches.
pub fn nearestSameOriginRoot(document: *Instance) *Instance {
    // 1. Collect ancestor documents from innermost to outermost.
    var ancestors: [64]*Instance = undefined;
    var count: usize = 0;
    var current = document;
    while (count < ancestors.len) {
        const window = (interfaces.Document.get_defaultView(current) catch null) orelse break;
        const container = navigable_container.of(window) orelse break;
        const parent_doc = (interfaces.Node.get_ownerDocument(container) catch null) orelse break;
        if (parent_doc == current) break;
        ancestors[count] = parent_doc;
        count += 1;
        current = parent_doc;
    }
    // 2. Check outermost ancestor first (top-down order matches HTML's
    //    "ancestor navigables" ordering).
    var i = count;
    while (i > 0) {
        i -= 1;
        const ancestor = ancestors[i];
        if (ancestor.ctx.agent != document.ctx.agent) continue;
        if (documentsSameOrigin(ancestor, document)) return ancestor;
    }
    // 3. Return document.
    return document;
}

fn documentsSameOrigin(a: *Instance, b: *Instance) bool {
    if (a == b) return true;
    const a_rec = (document_origin.shareable(a) catch null) orelse return false;
    const b_rec = (document_origin.shareable(b) catch null) orelse return false;
    return origin_record.sameOrigin(
        .{ .serialized = a_rec.serialized orelse "null", .record = a_rec },
        .{ .serialized = b_rec.serialized orelse "null", .record = b_rec },
    );
}

/// Paint Timing §2: whether `document`'s browsing context is paint-timing
/// eligible. A top-level browsing context is eligible; nested browsing
/// contexts are not configured to report paint timing in Crane.
pub fn isPaintTimingEligible(document: *Instance) bool {
    const window = (interfaces.Document.get_defaultView(document) catch null) orelse return false;
    return navigable_container.of(window) == null;
}

/// Long Animation Frames §3.2.1: "record task start time" given
/// `unsafe_task_start_ns` (monotonic ns) and `document`.
pub fn recordTaskStartTime(document: *Instance, unsafe_task_start_ns: i64) void {
    _ = recordTaskStartTimeFound(document, unsafe_task_start_ns);
}

/// `recordTaskStartTime`, and then `document`'s relevant frame timing info -
/// the root's slot it set - or null when it returned at step 1 or 3: what
/// `relevantFrameTimingInfo(document)` would answer next, without a second
/// root lookup (dom.script_timing's start recording task time if needed and
/// create script entry point, steps 4-5).
pub fn recordTaskStartTimeFound(document: *Instance, unsafe_task_start_ns: i64) ?Relevant {
    // 1. If document is not fully active or visibilityState is "hidden", return.
    if (!isVisibleAndFullyActive(document)) return null;
    // 2. Let root be document's nearest same-origin root.
    const root = nearestSameOriginRoot(document);
    // 3. If root is not fully active or visibilityState is "hidden", return.
    if (root != document and !isVisibleAndFullyActive(root)) return null;

    const scope = runtime.BrowserScope.ofInstance(root);
    const state = scope.table(.frame_timing, State) catch return null;
    state.takeClock(root.ctx);
    state.pruneDead();

    // 4. If root's current frame timing info is null, set it to a new frame
    //    timing info whose start time is unsafeTaskStartTime (and whose
    //    cross-origin isolated capability is root's settings object's).
    const idx = state.findSlotIndex(root) orelse blk: {
        const cross_origin_isolated = coi: {
            const window = (interfaces.Document.get_defaultView(root) catch null) orelse break :coi false;
            const settings = global_settings.of(window) orelse break :coi false;
            break :coi settings.cross_origin_isolated(window);
        };
        state.active.append(state.allocator, .{
            .root = same_object.Link.to(root),
            .info = .{},
            .live = false,
            .cross_origin_isolated = cross_origin_isolated,
        }) catch return null;
        break :blk state.active.items.len - 1;
    };
    const entry = &state.active.items[idx];
    if (!entry.live) entry.begin(state.allocator, unsafe_task_start_ns);
    // 5. Set its current task start time to unsafeTaskStartTime.
    entry.info.current_task_start_time_ns = unsafe_task_start_ns;
    entry.info.task_open = true;
    return .{ .state = state, .index = idx, .root = root };
}

/// Long Animation Frames §3.2.1 "record task end time" given
/// `unsafe_task_end_ns` and `document` - HTML 8.1.7.3 step 4.4, for a task
/// whose document is `document`. `rendering_expected`: the user agent
/// believes updating the rendering of `document`'s node navigable would have
/// a visible effect - a frame is armed or its rendering task queued (the
/// window event loop knows: src/browser/event_loop.zig `frameArmed`); with
/// none, the frame ends with the task (step 7). Read-only when no frame
/// timing info is active.
pub fn recordTaskEndTime(document: *Instance, unsafe_task_end_ns: i64, rendering_expected: bool) void {
    const state = runtime.BrowserScope.ofInstance(document).existingTable(.frame_timing, State) orelse return;
    if (state.active.items.len == 0) return;
    // 1-2. Let timingInfo be document's relevant frame timing info (its
    // nearest same-origin root's current one); if null, return.
    const root = nearestSameOriginRoot(document);
    const idx = state.findActiveIndex(root) orelse return;
    const info = &state.active.items[idx].info;
    // 3-6. The task's duration between the relative high resolution times of
    // its start and end given document's relevant global: kept as the two
    // moments, measured when read (FrameTimingInfo.taskDurationMs).
    info.task_durations.append(state.allocator, .{ .start_ns = info.current_task_start_time_ns, .end_ns = unsafe_task_end_ns }) catch {};
    info.task_open = false;
    // 7. Set timingInfo's script initiated to false.
    info.script_initiated = false;
    // 8. No visible effect from updating the rendering: the frame ends here.
    if (rendering_expected) return;
    // 8.1-8.2. Root's current frame timing info is set to null; its end time
    // is unsafeTaskEndTime.
    info.end_time_ns = unsafe_task_end_ns;
    state.endFrame(idx);
    // 8.3-8.4. The frame is long when the duration between the relative high
    // resolution times of its start and safeTaskEndTime is 50 ms or more.
    // Coarsening floors each moment onto a grid of 125 us at most
    // (src/hr_time/coarsen.zig DEFAULT_RESOLUTION_NS), so a raw span under
    // 49 ms cannot reach 50 ms coarsened: the relative times are taken only
    // near or over the threshold.
    const raw_ms = @as(f64, @floatFromInt(unsafe_task_end_ns - info.start_time_ns)) / std.time.ns_per_ms;
    if (raw_ms < long_frame_threshold_ms - 1.0) return;
    const frame_duration_ms = relativeMs(document.ctx, unsafe_task_end_ns) - relativeMs(document.ctx, info.start_time_ns);
    if (frame_duration_ms >= long_frame_threshold_ms) queueLongAnimationFrameEntry(state, document, info, .{});
}

/// The Document a window event loop task names: HTML 8.1.7.1's task
/// document, which Crane's tasks give as the Document itself or, for a global
/// task, its Window (runtime.EventLoopTask.document) - null when it is
/// neither, or gone.
pub fn documentOfTask(task_document: *anyopaque, generation: u64) ?*Instance {
    const instance: *Instance = @ptrCast(@alignCast(task_document));
    if (runtime.SlabAllocator.generationOf(instance) != generation) return null;
    if (std.mem.eql(u8, instance.vtable.name, "Window")) return interfaces.Window.get_document(instance) catch null;
    if (instance.implements(interfaces.Document.State)) return instance;
    return null;
}

/// Append a style or layout period (with coarsened ms timestamps) to `document`'s
/// relevant frame timing info, if active. Read-only when inactive.
pub fn recordStyleOrLayoutPeriod(document: *Instance, kind: StyleOrLayoutKind, start_time_ms: f64, end_time_ms: f64) void {
    const state = runtime.BrowserScope.ofInstance(document).existingTable(.frame_timing, State) orelse return;
    const root = nearestSameOriginRoot(document);
    const idx = state.findActiveIndex(root) orelse return;
    state.active.items[idx].info.periods.append(state.allocator, .{
        .kind = kind,
        .start_time_ms = start_time_ms,
        .end_time_ms = end_time_ms,
    }) catch {};
}

/// Clear `document`'s current frame timing info (e.g. when visibility becomes
/// hidden or document ceases to be fully active — LoAF §3.2.1). Read-only when
/// inactive.
pub fn clearCurrentFrameTimingInfo(document: *Instance) void {
    const state = runtime.BrowserScope.ofInstance(document).existingTable(.frame_timing, State) orelse return;
    const idx = state.findActiveIndex(document) orelse return;
    state.endFrame(idx);
}

/// Read-only: whether `document` currently has an active frame timing info.
pub fn hasActiveFrameTimingInfo(document: *Instance) bool {
    const state = runtime.BrowserScope.ofInstance(document).existingTable(.frame_timing, State) orelse return false;
    return state.findActiveIndex(document) != null;
}

/// Read-only: `document`'s relevant frame timing info's script initiated,
/// or null when it has none.
pub fn scriptInitiated(document: *Instance) ?bool {
    const found = relevantFrameTimingInfo(document) orelse return null;
    return found.info().script_initiated;
}

/// Test only: set `document`'s relevant frame timing info's script
/// initiated, as an entry point that started its pseudo-task does.
pub fn setScriptInitiatedForTest(document: *Instance, value: bool) void {
    const found = relevantFrameTimingInfo(document) orelse return;
    found.info().script_initiated = value;
}

/// Read-only: the completed frames recorded on `document`'s BrowserScope -
/// in a test build only (queueLongAnimationFrameEntry keeps none otherwise).
pub fn completedFrames(document: *Instance) []const CompletedFrame {
    const state = runtime.BrowserScope.ofInstance(document).existingTable(.frame_timing, State) orelse return &.{};
    return state.completed.items;
}

/// HTML 8.1.7.3 step 20: Long Animation Frames §3.2.1 "record rendering time"
/// given `document` and `frame.style_and_layout_start_ns` (step 15's
/// `unsafeStyleAndLayoutStartTime`).
/// Read-only when no frame timing info is active (0 allocations, 0 clock reads).
pub fn recordRenderingTime(document: *Instance, frame: update_the_rendering.Frame) void {
    const state = runtime.BrowserScope.ofInstance(document).existingTable(.frame_timing, State) orelse return;
    if (state.active.items.len == 0) return;

    // 1. Let root be document's nearest same-origin root.
    const root = nearestSameOriginRoot(document);
    // 2-3. Let timingInfo be root's current frame timing info; if null, return.
    const idx = state.findActiveIndex(root) orelse return;
    const info = &state.active.items[idx].info;

    // 4. Assert: timingInfo's style and layout stack is empty (no style/layout
    //    or script is in progress at step 20).

    // 5-6. Compute frameDuration between relative high resolution time of
    //      timingInfo.start_time and current high resolution time.
    const now_ns = state.nowNs();
    const start_ms = relativeMs(root.ctx, info.start_time_ns);
    const now_ms = relativeMs(root.ctx, now_ns);
    const frame_duration_ms = now_ms - start_ms;

    // 7. If frameDuration is less than 50 milliseconds, set root's current
    //    frame timing info to null and return.
    if (frame_duration_ms < long_frame_threshold_ms) {
        state.endFrame(idx);
        return;
    }

    // 8. Set timingInfo's update the rendering start time to its current task start time.
    info.update_the_rendering_start_time_ns = info.current_task_start_time_ns;
    // 9. Set timingInfo's style and layout start time to unsafeStyleAndLayoutStart.
    info.style_and_layout_start_time_ns = frame.style_and_layout_start_ns;

    // 10. Coarsened styleAndLayoutStart (ms).
    const style_and_layout_start_ms = relativeMs(root.ctx, frame.style_and_layout_start_ns);

    // 11. Accumulate style and layout periods that started at or after
    //     styleAndLayoutStart into style_duration_ms / layout_duration_ms.
    for (info.periods.items) |period| {
        if (period.start_time_ms < style_and_layout_start_ms) continue;
        const duration = @max(0.0, period.end_time_ms - period.start_time_ms);
        switch (period.kind) {
            .style => info.style_duration_ms += duration,
            .layout => info.layout_duration_ms += duration,
        }
    }
    // 12. Empty timingInfo's style and layout periods.
    info.periods.clearRetainingCapacity();

    // 13. If root's browsing context is not paint-timing eligible:
    //     13.1 Set root's current frame timing info to null.
    //     13.2 Set timingInfo's end time to unsafe shared current time.
    //     13.3 Queue a long animation frame entry given root, timingInfo, and
    //          a new (zero) paint timing info.
    if (!isPaintTimingEligible(root)) {
        state.endFrame(idx);
        info.end_time_ns = now_ns;
        queueLongAnimationFrameEntry(state, root, info, .{});
    }
    // Otherwise root is paint-timing eligible: leave current frame timing info
    // on root so step 21 ("mark paint timing") completes and queues it with
    // paintTimingInfo.
}

/// HTML 8.1.7.3 step 21: Paint Timing §5.3.2 "mark paint timing" for `document`.
/// Read-only when no frame timing info is active (0 allocations, 0 clock reads).
pub fn markPaintTiming(document: *Instance, frame: update_the_rendering.Frame) void {
    _ = frame;
    // Step 1: If document's browsing context is not paint-timing eligible, return.
    if (!isPaintTimingEligible(document)) return;

    // Steps 3–6 and 10.1–10.4 (paintedImages, paintedTextNodes, first-paint,
    // first-contentful-paint, report largest contentful paint, report element
    // timing): needs-renderer. Crane paints no boxes/pixels and keeps "paint"
    // out of PerformanceObserver.supportedEntryTypes (integrator ruling
    // 2026-11-18, tools/wpt_gate_exemptions.txt).

    // Steps 8–9: Let frameTimingInfo be document's current frame timing info;
    // set document's current frame timing info to null.
    const state = runtime.BrowserScope.ofInstance(document).existingTable(.frame_timing, State) orelse return;
    const idx = state.findActiveIndex(document) orelse return;
    state.endFrame(idx);
    const info = &state.active.items[idx].info;

    // Step 2: Let paintTimingInfo be a new paint timing info whose rendering
    // update end time is the current high resolution time given document's
    // relevant global object (and presentation_time = null).
    const now_ns = state.nowNs();
    const paint_timing_info: PaintTimingInfo = .{
        .rendering_update_end_time = relativeMs(document.ctx, now_ns),
        .presentation_time = null,
    };

    // Step 11: Crane does not support implementation-defined presentation
    // times, so flushPaintTimings runs synchronously now.
    // Step 10.5: Since frameTimingInfo is not null, queue a long animation
    // frame entry given document, frameTimingInfo, and paintTimingInfo.
    queueLongAnimationFrameEntry(state, document, info, paint_timing_info);
}

/// Long Animation Frames §3.2.1 "queue a long animation frame entry": the
/// frame's PerformanceLongAnimationFrameTiming on `document`'s performance
/// timeline (queueTimelineEntry), each script's window attribution taken now.
fn queueLongAnimationFrameEntry(state: *State, document: *Instance, info: *FrameTimingInfo, paint: PaintTimingInfo) void {
    // A frame of a killed agent is never queued (GH #543, [ruling idle2-14]).
    // Its host ended its pages (BrowserHost.endPages) or its script reached
    // its memory limit, so no script of the agent ever runs again
    // (engine.killAgent) and no reader of its timeline exists. Its script
    // was ended with no checkpoint after it - a killed agent's checkpoint
    // never reaches the host steps, so "finish the pending script" (HTML
    // "perform a microtask checkpoint" step 8) never ran - and "script" can
    // still be on the style and layout stack, where step 1's assertion
    // would stop the process. Engine lifetime, not a behaviour a page can
    // observe: no spec departure. What the frame kept goes with the slot's
    // next frame or its document (ActiveEntry.begin, FrameTimingInfo.deinit).
    if (agentKilled(document)) return;
    // 1. Assert: timingInfo's style and layout stack is empty - no style
    //    recalculation, layout or script is in progress. It holds by the
    //    order of the callers: a frame ends at a task's end, after the task's
    //    microtask checkpoint finished its pending script (event_loop.zig
    //    runTask: the task, `after` - the checkpoint - then record task end
    //    time), at a pseudo-task's end, after "finish the pending script"
    //    popped its script (dom.script_timing), at an input task's end, after
    //    its listeners' checkpoints (dom.script_timing.endInputTask), or at
    //    the rendering update's
    //    steps 20-21, after the checkpoint that follows the animation frame
    //    callbacks and the style step's matched end (browser/rendering.zig).
    if (std.debug.runtime_safety and info.style_and_layout_stack.items.len != 0) leftOnStackPanic(info);
    // The frame's scripts go with its record (the list starts empty for the
    // root's next frame).
    const scripts: []ScriptTimingInfo = info.scripts.toOwnedSlice(state.allocator) catch blk: {
        for (info.scripts.items) |*script| script.deinit(state.allocator);
        info.scripts.clearRetainingCapacity();
        break :blk @constCast(@as([]const ScriptTimingInfo, &.{}));
    };
    // 2. Let entryWindow be document's relevant global object.
    // 3-4. For each scriptInfo of timingInfo's scripts: 1. scriptWindow is
    //      its window, dereferenced; 2. its entry's window attribution is
    //      the first matching statement's (the entries themselves are made
    //      when script first reads `scripts`: each is a pure function of its
    //      script timing info and this attribution).
    if (performance_timeline.globalOf(document.ctx)) |entry_window| {
        for (scripts) |*script| script.window_attribution = windowAttribution(entry_window, script.window);
    }
    const frame: CompletedFrame = .{
        .document = same_object.Link.to(document),
        .start_time_ns = info.start_time_ns,
        .update_the_rendering_start_time_ns = info.update_the_rendering_start_time_ns,
        .style_and_layout_start_time_ns = info.style_and_layout_start_time_ns,
        .end_time_ns = info.end_time_ns,
        .style_duration_ms = info.style_duration_ms,
        .layout_duration_ms = info.layout_duration_ms,
        .paint = paint,
        .first_ui_event_timestamp_ms = info.first_ui_event_timestamp_ms,
        .blocking_duration_ms = blockingDurationMs(document.ctx, info, paint),
        .scripts = scripts,
    };
    // 2. Queue a new PerformanceLongAnimationFrameTiming in document's
    //    relevant realm, whose timing info is timingInfo and whose paint
    //    timing info is paintTimingInfo (the entry copies what it reads).
    queueTimelineEntry(document, &frame);
    // The entry holds its own copy; the record is kept only where tests read
    // it (completedFrames) - a production build holds no second copy of a
    // frame's scripts (the cost pair's page.observers row).
    if (builtin.is_test) {
        state.pushCompleted(frame);
    } else {
        var dropped = frame;
        dropped.deinit(state.allocator);
    }
}

/// Whether `document`'s agent is killed for good (html AgentHost.killed, set
/// by its host's kill and by the memory limit). Read only when a long frame
/// is about to be queued, never per task.
fn agentKilled(document: *Instance) bool {
    const host = agent_hosts.of(document.ctx) orelse return false;
    return host.killed.load(.acquire);
}

/// "Queue a long animation frame entry" step 1's assertion failed: a script,
/// style recalculation or layout that began in this frame never ended. The
/// panic says how many items were left and of which kinds, and the pending
/// script's invoker type - never page content - so a crash report names the
/// kind of entry point that leaked. A bare assert's "reached unreachable code"
/// shared one panic block with every safety check of the function, and the
/// nightly's report could not say which had failed (queue 269; the
/// distinct-site helper is queue 273).
noinline fn leftOnStackPanic(info: *const FrameTimingInfo) noreturn {
    var buffer: [80]u8 = undefined;
    var kinds = std.Io.Writer.fixed(&buffer);
    for (info.style_and_layout_stack.items, 0..) |item, i| {
        if (i == 8) {
            kinds.writeAll(",...") catch {};
            break;
        }
        kinds.print("{s}{t}", .{ if (i == 0) "" else ",", item }) catch break;
    }
    const pending: []const u8 = if (info.pending_script) |p| p.info.invoker_type.name() else "none";
    std.debug.panic("Long Animation Frames: queue a long animation frame entry found {d} item(s) left on the frame's style and layout stack ({s}); pending script: {s}", .{ info.style_and_layout_stack.items.len, kinds.buffered(), pending });
}

/// "Queue a PerformanceEntry" (Performance Timeline 5.1) a new long
/// animation frame entry of `frame` on `document`'s relevant global's
/// timeline. Nothing for a global with no Performance, or before the entry
/// type's owner installed its constructor (an engine-less test).
fn queueTimelineEntry(document: *Instance, frame: *const CompletedFrame) void {
    const realm = document.ctx;
    if (!realm.hasEngine()) return;
    const timeline = performance_timeline.timelineOf(realm) orelse return;
    const entry = performance_timeline.createLongAnimationFrame(realm, frame) catch return;
    const generation = runtime.SlabAllocator.generationOf(entry);
    // An entry no buffer and no observer kept is the caller's to free.
    defer entry.releaseIfUnwrapped(generation);
    performance_timeline.queueEntry(timeline, entry) catch {};
}

/// Long Animation Frames §2.1, the blockingDuration getter, for a frame
/// whose entry's relevant global is `realm`'s.
fn blockingDurationMs(realm: runtime.Context, info: *const FrameTimingInfo, paint: PaintTimingInfo) f64 {
    // 1. sortedTaskDurations: only its first (longest) item is changed
    //    below, and the sum of steps 3-5 does not depend on the order, so
    //    the longest is found rather than the list sorted.
    var longest: ?usize = null;
    for (0..info.task_durations.items.len) |i| {
        if (longest == null or info.taskDurationMs(realm, i) > info.taskDurationMs(realm, longest.?)) longest = i;
    }
    // 2. If the update the rendering start time is not zero: 1. renderEndTime
    //    is paintTime when not 0, else the relative end time; 2. renderDuration
    //    the duration from renderStart; 3. appended if there is no task,
    //    4. else added to the longest.
    var render_ms: f64 = 0;
    const rendered = info.update_the_rendering_start_time_ns != 0;
    if (rendered) {
        const render_end = if (paint.rendering_update_end_time != 0) paint.rendering_update_end_time else relativeMs(realm, info.end_time_ns);
        render_ms = @max(0.0, render_end - relativeMs(realm, info.update_the_rendering_start_time_ns));
    }
    // 3-5. The sum of each duration over 50, less 50.
    var total: f64 = 0;
    if (rendered and longest == null and render_ms > long_frame_threshold_ms) total += render_ms - long_frame_threshold_ms;
    for (0..info.task_durations.items.len) |i| {
        var duration = info.taskDurationMs(realm, i);
        if (rendered and longest == i) duration += render_ms;
        if (duration > long_frame_threshold_ms) total += duration - long_frame_threshold_ms;
    }
    return total;
}

/// A root's slot, as `relevantFrameTimingInfo` finds it: valid until the
/// state's slot list changes (a new root's first task, a dead root pruned) -
/// never kept across script.
pub const Relevant = struct {
    state: *State,
    index: usize,
    root: *Instance,

    pub fn info(self: Relevant) *FrameTimingInfo {
        return &self.state.active.items[self.index].info;
    }
};

/// Long Animation Frames §3.2.1: `document`'s "relevant frame timing info" -
/// its nearest same-origin root's current frame timing info - or null.
pub fn relevantFrameTimingInfo(document: *Instance) ?Relevant {
    const state = runtime.BrowserScope.ofInstance(document).existingTable(.frame_timing, State) orelse return null;
    if (state.active.items.len == 0) return null;
    const root = nearestSameOriginRoot(document);
    const index = state.findActiveIndex(root) orelse return null;
    return .{ .state = state, .index = index, .root = root };
}

/// The current frame timing info of `root` (a nearest same-origin root, as
/// a link), or null - for a root found before script ran.
pub fn currentFrameTimingInfoOf(root: same_object.Link) ?Relevant {
    if (!root.isLive()) return null;
    const state = runtime.BrowserScope.ofInstance(root.instance).existingTable(.frame_timing, State) orelse return null;
    const index = state.findActiveIndex(root.instance) orelse return null;
    return .{ .state = state, .index = index, .root = root.instance };
}

/// Long Animation Frames §2.2: ScriptWindowAttribution.
pub const WindowAttribution = enum {
    self,
    descendant,
    ancestor,
    same_page,
    other,

    /// The IDL enumeration value.
    pub fn name(self: WindowAttribution) []const u8 {
        return switch (self) {
            .self => "self",
            .descendant => "descendant",
            .ancestor => "ancestor",
            .same_page => "same-page",
            .other => "other",
        };
    }
};

/// The Window whose document contains `window`'s navigable container, or
/// null for a top-level window's.
fn parentWindowOf(window: *Instance) ?*Instance {
    const container = navigable_container.of(window) orelse return null;
    const parent_document = (interfaces.Node.get_ownerDocument(container) catch null) orelse return null;
    return interfaces.Document.get_defaultView(parent_document) catch null;
}

/// Whether `ancestor`'s navigable is among `window`'s ancestor navigables.
fn isAncestorWindow(ancestor: *Instance, window: *Instance) bool {
    var current = parentWindowOf(window);
    var depth: usize = 0;
    while (current) |w| : (depth += 1) {
        if (w == ancestor) return true;
        if (depth >= 64) return false;
        current = parentWindowOf(w);
    }
    return false;
}

fn topWindowOf(window: *Instance) *Instance {
    var current = window;
    var depth: usize = 0;
    while (parentWindowOf(current)) |parent| : (depth += 1) {
        if (depth >= 64) break;
        current = parent;
    }
    return current;
}

/// Whether `window` (live) has an associated Document that is fully active.
pub fn windowFullyActive(window: same_object.Link) bool {
    if (!window.isLive()) return false;
    const document = (interfaces.Window.get_document(window.instance) catch null) orelse return false;
    return document_activity.fullyActive(document, runtime.SlabAllocator.generationOf(document));
}

/// Long Animation Frames §2.1, the scripts getter's step 3.2: a script
/// entry's window attribution, for `entry_window` (the long animation frame
/// entry's relevant global) and the script timing info's window.
pub fn windowAttribution(entry_window: *Instance, script_window: ?same_object.Link) WindowAttribution {
    // scriptWindow is undefined, or its associated Document is not fully
    // active: "other".
    const link = script_window orelse return .other;
    if (!windowFullyActive(link)) return .other;
    const window = link.instance;
    // scriptWindow is entryWindow: "self".
    if (window == entry_window) return .self;
    // entryWindow's ancestor navigables contain scriptWindow's: "ancestor".
    if (isAncestorWindow(window, entry_window)) return .ancestor;
    // scriptWindow's ancestor navigables contain entryWindow's: "descendant".
    if (isAncestorWindow(entry_window, window)) return .descendant;
    // The same top-level traversable: "same-page".
    if (topWindowOf(entry_window) == topWindowOf(window)) return .same_page;
    return .other;
}

/// The unsafe shared current time for Long Animation Frames given
/// `document` (ns): on its Browser's clock (State.clock) - the one its
/// relevant global's HR-Time reads - never the process clock (GH #573).
pub fn nowNs(document: *Instance) i64 {
    if (runtime.BrowserScope.ofInstance(document).existingTable(.frame_timing, State)) |state| {
        if (state.clock_taken) return state.nowNs();
    }
    return @intCast(update_the_rendering.loopClock(document.ctx).monotonicNow().ns);
}

/// The rendering task began for `document` (browser/rendering.zig, after
/// "record task start time" for it): its relevant frame timing info enters
/// its update-the-rendering phase.
pub fn beginRenderingUpdate(document: *Instance) void {
    const found = relevantFrameTimingInfo(document) orelse return;
    found.info().in_rendering_update = true;
}

/// The rendering task's steps ended for `document`: its frame timing info,
/// if one is still current (steps 20-21 end a frame), leaves the phase.
pub fn endRenderingUpdate(document: *Instance) void {
    const found = relevantFrameTimingInfo(document) orelse return;
    found.info().in_rendering_update = false;
}

/// A new serial for a pending script of `state`'s Browser.
pub fn nextScriptSerial(state: *State) u32 {
    state.script_serial +%= 1;
    return state.script_serial;
}

/// Long Animation Frames §3.2.1 "record task end time" for a task that a
/// script entry point or an event firing started (§3.2.1 "start recording
/// task time if needed"): the user agent's belief about the rendering is its
/// event loop's (update_the_rendering.renderingExpected).
pub fn recordPseudoTaskEndTime(document: *Instance, unsafe_task_end_ns: i64) void {
    recordTaskEndTime(document, unsafe_task_end_ns, update_the_rendering.renderingExpected(document));
}

/// `realm`'s relative high resolution coarse time of the moment `moment_ns`
/// (unsafe, monotonic ns); the unsafe ms where the realm has no Performance.
pub fn relativeTimeMs(realm: runtime.Context, moment_ns: i64) f64 {
    return relativeMs(realm, moment_ns);
}

fn isVisibleAndFullyActive(document: *Instance) bool {
    if (!document_activity.fullyActive(document, runtime.SlabAllocator.generationOf(document))) return false;
    return (interfaces.Document.get_visibilityState(document) catch return false) != ._hidden_;
}

fn relativeMs(realm: runtime.Context, moment_ns: i64) f64 {
    const unsafe_ms = @as(f64, @floatFromInt(moment_ns)) / std.time.ns_per_ms;
    return performance_timeline.relativeCoarseTime(realm, unsafe_ms) orelse unsafe_ms;
}

test "PaintTimingInfo.defaultPaintTimestamp prefers presentationTime and falls back to paintTime" {
    const without_presentation: PaintTimingInfo = .{ .rendering_update_end_time = 123.4, .presentation_time = null };
    try std.testing.expectEqual(@as(f64, 123.4), without_presentation.defaultPaintTimestamp());
    const with_presentation: PaintTimingInfo = .{ .rendering_update_end_time = 123.4, .presentation_time = 130.0 };
    try std.testing.expectEqual(@as(f64, 130.0), with_presentation.defaultPaintTimestamp());
}
