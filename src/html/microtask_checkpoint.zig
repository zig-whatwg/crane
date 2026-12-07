//! HTML 8.1.7 "perform a microtask checkpoint", host steps 4 and 5.
const std = @import("std");
const invariant = @import("invariant");
const engine = @import("engine");
const AgentHost = @import("html_core").agent_host.AgentHost;
const rejected_promises = @import("rejected_promises.zig");

pub fn afterMicrotaskCheckpoint(host: ?*anyopaque, agent: *engine.Agent) void {
    invariant.assert(host != null, @src());
    const state: *AgentHost = @ptrCast(@alignCast(host.?));
    // Step 4: notify about rejected promises before deactivating transactions.
    rejected_promises.afterMicrotaskCheckpoint(host, agent);
    // Step 5: cleanup Indexed Database transactions, even for an empty queue.
    state.indexeddb_cleanup.cleanup();
    // Step 6 (ClearKeptObjects) follows in the engine's checkpoint, and step
    // 7 (the performing flag) is the engine's.
    // Step 8: record timing info for microtask checkpoint (Long Animation
    // Frames). Its place after ClearKeptObjects is unobservable: it runs no
    // script and keeps no object.
    @import("dom").script_timing.recordTimingInfoForMicrotaskCheckpoint(&state.script_timing);
}
