//! A WebDriver session's remote end, on its Browser's thread: the session
//! state the remote end steps read and change - the current top-level and
//! current browsing contexts (W3C WebDriver 11), the node references (12),
//! the pending commands - and the steps of each command, given its URL
//! variable and its parameters (the request body's JSON).
//!
//! Transport-free. Two local ends reach it:
//! - an HTTP session (session.zig) posts each command to the Browser's
//!   thread and waits for its answer;
//! - an in-process local end on the Browser's own thread - the WPT runner,
//!   as wptrunner's executor drives a browser - calls `run` between turns
//!   of the event loop and spins the loop until the answer comes.
//! Both run these steps, so the shipped remote end is what the runner
//! tests (lane vendor1, GH #283).
//!
//! A command answers through its completion exactly once: at once, or when
//! the work it waits for ends (a script's promise, an implicit wait). The
//! answer's text is BORROWED for the call.

const std = @import("std");
const runtime = @import("runtime");
const dom = @import("dom");
const interfaces = @import("interfaces");
const browser_mod = @import("browser");
const protocol = @import("protocol.zig");
const node_references = @import("node_references.zig");
const retrieval = @import("retrieval.zig");
const script = @import("script.zig");
const input = @import("input.zig");
const interaction = @import("interaction.zig");
const state_commands = @import("state_commands.zig");
const bidi = @import("bidi.zig");
const bidi_log = @import("bidi_log.zig");

pub const ErrorCode = protocol.ErrorCode;
const Instance = runtime.Instance;
const Browser = browser_mod.Browser;
const BrowsingContext = dom.browser_state.BrowsingContext;

/// The commands the remote end runs on its Browser's thread.
pub const Command = enum {
    // 11.2-11.4
    get_window_handles,
    switch_to_window,
    // 11.6-11.7
    switch_to_frame,
    switch_to_parent_frame,
    // 12.3
    find_element,
    find_elements,
    find_element_from_element,
    find_elements_from_element,
    find_element_from_shadow_root,
    find_elements_from_shadow_root,
    get_active_element,
    get_element_shadow_root,
    // 13.2
    execute_script,
    execute_async_script,
    // 11.8
    get_window_rect,
    set_window_rect,
    minimize_window,
    // 12.4.9-12.4.10
    get_computed_role,
    get_computed_label,
    // 12.5
    element_click,
    element_send_keys,
    // 14
    get_all_cookies,
    get_named_cookie,
    delete_all_cookies,
    // 15.7-15.8
    perform_actions,
    release_actions,
    // Permissions B.1.1
    set_permission,
    // WebAuthn 11.3-11.10
    add_virtual_authenticator,
    remove_virtual_authenticator,
    add_credential,
    get_credentials,
    remove_credential,
    remove_all_credentials,
    set_user_verified,
    set_credential_properties,
};

/// The session timeouts a command reads (8.4): the script timeout, null
/// for none, and the implicit wait timeout.
pub const Timeouts = struct {
    script: ?u64 = protocol.Timeouts.default_script,
    implicit: u64 = protocol.Timeouts.default_implicit,
};

pub const Request = struct {
    command: Command,
    /// The URL variable the command's template names: an element id, a
    /// shadow id, a cookie's name, an authenticator id. BORROWED for `run`.
    id: []const u8 = "",
    /// A second URL variable: a credential id. BORROWED for `run`.
    id2: []const u8 = "",
    /// The parameters: the request body's JSON. BORROWED for `run`.
    parameters: std.json.Value = .null,
    timeouts: Timeouts = .{},
};

pub const Failure = struct {
    code: ErrorCode,
    message: []const u8,
};

/// A command's answer: success with its data as JSON text, or an error.
/// BORROWED for the completion's call.
pub const Answer = union(enum) {
    success: []const u8,
    failure: Failure,
};

/// Who hears a command's answer, on the Browser's thread, exactly once.
pub const Completion = struct {
    context: *anyopaque,
    done: *const fn (context: *anyopaque, answer: Answer) void,
};

/// A node a reference names, or why it names none.
pub const Known = union(enum) {
    node: *Instance,
    failure: Failure,
};

/// Answer `completion` with an error.
pub fn failWith(completion: Completion, failure: Failure) void {
    completion.done(completion.context, .{ .failure = failure });
}

fn remote_end_fail(completion: Completion, code: ErrorCode, message: []const u8) void {
    completion.done(completion.context, .{ .failure = .{ .code = code, .message = message } });
}

