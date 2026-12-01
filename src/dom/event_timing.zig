//! Event Timing's processing model (w3c/event-timing, specs/w3c/
//! event-timing.md §3; lane bindfix2 batch 2, [ruling bindfix2-3],
//! [ruling bindfix2-5]): what DOM dispatch, HTML's update the rendering and
//! the Performance Timeline do for it, and each Window's state.
//!
//! - DOM dispatch, right after step 1 (§3.1): compute interactionId (§3.6)
//!   and initialize event timing (§3.7) - `beginDispatch`; right before it
//!   returns, finalize event timing (§3.8) - `endDispatch`.
//! - Update the rendering, right after mark paint timing (§3.2): dispatch
//!   pending Event Timing entries (§3.9) - `dispatchPendingEntries`.
//!
//! A Window's state (§3.2's associated concepts) is its Performance's
//! timeline's (`performance_timeline.Timeline.event_timing`): one per
//! global, which the Performance of a Window keeps. While a Window has work
//! pending, its Performance is on its Browser's `.event_timings` list
//! (dom.browser_object_lists), which the rendering step walks: a document
//! with none makes no Performance.
//!
//! The PerformanceEventTiming objects are made through
//! `performance_timeline.EventTimings`, which PerformanceEventTiming
//! installs; each is kept from its Window's Performance by a traced edge
//! (`performance_timeline.holdEntry`) while the Window's lists name it, and
//! by its timeline buffer's or an observer's once queued.
//!
//! lint-impls: hook for PerformanceEventTiming, EventCounts

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const performance_timeline = @import("performance_timeline.zig");
const browser_object_lists = @import("browser_object_lists.zig");
const update_the_rendering = @import("update_the_rendering.zig");
const document_activity = @import("document_activity.zig");

const Instance = runtime.Instance;
const log = std.log.scoped(.event_timing);

/// §1.4 step 2: the event types considered for Event Timing, which are also
/// eventCounts' keys (§3.2: "a map containing 0s for all event types that
/// the user agent supports from the list"), in the spec's order.
pub const supported_types = [_][]const u8{
    "auxclick",          "click",             "contextmenu",        "dblclick",
    "mousedown",         "mouseenter",        "mouseleave",         "mouseout",
    "mouseover",         "mouseup",           "pointerover",        "pointerenter",
    "pointerdown",       "pointerup",         "pointercancel",      "pointerout",
    "pointerleave",      "gotpointercapture", "lostpointercapture", "touchstart",
    "touchend",          "touchcancel",       "keydown",            "keypress",
    "keyup",             "beforeinput",       "input",              "compositionstart",
    "compositionupdate", "compositionend",    "dragstart",          "dragend",
    "dragenter",         "dragleave",         "dragover",           "drop",
};

/// `supported_types`' indices by name, bucketed by length: a type of
/// another length - most of what the user agent fires (load, message,
/// progress) - is turned away by its length alone, or by a compare or two.
const type_indices = std.StaticStringMap(usize).initComptime(blk: {
    var kvs: [supported_types.len]struct { []const u8, usize } = undefined;
    for (supported_types, 0..) |name, i| kvs[i] = .{ name, i };
    break :blk kvs;
});

/// The index of `name` in `supported_types`, or null.
pub fn typeIndex(name: []const u8) ?usize {
    return type_indices.get(name);
}

/// §3.5 step 1 and §3.8 step 9.4.2.1: "a small number chosen by the user
/// agent" - a constant, as Chrome's (kInteractionIdIncrement in
/// third_party/blink/renderer/core/timing/responsiveness_metrics.cc, 7;
/// read, not copied). Never a value shared between Windows: each Window's
/// user interaction value starts at its own random point.
const user_interaction_value_increment = 7;

/// A PerformanceEventTiming's Event Timing fields (§2.1), which its impl
/// keeps and this module writes: the processing model sets them after the
/// entry is made.
pub const Record = struct {
    processing_start: f64,
    processing_end: f64 = 0,
    cancelable: bool,
    interaction_id: u64,
    /// The duration (PerformanceEntry's, at 8 ms granularity), 0 until
    /// "set event timing entry duration" sets it.
    duration: f64 = 0,
};

