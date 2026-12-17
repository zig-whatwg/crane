//! The engine protocol's Long Animation Frames operations on V8 (lane loaf1;
//! the integrator's design approval, 11:12 AM ET 2026-11-28):
//! - `functionDefinitionLocation` ("apply source location": where a
//!   function was defined, through bound functions; nothing past the URL for
//!   a muted script);
//! - `ClassicScriptOptions.evaluation_starting` (HTML "run a classic script"
//!   step 3, between creating and evaluating the script);
//! - HostHooks `recordTimingInfoForUserCallback` (WebIDL "invoke a callback
//!   function" / "call a user object's operation", with the identifier the
//!   caller gave - a Promise-returning callback's too) and
//!   `recordTimingInfoForPromiseResolver` (WebIDL "resolve / reject a
//!   promise").
//!
//! The values are made as the bindings make them: functions from script,
//! inline primitives, a bound function, a callback interface object.
//!
//! The file shares tests/v8's process: it starts the engine as any file may
//! (initializeEngine is idempotent), makes its own agent, and leaves no
//! isolate entered that it entered.

const std = @import("std");
const testing = std.testing;
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const v8 = @import("v8");
const protocol = @import("engine");
const interfaces = @import("interfaces");

const page_url = "https://example.test/page.html";

/// What the hooks saw.
const Host = struct {
    /// The realm's global (OWNED by the test while set), to tell whether the
    /// script or callback ran yet.
    global: ?runtime.JSValue = null,
    realm: ?runtime.Context = null,

    user_callbacks: usize = 0,
    identifier_buffer: [64]u8 = undefined,
    identifier_len: usize = 0,
    callback_realm: ?runtime.Context = null,
    /// The name of the function the hook was handed, read in the hook.
    name_buffer: [64]u8 = undefined,
    name_len: usize = 0,
    /// Whether the callback had run when the hook was called.
    ran_before_hook: bool = false,

    resolvers: usize = 0,
    resolver_kind: ?protocol.PromiseResolverKind = null,
    resolver_realm: ?runtime.Context = null,

    const hooks: protocol.HostHooks = .{
        .recordTimingInfoForUserCallback = userCallback,
        .recordTimingInfoForPromiseResolver = promiseResolver,
    };

    fn userCallback(host: ?*anyopaque, relevant_realm: runtime.Context, identifier: []const u8, callback: runtime.JSValue) void {
        const self: *Host = @ptrCast(@alignCast(host.?));
        self.user_callbacks += 1;
        self.identifier_len = @min(identifier.len, self.identifier_buffer.len);
        @memcpy(self.identifier_buffer[0..self.identifier_len], identifier[0..self.identifier_len]);
        self.callback_realm = relevant_realm;
        self.name_len = 0;
        if (protocol.functionDefinitionLocation(relevant_realm, callback, testing.allocator) catch null) |location| {
            defer location.deinit(testing.allocator);
            self.name_len = @min(location.name.len, self.name_buffer.len);
            @memcpy(self.name_buffer[0..self.name_len], location.name[0..self.name_len]);
        }
        self.ran_before_hook = self.ran();
    }

    fn promiseResolver(host: ?*anyopaque, realm: runtime.Context, kind: protocol.PromiseResolverKind) void {
        const self: *Host = @ptrCast(@alignCast(host.?));
        self.resolvers += 1;
        self.resolver_kind = kind;
        self.resolver_realm = realm;
    }

    /// Whether `globalThis.ran` exists: what every callback and script here
    /// sets when it runs.
    fn ran(self: *const Host) bool {
        const global = self.global orelse return false;
        return protocol.hasProperty(self.realm.?, global, "ran") catch false;
    }

    fn seenIdentifier(self: *const Host) []const u8 {
        return self.identifier_buffer[0..self.identifier_len];
    }

    fn seenName(self: *const Host) []const u8 {
        return self.name_buffer[0..self.name_len];
    }
};

const Reports = struct {
    count: usize = 0,

    fn report(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
        _ = info;
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
    }

    fn reporter(self: *Reports) protocol.Reporter {
        return .{ .report = report, .host = self };
    }
};

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

