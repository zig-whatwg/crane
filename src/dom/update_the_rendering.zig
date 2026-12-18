//! HTML 8.1.7.3 "update the rendering": its per-document steps, in the
//! spec's order, and the one way to ask for a rendering opportunity.
//!
//! A window event loop's rendering opportunity is the browser layer's
//! (src/browser/rendering.zig: the frame clock, the maps of animation frame
//! callbacks, the ordered list). The steps belong to the owners of the state
//! they read. An owner outside the impls (html.autofocus, html.focus,
//! dom.style) is called by the list directly; an owner that is an impl
//! installs its step here, once, at process start, so that the browser layer
//! never names the impl. A step nobody installed is skipped.
//!
//! Demand: Crane renders on demand, as every engine does (WebKit
//! `Page::scheduleRenderingUpdate`, Blink `ScheduleAnimation`, Gecko
//! `nsRefreshDriver::ScheduleRenderingPhase`): `requestFrame(document)` is how
//! any owner says that `document` has work for the next rendering
//! opportunity. A document with neither a request nor animation frame
//! callbacks gets no frame ("unnecessary rendering", step 4), and a loop no
//! document asks a frame of arms no timer.
//!
//! Spec: https://html.spec.whatwg.org/multipage/webappapis.html#update-the-rendering
//!
//! lint-impls: hook for Context, Document, IntersectionObserver, ViewTransition, Window
const std = @import("std");
const invariant = @import("invariant");
const refcount = @import("refcount.zig");
const runtime = @import("runtime");
const platform = @import("platform");
const Hook = @import("hook.zig").Hook;

/// The per-document steps of "update the rendering", numbered as the spec
/// numbers them. Steps 1-5 (collect the documents, order them, filter the
/// non-renderable and the unnecessary) and step 15 (the unsafe style and
/// layout start time) are the loop's own, not a document's.
pub const Step = enum(u5) {
    /// 6. Reveal: "has been revealed", the pagereveal event.
    reveal = 6,
    /// 7. Flush autofocus candidates (top-level traversables' documents).
    flush_autofocus_candidates = 7,
    /// 8. CSSOM View "run the resize steps".
    resize = 8,
    /// 9. CSSOM View "run the scroll steps": dom.scroll_events (called
    /// directly by the rendering loop).
    scroll = 9,
    /// 10. CSSOM View "evaluate media queries and report changes".
    media_queries = 10,
    /// 11. Web Animations "update animations and send events": the
    /// animations module's (dom.animations, an owner outside the impls),
    /// which the list calls directly.
    animations = 11,
    /// 12. Fullscreen "run the fullscreen steps".
    fullscreen = 12,
    /// 13. The canvas context lost steps: dom.canvas_2d (called directly by
    /// the rendering loop).
    context_lost = 13,
    /// 14. Run the animation frame callbacks.
    animation_frame_callbacks = 14,
    /// 16. Style and layout, content-visibility proximity, ResizeObserver:
    /// ONE owner, `styleAndLayout` below, which the list calls directly and
    /// which runs the step's parts in their order. Never an installed hook.
    style_and_layout = 16,
    /// 17. The focus fixup.
    focus_fixup = 17,
    /// 18. CSS View Transitions "perform pending transition operations".
    view_transitions = 18,
    /// 19. Intersection Observer "run the update intersection observations
    /// steps".
    intersection_observations = 19,
    /// 20. Long Animation Frames "record rendering time": dom.frame_timing
    /// (called directly by the rendering loop, given step 15's
    /// style_and_layout_start_ns).
    rendering_time = 20,
    /// 21. Paint Timing "mark paint timing": dom.frame_timing (called
    /// directly by the rendering loop).
    paint_timing = 21,
    /// 22. Update the rendering or user interface (the host's: Crane draws
    /// nothing).
    update_ui = 22,
    /// 23. CSS Position 4 "process top layer removals": dom.top_layer
    /// (called directly by the rendering loop).
    top_layer_removals = 23,
};

/// What a step is given about the frame it runs in.
pub const Frame = struct {
    /// frameTimestamp: the event loop's "last render opportunity time", an
    /// unsafe monotonic moment in nanoseconds (the platform clock). A step
    /// that hands it to script converts it with the relative high
    /// resolution time of the document's relevant global.
    timestamp_ns: i64,
    /// HTML 8.1.7.3 step 15: `unsafeStyleAndLayoutStartTime`, captured right
    /// before step 16 (style and layout) in nanoseconds on the loop's clock,
    /// and passed to step 20 ("record rendering time"). 0 before step 15.
    style_and_layout_start_ns: i64 = 0,
};