/// A Window's Event Timing state (§3.2). Its lists name entries the
/// Window's Performance keeps by a traced edge.
pub const WindowState = struct {
    /// entries to be queued.
    entries_to_be_queued: std.ArrayListUnmanaged(*Instance) = .empty,
    /// has dispatched input event.
    has_dispatched_input_event: bool = false,
    /// user interaction value: a random integer between 100 and 10000 at
    /// first.
    user_interaction_value: u64,
    /// pending key downs: keyCode -> entry.
    pending_key_downs: std.AutoArrayHashMapUnmanaged(u32, *Instance) = .empty,
    /// pointer interaction value map: pointerId -> interaction value.
    pointer_interaction_value_map: std.AutoArrayHashMapUnmanaged(i32, u64) = .empty,
    /// pending pointer downs: pointerId -> entry.
    pending_pointer_downs: std.AutoArrayHashMapUnmanaged(i32, *Instance) = .empty,
    /// is contextmenu triggered.
    is_contextmenu_triggered: bool = false,
    /// eventCounts: one count per `supported_types` entry, 0 at first.
    event_counts: [supported_types.len]u64 = @splat(0),
    /// The EventCounts object `performance.eventCounts` returns, once made
    /// ([SameObject]): kept by a traced edge of the Performance; mirrors
    /// `event_counts`.
    event_counts_object: ?*Instance = null,
    /// interactionCount.
    interaction_count: u64 = 0,
    /// Whether the Performance is on its Browser's `.event_timings` list.
    listed: bool = false,

    pub fn init(random: std.Random) WindowState {
        return .{ .user_interaction_value = random.intRangeAtMost(u64, 100, 10000) };
    }

    /// The lists. The entries they name are the Performance's, through
    /// traced edges that go with its wrapper.
    pub fn deinit(self: *WindowState, allocator: std.mem.Allocator) void {
        self.entries_to_be_queued.deinit(allocator);
        self.pending_key_downs.deinit(allocator);
        self.pointer_interaction_value_map.deinit(allocator);
        self.pending_pointer_downs.deinit(allocator);
    }

    /// Whether "dispatch pending Event Timing entries" has anything to do:
    /// entries to be queued, or a pending down whose duration is unset.
    fn hasWork(self: *const WindowState) bool {
        if (self.entries_to_be_queued.items.len > 0) return true;
        for (self.pending_pointer_downs.values()) |entry| if (durationUnset(entry)) return true;
        for (self.pending_key_downs.values()) |entry| if (durationUnset(entry)) return true;
        return false;
    }
};

fn durationUnset(entry: *Instance) bool {
    const record = performance_timeline.eventTimingRecord(entry) orelse return false;
    return record.duration == 0;
}

/// §3.5 "increase interaction count" on `state`'s Window.
fn increaseInteractionCount(state: *WindowState) void {
    // 1. Increase the user interaction value by a small number.
    state.user_interaction_value += user_interaction_value_increment;
    // 2-3. interactionCount + 1.
    state.interaction_count += 1;
}

/// What DOM dispatch asks of an event: its type and its timeline, once.
const Dispatching = struct {
    timeline: *performance_timeline.Timeline,
    type_index: usize,
};

// ============================================================================
// DOM dispatch (§3.1)
// ============================================================================

/// DOM dispatch, right after step 1: "Let interactionId be the result of
/// computing interactionId given event" and "Let timingEntry be the result
/// of initializing event timing given event, the current high resolution
/// time, and interactionId". `trusted` is the event's isTrusted. The entry
/// is OWNED by the Window's Performance (a traced edge) and BORROWED here
/// until `endDispatch`; null when the event is not considered.
pub inline fn beginDispatch(event: *Instance, trusted: bool, event_type: []const u8) ?*Instance {
    // §1.4 step 1 and §3.6 step 1: an untrusted event is neither considered
    // nor part of an interaction - the one branch every script dispatch
    // pays.
    if (!trusted) return null;
    return beginTrustedDispatch(event, event_type);
}