/// Answer `completion` with success and its data's JSON text.
pub fn succeedWith(completion: Completion, json: []const u8) void {
    completion.done(completion.context, .{ .success = json });
}

pub const RemoteEnd = struct {
    allocator: std.mem.Allocator,
    browser: *Browser,
    /// The current top-level browsing context, the current browsing context
    /// and its parent (11): browsing context ids, which are window handles.
    top: ?u64 = null,
    current: ?u64 = null,
    parent: ?u64 = null,
    nodes: node_references.Store,
    /// Execute (Async) Script commands awaiting their promise.
    scripts: std.ArrayListUnmanaged(*script.Pending) = .empty,
    /// Find commands waiting out their implicit wait.
    finds: std.ArrayListUnmanaged(*PendingFind) = .empty,
    /// Input commands dispatching their ticks.
    runs: std.ArrayListUnmanaged(*interaction.ActionsRun) = .empty,
    /// Set Permission commands waiting for their change to be delivered.
    permission_waits: std.ArrayListUnmanaged(*state_commands.PermissionWait) = .empty,
    /// The input state of each top-level browsing context the session's
    /// actions used ("browsing context input state map", 15.3).
    input_states: std.ArrayListUnmanaged(*input.InputState) = .empty,
    /// Each top-level browsing context's mouse, which outlives its input
    /// states (`input.Mouse`).
    mice: std.ArrayListUnmanaged(*input.Mouse) = .empty,
    /// The session's WebDriver BiDi subscriptions and where their events go.
    events: bidi_log.Events,

    /// A remote end for `browser`, on its thread. `allocator` outlives it.
    pub fn create(allocator: std.mem.Allocator, browser: *Browser) !*RemoteEnd {
        const self = try allocator.create(RemoteEnd);
        self.* = .{ .allocator = allocator, .browser = browser, .nodes = .init(allocator), .events = .init(allocator, browser) };
        return self;
    }

    /// The session ends: every pending command is answered "the session
    /// ended" now and nothing after (each script reaction frees its own
    /// record when it runs or is dropped).
    pub fn destroy(self: *RemoteEnd) void {
        self.events.deinit();
        for (self.scripts.items) |pending| pending.abandon();
        self.scripts.deinit(self.allocator);
        for (self.finds.items) |pending| pending.cancel();
        self.finds.deinit(self.allocator);
        while (self.runs.pop()) |actions_run| actions_run.cancel();
        self.runs.deinit(self.allocator);
        while (self.permission_waits.items.len > 0) self.permission_waits.items[self.permission_waits.items.len - 1].cancel();
        self.permission_waits.deinit(self.allocator);
        for (self.input_states.items) |state| state.destroy();
        self.input_states.deinit(self.allocator);
        for (self.mice.items) |mouse| {
            mouse.gone();
            self.allocator.destroy(mouse);
        }
        self.mice.deinit(self.allocator);
        self.nodes.deinit();
        self.allocator.destroy(self);
    }

    /// "Set the current top-level browsing context" (11): the traversable
    /// `id`, which is also the current browsing context.
    pub fn setCurrentTopLevel(self: *RemoteEnd, id: u64) void {
        self.top = id;
        self.current = id;
        self.parent = null;
    }

    /// "Set the current browsing context" (11).
    fn setCurrent(self: *RemoteEnd, context: *BrowsingContext) void {
        self.current = context.id;
        self.parent = if (context.parent) |p| p.id else null;
    }

    /// The browsing context `id`, while it is open: not closed or
    /// discarded, and showing a document in a window.
    pub fn openContextById(self: *RemoteEnd, id: u64) ?*BrowsingContext {
        const navigables = dom.browser_state.existingNavigablesIn(self.browser.scope) orelse return null;
        const context = navigables.byId(id) orelse return null;
        if (context.is_closed or context.orphaned) return null;
        if (context.getActiveDocument() == null or context.getActiveWindow() == null) return null;
        return context;
    }

    /// The current browsing context, or null when it is "no longer open".
    pub fn currentBrowsingContext(self: *RemoteEnd) ?*BrowsingContext {
        return self.openContextById(self.current orelse return null);
    }

    /// The Browser's event loop timers, for the remote end's own waits.
    pub fn timers(self: *RemoteEnd) ?runtime.TimerInterface {
        const loop = self.browser.event_loop orelse return null;
        return loop.timerInterface();
    }

    /// "Get the input state" of the top-level browsing context `top`, made
    /// when it has none.
    pub fn inputState(self: *RemoteEnd, top: u64) error{OutOfMemory}!*input.InputState {
        if (self.existingInputState(top)) |state| return state;
        const mouse = try self.mouseOf(top);
        const state = try input.InputState.create(self.allocator, top, &mouse.pointer);
        errdefer state.destroy();
        try self.input_states.append(self.allocator, state);
        return state;
    }

    pub fn existingInputState(self: *RemoteEnd, top: u64) ?*input.InputState {
        for (self.input_states.items) |state| if (state.top == top) return state;
        return null;
    }

    /// The mouse of the top-level browsing context `top`, made when new.
    fn mouseOf(self: *RemoteEnd, top: u64) error{OutOfMemory}!*input.Mouse {
        for (self.mice.items) |mouse| if (mouse.top == top) return mouse;
        const mouse = try self.allocator.create(input.Mouse);
        errdefer self.allocator.destroy(mouse);
        mouse.* = .{ .top = top };
        try self.mice.append(self.allocator, mouse);
        return mouse;
    }

    /// "Reset the input state" of `top`: every source goes, and the devices
    /// of its pen and touch sources (the mouse stays: `input.Mouse`).
    pub fn resetInputState(self: *RemoteEnd, top: u64) void {
        for (self.input_states.items, 0..) |state, i| {
            if (state.top != top) continue;
            _ = self.input_states.swapRemove(i);
            state.destroy();
            return;
        }
    }

    pub fn trackScript(self: *RemoteEnd, pending: *script.Pending) error{OutOfMemory}!void {
        try self.scripts.append(self.allocator, pending);
    }

    pub fn forgetScript(self: *RemoteEnd, pending: *script.Pending) void {
        for (self.scripts.items, 0..) |item, i| {
            if (item != pending) continue;
            _ = self.scripts.swapRemove(i);
            return;
        }
    }

    // ------------------------------------------------------------------
    // Running a command
    // ------------------------------------------------------------------

    /// Run `request`; `completion` hears its answer once, now or later.
    pub fn run(self: *RemoteEnd, request: Request, completion: Completion) void {
        switch (request.command) {
            .get_window_handles => self.getWindowHandles(completion),
            .switch_to_window => self.switchToWindow(request, completion),
            .switch_to_frame => self.switchToFrame(request, completion),
            .switch_to_parent_frame => self.switchToParentFrame(completion),
            .find_element => self.find(request, completion, .document, true),
            .find_elements => self.find(request, completion, .document, false),
            .find_element_from_element => self.find(request, completion, .element, true),
            .find_elements_from_element => self.find(request, completion, .element, false),
            .find_element_from_shadow_root => self.find(request, completion, .shadow_root, true),
            .find_elements_from_shadow_root => self.find(request, completion, .shadow_root, false),
            .get_active_element => self.getActiveElement(completion),
            .get_element_shadow_root => self.getElementShadowRoot(request, completion),
            .execute_script => script.execute(self, request, completion, false),
            .execute_async_script => script.execute(self, request, completion, true),
            .get_window_rect => state_commands.window(self, .get_rect, completion),
            .set_window_rect => state_commands.window(self, .set_rect, completion),
            .minimize_window => state_commands.window(self, .minimize, completion),
            .get_computed_role => state_commands.computedAccessibility(self, true, request.id, completion),
            .get_computed_label => state_commands.computedAccessibility(self, false, request.id, completion),
            .element_click, .element_send_keys => {
                // Step 1-3 of each: open, and a known element.
                _ = self.currentBrowsingContext() orelse return failWith(completion, no_such_window);
                const element = switch (self.knownElement(request.id)) {
                    .node => |node| node,
                    .failure => |f| return failWith(completion, f),
                };
                interaction.ActionsRun.start(self, if (request.command == .element_click) .click else .send_keys, element, request.parameters, completion);
            },
            .get_all_cookies => state_commands.cookies(self, .get_all, "", completion),
            .get_named_cookie => state_commands.cookies(self, .get_named, request.id, completion),
            .delete_all_cookies => state_commands.cookies(self, .delete_all, "", completion),
            .perform_actions => interaction.ActionsRun.start(self, .perform, null, request.parameters, completion),
            .release_actions => interaction.ActionsRun.start(self, .release, null, request.parameters, completion),
            .set_permission => state_commands.setPermission(self, request.parameters, completion),
            inline .add_virtual_authenticator,
            .remove_virtual_authenticator,
            .add_credential,
            .get_credentials,
            .remove_credential,
            .remove_all_credentials,
            .set_user_verified,
            .set_credential_properties,
            => |command| state_commands.webauthn(self, @field(state_commands.WebAuthnCommand, @tagName(command)), request.id, request.id2, request.parameters, completion),
        }
    }

    const fail = remote_end_fail;
    const succeed = succeedWith;

    const no_such_window: Failure = .{ .code = .no_such_window, .message = "the current browsing context is no longer open" };
    const out_of_memory: Failure = .{ .code = .unknown_error, .message = "out of memory" };

    // ------------------------------------------------------------------
    // 12: node references
    // ------------------------------------------------------------------

    /// "Get a known element" (12) in the current browsing context.
    pub fn knownElement(self: *RemoteEnd, reference: []const u8) Known {
        return self.knownElementIn(reference, self.current orelse return .{ .failure = no_such_window });
    }

    /// "Get a known element" in the browsing context `navigable`.
    pub fn knownElementIn(self: *RemoteEnd, reference: []const u8, navigable: u64) Known {
        // Step 1.
        if (!self.nodes.isKnown(reference, navigable)) return .{ .failure = .{ .code = .no_such_element, .message = "no element has that reference in the current browsing context" } };
        // Step 2.
        const node = self.nodes.node(reference);
        // Step 3.
        if (node) |n| if (!n.implements(interfaces.Element.State)) return .{ .failure = .{ .code = .no_such_element, .message = "the reference is no element's" } };
        // Step 4.
        if (node == null or self.isStale(node.?)) return .{ .failure = .{ .code = .stale_element_reference, .message = "the element is not attached to the active document" } };
        return .{ .node = node.? };
    }

    /// "Get a known shadow root" (12.2) in the current browsing context.
    pub fn knownShadowRoot(self: *RemoteEnd, reference: []const u8) Known {
        const navigable = self.current orelse return .{ .failure = no_such_window };
        if (!self.nodes.isKnown(reference, navigable)) return .{ .failure = .{ .code = .no_such_shadow_root, .message = "no shadow root has that reference in the current browsing context" } };
        const node = self.nodes.node(reference);
        if (node) |n| if (!n.implements(interfaces.ShadowRoot.State)) return .{ .failure = .{ .code = .no_such_shadow_root, .message = "the reference is no shadow root's" } };
        if (node == null or self.isDetachedShadowRoot(node.?)) return .{ .failure = .{ .code = .detached_shadow_root, .message = "the shadow root is detached" } };
        return .{ .node = node.? };
    }

    /// "An element is stale if its node document is not the active document
    /// or if it is not connected" (12).
    pub fn isStale(self: *RemoteEnd, element: *Instance) bool {
        _ = self;
        if (!(interfaces.Node.get_isConnected(element) catch false)) return true;
        return !isActiveDocument(nodeDocument(element) orelse return true);
    }

    /// "A shadow root is detached if its node document is not the active
    /// document or if the element node referred to as its host is stale"
    /// (12.2).
    pub fn isDetachedShadowRoot(self: *RemoteEnd, root: *Instance) bool {
        if (!isActiveDocument(nodeDocument(root) orelse return true)) return true;
        const host = interfaces.ShadowRoot.get_host(root) catch return true;
        return self.isStale(host);
    }

    fn nodeDocument(node: *Instance) ?*Instance {
        return interfaces.Node.get_ownerDocument(node) catch null;
    }

    /// Whether `document` is its browsing context's active document - read
    /// from the browsing context, not script's getters (lesson
    /// testing-the-webdriver-remote-end-reads-the-browsing-context-not-
    /// script-getters).
    fn isActiveDocument(document: *Instance) bool {
        const window = (interfaces.Document.get_defaultView(document) catch null) orelse return false;
        const context = dom.browser_state.browsingContextOf(window) orelse return false;
        if (context.is_closed or context.orphaned) return false;
        const active = context.getActiveDocument() orelse return false;
        return @as(*Instance, @ptrCast(@alignCast(active))) == document;
    }

    /// `{"<identifier>":"<id>"}` for `node`, seen in the current browsing
    /// context, into `out`.
    fn writeReference(self: *RemoteEnd, out: *std.Io.Writer, identifier: []const u8, node: *Instance) !void {
        const id = try self.nodes.getOrCreate(node, self.current orelse 0);
        try out.print("{{\"{s}\":\"{s}\"}}", .{ identifier, &id });
    }

    // ------------------------------------------------------------------
    // 12.3: retrieval
    // ------------------------------------------------------------------

    const StartFrom = enum { document, element, shadow_root };

    /// Find Element(s) (12.3.2-12.3.7): steps 1-9 of each.
    fn find(self: *RemoteEnd, request: Request, completion: Completion, from: StartFrom, single: bool) void {
        const parameters = switch (request.parameters) {
            .object => |o| o,
            else => return fail(completion, .invalid_argument, "the parameters are not an object"),
        };
        // Steps 1-2: the location strategy, a keyword of the table.
        const using = switch (parameters.get("using") orelse return fail(completion, .invalid_argument, "using is missing")) {
            .string => |s| s,
            else => return fail(completion, .invalid_argument, "using is not a string"),
        };
        const strategy = retrieval.Strategy.fromKeyword(using) orelse return fail(completion, .invalid_argument, "using names no location strategy");
        // Steps 3-4: the selector, defined (a string: every strategy reads one).
        const selector = switch (parameters.get("value") orelse return fail(completion, .invalid_argument, "value is missing")) {
            .string => |s| s,
            else => return fail(completion, .invalid_argument, "value is not a string"),
        };
        // Step 5.
        const context = self.currentBrowsingContext() orelse return failWith(completion, no_such_window);
        // Step 7: the start node. From the document's, the current browsing
        // context's DOCUMENT, not its document element as the text says:
        // chromedriver passes no root to Selenium's find atom, whose
        // bot.locators.findElements roots at `bot.getDocument()`
        // (chromium/src chrome/test/chromedriver/element_util.cc
        // FindElementCommon; SeleniumHQ/selenium javascript/atoms/locators/
        // locators.js: "var root = opt_root || bot.getDocument();"), and
        // Firefox's dom.find roots at the frame's document (mozilla-firefox
        // remote/shared/DOM.sys.mjs find_: "rootNode =
        // container.frame.document; ... startNode = rootNode"). It shows
        // in every browser's run of html/dom/aria-element-reflection-
        // labelledby.html, whose ":scope" selector finds the root element
        // (docs/lessons/testing-wpt-testdriver-selectors-can-test-the-wrong-
        // node.md); golden rule 2, two browsers read (Safari's WebDriver
        // runs the same atoms).
        const start: *Instance = switch (from) {
            .document => @ptrCast(@alignCast(context.getActiveDocument() orelse return failWith(completion, no_such_window))),
            .element => switch (self.knownElement(request.id)) {
                .node => |node| node,
                .failure => |f| return failWith(completion, f),
            },
            .shadow_root => switch (self.knownShadowRoot(request.id)) {
                .node => |node| node,
                .failure => |f| return failWith(completion, f),
            },
        };
        self.findFrom(start, strategy, selector, single, request.timeouts.implicit, completion);
    }

    /// "Find" (12.3) from `start`: the elements, or - while there are none
    /// and the implicit wait timeout has not passed - a wait for them.
    fn findFrom(self: *RemoteEnd, start: *Instance, strategy: retrieval.Strategy, selector: []const u8, single: bool, implicit_ms: u64, completion: Completion) void {
        var found: std.ArrayList(*Instance) = .empty;
        defer found.deinit(self.allocator);
        retrieval.locate(self.allocator, start, strategy, selector, &found) catch |err| return switch (err) {
            error.InvalidSelector => fail(completion, .invalid_selector, "the selector does not parse, or selects no element"),
            error.UnknownError => fail(completion, .unknown_error, "the location strategy failed"),
            error.OutOfMemory => failWith(completion, out_of_memory),
        };
        // Step 7: "While elements returned is empty and timer's timeout fired
        // flag is not set": try again on a timer.
        if (found.items.len == 0 and implicit_ms > 0) {
            if (PendingFind.start(self, start, strategy, selector, single, implicit_ms, completion)) return;
        }
        self.answerFound(found.items, single, completion);
    }

    /// Steps 8-10: each element as its web element reference object; Find
    /// Element answers the first, or no such element.
    fn answerFound(self: *RemoteEnd, elements: []const *Instance, single: bool, completion: Completion) void {
        if (single and elements.len == 0) return fail(completion, .no_such_element, "no element matches the selector");
        var out: std.Io.Writer.Allocating = .init(self.allocator);
        defer out.deinit();
        const w = &out.writer;
        const written: anyerror!void = blk: {
            if (single) break :blk self.writeReference(w, script.element_identifier, elements[0]);
            w.writeByte('[') catch |err| break :blk err;
            for (elements, 0..) |element, i| {
                if (i > 0) w.writeByte(',') catch |err| break :blk err;
                self.writeReference(w, script.element_identifier, element) catch |err| break :blk err;
            }
            w.writeByte(']') catch |err| break :blk err;
        };
        written catch return failWith(completion, out_of_memory);
        succeed(completion, out.written());
    }

    /// Get Active Element (12.3.8).
    fn getActiveElement(self: *RemoteEnd, completion: Completion) void {
        // Step 1.
        const context = self.currentBrowsingContext() orelse return failWith(completion, no_such_window);
        const document: *Instance = @ptrCast(@alignCast(context.getActiveDocument() orelse return failWith(completion, no_such_window)));
        // Step 3: the document's active element.
        const active = (interfaces.DocumentOrShadowRoot.get_activeElement(document) catch null) orelse
            return fail(completion, .no_such_element, "the document has no active element");
        var out: std.Io.Writer.Allocating = .init(self.allocator);
        defer out.deinit();
        self.writeReference(&out.writer, script.element_identifier, active) catch return failWith(completion, out_of_memory);
        succeed(completion, out.written());
    }

    /// Get Element Shadow Root (12.3.9).
    fn getElementShadowRoot(self: *RemoteEnd, request: Request, completion: Completion) void {
        // Step 1.
        _ = self.currentBrowsingContext() orelse return failWith(completion, no_such_window);
        // Step 3.
        const element = switch (self.knownElement(request.id)) {
            .node => |node| node,
            .failure => |f| return failWith(completion, f),
        };
        // Step 4: "element's shadow root" - whatever its mode: the DOM's, not
        // the shadowRoot getter's (which hides a closed one).
        const root = dom.custom_elements.shadowRootOf(element) orelse
            return fail(completion, .no_such_shadow_root, "the element has no shadow root");
        var out: std.Io.Writer.Allocating = .init(self.allocator);
        defer out.deinit();
        self.writeReference(&out.writer, script.shadow_identifier, root) catch return failWith(completion, out_of_memory);
        succeed(completion, out.written());
    }

    /// "JSON clone" (13.2) of `value`, read in `realm`, its node references
    /// seen in the browsing context `navigable`: what Execute Script answers
    /// for it, as JSON text. OWNED by the remote end's allocator.
    /// error.JavascriptError, StaleElementReference or DetachedShadowRoot
    /// as the clone's own.
    pub fn cloneJson(self: *RemoteEnd, realm: runtime.Context, value: runtime.JSValue, navigable: u64) ![]u8 {
        var out: std.Io.Writer.Allocating = .init(self.allocator);
        errdefer out.deinit();
        var clone: script.Clone = .{ .remote = self, .realm = realm, .navigable = navigable, .out = &out.writer };
        defer clone.deinit();
        try clone.value(value);
        return out.toOwnedSlice();
    }

    /// Where the session's WebDriver BiDi events go (null: nowhere).
    pub fn setEventSink(self: *RemoteEnd, sink: ?bidi_log.EventSink) void {
        self.events.sink = sink;
    }

    /// Run the WebDriver BiDi command `method` (bidi.zig).
    pub fn runBidi(self: *RemoteEnd, method: []const u8, params: std.json.Value, completion: Completion) void {
        bidi.run(self, method, params, completion);
    }

    // ------------------------------------------------------------------
    // 11.2-11.4: windows
    // ------------------------------------------------------------------

    /// Get Window Handles (11.4): every open top-level browsing context's
    /// window handle - its id - in the Browser's order.
    fn getWindowHandles(self: *RemoteEnd, completion: Completion) void {
        var ids: [256]u64 = undefined;
        const count = @min(self.browser.traversableIds(&ids), ids.len);
        var out: std.Io.Writer.Allocating = .init(self.allocator);
        defer out.deinit();
        const w = &out.writer;
        const written: anyerror!void = blk: {
            w.writeByte('[') catch |err| break :blk err;
            for (ids[0..count], 0..) |id, i| {
                w.print("{s}\"{d}\"", .{ if (i == 0) "" else ",", id }) catch |err| break :blk err;
            }
            w.writeByte(']') catch |err| break :blk err;
        };
        written catch return failWith(completion, out_of_memory);
        succeed(completion, out.written());
    }

    /// Switch To Window (11.3): the open top-level browsing context whose
    /// window handle is `handle` becomes the current top-level browsing
    /// context.
    fn switchToWindow(self: *RemoteEnd, request: Request, completion: Completion) void {
        const handle = switch (request.parameters) {
            .object => |o| switch (o.get("handle") orelse return fail(completion, .invalid_argument, "handle is missing")) {
                .string => |s| s,
                else => return fail(completion, .invalid_argument, "handle is not a string"),
            },
            else => return fail(completion, .invalid_argument, "the parameters are not an object"),
        };
        const id = std.fmt.parseInt(u64, handle, 10) catch return fail(completion, .no_such_window, "no window has that handle");
        const context = self.openContextById(id) orelse return fail(completion, .no_such_window, "no window has that handle");
        if (!context.isTopLevel()) return fail(completion, .no_such_window, "no window has that handle");
        self.setCurrentTopLevel(id);
        succeed(completion, "null");
    }

    // ------------------------------------------------------------------
    // 11.6-11.7: frames
    // ------------------------------------------------------------------

    /// Switch To Frame (11.6).
    fn switchToFrame(self: *RemoteEnd, request: Request, completion: Completion) void {
        const parameters = switch (request.parameters) {
            .object => |o| o,
            else => return fail(completion, .invalid_argument, "the parameters are not an object"),
        };
        // Step 1: id; absent reads as undefined, which is no valid id.
        const id = parameters.get("id") orelse return fail(completion, .invalid_argument, "id is missing");
        switch (id) {
            // "id is null": the current top-level browsing context.
            .null => {
                const top = self.openContextById(self.top orelse return failWith(completion, no_such_window)) orelse return failWith(completion, no_such_window);
                self.setCurrent(top);
            },
            // "id is a Number object".
            .integer, .float, .number_string => {
                const n = numberOf(id);
                // Step 3.1.
                if (!(n >= 0 and n <= 65535) or @floor(n) != n) return fail(completion, .invalid_argument, "id is not an index from 0 to 65535");
                const context = self.currentBrowsingContext() orelse return failWith(completion, no_such_window);
                // Steps 4-6: the window's document-tree child navigable at
                // that index - a supported property index of the window.
                const child = self.childAt(context, @intFromFloat(n)) orelse return fail(completion, .no_such_frame, "the window has no child at that index");
                self.setCurrent(child);
            },
            // "id represents a web element".
            .object => |object| {
                const reference = switch (object.get(script.element_identifier) orelse return fail(completion, .invalid_argument, "id is no web element reference")) {
                    .string => |s| s,
                    else => return fail(completion, .invalid_argument, "a web element reference is not a string"),
                };
                const context = self.currentBrowsingContext() orelse return failWith(completion, no_such_window);
                const element = switch (self.knownElement(reference)) {
                    .node => |node| node,
                    .failure => |f| return failWith(completion, f),
                };
                // Step 4: a frame or iframe element.
                if (!isFrameElement(element)) return fail(completion, .no_such_frame, "the element is no frame or iframe");
                // Step 5: its content navigable's active browsing context.
                const child = childOf(context, element) orelse return fail(completion, .no_such_frame, "the frame has no content navigable");
                self.setCurrent(child);
            },
            else => return fail(completion, .invalid_argument, "id is not null, a number or a web element reference"),
        }
        succeed(completion, "null");
    }

    /// Switch To Parent Frame (11.7).
    fn switchToParentFrame(self: *RemoteEnd, completion: Completion) void {
        // Step 1: already at the top - success while it is open.
        if (self.parent == null or self.current == self.top) {
            _ = self.currentBrowsingContext() orelse return failWith(completion, no_such_window);
            return succeed(completion, "null");
        }
        // Step 2: the current parent browsing context, still open.
        const parent = self.openContextById(self.parent.?) orelse return failWith(completion, no_such_window);
        // Step 4.
        self.setCurrent(parent);
        succeed(completion, "null");
    }

    /// A JSON number's value (NaN for anything else).
    fn numberOf(value: std.json.Value) f64 {
        return switch (value) {
            .integer => |i| @floatFromInt(i),
            .float => |f| f,
            .number_string => |text| std.fmt.parseFloat(f64, text) catch std.math.nan(f64),
            else => std.math.nan(f64),
        };
    }

    fn isFrameElement(element: *Instance) bool {
        return element.implements(interfaces.HTMLIFrameElement.State) or element.implements(interfaces.HTMLFrameElement.State);
    }

    /// The child browsing context whose container is `element`.
    fn childOf(context: *BrowsingContext, element: *Instance) ?*BrowsingContext {
        for (context.children.items) |child| {
            const container = child.container orelse continue;
            if (@as(*Instance, @ptrCast(@alignCast(container))) != element) continue;
            if (child.is_closed or child.orphaned or child.getActiveWindow() == null) return null;
            return child;
        }
        return null;
    }

    /// The window's document-tree child navigable at `index` (HTML 7.2.3.1,
    /// a WindowProxy's supported property indices): the frame and iframe
    /// elements of its document's tree that have one, in tree order.
    fn childAt(self: *RemoteEnd, context: *BrowsingContext, index: usize) ?*BrowsingContext {
        const document: *Instance = @ptrCast(@alignCast(context.getActiveDocument() orelse return null));
        var frames: std.ArrayList(*Instance) = .empty;
        defer frames.deinit(self.allocator);
        retrieval.locate(self.allocator, document, .css_selector, "iframe, frame", &frames) catch return null;
        var n: usize = 0;
        for (frames.items) |element| {
            const child = childOf(context, element) orelse continue;
            if (n == index) return child;
            n += 1;
        }
        return null;
    }
};

