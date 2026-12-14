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
//! The flag lives on the agent's record (`AgentRecord.memory_limit`): the
//! callback's data is the record, never a global. The callback runs on the
//! agent's own thread, inside the collection that found the limit, with the
//! isolate entered.

const std = @import("std");
const engine = @import("engine");
const ffi = @import("ffi.zig");
const cage_budget = @import("cage_budget.zig");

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
    /// The agent's script reached its limit: it is killed for good. Written
    /// by the callback on the agent's thread; read on the agent's thread at
    /// every script entry (an atomic for the reads a host might make from
    /// elsewhere later; monotonic is enough on one thread).
    exceeded: std.atomic.Value(bool) = .init(false),
    /// How many times the callback raised the limit (`max_raises`).
    raises: u8 = 0,
    /// The callback is installed on the isolate (`install`).
    installed: bool = false,

    pub inline fn isExceeded(self: *const State) bool {
        return self.exceeded.load(.monotonic);
    }
};

/// What the callback needs of the agent, found from its data: the record's
/// isolate, its hook and host, and this state. Passed by the record so this
/// file does not name AgentRecord's other fields.
pub const Agent = struct {
    isolate: *ffi.Isolate,
    hooks: *const engine.HostHooks,
    host: ?*anyopaque,
    state: *State,
};

/// Install the callback on `isolate`, with `data` (the agent's record, from
/// which `agentOf` finds an `Agent`). On the agent's thread, once.
pub fn install(isolate: *ffi.Isolate, state: *State, data: *anyopaque, comptime agentOf: fn (*anyopaque) Agent) void {
    // [cage budget] The budget is there; no agent takes a grant of it yet.
    _ = cage_budget.process();
    ffi.v8_Isolate_AddNearHeapLimitCallback(isolate, Callback(agentOf).call, data);
    state.installed = true;
}

/// Take the callback off `isolate` - before its record goes, which is its
/// data. The limit stays where the callback last put it (heap_limit 0: V8's
/// RemoveNearHeapLimitCallback restores nothing), so the agent's last
/// collections have the room its raises gave.
pub fn uninstall(isolate: *ffi.Isolate, state: *State, comptime agentOf: fn (*anyopaque) Agent) void {
    if (!state.installed) return;
    state.installed = false;
    ffi.v8_Isolate_RemoveNearHeapLimitCallback(isolate, Callback(agentOf).call, 0);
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
            // The termination again on every call: one that has unwound
            // (V8 ends it at call depth zero) is asked anew while anything
            // of the agent still allocates.
            ffi.v8_Isolate_TerminateExecution(agent.isolate);
            if (!state.exceeded.swap(true, .monotonic)) {
                log.info("an agent's script reached its memory limit ({d} MiB of heap; {d} MiB at the start): the agent is killed (HTML 8.1.4.5), not the process", .{ current_heap_limit >> 20, initial_heap_limit >> 20 });
                // Record and post only (HostHooks.scriptExceededMemoryLimit).
                if (agent.hooks.scriptExceededMemoryLimit) |hook| hook(agent.host, @ptrCast(agent.isolate));
            }
            if (state.raises >= max_raises) return current_heap_limit;
            state.raises += 1;
            return current_heap_limit +| raise_step;
        }
    };
}
