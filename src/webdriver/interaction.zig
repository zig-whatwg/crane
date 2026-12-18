//! The remote end's input commands, which dispatch over time: Perform
//! Actions and Release Actions (15.7-15.8), Element Click (12.5.1) and
//! Element Send Keys (12.5.3).
//!
//! A command reaches the page from outside it, as a task: its first step is
//! queued on the target window's event loop, so every task the page queued
//! before the command was sent has run when its steps start (Chrome's remote
//! end reaches the renderer through IPC, as a task; lane loop1 and
//! permissions/permissions-garbage-collect.https.html showed the order
//! matters). Each tick of actions is then an input task (TaskSource
//! .user_input: Chrome injects each event through the browser process into
//! the renderer's input queue, widget_input_handler_manager.cc), and the
//! next tick waits the tick's duration on a timer. The command answers once
//! the last tick's events are dispatched.
//!
//! Lifetimes: a run holds the elements it acts on weakly (html.user_input
//! .Weak); its queued task never owns it (`StartTask`), so a run ended by its
//! remote end leaves nothing a task or timer could reach.

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const dom = @import("dom");
const interfaces = @import("interfaces");
const html = @import("html");
const keys = @import("keys.zig");
const input = @import("input.zig");
const remote_end = @import("remote_end.zig");

const Instance = runtime.Instance;
const RemoteEnd = remote_end.RemoteEnd;
const Completion = remote_end.Completion;
const Failure = input.Failure;
const Weak = input.Weak;
const user_input = html.user_input;
const focus = html.focus;
const form_associated = html.form_associated;
const invalid = input.invalid;
const out_of_memory = input.out_of_memory;

pub const Kind = enum { perform, release, click, send_keys };

/// A command's queued step. It never owns the run: the run's end clears
/// `run` (`ActionsRun.cancelTask`), and the task frees only itself - when it
/// runs, or when its loop drops it unrun.
const StepTask = struct {
    allocator: std.mem.Allocator,
    run: ?*ActionsRun,
    /// A tick, queued as an input event's task: its events are dispatched
    /// when it runs.
    tick: bool = false,

    fn runTask(context: ?*anyopaque) void {
        const self: *StepTask = @ptrCast(@alignCast(context.?));
        const owner = self.run;
        const tick = self.tick;
        self.allocator.destroy(self);
        const run = owner orelse return;
        run.task = null;
        run.tick_queued = tick;
        ActionsRun.fire(run);
    }

    fn drop(context: ?*anyopaque) void {
        const self: *StepTask = @ptrCast(@alignCast(context.?));
        if (self.run) |run| run.task = null;
        self.allocator.destroy(self);
    }
};

