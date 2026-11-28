//! The input events from outside the page - the platform's, WebDriver's
//! actions, CDP's Input domain - in a queue of their own on the window event
//! loop, ordered as the browsers order them (lane loop1; golden rule 2, the
//! integrator's ruling of 2026-11-27, mechanism by mechanism, which together
//! is Gecko's model - xpcom/threads/InputTaskManager.cpp,
//! GetPriorityModifierForEventLoopTurnForStrictVsyncAlignment; firefox
//! ac1fc4756876):
//!
//! - no frame coming: input runs ahead of the page's tasks (Gecko InputHigh,
//!   Chromium's input queue at kHighestPriority);
//! - a frame armed: input waits for the page's tasks (Gecko InputLow);
//! - a discrete input event - a press or release - raises the next frame
//!   ahead of the page's tasks (Chromium's kWaitingForInputResponse).
//!
//! And the approved deviation from HTML's one queue per task source (stated
//! at TaskSource.user_input): an input event overtakes an older task the
//! engine queued on the user interaction task source.
//!
//! tests/html is one executable: the engine may already be started.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const browser_mod = @import("browser");
const loop_settle = @import("loop_settle.zig");

const Task = runtime.EventLoopTask;
const TaskSource = Task.Source;
/// The window event loop (Browser.event_loop's type).
const EventLoop = std.meta.Child(std.meta.Child(@FieldType(browser_mod.Browser, "event_loop")));

const page_url = "http://loop1-input.test/page.html";

const Trace = struct {
    allocator: std.mem.Allocator,
    order: std.ArrayListUnmanaged(u8) = .empty,

    fn deinit(self: *Trace) void {
        self.order.deinit(self.allocator);
    }
};

const Entry = struct {
    trace: *Trace,
    tag: u8,
    /// Dispatches a discrete input event (a press): tells its loop.
    discrete: bool = false,
    loop: ?*EventLoop = null,

    fn run(ctx: ?*anyopaque) void {
        const self: *Entry = @ptrCast(@alignCast(ctx.?));
        self.trace.order.append(self.trace.allocator, self.tag) catch {};
        if (self.discrete) if (self.loop) |loop| {
            if (comptime @hasDecl(EventLoop, "noteDiscreteInput")) loop.noteDiscreteInput();
        };
    }

    fn drop(_: ?*anyopaque) void {}

    fn task(self: *Entry, source: TaskSource) Task {
        return .{ .callback = &run, .context = self, .drop = &drop, .source = source };
    }
};

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

fn loadPage(browser: *browser_mod.Browser) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const context = browser.current_context orelse return error.NoPage;
    try context.loadHTML("<!doctype html><script>globalThis.frames_seen = 0;</script>", .{ .base_url = page_url });
    try loop_settle.settle(browser);
}

test "with no frame coming, an input event from outside the page overtakes an older task the engine queued on the user interaction source" {
    var trace: Trace = .{ .allocator = testing.allocator };
    defer trace.deinit();
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const loop = browser.event_loop orelse return error.NoEventLoop;
    const queue = loop.eventLoop();

    var page_ui: Entry = .{ .trace = &trace, .tag = 'U' };
    var page_dom: Entry = .{ .trace = &trace, .tag = 'D' };
    var input: Entry = .{ .trace = &trace, .tag = 'I' };
    queue.queueTask(page_ui.task(.user_interaction));
    queue.queueTask(page_dom.task(.dom_manipulation));
    queue.queueTask(input.task(.user_input));
    _ = loop.runOnceBlocking(0);

    try testing.expectEqualStrings("IUD", trace.order.items);
}

test "with a frame armed, an input event waits for the page's tasks" {
    var trace: Trace = .{ .allocator = testing.allocator };
    defer trace.deinit();
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const loop = browser.event_loop orelse return error.NoEventLoop;
    const queue = loop.eventLoop();

    // An animation frame callback arms the tab's frame clock.
    _ = try browser.evaluateScript("requestAnimationFrame(() => { frames_seen++; });");
    var page_a: Entry = .{ .trace = &trace, .tag = 'A' };
    var input: Entry = .{ .trace = &trace, .tag = 'I' };
    var page_b: Entry = .{ .trace = &trace, .tag = 'B' };
    queue.queueTask(page_a.task(.dom_manipulation));
    queue.queueTask(input.task(.user_input));
    queue.queueTask(page_b.task(.networking));
    _ = loop.runOnceBlocking(0);

    try testing.expectEqualStrings("ABI", trace.order.items);
}

test "a discrete input event raises the next frame ahead of the page's older tasks" {
    var trace: Trace = .{ .allocator = testing.allocator };
    defer trace.deinit();
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadPage(browser);
    const loop = browser.event_loop orelse return error.NoEventLoop;
    const queue = loop.eventLoop();

    // The press asks for a frame (as a click handler that changes the page
    // does) and is discrete. Then A queues P, and B busy-waits past the next
    // refresh moment: P was queued before it, so it is ahead of the frame in
    // the queue - but the frame after a discrete input is raised.
    _ = try browser.evaluateScript("globalThis.log = []; globalThis.armFrame = () => requestAnimationFrame(() => log.push('raf'));");
    // A frame first, so the next one is not starved (100 ms) for any other
    // reason than the press.
    _ = try browser.evaluateScript("requestAnimationFrame(() => { frames_seen++; });");
    var waited: usize = 0;
    while (!try truthy(browser, "frames_seen === 1")) : (waited += 1) {
        if (waited == 2000) return error.TimedOut;
        _ = try browser.runEventLoopBlocking(1);
    }
    const Press = struct {
        browser: *browser_mod.Browser,
        loop: *EventLoop,
        fn run(ctx: ?*anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            if (comptime @hasDecl(EventLoop, "noteDiscreteInput")) self.loop.noteDiscreteInput();
            const held = self.browser.evaluateScript("armFrame()") catch return;
            held.release();
        }
        fn drop(_: ?*anyopaque) void {}
    };
    var press: Press = .{ .browser = browser, .loop = loop };
    const Post = struct {
        browser: *browser_mod.Browser,
        script: []const u8,
        fn run(ctx: ?*anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            const held = self.browser.evaluateScript(self.script) catch return;
            held.release();
        }
        fn drop(_: ?*anyopaque) void {}
    };
    var a: Post = .{ .browser = browser, .script = "postMessage('p', '*'); addEventListener('message', (e) => log.push(e.data));" };
    var b: Post = .{ .browser = browser, .script = "{ const t = performance.now(); while (performance.now() - t < 25) {} }" };
    queue.queueTask(.{ .callback = &Press.run, .context = &press, .drop = &Press.drop, .source = .user_input });
    queue.queueTask(.{ .callback = &Post.run, .context = &a, .drop = &Post.drop, .source = .dom_manipulation });
    queue.queueTask(.{ .callback = &Post.run, .context = &b, .drop = &Post.drop, .source = .dom_manipulation });
    var turns: usize = 0;
    while (!try truthy(browser, "log.length === 2")) : (turns += 1) {
        if (turns == 2000) return error.TimedOut;
        _ = try browser.runEventLoopBlocking(10);
    }
    const page = browser.current_context orelse return error.NoPage;
    const log = try page.evaluateScriptToString("log.join(' ')", testing.allocator);
    defer testing.allocator.free(log);
    try testing.expectEqualStrings("raf p", log);
}
