//! Long Animation Frames §3.2.2 "Long Script Monitoring" and §3.2.3 "Style
//! and Layout Monitoring": the script entry points of a frame, and the
//! style recalculations its scripts force.
//!
//! Spec: https://w3c.github.io/long-animation-frames/#long-script-monitoring
//! (the Editor's Draft of 2026-10-20, specs/w3c/long-animation-frames.md).
//!
//! The frame timing info a script entry point writes into is its document's
//! nearest same-origin root's (dom.frame_timing). An entry point is the
//! hot path of everything that runs script from a task - event listeners,
//! timers, callbacks, promise resolution - so it keeps the shape lane loop1
//! measured for the task steps (lesson performance-bookkeeping-a-spec-runs-
//! for-every-task-allocates-and-coarsens-nothing-per-task.md): a nested
//! entry point (a pending script exists) does nothing past the lookup; an
//! outermost one writes raw clock readings and BORROWED inputs, and the
//! attribution strings (invoker name, element id, src attribute, source
//! location) are taken only for a script of 5 ms or more - when it finishes, or
//! when its invocation returns with it still pending (`leave`). Blink keeps
//! the same shape: a ScriptTimingInfo exists only for a long script, and its
//! names are set in the probe's Did()
//! (third_party/blink/renderer/core/frame/animation_frame_timing_monitor.cc
//! at Chromium 0fcbac3e6eb0, BSD-3; reproduced, not copied).
//!
//! Where the Editor's Draft and Chrome differ, the Editor's Draft is followed
//! (the integrator's ruling R3, 11:12 AM ET 2026-11-28): the entry ends at
//! the microtask checkpoint (§3.2.2 "record timing info for microtask
//! checkpoint", PR #42's note) where Blink closes it at its probe scope;
//! script blocks get line and column 1 (PR #41; Blink 0/0). The Editor's
//! Draft is index.bs at b3beb0e056 (specs/w3c/long-animation-frames.md
//! 5dc8cdbb8): the published page lags it.

const std = @import("std");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const frame_timing = @import("frame_timing.zig");
const same_object = @import("same_object.zig");
const agent_hosts = @import("agent_hosts.zig");
const performance_timeline = @import("performance_timeline.zig");

const Instance = runtime.Instance;
const FrameTimingInfo = frame_timing.FrameTimingInfo;
const Attribution = frame_timing.Attribution;
const InvokerType = frame_timing.InvokerType;

/// §3.2.2 "finish the pending script" step 9: a script is listed when it
/// ran this long or longer.
pub const long_script_threshold_ns: i64 = 5 * std.time.ns_per_ms;

/// §3.2.2 "finish the pending script" step 9: whether a script that ran
/// `duration_ns` is appended to its frame's scripts - "equal or greater than
/// 5 milliseconds".
pub fn isListedScript(duration_ns: i64) bool {
    return duration_ns >= long_script_threshold_ns;
}

/// An agent's roots whose current frame timing info has a pending script:
/// what §3.2.2 "record timing info for microtask checkpoint" walks ("for
/// each Document root whose relevant agent's event loop is the surrounding
/// agent's event loop ... with a non-null pending script"). Kept on the
/// agent's host (html AgentHost.script_timing). A pending script ends at the
/// agent's next microtask checkpoint, so there are rarely more than one or
/// two; a ninth at once is not recorded (`createScriptEntryPoint`).
pub const AgentScripts = struct {
    roots: [max_roots]same_object.Link = undefined,
    /// The realm whose entry point made each root's pending script.
    realms: [max_roots]runtime.Context = undefined,
    len: u8 = 0,

    pub const max_roots = 8;

    /// List `link` (a root) with `realm`, the entry point's, once; false
    /// when the list is full - the pending script is then not made
    /// (`createScriptEntryPoint`), so no root's pending script is ever left
    /// off the list.
    fn add(self: *AgentScripts, link: same_object.Link, realm: runtime.Context) bool {
        for (self.roots[0..self.len]) |listed| {
            if (listed.instance == link.instance and listed.generation == link.generation) return true;
        }
        if (self.len == max_roots) return false;
        self.roots[self.len] = link;
        self.realms[self.len] = realm;
        self.len += 1;
        return true;
    }

    /// Whether an entry point of `realm` made a pending script that is
    /// still listed - so `realm`'s document's root has one, and an entry
    /// point of `realm` now is a nested one (create script entry point
    /// step 7). Until the agent's next microtask checkpoint finishes them,
    /// every listed root's pending script is there: only that checkpoint
    /// finishes one, and a frame that ends meanwhile (its document hidden
    /// or no longer fully active) leaves a later entry point of the realm
    /// nothing to record either (record task start time step 1).
    fn hasRealm(self: *const AgentScripts, realm: runtime.Context) bool {
        for (self.realms[0..self.len]) |listed| {
            if (listed == realm) return true;
        }
        return false;
    }
};

/// What an outermost entry point opened: the root whose pending script it
/// made, and which one - for `leave`.
pub const Entered = struct {
    realm: runtime.Context,
    root: same_object.Link,
    serial: u32,
};

/// The Window `realm`'s global is, or null.
fn windowOf(realm: runtime.Context) ?*Instance {
    const record = realm.getRealm() orelse return null;
    const global: *Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    if (global.stateAs(interfaces.Window.State) == null) return null;
    return global;
}