/// An agent of its own with `host`'s hooks, and a Window realm.
const Page = struct {
    agent: *protocol.Agent,
    realm: runtime.Context,
    global: protocol.Owned,

    fn open(host: *Host) !Page {
        test_process.start();
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &Host.hooks, .host = host, .allocator = std.heap.c_allocator });
        errdefer protocol.destroyAgent(agent);
        const realm = try protocol.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .create_global_object = WindowHost.createGlobalObject,
        });
        errdefer protocol.destroyWindowRealm(realm, .global_detached);
        const global = try evalIn(realm, "globalThis");
        host.global = global.value;
        host.realm = realm;
        return .{ .agent = agent, .realm = realm, .global = global };
    }

    fn close(self: Page, host: *Host) void {
        host.global = null;
        self.global.release();
        protocol.destroyWindowRealm(self.realm, .global_detached);
        protocol.destroyAgent(self.agent);
    }

    fn eval(self: Page, source: []const u8) !protocol.Owned {
        return evalIn(self.realm, source);
    }
};

fn evalIn(realm: runtime.Context, source: []const u8) !protocol.Owned {
    var reports: Reports = .{};
    const owned = try protocol.evaluateClassicScript(realm, .{ .utf8 = source }, page_url, null, reports.reporter());
    try testing.expectEqual(@as(usize, 0), reports.count);
    return owned;
}

fn locationOf(page: Page, source: []const u8) !?protocol.FunctionDefinitionLocation {
    const value = try page.eval(source);
    defer value.release();
    return protocol.functionDefinitionLocation(page.realm, value.value, testing.allocator);
}

test "functionDefinitionLocation: a named function's URL, name, character position and 1-based line and column" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    // "\n  (function named() {})": the function's source starts at the
    // keyword `function`, offset 4, line 2, column 4.
    const location = (try locationOf(page, "\n  (function named() {})")) orelse return error.NoLocation;
    defer location.deinit(testing.allocator);
    try testing.expectEqualStrings(page_url, location.url);
    try testing.expect(!location.muted_errors);
    try testing.expectEqualStrings("named", location.name);
    try testing.expect(location.char_position > 0);
    try testing.expectEqual(@as(i64, 2), location.line);
    try testing.expect(location.column > 1);
}

test "functionDefinitionLocation: a bound function is located at its target, through every binding" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    // loaf-source-location.html "bound functions", and
    // loaf-bound-function-opaque-sanitization.html's double binding.
    const location = (try locationOf(page, "(function my_bound_function() {}).bind({}).bind(null)")) orelse return error.NoLocation;
    defer location.deinit(testing.allocator);
    try testing.expectEqualStrings("my_bound_function", location.name);
    try testing.expectEqualStrings(page_url, location.url);
    try testing.expectEqual(@as(i64, 1), location.line);
}

test "functionDefinitionLocation: an anonymous function has the empty name, not one inferred from its binding" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    // V8's Function::GetName, as Blink reads it: an arrow assigned to a
    // property has no name of its own here ("inferred" names are V8's
    // GetInferredName, which Blink does not read).
    const location = (try locationOf(page, "var holder = {}; holder.f = [() => {}][0]; holder.f")) orelse return error.NoLocation;
    defer location.deinit(testing.allocator);
    try testing.expectEqualStrings("", location.name);
    try testing.expect(location.char_position >= 0);
}

test "functionDefinitionLocation: a function of a muted script has its URL and nothing else" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    var reports: Reports = .{};
    try protocol.runClassicScriptWithOptions(page.realm, .{ .utf8 = "globalThis.hidden = function secret() {};" }, "https://cross.test/opaque.js", .{ .muted_errors = true }, reports.reporter());
    try testing.expectEqual(@as(usize, 0), reports.count);
    const location = (try locationOf(page, "hidden")) orelse return error.NoLocation;
    defer location.deinit(testing.allocator);
    try testing.expect(location.muted_errors);
    try testing.expectEqualStrings("https://cross.test/opaque.js", location.url);
    try testing.expectEqualStrings("", location.name);
    try testing.expectEqual(@as(i64, -1), location.char_position);
    try testing.expectEqual(@as(i64, -1), location.line);
    try testing.expectEqual(@as(i64, -1), location.column);
}

test "functionDefinitionLocation: null for a builtin, an object, and inline values" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    // Defined in no script: a builtin.
    try testing.expectEqual(@as(?protocol.FunctionDefinitionLocation, null), try locationOf(page, "Math.max"));
    // Not a function.
    try testing.expectEqual(@as(?protocol.FunctionDefinitionLocation, null), try locationOf(page, "({ handleEvent() {} })"));
    // The binding's inline forms.
    try testing.expectEqual(@as(?protocol.FunctionDefinitionLocation, null), try protocol.functionDefinitionLocation(page.realm, runtime.JSValue.fromNumber(5), testing.allocator));
    try testing.expectEqual(@as(?protocol.FunctionDefinitionLocation, null), try protocol.functionDefinitionLocation(page.realm, .undefined, testing.allocator));
    try testing.expectEqual(@as(?protocol.FunctionDefinitionLocation, null), try protocol.functionDefinitionLocation(page.realm, .null, testing.allocator));
}

