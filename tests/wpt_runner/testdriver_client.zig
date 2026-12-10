//! testdriver's local end: wptrunner's executor half, as an in-process
//! WebDriver client of Crane's shipped remote end (src/webdriver).
//!
//! A test's test_driver call becomes an action message - {action, params},
//! built by testdriver-extra.js - which the page hands to this client. The
//! client does what wptrunner's executor does with it
//! (web-platform-tests tools/wptrunner/wptrunner/executors/base.py
//! CallbackHandler.process_action, ActionContext; actions.py;
//! asyncactions.py; protocol.py TestDriverProtocolPart.switch_to_window,
//! executormarionette.py elements_by_selector_array):
//! - a classic action runs one at a time, in the order the page sent them,
//!   inside ActionContext - the window its `context` names found by
//!   wptrunner's own search through window handles and frames, then
//!   switched back to the test window - as WebDriver commands of the remote
//!   end, each awaited while the Browser's event loop runs;
//! - a WebDriver BiDi action (bidi.*) runs beside them (AsyncCallbackHandler);
//! - the answer goes back to the page: success with {"result": ...}, or
//!   error with wptrunner's words ("Action <name> failed: ...", "Action
//!   <name> not implemented").
//!
//! The client is called between turns of the Browser's event loop (`pump`),
//! never from inside a task: a WebDriver command reaches the page from
//! outside it.

const std = @import("std");
const browser_mod = @import("browser");
const webdriver = @import("webdriver");
const clock = @import("clock");

const Browser = browser_mod.Browser;
const RemoteEnd = webdriver.RemoteEnd;
const remote_end = webdriver.remote_end;
const ErrorCode = webdriver.protocol.ErrorCode;
const log = std.log.scoped(.testdriver_client);

const element_identifier = "element-6066-11e4-a52e-4f735466cecf";
const shadow_identifier = "shadow-6066-11e4-a52e-4f735466cecf";
const window_identifier = "window-fcc6-11e5-b4f8-330a88ab9d7f";
const frame_identifier = "frame-075b-4da1-b6ba-e579c2d3230a";

/// How an action's answer reaches the page: `status` success or error, and
/// the message - testdriver-extra.js's `data.message`: the JSON text
/// {"result": ...} for a success, the error's words otherwise. BORROWED for
/// the call.
pub const Reply = struct {
    context: *anyopaque,
    done: *const fn (context: *anyopaque, success: bool, message: []const u8) void,
};

const Message = struct {
    /// The action message's JSON text. OWNED.
    json: []u8,
    reply: Reply,
};