/// One owner's step for one document. `document` is fully active and
/// renderable when the step starts; the step may run script, after which
/// the loop checks every document again before the next one.
pub const DocumentStep = *const fn (document: *runtime.Instance, frame: Frame) void;

// ============================================================================
// The refresh grid
// ============================================================================
//
// A display refreshes at moments `origin + k * interval`. A window event
// loop's rendering opportunities (src/browser/rendering.zig) and a dedicated
// worker's animation frames (html/worker_host.zig) both land on such a grid,
// so consecutive frames are whole refresh intervals apart, as a vsync's are.

/// 60 Hz, in nanoseconds: the refresh interval of the display Crane
/// emulates for a host that names none. The spec leaves the rate to the user
/// agent ("if the browser is attempting to achieve a 60Hz refresh rate, then
/// rendering opportunities occur at a maximum of every 60th of a second").
pub const default_refresh_interval_ns: i64 = 16_666_667;

/// The first refresh moment at or after `at`, on the grid from `origin`
/// with `interval` (all ns; `interval` > 0).
pub fn nextRefreshAtOrAfter(origin: i64, interval: i64, at: i64) i64 {
    const since = at - origin;
    if (since <= 0) return origin;
    return origin + (std.math.divCeil(i64, since, interval) catch |err| invariant.unexpected(err, @src())) * interval;
}

/// The latest refresh moment at or before `at`, on the grid from `origin`
/// with `interval` (all ns; `interval` > 0); `origin` before it.
pub fn latestRefreshAtOrBefore(origin: i64, interval: i64, at: i64) i64 {
    const since = at - origin;
    if (since <= 0) return origin;
    return origin + @divFloor(since, interval) * interval;
}

/// What the browser layer supplies: the event loop's half.
pub const Loop = struct {
    /// `document` has work for the next rendering opportunity of its
    /// event loop. Borrowed: the loop keeps its identity checked by slab
    /// generation, never a reference.
    request_frame: *const fn (document: *runtime.Instance) void,
    /// `document`'s Window has Event Timing entries to dispatch: a rendering
    /// opportunity that runs only "dispatch pending Event Timing entries"
    /// for the loop's documents, unless other work for a frame joins it
    /// (`request_frame`, an animation frame callback). It is not a rendering
    /// update `rendering_expected` counts ([ruling bindfix2-7]). Borrowed,
    /// as `request_frame`. Null: `request_frame` serves.
    request_event_timing_dispatch: ?*const fn (document: *runtime.Instance) void = null,
    /// The animations of `realm`'s event loop (dom.animations: the global
    /// animation list, the documents' timelines and event queues), owned by
    /// that loop; null for a realm no Browser loop runs.
    animation_registry: ?*const fn (realm: runtime.Context) ?*animations.Registry = null,
    /// The latest refresh moment at or before now (monotonic ns) on the
    /// refresh grid of `realm`'s event loop: a document timeline's time
    /// before its document's first rendering opportunity.
    latest_refresh: ?*const fn (realm: runtime.Context) ?i64 = null,
    /// Whether `document`'s event loop has a rendering opportunity armed or
    /// its rendering task queued: Long Animation Frames §3.2.1 "record task
    /// end time" step 7, "the user agent believes that updating the
    /// rendering of document's node navigable would have" a visible effect -
    /// for a task a script entry point or an event firing started
    /// (dom.frame_timing.recordPseudoTaskEndTime), where the window event
    /// loop's own task end asks it directly. An opportunity only Event
    /// Timing asked for (`request_event_timing_dispatch`) is not one.
    rendering_expected: ?*const fn (document: *runtime.Instance) bool = null,
    /// The clock of `realm`'s event loop: its Browser's (platform.
    /// browserClock - the testing platform's opt-in virtual clock), the one
    /// the window realm's HR-Time reads, so Long Animation Frames times every
    /// moment on it (dom.frame_timing; GH #573). Null for a realm no Browser
    /// loop runs.
    clock: ?*const fn (realm: runtime.Context) ?platform.BrowserClock = null,
};

const animations = @import("animations/registry.zig");