fn beginTrustedDispatch(event: *Instance, event_type: []const u8) ?*Instance {
    // §1.4 step 2: considered only for a listed type. §3.6's types are all
    // listed, so an event of any other type has interactionId 0 and no
    // entry: nothing below runs for it.
    const type_index = typeIndex(event_type) orelse return null;
    // §3.6 step 4: the event's relevant global object - a Window's alone
    // (PerformanceEventTiming and its state are [Exposed=Window]).
    const realm = event.ctx;
    if (!realm.isWindow()) return null;
    const timeline = performance_timeline.timelineOf(realm) orelse return null;
    const dispatching: Dispatching = .{ .timeline = timeline, .type_index = type_index };
    // "Let interactionId be the result of computing interactionId given
    // event."
    const interaction_id = computeInteractionId(dispatching, event, event_type);
    // "Let timingEntry be the result of initializing event timing given
    // event, the current high resolution time, and interactionId."
    const processing_start = performance_timeline.now(realm) orelse return null;
    return initializeEventTiming(dispatching, event, event_type, processing_start, interaction_id) catch |err| {
        log.warn("an event's timing entry was not made: {s}", .{@errorName(err)});
        return null;
    };
}

/// DOM dispatch, right before it returns: "Finalize event timing passing
/// timingEntry, event, target, and the current high resolution time".
pub inline fn endDispatch(timing_entry: ?*Instance, event: *Instance, target: *Instance) void {
    const entry = timing_entry orelse return;
    finalizeEventTiming(entry, event, target);
}

// ============================================================================
// §3.6 Computing interactionId
// ============================================================================

fn pointerIdOf(event: *Instance) i32 {
    if (event.stateAs(interfaces.PointerEvent.State) == null) return 0;
    return interfaces.PointerEvent.get_pointerId(event) catch 0;
}

fn computeInteractionId(dispatching: Dispatching, event: *Instance, event_type: []const u8) u64 {
    // 1. Not trusted: 0 (the caller's check).
    // 2-3. type: one of keyup, compositionstart, input, pointercancel,
    // pointerup, click or contextmenu; else 0.
    const Kind = enum { keyup, compositionstart, input, pointercancel, pointerup, click, contextmenu };
    const kind = std.meta.stringToEnum(Kind, event_type) orelse return 0;
    // 4-7. The Window's pending key downs, pointer interaction value map
    // and pending pointer downs.
    const timeline = dispatching.timeline;
    const state = &timeline.event_timing;
    const allocator = timeline.allocator;
    switch (kind) {
        // 8.
        .keyup => {
            // 8.1. isComposing: 0.
            if (interfaces.KeyboardEvent.get_isComposing(event) catch false) return 0;
            // 8.2-8.4. The pending keydown of its keyCode, or 0.
            const code = interfaces.KeyboardEvent.get_keyCode(event) catch return 0;
            const entry = state.pending_key_downs.get(code) orelse return 0;
            // 8.5. Increase interaction count.
            increaseInteractionCount(state);
            // 8.6-8.7. The keydown's interactionId is the user interaction
            // value.
            const interaction_id = state.user_interaction_value;
            if (performance_timeline.eventTimingRecord(entry)) |record| record.interaction_id = interaction_id;
            // 8.8. Add entry to the entries to be queued (8.9 removes it
            // from the pending key downs: the hold moves with it).
            appendToBeQueued(timeline, entry) catch releaseUnqueued(timeline, entry);
            // 8.9.
            _ = state.pending_key_downs.swapRemove(code);
            // 8.10.
            return interaction_id;
        },
        // 9.
        .compositionstart => {
            // 9.1. Every pending keydown to the entries to be queued.
            for (state.pending_key_downs.values()) |entry| {
                appendToBeQueued(timeline, entry) catch releaseUnqueued(timeline, entry);
            }
            // 9.2. Clear the pending key downs. 9.3. 0.
            state.pending_key_downs.clearRetainingCapacity();
            return 0;
        },
        // 10.
        .input => {
            // 10.1. Not an InputEvent: 0.
            if (event.stateAs(interfaces.InputEvent.State) == null) return 0;
            // 10.2. Not composing: 0.
            if (!(interfaces.InputEvent.get_isComposing(event) catch false)) return 0;
            // 10.3-10.4.
            increaseInteractionCount(state);
            return state.user_interaction_value;
        },
        // 11. pointercancel, pointerup, click or contextmenu.
        .pointercancel, .pointerup, .click, .contextmenu => {
            // 11.1.
            const pointer_id = pointerIdOf(event);
            // 11.2. click: the pointer's interaction value, removed, or 0.
            if (kind == .click) {
                const value = state.pointer_interaction_value_map.get(pointer_id) orelse return 0;
                _ = state.pointer_interaction_value_map.swapRemove(pointer_id);
                return value;
            }
            // 11.4. No pending pointerdown for the pointer.
            const pointer_down_entry = state.pending_pointer_downs.get(pointer_id) orelse {
                // 11.4.1.
                if (kind == .contextmenu) return state.user_interaction_value;
                // 11.4.2.
                if (kind == .pointerup and state.is_contextmenu_triggered) {
                    state.is_contextmenu_triggered = false;
                    return state.user_interaction_value;
                }
                // 11.4.3.
                return 0;
            };
            // 11.7. pointerup or contextmenu: a new interaction, which the
            // pointerdown's entry takes too.
            if (kind == .pointerup or kind == .contextmenu) {
                increaseInteractionCount(state);
                state.pointer_interaction_value_map.put(allocator, pointer_id, state.user_interaction_value) catch {};
                if (performance_timeline.eventTimingRecord(pointer_down_entry)) |record| record.interaction_id = state.user_interaction_value;
            }
            // 11.8. Append pointerDownEntry to the entries to be queued.
            appendToBeQueued(timeline, pointer_down_entry) catch releaseUnqueued(timeline, pointer_down_entry);
            // 11.9.
            _ = state.pending_pointer_downs.swapRemove(pointer_id);
            // 11.10.
            if (kind == .contextmenu) state.is_contextmenu_triggered = true;
            // 11.11.
            if (kind == .pointercancel) return 0;
            // 11.12.
            return state.pointer_interaction_value_map.get(pointer_id) orelse state.user_interaction_value;
        },
    }
}

