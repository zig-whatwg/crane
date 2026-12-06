//! Implementation for AbortSignal interface
//!
//! Spec: https://dom.spec.whatwg.org/#interface-abortsignal
//!
//! AbortSignal represents a signal that can be used to abort operations.
//! When an AbortController's abort() method is called, its signal becomes aborted.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const engine = @import("engine");
const AbortSignal = interfaces.AbortSignal;

pub const State = AbortSignal.State;

pub const ImplError = error{
    NotImplemented,
    InvalidState,
    OutOfMemory,
    AbortError,
};

/// A signal held weakly - as a signal's source and dependent signals are,
/// "weak sets" in DOM - by (address, slab generation): a collected signal's
/// slot can be reissued, and then the address means someone else.
const SignalRef = struct {
    instance: *runtime.Instance,
    generation: u64,

    fn of(instance: *runtime.Instance) SignalRef {
        return .{ .instance = instance, .generation = runtime.SlabAllocator.generationOf(instance) };
    }

    /// The signal, if it is still the one this refers to.
    fn get(self: SignalRef) ?*runtime.Instance {
        if (runtime.SlabAllocator.generationOf(self.instance) != self.generation) return null;
        return self.instance;
    }
};

/// Internal state for AbortSignal
///
/// Spec: https://dom.spec.whatwg.org/#abortsignal
pub const InternalState = struct {
    allocator: std.mem.Allocator,

    /// Whether the signal is aborted: "abort reason is not undefined". Kept
    /// as its own flag because a reason can itself be the value undefined
    /// only in a signal made before any reason existed.
    aborted: bool = false,

    /// The abort reason is kept (not undefined): by an edge from the
    /// signal's wrapper (`reason_slot`, engine.traceValue), never a root -
    /// held as one (an engine.Owned), a reason of another realm, or one
    /// reaching the signal, kept them alive for as long as the signal's
    /// instance lived. Blink: AbortSignal::abort_reason_ is a
    /// TraceWrapperV8Reference. A signal script has not seen holds it
    /// strongly until its wrapper is made.
    has_reason: bool = false,

    /// DOM § 3.3 "abort algorithms": run, in order, when the signal is aborted.
    abort_algorithms: std.ArrayListUnmanaged(AbortAlgorithm) = .empty,

    /// "dependent", "source signals" and "dependent signals" (DOM § 3.3).
    dependent: bool = false,
    source_signals: std.ArrayListUnmanaged(SignalRef) = .empty,
    dependent_signals: std.ArrayListUnmanaged(SignalRef) = .empty,

    /// AbortSignal.timeout()'s pending timer, cancelled if the signal goes
    /// first.
    timeout: ?*TimeoutTask = null,

    pub fn deinit(self: *InternalState, allocator: std.mem.Allocator) void {
        // A signal that dies unaborted never runs these; their owners gave
        // them to the signal, so it hands each back to be freed.
        for (self.abort_algorithms.items) |algorithm| {
            if (algorithm.drop) |drop| drop(algorithm.ctx);
        }
        self.abort_algorithms.deinit(allocator);
        self.source_signals.deinit(allocator);
        self.dependent_signals.deinit(allocator);
        if (self.timeout) |task| task.cancel();
        allocator.destroy(self);
    }
};

/// Where a signal keeps its abort reason.
const reason_slot: engine.TracedSlot = .{ .name = "reason" };

/// `signal`'s abort reason, as a hold of the caller's own; null for undefined.
fn reasonOf(signal: *runtime.Instance, internal: *const InternalState) ?engine.Owned {
    if (!internal.has_reason) return null;
    return engine.tracedValue(signal, reason_slot);
}

/// Set `signal`'s abort reason to `reason` (borrowed); undefined keeps none.
fn keepReason(signal: *runtime.Instance, internal: *InternalState, reason: runtime.JSValue) void {
    if (reason.isUndefined()) {
        if (internal.has_reason) engine.forgetTracedChild(signal, reason_slot);
        internal.has_reason = false;
        return;
    }
    // traced-edges: leak-shape: the reason is read back only through the edge (tracedValue), never by a native pointer, so a lost edge reads as no reason
    engine.traceValue(signal, reason, reason_slot);
    internal.has_reason = true;
}

/// An abort algorithm (DOM § 3.3): `run(ctx)` once, when the signal aborts.
/// Identified by `ctx` for removal.
pub const AbortAlgorithm = abort_algorithms.Algorithm;