/// The animations of `realm`'s event loop (Loop.animation_registry).
pub fn animationRegistry(realm: runtime.Context) ?*animations.Registry {
    const impl = loop.get() orelse return null;
    const get = impl.animation_registry orelse return null;
    return get(realm);
}

/// The latest refresh moment at or before now of `realm`'s event loop
/// (Loop.latest_refresh).
pub fn latestRefresh(realm: runtime.Context) ?i64 {
    const impl = loop.get() orelse return null;
    const get = impl.latest_refresh orelse return null;
    return get(realm);
}

/// Loop.rendering_expected for `document`: false for a document no Browser
/// loop runs.
pub fn renderingExpected(document: *runtime.Instance) bool {
    const impl = loop.get() orelse return false;
    const expected = impl.rendering_expected orelse return false;
    return expected(document);
}

/// Loop.clock for `realm`: its event loop's clock, the Browser's; the
/// platform's own clocks for a realm no Browser loop runs.
pub fn loopClock(realm: runtime.Context) platform.BrowserClock {
    const impl = loop.get() orelse return .real;
    const clock = impl.clock orelse return .real;
    return clock(realm) orelse .real;
}

const step_count = @typeInfo(Step).@"enum".field_names.len;

// process-wide: function pointers the browser layer installs once at process start (crane.Process), the same for every Browser and thread
var loop: Hook(?Loop) = .init(null);
// process-wide: function pointers each step's owner installs once at process start (crane.Process); a frame's state is its event loop's and its documents', never this table's
var steps: Hook([24]?DocumentStep) = .init(@splat(null));

/// Called by the browser layer, once, at process start (process_start.zig).
pub fn installLoop(impl: Loop) void {
    loop.install(impl);
}

/// Called by `step`'s owner, once, at process start (process_start.zig).
pub fn installStep(step: Step, document_step: DocumentStep) void {
    const table = steps.installing();
    // The same step again writes nothing (hook.zig, Hook.install).
    const slot = &table[@backingInt(step)];
    if (slot.* == null or slot.*.? != document_step) slot.* = document_step;
}

/// Ask `document`'s event loop for a rendering opportunity. Without an
/// installed loop - a document no Browser runs - nothing happens.
pub fn requestFrame(document: *runtime.Instance) void {
    const impl = loop.get() orelse return;
    impl.request_frame(document);
}

/// Ask `document`'s event loop for a rendering opportunity that dispatches
/// its Window's pending Event Timing entries (Event Timing 3.2, "dispatch
/// pending Event Timing entries", run right after mark paint timing) and
/// does nothing else (Loop.request_event_timing_dispatch; [ruling
/// bindfix2-7]). A browser needs no such request: its compositor makes
/// frames whether or not script changed anything, and Chrome, for one, asks
/// for presentation feedback for an event's frame (WindowPerformance, core/
/// timing/window_performance.cc, calls ChromeClient::NotifyPresentationTime
/// -> WebFrameWidgetImpl::NotifySwapAndPresentationTime -> cc::LayerTreeHost
/// ::QueueSwapPromise, third_party/blink/renderer/core/frame/
/// web_frame_widget_impl.cc, read 2026-11-29) - a frame with no update
/// breaks that promise (ReportTimeSwapPromise::DidNotSwap, COMMIT_NO_UPDATE)
/// and the entries are reported from a main-thread task. Crane renders only
/// when a document asks, so pending entries ask for this opportunity, which
/// no Long Animation Frames "rendering update coming" counts (Chrome reports
/// none for an input with no visible effect; tests/html/loaf1_input_task_
/// test.zig). Queue 52 (frame over-request) is the related work. Without an
/// installed loop - a document no Browser runs - nothing happens.
pub fn requestEventTimingDispatch(document: *runtime.Instance) void {
    const impl = loop.get() orelse return;
    const request = impl.request_event_timing_dispatch orelse return impl.request_frame(document);
    request(document);
}

