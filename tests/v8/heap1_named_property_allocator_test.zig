//! A legacy platform object's named-property interceptors allocate the
//! scratch of a long name from O's Browser - `runtime.allocatorOf(O)`, found
//! from O's address - never from whatever isolate the thread has current
//! (lane heap1, GH #29).
//!
//! Two scratch blocks are made past a stack buffer, in the V8 adapter's
//! interface.zig: the copy of a property key's text (PropertyName.read, a
//! key of 256 UTF-8 bytes or more: `length + 1` bytes, alignment 1), which
//! every named interceptor makes, and the name's UTF-16 copy the own- and
//! prototype-property question reads (NameState, a name over 512 code
//! units: `2 * length` bytes, alignment 2), which the named property
//! visibility algorithm (WebIDL 3.9.7) and the enumerator make. Both asked
//! protocol_agents.currentAllocator(): the CURRENT isolate's agent's
//! allocator, or libc's with none entered - the thread's answer, not O's.
//! An interceptor runs only inside its own isolate's execution (createAgent
//! enters it for the agent's life, realm_entry.enter nests a realm's), so in
//! a Browser that was O's agent; but nothing tied it to O, and an agent made
//! with no allocator of its own (AgentOptions.allocator's default) is libc's.
//!
//! Here the agent's allocator and O's Browser's (the test agent's own scope,
//! `realm_allocator`) are two counting allocators: a key's blocks belong to
//! the second, and none reaches the first.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const protocol = @import("engine");
const interfaces = @import("interfaces");

/// The key script names: 777 'a's - past PropertyName's 256-byte buffer and
/// NameState's 512-unit one.
const key_length = 777;

/// libc, counting the allocations and frees of the two scratch blocks' exact
/// shapes: the key's text (key_length + 1 bytes, alignment 1) and its UTF-16
/// units (2 * key_length bytes, alignment 2). Used on the test's thread only.
const Counting = struct {
    text_allocs: usize = 0,
    text_frees: usize = 0,
    units_allocs: usize = 0,
    units_frees: usize = 0,

    const text_len = key_length + 1;
    const units_len = 2 * key_length;

    fn allocator(self: *Counting) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn count(self: *Counting, len: usize, alignment: std.mem.Alignment, comptime what: enum { alloc, free }) void {
        if (len == text_len and alignment == .@"1") switch (what) {
            .alloc => self.text_allocs += 1,
            .free => self.text_frees += 1,
        };
        if (len == units_len and alignment == .@"2") switch (what) {
            .alloc => self.units_allocs += 1,
            .free => self.units_frees += 1,
        };
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret_addr: usize) ?[*]u8 {
        const self: *Counting = @ptrCast(@alignCast(ctx));
        const memory = std.heap.c_allocator.rawAlloc(len, alignment, ret_addr) orelse return null;
        self.count(len, alignment, .alloc);
        return memory;
    }

    fn resize(_: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) bool {
        return std.heap.c_allocator.rawResize(memory, alignment, new_len, ret_addr);
    }

    fn remap(_: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) ?[*]u8 {
        return std.heap.c_allocator.rawRemap(memory, alignment, new_len, ret_addr);
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret_addr: usize) void {
        const self: *Counting = @ptrCast(@alignCast(ctx));
        self.count(memory.len, alignment, .free);
        std.heap.c_allocator.rawFree(memory, alignment, ret_addr);
    }
};

/// The agent's own allocator: the isolate's, what currentAllocator()
/// answered while it was current.
var agent_allocator: Counting = .{};
/// O's Browser's: the test agent's own scope, every object of its realm is
/// made in (`TestAgent.Options.realm_allocator`).
var scope_allocator: Counting = .{};

/// The test's own agent, ended with the test (test_process.TestAgent).
var test_agent: test_process.TestAgent = .{};

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
        // Made with the allocator its scope frees with (Node's and
        // EventTarget's init assert it).
        return interfaces.Window.init(scope_allocator.allocator(), r) catch null;
    }
};

const Reports = struct {
    count: usize = 0,

    fn report(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
        std.debug.print("reported: {s}\n", .{info.message});
    }

    fn reporter(self: *Reports) protocol.Reporter {
        return .{ .report = report, .host = self };
    }
};

/// A Window realm of the test agent, whose agent and scope allocate through
/// the two counters.
fn windowRealm() !runtime.Context {
    agent_allocator = .{};
    scope_allocator = .{};
    _ = try test_agent.open(.{
        .allocator = agent_allocator.allocator(),
        .realm_allocator = scope_allocator.allocator(),
    });
    return test_agent.windowRealm(&.{
        .agent_cluster_cross_origin_isolated = true,
        .agent = test_agent.agent(),
        .allocator = scope_allocator.allocator(),
        .from_snapshot = false,
        .timer = null,
        .origin = "https://heap1.test",
        .create_global_object = WindowHost.createGlobalObject,
    });
}

fn expectEval(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
    var reports: Reports = .{};
    const got = try protocol.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, reports.reporter());
    defer testing.allocator.free(got);
    try testing.expectEqual(@as(usize, 0), reports.count);
    try testing.expectEqualStrings(expected, got);
}

test "a long named-property key's scratch is O's Browser's, never the current agent's (GH #29)" {
    defer test_agent.close();
    const realm = try windowRealm();
    const agent_before = agent_allocator;
    const scope_before = scope_allocator;

    // DOMStringMap: [LegacyOverrideBuiltIns], a named setter, getter and
    // deleter. The setter and the getter each read the key (PropertyName);
    // the getter's visibility check (3.9.7 step 2), the enumerator and
    // Object.keys' descriptor reads each copy the supported name to UTF-16
    // (NameState).
    try expectEval(realm,
        \\(() => {
        \\  const doc = new Document().implementation.createHTMLDocument('');
        \\  const ds = doc.body.dataset;
        \\  const k = 'a'.repeat(777);
        \\  ds[k] = 'v';
        \\  const got = ds[k];
        \\  const keys = Object.keys(ds);
        \\  const has = k in ds;
        \\  delete ds[k];
        \\  const gone = ds[k];
        \\  return [got, keys.length, keys[0] === k, has, gone].join();
        \\})()
    , "v,1,true,true,");

    // None reached the agent's allocator...
    try testing.expectEqual(agent_before.text_allocs, agent_allocator.text_allocs);
    try testing.expectEqual(agent_before.units_allocs, agent_allocator.units_allocs);
    // ...each was O's Browser's, and given back to it.
    const text_allocs = scope_allocator.text_allocs - scope_before.text_allocs;
    const units_allocs = scope_allocator.units_allocs - scope_before.units_allocs;
    try testing.expect(text_allocs >= 4);
    try testing.expect(units_allocs >= 2);
    try testing.expectEqual(text_allocs, scope_allocator.text_frees - scope_before.text_frees);
    try testing.expectEqual(units_allocs, scope_allocator.units_frees - scope_before.units_frees);
}

test "the V8 adapter has no allocator of the thread's current isolate: protocol_agents.currentAllocator is gone (GH #29)" {
    // Its three callers - the scratch above - take O's Browser's now; what
    // asks "whichever isolate is current" for an owner's memory is not an
    // owner, and with none entered it was libc's.
    // hasdecl: v8.protocol_agents is src/runtime/engines/v8/protocol_agents.zig, whose
    // currentAllocator was pub; the probe pins that no pub one comes back (a private one
    // would reach no caller outside that file).
    try testing.expect(!@hasDecl(v8.protocol_agents, "currentAllocator"));
}