/// `ClassicScriptOptions.evaluation_starting`'s steps: how often they ran,
/// and whether the script had run by then.
const Starting = struct {
    host: *Host,
    calls: usize = 0,
    ran_before: bool = false,

    fn steps(data: ?*anyopaque) void {
        const self: *Starting = @ptrCast(@alignCast(data.?));
        self.calls += 1;
        self.ran_before = self.host.ran();
    }
};

test "evaluation_starting runs once, after the script is created and before it is evaluated - parsed or not" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    var starting: Starting = .{ .host = &host };
    var reports: Reports = .{};
    try protocol.runClassicScriptWithOptions(page.realm, .{ .utf8 = "globalThis.ran = true;" }, page_url, .{ .evaluation_starting = .{ .steps = Starting.steps, .data = &starting } }, reports.reporter());
    try testing.expectEqual(@as(usize, 1), starting.calls);
    try testing.expect(!starting.ran_before);
    try testing.expect(host.ran());

    // A parse error: run a classic script step 3 precedes step 6, which
    // throws it.
    var broken: Starting = .{ .host = &host };
    try testing.expectError(error.ExceptionReported, protocol.runClassicScriptWithOptions(page.realm, .{ .utf8 = "this does not parse" }, page_url, .{ .evaluation_starting = .{ .steps = Starting.steps, .data = &broken } }, reports.reporter()));
    try testing.expectEqual(@as(usize, 1), broken.calls);
    try testing.expectEqual(@as(usize, 1), reports.count);
}

test "recordTimingInfoForUserCallback: a raw invocation hands the hook its identifier, the function's realm and the function, before the call" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    const function = try page.eval("(function my_callback() { globalThis.ran = true; })");
    defer function.release();
    const callback: protocol.CallbackFunction = .{ .function = .{ .value = function.value }, .context = page.realm };
    const completion = try protocol.invokeCallbackFunction(page.realm, "FrameRequestCallback", &callback, .undefined, &.{}, .rethrow);
    completion.normal.release();
    try testing.expectEqual(@as(usize, 1), host.user_callbacks);
    try testing.expectEqualStrings("FrameRequestCallback", host.seenIdentifier());
    try testing.expect(host.callback_realm.? == page.realm);
    try testing.expectEqualStrings("my_callback", host.seenName());
    try testing.expect(!host.ran_before_hook);
    try testing.expect(host.ran());

    // Not callable: nothing runs, nothing is recorded.
    const number: protocol.CallbackFunction = .{ .function = .{ .value = runtime.JSValue.fromNumber(1) }, .context = page.realm };
    const nothing = try protocol.invokeCallbackFunction(page.realm, "FrameRequestCallback", &number, .undefined, &.{}, .rethrow);
    nothing.normal.release();
    try testing.expectEqual(@as(usize, 1), host.user_callbacks);
}

test "recordTimingInfoForUserCallback: an invocation whose arguments fail to convert records nothing - only the call's clean-up finishes what the hook opens (GH #554)" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    const function = try page.eval("(function my_callback() { globalThis.ran = true; })");
    defer function.release();
    const callback: protocol.CallbackFunction = .{ .function = .{ .value = function.value }, .context = page.realm };
    // One argument more than a call converts (protocol_callbacks.zig
    // max_arguments, 32): the conversion fails, and the call never happens.
    // Before GH #554 the hook had opened the callback's timing entry first,
    // and nothing closed it: Long Animation Frames' "script" stayed on the
    // frame's style and layout stack.
    const args: [33]runtime.JSValue = @splat(runtime.JSValue.fromNumber(1));
    try testing.expectError(error.OperationFailed, protocol.invokeCallbackFunction(page.realm, "FrameRequestCallback", &callback, .undefined, &args, .rethrow));
    try testing.expectEqual(@as(usize, 0), host.user_callbacks);
    try testing.expect(!host.ran());

    // The same callback with its arguments converted is recorded, once.
    const completion = try protocol.invokeCallbackFunction(page.realm, "FrameRequestCallback", &callback, .undefined, args[0..1], .rethrow);
    completion.normal.release();
    try testing.expectEqual(@as(usize, 1), host.user_callbacks);
    try testing.expect(host.ran());
}