// ============================================================================
// The focus fixup's demand
// ============================================================================
//
// HTML "update the rendering" step 17 designates the viewport when the
// focused area "is no longer a focusable area" - a `:focus { display: none }`
// rule, `disabled`, `hidden`, `inert`. Blink and WebKit find that in the style
// and layout update any style invalidation schedules (Blink's focused-element
// check in its lifecycle update, cleared by a posted task; WebKit
// Document::resolveStyle). Crane computes style lazily and has no such push,
// but every DOM mutation moves its document's tree version
// (refcount.bumpTreeVersion: inserts, removals, moves, attribute changes,
// data changes). So while an element is focused the document is WATCHED: its
// next tree-version move asks for a frame, once; the fixup step arms the
// watch again while an element is still focused. A CSSOM-only change
// (insertRule, a sheet's text) moves no tree version and is not seen.

/// `document`'s focused area is now `element` (null: its viewport)
/// (dom.focused_area.set). An element can stop being focusable in the very
/// change that focused it (`:focus { display: none }`), so designating one
/// asks for a frame and starts the watch.
pub fn focusedAreaChanged(document: *runtime.Instance, element: ?*runtime.Instance) void {
    if (element == null) {
        // One watch, three reasons: a document that declares transitions or
        // animations keeps it (`watchStyle`), and so does one whose lazy
        // load intersection observer has targets not yet intersecting
        // (dom.lazy_load_observer).
        // The lazy targets are read only of a live Document (its counts,
        // which the watch itself needs).
        const lazy_waiting = refcount.documentCounts(document) != null and @import("lazy_load_observer.zig").hasTargets(document);
        refcount.watchRendering(document, style_engine.declaresAnimations(document) or lazy_waiting);
        return;
    }
    refcount.watchRendering(document, true);
    requestFrame(document);
}

/// `document` declares CSS transitions or CSS animations (dom.style's gate):
/// its next mutation can start one, which only its step-16 style update
/// would start if nobody reads the style, so every mutation asks for a frame
/// (once per frame: step 16 watches again). Asks for one now too.
pub fn watchStyle(document: *runtime.Instance) void {
    refcount.watchRendering(document, true);
    requestFrame(document);
}

/// The focus fixup ran and an element is still focused: watch again.
pub fn watchFocusedArea(document: *runtime.Instance) void {
    refcount.watchRendering(document, true);
}

// ============================================================================
// Step 16: style and layout
// ============================================================================

/// HTML "update the rendering" step 16 for `document` (one doc of docs):
/// the step's one owner. Crane lays nothing out (layout is the host's), so
/// of "recalculate styles and update layout for doc" (16.2.1) what remains
/// is the style half and what the browsers do in the same lifecycle update,
/// in this order:
///
/// 1. Recalculate styles: for a document that declares CSS transitions or
///    CSS animations, the document-wide style change event (dom.style
///    recalculateStyles: every element resolved, which makes, updates and
///    cancels CSS animations and transitions, CSS Animations 1 section 2 and
///    CSS Transitions 1 section 3), then those whose element left the
///    document are canceled (dom.animations css_transitions.sweep and
///    css_animations.sweep). Blink Document::UpdateStyleAndLayoutTree with
///    CSSAnimations::CalculateAnimationUpdate and CalculateTransitionUpdate.
///    A document that declares none gets no update: nothing in it can start
///    one (dom.style's gate).
/// 2. The used CSS resources: the images and fonts the styles now use are
///    selected (dom.style resource_loading), after the animation frame
///    callbacks and their microtasks, never by a style getter.
/// 3. The pending animations: every animation `document` times whose play
///    or pause task still waits completes it with this update's timeline
///    time - the transitions and CSS animations part 1 made among them
///    (dom.animations.commitPendingAnimations; Blink
///    PendingAnimations::Update after the style and layout update).
///
/// 4. 16.2.5-16.3, Resize Observer: gather the active resize observations
///    at depth 0, broadcast them while there are any (the observers'
///    callbacks), then report the loop error for any skipped
///    (dom.resize_observations, which ResizeObserver installs). Blink runs
///    them after its style and layout update and the pending animations
///    (LocalFrameView::RunResizeObserverSteps).
///
/// 16.2.2-16.2.4 (content-visibility proximity) join this sequence in the
/// spec's order when Crane has them. The steps may run script (a ready
/// promise's `then` getter, an observer's callback): the list checks every
/// document again before the next one.
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#update-the-rendering
pub fn styleAndLayout(document: *runtime.Instance, frame: Frame) void {
    _ = frame;
    // 1.
    if (style_engine.declaresAnimations(document)) {
        @import("engine").runInRealm(document.ctx, recalculateStyles, document) catch {};
        // Its next mutation asks for the next frame again.
        refcount.watchRendering(document, true);
    }
    // CDP's DOM agents (dom.inspector_probes; one load while none is
    // enabled): Blink's lifecycle update recalculates slot assignment and
    // pseudo-elements here, and its agents report what changed.
    const inspector_probes = @import("inspector_probes.zig");
    if (inspector_probes.active()) inspector_probes.renderingUpdated(document);
    // 2.
    @import("style/resource_loading.zig").updateRendering(document);
    // 3.
    animations.commitPendingAnimations(document);
    // 4.
    @import("resize_observations.zig").run(document);
}

