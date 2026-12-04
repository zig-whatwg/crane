//! An agent's own tables allocate with its allocator - its Browser's heap -
//! and nothing else (lane hardfix2; audit report-B L3).
//!
//! Three of the agent record's tables - its teardown holds
//! (wrapper_cache.TeardownHolds), its isolated worlds (protocol_worlds.
//! AgentWorlds) and its realms (context_manager.Realms) - kept an optional
//! allocator and, when it was unset, fell back to whatever
//! protocol_agents.currentAllocator() answered: the current isolate's
//! allocator, or libc's with none entered (deleted since, with its last
//! callers: lane heap1, tests/v8/heap1_named_property_allocator_test.zig).
//! createAgent sets all three, so the fallback ran nowhere today - but
//! nothing kept it so, and an allocation
//! that took it would leave the hardened heap without a word (and be freed
//! by another allocator than the one that made it). The allocator is now the
//! record's, given at its making, and the compiler checks every record gets
//! one: these pin it.

const std = @import("std");
const testing = std.testing;
const v8 = @import("v8");

const AgentRecord = v8.protocol_agents.AgentRecord;

/// Whether `T`'s `allocator` field is a plain `std.mem.Allocator` with no
/// default - so no value of `T` can be made without naming one.
fn takesItsAllocator(comptime T: type) bool {
    const info = @typeInfo(T).@"struct";
    inline for (info.field_names, info.field_types, info.field_attrs) |name, field_type, attrs| {
        if (comptime std.mem.eql(u8, name, "allocator"))
            return field_type == std.mem.Allocator and attrs.default_value_ptr == null;
    }
    return false;
}

/// Whether the agent record's field `name` has no default: createAgent must
/// make it, with the agent's allocator.
fn recordMakesIt(comptime name: []const u8) bool {
    const info = @typeInfo(AgentRecord).@"struct";
    inline for (info.field_names, info.field_attrs) |field_name, attrs| {
        if (comptime std.mem.eql(u8, field_name, name)) return attrs.default_value_ptr == null;
    }
    return false;
}

test "the agent's teardown holds, worlds and realms each take the agent's allocator, with no fallback (report-B L3)" {
    try testing.expect(takesItsAllocator(v8.wrapper_cache_mod.TeardownHolds));
    try testing.expect(takesItsAllocator(@FieldType(AgentRecord, "worlds")));
    try testing.expect(takesItsAllocator(v8.context_manager.Realms));
    // The record's tables are made by createAgent, never defaulted.
    try testing.expect(recordMakesIt("teardown_holds"));
    try testing.expect(recordMakesIt("worlds"));
    try testing.expect(recordMakesIt("realms"));
}
