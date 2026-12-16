//! [memory_limit] An agent whose script reaches its memory limit is killed,
//! never the process (GH #418, lane oom418; [ruling oom418-1]).
//!
//! HTML 8.1.4.5 "Killing scripts": "User agents may impose resource
//! limitations on scripts, for example CPU quotas, memory limits ... When a
//! script exceeds a limit, the user agent may ... abort the script without an
//! exception". The limit is the isolate's old-generation ceiling
//! (engine.AgentOptions.memory_limit, or V8's own, sized from the machine's
//! memory). V8 names the moment it is reached: before it ends the process
//! with "Reached heap limit" or "Ineffective mark-compacts near heap limit"
//! (15.7.112.43 src/heap/heap.cc Heap::CheckHeapLimitReached and
//! Heap::CheckIneffectiveMarkCompact), it calls the NEWEST near-heap-limit
//! callback (Heap::InvokeNearHeapLimitCallback: near_heap_limit_callbacks_.
//! back()), and a limit returned above the current one is applied and the
//! end skipped. Its OOM error handler is no way out: V8 runs it and then
//! FATALs ("API fatal error handler returned after process out of memory",
//! src/api/api.cc V8::FatalProcessOutOfMemory), which is why Blink's
//! ReportV8OOMError only records crash keys and calls OOM_CRASH
//! (chromium third_party/blink/renderer/bindings/core/v8/v8_initializer.cc).
//!
//! The design is Node's for a Worker, the in-process model (v24.12.0
//! src/node_worker.cc Worker::NearHeapLimit, src/env.cc Environment::ExitEnv;
//! MIT - reproduced, not copied): at the callback, Isolate::TerminateExecution
//! (thread-safe: it only sets the stack guard's flag) and the host told, and
//! the limit raised by a bounded step so the collection in progress - and
//! the unwinding after it - can finish; then nothing of the agent's runs
//! again (Node's can_call_into_js(false)). Chrome has no in-process answer to
//! copy: a renderer's isolates share its process, and an OOM anywhere in it
//! ends the renderer (worker_backing_thread.cc installs no callback).
//!
//! What "nothing runs again" is here, since a TryCatch at call depth zero
//! clears a termination (api.cc TryCatch::~TryCatch) and V8 would run the
//! next script:
//! - every "prepare to run script" of the agent fails (protocol_scripts),
//!   as HTML's "check if we can run script" returns "do not run";
//! - every callback invocation refuses to call (protocol_callbacks
//!   CallbackRealm.runnable: nothing called, thrown or reported);
//! - no microtask checkpoint and no engine task runs (protocol_agents);
//! - no abort's end withdraws the termination (protocol_agents
//!   endInterruptedAbort*, resumeScripts);
//! - the agent's end asks the termination again before its final
//!   checkpoints, so V8 deletes the queues unrun (MicrotaskQueue::
//!   RunMicrotasks with execution terminating) - the runaway chain is
//!   never restarted inside the teardown.
//!
//! One case it cannot reach: script the debugger runs while it has the agent
//! paused (Runtime.evaluate inside the pause's nested loop). V8 postpones
//! every interrupt for as long as a pause lasts (15.7.112.43 src/debug/
//! debug.h DebugScope: a PostponeInterruptsScope member), the termination
//! with them, so such a script runs on past every raise and V8 ends the
//! process - as Chrome's renderer would end. Any other runaway, a debugged
//! agent's included, is killed.
//!
//! The limit is also the agent's share of the process's one
//! pointer-compression cage (cage_budget.zig; GH #422): every agent's
//! ceiling is a grant from one budget, taken at its start (`grantAtStart`),
//! asked for again at the callback before any kill (`askMore`), charged for
//! its young generation after every collection, and given back at its end -
//! so agents together can never exhaust the 4 GiB they share. The agent the
//! budget cannot hold is the one that asked, killed here as at its own
//! limit.
//!
//! The flag lives on the agent's record (`AgentRecord.memory_limit`): the
//! callback's data is the record, never a global. The callback runs on the
//! agent's own thread, inside the collection that found the limit, with the
//! isolate entered.

const std = @import("std");
const engine = @import("engine");
const ffi = @import("ffi.zig");
const cage_budget = @import("cage_budget.zig");
const protocol_agents = @import("protocol_agents.zig");
const builtin = @import("builtin");