fn agentScriptsOf(realm: runtime.Context) ?*AgentScripts {
    const host = agent_hosts.ofOwnAgent(realm) orelse return null;
    return &host.script_timing;
}

// ============================================================================
// §3.2.2 create script entry point
// ============================================================================

/// §3.2.2 "create script entry point" given `settings` (a realm: its
/// settings object), `invoker_type` and the steps' inputs. Null when it made
/// no pending script: not a Window, no frame timing info, or a script is
/// already pending (a nested entry point).
pub fn createScriptEntryPoint(settings: runtime.Context, invoker_type: InvokerType, inputs: frame_timing.Inputs) ?Entered {
    // 1. If settings is not a Window, then return.
    if (!settings.isWindow()) return null;
    // A nested entry point - a listener a script's dispatchEvent calls, a
    // promise it resolves, a callback it runs - in the realm whose entry
    // point made its root's pending script returns at step 7 having done
    // nothing: return before steps 2-6 look the root up. (Blink:
    // AnimationFrameTimingMonitor::PushScriptEntryPoint's entry_point_depth_
    // check, before anything else.) Another realm's takes the steps.
    const scripts = agentScriptsOf(settings) orelse return null;
    if (scripts.hasRealm(settings)) return null;
    const window = windowOf(settings) orelse return null;
    // 2. Let document be settings's document.
    const document = (interfaces.Window.get_document(window) catch null) orelse return null;
    // 3. Let didStartRecording be the result of start recording task time if
    //    needed given settings (its steps 1-3 lookup is step 4's: done once
    //    when the frame timing info is there already).
    var relevant = frame_timing.relevantFrameTimingInfo(document);
    var did_start_recording = false;
    if (relevant == null) {
        // "Start recording task time if needed" steps 4-5: record task
        // start time given the unsafe shared current time and document; the
        // relevant frame timing info is the slot it set.
        relevant = frame_timing.recordTaskStartTimeFound(document, frame_timing.nowNs(document));
        did_start_recording = relevant != null;
    }
    // 4-5. Let frameTimingInfo be document's relevant frame timing info; if
    //      null, return.
    const found = relevant orelse return null;
    const info = found.info();
    // 6. If didStartRecording is true, then set frameTimingInfo's script
    //    initiated to true (the Editor's Draft at index.bs b3beb0e056; the
    //    task's end sets it false again: record task end time step 7).
    if (did_start_recording) info.script_initiated = true;
    // 7. If frameTimingInfo's pending script is not null, then return.
    if (info.pending_script != null) return null;
    // A promise resolver in the root's rendering update opens none
    // (recordTimingInfoForPromiseResolver: Chrome's WillHandlePromise).
    if (inputs == .promise and info.in_rendering_update) return null;
    if (!scripts.add(same_object.Link.to(found.root), settings)) return null;
    // 8. Let now be the unsafe shared current time.
    const now = found.state.nowNs();
    // 9. A new script timing info whose start time and execution start time
    //    are now and whose invoker type is invokerType.
    var pending: frame_timing.PendingScript = .{
        .info = .{ .invoker_type = invoker_type, .start_ns = now, .execution_start_ns = now },
        .inputs = inputs,
        .serial = frame_timing.nextScriptSerial(found.state),
    };
    // 10. Run steps given scriptTimingInfo and frameTimingInfo: the inputs
    //     are kept, and read when the attribution is taken. A user callback
    //     reaches the host with no end of its own: its steps run now.
    if (inputs == .callback) {
        pending.info.attribution = takeAttribution(found.state.allocator, inputs);
        pending.inputs = .none;
    }
    // 11. Set scriptTimingInfo's window to settings (its global).
    pending.info.window = same_object.Link.to(window);
    // 12. Accumulate style and layout time given frameTimingInfo.
    accumulateStyleAndLayoutTime(found.state.allocator, found.root, info, now);
    // 13. Push "script" onto frameTimingInfo's style and layout stack.
    info.style_and_layout_stack.append(found.state.allocator, .script) catch {
        pending.info.deinit(found.state.allocator);
        return null;
    };
    // 14. Set frameTimingInfo's pending script to scriptTimingInfo.
    info.pending_script = pending;
    return .{ .realm = settings, .root = same_object.Link.to(found.root), .serial = pending.serial };
}

/// A pseudo-task "start recording task time if needed" began (§3.2.1), for
/// its end ("record task end time" given its document).
pub const PseudoTask = struct {
    document: same_object.Link,
};

/// §3.2.1 "start recording task time if needed" given `settings` (a
/// realm): the pseudo-task it began - true - or null (false).
pub fn startRecordingTaskTimeIfNeeded(settings: runtime.Context) ?PseudoTask {
    // 1. If settings's global object is not a Window, then return false.
    if (!settings.isWindow()) return null;
    const window = windowOf(settings) orelse return null;
    // 2. Let document be its associated Document.
    const document = (interfaces.Window.get_document(window) catch null) orelse return null;
    // 3. If document's relevant frame timing info is non-null, return false.
    if (frame_timing.relevantFrameTimingInfo(document) != null) return null;
    // 4. Record task start time given the unsafe shared current time and
    //    document. 5. True if document's relevant frame timing info - the
    //    slot it set - is now non-null.
    if (frame_timing.recordTaskStartTimeFound(document, frame_timing.nowNs(document)) == null) return null;
    return .{ .document = same_object.Link.to(document) };
}

