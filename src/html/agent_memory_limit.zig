//! The memory limit of a Browser's worker agents (GH #418): the value of
//! BrowserConfig.js_memory_limit, kept as a supplement of the Browser's scope
//! so that each worker agent the Browser starts is made with it
//! (engine.AgentOptions.memory_limit), as its window agent is - Chrome's
//! --js-flags=--max-old-space-size sizes every isolate of a renderer, its
//! workers' included.
//!
//! It holds a value, never a pointer into another agent's state, and it is
//! read once, when each worker agent is made (worker_host). Written once, by
//! Browser.init, before the Browser's first agent exists. A worker whose
//! realm is made in its Profile's scope (a shared or service worker the
//! Profile hosts) reads the Profile's scope, which has none: it gets the
//! engine's own ceiling.

const std = @import("std");
const runtime = @import("runtime");

pub const AgentMemoryLimit = struct {
    /// Bytes; null: the engine's own ceiling.
    bytes: ?usize = null,

    pub fn init(_: std.mem.Allocator) AgentMemoryLimit {
        return .{};
    }

    pub fn deinit(_: *AgentMemoryLimit) void {}
};

/// The memory limit for a worker agent made in `scope`, or null for the
/// engine's own ceiling.
pub fn forWorkersOf(scope: *runtime.BrowserScope) ?usize {
    const limit = scope.existing(AgentMemoryLimit) orelse return null;
    return limit.bytes;
}