const log = std.log.scoped(.memory_limit);

/// How much each call of the callback raises the limit: Node's
/// kExtraHeapAllowance (src/node_worker.cc Worker::NearHeapLimit: "Give the
/// current GC some extra leeway to let it finish rather than crash hard").
pub const raise_step: usize = 16 * 1024 * 1024;

/// How many times the limit is raised, at most. A killed agent runs no
/// script, so what it allocates after the kill is the unwinding, the host's
/// end of it and the teardown's - bounded; a native loop that allocates on
/// the engine's heap without an interrupt check (one long built-in) could
/// still reach the raised limit again. Past this, the callback leaves the
/// limit as it is and V8 ends the process, as without the callback - the
/// last resort, never reached by any runaway the tests drive.
pub const max_raises: u8 = 4;

/// An agent's memory-limit state, a field of its record.
pub const State = struct {
    /// The agent is killed for good: its script reached its limit, or its
    /// host ended it (engine.killAgent, `markKilled`: a shutdown, as a
    /// browser terminates a renderer). Written by the callback on the
    /// agent's thread, or by the host's kill from any thread before it asks
    /// the termination; read on the agent's thread at every script entry
    /// and before every withdrawal of a termination.
    exceeded: std.atomic.Value(bool) = .init(false),
    /// How many times the callback raised the limit (`max_raises`).
    raises: u8 = 0,
    /// The callback is installed on the isolate (`install`).
    installed: bool = false,
    /// [cage budget] What the agent holds of the process's budget
    /// (cage_budget.zig), while `installed`: its old generation's ceiling
    /// and its young generation's charge. Written on the agent's thread
    /// only: at its start, in the callback and in a collection's epilogue.
    old_ceiling: usize = 0,
    young_charge: usize = 0,
    /// The young generation's most: V8's MaxReserved less the old
    /// generation's ceiling, fixed for the isolate's life.
    young_max: usize = 0,
    /// The old generation's ceiling past which no grant goes: the agent's
    /// own limit (AgentOptions.memory_limit), or V8's.
    cap: usize = 0,
    /// The callbacks' data (the agent's record), which taking the epilogue
    /// off names again.
    data: ?*anyopaque = null,

    pub inline fn isExceeded(self: *const State) bool {
        return self.exceeded.load(.monotonic);
    }
};

/// engine.killAgent's half of the state (protocol_agents.killAgent): the
/// agent is killed for good, as at its limit, but the host is not told - it
/// asked. Any thread, before the termination is asked, so that whatever
/// would withdraw that termination on the agent's thread already reads the
/// agent as killed: the agent's thread takes the termination under V8's
/// ExecutionAccess lock, which the asking thread took after this store, so
/// the monotonic reads after it see the store. A later limit finds it
/// killed and tells no one.
pub fn markKilled(state: *State) void {
    state.exceeded.store(true, .release);
}

/// What the callback needs of the agent, found from its data: the record's
/// isolate, its hook and host, and this state. Passed by the record so this
/// file does not name AgentRecord's other fields.
pub const Agent = struct {
    isolate: *ffi.Isolate,
    hooks: *const engine.HostHooks,
    host: ?*anyopaque,
    state: *State,
};

/// [cage budget] What an agent takes of the process's budget at its start:
/// its old generation's ceiling (`old`, the isolate's ResourceConstraints
/// max_old_generation_size), its young generation's charge, and its cap.
pub const Grant = struct {
    old: usize,
    young: usize,
    cap: usize,
};