/// An input event the user agent dispatched (src/html/user_input.zig), timed
/// as the task it is: for its end, "record task end time" given its
/// document.
pub const InputTask = struct {
    document: same_object.Link,
};

/// HTML 8.1.7.3 step 2.4 for an input event: "record task start time" given
/// the unsafe shared current time and `document`, the hit target's node
/// document. The user agent queues each input event as a task of its own on
/// the user interaction task source, owned by the target's document, so the
/// event's time is one of its frame's task durations - also while an
/// earlier task's frame waits for its rendering update, when the
/// fire-an-event pseudo-task (start recording task time if needed step 3)
/// records nothing. Blink brackets every main-thread task the same way
/// (third_party/blink/renderer/core/frame/animation_frame_timing_monitor.cc
/// at Chromium 0fcbac3e6eb0, AnimationFrameTimingMonitor::WillProcessTask
/// and OnTaskCompleted; BSD-3, reproduced, not copied). Null - nothing to
/// end - when no frame timing info is recorded for it, or when a task whose
/// time is being recorded already runs it (an embedder that dispatches
/// input from inside a timed task): that task's time is the event's, and a
/// second span would count it twice.
pub fn beginInputTask(document: *Instance) ?InputTask {
    if (frame_timing.relevantFrameTimingInfo(document)) |found| {
        if (found.info().task_open) return null;
    }
    if (frame_timing.recordTaskStartTimeFound(document, frame_timing.nowNs(document)) == null) return null;
    return .{ .document = same_object.Link.to(document) };
}

/// HTML 8.1.7.3 step 4.4 for the input task `beginInputTask` began: "record
/// task end time" given the unsafe shared current time and its document.
/// Nothing for null, or a document the event destroyed.
pub fn endInputTask(task: ?InputTask) void {
    const t = task orelse return;
    if (!t.document.isLive()) return;
    frame_timing.recordPseudoTaskEndTime(t.document.instance, frame_timing.nowNs(t.document.instance));
    // The input task's span is closed: no open task stays behind it to
    // count a later one's time twice.
    if (std.debug.runtime_safety) {
        if (frame_timing.relevantFrameTimingInfo(t.document.instance)) |found| invariant.assert(!found.info().task_open, @src());
    }
}

/// DOM "fire an event" step 7.2 for the pseudo-task step 1 began: record
/// task end time given the unsafe shared current time and the document - the
/// spec's "target's relevant settings object" (step 7.1 asserts it is a
/// Document; its global's associated Document is meant). Nothing for a
/// document the dispatch destroyed.
///
/// STATED DEVIATION (ruling loafcrash1-1, 2026-11-30): when a listener's
/// script is still pending at the end of the dispatch, the task's end is
/// handed to that script's finish instead of recorded here. The root had no
/// frame timing info at step 1 (that is what made this a pseudo-task), so a
/// pending script on it now was made inside this dispatch - by a listener
/// whose "clean up after running a callback" performed no microtask
/// checkpoint because the JavaScript execution context stack was not empty:
/// the event was fired from inside other script (an opener's script
/// resetting a form in a same-origin popup, which is a nearest same-origin
/// root of its own; a document.domain pair; a host evaluation). Recording
/// the task's end there, as DOM "fire an event" step 7.2 (DOM Living
/// Standard of 2026-11-25) says, ends the frame with "script" still on its
/// style and layout stack, and a frame of 50 ms or more then breaks "queue
/// a long animation frame entry" step 1's assertion; neither spec says
/// anything for that order. Setting the frame's "script initiated" instead
/// reuses the spec's own mechanism for a pseudo-task "create script entry
/// point" step 3 began: "finish the pending script" step 10 (Long Animation
/// Frames ED, index.bs b3beb0e056) records task end time at the checkpoint
/// that finishes the script - when the outer script's stack empties - and
/// the frame ends with its stack empty. Chrome, the only browser that ships
/// Long Animation Frames, never ends a frame inside script: its frames are
/// bracketed by scheduler tasks and its entry points are scoped
/// (third_party/blink/renderer/core/frame/animation_frame_timing_monitor.cc
/// at Chromium 0fcbac3e6eb0, AnimationFrameTimingMonitor::WillProcessTask,
/// OnMainThreadTaskCompleted and PopScriptEntryPoint; BSD-3, reproduced, not
/// copied).
pub fn endPseudoTask(task: ?PseudoTask) void {
    const t = task orelse return;
    if (!t.document.isLive()) return;
    if (frame_timing.relevantFrameTimingInfo(t.document.instance)) |found| {
        const info = found.info();
        if (info.pending_script != null) {
            info.script_initiated = true;
            return;
        }
    }
    frame_timing.recordPseudoTaskEndTime(t.document.instance, frame_timing.nowNs(t.document.instance));
}

/// The end of the invocation an entry point timed, which runs no script
/// after: a script still pending - its invocation returned before a
/// microtask checkpoint finished it - takes its attribution now, while what
/// its inputs borrowed is alive. Nothing for null, or one already finished.
pub fn leave(entered: ?Entered) void {
    const e = entered orelse return;
    // One load and a branch on the common path: the checkpoint the
    // invocation ended with finished the script.
    const scripts = agentScriptsOf(e.realm) orelse return;
    if (scripts.len == 0) return;
    const found = frame_timing.currentFrameTimingInfoOf(e.root) orelse return;
    const pending = if (found.info().pending_script) |*p| p else return;
    if (pending.serial != e.serial or pending.inputs == .none) return;
    pending.info.attribution = takeAttribution(found.state.allocator, pending.inputs);
    pending.inputs = .none;
}