/// The hook other specifications reach these through (no IDL member adds an
/// abort algorithm, so they cannot go through the interface).
const abort_algorithms = @import("dom").abort_algorithms;
const window_documents = @import("dom").window_documents;

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// DOM § 3.3 "add an algorithm to an AbortSignal": does nothing when the
/// signal is already aborted.
fn addAlgorithm(instance: *runtime.Instance, algorithm: AbortAlgorithm) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidState;
    // Step 1: If signal is aborted, then return.
    if (internal.aborted) return;
    // Step 2: Append algorithm to signal's abort algorithms.
    try internal.abort_algorithms.append(internal.allocator, algorithm);
}

/// DOM § 3.3 "remove an algorithm from an AbortSignal".
fn removeAlgorithm(instance: *runtime.Instance, ctx: *anyopaque) void {
    const internal = getInternal(instance) orelse return;
    var i: usize = 0;
    while (i < internal.abort_algorithms.items.len) {
        if (internal.abort_algorithms.items[i].ctx == ctx) {
            _ = internal.abort_algorithms.orderedRemove(i);
        } else i += 1;
    }
}

/// DOM § 3.3 "remove an algorithm from an AbortSignal", for an owner that
/// frees the algorithm's context once it is off the signal
/// (dom.abort_algorithms.removeListed): whether `ctx`'s algorithm was still
/// in signal's abort algorithms. Not while the abort steps walk them: they
/// took the list first (`runAbortSteps`), and the walk runs what it took.
/// From the end: an owner removes its most recent algorithms most often (a
/// listener added and removed again), and each `ctx` is listed once.
fn removeListedAlgorithm(instance: *runtime.Instance, ctx: *anyopaque) bool {
    const internal = getInternal(instance) orelse return false;
    var i = internal.abort_algorithms.items.len;
    while (i > 0) {
        i -= 1;
        if (internal.abort_algorithms.items[i].ctx != ctx) continue;
        _ = internal.abort_algorithms.orderedRemove(i);
        return true;
    }
    return false;
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    // Nobody can hold a signal to add an algorithm to before one exists.
    abort_algorithms.install(.{ .add = addAlgorithm, .remove = removeAlgorithm, .remove_listed = removeListedAlgorithm, .create_dependent = createDependentAbortSignal, .signal_abort = signalAbortHook });
}

/// AbortSignal's own construction steps: the generated chain runs
/// EventTarget's first (an AbortSignal is an EventTarget: `abort` is fired at
/// it and heard).
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    _ = args;
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator };
    instance.getState(State).own._internal = internal;
}

/// A new AbortSignal in `ctx`'s realm.
fn newSignal(ctx: runtime.Context) !*runtime.Instance {
    return AbortSignal.init(ctx.allocator, ctx);
}

/// AbortSignal's own teardown: the generated chain runs EventTarget's after it.
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        // A signal freed before script saw it lets the reason waiting for its
        // wrapper go; a collected one's went with the wrapper.
        if (internal.has_reason) engine.forgetTracedChild(instance, reason_slot);
        internal.has_reason = false;
        internal.deinit(internal.allocator);
        state.own._internal = null;
    }
    // NOTE: Do NOT call runtime.Instance.deinit() - GC layer handles slab freeing
}

/// Getter for aborted
///
/// Spec: "return true if this is aborted; otherwise false."
pub fn get_aborted(instance: *runtime.Instance) anyerror!bool {
    const internal = getInternal(instance) orelse return error.InvalidState;
    return internal.aborted;
}

/// Getter for reason
///
/// Spec: "return this's abort reason."
pub fn get_reason(instance: *runtime.Instance) anyerror!runtime.JSValue {
    const internal = getInternal(instance) orelse return error.InvalidState;
    // The signal keeps its reason; the binding gets a hold of its own.
    const reason = reasonOf(instance, internal) orelse return runtime.JSValue.jsUndefined;
    return reason.take();
}

/// Static operation: any(signals)
///
/// Spec: "return the result of creating a dependent abort signal from
/// signals using AbortSignal and the current realm."
///
/// `sequence<AbortSignal>` arrives unconverted; the engine converts it as
/// WebIDL does (any iterable), and each item must be an AbortSignal.
pub fn call_static_any(instance: *runtime.Instance, signals: runtime.JSValue) anyerror!*runtime.Instance {
    const allocator = instance.ctx.allocator;
    const list = try engine.convertToSequenceOfPlatformObjects(instance.ctx, signals, allocator);
    defer allocator.free(list);
    for (list) |signal| {
        if (signal.stateAs(State) == null) return error.TypeError;
    }
    return createDependentAbortSignal(instance.ctx, list);
}