/// [cage budget] The start of an agent whose own limit is `memory_limit`
/// (null: V8's): its share of what the budget has free, at most V8's own ceiling
/// and at least the floor (cage_budget.startOld). When the budget cannot
/// give even the floor, the other agents are nudged (their collections give
/// back what their ceilings hold above their live heaps) and the start
/// waits for them, up to cage_budget.admission_wait_ns; null after that -
/// the agent is not made (createAgent's OutOfMemory). On the thread making
/// the agent, outside any collection.
pub fn grantAtStart(memory_limit: ?usize) ?Grant {
    const budget = cage_budget.process();
    const cap = memory_limit orelse cage_budget.v8_default_old_bytes;
    const young = cage_budget.startYoung(cage_budget.buildMaxYoung());
    const floor = @min(cap, cage_budget.floor_old_bytes);
    const slice_ns: u64 = 100 * std.time.ns_per_ms;
    var waited: u64 = 0;
    while (true) {
        const seen = budget.changes.load(.acquire);
        const start = cage_budget.startOld(cap, budget.grantedBytes(), budget.capacityBytes());
        if (budget.take(start + young)) return .{ .old = start, .young = young, .cap = cap };
        if (floor < start and budget.take(floor + young)) return .{ .old = floor, .young = young, .cap = cap };
        budget.markShort();
        if (waited >= cage_budget.admission_wait_ns) break;
        if (protocol_agents.nudgeAgents(null)) _ = budget.nudges.fetchAdd(1, .monotonic);
        budget.waitForGive(seen, slice_ns);
        waited += slice_ns;
    }
    log.warn("an agent was not made: the process's JavaScript heap budget ({d} MiB) holds no start for it", .{budget.capacityBytes() >> 20});
    return null;
}

/// [cage budget] Give back a grant no agent took (createAgent failed).
pub fn giveBack(grant: Grant) void {
    cage_budget.process().reclaimed(grant.old + grant.young);
}

/// Install the callback on `isolate`, with `data` (the agent's record, from
/// which `agentOf` finds an `Agent`), and the agent's `grant` with it: the
/// state holds the grant from here on, and a collection's epilogue keeps its
/// young generation's charge. On the agent's thread, once.
pub fn install(isolate: *ffi.Isolate, state: *State, data: *anyopaque, comptime agentOf: fn (*anyopaque) Agent, grant: Grant) void {
    state.old_ceiling = grant.old;
    state.young_charge = grant.young;
    state.cap = grant.cap;
    state.data = data;
    var heap_size_limit: usize = 0;
    var used: usize = 0;
    ffi.v8_Isolate_HeapSizeLimit(isolate, &heap_size_limit, &used);
    state.young_max = heap_size_limit -| grant.old;
    // The young generation as V8 made it: the start's charge was the build's.
    _ = chargeYoung(cage_budget.process(), state, ffi.v8_Isolate_YoungSemispace(isolate), true);
    ffi.v8_Isolate_AddNearHeapLimitCallback(isolate, Callback(agentOf).call, data);
    ffi.v8_Isolate_AddCollectionEpilogue(isolate, Callback(agentOf).afterCollection, data);
    state.installed = true;
}

/// Take the callback off `isolate` - before its record goes, which is its
/// data - and give the agent's grant back. The limit stays where the
/// callback last put it (heap_limit 0: V8's RemoveNearHeapLimitCallback
/// restores nothing), so the agent's last collections have the room its
/// raises gave.
pub fn uninstall(isolate: *ffi.Isolate, state: *State, comptime agentOf: fn (*anyopaque) Agent) void {
    if (!state.installed) return;
    // A test build checks here, in the middle of the agent's end - its end
    // began (`ending`), its isolate not yet disposed - that a nudge skips it
    // (tests/v8/oom422_cage_budget_test.zig reads the counts).
    if (builtin.is_test) cage_budget.process().noteEndingNudge(protocol_agents.nudgeable(isolate));
    state.installed = false;
    ffi.v8_Isolate_RemoveCollectionEpilogue(isolate, Callback(agentOf).afterCollection, state.data);
    ffi.v8_Isolate_RemoveNearHeapLimitCallback(isolate, Callback(agentOf).call, 0);
    cage_budget.process().reclaimed(state.old_ceiling + state.young_charge);
    state.old_ceiling = 0;
    state.young_charge = 0;
}