// ============================================================================
// §3.2.2 the entry points
// ============================================================================

/// §3.2.2 "record timing info for user callback" given F (`callback`,
/// BORROWED) and `settings` (F's associated realm): HostHooks.
/// recordTimingInfoForUserCallback, called by the engine's "invoke a
/// callback function" (and "call a user object's operation": ruling R2).
pub fn recordTimingInfoForUserCallback(settings: runtime.Context, identifier: []const u8, callback: runtime.JSValue) void {
    _ = createScriptEntryPoint(settings, .user_callback, .{ .callback = .{ .identifier = identifier, .function = callback, .realm = settings } });
}

/// §3.2.2 "record timing info for timer handler" given `handler` (the
/// Function, BORROWED, or null for a string), `settings` and `repeat`.
pub fn recordTimingInfoForTimerHandler(settings: runtime.Context, handler: ?runtime.JSValue, repeat: bool) ?Entered {
    return createScriptEntryPoint(settings, .user_callback, .{ .timer = .{ .repeat = repeat, .function = handler, .realm = settings } });
}

/// §3.2.2 "record timing info for event listener" given `event` and the
/// listener's callback (BORROWED), with `current_target` (the event's
/// currentTarget) and `settings` (the listener's relevant settings object:
/// its callback's associated realm, whose global is DOM inner invoke's
/// listenerGlobal). DOM inner invoke step 12 calls it when listenerGlobal is
/// a Window.
pub fn recordTimingInfoForEventListener(settings: runtime.Context, event: *Instance, current_target: *Instance, callback: runtime.JSValue) ?Entered {
    const entered = createScriptEntryPoint(settings, .event_listener, .{ .event_listener = .{ .event = event, .target = current_target, .callback = callback, .realm = settings } }) orelse return null;
    // Step 6: if event is a UIEvent and frameTimingInfo's first ui event
    // timestamp is null, set it to event's relevant settings object's time
    // origin + event's timeStamp. (Steps 1-5 are the inputs.)
    const found = frame_timing.currentFrameTimingInfoOf(entered.root) orelse return entered;
    const info = found.info();
    if (info.first_ui_event_timestamp_ms == null and event.stateAs(interfaces.UIEvent.State) != null) {
        const time_stamp = interfaces.Event.get_timeStamp(event) catch return entered;
        // The time origin as a moment: relative coarse time of moment 0 is
        // coarsen(0) less the origin, and coarsen(0) is 0.
        if (performance_timeline.relativeCoarseTime(event.ctx, 0)) |minus_origin| {
            info.first_ui_event_timestamp_ms = time_stamp - minus_origin;
        }
    }
    return entered;
}

/// §3.2.2 "record timing info for promise resolver" given the promise's
/// relevant realm and the type: HostHooks.recordTimingInfoForPromiseResolver,
/// prepended to WebIDL "resolve / reject a promise" by the engine. The
/// promise's invoker name, script url and positions when created are their
/// defaults (the integrator's ruling R1).
pub fn recordTimingInfoForPromiseResolver(realm: runtime.Context, kind: engine.PromiseResolverKind) void {
    // Not during the root's rendering update: Chrome, the only browser that
    // ships Long Animation Frames, opens a promise resolver's entry point
    // only "outside the update-the-rendering phase (promise resolvers
    // directly handled from a posted task)" - WillHandlePromise returns
    // unless its state is kProcessingTask or kPendingFrame
    // (third_party/blink/renderer/core/frame/animation_frame_timing_monitor.cc
    // at Chromium 0fcbac3e6eb0, AnimationFrameTimingMonitor::
    // WillHandlePromise; BSD-3, reproduced, not copied). The spec opens one
    // there too, but nothing then finishes it before "record rendering time"
    // step 4 asserts the stack empty: a pending animation's ready promise,
    // resolved as step 16 commits it (dom.update_the_rendering
    // styleAndLayout), has no microtask checkpoint before step 20.
    // (createScriptEntryPoint checks the phase, its lookup being the one
    // that finds the frame timing info: `.promise` inputs.)
    _ = createScriptEntryPoint(realm, switch (kind) {
        .resolve => .resolve_promise,
        .reject => .reject_promise,
    }, .promise);
}

/// §3.2.2 "record classic script creation time" given a classic script of
/// `settings` with `exposed_source_url` (its original source URL if not null,
/// else its base URL: the script's "exposed source URL") and its muted
/// errors - step 1's "original source URL" is the caller's to keep.
/// HTML "create a classic script" step 9.
pub fn recordClassicScriptCreationTime(settings: runtime.Context, exposed_source_url: ?[]const u8, muted: bool) ?Entered {
    // 2. Create script entry point given script's settings object,
    //    "classic-script", and "set source url for script block".
    return createScriptEntryPoint(settings, .classic_script, .{ .script_block = .{ .url = exposed_source_url, .muted = muted } });
}