/// A Find waiting out the implicit wait timeout (12.3 "Find" step 7): it
/// tries again on a timer until something matches or the timeout passes.
pub const PendingFind = struct {
    remote: *RemoteEnd,
    completion: Completion,
    /// The start node, weakly: gone, it finds nothing more.
    start_node: @import("html").user_input.Weak,
    strategy: retrieval.Strategy,
    /// OWNED.
    selector: []u8,
    single: bool,
    deadline_ms: i64,
    timer: runtime.TimerInterface,
    timer_id: ?runtime.TimerId = null,

    /// How often the remote end looks again.
    const interval_ms: u64 = 50;

    /// Start waiting; false (nothing started) when no timer can be armed.
    fn start(remote: *RemoteEnd, start_node: *Instance, strategy: retrieval.Strategy, selector: []const u8, single: bool, implicit_ms: u64, completion: Completion) bool {
        const timer = remote.timers() orelse return false;
        const self = remote.allocator.create(PendingFind) catch return false;
        const copy = remote.allocator.dupe(u8, selector) catch {
            remote.allocator.destroy(self);
            return false;
        };
        self.* = .{
            .remote = remote,
            .completion = completion,
            .start_node = .of(start_node),
            .strategy = strategy,
            .selector = copy,
            .single = single,
            .deadline_ms = @import("clock").monotonicMillis() + @as(i64, @intCast(implicit_ms)),
            .timer = timer,
        };
        remote.finds.append(remote.allocator, self) catch {
            self.free();
            return false;
        };
        self.arm();
        return true;
    }

    fn arm(self: *PendingFind) void {
        const left = self.deadline_ms - @import("clock").monotonicMillis();
        const wait: u64 = @intCast(@max(0, @min(left, @as(i64, interval_ms))));
        self.timer_id = self.timer.setTimeout(wait, &fire, self);
    }

    fn fire(data: ?*anyopaque) void {
        const self: *PendingFind = @ptrCast(@alignCast(data.?));
        self.timer_id = null;
        const remote = self.remote;
        var found: std.ArrayList(*Instance) = .empty;
        defer found.deinit(remote.allocator);
        if (self.start_node.get()) |start_node| {
            retrieval.locate(remote.allocator, start_node, self.strategy, self.selector, &found) catch {};
        }
        if (found.items.len == 0 and @import("clock").monotonicMillis() < self.deadline_ms) return self.arm();
        const completion = self.completion;
        const single = self.single;
        self.finish();
        remote.answerFound(found.items, single, completion);
    }

    /// The remote end ends: the wait stops, and the command is answered -
    /// its local end may be waiting on it.
    fn cancel(self: *PendingFind) void {
        if (self.timer_id) |id| _ = self.timer.clearTimeout(id);
        self.timer_id = null;
        const completion = self.completion;
        self.free();
        RemoteEnd.fail(completion, .unknown_error, "the session ended");
    }

    fn finish(self: *PendingFind) void {
        const remote = self.remote;
        for (remote.finds.items, 0..) |item, i| {
            if (item != self) continue;
            _ = remote.finds.swapRemove(i);
            break;
        }
        self.free();
    }

    fn free(self: *PendingFind) void {
        self.remote.allocator.free(self.selector);
        self.remote.allocator.destroy(self);
    }
};