/// [cage budget] Charge the young generation at `semispace` (V8's figure for
/// its semispaces' capacity) and one growth step: what it can commit before
/// V8 can grow it again. `force`: take it whatever the budget says (the
/// agent's start, whose charge was the build's estimate). Whether the charge
/// was taken; false - the budget cannot hold the agent's next step, and the
/// agent is the asker.
fn chargeYoung(budget: *cage_budget.Budget, state: *State, semispace: usize, force: bool) bool {
    const young = cage_budget.youngCharge(cage_budget.semispacePages(semispace), state.young_max);
    if (young > state.young_charge) {
        const more = young - state.young_charge;
        if (force) {
            _ = budget.granted.fetchAdd(more, .acq_rel);
        } else if (!budget.take(more)) {
            // Short: the next full collection of an agent whose ceiling is
            // far over its live heap gives back, and the step comes out of
            // the overdraft meanwhile; past that too, this agent is the
            // asker. No nudge: a young step is small and frequent.
            budget.markShort();
            if (budget.takeOverdrawn(more, more) != more) return false;
        }
    } else budget.give(state.young_charge - young);
    state.young_charge = young;
    return true;
}

/// [cage budget] The agent at its ceiling `current` asks the budget for
/// more: twice it (cage_budget.raiseTarget), or what is free if that is
/// worth having; the new ceiling, or null - the budget cannot hold it, and
/// the agent is the asker.
fn askMore(state: *State, isolate: *ffi.Isolate, current: usize) ?usize {
    const budget = cage_budget.process();
    _ = budget.asks.fetchAdd(1, .monotonic);
    const target = cage_budget.raiseTarget(@max(current, state.old_ceiling), state.cap, budget.grantedBytes(), budget.capacityBytes());
    if (target <= state.old_ceiling) return null;
    const want = target - state.old_ceiling;
    var got = budget.takeUpTo(want, cage_budget.min_raise_bytes);
    // Short: the other agents give back what their ceilings hold above
    // their live heaps; this ask, inside a collection, cannot wait for
    // them, so it takes from the overdraft meanwhile - past that too, this
    // agent is the asker the budget cannot hold.
    if (got < want) {
        budget.markShort();
        if (protocol_agents.nudgeAgents(isolate)) _ = budget.nudges.fetchAdd(1, .monotonic);
        if (got == 0) got = budget.takeOverdrawn(want, cage_budget.min_raise_bytes);
    }
    if (got == 0) return null;
    state.old_ceiling += got;
    if (state.old_ceiling <= current) return null;
    return state.old_ceiling;
}

/// The agent is killed for good: the termination asked, and the host told
/// once (record and post only).
fn kill(agent: Agent, current_heap_limit: usize, initial_heap_limit: usize) void {
    ffi.v8_Isolate_TerminateExecution(agent.isolate);
    if (!agent.state.exceeded.swap(true, .monotonic)) {
        log.info("an agent's script reached its memory limit ({d} MiB of heap; {d} MiB at the start; the process's budget {d} of {d} MiB granted): the agent is killed (HTML 8.1.4.5), not the process", .{ current_heap_limit >> 20, initial_heap_limit >> 20, cage_budget.process().grantedBytes() >> 20, cage_budget.process().capacityBytes() >> 20 });
        // Record and post only (HostHooks.scriptExceededMemoryLimit).
        if (agent.hooks.scriptExceededMemoryLimit) |hook| hook(agent.host, @ptrCast(agent.isolate));
    }
}

/// Re-install the callback on top of any added after it - the inspector's
/// (V8Debugger::enable adds its own near-heap-limit callback, which V8 would
/// call instead of this one: V8 calls only the newest). Its own entry is
/// taken off and added again, so it is the newest. No-op when not installed.
pub fn raiseAbove(isolate: *ffi.Isolate, state: *State, data: *anyopaque, comptime agentOf: fn (*anyopaque) Agent) void {
    if (!state.installed) return;
    ffi.v8_Isolate_RemoveNearHeapLimitCallback(isolate, Callback(agentOf).call, 0);
    ffi.v8_Isolate_AddNearHeapLimitCallback(isolate, Callback(agentOf).call, data);
}