/// §3.2.2 "record classic script execution start time" given a classic
/// script of `settings` with its exposed source URL and muted errors: HTML
/// "run a classic script" step 3 (the engine's ClassicScriptOptions.
/// evaluation_starting). Crane's engine creates and runs a classic script in
/// one operation, so "create a classic script" step 9 (`created`: what
/// recordClassicScriptCreationTime opened) is always this run's own: step 5
/// finds a pending script whenever creation found a frame timing info, and
/// step 6's "the running script is null" holds exactly when creation made
/// that pending script - it was not nested inside another script's
/// (appendChild from a script finds the outer one pending and leaves it).
pub fn recordClassicScriptExecutionStartTime(created: ?Entered, muted: bool) void {
    // 1-4. The settings' Window, its document's relevant frame timing info
    //      (creation's: one realm, one call).
    const e = created orelse return;
    const found = frame_timing.currentFrameTimingInfoOf(e.root) orelse return;
    const pending = if (found.info().pending_script) |*p| p else return;
    if (pending.serial != e.serial) return;
    // 6. If script's muted errors is false and the running script is null,
    //    set the pending script's execution start time to the unsafe shared
    //    current time.
    if (!muted) pending.info.execution_start_ns = found.state.nowNs();
}

/// §3.2.2 "record module script execution start time" given a module script
/// of `settings` with its base URL: HTML "run a module script" step 3.
pub fn recordModuleScriptExecutionStartTime(settings: runtime.Context, base_url: []const u8) ?Entered {
    // Create script entry point given script's settings object,
    // "module-script", and "set source url for script block" given script's
    // base URL (a module script's errors are never muted).
    return createScriptEntryPoint(settings, .module_script, .{ .script_block = .{ .url = base_url, .muted = false } });
}

/// §3.2.2 "record timing info for microtask checkpoint": HTML "perform a
/// microtask checkpoint" step 8, for the agent whose roots `scripts` lists.
pub fn recordTimingInfoForMicrotaskCheckpoint(scripts: *AgentScripts) void {
    // 1. For each root whose relevant agent's event loop is the surrounding
    //    agent's, whose current frame timing info is not null and has a
    //    non-null pending script: finish the pending script of root.
    if (scripts.len == 0) return;
    // Taken off the list first: finishing ends a pseudo-task, which can
    // start no entry point, but the list is the agent's and stays sound.
    var roots: [AgentScripts.max_roots]same_object.Link = undefined;
    const count = scripts.len;
    @memcpy(roots[0..count], scripts.roots[0..count]);
    scripts.len = 0;
    // One reading for every root: the agent's roots are its Browser's, on
    // its one clock (taken at the first pending script found).
    var now: ?i64 = null;
    for (roots[0..count]) |root| {
        const found = frame_timing.currentFrameTimingInfoOf(root) orelse continue;
        if (found.info().pending_script == null) continue;
        if (now == null) now = found.state.nowNs();
        finishThePendingScript(found, now.?);
    }
}

/// §3.2.2 "finish the pending script" of the root `found` names; `now` is
/// the unsafe shared current time (one reading serves steps 3 and 6: the
/// two moments are the same checkpoint's end).
fn finishThePendingScript(found: frame_timing.Relevant, now: i64) void {
    const allocator = found.state.allocator;
    // 1. Let frameTimingInfo be root's current frame timing info.
    const info = found.info();
    // 2. Let scriptTimingInfo be frameTimingInfo's pending script.
    var pending = info.pending_script.?;
    // 3. Accumulate style and layout time given frameTimingInfo.
    accumulateStyleAndLayoutTime(allocator, found.root, info, now);
    // 4-5. Let popped be the result of popping from the style and layout
    //      stack; assert: popped is "script" - any style recalculation or
    //      layout the script forced has ended (every begin is matched by its
    //      end before the read that forced it returns: dom.style.engine
    //      resolvedStyle's defer).
    const popped = info.style_and_layout_stack.pop();
    invariant.assert(popped != null and popped.? == .script, @src());
    // 6. Let endTime be the unsafe shared current time.
    // 7. Set frameTimingInfo's pending script to null.
    info.pending_script = null;
    // 8. Set scriptTimingInfo's end time to endTime.
    pending.info.end_ns = now;
    // 9. If the duration between its start and end time is equal or greater
    //    than 5 milliseconds, append it to frameTimingInfo's scripts.
    if (isListedScript(now - pending.info.start_ns)) {
        if (pending.inputs != .none) pending.info.attribution = takeAttribution(allocator, pending.inputs);
        info.scripts.append(allocator, pending.info) catch pending.info.deinit(allocator);
    } else {
        pending.info.deinit(allocator);
    }
    // 10. If frameTimingInfo is script initiated, record task end time given
    //     endTime and root.
    if (info.script_initiated) frame_timing.recordPseudoTaskEndTime(found.root, now);
}

