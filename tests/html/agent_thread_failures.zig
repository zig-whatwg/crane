//! A Browser's memory for a test that injects allocation failures, or keeps
//! its own unlocked records, through the allocator it gives `Browser.init`
//! (GitHub #524).
//!
//! The Browser's other threads allocate from that memory by contract: its
//! network thread does, from the first settle on (the default favicon fetch,
//! icon_loading.DefaultFaviconTask -> AsyncFetch.start). That holds whether
//! the test asks for `.general_memory = .host` or not: without `.host` the
//! general memory is still the given allocator wherever the platform or the
//! heap's rung has no Crane pools (a ThreadSanitizer build's, for one).
//! std.testing.FailingAllocator keeps its counts, its index and its failure
//! flag with no lock, so it is safe on one thread only: ThreadSanitizer
//! reported a data race in FailingAllocator.free between the agent's thread
//! and the network thread (GitHub #524). And a round's i-th allocation could
//! be a network-thread allocation, so which allocation a round failed
//! depended on timing.
//!
//! So the routing here: an allocation on the agent's thread - the one that
//! made the router, makes the Browser and turns its loop - goes through the
//! test's allocator; any other thread's goes straight to the thread-safe
//! allocator under it. A mutex around the FailingAllocator was not chosen
//! (lane idle2, bindfix2, 4511c53bf): oom_round arms, reads and disarms its
//! fields without a lock, and failures would still land on other threads by
//! timing. Every round's i-th allocation is then the same one run to run.
//!
//! A block can change threads: what the agent's thread allocated may be freed
//! on another, and the other way round. Each such free goes to the allocator
//! its thread routes to, and every route ends in the same thread-safe
//! allocator, so the block is freed correctly; only the agent-thread
//! allocator's own counts (FailingAllocator.deallocations, freed_bytes) miss
//! it, and no test here reads those of a Browser's memory.

const std = @import("std");

/// Route `agent`'s allocations to the agent's thread alone: every other
/// thread's go to `others`, which must be thread-safe and must be (or sit
/// under) the allocator `agent` forwards to.
pub const AgentThreadOnly = struct {
    agent: std.mem.Allocator,
    others: std.mem.Allocator,
    thread: std.Thread.Id,

    /// On the agent's thread: the thread that makes the Browser.
    pub fn init(agent: std.mem.Allocator, others: std.mem.Allocator) AgentThreadOnly {
        return .{ .agent = agent, .others = others, .thread = std.Thread.getCurrentId() };
    }

    /// Must not move once called: the allocator points into it.
    pub fn allocator(self: *AgentThreadOnly) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn route(ctx: *anyopaque) std.mem.Allocator {
        const self: *AgentThreadOnly = @ptrCast(@alignCast(ctx));
        return if (std.Thread.getCurrentId() == self.thread) self.agent else self.others;
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret: usize) ?[*]u8 {
        return route(ctx).rawAlloc(len, alignment, ret);
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) bool {
        return route(ctx).rawResize(memory, alignment, new_len, ret);
    }

    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) ?[*]u8 {
        return route(ctx).rawRemap(memory, alignment, new_len, ret);
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret: usize) void {
        route(ctx).rawFree(memory, alignment, ret);
    }
};

/// The common case: a FailingAllocator over `parent` (thread-safe) on the
/// agent's thread, `parent` alone on every other. The test arms `failing`
/// (oom_round, or its own fields) and gives the Browser `allocator()`.
pub const AgentThreadFailures = struct {
    failing: std.testing.FailingAllocator,
    parent: std.mem.Allocator,
    thread: std.Thread.Id,

    /// On the agent's thread: the thread that makes the Browser.
    pub fn init(parent: std.mem.Allocator, config: std.testing.FailingAllocator.Config) AgentThreadFailures {
        return .{ .failing = .init(parent, config), .parent = parent, .thread = std.Thread.getCurrentId() };
    }

    /// Must not move once called: the allocator points into it.
    pub fn allocator(self: *AgentThreadFailures) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn route(ctx: *anyopaque) std.mem.Allocator {
        const self: *AgentThreadFailures = @ptrCast(@alignCast(ctx));
        return if (std.Thread.getCurrentId() == self.thread) self.failing.allocator() else self.parent;
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret: usize) ?[*]u8 {
        return route(ctx).rawAlloc(len, alignment, ret);
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) bool {
        return route(ctx).rawResize(memory, alignment, new_len, ret);
    }

    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) ?[*]u8 {
        return route(ctx).rawRemap(memory, alignment, new_len, ret);
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret: usize) void {
        route(ctx).rawFree(memory, alignment, ret);
    }
};