// ============================================================================
// §3.7 Initialize event timing, §3.8 Finalize event timing
// ============================================================================

/// §3.7 for a considered event (step 1 is the caller's): a new
/// PerformanceEventTiming of the event's relevant realm, kept from the
/// Window's Performance.
fn initializeEventTiming(dispatching: Dispatching, event: *Instance, event_type: []const u8, processing_start: f64, interaction_id: u64) !*Instance {
    const timeline = dispatching.timeline;
    // 2-8. A new PerformanceEventTiming with event's relevant realm: name
    // the event's type, entryType "event", startTime its timeStamp,
    // processingStart, cancelable and interactionId.
    const entry = try performance_timeline.createEventTiming(event.ctx, .{
        .name = supported_types[dispatching.type_index],
        .entry_type = .event,
        .start_time = interfaces.Event.get_timeStamp(event) catch processing_start,
        .processing_start = processing_start,
        .cancelable = interfaces.Event.get_cancelable(event) catch false,
        .interaction_id = interaction_id,
    });
    _ = event_type;
    // Kept from the Performance while the Window's lists name it (the edge
    // makes its wrapper: from here it is the wrapper cache's).
    performance_timeline.holdEntry(timeline.owner, entry) catch |err| {
        entry.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(entry));
        return err;
    };
    // 9.
    return entry;
}

/// §3.8, `entry` BORROWED (the Performance's).
fn finalizeEventTiming(entry: *Instance, event: *Instance, target: *Instance) void {
    // 2-3. The target's relevant global must be a Window.
    const realm = target.ctx;
    const timeline = (if (realm.isWindow()) performance_timeline.timelineOf(realm) else null) orelse {
        dropEntry(entry);
        return;
    };
    const state = &timeline.event_timing;
    const record = performance_timeline.eventTimingRecord(entry) orelse return;
    // 4. processingEnd.
    record.processing_end = performance_timeline.now(realm) orelse record.processing_start;
    // 5. Assert: target is a Node - every considered type targets one. One
    // that does not (a script's dispatch cannot reach here: untrusted) has
    // no eventTarget and no selector.
    if (target.stateAs(interfaces.Node.State) != null) {
        // 6-7. eventTarget and targetSelector.
        const selector = generateSelector(timeline.allocator, target) catch "";
        defer if (selector.len > 0) timeline.allocator.free(selector);
        performance_timeline.setEventTimingTarget(entry, target, selector) catch {};
    }
    const event_type = performance_timeline.entryName(entry);
    if (std.mem.eql(u8, event_type, "pointerdown")) {
        // 8.1-8.2.
        const pointer_id = pointerIdOf(event);
        // 8.3. A previous pending pointerdown of the pointer is queued.
        if (state.pending_pointer_downs.get(pointer_id)) |previous| {
            appendToBeQueued(timeline, previous) catch releaseUnqueued(timeline, previous);
        }
        // 8.4.
        state.pending_pointer_downs.put(timeline.allocator, pointer_id, entry) catch {
            releaseUnqueued(timeline, entry);
            return;
        };
        // 8.5.
        state.is_contextmenu_triggered = false;
    } else if (std.mem.eql(u8, event_type, "keydown")) {
        // 9.1. Composing: queued now.
        if (interfaces.KeyboardEvent.get_isComposing(event) catch false) {
            appendToBeQueued(timeline, entry) catch releaseUnqueued(timeline, entry);
            noteWork(timeline);
            return;
        }
        // 9.2-9.3.
        const code = interfaces.KeyboardEvent.get_keyCode(event) catch 0;
        // 9.4. A previous pending keydown of the code.
        if (state.pending_key_downs.get(code)) |previous| {
            // 9.4.2. Not 229 (an IME's): a new interaction for it.
            if (code != 229) {
                state.user_interaction_value += user_interaction_value_increment;
                if (performance_timeline.eventTimingRecord(previous)) |previous_record| previous_record.interaction_id = state.user_interaction_value;
            }
            // 9.4.3.
            appendToBeQueued(timeline, previous) catch releaseUnqueued(timeline, previous);
        }
        // 9.5.
        state.pending_key_downs.put(timeline.allocator, code, entry) catch {
            releaseUnqueued(timeline, entry);
            return;
        };
    } else {
        // 10.1.
        appendToBeQueued(timeline, entry) catch {
            releaseUnqueued(timeline, entry);
            return;
        };
    }
    noteWork(timeline);
}