/// §3.2.2 "record pause duration" given `duration_ms` (HTML "pause" step 5),
/// for the running script of `realm` - the current realm when the pause
/// happened in script.
pub fn recordPauseDuration(realm: runtime.Context, duration_ms: f64) void {
    // 1-2. Let script be the running script; if null, return.
    const agent = realm.agent orelse return;
    if (!engine.hasRunningScript(agent)) return;
    // 3-4. If its settings object's global is not a Window, return.
    if (!realm.isWindow()) return;
    const window = windowOf(realm) orelse return;
    // 5. Let document be settings's document.
    const document = (interfaces.Window.get_document(window) catch null) orelse return;
    // 6-7. Let frameTimingInfo be the relevant frame timing info given
    //      document; if it or its pending script is null, return.
    const found = frame_timing.relevantFrameTimingInfo(document) orelse return;
    const pending = if (found.info().pending_script) |*p| p else return;
    // 8. Increment the pending script's pause duration.
    pending.info.pause_duration_ms += duration_ms;
}

// ============================================================================
// §3.2.3 Style and Layout Monitoring
// ============================================================================

/// A style recalculation or layout `beginStyleOrLayoutWork` began: the root
/// whose stack it pushed onto, for its end.
pub const StyleWork = struct {
    root: same_object.Link,
    kind: frame_timing.StyleOrLayoutKind,
};

/// §3.2.3 "begin style recalculation" (`.style`) / "begin layout"
/// (`.layout`) given `document`: begin style or layout work. Null when
/// `document` has no relevant frame timing info (step 2): nothing to end.
pub fn beginStyleOrLayoutWork(document: *Instance, kind: frame_timing.StyleOrLayoutKind) ?StyleWork {
    // 1-2. Let timingInfo be document's relevant frame timing info; if null,
    //      return.
    const found = frame_timing.relevantFrameTimingInfo(document) orelse return null;
    const info = found.info();
    // 3. Accumulate style and layout time given timingInfo.
    accumulateStyleAndLayoutTime(found.state.allocator, found.root, info, found.state.nowNs());
    // 4. Push type onto timingInfo's style and layout stack.
    info.style_and_layout_stack.append(found.state.allocator, stackItem(kind)) catch return null;
    return .{ .root = same_object.Link.to(found.root), .kind = kind };
}

/// §3.2.3 "begin style recalculation" given `document`, for a style a script
/// forced (a computed style read): begun only while one of the agent's
/// roots has a pending script - one load and a branch otherwise. A
/// recalculation with no script running counts only as part of the
/// rendering update, which begins its own (HTML update the rendering step
/// 16).
pub fn beginForcedStyleRecalculation(document: *Instance) ?StyleWork {
    const scripts = agentScriptsOf(document.ctx) orelse return null;
    if (scripts.len == 0) return null;
    return beginStyleOrLayoutWork(document, .style);
}

/// §3.2.3 "end style recalculation" / "end layout" of what `work` began:
/// end style or layout work. The relevant frame timing info is the one the
/// begin found (the spec's note: a frame timing info is made or ended only
/// where a task, a script or a rendering update starts or ends, never inside
/// a style recalculation) - kept from the begin rather than found again, as
/// a style step that removed its document's frame finds another root.
pub fn endStyleOrLayoutWork(work: ?StyleWork) void {
    const w = work orelse return;
    // 1-2. Let timingInfo be the relevant frame timing info; if null (the
    //      frame ended meanwhile), return.
    const found = frame_timing.currentFrameTimingInfoOf(w.root) orelse return;
    const info = found.info();
    // 3. Accumulate style and layout time given timingInfo.
    accumulateStyleAndLayoutTime(found.state.allocator, found.root, info, found.state.nowNs());
    // 4-5. Pop from the stack; assert: what it pops is `kind`.
    const popped = info.style_and_layout_stack.pop();
    invariant.assert(popped != null and popped.? == stackItem(w.kind), @src());
}

fn stackItem(kind: frame_timing.StyleOrLayoutKind) frame_timing.StackItem {
    return switch (kind) {
        .style => .style,
        .layout => .layout,
    };
}

fn accumulateStyleAndLayoutTime(allocator: Allocator, root: *Instance, info: *FrameTimingInfo, now: i64) void {
    // 2. If timingInfo's style and layout stack is not empty:
    if (info.style_and_layout_stack.getLastOrNull()) |top| {
        // 1. Let type be the result of peeking into the stack.
        // 2. Let script be timingInfo's pending script.
        const script: ?*frame_timing.PendingScript = if (info.pending_script) |*p| p else null;
        switch (top) {
            // "If type is "script", the elapsed time is spent running a
            // script, and is not counted as style or layout."
            .script => {},
            .style, .layout => {
                // 1. Let now be the coarsened shared current time; 3. the
                //    duration between the change time and now (both
                //    coarsened, made relative to the root's time origin -
                //    which cancels - as the periods are compared with the
                //    relative styleAndLayoutStart: frame_timing.
                //    recordRenderingTime).
                const start_ms = frame_timing.relativeTimeMs(root.ctx, info.style_and_layout_stack_change_ns);
                const end_ms = frame_timing.relativeTimeMs(root.ctx, now);
                const duration_ms = @max(0.0, end_ms - start_ms);
                if (script) |s| {
                    // 4-5. Forced by the pending script.
                    switch (top) {
                        .style => s.info.forced_style_duration_ms += duration_ms,
                        .layout => s.info.forced_layout_duration_ms += duration_ms,
                        .script => invariant.fail(@src(), "the top of the style and layout stack is style or layout here"),
                    }
                } else {
                    // 6. A style and layout period, for "record rendering
                    //    time" to count when part of the rendering update.
                    info.periods.append(allocator, .{
                        .kind = if (top == .style) .style else .layout,
                        .start_time_ms = start_ms,
                        .end_time_ms = end_ms,
                    }) catch {};
                }
            },
        }
    }
    // 3. Set timingInfo's style and layout stack change time to now.
    info.style_and_layout_stack_change_ns = now;
}

