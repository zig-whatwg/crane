//! Every Window realm is entered per call (lane bfh1, GitHub #534, [ruling
//! bfh1-2]): the host's page as a frame's, a popup's and a host tab's are, so
//! no realm is the agent's entered realm for its life. A page the
//! back/forward cache keeps and the page that replaced it are two top-level
//! realms of one agent that end, and run script, in any order: a page
//! entered for its life under a later one could only be exited out of the
//! order V8 allows (V8 exits contexts only in the reverse order of entering
//! them). Blink enters a context for each task and callback and for nothing
//! longer (bindings/core/v8 ScriptState::Scope, around every V8 call into a
//! frame); the agent's thread keeps its isolate current for the agent's life
//! (protocol_agents createAgent), never through a realm.
//!
//! What is observable through the protocol: outside script the entry realm
//! (engine.entryRealm, V8's entered context) and the current realm are null,
//! whatever realms live; script runs in each realm whichever ended first.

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

/// A top-level page's realm, made with the options a Browser's page passes
/// beyond the required ones: none - whatever the default is.
fn pageRealm(agent: *protocol.Agent, global_this: protocol.GlobalThis) !runtime.Context {
    return protocol.createWindowRealm(&.{
        .agent_cluster_cross_origin_isolated = false,
        .agent = agent,
        .allocator = std.heap.c_allocator,
        .from_snapshot = false,
        .timer = null,
        .origin = "https://example.test",
        .global_this = global_this,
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

/// Outside script: no realm entered, none current.
fn noRealmEntered() !void {
    try testing.expect(protocol.entryRealm() == null);
    try testing.expect(protocol.currentRealm() == null);
}

/// The realms a test made and has not ended: whatever a failed check leaves
/// alive ends in the reverse order of making, the one order every entry rule
/// can end them in, so a red run leaves the process as it found it.
const Live = struct {
    realms: [4]?runtime.Context = .{ null, null, null, null },

    fn add(self: *Live, realm: runtime.Context) usize {
        for (&self.realms, 0..) |*slot, index| if (slot.* == null) {
            slot.* = realm;
            return index;
        };
        @panic("bfh1_window_realm_entry_test: more than four live realms");
    }

    fn end(self: *Live, index: usize) void {
        const realm = self.realms[index] orelse return;
        self.realms[index] = null;
        protocol.destroyWindowRealm(realm, .global_detached);
    }

    fn endAll(self: *Live) void {
        var index = self.realms.len;
        while (index > 0) {
            index -= 1;
            self.end(index);
        }
    }
};

test "a page's realm made with the default options is entered per call: outside script no realm is entered" {
    test_process.start();
    const no_hooks: protocol.HostHooks = .{};
    const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .allocator = std.heap.c_allocator });
    defer protocol.destroyAgent(agent);

    var live: Live = .{};
    defer live.endAll();
    const page = live.add(try pageRealm(agent, .new_window_proxy));
    try noRealmEntered();
    // Script still runs in it: each call enters it, and leaves it.
    try evaluates(live.realms[page].?, "(globalThis instanceof Window) + ',' + (6 * 7)", "true,42");
    try noRealmEntered();
}

test "a kept page and the page that replaced it end in either order, each running script while the other lives" {
    test_process.start();
    const no_hooks: protocol.HostHooks = .{};
    const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .allocator = std.heap.c_allocator });
    defer protocol.destroyAgent(agent);

    var live: Live = .{};
    defer live.endAll();
    // The page the cache keeps, and the next page's realm - a new
    // WindowProxy, as a navigation that keeps its page in the cache makes -
    // made while the first lives.
    const kept = live.add(try pageRealm(agent, .new_window_proxy));
    try evaluates(live.realms[kept].?, "globalThis.which = 'kept'; which", "kept");
    const next = live.add(try pageRealm(agent, .new_window_proxy));
    try noRealmEntered();
    try evaluates(live.realms[next].?, "globalThis.which = 'next'; which", "next");
    // Shown again: the kept page runs script while the next one lives.
    try evaluates(live.realms[kept].?, "which", "kept");
    try noRealmEntered();

    // Evicted: the older page ends first - the order a page entered for its
    // life under the next one could not end in.
    live.end(kept);
    try noRealmEntered();
    try evaluates(live.realms[next].?, "which", "next");

    // And the other order: a third page, then the second ends before it.
    const third = live.add(try pageRealm(agent, .new_window_proxy));
    try evaluates(live.realms[third].?, "typeof which", "undefined");
    live.end(next);
    try noRealmEntered();
    try evaluates(live.realms[third].?, "6 * 7", "42");
    live.end(third);
    try noRealmEntered();
}

test "a page's next document's realm, made around its WindowProxy, is entered per call too" {
    test_process.start();
    const no_hooks: protocol.HostHooks = .{};
    const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .allocator = std.heap.c_allocator });
    defer protocol.destroyAgent(agent);

    // Ended in the order a navigation ends them, on every path: the first
    // document's realm is detached by the navigation, then the page goes -
    // and the second realm's end ends the first's if the collector has not.
    var first: ?runtime.Context = null;
    var second: ?runtime.Context = null;
    defer {
        if (first) |realm| protocol.destroyWindowRealm(realm, .global_detached);
        if (second) |realm| protocol.destroyWindowRealm(realm, .global_detached);
    }
    first = try pageRealm(agent, .new_window_proxy);
    try evaluates(first.?, "globalThis.which = 'first'; which", "first");
    // HTML "create and initialize a Document object" step 7: a navigation
    // that makes a new Window keeps the navigable's WindowProxy.
    second = try pageRealm(agent, .{ .window_proxy_of = first.? });
    try noRealmEntered();
    try evaluates(second.?, "typeof which", "undefined");
    try noRealmEntered();
    protocol.destroyWindowRealm(first.?, .global_detached);
    first = null;
    try noRealmEntered();
    try evaluates(second.?, "6 * 7", "42");
}
