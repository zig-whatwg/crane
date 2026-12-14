//! A session of the engine's inspector taken up again in another agent
//! (engine.inspectorSessionState, engine.inspectorConnectWithState; GH #420):
//! what Chrome's renderer does with a DevTools session's saved state when
//! the session is attached to a new renderer - a crashed tab's reload
//! (content/browser/devtools/devtools_session.cc AttachToAgent passes
//! session_state_cookie_; V8's V8InspectorSessionImpl restores its agents
//! from it: V8RuntimeAgentImpl::restore tells executionContextsCleared,
//! enables, makes the group's contexts known and adds its bindings again).
//! The harness is inspector_bridge_test.zig's.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const dom = @import("dom");
const v8 = @import("v8");
const test_process = @import("test_process.zig");

const supported = engine.capabilities.inspector_protocol != .unsupported;

const Host = struct {
    fn window(r: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
        return interfaces.Window.init(testing.allocator, r) catch null;
    }
};

const Ignored = struct {
    fn report(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}
    const reporter: engine.Reporter = .{ .report = report, .host = null };
};

fn eval(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, Ignored.reporter);
}

/// What a session's channel received, in order.
const Received = struct {
    messages: std.ArrayListUnmanaged([]u8) = .empty,

    fn send(host: ?*anyopaque, message: []const u8) void {
        const self: *Received = @ptrCast(@alignCast(host.?));
        const copy = testing.allocator.dupe(u8, message) catch return;
        self.messages.append(testing.allocator, copy) catch testing.allocator.free(copy);
    }

    fn channel(self: *Received) engine.InspectorChannel {
        return .{ .context = self, .send = send };
    }

    fn deinit(self: *Received) void {
        for (self.messages.items) |m| testing.allocator.free(m);
        self.messages.deinit(testing.allocator);
    }

    fn clear(self: *Received) void {
        for (self.messages.items) |m| testing.allocator.free(m);
        self.messages.clearRetainingCapacity();
    }

    /// The first message containing every one of `needles`, if any.
    fn find(self: *const Received, needles: []const []const u8) ?[]const u8 {
        outer: for (self.messages.items) |m| {
            for (needles) |needle| if (std.mem.indexOf(u8, m, needle) == null) continue :outer;
            return m;
        }
        return null;
    }

    fn expectFound(self: *const Received, needles: []const []const u8) !void {
        if (self.find(needles) == null) {
            std.debug.print("no message with all of {any}; received:\n", .{needles});
            for (self.messages.items) |m| std.debug.print("  {s}\n", .{m});
            return error.TestExpectedMessage;
        }
    }
};

/// A page whose realm has an HTML document, in an agent of the test's own.
const Page = struct {
    own_runtime: test_process.OwnRuntime,
    browser: *runtime.BrowserScope,
    agent: *engine.Agent,
    realm: runtime.Context,

    fn make() !Page {
        return makeWith(&.{});
    }

    /// With the agent's host hooks (BORROWED for the page's life). The agent
    /// has no host object: the agent's host is html's own (custom element
    /// reactions read it as html's AgentHost), so a test's hooks keep their
    /// state elsewhere.
    fn makeWith(hooks: *const engine.HostHooks) !Page {
        test_process.start();
        const own_runtime = test_process.OwnRuntime.begin(testing.allocator);
        errdefer own_runtime.end();
        const browser = try testing.allocator.create(runtime.BrowserScope);
        errdefer testing.allocator.destroy(browser);
        browser.* = runtime.BrowserScope.init(testing.allocator);
        errdefer browser.deinit();
        const agent = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = hooks, .allocator = testing.allocator });
        errdefer engine.destroyAgent(agent);
        const realm = try engine.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = testing.allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .browser_scope = browser,
            .create_global_object = Host.window,
        });
        const record = realm.getRealm() orelse return error.NoWindow;
        const window: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return error.NoWindow));
        const document = try interfaces.Document.init(testing.allocator, realm);
        try dom.document_internals.setDocumentType(document, .html);
        dom.window_globals.setDocument(window, document);
        dom.document_browsing_context.setWindow(document, window);
        const made = try eval(realm, "document.appendChild(document.createElement('html')); document.documentElement.appendChild(document.createElement('body')); 'ok'");
        testing.allocator.free(made);
        return .{ .own_runtime = own_runtime, .browser = browser, .agent = agent, .realm = realm };
    }

    fn end(self: *Page) void {
        engine.destroyWindowRealm(self.realm, .global_detached);
        engine.destroyAgent(self.agent);
        self.browser.deinit();
        testing.allocator.destroy(self.browser);
        self.own_runtime.end();
    }
};

