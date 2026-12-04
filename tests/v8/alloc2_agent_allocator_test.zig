//! The V8 adapter's allocator for an agent has no libc path (lane alloc2,
//! queue 169; [ruling alloc2-1]).
//!
//! What the adapter allocates for an agent comes from the allocator the
//! agent was made with (AgentOptions.allocator: a Browser's or worker's heap
//! general allocator, its hardened heap), found by
//! protocol_agents.allocatorOf(isolate): the isolate's slot 0, or the
//! agent's record while the slot is empty. Two paths led out of that heap
//! to libc's malloc, neither reached in a Browser:
//!
//! - AgentOptions.allocator defaulted to std.heap.c_allocator, so an agent
//!   made with no allocator of its own silently allocated from libc;
//! - allocatorOf's slow path answered std.heap.c_allocator for an isolate
//!   createAgent did not make - a test's own, and the snapshot generator's
//!   SnapshotCreator isolate, whose template registry was libc's.
//!
//! Now the field has no default (a createAgent without an allocator does
//! not compile), and the slow path's lookup (protocol_agents.
//! agentAllocatorOf) answers null for such an isolate: allocatorOf then
//! panics, in every build mode, naming the isolate - there is no allocator
//! to answer, and a fallback would be the libc path again. A panic ends the
//! process, so these tests pin the lookup it follows; the panic itself was
//! shown on the pool once (the lane's merge report). An isolate createAgent
//! did not make gets its allocator explicitly
//! (isolate_allocator.initIsolateAllocator), and the lookup answers that.
//!
//! RED at d0241a75c (main before the lane): AgentOptions.allocator has a
//! default; protocol_agents has no agentAllocatorOf.

const std = @import("std");
const testing = std.testing;
const engine = @import("engine");
const v8 = @import("v8");
const ffi = v8.ffi;
const test_process = @import("test_process.zig");

const protocol_agents = v8.protocol_agents;

/// libc, under an identity of its own: what an agent made with it, or an
/// isolate given it, answers is recognisably this allocator.
const Own = struct {
    marker: u8 = 0,

    fn allocator(self: *Own) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn alloc(_: *anyopaque, len: usize, alignment: std.mem.Alignment, ret_addr: usize) ?[*]u8 {
        return std.heap.c_allocator.rawAlloc(len, alignment, ret_addr);
    }

    fn resize(_: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) bool {
        return std.heap.c_allocator.rawResize(memory, alignment, new_len, ret_addr);
    }

    fn remap(_: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) ?[*]u8 {
        return std.heap.c_allocator.rawRemap(memory, alignment, new_len, ret_addr);
    }

    fn free(_: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret_addr: usize) void {
        std.heap.c_allocator.rawFree(memory, alignment, ret_addr);
    }
};

fn expectSame(expected: std.mem.Allocator, actual: std.mem.Allocator) !void {
    try testing.expectEqual(expected.ptr, actual.ptr);
    try testing.expectEqual(expected.vtable, actual.vtable);
}

// hasdecl: v8.protocol_agents is src/runtime/engines/v8/protocol_agents.zig;
// agentAllocatorOf is pub there once the lane's fix is in, absent before it.
const has_lookup = @hasDecl(protocol_agents, "agentAllocatorOf");

test "AgentOptions.allocator has no default: an agent is made only with the allocator its owner gives" {
    // A field with no default value: `engine.createAgent(.{ .can_block = ...,
    // .from_snapshot = ..., .hooks = ... })` naming no allocator is a compile
    // error, so no caller gets libc's by leaving it out.
    const info = @typeInfo(engine.AgentOptions).@"struct";
    inline for (info.field_names, info.field_attrs) |name, attrs| {
        if (comptime std.mem.eql(u8, name, "allocator")) {
            try testing.expect(attrs.default_value_ptr == null);
            return;
        }
    }
    return error.NoAllocatorField;
}

test "an isolate createAgent did not make has no agent allocator: the lookup answers null, never libc's" {
    if (comptime !has_lookup) return error.NoAgentAllocatorLookup;
    test_process.start();
    // A test's own isolate, never entered: no slot 0, no record.
    const isolate = ffi.v8_Isolate_New() orelse return error.IsolateCreationFailed;
    defer ffi.v8_Isolate_Dispose(isolate);
    try testing.expect(protocol_agents.agentAllocatorOf(isolate) == null);

    // Given its allocator explicitly, as a test's own isolate that the
    // adapter allocates for is: the lookup answers that one.
    var own: Own = .{};
    try v8.isolate_allocator.initIsolateAllocator(isolate, own.allocator(), false);
    try expectSame(own.allocator(), protocol_agents.agentAllocatorOf(isolate).?);
    try expectSame(own.allocator(), protocol_agents.allocatorOf(isolate));
    v8.isolate_allocator.deinitIsolateAllocator(isolate);
    try testing.expect(protocol_agents.agentAllocatorOf(isolate) == null);
}

test "an agent's allocator is the one it was made with: from the isolate's slot, and from its record while the slot is empty" {
    var own: Own = .{};
    var test_agent: test_process.TestAgent = .{};
    defer test_agent.close();
    const isolate = try test_agent.open(.{ .allocator = own.allocator() });
    try expectSame(own.allocator(), protocol_agents.allocatorOf(isolate));
    if (comptime has_lookup) try expectSame(own.allocator(), protocol_agents.agentAllocatorOf(isolate).?);

    // The slot empty - as while createAgent has not yet installed it, or
    // when installing it failed - the agent's record answers.
    v8.isolate_allocator.deinitIsolateAllocator(isolate);
    defer v8.isolate_allocator.initIsolateAllocator(isolate, own.allocator(), false) catch @panic("alloc2: the isolate's allocator was not put back");
    try testing.expect(v8.isolate_allocator.getIsolateAllocator(isolate) == null);
    try expectSame(own.allocator(), protocol_agents.allocatorOf(isolate));
    if (comptime has_lookup) try expectSame(own.allocator(), protocol_agents.agentAllocatorOf(isolate).?);
}