// ============================================================================
// Attribution
// ============================================================================

/// The steps' attribution for `inputs`, OWNED by `allocator`: what an entry
/// point's steps set on its script timing info. Out of memory leaves the
/// items it could not copy at their initial values.
fn takeAttribution(allocator: Allocator, inputs: frame_timing.Inputs) Attribution {
    var attribution: Attribution = .{};
    switch (inputs) {
        .none => {},
        // "Record timing info for promise resolver" steps 1.1-1.5: the
        // promise's values when created - their defaults (ruling R1):
        // invoker name "Promise", the empty script url, -1.
        .promise => attribution.invoker_name = Attribution.dupe(allocator, "Promise") catch "",
        // "Set source url for script block".
        .script_block => |block| setSourceUrlForScriptBlock(allocator, &attribution, block.url, block.muted),
        // "Record timing info for user callback": 1. invoker name is the
        // callback's identifier; 2. apply source location given callback.
        .callback => |callback| {
            attribution.invoker_name = Attribution.dupe(allocator, callback.identifier) catch "";
            applySourceLocation(allocator, &attribution, callback.realm, callback.function);
        },
        // "Record timing info for timer handler": 1-2. invoker name is
        // "TimerHandler:" + setTimeout or setInterval; 3. apply source
        // location given handler when it is a Function.
        .timer => |timer| {
            attribution.invoker_name = Attribution.dupe(allocator, if (timer.repeat) "TimerHandler:setInterval" else "TimerHandler:setTimeout") catch "";
            if (timer.function) |function| applySourceLocation(allocator, &attribution, timer.realm, function);
        },
        // "Record timing info for event listener" steps 1-5.
        .event_listener => |listener| {
            // 1. Set the event type to event's type.
            if (interfaces.Event.get_type(listener.event)) |event_type| {
                var held = event_type;
                defer held.deinit(listener.event.ctx.allocator);
                attribution.event_type = Attribution.dupe(allocator, held.asSlice()) catch "";
            } else |_| {}
            // 2. Let target be event's currentTarget.
            const target = listener.target;
            if (target.stateAs(interfaces.Node.State) != null) {
                // 3.1. If target is a Node, the invoker name is its nodeName.
                if (interfaces.Node.get_nodeName(target)) |node_name| {
                    var held = node_name;
                    defer held.deinit(target.ctx.allocator);
                    attribution.invoker_name = Attribution.dupe(allocator, held.asSlice()) catch "";
                } else |_| {}
                // 3.2. If target is an Element: its id, and the value of its
                //      "src" attribute (getting an attribute value by name).
                if (target.stateAs(interfaces.Element.State) != null) {
                    if (interfaces.Element.get_id(target)) |id| {
                        var held = id;
                        defer held.deinit(target.ctx.allocator);
                        attribution.event_target_element_id = Attribution.dupe(allocator, held.asSlice()) catch "";
                    } else |_| {}
                    if (interfaces.Element.call_getAttribute(target, runtime.DOMString.initInterned("src"))) |value| {
                        if (value) |src| {
                            var held = src;
                            defer held.deinit(target.ctx.allocator);
                            attribution.event_target_element_src_attribute = Attribution.dupe(allocator, held.asSlice()) catch "";
                        }
                    } else |_| {}
                }
            } else {
                // 4. Else the invoker name is target's interface name.
                attribution.invoker_name = Attribution.dupe(allocator, target.vtable.name) catch "";
            }
            // 5. Apply source location given listener's callback.
            applySourceLocation(allocator, &attribution, listener.realm, listener.callback);
        },
    }
    return attribution;
}

/// §3.2.2 "set source url for script block" given a script whose exposed
/// source URL is `url` (null for none) and whose muted errors is `muted`.
fn setSourceUrlForScriptBlock(allocator: Allocator, attribution: *Attribution, url: ?[]const u8, muted: bool) void {
    // 1. Set the source character position to 0.
    attribution.source_char_position = 0;
    // 2. If url is null, then return.
    const text = url orelse return;
    // 3-4. An http, https or blob URL's serialization; "data:" for data.
    if (exposedSourceUrl(text)) |exposed| attribution.source_url = Attribution.dupe(allocator, exposed) catch "";
    // 5. If script is not a classic script whose muted errors is true: line
    //    and column 1.
    if (!muted) {
        attribution.source_line = 1;
        attribution.source_column = 1;
    }
}

/// §3.2.2 "apply source location" given `callback` (BORROWED, read in
/// `realm`): through engine.functionDefinitionLocation, which follows a
/// bound function to its target as Blink does.
fn applySourceLocation(allocator: Allocator, attribution: *Attribution, realm: runtime.Context, callback: runtime.JSValue) void {
    // 1-2. If callback was not defined in a script, return; else its script.
    const location = (engine.functionDefinitionLocation(realm, callback, allocator) catch null) orelse return;
    defer location.deinit(allocator);
    // 3-4. Its exposed source URL: the URL the script was compiled with (an
    //      external classic script's request URL, before any redirect -
    //      html.script_execution compiles it with that; an inline one's
    //      document URL, as Blink's ScriptOrigin resource name).
    if (exposedSourceUrl(location.url)) |exposed| attribution.source_url = Attribution.dupe(allocator, exposed) catch "";
    // 5. If script is a classic script whose muted errors is true, return.
    if (location.muted_errors) return;
    // 6-9. Its function name, character position, line and column.
    attribution.source_function_name = Attribution.dupe(allocator, location.name) catch "";
    attribution.source_char_position = location.char_position;
    attribution.source_line = location.line;
    attribution.source_column = location.column;
}