pub const ActionsRun = struct {
    remote: *RemoteEnd,
    completion: Completion,
    kind: Kind,
    /// The top-level browsing context whose input state the run uses, and
    /// the browsing context it dispatches in (the current ones at its start).
    top: u64,
    context: u64,
    loop: runtime.EventLoop,
    ticks: std.ArrayListUnmanaged(input.Tick) = .empty,
    next_tick: usize = 0,
    started: bool = false,
    /// Element Click's and Element Send Keys' element.
    element: ?Weak = null,
    /// Element Send Keys' text. OWNED.
    text: []u8 = &.{},
    /// Where key events go: the element's node document (Send Keys); null
    /// for the context's active document at each tick.
    key_document: ?Weak = null,
    /// The run's own input source (Element Click's pointer, Element Send
    /// Keys' keys), removed when it ends. OWNED.
    own_source: ?[]u8 = null,
    task: ?*StepTask = null,
    tick_queued: bool = false,
    timer: ?runtime.TimerInterface = null,
    timer_id: ?runtime.TimerId = null,

    /// Start `kind` in the current browsing context: its first step is
    /// queued as a task. `parameters` is the request's JSON (read now).
    pub fn start(remote: *RemoteEnd, kind: Kind, element: ?*Instance, parameters: std.json.Value, completion: Completion) void {
        const context = remote.currentBrowsingContext() orelse return remote_end.failWith(completion, input.noSuchWindow());
        const top = remote.top orelse return remote_end.failWith(completion, input.noSuchWindow());
        const window: *Instance = @ptrCast(@alignCast(context.getActiveWindow() orelse return remote_end.failWith(completion, input.noSuchWindow())));
        const loop = window.ctx.getOptionalEventLoop() orelse return remote_end.failWith(completion, .{ .code = .unknown_error, .message = "the window has no event loop" });
        const allocator = remote.allocator;
        const self = allocator.create(ActionsRun) catch return remote_end.failWith(completion, out_of_memory);
        self.* = .{
            .remote = remote,
            .completion = completion,
            .kind = kind,
            .top = top,
            .context = context.id,
            .loop = loop,
            .element = if (element) |e| Weak.of(e) else null,
            .timer = remote.timers(),
        };
        // What the request carries is read now, as the remote end steps
        // read their parameters before anything is dispatched.
        const failure: ?Failure = switch (kind) {
            // 15.7 step 5: "extract an action sequence".
            .perform => blk: {
                const state = remote.inputState(top) catch break :blk out_of_memory;
                break :blk input.extractActionSequence(state, allocator, parameters, &self.ticks);
            },
            .release, .click => null,
            // 12.5.3 steps 1-2: "text" is a string.
            .send_keys => blk: {
                const text = switch (parameters) {
                    .object => |o| switch (o.get("text") orelse break :blk invalid("text is missing")) {
                        .string => |s| s,
                        else => break :blk invalid("text is not a string"),
                    },
                    else => break :blk invalid("the parameters are not an object"),
                };
                self.text = allocator.dupe(u8, text) catch break :blk out_of_memory;
                break :blk null;
            },
        };
        if (failure) |f| {
            self.free();
            return remote_end.failWith(completion, f);
        }
        remote.runs.append(allocator, self) catch {
            self.free();
            return remote_end.failWith(completion, out_of_memory);
        };
        if (!self.queueStep(false)) self.finish(.{ .code = .unknown_error, .message = "the window's event loop takes no task" });
    }

    /// Queue the next step as a task: the first as the remote end's own
    /// (TaskSource .internal), each tick as an input task (.user_input),
    /// which the loop orders by its input rule (src/browser/event_loop.zig
    /// `inputFirst`; lane loop1).
    fn queueStep(self: *ActionsRun, tick: bool) bool {
        const task = self.remote.allocator.create(StepTask) catch return false;
        task.* = .{ .allocator = self.remote.allocator, .run = self, .tick = tick };
        self.task = task;
        self.loop.queueTask(.{ .callback = StepTask.runTask, .context = task, .drop = StepTask.drop, .source = if (tick) .user_input else .internal });
        return true;
    }

    fn cancelTask(self: *ActionsRun) void {
        const task = self.task orelse return;
        self.task = null;
        task.run = null;
    }

    fn cancelTimer(self: *ActionsRun) void {
        const id = self.timer_id orelse return;
        self.timer_id = null;
        if (self.timer) |timer| _ = timer.clearTimeout(id);
    }

    fn arm(self: *ActionsRun, delay_ms: f64) bool {
        const timer = self.timer orelse return false;
        const ms: u64 = if (delay_ms <= 0) 0 else @intFromFloat(@ceil(delay_ms));
        self.timer_id = timer.setTimeout(ms, &timerFired, self);
        return true;
    }

    fn timerFired(data: ?*anyopaque) void {
        const self: *ActionsRun = @ptrCast(@alignCast(data.?));
        self.timer_id = null;
        fire(self);
    }

    /// The run's next step, from its task or its timer.
    fn fire(self: *ActionsRun) void {
        if (!self.started) {
            self.started = true;
            if (self.startSteps()) |failure| return self.finish(failure);
        }
        if (self.next_tick < self.ticks.items.len) {
            // The tick's events are an input event's task.
            if (!self.tick_queued) {
                if (self.queueStep(true)) return;
            }
            self.tick_queued = false;
            const tick = &self.ticks.items[self.next_tick];
            self.next_tick += 1;
            if (self.dispatch(tick)) |failure| return self.finish(failure);
            // "Wait until ... at least tick duration milliseconds have
            // passed", then the next tick - or the end - as a new task.
            if (self.arm(tick.duration())) return;
        }
        self.finish(null);
    }

    fn dispatch(self: *ActionsRun, tick: *input.Tick) ?Failure {
        const state = self.remote.inputState(self.top) catch return out_of_memory;
        const context = self.remote.openContextById(self.context) orelse return input.noSuchWindow();
        const document: ?*Instance = if (self.key_document) |weak| weak.get() else if (context.getActiveDocument()) |d| @ptrCast(@alignCast(d)) else null;
        return input.dispatchTick(.{
            .state = state,
            .document = document,
            .resolver = resolveOrigin,
            .resolver_context = self,
            // Release Actions' undo actions are the cancel list itself.
            .record_undo = self.kind != .release,
        }, tick);
    }

    /// "Get a WebElement origin": the known element the reference names in
    /// the run's browsing context.
    fn resolveOrigin(context: *anyopaque, reference: []const u8) input.Resolved {
        const self: *ActionsRun = @ptrCast(@alignCast(context));
        return switch (self.remote.knownElementIn(reference, self.context)) {
            .node => |node| .{ .element = node },
            .failure => |f| .{ .failure = f },
        };
    }

    /// The command's own steps before its ticks, in its first task.
    fn startSteps(self: *ActionsRun) ?Failure {
        return switch (self.kind) {
            .perform => null,
            .release => self.startRelease(),
            .click => self.startElementClick(),
            .send_keys => self.startElementSendKeys(),
        };
    }

    /// The run ends: its own source goes, Release Actions resets the input
    /// state, and the command answers.
    fn finish(self: *ActionsRun, failure: ?Failure) void {
        const remote = self.remote;
        const completion = self.completion;
        for (remote.runs.items, 0..) |item, i| {
            if (item != self) continue;
            _ = remote.runs.swapRemove(i);
            break;
        }
        if (self.own_source) |id| {
            if (remote.existingInputState(self.top)) |state| state.removeSource(id);
        }
        // 15.8 step 8: "reset the input state".
        if (self.kind == .release and failure == null) remote.resetInputState(self.top);
        // The failure's words may be the run's own: answer before freeing.
        if (failure) |f| remote_end.failWith(completion, f) else remote_end.succeedWith(completion, "null");
        self.free();
    }

    /// The remote end ends: the run stops, answered.
    pub fn cancel(self: *ActionsRun) void {
        const completion = self.completion;
        self.free();
        remote_end.failWith(completion, .{ .code = .unknown_error, .message = "the session ended" });
    }

    fn free(self: *ActionsRun) void {
        const allocator = self.remote.allocator;
        self.cancelTask();
        self.cancelTimer();
        input.freeTicks(allocator, &self.ticks);
        if (self.own_source) |id| allocator.free(id);
        allocator.free(self.text);
        allocator.destroy(self);
    }

    // ------------------------------------------------------------------------
    // Release Actions (15.8)
    // ------------------------------------------------------------------------

    /// Steps 6-7: the input cancel list, in reverse order, as one tick each
    /// ("dispatch actions" with the undo actions: each action its own tick,
    /// as the list is one action per tick).
    fn startRelease(self: *ActionsRun) ?Failure {
        const allocator = self.remote.allocator;
        const state = self.remote.existingInputState(self.top) orelse return null;
        // Each undo action moves out of the list into its tick, last first.
        while (state.cancel_list.pop()) |undo| {
            var action = undo;
            const tick = self.ticks.addOne(allocator) catch {
                action.deinit(allocator);
                return out_of_memory;
            };
            tick.* = .{};
            tick.actions.append(allocator, action) catch {
                action.deinit(allocator);
                return out_of_memory;
            };
        }
        return null;
    }

    // ------------------------------------------------------------------------
    // Element Click (12.5.1)
    // ------------------------------------------------------------------------

    fn startElementClick(self: *ActionsRun) ?Failure {
        const allocator = self.remote.allocator;
        // Step 3: "get a known element" - checked again now that the step
        // runs.
        const element = input.knownElement(self.element) orelse return input.staleElement();
        // Step 4: an input in the File Upload state: invalid argument.
        if (form_associated.isInput(element)) {
            var buffer: [16]u8 = undefined;
            if (std.mem.eql(u8, form_associated.inputType(element, &buffer), "file")) {
                return invalid("a file input cannot be clicked");
            }
        }
        // Step 5: "Scroll into view the element's container" - the element's
        // scrollIntoView, which reads its box: in a browser that updates
        // style and layout first, and in Crane the style half
        // (Element.scrollIntoView). A style change script makes in the
        // click's handlers transitions from the style this read saw, as it
        // does from the one a browser's driver reads
        // (fullscreen/rendering/fullscreen-css-transition.html). WebDriver's
        // "scroll into view" discards what scrollIntoView returns: a promise
        // of the ELEMENT's realm, handed over OWNED as every impl result is -
        // so released here (lane codegen1: dropped unreleased, its handle
        // kept that realm for the life of the process).
        if (interfaces.Element.call_scrollIntoView(element, .notPassed())) |result| {
            (engine.Owned{ .value = result }).release();
        } else |_| {}
        // Steps 6-7: in view and not obscured - without layout, a connected
        // element is both.
        // Step 8, an option element: its container is what is clicked.
        if (form_associated.isElementNamed(element, "option")) return self.clickOption(element);
        // Step 8, otherwise: a pointer source of its own (8.3-8.5), then
        // pointerMove to the element, pointerDown and pointerUp with button
        // 0, as one list of actions (8.7-8.16) - every mouse source moves the
        // one mouse.
        const id = allocator.dupe(u8, "__element_click") catch return out_of_memory;
        self.own_source = id;
        const tick = self.ticks.addOne(allocator) catch return out_of_memory;
        tick.* = .{};
        const actions = [_]input.Action{
            .{ .source_type = .pointer, .source_id = &.{}, .subtype = .pointer_move, .origin = .{ .element = Weak.of(element) } },
            .{ .source_type = .pointer, .source_id = &.{}, .subtype = .pointer_down },
            .{ .source_type = .pointer, .source_id = &.{}, .subtype = .pointer_up },
        };
        for (actions) |action| {
            var copy = action;
            copy.source_id = allocator.dupe(u8, id) catch return out_of_memory;
            tick.actions.append(allocator, copy) catch {
                allocator.free(copy.source_id);
                return out_of_memory;
            };
        }
        return null;
    }

    /// Element Click step 8 for an option element.
    fn clickOption(self: *ActionsRun, option: *Instance) ?Failure {
        const state = self.remote.inputState(self.top) catch return out_of_memory;
        const modifiers = state.globalModifiers();
        // 8.1: "Let parent node be the element's container": its select.
        var container = form_associated.parentOf(option) orelse return null;
        if (form_associated.isElementNamed(container, "optgroup")) container = form_associated.parentOf(container) orelse return null;
        // 8.2-8.5: mouseOver, mouseMove and mouseDown at it, then the
        // focusing steps.
        _ = user_input.fireMouseEvent(container, "mouseover", modifiers, 0, 0, 0, null);
        _ = user_input.fireMouseEvent(container, "mousemove", modifiers, 0, 0, 0, null);
        _ = user_input.fireMouseEvent(container, "mousedown", modifiers, 0, 1, 1, null);
        focus.focusingSteps(container, null, .click);
        // 8.6: "If element is not disabled": input, the selectedness, change.
        if (!(interfaces.HTMLOptionElement.get_disabled(option) catch true)) {
            form_associated.fireSimpleEvent(container, "input", .{ .bubbles = true, .composed = true }) catch {};
            const previous = interfaces.HTMLOptionElement.get_selected(option) catch false;
            const multiple = form_associated.isSelect(container) and (interfaces.HTMLSelectElement.get_multiple(container) catch false);
            interfaces.HTMLOptionElement.set_selected(option, if (multiple) !previous else true) catch {};
            if (!previous) form_associated.fireSimpleEvent(container, "change", .{ .bubbles = true }) catch {};
        }
        // 8.7-8.8: mouseUp and click at it.
        _ = user_input.fireMouseEvent(container, "mouseup", modifiers, 0, 0, 1, null);
        _ = user_input.fireMouseEvent(container, "click", modifiers, 0, 0, 1, null);
        return null;
    }

    // ------------------------------------------------------------------------
    // Element Send Keys (12.5.3)
    // ------------------------------------------------------------------------

    fn startElementSendKeys(self: *ActionsRun) ?Failure {
        const allocator = self.remote.allocator;
        // Step 5: "get a known element".
        const element = input.knownElement(self.element) orelse return input.staleElement();
        const document = (interfaces.Node.get_ownerDocument(element) catch null) orelse return input.staleElement();
        self.key_document = Weak.of(document);
        // Step 6: "Let file be true if element is input element in the file
        // upload state". With strict file interactability false (the
        // default), step 7 is skipped for it and step 8 selects the files.
        if (form_associated.isInput(element)) {
            var buffer: [16]u8 = undefined;
            if (std.mem.eql(u8, form_associated.inputType(element, &buffer), "file")) {
                return self.selectFiles(element);
            }
        }
        // Step 7.6: "If element is not keyboard-interactable": an element
        // with a focusable area, the body element, or the document element.
        const keyboard_interactable = focus.isFocusableArea(element) or
            element == (interfaces.Document.get_body(document) catch null) or
            element == (interfaces.Document.get_documentElement(document) catch null);
        if (!keyboard_interactable) return .{ .code = .element_not_interactable, .message = "the element cannot take keyboard input" };
        // Step 7.7: "If element is not the active element run the focusing
        // steps for the element." Step 8, otherwise: "If element does not
        // currently have focus", the caret goes to the end of its value.
        const was_focused = focus.currentlyFocusedArea(document) == element;
        if (!was_focused) focus.focusingSteps(element, null, .other);
        if (!was_focused) moveCaretToEnd(element);
        // Steps 9-13: a new key source, and "dispatch actions for a string".
        const id = allocator.dupe(u8, "__element_send_keys") catch return out_of_memory;
        self.own_source = id;
        return self.dispatchActionsForString(id);
    }

    /// Element Send Keys step 8, "file is true": the files `text` names - on
    /// this host, as the WPT server's fs_path() substitution gives them -
    /// become `element`'s selected files.
    fn selectFiles(self: *ActionsRun, element: *Instance) ?Failure {
        const allocator = self.remote.allocator;
        const host = @import("host");
        // 8.1. "Let files be the result of splitting text on the newline
        // (\n) character."
        var paths: std.ArrayListUnmanaged([]const u8) = .empty;
        defer paths.deinit(allocator);
        var split = std.mem.splitScalar(u8, self.text, '\n');
        while (split.next()) |path| paths.append(allocator, path) catch return out_of_memory;
        // 8.2. "If files is of 0 length, return an error with error code
        // invalid argument."
        if (paths.items.len == 0) return invalid("no file was named");
        // 8.3-8.4. Without a multiple attribute, exactly one file.
        const multiple = interfaces.Element.call_hasAttribute(element, runtime.DOMString.initInterned("multiple")) catch false;
        if (!multiple and paths.items.len != 1) return invalid("the input takes one file");
        // 8.5. "Verify that each file given by the user exists": each is read
        // whole now, before any is selected.
        const contents = allocator.alloc([]u8, paths.items.len) catch return out_of_memory;
        var read: usize = 0;
        defer {
            for (contents[0..read]) |bytes| allocator.free(bytes);
            allocator.free(contents);
        }
        for (paths.items, contents) |path, *bytes| {
            if (path.len == 0 or !std.fs.path.isAbsolute(path)) return invalid("a file path must be absolute");
            bytes.* = host.cwd().readFileAlloc(host.io(), path, allocator, .limited(256 * 1024 * 1024)) catch |err| switch (err) {
                error.OutOfMemory => return out_of_memory,
                else => return invalid("a named file does not exist"),
            };
            read += 1;
        }
        // 8.6. "Complete implementation specific steps equivalent to setting
        // the selected files on the input element. If multiple is true files
        // are be appended to element's selected files." Each is a File named
        // by its path's last component, of the type "" (no platform MIME
        // mapping is consulted), in the input's realm.
        const realm = element.ctx;
        const list = (interfaces.HTMLInputElement.get_files(element) catch return out_of_memory) orelse
            return invalid("the input has no selected files list");
        if (!multiple) dom.file_lists.clear(list) catch return .{ .code = .unknown_error, .message = "FileList is not installed" };
        for (paths.items, contents) |path, bytes| {
            // `new File([bytes], name)`: the one part a buffer source over
            // the file's bytes, which "process blob parts" copies.
            var buffer: dom.webidl.ArrayBuffer = .{ .data = bytes, .detached = false };
            const parts = [_]dom.blob_parts.Part{.{ .buffer_source = .{ .array_buffer = &buffer } }};
            const file = interfaces.File.call_constructor(realm, &parts, std.fs.path.basename(path), .notPassed()) catch return out_of_memory;
            const generation = runtime.SlabAllocator.generationOf(file);
            defer file.releaseIfUnwrapped(generation);
            dom.file_lists.append(list, file) catch return out_of_memory;
        }
        // 8.7. "Fire these events in order on element: input, change" - as
        // the user agent's file selection does (HTML 4.10.5.1.18: input
        // bubbles and is composed, change bubbles).
        form_associated.fireSimpleEvent(element, "input", .{ .bubbles = true, .composed = true }) catch {};
        form_associated.fireSimpleEvent(element, "change", .{ .bubbles = true }) catch {};
        // 8.8. "Return success with data null."
        return null;
    }

    /// "Dispatch actions for a string", as ticks: the typeable characters as
    /// keyDown/keyUp pairs, Shift pressed around shifted ones, a modifier key
    /// held until the null key or the end.
    fn dispatchActionsForString(self: *ActionsRun, source_id: []const u8) ?Failure {
        const allocator = self.remote.allocator;
        var undo: std.ArrayListUnmanaged(u21) = .empty;
        defer undo.deinit(allocator);
        var shifted = false;
        var view = std.unicode.Utf8View.init(self.text) catch return invalid("keys is not valid UTF-8");
        var it = view.iterator();
        while (it.nextCodepoint()) |cp| {
            if (cp == 0xE000) {
                // The null key: release the modifiers held so far.
                if (shifted) {
                    if (self.keyTick(source_id, &.{.{ .up = 0xE008 }})) |f| return f;
                    shifted = false;
                }
                for (undo.items) |modifier| if (self.keyTick(source_id, &.{.{ .up = modifier }})) |f| return f;
                undo.clearRetainingCapacity();
            } else if (keys.isModifier(cp)) {
                if (self.keyTick(source_id, &.{.{ .down = cp }})) |f| return f;
                undo.append(allocator, cp) catch return out_of_memory;
            } else {
                // "Dispatch the events for a typeable string", a character
                // at a time (a character with no code is typed the same way:
                // Crane has no input method to compose it with).
                if (keys.isShifted(cp) and !shifted) {
                    if (self.keyTick(source_id, &.{.{ .down = 0xE008 }})) |f| return f;
                    shifted = true;
                } else if (!keys.isShifted(cp) and shifted) {
                    if (self.keyTick(source_id, &.{.{ .up = 0xE008 }})) |f| return f;
                    shifted = false;
                }
                if (self.keyTick(source_id, &.{ .{ .down = cp }, .{ .up = cp } })) |f| return f;
            }
        }
        if (shifted) {
            if (self.keyTick(source_id, &.{.{ .up = 0xE008 }})) |f| return f;
        }
        // "Clear the modifier key state": the undo actions, sorted by key.
        std.sort.pdq(u21, undo.items, {}, std.sort.asc(u21));
        for (undo.items) |modifier| if (self.keyTick(source_id, &.{.{ .up = modifier }})) |f| return f;
        return null;
    }

    const KeyStep = union(enum) { down: u21, up: u21 };

    /// One "dispatch a list of actions": a tick of key actions.
    fn keyTick(self: *ActionsRun, source_id: []const u8, steps: []const KeyStep) ?Failure {
        const allocator = self.remote.allocator;
        const tick = self.ticks.addOne(allocator) catch return out_of_memory;
        tick.* = .{};
        for (steps) |step| {
            const cp = switch (step) {
                .down, .up => |c| c,
            };
            var buffer: [4]u8 = undefined;
            const len = std.unicode.utf8Encode(cp, &buffer) catch return invalid("not a code point");
            const value = allocator.dupe(u8, buffer[0..len]) catch return out_of_memory;
            const id = allocator.dupe(u8, source_id) catch {
                allocator.free(value);
                return out_of_memory;
            };
            tick.actions.append(allocator, .{
                .source_type = .key,
                .source_id = id,
                .subtype = if (step == .down) .key_down else .key_up,
                .value = value,
            }) catch {
                allocator.free(value);
                allocator.free(id);
                return out_of_memory;
            };
        }
        return null;
    }
};

/// Element Send Keys step 8: the caret at the end of the API value, for a
/// control whose selection applies.
fn moveCaretToEnd(element: *Instance) void {
    if (form_associated.isTextArea(element)) {
        var value = interfaces.HTMLTextAreaElement.get_value(element) catch return;
        defer value.deinit(element.ctx.allocator);
        const end = form_associated.utf16Length(value.asSlice());
        interfaces.HTMLTextAreaElement.call_setSelectionRange(element, end, end, .notPassed()) catch {};
    } else if (form_associated.isInput(element)) {
        if ((interfaces.HTMLInputElement.get_selectionStart(element) catch null) == null) return;
        var value = interfaces.HTMLInputElement.get_value(element) catch return;
        defer value.deinit(element.ctx.allocator);
        const end = form_associated.utf16Length(value.asSlice());
        interfaces.HTMLInputElement.call_setSelectionRange(element, end, end, .notPassed()) catch {};
    }
}