/// The near-heap-limit callback: V8's NearHeapLimitCallback shape.
pub fn Callback(comptime agentOf: fn (*anyopaque) Agent) type {
    return struct {
        pub fn call(data: ?*anyopaque, current_heap_limit: usize, initial_heap_limit: usize) callconv(.c) usize {
            const agent = agentOf(data.?);
            const state = agent.state;
            // [cage budget] Below its own limit, the agent asks the budget
            // first; granted, it goes on with the higher ceiling.
            if (state.installed and !state.isExceeded()) {
                if (askMore(state, agent.isolate, current_heap_limit)) |limit| return limit;
            }
            // The termination again on every call: one that has unwound
            // (V8 ends it at call depth zero) is asked anew while anything
            // of the agent still allocates. Its raises come out of the
            // budget's headroom, never a grant.
            kill(agent, current_heap_limit, initial_heap_limit);
            if (state.raises >= max_raises) return current_heap_limit;
            state.raises += 1;
            return current_heap_limit +| raise_step;
        }

        /// [cage budget] After every scavenge and full collection, on the
        /// agent's thread (V8's GC epilogue): the young generation charged
        /// at its new size and one growth step - V8 grows it only at a
        /// collection (heap.cc ExpandNewSpaceSize), so this runs before it
        /// can grow again, and an agent whose step the budget cannot hold
        /// is killed; and, while the budget is short, after a full
        /// collection, a ceiling over eight times the live heap lowered to
        /// four times it (cage_budget.reclaimTarget; Heap::RestoreHeapLimit through
        /// RemoveNearHeapLimitCallback, as V8's inspector restores its own
        /// raise: src/inspector/v8-debugger.cc V8Debugger::disable), the
        /// rest given back. A nudge (cage_budget.zig) asks exactly this
        /// collection of an idle agent.
        pub fn afterCollection(isolate: *ffi.Isolate, gc_type: c_int, _: c_int, data: ?*anyopaque) callconv(.c) void {
            const agent = agentOf(data.?);
            const state = agent.state;
            if (!state.installed or state.isExceeded()) return;
            if (!chargeYoung(cage_budget.process(), state, ffi.v8_Isolate_YoungSemispace(isolate), false)) {
                kill(agent, state.old_ceiling, state.old_ceiling);
                return;
            }
            if (gc_type & ffi.gc_type_mark_sweep_compact == 0) return;
            const budget = cage_budget.process();
            if (!budget.isShort()) return;
            var heap_size_limit: usize = 0;
            var used: usize = 0;
            ffi.v8_Isolate_HeapSizeLimit(isolate, &heap_size_limit, &used);
            const target = cage_budget.reclaimTarget(state.old_ceiling, used, state.cap) orelse return;
            ffi.v8_Isolate_RemoveNearHeapLimitCallback(isolate, call, target);
            ffi.v8_Isolate_AddNearHeapLimitCallback(isolate, call, data);
            ffi.v8_Isolate_HeapSizeLimit(isolate, &heap_size_limit, &used);
            const lowered = heap_size_limit -| state.young_max;
            if (lowered >= state.old_ceiling) return;
            budget.reclaimed(state.old_ceiling - lowered);
            state.old_ceiling = lowered;
        }
    };
}

test "a young generation's step past the budget takes the overdraft and marks it short, without a nudge; past the overdraft the agent is the asker" {
    const mib = cage_budget.mib;
    var budget: cage_budget.Budget = .{ .capacity = .init(320 * mib) };
    try std.testing.expect(budget.take(320 * mib));
    var state: State = .{ .installed = true, .young_max = 24 * mib, .young_charge = 6 * mib };
    const nudges = budget.nudges.load(.monotonic);
    // V8 grew the semispaces to 2 MiB: the next step is three spaces of
    // 4 MiB, 6 MiB more - out of the overdraft (320 / 32 = 10 MiB).
    try std.testing.expect(chargeYoung(&budget, &state, 2 * mib, false));
    try std.testing.expectEqual(@as(usize, 12 * mib), state.young_charge);
    try std.testing.expectEqual(@as(usize, 326 * mib), budget.grantedBytes());
    try std.testing.expect(budget.isShort());
    try std.testing.expectEqual(nudges, budget.nudges.load(.monotonic));
    // 4 MiB semispaces: 12 MiB more, past the 4 the overdraft has left.
    try std.testing.expect(!chargeYoung(&budget, &state, 4 * mib, false));
    try std.testing.expectEqual(@as(usize, 12 * mib), state.young_charge);
    // A young generation that shrinks gives back without answering the
    // shortage.
    try std.testing.expect(chargeYoung(&budget, &state, 1 * mib, false));
    try std.testing.expectEqual(@as(usize, 6 * mib), state.young_charge);
    try std.testing.expect(budget.isShort());
}