/// "If url's scheme is http, https, or blob, ... the serialization of url.
/// Otherwise, if url's scheme is data, "data:"." Null for any other scheme
/// (and no URL): the source url stays the empty string.
fn exposedSourceUrl(url: []const u8) ?[]const u8 {
    if (std.ascii.startsWithIgnoreCase(url, "http:") or std.ascii.startsWithIgnoreCase(url, "https:") or std.ascii.startsWithIgnoreCase(url, "blob:")) return url;
    if (std.ascii.startsWithIgnoreCase(url, "data:")) return "data:";
    return null;
}

// ============================================================================
// The engine's hooks (HostHooks), for a window agent
// ============================================================================

/// HostHooks.recordTimingInfoForUserCallback.
pub fn userCallbackHook(host: ?*anyopaque, relevant_realm: runtime.Context, identifier: []const u8, callback: runtime.JSValue) void {
    _ = host;
    recordTimingInfoForUserCallback(relevant_realm, identifier, callback);
}

/// HostHooks.recordTimingInfoForPromiseResolver.
pub fn promiseResolverHook(host: ?*anyopaque, realm: runtime.Context, kind: engine.PromiseResolverKind) void {
    _ = host;
    recordTimingInfoForPromiseResolver(realm, kind);
}

test "AgentScripts lists a root once and refuses a ninth: the overflowing entry point records nothing" {
    // Stand-in instances and realms, never dereferenced: a link and a realm
    // are compared, not read.
    var stand_ins: [AgentScripts.max_roots + 1]u64 = undefined;
    var realm_storage: [2][@sizeOf(runtime.ContextData)]u8 align(@alignOf(runtime.ContextData)) = undefined;
    const realm: runtime.Context = @ptrCast(&realm_storage[0]);
    var scripts: AgentScripts = .{};
    for (0..AgentScripts.max_roots) |i| {
        const link: same_object.Link = .{ .instance = @ptrCast(@alignCast(&stand_ins[i])), .generation = 7 };
        try std.testing.expect(scripts.add(link, realm));
        // The same root again is listed already.
        try std.testing.expect(scripts.add(link, realm));
    }
    try std.testing.expectEqual(@as(u8, AgentScripts.max_roots), scripts.len);
    // A root with the same address but another generation is another root.
    try std.testing.expect(!scripts.add(.{ .instance = @ptrCast(@alignCast(&stand_ins[0])), .generation = 8 }, realm));
    try std.testing.expect(!scripts.add(.{ .instance = @ptrCast(@alignCast(&stand_ins[AgentScripts.max_roots])), .generation = 7 }, realm));
    try std.testing.expectEqual(@as(u8, AgentScripts.max_roots), scripts.len);
}

test "AgentScripts knows the realm each listed pending script's entry point came from: a nested entry point of it returns first" {
    var stand_in: u64 = undefined;
    var realm_storage: [2][@sizeOf(runtime.ContextData)]u8 align(@alignOf(runtime.ContextData)) = undefined;
    const page: runtime.Context = @ptrCast(&realm_storage[0]);
    const frame: runtime.Context = @ptrCast(&realm_storage[1]);
    var scripts: AgentScripts = .{};
    try std.testing.expect(!scripts.hasRealm(page));
    try std.testing.expect(scripts.add(.{ .instance = @ptrCast(@alignCast(&stand_in)), .generation = 1 }, page));
    try std.testing.expect(scripts.hasRealm(page));
    // Another realm of the same root takes create script entry point's
    // steps, and finds the root's pending script at step 7.
    try std.testing.expect(!scripts.hasRealm(frame));
    // The checkpoint that finishes the pending scripts empties the list.
    scripts.len = 0;
    try std.testing.expect(!scripts.hasRealm(page));
}

test "a script of exactly 5 ms is listed: finish the pending script step 9 is equal or greater than" {
    try std.testing.expect(!isListedScript(5 * std.time.ns_per_ms - 1));
    try std.testing.expect(isListedScript(5 * std.time.ns_per_ms));
    try std.testing.expect(isListedScript(5 * std.time.ns_per_ms + 1));
}

test "exposedSourceUrl keeps http, https and blob URLs, reduces data: and drops the rest" {
    try std.testing.expectEqualStrings("https://a.test/x.js", exposedSourceUrl("https://a.test/x.js").?);
    try std.testing.expectEqualStrings("http://a.test/x.js", exposedSourceUrl("http://a.test/x.js").?);
    try std.testing.expectEqualStrings("blob:https://a.test/1", exposedSourceUrl("blob:https://a.test/1").?);
    try std.testing.expectEqualStrings("data:", exposedSourceUrl("data:text/javascript,1").?);
    try std.testing.expect(exposedSourceUrl("about:blank") == null);
    try std.testing.expect(exposedSourceUrl("") == null);
}