// The default reasons' messages: DOM leaves them to the implementation. Probed
// 2026-11-22 (lane react1): abort() - Chrome "signal is aborted without reason",
// Firefox "The operation was aborted. ", Safari "The operation was aborted.";
// golden rule 2 with all three differing, mechanism by mechanism (the wording
// Firefox's and Safari's, no trailing space Chrome's and Safari's): Safari's
// string. timeout() - Chrome "signal timed out", Firefox and Safari "The
// operation timed out.": theirs. tests/wpt/crane/react1-abort-reason-messages.html.
const default_abort_message = "The operation was aborted.";
const default_timeout_message = "The operation timed out.";

/// End the pending-activity hold `call_static_timeout` took on `signal`.
fn releasePendingActivity(signal: *runtime.Instance) void {
    engine.releasePlatformObject(signal);
}

/// Static operation: abort(reason)
///
/// Spec: "1. Let signal be a new AbortSignal object. 2. Set signal's abort
/// reason to reason if it is given; otherwise to a new "AbortError"
/// DOMException. 3. Return signal."
pub fn call_static_abort(instance: *runtime.Instance, reason: webidl.Opt(runtime.JSValue)) anyerror!*runtime.Instance {
    const signal = try newSignal(instance.ctx);
    const internal = getInternal(signal).?;
    const kept = try reasonOrDefault(signal, if (reason.was_passed) reason.value else runtime.JSValue.jsUndefined, "AbortError", default_abort_message);
    defer kept.release();
    keepReason(signal, internal, kept.value);
    internal.aborted = true;
    return signal;
}

/// Static operation: timeout(milliseconds)
///
/// Spec: "1. Let signal be a new AbortSignal object. 2. Let global be
/// signal's relevant global object. 3. Run steps after a timeout given
/// global, "AbortSignal-timeout", milliseconds, and the following step: queue
/// a global task on the timer task source given global to signal abort given
/// signal and a new "TimeoutError" DOMException. 4. Return signal."
///
/// The timer's steps hold the signal, so it lives until they run whatever
/// script holds of it: a signal nobody references still aborts, and its
/// `abort` listeners still hear it. Blink's AbortSignal says the same through
/// HasPendingActivity(); here it is the engine's pending-activity hold,
/// taken with the timer and released when it fires or is cancelled. Without
/// it a collection freed the signal, and the timer found it gone.
pub fn call_static_timeout(instance: *runtime.Instance, milliseconds: u64) anyerror!*runtime.Instance {
    const signal = try newSignal(instance.ctx);
    const internal = getInternal(signal).?;
    // Before the binding wraps it: the hold is taken by the wrapper. Taken
    // before the timer is armed (lane traceerr1): a keep the engine could
    // not record arms no timer, whose fire would release it.
    engine.keepPlatformObjectAliveChecked(signal) catch |err| {
        signal.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(signal));
        return err;
    };
    const task = internal.allocator.create(TimeoutTask) catch |err| {
        releasePendingActivity(signal);
        signal.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(signal));
        return err;
    };
    task.* = .{ .signal = SignalRef.of(signal), .allocator = internal.allocator, .realm = signal.ctx };
    // Step 3, given a Window: an entry of its map of active timers
    // (dom.window_documents.startTimeoutSteps; browser/Context.zig
    // StepTimer) - held while its document is not fully active, as step 4.1
    // says, and cleared with the map when the document unloads or is
    // destroyed ([ruling keepaudit1-7]).
    switch (window_documents.startTimeoutSteps(signal.ctx, milliseconds, &TimeoutTask.window_steps, task)) {
        .started => |key| {
            task.key = key;
            internal.timeout = task;
            return signal;
        },
        // A Window whose document is gone: step 4.1 waits for a document
        // fully active again, which never comes - nothing is armed, and
        // nothing holds the signal for steps that never run (a timeout of
        // 1e9 ms made in a removed frame would hold it that long otherwise).
        .never => {
            internal.allocator.destroy(task);
            releasePendingActivity(signal);
            return signal;
        },
        .elsewhere => {},
    }
    // Given a worker's global (or a realm with no map of its own): the
    // realm's timer, whose clock stands still while the worker is suspended
    // (html/worker_event_loop.zig SuspendClock: step 4.1's "the worker is
    // not suspended"). Owned by the timer (TimeoutTask's comment says who
    // frees it on every path); 0 also when the timer cannot promise the drop,
    // and then the signal never times out, as with no timer at all.
    const timer = signal.ctx.timer orelse {
        internal.allocator.destroy(task);
        releasePendingActivity(signal);
        return signal;
    };
    task.timer = timer;
    task.id = timer.setTimeoutOwned(milliseconds, &TimeoutTask.fire, task, &TimeoutTask.drop);
    if (task.id == 0) {
        internal.allocator.destroy(task);
        releasePendingActivity(signal);
        return signal;
    }
    internal.timeout = task;
    return signal;
}

