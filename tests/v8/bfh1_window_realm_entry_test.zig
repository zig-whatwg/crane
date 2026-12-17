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

// ============================================================================
// A second agent on the thread: every operation enters the realm's own agent
// ============================================================================
//
// The thread's agent is current for its life (protocol_agents createAgent);
// an agent made while it is current is not the thread's, and is entered per
// call. While a page was entered for its life, the second agent's first page
// kept the second agent's isolate entered too, so an operation that entered
// a realm with whatever isolate was current found the right one. With every
// realm entered per call it must enter the realm's own agent ([ruling
// bfh1-4]): these call each converted site in the second agent's realm while
// the thread's own agent is current.

const v8 = @import("v8");
const ffi = v8.ffi;

/// `body` on a thread of its own (tests/v8 is one process: an earlier file
/// may have left an isolate entered on the main one), where the first agent
/// made is the thread's.
fn runOnThread(comptime body: fn () anyerror!void) !void {
    test_process.start();
    var failure: ?anyerror = null;
    const Run = struct {
        fn main(out: *?anyerror) void {
            body() catch |err| {
                out.* = err;
            };
        }
    };
    const thread = try std.Thread.spawn(.{ .stack_size = 16 * 1024 * 1024 }, Run.main, .{&failure});
    thread.join();
    if (failure) |err| return err;
}

/// The thread's own agent, a second agent made beside it, and a page realm of
/// the second: outside every call the thread's agent is the current isolate.
const TwoAgents = struct {
    own: *protocol.Agent,
    second: *protocol.Agent,
    page: runtime.Context,

    fn open() !TwoAgents {
        const own = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &two_agent_hooks, .allocator = std.heap.c_allocator });
        errdefer protocol.destroyAgent(own);
        const second = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &two_agent_hooks, .allocator = std.heap.c_allocator });
        errdefer protocol.destroyAgent(second);
        const page = try pageRealm(second, .new_window_proxy);
        return .{ .own = own, .second = second, .page = page };
    }

    /// Agents of one thread end in the reverse order of making.
    fn close(self: TwoAgents) void {
        protocol.destroyWindowRealm(self.page, .global_detached);
        protocol.destroyAgent(self.second);
        protocol.destroyAgent(self.own);
    }

    fn ownIsCurrent(self: TwoAgents) !void {
        const own: *ffi.Isolate = @ptrCast(@alignCast(self.own));
        try testing.expectEqual(own, ffi.v8_Isolate_GetCurrent() orelse return error.NoCurrentIsolate);
    }
};

const two_agent_hooks: protocol.HostHooks = .{};

const Reports = struct {
    count: usize = 0,

    /// page_realm's report: runtime.ReportExceptionFn.
    fn report(host: ?*anyopaque, info: *const runtime.ErrorInfo) void {
        _ = info;
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
    }
};

fn callbackInSecondAgent() !void {
    const agents = try TwoAgents.open();
    defer agents.close();
    try agents.ownIsCurrent();
    const callback = try protocol.evaluateClassicScript(agents.page, .{ .utf8 = "globalThis.calls = 0; (function (n) { globalThis.calls += n; })" }, "", null, .{ .report = ignoreReport });
    defer callback.release();
    try agents.ownIsCurrent();
    // WebIDL "invoke a callback function" in the second agent's realm, from
    // outside any call (as the event loop invokes one).
    var reports: Reports = .{};
    try v8.page_realm.invokeCallbackFunction(agents.page, callback.value, .undefined, &.{.{ .number = 2 }}, Reports.report, &reports);
    try testing.expectEqual(@as(usize, 0), reports.count);
    try agents.ownIsCurrent();
    try evaluates(agents.page, "calls", "2");
}

test "a callback is invoked in a second agent's realm while the thread's own agent is current" {
    try runOnThread(callbackInSecondAgent);
}

/// `capability`'s promise as `name` on the page's global, and what it
/// settles to once its reactions run: "fulfilled:<v>" or "rejected:<r>".
fn watch(page: runtime.Context, capability: *const protocol.PromiseCapability, name: []const u8) !void {
    const global = try protocol.evaluateClassicScript(page, .{ .utf8 = "globalThis" }, "", null, .{ .report = ignoreReport });
    defer global.release();
    try protocol.setProperty(page, global.value, name, protocol.capabilityPromise(capability) orelse return error.NoPromise);
}

fn promisesInSecondAgent() !void {
    const agents = try TwoAgents.open();
    defer agents.close();

    var resolved = try protocol.createPromise(agents.page);
    defer protocol.releasePromiseCapability(&resolved);
    var rejected = try protocol.createPromise(agents.page);
    defer protocol.releasePromiseCapability(&rejected);
    var with_object = try protocol.createPromise(agents.page);
    defer protocol.releasePromiseCapability(&with_object);
    try watch(agents.page, &resolved, "resolved");
    try watch(agents.page, &rejected, "rejected");
    try watch(agents.page, &with_object, "withObject");
    // A platform object of the page, kept by its global.
    const target = target: {
        const made = try protocol.evaluateClassicScript(agents.page, .{ .utf8 = "globalThis.target = new EventTarget(); target" }, "", null, .{ .report = ignoreReport });
        defer made.release();
        break :target protocol.convertToPlatformObject(agents.page, made.value) orelse return error.NotAPlatformObject;
    };
    try agents.ownIsCurrent();

    // WebIDL "resolve a promise" (a converted value, and a platform object's
    // wrapper in its relevant realm) and "reject a promise", from outside
    // any call.
    try protocol.resolvePromise(&resolved, .{ .number = 42 });
    try agents.ownIsCurrent();
    try protocol.rejectPromise(&rejected, .{ .number = 7 });
    try agents.ownIsCurrent();
    try protocol.resolvePromise(&with_object, .{ .instance = target });
    try agents.ownIsCurrent();

    try evaluates(agents.page,
        \\globalThis.seen = [];
        \\resolved.then((v) => seen.push('fulfilled:' + v));
        \\rejected.catch((r) => seen.push('rejected:' + r));
        \\withObject.then((o) => seen.push('object:' + (o === target)));
        \\'watching'
    , "watching");
    try evaluates(agents.page, "seen.join()", "fulfilled:42,rejected:7,object:true");
}

test "a promise of a second agent's realm is resolved and rejected while the thread's own agent is current" {
    try runOnThread(promisesInSecondAgent);
}