/// Append `entry` (the Performance's) to the entries to be queued.
fn appendToBeQueued(timeline: *performance_timeline.Timeline, entry: *Instance) !void {
    try timeline.event_timing.entries_to_be_queued.append(timeline.allocator, entry);
}

/// An entry no list names any more and no buffer took: the Performance lets
/// it go (its wrapper goes with the next collection).
fn releaseUnqueued(timeline: *performance_timeline.Timeline, entry: *Instance) void {
    performance_timeline.releaseEntry(timeline.owner, entry);
}

/// An entry made for a dispatch whose target's global is not a Window: its
/// Performance lets it go.
fn dropEntry(entry: *Instance) void {
    const timeline = performance_timeline.timelineOf(entry.ctx) orelse return;
    releaseUnqueued(timeline, entry);
}

/// The Window has work for "dispatch pending Event Timing entries": its
/// Performance joins its Browser's `.event_timings` list, and the Window's
/// document asks for an opportunity that dispatches the entries and does
/// nothing else ([ruling bindfix2-7] option B; update_the_rendering.
/// requestEventTimingDispatch has Chrome's presentation-feedback path this
/// stands for): browsers always have frames, Crane renders only on request,
/// and an input with no visible effect expects no rendering update (Long
/// Animation Frames §3.2.1 record task end time step 7). Queue 52 (frame
/// over-request) is related.
fn noteWork(timeline: *performance_timeline.Timeline) void {
    const state = &timeline.event_timing;
    if (!state.listed) {
        const list = browser_object_lists.of(timeline.owner, .event_timings) catch return;
        list.add(timeline.owner) catch return;
        state.listed = true;
    }
    const global = performance_timeline.globalOf(timeline.owner.ctx) orelse return;
    const document = interfaces.Window.get_document(global) catch return;
    update_the_rendering.requestEventTimingDispatch(document);
}

/// The Timeline ends: off its Browser's list.
pub fn timelineEnded(timeline: *performance_timeline.Timeline) void {
    if (!timeline.event_timing.listed) return;
    timeline.event_timing.listed = false;
    const list = browser_object_lists.existing(timeline.owner, .event_timings) orelse return;
    list.remove(timeline.owner);
}

// ============================================================================
// §3.10 Target Selectors
// ============================================================================