/// AbortSignal.timeout()'s timer data. Who frees it, on every path:
/// - given a Window, an entry of its map of active timers (`key`;
///   dom.window_documents.TimeoutSteps): `completed` when its task runs,
///   `cleared` when the map is cleared (its document unloads or is destroyed,
///   its window ends: the hold ends then, while the realm stands), `dropped`
///   when its task or timer is dropped (bytes only);
/// - given a worker's global, its realm's timer (`timer`, `id`): `fire` when
///   it fires, `drop` when the timer manager ends with it armed (its event
///   loop is gone; lane tl1, docs/lessons/architecture-a-task-queued-on-a-
///   loop-that-never-runs-again-leaks-its-data.md);
/// - the signal goes first - collected, or its realm ended: `cancel`, from
///   the signal's teardown. A realm ends before its loop's timers do
///   (Browser.deinit ends the page's realms, then the loop; a worker's thread
///   its realm, its agent, then its loop: WorkerThread.main steps c-e), so
///   the signal has normally gone by then and `cancel` took this path first.
const TimeoutTask = struct {
    signal: SignalRef,
    allocator: std.mem.Allocator,
    /// The signal's realm: its Window's map, or its timer.
    realm: runtime.Context,
    /// Given a Window: its map entry's key (0: none).
    key: usize = 0,
    /// Given a worker's global: the realm's timer and its id.
    timer: ?runtime.TimerInterface = null,
    id: runtime.TimerId = 0,

    const window_steps: window_documents.TimeoutSteps = .{ .completed = completed, .cleared = cleared, .dropped = dropped };

    /// The window's map entry completed: its task runs (step 3's "queue a
    /// global task on the timer task source given global"), with its realm's
    /// document fully active.
    fn completed(data: *anyopaque) void {
        fire(data);
    }

    /// The window's map was cleared before the timeout completed - its
    /// document unloaded or was destroyed, its window ended: HTML "run steps
    /// after a timeout" never completes for a document that is not fully
    /// active again, so the signal never aborts, and the timer's hold on it
    /// ends now, while the realm stands (a removed frame's
    /// AbortSignal.timeout(1e9) lived as long as script held the frame's
    /// Window: lane keepaudit1, queue 245). Blink: the delayed task is on the
    /// destroyed context's task runner, which never runs it, and its
    /// ActiveScriptWrappableManager keeps no wrapper of a destroyed context
    /// (ScriptWrappableIsActive).
    fn cleared(data: *anyopaque) void {
        const task: *TimeoutTask = @ptrCast(@alignCast(data));
        defer task.allocator.destroy(task);
        const signal = task.signal.get() orelse return;
        if (getInternal(signal)) |internal| {
            if (internal.timeout == task) internal.timeout = null;
        }
        releasePendingActivity(signal);
    }

    /// The window's map entry was dropped - its task or timer, with its
    /// window gone or its loop ending: `drop`.
    fn dropped(data: *anyopaque) void {
        drop(data);
    }

    fn fire(data: ?*anyopaque) void {
        const task: *TimeoutTask = @ptrCast(@alignCast(data orelse return));
        defer task.allocator.destroy(task);
        const signal = task.signal.get() orelse return;
        const internal = getInternal(signal) orelse return;
        internal.timeout = null;
        // The timer's steps are the signal's last pending activity; they hold
        // it until they have run.
        defer releasePendingActivity(signal);
        // "Queue a global task on the timer task source given global": the
        // steps run as a task of the signal's realm, entered from the event
        // loop - a worker's realm with its own agent, and its task ended the
        // worker's way. A realm that has gone runs nothing.
        engine.runTaskInRealm(signal.ctx, abortTimedOut, signal) catch {};
    }

    /// The task's steps: signal abort given signal and a new "TimeoutError"
    /// DOMException.
    fn abortTimedOut(data: ?*anyopaque) void {
        const signal: *runtime.Instance = @ptrCast(@alignCast(data orelse return));
        const reason = engine.createDOMException(signal.ctx, "TimeoutError", default_timeout_message) catch return;
        defer reason.release();
        signalAbortWith(signal, reason.value);
    }

    /// The steps never run: a timer manager ended with the timer armed, or
    /// the window's entry was dropped. A signal still there is detached - its
    /// later teardown must not `cancel` a task already freed. Frees memory
    /// and nothing else, as every drop does: the pending-activity hold is the
    /// engine's, and no engine call is made from a loop's end (a worker's
    /// agent has ended by then); the hold goes with the signal's wrapper at
    /// its realm's end.
    fn drop(data: ?*anyopaque) void {
        const task: *TimeoutTask = @ptrCast(@alignCast(data orelse return));
        defer task.allocator.destroy(task);
        const signal = task.signal.get() orelse return;
        const internal = getInternal(signal) orelse return;
        if (internal.timeout == task) internal.timeout = null;
    }

    /// The signal is going: its timer must not fire into it, and nothing
    /// holds it for the timer any more. A window's entry that could not be
    /// taken out has handed this to `dropped` already, which freed it.
    fn cancel(self: *TimeoutTask) void {
        if (self.key != 0) {
            if (!window_documents.cancelTimeoutSteps(self.realm, self.key)) return;
        } else if (self.timer) |timer| {
            _ = timer.clearTimeout(self.id);
        }
        if (self.signal.get()) |signal| releasePendingActivity(signal);
        self.allocator.destroy(self);
    }
};