test "recordTimingInfoForUserCallback: typed invocations take ReturnOptions.identifier; constructions record too" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    const function = try page.eval("(function typed_callback() { return 3; })");
    defer function.release();
    const callback: protocol.CallbackFunction = .{ .function = .{ .value = function.value }, .context = page.realm };
    const returned = try protocol.invokeCallbackFunctionAs(i32, .{ .identifier = "IntersectionObserverCallback" }, page.realm, &callback, .undefined, .{}, .rethrow, testing.allocator);
    switch (returned) {
        .normal => |held| {
            defer held.release(testing.allocator);
            try testing.expectEqual(@as(i32, 3), held.value);
        },
        .throw => |t| {
            t.release();
            return error.UnexpectedThrow;
        },
    }
    try testing.expectEqual(@as(usize, 1), host.user_callbacks);
    try testing.expectEqualStrings("IntersectionObserverCallback", host.seenIdentifier());
    try testing.expectEqualStrings("typed_callback", host.seenName());

    const constructor = try page.eval("(function Made() { this.x = 1; })");
    defer constructor.release();
    const construct: protocol.CallbackFunction = .{ .function = .{ .value = constructor.value }, .context = page.realm };
    const made = try protocol.constructCallbackFunction(page.realm, "CustomElementConstructor", &construct, &.{});
    made.normal.release();
    try testing.expectEqual(@as(usize, 2), host.user_callbacks);
    try testing.expectEqualStrings("CustomElementConstructor", host.seenIdentifier());
    try testing.expectEqualStrings("Made", host.seenName());
}

test "recordTimingInfoForUserCallback: a callback interface records the operation it resolved (ruling R2)" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    const object = try page.eval("({ acceptNode: function accept_node() { globalThis.ran = true; return 1; } })");
    defer object.release();
    const filter: protocol.CallbackInterface = .{ .object = .{ .value = object.value }, .context = page.realm };
    const completion = try protocol.callUserObjectOperation(page.realm, "NodeFilter", &filter, "acceptNode", .undefined, &.{}, .rethrow);
    completion.normal.release();
    try testing.expectEqual(@as(usize, 1), host.user_callbacks);
    try testing.expectEqualStrings("NodeFilter", host.seenIdentifier());
    try testing.expectEqualStrings("accept_node", host.seenName());
    try testing.expect(!host.ran_before_hook);
}

test "recordTimingInfoForUserCallback: a Promise-returning callback hands the hook its identifier, under both resolutions" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    const function = try page.eval("(function intercept_handler() { globalThis.ran = true; })");
    defer function.release();
    const callback: protocol.CallbackFunction = .{ .function = .{ .value = function.value }, .context = page.realm };
    const webidl = try protocol.invokeCallbackFunctionToPromise(.webidl, "NavigationInterceptHandler", page.realm, &callback, .undefined, .{});
    webidl.release();
    try testing.expectEqual(@as(usize, 1), host.user_callbacks);
    try testing.expectEqualStrings("NavigationInterceptHandler", host.seenIdentifier());
    try testing.expect(host.callback_realm.? == page.realm);
    try testing.expectEqualStrings("intercept_handler", host.seenName());
    try testing.expect(!host.ran_before_hook);
    try testing.expect(host.ran());

    const resolved = try protocol.invokeCallbackFunctionToPromise(.promise_resolve, "ViewTransitionUpdateCallback", page.realm, &callback, .undefined, .{});
    resolved.release();
    try testing.expectEqual(@as(usize, 2), host.user_callbacks);
    try testing.expectEqualStrings("ViewTransitionUpdateCallback", host.seenIdentifier());
}

test "recordTimingInfoForPromiseResolver: resolvePromise and rejectPromise call it first, with the promise's realm" {
    var host: Host = .{};
    const page = try Page.open(&host);
    defer page.close(&host);

    var resolved = try protocol.createPromise(page.realm);
    defer protocol.releasePromiseCapability(&resolved);
    try testing.expectEqual(@as(usize, 0), host.resolvers);
    try protocol.resolvePromise(&resolved, runtime.JSValue.fromNumber(1));
    try testing.expectEqual(@as(usize, 1), host.resolvers);
    try testing.expectEqual(protocol.PromiseResolverKind.resolve, host.resolver_kind.?);
    try testing.expect(host.resolver_realm.? == page.realm);

    var rejected = try protocol.createPromise(page.realm);
    defer protocol.releasePromiseCapability(&rejected);
    protocol.markPromiseAsHandled(page.realm, rejected.promiseValue().?);
    try protocol.rejectPromise(&rejected, runtime.JSValue.fromNumber(2));
    try testing.expectEqual(@as(usize, 2), host.resolvers);
    try testing.expectEqual(protocol.PromiseResolverKind.reject, host.resolver_kind.?);
    try testing.expect(host.resolver_realm.? == page.realm);
}