pub const Client = struct {
    allocator: std.mem.Allocator,
    browser: *Browser,
    remote: *RemoteEnd,
    /// The test's window: the top-level browsing context the test runs in,
    /// the current one between actions.
    test_window: ?u64 = null,
    /// When the test's run ends: every wait ends by then.
    deadline_ms: i64 = 0,
    queue: std.ArrayListUnmanaged(Message) = .empty,
    /// BiDi actions in flight.
    async_calls: std.ArrayListUnmanaged(*AsyncCall) = .empty,
    /// Commands queued as tasks and not run yet.
    tasks: std.ArrayListUnmanaged(*CallTask) = .empty,
    bidi_tasks: std.ArrayListUnmanaged(*BidiTask) = .empty,
    /// wptrunner's ActionSequenceAction.requires_state_reset: every action
    /// sequence after a test's first releases the actions first.
    requires_state_reset: bool = false,

    pub fn create(allocator: std.mem.Allocator, browser: *Browser) !*Client {
        const self = try allocator.create(Client);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .browser = browser, .remote = try RemoteEnd.create(allocator, browser) };
        return self;
    }

    pub fn destroy(self: *Client) void {
        self.endTest();
        self.queue.deinit(self.allocator);
        self.async_calls.deinit(self.allocator);
        // A command still queued runs on no remote end.
        for (self.tasks.items) |task| task.client = null;
        self.tasks.deinit(self.allocator);
        for (self.bidi_tasks.items) |task| task.client = null;
        self.bidi_tasks.deinit(self.allocator);
        self.remote.destroy();
        self.allocator.destroy(self);
    }

    /// A test starts in the top-level browsing context `window`, to end by
    /// `deadline_ms`: wptrunner's run() - the window is the current one,
    /// and its close_old_windows has released the actions (Release Actions).
    pub fn beginTest(self: *Client, window: u64, deadline_ms: i64) void {
        self.test_window = window;
        self.deadline_ms = deadline_ms;
        self.requires_state_reset = false;
        self.remote.setCurrentTopLevel(window);
        var answer = self.call(.{ .command = .release_actions });
        answer.deinit(self.allocator);
    }

    /// The test is over: the actions it left unanswered are dropped (their
    /// replies' realms go with the test's page), and BiDi actions still in
    /// flight answer no one.
    pub fn endTest(self: *Client) void {
        for (self.queue.items) |message| self.allocator.free(message.json);
        self.queue.clearRetainingCapacity();
        for (self.async_calls.items) |pending| pending.abandoned = true;
        self.async_calls.clearRetainingCapacity();
        self.test_window = null;
    }

    /// The page sent an action message (its JSON text, copied): it is
    /// answered through `reply` once `pump` has run it.
    pub fn submit(self: *Client, json: []const u8, reply: Reply) error{OutOfMemory}!void {
        const copy = try self.allocator.dupe(u8, json);
        errdefer self.allocator.free(copy);
        try self.queue.append(self.allocator, .{ .json = copy, .reply = reply });
    }

    /// Forget every queued action whose reply is `context`'s (its realm is
    /// going).
    pub fn forget(self: *Client, context: *anyopaque) void {
        var i: usize = 0;
        while (i < self.queue.items.len) {
            if (self.queue.items[i].reply.context == context) {
                self.allocator.free(self.queue.orderedRemove(i).json);
            } else i += 1;
        }
        for (self.async_calls.items) |pending| {
            if (pending.reply.context == context) pending.abandoned = true;
        }
    }

    /// Whether an action waits: the runner's spin goal.
    pub fn hasWork(context: *anyopaque) bool {
        const self: *Client = @ptrCast(@alignCast(context));
        return self.queue.items.len > 0;
    }

    /// Run every waiting action, in order, from between turns of the
    /// Browser's event loop.
    pub fn pump(self: *Client) void {
        while (self.queue.items.len > 0) {
            if (self.test_window == null) return self.endTest();
            const message = self.queue.orderedRemove(0);
            defer self.allocator.free(message.json);
            self.process(message);
        }
    }

    // ------------------------------------------------------------------------
    // CallbackHandler.process_action
    // ------------------------------------------------------------------------

    fn process(self: *Client, message: Message) void {
        const parsed = std.json.parseFromSlice(std.json.Value, self.allocator, message.json, .{}) catch
            return message.reply.done(message.reply.context, false, "Action could not be read");
        defer parsed.deinit();
        const object = switch (parsed.value) {
            .object => |o| o,
            else => return message.reply.done(message.reply.context, false, "Action could not be read"),
        };
        const action = switch (object.get("action") orelse .null) {
            .string => |s| s,
            else => return message.reply.done(message.reply.context, false, "Action could not be read"),
        };
        const params: std.json.Value = object.get("params") orelse .{ .object = .empty };

        // AsyncCallbackHandler: a BiDi action runs beside the classic ones.
        if (std.mem.startsWith(u8, action, "bidi.")) return self.startAsync(action, params, message.reply);

        const handler = classic_actions.get(action) orelse {
            const text = std.fmt.allocPrint(self.allocator, "Action {s} not implemented", .{action}) catch return message.reply.done(message.reply.context, false, "Action not implemented");
            defer self.allocator.free(text);
            log.warn("{s}", .{text});
            return message.reply.done(message.reply.context, false, text);
        };
        // ActionContext: into the window `context` names, and back after.
        const context = contextOf(params);
        const result: Outcome = blk: {
            if (context) |id| {
                if (self.switchToWindow(id)) |failure| break :blk failure;
            }
            break :blk handler(self, params);
        };
        defer result.deinit(self.allocator);
        if (context != null) self.switchBack();
        switch (result) {
            .result => |json| {
                const text = std.fmt.allocPrint(self.allocator, "{{\"result\":{s}}}", .{json}) catch return message.reply.done(message.reply.context, false, "out of memory");
                defer self.allocator.free(text);
                message.reply.done(message.reply.context, true, text);
            },
            .failure => |words| {
                const text = std.fmt.allocPrint(self.allocator, "Action {s} failed: {s}", .{ action, words }) catch return message.reply.done(message.reply.context, false, "out of memory");
                defer self.allocator.free(text);
                message.reply.done(message.reply.context, false, text);
            },
        }
    }

    /// What an action came to: its result's JSON text, or the words of its
    /// failure. OWNED.
    const Outcome = union(enum) {
        result: []u8,
        failure: []u8,

        fn deinit(self: Outcome, allocator: std.mem.Allocator) void {
            switch (self) {
                inline else => |text| allocator.free(text),
            }
        }
    };

    const Handler = *const fn (self: *Client, params: std.json.Value) Outcome;

    const classic_actions = std.StaticStringMap(Handler).initComptime(.{
        .{ "click", click },
        .{ "send_keys", sendKeys },
        .{ "action_sequence", actionSequence },
        .{ "minimize_window", minimizeWindow },
        .{ "set_window_rect", setWindowRect },
        .{ "get_window_rect", getWindowRect },
        .{ "get_all_cookies", getAllCookies },
        .{ "get_named_cookie", getNamedCookie },
        .{ "delete_all_cookies", deleteAllCookies },
        .{ "set_permission", setPermission },
        .{ "get_computed_role", getComputedRole },
        .{ "get_computed_label", getComputedLabel },
        .{ "add_virtual_authenticator", addVirtualAuthenticator },
        .{ "remove_virtual_authenticator", removeVirtualAuthenticator },
        .{ "add_credential", addCredential },
        .{ "get_credentials", getCredentials },
        .{ "remove_credential", removeCredential },
        .{ "remove_all_credentials", removeAllCredentials },
        .{ "set_user_verified", setUserVerified },
        .{ "set_credential_properties", setCredentialProperties },
    });

    // ------------------------------------------------------------------------
    // WebDriver commands, awaited
    // ------------------------------------------------------------------------

    /// A command's answer. OWNED.
    const Answer = union(enum) {
        success: []u8,
        failure: struct { code: ErrorCode, message: []u8 },

        fn deinit(self: *Answer, allocator: std.mem.Allocator) void {
            switch (self.*) {
                .success => |json| allocator.free(json),
                .failure => |f| allocator.free(f.message),
            }
        }

        /// WebDriverException's str(): "<code> (<http status>): <message>".
        fn words(self: Answer, allocator: std.mem.Allocator) []u8 {
            return switch (self) {
                .success => allocator.dupe(u8, "") catch emptyText(),
                .failure => |f| std.fmt.allocPrint(allocator, "{s} ({d}): {s}", .{ f.code.toString(), @backingInt(f.code.httpStatus()), f.message }) catch emptyText(),
            };
        }
    };

    /// One awaited command, shared with the remote end's completion: a
    /// caller that stops waiting (the run's ceiling) leaves it to the
    /// completion to free.
    const Waiter = struct {
        allocator: std.mem.Allocator,
        answer: ?Answer = null,
        abandoned: bool = false,

        fn done(context: *anyopaque, answer: remote_end.Answer) void {
            const self: *Waiter = @ptrCast(@alignCast(context));
            if (self.abandoned) {
                self.allocator.destroy(self);
                return;
            }
            self.answer = switch (answer) {
                .success => |json| .{ .success = self.allocator.dupe(u8, json) catch emptyText() },
                .failure => |f| .{ .failure = .{ .code = f.code, .message = self.allocator.dupe(u8, f.message) catch emptyText() } },
            };
        }

        fn met(context: *anyopaque) bool {
            const self: *Waiter = @ptrCast(@alignCast(context));
            return self.answer != null;
        }
    };

    /// Run `request` on the remote end and wait for its answer while the
    /// event loop runs, until the test's deadline at most. The command
    /// reaches the page as a task of the Browser's event loop (`CallTask`),
    /// after every task the page queued before it - as a WebDriver command
    /// reaches a browser's page from outside it (an IPC message, a task):
    /// permissions/permissions-garbage-collect.https.html's query task, queued
    /// before its set_permission, makes its status first.
    fn call(self: *Client, request: remote_end.Request) Answer {
        const waiter = self.allocator.create(Waiter) catch return .{ .failure = .{ .code = .unknown_error, .message = emptyText() } };
        waiter.* = .{ .allocator = self.allocator };
        self.post(request, .{ .context = waiter, .done = Waiter.done }) catch {
            self.allocator.destroy(waiter);
            return .{ .failure = .{ .code = .unknown_error, .message = self.allocator.dupe(u8, "out of memory") catch emptyText() } };
        };
        if (waiter.answer == null) {
            const left = self.deadline_ms - clock.monotonicMillis();
            if (left > 0) _ = self.browser.spinEventLoopUntil(.{ .context = waiter, .met = Waiter.met }, @intCast(left)) catch {};
        }
        const answer = waiter.answer orelse {
            // Past the deadline: the completion, when it comes, frees it.
            waiter.abandoned = true;
            return .{ .failure = .{ .code = .timeout, .message = self.allocator.dupe(u8, "the test's time ran out") catch emptyText() } };
        };
        self.allocator.destroy(waiter);
        return answer;
    }

    /// Queue `request` - its URL variables and parameters copied - as a task
    /// that runs it on the remote end; `completion` hears its answer, or
    /// "the session ended" when the task never runs.
    fn post(self: *Client, request: remote_end.Request, completion: remote_end.Completion) error{OutOfMemory}!void {
        const loop = self.browser.event_loop orelse {
            self.remote.run(request, completion);
            return;
        };
        const task = try self.allocator.create(CallTask);
        errdefer self.allocator.destroy(task);
        task.* = .{ .client = self, .arena = .init(self.allocator), .request = undefined, .completion = completion };
        errdefer task.arena.deinit();
        const arena = task.arena.allocator();
        task.request = .{
            .command = request.command,
            .id = try arena.dupe(u8, request.id),
            .id2 = try arena.dupe(u8, request.id2),
            .parameters = try deepCopy(arena, request.parameters),
            .timeouts = request.timeouts,
        };
        try self.tasks.append(self.allocator, task);
        loop.eventLoop().queueTask(.{ .callback = CallTask.runTask, .context = task, .drop = CallTask.drop, .source = .internal });
    }

    /// A command on its way to the remote end, as a task. The client's end
    /// orphans it (`client` null): it then answers "the session ended".
    const CallTask = struct {
        client: ?*Client,
        arena: std.heap.ArenaAllocator,
        request: remote_end.Request,
        completion: remote_end.Completion,

        fn runTask(context: ?*anyopaque) void {
            const self: *CallTask = @ptrCast(@alignCast(context.?));
            defer self.free();
            const client = self.client orelse return self.endUnrun();
            client.forgetTask(self);
            client.remote.run(self.request, self.completion);
        }

        fn drop(context: ?*anyopaque) void {
            const self: *CallTask = @ptrCast(@alignCast(context.?));
            if (self.client) |client| client.forgetTask(self);
            self.endUnrun();
            self.free();
        }

        fn endUnrun(self: *CallTask) void {
            self.completion.done(self.completion.context, .{ .failure = .{ .code = .unknown_error, .message = "the session ended" } });
        }

        fn free(self: *CallTask) void {
            const allocator = self.arena.child_allocator;
            self.arena.deinit();
            allocator.destroy(self);
        }
    };

    fn forgetTask(self: *Client, task: *CallTask) void {
        for (self.tasks.items, 0..) |item, i| {
            if (item != task) continue;
            _ = self.tasks.swapRemove(i);
            return;
        }
    }

    /// `call` with JSON parameters (text) and a URL variable.
    fn send(self: *Client, command: remote_end.Command, id: []const u8, id2: []const u8, parameters: std.json.Value) Answer {
        return self.call(.{ .command = command, .id = id, .id2 = id2, .parameters = parameters });
    }

    fn sendText(self: *Client, command: remote_end.Command, id: []const u8, json: []const u8) Answer {
        const parsed = std.json.parseFromSlice(std.json.Value, self.allocator, json, .{}) catch return .{ .failure = .{ .code = .invalid_argument, .message = self.allocator.dupe(u8, "parameters") catch emptyText() } };
        defer parsed.deinit();
        return self.send(command, id, "", parsed.value);
    }

    /// An action's outcome from a command's answer: its data as the result,
    /// or WebDriverException's words.
    fn outcomeOf(self: *Client, answer: *Answer) Outcome {
        return switch (answer.*) {
            .success => |json| .{ .result = self.allocator.dupe(u8, json) catch emptyText() },
            .failure => .{ .failure = answer.words(self.allocator) },
        };
    }

    /// The command's outcome with its result discarded (the protocol part
    /// returns None).
    fn noneOf(self: *Client, answer: *Answer) Outcome {
        return switch (answer.*) {
            .success => .{ .result = self.allocator.dupe(u8, "null") catch emptyText() },
            .failure => .{ .failure = answer.words(self.allocator) },
        };
    }

    fn failWords(self: *Client, comptime format: []const u8, args: anytype) Outcome {
        return .{ .failure = std.fmt.allocPrint(self.allocator, format, args) catch emptyText() };
    }

    // ------------------------------------------------------------------------
    // ActionContext (protocol.py TestDriverProtocolPart.switch_to_window)
    // ------------------------------------------------------------------------

    /// The context an action names: a WebDriver window handle or a
    /// testdriver window id (a string), or a serialized window (a window or
    /// frame reference object). Null: the current window.
    fn contextOf(params: std.json.Value) ?[]const u8 {
        const object = switch (params) {
            .object => |o| o,
            else => return null,
        };
        return switch (object.get("context") orelse return null) {
            .string => |s| s,
            .object => |o| switch (o.get(window_identifier) orelse o.get(frame_identifier) orelse return null) {
                .string => |s| s,
                else => null,
            },
            else => null,
        };
    }

    /// switch_to_window(wptrunner_id, initial_window): a window handle is
    /// switched to at once; else every window and frame is searched, depth
    /// first from the last handle, for the one whose window.__wptrunner_id
    /// is the id. The failure's words, or null.
    fn switchToWindow(self: *Client, wanted: []const u8) ?Outcome {
        const initial = self.test_window orelse return self.failWords("the test has no window", .{});
        var initial_buffer: [24]u8 = undefined;
        const initial_handle = std.fmt.bufPrint(&initial_buffer, "{d}", .{initial}) catch unreachable;
        var handles_answer = self.call(.{ .command = .get_window_handles });
        defer handles_answer.deinit(self.allocator);
        const handles_json = switch (handles_answer) {
            .success => |json| json,
            .failure => return self.outcomeOf(&handles_answer),
        };
        const handles = std.json.parseFromSlice([][]const u8, self.allocator, handles_json, .{}) catch return self.failWords("no window handles", .{});
        defer handles.deinit();
        // "A WebDriver window handle is a direct identification of a
        // top-level browsing context, so search is not needed."
        for (handles.value) |handle| {
            if (!std.mem.eql(u8, handle, wanted)) continue;
            if (!std.mem.eql(u8, handle, initial_handle)) {
                if (self.setWindow(handle)) |f| return f;
            }
            return null;
        }
        // The search's stack: a window handle, a frame element (a web
        // element reference's id), or null - back to the parent frame.
        const Item = union(enum) { window: []const u8, frame: []u8, parent };
        var stack: std.ArrayListUnmanaged(Item) = .empty;
        defer {
            for (stack.items) |item| if (item == .frame) self.allocator.free(item.frame);
            stack.deinit(self.allocator);
        }
        for (handles.value) |handle| stack.append(self.allocator, .{ .window = handle }) catch return self.failWords("out of memory", .{});
        var first = true;
        while (stack.pop()) |item| {
            switch (item) {
                .parent => {
                    var up = self.call(.{ .command = .switch_to_parent_frame });
                    up.deinit(self.allocator);
                    continue;
                },
                .window => |handle| {
                    if (!first or !std.mem.eql(u8, handle, initial_handle)) {
                        if (self.setWindow(handle)) |f| {
                            // NoSuchWindowException: closed since the handles were read.
                            var outcome = f;
                            outcome.deinit(self.allocator);
                            continue;
                        }
                    }
                    first = false;
                },
                .frame => |element| {
                    defer self.allocator.free(element);
                    const params = std.fmt.allocPrint(self.allocator, "{{\"id\":{{\"{s}\":\"{s}\"}}}}", .{ element_identifier, element }) catch return self.failWords("out of memory", .{});
                    defer self.allocator.free(params);
                    var switched = self.sendText(.switch_to_frame, "", params);
                    defer switched.deinit(self.allocator);
                    // A frame gone, or no content navigable: continue.
                    if (switched == .failure) continue;
                },
            }
            // The window's id and the elements holding nested browsing
            // contexts ("for embed we can't tell for sure").
            var found = self.sendText(.execute_script, "",
                \\{"script":"let contextParents = Array.from(document.querySelectorAll(\"frame, iframe, embed, object\")).filter(elem => elem.localName !== \"embed\" ? (elem.contentWindow !== null) : true); return [window.__wptrunner_id, contextParents]","args":[]}
            );
            defer found.deinit(self.allocator);
            const json = switch (found) {
                .success => |j| j,
                .failure => continue,
            };
            const parsed = std.json.parseFromSlice(std.json.Value, self.allocator, json, .{}) catch continue;
            defer parsed.deinit();
            const pair = switch (parsed.value) {
                .array => |a| a.items,
                else => continue,
            };
            if (pair.len != 2) continue;
            switch (pair[0]) {
                .string => |id| if (std.mem.eql(u8, id, wanted)) return null,
                else => {},
            }
            const nested = switch (pair[1]) {
                .array => |a| a.items,
                else => continue,
            };
            var i = nested.len;
            while (i > 0) {
                i -= 1;
                const reference = switch (nested[i]) {
                    .object => |o| switch (o.get(element_identifier) orelse continue) {
                        .string => |s| s,
                        else => continue,
                    },
                    else => continue,
                };
                const copy = self.allocator.dupe(u8, reference) catch return self.failWords("out of memory", .{});
                stack.append(self.allocator, .parent) catch {
                    self.allocator.free(copy);
                    return self.failWords("out of memory", .{});
                };
                stack.append(self.allocator, .{ .frame = copy }) catch {
                    self.allocator.free(copy);
                    return self.failWords("out of memory", .{});
                };
            }
        }
        return self.failWords("Window with id {s} not found", .{wanted});
    }

    /// base.set_window: Switch To Window.
    fn setWindow(self: *Client, handle: []const u8) ?Outcome {
        const params = std.fmt.allocPrint(self.allocator, "{{\"handle\":\"{s}\"}}", .{handle}) catch return self.failWords("out of memory", .{});
        defer self.allocator.free(params);
        var answer = self.sendText(.switch_to_window, "", params);
        defer answer.deinit(self.allocator);
        if (answer == .failure) return self.outcomeOf(&answer);
        return null;
    }

    /// ActionContext.__exit__: back to the test window.
    fn switchBack(self: *Client) void {
        const window = self.test_window orelse return;
        var buffer: [24]u8 = undefined;
        const handle = std.fmt.bufPrint(&buffer, "{d}", .{window}) catch return;
        if (self.setWindow(handle)) |f| {
            var outcome = f;
            outcome.deinit(self.allocator);
        }
    }

    // ------------------------------------------------------------------------
    // SelectorProtocolPart.element_by_selector_array
    // ------------------------------------------------------------------------

    /// The one element a selector array selects: the first selector found
    /// in the document (Find Elements), each later one in the shadow roots
    /// of the elements the one before found (Get Element Shadow Root, Find
    /// Elements From Shadow Root) - Marionette's walk ([ruling loaf2-1] (a):
    /// Chrome's and Safari's classic path raises NotImplementedError for a
    /// chain), which searches the document again when none of them has a
    /// shadow root. Its web element reference id (OWNED), or the failure's
    /// words: ValueError's "Selector array '[...]' matches no elements" /
    /// "matches multiple elements".
    fn elementBySelectorArray(self: *Client, selectors_value: ?std.json.Value) union(enum) { element: []u8, failure: Outcome } {
        const selectors = switch (selectors_value orelse return .{ .failure = self.failWords("selectors is missing", .{}) }) {
            .array => |a| a.items,
            else => return .{ .failure = self.failWords("selectors is not a list", .{}) },
        };
        var found: std.ArrayListUnmanaged([]u8) = .empty;
        defer {
            for (found.items) |id| self.allocator.free(id);
            found.deinit(self.allocator);
        }
        var roots: std.ArrayListUnmanaged([]u8) = .empty;
        defer {
            for (roots.items) |id| self.allocator.free(id);
            roots.deinit(self.allocator);
        }
        for (selectors, 0..) |selector_value, index| {
            const selector = switch (selector_value) {
                .string => |s| s,
                else => return .{ .failure = self.failWords("a selector is not a string", .{}) },
            };
            var params: std.Io.Writer.Allocating = .init(self.allocator);
            defer params.deinit();
            params.writer.writeAll("{\"using\":\"css selector\",\"value\":") catch return .{ .failure = self.failWords("out of memory", .{}) };
            std.json.Stringify.encodeJsonString(selector, .{}, &params.writer) catch return .{ .failure = self.failWords("out of memory", .{}) };
            params.writer.writeByte('}') catch return .{ .failure = self.failWords("out of memory", .{}) };
            for (found.items) |id| self.allocator.free(id);
            found.clearRetainingCapacity();
            if (roots.items.len == 0) {
                var answer = self.sendText(.find_elements, "", params.written());
                defer answer.deinit(self.allocator);
                if (answer == .failure) return .{ .failure = self.outcomeOf(&answer) };
                self.appendReferences(answer.success, element_identifier, &found) catch return .{ .failure = self.failWords("out of memory", .{}) };
            } else for (roots.items) |root| {
                var answer = self.sendText(.find_elements_from_shadow_root, root, params.written());
                defer answer.deinit(self.allocator);
                if (answer == .failure) return .{ .failure = self.outcomeOf(&answer) };
                self.appendReferences(answer.success, element_identifier, &found) catch return .{ .failure = self.failWords("out of memory", .{}) };
            }
            if (index + 1 == selectors.len) break;
            for (roots.items) |id| self.allocator.free(id);
            roots.clearRetainingCapacity();
            for (found.items) |element| {
                var answer = self.call(.{ .command = .get_element_shadow_root, .id = element });
                defer answer.deinit(self.allocator);
                if (answer == .failure) continue;
                self.appendReference(answer.success, shadow_identifier, &roots) catch return .{ .failure = self.failWords("out of memory", .{}) };
            }
        }
        if (found.items.len == 1) return .{ .element = found.swapRemove(0) };
        return .{ .failure = self.selectorFailure(selectors, found.items.len > 1) };
    }

    fn selectorFailure(self: *Client, selectors: []const std.json.Value, many: bool) Outcome {
        var text: std.Io.Writer.Allocating = .init(self.allocator);
        defer text.deinit();
        const w = &text.writer;
        w.writeAll("Selector array '[") catch {};
        for (selectors, 0..) |selector, i| {
            const s = switch (selector) {
                .string => |str| str,
                else => "",
            };
            w.print("{s}'{s}'", .{ if (i == 0) "" else ", ", s }) catch {};
        }
        w.print("]' matches {s} elements", .{if (many) "multiple" else "no"}) catch {};
        log.warn("testdriver: {s}", .{text.written()});
        return .{ .failure = self.allocator.dupe(u8, text.written()) catch emptyText() };
    }

    /// Each reference object's id in a JSON array of them, appended.
    fn appendReferences(self: *Client, json: []const u8, identifier: []const u8, out: *std.ArrayListUnmanaged([]u8)) !void {
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, json, .{});
        defer parsed.deinit();
        const items = switch (parsed.value) {
            .array => |a| a.items,
            else => return,
        };
        for (items) |item| try self.appendReferenceValue(item, identifier, out);
    }

    fn appendReference(self: *Client, json: []const u8, identifier: []const u8, out: *std.ArrayListUnmanaged([]u8)) !void {
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, json, .{});
        defer parsed.deinit();
        try self.appendReferenceValue(parsed.value, identifier, out);
    }

    fn appendReferenceValue(self: *Client, value: std.json.Value, identifier: []const u8, out: *std.ArrayListUnmanaged([]u8)) !void {
        const object = switch (value) {
            .object => |o| o,
            else => return,
        };
        const id = switch (object.get(identifier) orelse return) {
            .string => |s| s,
            else => return,
        };
        const copy = try self.allocator.dupe(u8, id);
        errdefer self.allocator.free(copy);
        try out.append(self.allocator, copy);
    }

    // ------------------------------------------------------------------------
    // The classic actions (actions.py)
    // ------------------------------------------------------------------------

    fn member(params: std.json.Value, name: []const u8) ?std.json.Value {
        return switch (params) {
            .object => |o| o.get(name),
            else => null,
        };
    }

    fn string(params: std.json.Value, name: []const u8) ?[]const u8 {
        return switch (member(params, name) orelse return null) {
            .string => |s| s,
            else => null,
        };
    }

    /// ClickAction: Element Click on the element the selectors select.
    fn click(self: *Client, params: std.json.Value) Outcome {
        const element = switch (self.elementBySelectorArray(member(params, "selectors"))) {
            .element => |id| id,
            .failure => |f| return f,
        };
        defer self.allocator.free(element);
        var answer = self.call(.{ .command = .element_click, .id = element });
        defer answer.deinit(self.allocator);
        return self.noneOf(&answer);
    }

    /// SendKeysAction: Element Send Keys with the keys.
    fn sendKeys(self: *Client, params: std.json.Value) Outcome {
        const element = switch (self.elementBySelectorArray(member(params, "selectors"))) {
            .element => |id| id,
            .failure => |f| return f,
        };
        defer self.allocator.free(element);
        var body: std.json.ObjectMap = .empty;
        defer body.deinit(self.allocator);
        body.put(self.allocator, "text", member(params, "keys") orelse .null) catch return self.failWords("out of memory", .{});
        var answer = self.send(.element_send_keys, element, "", .{ .object = body });
        defer answer.deinit(self.allocator);
        return self.noneOf(&answer);
    }

    /// ActionSequenceAction: every action sequence after the test's first
    /// releases the actions first; each pointerMove origin given as
    /// {selectors} becomes its element's reference; then Perform Actions.
    fn actionSequence(self: *Client, params: std.json.Value) Outcome {
        if (self.requires_state_reset) {
            var released = self.call(.{ .command = .release_actions });
            released.deinit(self.allocator);
        }
        self.requires_state_reset = true;
        var arena_state = std.heap.ArenaAllocator.init(self.allocator);
        defer arena_state.deinit();
        const arena = arena_state.allocator();
        const actions = member(params, "actions") orelse return self.failWords("actions is missing", .{});
        // A deep copy to rewrite the origins in.
        const copy = deepCopy(arena, actions) catch return self.failWords("out of memory", .{});
        switch (copy) {
            .array => |sequences| for (sequences.items) |*sequence| {
                const type_name = switch (member(sequence.*, "type") orelse continue) {
                    .string => |s| s,
                    else => continue,
                };
                if (!std.mem.eql(u8, type_name, "pointer")) continue;
                const items = switch (member(sequence.*, "actions") orelse continue) {
                    .array => |a| a.items,
                    else => continue,
                };
                for (items) |*item| {
                    const object = switch (item.*) {
                        .object => |*o| o,
                        else => continue,
                    };
                    const kind = switch (object.get("type") orelse continue) {
                        .string => |s| s,
                        else => continue,
                    };
                    if (!std.mem.eql(u8, kind, "pointerMove")) continue;
                    const origin = object.get("origin") orelse continue;
                    if (origin != .object) continue;
                    const element = switch (self.elementBySelectorArray(member(origin, "selectors"))) {
                        .element => |id| id,
                        .failure => |f| return f,
                    };
                    defer self.allocator.free(element);
                    var reference: std.json.ObjectMap = .empty;
                    reference.put(arena, element_identifier, .{ .string = arena.dupe(u8, element) catch return self.failWords("out of memory", .{}) }) catch return self.failWords("out of memory", .{});
                    object.put(arena, "origin", .{ .object = reference }) catch return self.failWords("out of memory", .{});
                }
            },
            else => {},
        }
        var body: std.json.ObjectMap = .empty;
        body.put(arena, "actions", copy) catch return self.failWords("out of memory", .{});
        var answer = self.send(.perform_actions, "", "", .{ .object = body });
        defer answer.deinit(self.allocator);
        return self.noneOf(&answer);
    }

    fn minimizeWindow(self: *Client, _: std.json.Value) Outcome {
        var answer = self.call(.{ .command = .minimize_window });
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    /// SetWindowRectAction: the protocol part returns None.
    fn setWindowRect(self: *Client, params: std.json.Value) Outcome {
        var answer = self.send(.set_window_rect, "", "", member(params, "rect") orelse .null);
        defer answer.deinit(self.allocator);
        return self.noneOf(&answer);
    }

    fn getWindowRect(self: *Client, _: std.json.Value) Outcome {
        var answer = self.call(.{ .command = .get_window_rect });
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    fn getAllCookies(self: *Client, _: std.json.Value) Outcome {
        var answer = self.call(.{ .command = .get_all_cookies });
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    /// GetNamedCookieAction: "no such cookie" is None.
    fn getNamedCookie(self: *Client, params: std.json.Value) Outcome {
        var answer = self.call(.{ .command = .get_named_cookie, .id = string(params, "name") orelse "" });
        defer answer.deinit(self.allocator);
        if (answer == .failure and answer.failure.code == .no_such_cookie) return .{ .result = self.allocator.dupe(u8, "null") catch emptyText() };
        return self.outcomeOf(&answer);
    }

    fn deleteAllCookies(self: *Client, _: std.json.Value) Outcome {
        var answer = self.call(.{ .command = .delete_all_cookies });
        defer answer.deinit(self.allocator);
        return self.noneOf(&answer);
    }

    /// SetPermissionAction: {descriptor, state} of its permission_params.
    fn setPermission(self: *Client, params: std.json.Value) Outcome {
        const permission = member(params, "permission_params") orelse return self.failWords("permission_params is missing", .{});
        var body: std.json.ObjectMap = .empty;
        defer body.deinit(self.allocator);
        body.put(self.allocator, "descriptor", member(permission, "descriptor") orelse .null) catch return self.failWords("out of memory", .{});
        body.put(self.allocator, "state", member(permission, "state") orelse .null) catch return self.failWords("out of memory", .{});
        var answer = self.send(.set_permission, "", "", .{ .object = body });
        defer answer.deinit(self.allocator);
        return self.noneOf(&answer);
    }

    fn getComputedRole(self: *Client, params: std.json.Value) Outcome {
        return self.computed(params, .get_computed_role);
    }

    fn getComputedLabel(self: *Client, params: std.json.Value) Outcome {
        return self.computed(params, .get_computed_label);
    }

    fn computed(self: *Client, params: std.json.Value, command: remote_end.Command) Outcome {
        const element = switch (self.elementBySelectorArray(member(params, "selectors"))) {
            .element => |id| id,
            .failure => |f| return f,
        };
        defer self.allocator.free(element);
        var answer = self.call(.{ .command = command, .id = element });
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    // The WebAuthn actions: the protocol part's commands, their values.
    fn addVirtualAuthenticator(self: *Client, params: std.json.Value) Outcome {
        var answer = self.send(.add_virtual_authenticator, "", "", member(params, "config") orelse .null);
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    fn removeVirtualAuthenticator(self: *Client, params: std.json.Value) Outcome {
        var answer = self.send(.remove_virtual_authenticator, string(params, "authenticator_id") orelse "", "", .null);
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    fn addCredential(self: *Client, params: std.json.Value) Outcome {
        var answer = self.send(.add_credential, string(params, "authenticator_id") orelse "", "", member(params, "credential") orelse .null);
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    fn getCredentials(self: *Client, params: std.json.Value) Outcome {
        var answer = self.send(.get_credentials, string(params, "authenticator_id") orelse "", "", .null);
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    fn removeCredential(self: *Client, params: std.json.Value) Outcome {
        var answer = self.send(.remove_credential, string(params, "authenticator_id") orelse "", string(params, "credential_id") orelse "", .null);
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    fn removeAllCredentials(self: *Client, params: std.json.Value) Outcome {
        var answer = self.send(.remove_all_credentials, string(params, "authenticator_id") orelse "", "", .null);
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    fn setUserVerified(self: *Client, params: std.json.Value) Outcome {
        var answer = self.send(.set_user_verified, string(params, "authenticator_id") orelse "", "", member(params, "uv") orelse .null);
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    fn setCredentialProperties(self: *Client, params: std.json.Value) Outcome {
        var answer = self.send(.set_credential_properties, string(params, "authenticator_id") orelse "", string(params, "credential_id") orelse "", member(params, "props") orelse .null);
        defer answer.deinit(self.allocator);
        return self.outcomeOf(&answer);
    }

    // ------------------------------------------------------------------------
    // The BiDi actions (asyncactions.py): beside the classic ones
    // ------------------------------------------------------------------------

    const AsyncCall = struct {
        client: *Client,
        allocator: std.mem.Allocator,
        action: []u8,
        reply: Reply,
        /// The test ended (or its realm went) first: the answer goes to no
        /// one.
        abandoned: bool = false,

        fn done(context: *anyopaque, answer: remote_end.Answer) void {
            const self: *AsyncCall = @ptrCast(@alignCast(context));
            defer self.free();
            if (self.abandoned) return;
            const client = self.client;
            for (client.async_calls.items, 0..) |item, i| {
                if (item != self) continue;
                _ = client.async_calls.swapRemove(i);
                break;
            }
            switch (answer) {
                .success => |json| {
                    const text = std.fmt.allocPrint(self.allocator, "{{\"result\":{s}}}", .{json}) catch return self.reply.done(self.reply.context, false, "out of memory");
                    defer self.allocator.free(text);
                    self.reply.done(self.reply.context, true, text);
                },
                .failure => |f| {
                    const text = std.fmt.allocPrint(self.allocator, "Action {s} failed: {s} ({d}): {s}", .{ self.action, f.code.toString(), @backingInt(f.code.httpStatus()), f.message }) catch return self.reply.done(self.reply.context, false, "out of memory");
                    defer self.allocator.free(text);
                    self.reply.done(self.reply.context, false, text);
                },
            }
        }

        fn free(self: *AsyncCall) void {
            self.allocator.free(self.action);
            self.allocator.destroy(self);
        }
    };

    /// AsyncCallbackHandler: the action's BiDi command, answered when it
    /// completes.
    fn startAsync(self: *Client, action: []const u8, params: std.json.Value, reply: Reply) void {
        const bidi_method = async_actions.get(action) orelse {
            const text = std.fmt.allocPrint(self.allocator, "Action {s} not implemented", .{action}) catch return reply.done(reply.context, false, "Action not implemented");
            defer self.allocator.free(text);
            return reply.done(reply.context, false, text);
        };
        // The contexts a BiDi action names: browsing context ids (a
        // serialized window gives its handle).
        var arena_state = std.heap.ArenaAllocator.init(self.allocator);
        defer arena_state.deinit();
        const command_params = bidiParams(arena_state.allocator(), action, params) catch return reply.done(reply.context, false, "out of memory");
        const pending = self.allocator.create(AsyncCall) catch return reply.done(reply.context, false, "out of memory");
        pending.* = .{ .client = self, .allocator = self.allocator, .action = self.allocator.dupe(u8, action) catch {
            self.allocator.destroy(pending);
            return reply.done(reply.context, false, "out of memory");
        }, .reply = reply };
        self.async_calls.append(self.allocator, pending) catch {
            pending.free();
            return reply.done(reply.context, false, "out of memory");
        };
        self.postBidi(bidi_method, command_params, .{ .context = pending, .done = AsyncCall.done }) catch {
            for (self.async_calls.items, 0..) |item, i| {
                if (item != pending) continue;
                _ = self.async_calls.swapRemove(i);
                break;
            }
            pending.free();
            return reply.done(reply.context, false, "out of memory");
        };
    }

    /// A BiDi command, as a task (as `post` queues a classic one).
    fn postBidi(self: *Client, method: []const u8, params: std.json.Value, completion: remote_end.Completion) error{OutOfMemory}!void {
        const loop = self.browser.event_loop orelse {
            self.remote.runBidi(method, params, completion);
            return;
        };
        const task = try self.allocator.create(BidiTask);
        errdefer self.allocator.destroy(task);
        task.* = .{ .client = self, .arena = .init(self.allocator), .method = undefined, .params = undefined, .completion = completion };
        errdefer task.arena.deinit();
        task.method = try task.arena.allocator().dupe(u8, method);
        task.params = try deepCopy(task.arena.allocator(), params);
        try self.bidi_tasks.append(self.allocator, task);
        loop.eventLoop().queueTask(.{ .callback = BidiTask.runTask, .context = task, .drop = BidiTask.drop, .source = .internal });
    }

    const BidiTask = struct {
        client: ?*Client,
        arena: std.heap.ArenaAllocator,
        method: []const u8,
        params: std.json.Value,
        completion: remote_end.Completion,

        fn runTask(context: ?*anyopaque) void {
            const self: *BidiTask = @ptrCast(@alignCast(context.?));
            defer self.free();
            const client = self.client orelse return self.endUnrun();
            client.forgetBidiTask(self);
            client.remote.runBidi(self.method, self.params, self.completion);
        }

        fn drop(context: ?*anyopaque) void {
            const self: *BidiTask = @ptrCast(@alignCast(context.?));
            if (self.client) |client| client.forgetBidiTask(self);
            self.endUnrun();
            self.free();
        }

        fn endUnrun(self: *BidiTask) void {
            self.completion.done(self.completion.context, .{ .failure = .{ .code = .unknown_error, .message = "the session ended" } });
        }

        fn free(self: *BidiTask) void {
            const allocator = self.arena.child_allocator;
            self.arena.deinit();
            allocator.destroy(self);
        }
    };

    fn forgetBidiTask(self: *Client, task: *BidiTask) void {
        for (self.bidi_tasks.items, 0..) |item, i| {
            if (item != task) continue;
            _ = self.bidi_tasks.swapRemove(i);
            return;
        }
    }

    const async_actions = std.StaticStringMap([]const u8).initComptime(.{
        .{ "bidi.permissions.set_permission", "permissions.setPermission" },
        .{ "bidi.emulation.set_geolocation_override", "emulation.setGeolocationOverride" },
    });

    /// An action's payload as its BiDi command's params: each context given
    /// as a serialized window (a window or frame reference object) becomes
    /// its browsing context id, as wptrunner's get_browsing_context_id reads
    /// a BiDi-serialized window.
    fn bidiParams(arena: std.mem.Allocator, action: []const u8, params: std.json.Value) !std.json.Value {
        _ = action;
        var copy = try deepCopy(arena, params);
        switch (copy) {
            .object => |*o| if (o.getPtr("contexts")) |contexts| switch (contexts.*) {
                .array => |*list| for (list.items) |*item| switch (item.*) {
                    .object => |reference| {
                        const handle = reference.get(window_identifier) orelse reference.get(frame_identifier) orelse continue;
                        item.* = handle;
                    },
                    else => {},
                },
                else => {},
            },
            else => {},
        }
        return copy;
    }
};

/// An empty text that is safe to free (a zero-length slice).
fn emptyText() []u8 {
    return @constCast(@as([]const u8, ""));
}

/// A deep copy of a JSON value, in `arena` - its strings and keys too: a
/// command queued as a task outlives the message it was read from.
fn deepCopy(arena: std.mem.Allocator, value: std.json.Value) !std.json.Value {
    return switch (value) {
        .string => |text| .{ .string = try arena.dupe(u8, text) },
        .number_string => |text| .{ .number_string = try arena.dupe(u8, text) },
        .array => |list| blk: {
            var copy = std.json.Array.init(arena);
            for (list.items) |item| try copy.append(try deepCopy(arena, item));
            break :blk .{ .array = copy };
        },
        .object => |object| blk: {
            var copy: std.json.ObjectMap = .empty;
            var it = object.iterator();
            while (it.next()) |entry| try copy.put(arena, try arena.dupe(u8, entry.key_ptr.*), try deepCopy(arena, entry.value_ptr.*));
            break :blk .{ .object = copy };
        },
        else => value,
    };
}