/// "generate a CSS selector" given `target` (a Node): its nodeName, with
/// `#id` or `[src=...]` for an Element that has one. OWNED by `allocator`.
fn generateSelector(allocator: std.mem.Allocator, target: *Instance) ![]u8 {
    // 1.1.
    var node_name = try interfaces.Node.get_nodeName(target);
    defer node_name.deinit(target.ctx.allocator);
    // 1.2. An Element.
    if (target.stateAs(interfaces.Element.State) != null) {
        // 1.2.1. Its id attribute.
        if (try interfaces.Element.call_getAttribute(target, runtime.DOMString.initInterned("id"))) |id_value| {
            var id = id_value;
            defer id.deinit(target.ctx.allocator);
            return std.mem.concat(allocator, u8, &.{ node_name.asSlice(), "#", id.asSlice() });
        }
        // 1.2.2. Its src attribute.
        if (try interfaces.Element.call_getAttribute(target, runtime.DOMString.initInterned("src"))) |src_value| {
            var src = src_value;
            defer src.deinit(target.ctx.allocator);
            return std.mem.concat(allocator, u8, &.{ node_name.asSlice(), "[src=", src.asSlice(), "]" });
        }
    }
    // 1.3.
    return allocator.dupe(u8, node_name.asSlice());
}

// ============================================================================
// §3.9 Dispatch pending Event Timing entries
// ============================================================================

/// Update the rendering, right after mark paint timing, for `document`
/// (fully active): "dispatch pending Event Timing entries" for it - when its
/// Window's Performance has work (the Browser's `.event_timings` list).
pub fn dispatchPendingEntries(document: *Instance) void {
    const list = browser_object_lists.existing(document, .event_timings) orelse return;
    for (list.slice()) |performance| {
        if (performance.ctx != document.ctx) continue;
        const timeline = performance_timeline.timelineOfPerformanceFor(performance) orelse return;
        dispatchPendingFor(timeline) catch |err| log.warn("dispatching pending event timing entries failed: {s}", .{@errorName(err)});
        return;
    }
}

fn dispatchPendingFor(timeline: *performance_timeline.Timeline) !void {
    const state = &timeline.event_timing;
    const realm = timeline.owner.ctx;
    // 1. window: the document's relevant global (the timeline's).
    // 2. renderingTimestamp: the current high resolution time.
    const rendering_timestamp = performance_timeline.now(realm) orelse return;
    // 3. For each timingEntry of the entries to be queued - taken, so that
    // what queueing runs (an observer task is queued, never run here) sees
    // an empty list.
    var taken = state.entries_to_be_queued;
    state.entries_to_be_queued = .empty;
    defer taken.deinit(timeline.allocator);
    for (taken.items) |timing_entry| {
        // 3.1.
        setDuration(timing_entry, rendering_timestamp);
        countWhenQueued(state, timing_entry);
        firstInput(timeline, timing_entry);
        // 3.2. 16 ms or more: queued; the timeline's buffer, an observer's,
        // keep it from here. Every entry leaves the Window's lists, and
        // with them the Performance's own edge - unless the buffer took it
        // (the buffer's edge is that same edge).
        const record = performance_timeline.eventTimingRecord(timing_entry) orelse continue;
        var buffered = false;
        if (record.duration >= 16) buffered = performance_timeline.queueEntryBuffered(timeline, timing_entry) catch false;
        if (!buffered) releaseUnqueued(timeline, timing_entry);
    }
    // 4. Empty the entries to be queued (taken above).
    // 5. Each pending pointerdown's duration.
    for (state.pending_pointer_downs.values()) |entry| setDuration(entry, rendering_timestamp);
    // 6. Each pending keydown's duration.
    for (state.pending_key_downs.values()) |entry| setDuration(entry, rendering_timestamp);
    // Nothing left to dispatch: off the Browser's list until new work.
    if (!state.hasWork()) timelineEnded(timeline);
}

/// "set event timing entry duration" steps 1-3 given `entry` and
/// `rendering_timestamp`: unless set, the duration from startTime to the
/// rendering timestamp, rounded to the nearest 8 ms ("with granularity of
/// 8ms or less"; WPT's verifyEvent reads it as rounded to the nearest 8 ms,
/// as Chrome rounds).
fn setDuration(entry: *Instance, rendering_timestamp: f64) void {
    const record = performance_timeline.eventTimingRecord(entry) orelse return;
    // 1. Nonzero: set already.
    if (record.duration != 0) return;
    // 2-3.
    const start = performance_timeline.entryStartTime(entry);
    record.duration = @max(0, @round((rendering_timestamp - start) / 8) * 8);
    performance_timeline.setEntryDuration(entry, record.duration);
}

