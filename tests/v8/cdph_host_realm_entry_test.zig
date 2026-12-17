//! Host-opened tabs (lane cdph, the host API): a parentless realm the host
//! makes for a tab beside its first page is entered only for the calls that
//! run in it, as a frame's and a popup's are, so two tabs never stack entered
//! contexts and either can end first. Since lane bfh1 ([ruling bfh1-2]) the
//! first page's realm is entered per call too: every Window realm is
//! (engine.createWindowRealm; tests/v8/bfh1_window_realm_entry_test.zig).
//!
//! What is observable through the protocol: outside script the entry realm
//! (engine.entryRealm, V8's entered context) is none; script runs in each
//! tab's realm whichever ended before it.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const protocol = @import("engine");
const interfaces = @import("interfaces");

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

fn tabRealm(agent: *protocol.Agent) !runtime.Context {
    return protocol.createWindowRealm(&.{
        .agent_cluster_cross_origin_isolated = false,
        .agent = agent,
        .allocator = std.heap.c_allocator,
        .from_snapshot = false,
        .timer = null,
        .origin = "https://example.test",
        .create_global_object = WindowHost.createGlobalObject,
    });
}

fn ignoreReport(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
    _ = host;
    _ = info;
}

fn evaluates(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
    const result = try protocol.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = ignoreReport });
    defer testing.allocator.free(result);
    try testing.expectEqualStrings(expected, result);
}

test "a host tab's realm is entered per call: outside script no realm is entered" {
    test_process.start();
    const no_hooks: protocol.HostHooks = .{};
    const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .allocator = std.heap.c_allocator });
    defer protocol.destroyAgent(agent);

    const tab = try tabRealm(agent);
    defer protocol.destroyWindowRealm(tab, .global_detached);
    try testing.expect(protocol.entryRealm() == null);
    // Script still runs in it: each call enters it. (Its Window is a bare
    // one, with no associated Document: `document` reads undefined here.)
    try evaluates(tab, "(globalThis instanceof Window) + ',' + (1 + 1)", "true,2");
    try testing.expect(protocol.entryRealm() == null);
}

test "two host tabs end in creation order beside the first page, which is entered per call too" {
    test_process.start();
    const no_hooks: protocol.HostHooks = .{};
    const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .allocator = std.heap.c_allocator });
    defer protocol.destroyAgent(agent);

    // The Browser's first page: entered per call, as every realm is.
    const page = try tabRealm(agent);
    defer protocol.destroyWindowRealm(page, .global_detached);
    try testing.expect(protocol.entryRealm() == null);

    const first = try tabRealm(agent);
    const second = try tabRealm(agent);
    // No realm is left entered outside script.
    try testing.expect(protocol.entryRealm() == null);

    try evaluates(first, "globalThis.which = 'first'; which", "first");
    try evaluates(second, "globalThis.which = 'second'; which", "second");

    // The first tab ends while the second lives - the order two stacked
    // entered contexts could not end in.
    protocol.destroyWindowRealm(first, .global_detached);
    try testing.expect(protocol.entryRealm() == null);
    try evaluates(second, "which", "second");
    try evaluates(page, "typeof which", "undefined");
    protocol.destroyWindowRealm(second, .global_detached);
    try testing.expect(protocol.entryRealm() == null);
}

test "host tabs alone, with no first page beside them, make and end in any order" {
    test_process.start();
    const no_hooks: protocol.HostHooks = .{};
    const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .allocator = std.heap.c_allocator });
    defer protocol.destroyAgent(agent);

    var tabs: [4]runtime.Context = undefined;
    for (&tabs) |*tab| tab.* = try tabRealm(agent);
    try testing.expect(protocol.entryRealm() == null);
    // Ends 1, 3, 0, 2: no order is required.
    for ([_]usize{ 1, 3, 0, 2 }) |index| {
        try evaluates(tabs[index], "'ok'", "ok");
        protocol.destroyWindowRealm(tabs[index], .global_detached);
        try testing.expect(protocol.entryRealm() == null);
    }
}