/// Operation: throwIfAborted
///
/// Spec: "If this is aborted, then throw this's abort reason."
pub fn call_throwIfAborted(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidState;
    if (!internal.aborted) return;
    const reason = reasonOf(instance, internal);
    defer if (reason) |r| r.release();
    try engine.throwValue(instance.ctx, if (reason) |r| r.value else runtime.JSValue.jsUndefined);
    // In flight: the binding leaves it for the calling script.
    return error.ExceptionPending;
}

// ============================================================================
// DOM § 3.3 algorithms other types reach (AbortController, Fetch, Streams)
// ============================================================================

/// `reason` held by the signal, or a new `name` DOMException of its realm
/// when it is undefined - an optional `any` argument not given. OWNED.
fn reasonOrDefault(signal: *runtime.Instance, reason: runtime.JSValue, name: []const u8, message: []const u8) !engine.Owned {
    if (!reason.isUndefined()) return engine.retainValue(signal.ctx, reason);
    return engine.createDOMException(signal.ctx, name, message);
}

/// `dom.abort_algorithms.signalAbort`: `signalAbort`, with the error set a
/// function pointer needs.
fn signalAbortHook(signal: *runtime.Instance, reason: runtime.JSValue) anyerror!void {
    return signalAbort(signal, reason);
}

/// DOM § 3.3 "signal abort", given an optional reason (undefined: not
/// given). AbortController.abort() (through dom.abort_algorithms) and the
/// Streams AbortSteps reach it. The reason is borrowed.
pub fn signalAbort(instance: *runtime.Instance, reason: runtime.JSValue) ImplError!void {
    const internal = getInternal(instance) orelse return error.InvalidState;
    // Step 1: If signal is aborted, then return.
    if (internal.aborted) return;
    // Step 2: Set signal's abort reason to reason if it is given; otherwise
    // to a new "AbortError" DOMException.
    const owned = reasonOrDefault(instance, reason, "AbortError", default_abort_message) catch return error.OutOfMemory;
    defer owned.release();
    signalAbortWith(instance, owned.value);
}