fn recalculateStyles(context: ?*anyopaque) void {
    const document: *runtime.Instance = @ptrCast(@alignCast(context orelse return));
    style_engine.recalculateStyles(document);
    @import("animations/css_transitions.zig").sweep(document);
    @import("animations/css_animations.zig").sweep(document);
}

const style_engine = @import("style/engine.zig");

/// Run `step` for `document`, if its owner installed it. The loop's.
pub fn run(step: Step, document: *runtime.Instance, frame: Frame) void {
    const installed = steps.read()[@backingInt(step)] orelse return;
    installed(document, frame);
}

/// Whether `step`'s owner installed it.
pub fn isInstalled(step: Step) bool {
    return steps.read()[@backingInt(step)] != null;
}

test "the steps keep the spec's numbers and order" {
    comptime {
        std.debug.assert(step_count == 17);
        var previous: u5 = 0;
        for (@typeInfo(Step).@"enum".field_values) |field_value| {
            std.debug.assert(field_value > previous);
            previous = field_value;
        }
    }
    try std.testing.expectEqual(@as(u5, 6), @backingInt(Step.reveal));
    try std.testing.expectEqual(@as(u5, 14), @backingInt(Step.animation_frame_callbacks));
    try std.testing.expectEqual(@as(u5, 17), @backingInt(Step.focus_fixup));
    try std.testing.expectEqual(@as(u5, 23), @backingInt(Step.top_layer_removals));
}

test "refresh moments are a grid from its origin" {
    try std.testing.expectEqual(@as(i64, 1_000), nextRefreshAtOrAfter(1_000, 100, 500));
    try std.testing.expectEqual(@as(i64, 1_000), nextRefreshAtOrAfter(1_000, 100, 1_000));
    try std.testing.expectEqual(@as(i64, 1_100), nextRefreshAtOrAfter(1_000, 100, 1_001));
    try std.testing.expectEqual(@as(i64, 1_300), nextRefreshAtOrAfter(1_000, 100, 1_250));
    try std.testing.expectEqual(@as(i64, 1_200), latestRefreshAtOrBefore(1_000, 100, 1_299));
    try std.testing.expectEqual(@as(i64, 1_300), latestRefreshAtOrBefore(1_000, 100, 1_300));
    try std.testing.expectEqual(@as(i64, 1_000), latestRefreshAtOrBefore(1_000, 100, 10));
}

test "without an installed loop a frame request does nothing, and an uninstalled step is skipped" {
    const loop_override = loop.overrideForTest(null);
    defer loop_override.restore();
    const steps_override = steps.overrideForTest(@splat(null));
    defer steps_override.restore();
    // Never dereferenced: with nothing installed nothing reads the document.
    var document: runtime.Instance = undefined;
    requestFrame(&document);
    requestEventTimingDispatch(&document);
    run(.reveal, &document, .{ .timestamp_ns = 0 });
    try std.testing.expect(!isInstalled(.reveal));
}

test "an installed step runs for its document with the frame" {
    const override = steps.overrideForTest(@splat(null));
    defer override.restore();
    const Probe = struct {
        var seen: ?*runtime.Instance = null;
        var timestamp: i64 = 0;
        fn step(document: *runtime.Instance, frame: Frame) void {
            seen = document;
            timestamp = frame.timestamp_ns;
        }
    };
    installStep(.reveal, &Probe.step);
    var document: runtime.Instance = undefined;
    run(.reveal, &document, .{ .timestamp_ns = 42 });
    try std.testing.expect(Probe.seen == &document);
    try std.testing.expectEqual(@as(i64, 42), Probe.timestamp);
    run(.scroll, &document, .{ .timestamp_ns = 7 });
    try std.testing.expectEqual(@as(i64, 42), Probe.timestamp);
}