const main_aux = "{\"isDefault\":true,\"type\":\"default\",\"frameId\":\"0123456789ABCDEF0123456789ABCDEF\"}";

fn registerMain(page: *Page) !i64 {
    return engine.inspectorContextCreated(&.{ .realm = page.realm, .group = 1, .origin = "https://example.test", .aux_data = main_aux, .is_default = true });
}

fn restoredInAnotherAgent() !void {
    var state: []u8 = &.{};
    defer testing.allocator.free(state);
    {
        var first = try Page.make();
        defer first.end();
        var received: Received = .{};
        defer received.deinit();
        const session = try engine.inspectorConnect(first.agent, 1, received.channel());
        _ = try registerMain(&first);
        engine.inspectorDispatch(session, "{\"id\":1,\"method\":\"Runtime.enable\"}");
        engine.inspectorDispatch(session, "{\"id\":2,\"method\":\"Runtime.addBinding\",\"params\":{\"name\":\"probeBinding\"}}");
        try received.expectFound(&.{"\"id\":2"});
        state = try engine.inspectorSessionState(session, testing.allocator);
        engine.inspectorDisconnect(session);
    }
    try testing.expect(state.len > 0);
    var second = try Page.make();
    defer second.end();
    var received: Received = .{};
    defer received.deinit();
    const id = try registerMain(&second);
    const session = try engine.inspectorConnectWithState(second.agent, 1, received.channel(), state);
    defer engine.inspectorDisconnect(session);
    // Runtime was enabled: cleared, then the new agent's context, with no
    // Runtime.enable sent.
    try received.expectFound(&.{"Runtime.executionContextsCleared"});
    try received.expectFound(&.{ "Runtime.executionContextCreated", "https://example.test" });
    var cleared_at: ?usize = null;
    var created_at: ?usize = null;
    for (received.messages.items, 0..) |m, i| {
        if (cleared_at == null and std.mem.indexOf(u8, m, "Runtime.executionContextsCleared") != null) cleared_at = i;
        if (created_at == null and std.mem.indexOf(u8, m, "Runtime.executionContextCreated") != null) created_at = i;
    }
    try testing.expect(cleared_at.? < created_at.?);
    var buffer: [32]u8 = undefined;
    try testing.expect(std.mem.indexOf(u8, received.find(&.{"Runtime.executionContextCreated"}).?, try std.fmt.bufPrint(&buffer, "\"id\":{d}", .{id})) != null);
    // Its binding too.
    const kind = try eval(second.realm, "typeof probeBinding");
    defer testing.allocator.free(kind);
    try testing.expectEqualStrings("function", kind);
}

test "a session's state taken up in another agent: Runtime enabled again - executionContextsCleared, then the new agent's contexts - and its bindings added again, with no command sent" {
    if (supported) try restoredInAnotherAgent() else return error.SkipZigTest;
}

fn notEnabledStaysQuiet() !void {
    var state: []u8 = &.{};
    defer testing.allocator.free(state);
    {
        var first = try Page.make();
        defer first.end();
        var received: Received = .{};
        defer received.deinit();
        const session = try engine.inspectorConnect(first.agent, 1, received.channel());
        _ = try registerMain(&first);
        state = try engine.inspectorSessionState(session, testing.allocator);
        engine.inspectorDisconnect(session);
    }
    var second = try Page.make();
    defer second.end();
    var received: Received = .{};
    defer received.deinit();
    _ = try registerMain(&second);
    const session = try engine.inspectorConnectWithState(second.agent, 1, received.channel(), state);
    defer engine.inspectorDisconnect(session);
    try testing.expectEqual(@as(usize, 0), received.messages.items.len);
}

test "a session that enabled nothing is taken up silently" {
    if (supported) try notEnabledStaysQuiet() else return error.SkipZigTest;
}