/// [ruling bindfix2-6] (the user, 2026-11-29: eventCounts timing) - "set
/// event timing entry duration" step 5, "update the event counts", as
/// Firefox and Safari do it: an entry is counted ONCE, here, when it is
/// dispatched from the entries to be queued - never a pointerdown or keydown
/// still pending, which counts only when its pointerup or keyup resolves it
/// (steps 5-6 set their durations only). Gecko: PerformanceMainThread::
/// DispatchPendingEventTimingEntries -> IncEventCount(entry->GetName())
/// (dom/performance/PerformanceMainThread.cpp:447, mozilla-firefox/firefox
/// main, 2026-11-29). WebKit: LocalDOMWindow::finalizeAndQueueEventTiming
/// Entries -> performance()->countEvent(candidateEntry.type)
/// (Source/WebCore/page/LocalDOMWindow.cpp:2987, WebKit main 7b383b2a637d).
/// Chrome counts at dispatch start instead (WindowPerformance::
/// EventTimingProcessingStart -> eventCounts()->Add(event_type),
/// third_party/blink/renderer/core/timing/window_performance.cc:666,
/// chromium main dd1400e7357), and the spec's step 5 counts in "set event
/// timing entry duration", which steps 5-6 also run for the pending downs.
/// Each read, not copied (golden rule 2: the browsers split; the user
/// followed the majority on the mechanism).
fn countWhenQueued(state: *WindowState, entry: *Instance) void {
    // 5.1-5.3. eventCounts[name] + 1 (5.2: it contains name - every entry's
    // name is a supported type).
    const index = typeIndex(performance_timeline.entryName(entry)) orelse return;
    state.event_counts[index] += 1;
    if (state.event_counts_object) |counts| performance_timeline.setEventCount(counts, supported_types[index], state.event_counts[index]);
}

/// "set event timing entry duration" step 6: the first entry with an
/// interaction becomes "first-input" - a copy, queued.
fn firstInput(timeline: *performance_timeline.Timeline, entry: *Instance) void {
    const state = &timeline.event_timing;
    if (state.has_dispatched_input_event) return;
    const record = performance_timeline.eventTimingRecord(entry) orelse return;
    if (record.interaction_id == 0) return;
    // 6.1-6.2. A copy, entryType "first-input".
    const first = performance_timeline.copyEventTiming(entry, .@"first-input") catch return;
    // A copy the Performance could not keep is not queued (lane traceerr1),
    // as one with no memory to copy.
    performance_timeline.holdEntry(timeline.owner, first) catch {
        first.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(first));
        return;
    };
    // 6.3. Queued.
    const buffered = performance_timeline.queueEntryBuffered(timeline, first) catch false;
    if (!buffered) releaseUnqueued(timeline, first);
    // 6.4.
    state.has_dispatched_input_event = true;
}

// ============================================================================
// performance.eventCounts, performance.interactionCount (§2.3)
// ============================================================================

/// `timeline`'s Window's eventCounts as the [SameObject] EventCounts, made
/// on first use and kept from the Performance.
pub fn eventCountsOf(timeline: *performance_timeline.Timeline) !*Instance {
    const state = &timeline.event_timing;
    if (state.event_counts_object) |counts| return counts;
    const counts = try performance_timeline.createEventCounts(timeline.owner.ctx, &supported_types, &state.event_counts);
    // Kept only once the edge is drawn (lane traceerr1).
    performance_timeline.holdEntry(timeline.owner, counts) catch |err| {
        runtime.gc.releaseOwned(counts);
        return err;
    };
    state.event_counts_object = counts;
    return counts;
}

/// `timeline`'s Window's interactionCount.
pub fn interactionCountOf(timeline: *const performance_timeline.Timeline) u64 {
    return timeline.event_timing.interaction_count;
}

/// Paint Timing "exposed for paint timing" given `node` and null (§2.1's
/// target getter, step 1): connected, its relevant global's associated
/// document fully active, and its root that document.
pub fn exposedForPaintTiming(node: *Instance) bool {
    // 1.
    if (!(interfaces.Node.get_isConnected(node) catch false)) return false;
    // 2. document: the node's relevant global's associated document.
    const global = performance_timeline.globalOf(node.ctx) orelse return false;
    if (global.stateAs(interfaces.Window.State) == null) return false;
    const document = interfaces.Window.get_document(global) catch return false;
    // 3. Fully active.
    if (document_activity.activity(document, runtime.SlabAllocator.generationOf(document)) != .fully_active) return false;
    // 4. Its root is document.
    const root = interfaces.Node.call_getRootNode(node, .{ .was_passed = false, .value = undefined }) catch return false;
    return root == document;
}