/// "Signal abort" steps 2-6 with the reason decided. `reason` is borrowed;
/// every signal that takes it takes its own handle.
fn signalAbortWith(signal: *runtime.Instance, reason: runtime.JSValue) void {
    const internal = getInternal(signal) orelse return;
    if (internal.aborted) return;
    setReason(signal, internal, reason);

    // Step 3: Let dependentSignalsToAbort be a new list.
    var to_abort: std.ArrayListUnmanaged(SignalRef) = .empty;
    defer to_abort.deinit(internal.allocator);
    // Step 4: For each dependentSignal of signal's dependent signals: if it
    // is not aborted, set its abort reason to signal's abort reason and
    // append it.
    for (internal.dependent_signals.items) |ref| {
        const dependent = ref.get() orelse continue;
        const dependent_internal = getInternal(dependent) orelse continue;
        if (dependent_internal.aborted) continue;
        setReason(dependent, dependent_internal, reason);
        to_abort.append(internal.allocator, ref) catch continue;
    }

    // Step 5: Run the abort steps for signal.
    runAbortSteps(signal);
    // Step 6: For each dependentSignal of dependentSignalsToAbort, run the
    // abort steps for dependentSignal.
    for (to_abort.items) |ref| {
        const dependent = ref.get() orelse continue;
        runAbortSteps(dependent);
    }
}

/// Mark `signal` aborted with its own handle for `reason` (borrowed). A
/// reason the engine cannot hold leaves the signal aborted with undefined.
fn setReason(signal: *runtime.Instance, internal: *InternalState, reason: runtime.JSValue) void {
    internal.aborted = true;
    keepReason(signal, internal, reason);
}

/// DOM § 3.3 "run the abort steps" for `signal`.
fn runAbortSteps(signal: *runtime.Instance) void {
    const internal = getInternal(signal) orelse return;
    // Steps 1-2: For each algorithm of signal's abort algorithms, run it;
    // then empty them. Taken first, so an algorithm that adds or removes one
    // does not disturb this walk.
    var algorithms = internal.abort_algorithms;
    internal.abort_algorithms = .empty;
    defer algorithms.deinit(internal.allocator);
    for (algorithms.items) |algorithm| algorithm.run(algorithm.ctx);

    // Step 3: Fire an event named abort at signal.
    const event = interfaces.Event.call_constructor(
        signal.ctx,
        runtime.DOMString.initInterned("abort"),
        webidl.Opt(dictionaries.EventInit).notPassed(),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    // "Signal abort" step 5 fires an event: trusted (DOM 2.10).
    _ = @import("dom").fire_event.dispatchTrusted(signal, event) catch {};
    event.releaseIfUnwrapped(generation);
}

/// DOM § 3.3 "create a dependent abort signal" from `signals`, using
/// AbortSignal, in `ctx`'s realm.
pub fn createDependentAbortSignal(ctx: runtime.Context, signals: []const *runtime.Instance) !*runtime.Instance {
    // Step 1: Let resultSignal be a new object implementing signalInterface.
    const result = try newSignal(ctx);
    const result_internal = getInternal(result).?;
    const allocator = result_internal.allocator;

    // Step 2: For each signal of signals: if signal is aborted, set
    // resultSignal's abort reason to signal's abort reason and return it.
    for (signals) |signal| {
        const internal = getInternal(signal) orelse continue;
        if (!internal.aborted) continue;
        result_internal.aborted = true;
        if (reasonOf(signal, internal)) |r| {
            defer r.release();
            keepReason(result, result_internal, r.value);
        }
        return result;
    }

    // Step 3: Set resultSignal's dependent to true.
    result_internal.dependent = true;

    // Step 4: For each signal of signals:
    for (signals) |signal| {
        const internal = getInternal(signal) orelse continue;
        if (!internal.dependent) {
            // Step 4.1: If signal's dependent is false, append signal to
            // resultSignal's source signals and resultSignal to signal's
            // dependent signals.
            try link(allocator, result_internal, result, internal, signal);
        } else {
            // Step 4.2: Otherwise, for each sourceSignal of signal's source
            // signals, do the same with sourceSignal. (A source is never
            // aborted - it would have aborted signal - nor dependent.)
            for (internal.source_signals.items) |ref| {
                const source = ref.get() orelse continue;
                const source_internal = getInternal(source) orelse continue;
                try link(allocator, result_internal, result, source_internal, source);
            }
        }
    }
    // Step 5: Return resultSignal.
    return result;
}

/// Append `source` to `result`'s source signals and `result` to `source`'s
/// dependent signals - sets, so each at most once.
fn link(allocator: std.mem.Allocator, result_internal: *InternalState, result: *runtime.Instance, source_internal: *InternalState, source: *runtime.Instance) !void {
    for (result_internal.source_signals.items) |ref| {
        if (ref.get() == source) return;
    }
    try result_internal.source_signals.append(allocator, SignalRef.of(source));
    try source_internal.dependent_signals.append(source_internal.allocator, SignalRef.of(result));
}
