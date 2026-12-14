//! Lane idleattr1 (queue 54): an idle period does not start between a
//! rendering opportunity's request and the rendering update that answers it.
//!
//! requestIdleCallback's "start an idle period" step 1 lets the user agent
//! delay an idle period. Blink starts one only when the compositor says so:
//! a short idle period when a frame has been committed, lasting until the
//! next frame is expected (MainThreadSchedulerImpl::
//! DidCommitFrameToCompositor -> IdleHelper::StartShortIdlePeriod), or a
//! long one when no frame is expected (BeginFrameNotExpectedSoon ->
//! EnableLongIdlePeriod); a frame's start ends any idle period
//! (WillBeginFrame -> EndIdlePeriod). So an idle callback a page asks for
//! while a frame is coming runs after that frame. Crane started an idle
//! period whenever its loop had no runnable task, so when a new iframe's
//! load handler asked for an idle callback - before the load event steps
//! asked for the frame that reveals the new document - the idle callback ran
//! first, its task ended with that frame still armed, and Long Animation
//! Frames left the frame open for the rendering update, which queued the
//! entry to the frame's nearest same-origin root, the page, instead of the
//! iframe's own timeline (long-animation-frame/
//! loaf-script-window-attribution.html, the ancestor and sibling subtests).
//!
//! The user's ruling [ruling idleattr1-1] (2026-11-29) takes Chrome's
//! order; Firefox 161 runs the idle callback first in the iframe case (11 of
//! 12), and Safari ships no requestIdleCallback.
//!
//! Headless Chrome 157, lane idleattr1's probe (11-29): in a new iframe's
//! load handler, requestIdleCallback then requestAnimationFrame ran the
//! frame first in 12 of 12 runs, the idle callback with 15-16 ms left (a
//! short idle period after a commit), and the idle callback's long frame
//! went to the iframe's timeline with renderStart 0 in 10 of 10.
//!
//! The ordering tests run on a virtual clock (Chromium's MOCK_TIME), placed
//! 5 ms past a refresh moment so that a period started before the frame
//! would last (the frame is 11.7 ms away) - the order is decided by the rule,
//! not by where a real clock happens to stand on the refresh grid. Each
//! test runs on a thread of its own (a Browser per thread).
const std = @import("std");
const testing = std.testing;
const dom = @import("dom");
const engine = @import("engine");
const browser_mod = @import("browser");
const helpers = @import("edges_node_holders_helpers.zig");
const loop_settle = @import("loop_settle.zig");

const ns_per_ms = std.time.ns_per_ms;

fn virtualPage() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{
        .snapshot_path = "",
        .platform = .{ .virtual_clock = true },
    });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = "about:blank" });
    // The page's own reveal frame, and whatever else its load left.
    try loop_settle.settle(browser);
    return browser;
}

/// Move `browser`'s virtual clock 100 ms on - past the short idle period
/// after any frame the load ran - to 5 ms after a refresh moment of its
/// loop's grid.
fn standBetweenFrames(browser: *browser_mod.Browser) !void {
    const loop = browser.event_loop orelse return error.NoEventLoop;
    const interval = dom.update_the_rendering.default_refresh_interval_ns;
    const later = loop.nowNs() + 100 * ns_per_ms;
    const at = dom.update_the_rendering.nextRefreshAtOrAfter(loop.frame_origin_ns, interval, later) + 5 * ns_per_ms;
    if (!loop.browser_clock.maybeFastForwardToWakeUp(.{ .ns = @intCast(at) })) return error.ClockDidNotMove;
}

/// Turn `browser`'s loop until `done` is true in its page, `max_turns` at
/// most. Each is a turn that MAY wait (1 ms), so a virtual clock advances to
/// the loop's next wake-up as the loop idles - and the turn then waits for
/// nothing - as Chromium's MOCK_TIME advances only in a run that may block
/// (base/test/task_environment.cc, MockTimeDomain::MaybeFastForwardToWakeUp).
/// A non-blocking turn (0) never moves a virtual clock (EventLoop.
/// runOnceBlocking step 3a; GH #444, [ruling flk444-3]).
fn turnUntil(browser: *browser_mod.Browser, done: []const u8, max_turns: usize) !void {
    const loop = browser.event_loop orelse return error.NoEventLoop;
    for (0..max_turns) |_| {
        if (try truthy(browser, done)) return;
        _ = loop.runOnceBlocking(1);
    }
}

fn truthy(browser: *browser_mod.Browser, source: []const u8) !bool {
    const held = try browser.evaluateScript(source);
    defer held.release();
    const realm = browser.getRealm() orelse return error.NoRealm;
    return engine.toBoolean(realm, held.borrow());
}

fn expectString(browser: *browser_mod.Browser, source: []const u8, expected: []const u8) !void {
    const page = browser.current_context orelse return error.NoPage;
    const got = try page.evaluateScriptToString(source, testing.allocator);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

fn idleCallbackFromTheLoadHandlerWaitsForTheRevealFrame() !void {
    const browser = try virtualPage();
    defer browser.deinit();
    try standBetweenFrames(browser);
    const page = browser.current_context orelse return error.NoPage;
    // loaf-script-window-attribution.html's order: the frame's load handler
    // asks the frame's window for an idle callback; the load event steps go
    // on to ask for the rendering opportunity that reveals the document.
    try page.runScript(
        \\globalThis.log = [];
        \\const frame = document.createElement("iframe");
        \\frame.srcdoc = "<p>child</p>";
        \\frame.addEventListener("load", () => {
        \\  frame.contentWindow.addEventListener("pagereveal", () => log.push("reveal"));
        \\  frame.contentWindow.requestIdleCallback(() => log.push("idle"));
        \\}, { once: true });
        \\document.body.append(frame);
    );
    try turnUntil(browser, "log.length === 2", 200);
    try expectString(browser, "log.join()", "reveal,idle");
}

test "an idle callback asked for in a new iframe's load handler runs after the frame that reveals the iframe's document" {
    try helpers.onFreshThread(idleCallbackFromTheLoadHandlerWaitsForTheRevealFrame);
}

fn idleCallbackAskedForAfterAFrameWaitsForTheNextOne() !void {
    const browser = try virtualPage();
    defer browser.deinit();
    try standBetweenFrames(browser);
    const page = browser.current_context orelse return error.NoPage;
    // The sibling subtest's order: one frame's reveal has just run, and in
    // the time after it a second frame loads, asks for an idle callback in
    // its load handler and then for its own reveal. Blink's short idle
    // period after a frame runs only the idle tasks posted before it (its
    // fence), so this one waits for the second frame too.
    try page.runScript(
        \\globalThis.log = [];
        \\const first = document.createElement("iframe");
        \\first.srcdoc = "<p>one</p>";
        \\first.addEventListener("load", () => {
        \\  first.contentWindow.addEventListener("pagereveal", () => {
        \\    log.push("reveal1");
        \\    const second = document.createElement("iframe");
        \\    second.srcdoc = "<p>two</p>";
        \\    second.addEventListener("load", () => {
        \\      second.contentWindow.addEventListener("pagereveal", () => log.push("reveal2"));
        \\      first.contentWindow.requestIdleCallback(() => log.push("idle"));
        \\    }, { once: true });
        \\    document.body.append(second);
        \\  }, { once: true });
        \\}, { once: true });
        \\document.body.append(first);
    );
    try turnUntil(browser, "log.length === 3", 400);
    try expectString(browser, "log.join()", "reveal1,reveal2,idle");
}

test "an idle callback asked for just after a frame, while the next frame is coming, runs after the next frame" {
    try helpers.onFreshThread(idleCallbackAskedForAfterAFrameWaitsForTheNextOne);
}

/// Runs `chain` - a page script that keeps a chain of `n` messages going
/// and asks for an idle callback that records `idleAt = n` - and expects
/// the callback only after the chain's last message.
fn idleCallbackWaitsForTheMessageChain(chain: []const u8) !void {
    const browser = try virtualPage();
    defer browser.deinit();
    try standBetweenFrames(browser);
    const page = browser.current_context orelse return error.NoPage;
    try page.runScript(chain);
    try turnUntil(browser, "idleAt >= 0", 2000);
    try expectString(browser, "String(idleAt)", "300");
}

fn idleCallbackWaitsForAPortMessageChain() !void {
    // A port's message is a task on its port message queue (HTML 9.4.4),
    // queued as it is posted: while the next one waits, the window event
    // loop has a runnable task and starts no idle period (HTML 8.1.7.3
    // step 5). Crane's port messages wait in the loop's task sink, which
    // the idle period's check did not read: the idle callback ran
    // mid-chain (lane icon2's favicon-after-load test found it, 11-29).
    try idleCallbackWaitsForTheMessageChain(
        \\globalThis.n = 0;
        \\globalThis.idleAt = -1;
        \\const { port1, port2 } = new MessageChannel();
        \\port1.onmessage = () => { n++; if (n < 300) port2.postMessage(0); };
        \\requestIdleCallback(() => { idleAt = n; });
        \\port2.postMessage(0);
    );
}

test "no idle period starts while a port's message waits: an idle callback runs after a chain of port messages" {
    try helpers.onFreshThread(idleCallbackWaitsForAPortMessageChain);
}

fn idleCallbackWaitsForAWindowMessageChain() !void {
    // window.postMessage queues a global task on the posted message task
    // source: the same rule, through the loop's own queue.
    try idleCallbackWaitsForTheMessageChain(
        \\globalThis.n = 0;
        \\globalThis.idleAt = -1;
        \\window.onmessage = () => { n++; if (n < 300) postMessage(0, "*"); };
        \\requestIdleCallback(() => { idleAt = n; });
        \\postMessage(0, "*");
    );
}

test "no idle period starts while a posted window message waits: an idle callback runs after a chain of window messages" {
    try helpers.onFreshThread(idleCallbackWaitsForAWindowMessageChain);
}

fn idleCallbackWaitsForTheFrameItsTaskAskedFor() !void {
    const browser = try virtualPage();
    defer browser.deinit();
    try standBetweenFrames(browser);
    const page = browser.current_context orelse return error.NoPage;
    try page.runScript(
        \\globalThis.log = [];
        \\requestIdleCallback(() => log.push("idle"));
        \\requestAnimationFrame(() => log.push("raf"));
    );
    try turnUntil(browser, "log.length === 2", 200);
    try expectString(browser, "log.join()", "raf,idle");
}

test "an idle callback asked for before an animation frame in the same task runs after that frame" {
    try helpers.onFreshThread(idleCallbackWaitsForTheFrameItsTaskAskedFor);
}

fn idleCallbacksRunBetweenTheFramesOfAnAnimation() !void {
    const browser = try virtualPage();
    defer browser.deinit();
    try standBetweenFrames(browser);
    const page = browser.current_context orelse return error.NoPage;
    // A frame is always armed: each frame asks for the next. Idle periods
    // start in the time between a frame and the next refresh moment (Blink's
    // short idle period), so the callbacks still run - one per period.
    try page.runScript(
        \\globalThis.frames_run = 0;
        \\globalThis.idle_run = 0;
        \\(function frame() { frames_run++; if (idle_run < 5) requestAnimationFrame(frame); })();
        \\(function idle() { requestIdleCallback(d => { idle_run++; globalThis.left = d.timeRemaining(); if (idle_run < 5) idle(); }); })();
    );
    try turnUntil(browser, "idle_run === 5", 2000);
    try expectString(browser, "String(idle_run)", "5");
    // Each ran with the next frame pending: its deadline is that frame.
    try testing.expect(try truthy(browser, "left <= 16.7"));
}

test "idle callbacks still run while an animation asks for every frame" {
    try helpers.onFreshThread(idleCallbacksRunBetweenTheFramesOfAnAnimation);
}

fn idleCallbacksRunWhenEachFrameIsAskedForFromATask() !void {
    const browser = try virtualPage();
    defer browser.deinit();
    try standBetweenFrames(browser);
    const page = browser.current_context orelse return error.NoPage;
    // Each frame's callback asks for the next from a 0 ms timer - a task
    // after the frame, outside the rendering update - so a frame is asked
    // for in the time after each frame. The idle callbacks run in that time.
    try page.runScript(
        \\globalThis.idle_run = 0;
        \\(function frame() { if (idle_run < 5) setTimeout(() => requestAnimationFrame(frame), 0); })();
        \\(function idle() { requestIdleCallback(() => { idle_run++; if (idle_run < 5) idle(); }); })();
    );
    try turnUntil(browser, "idle_run === 5", 2000);
    try expectString(browser, "String(idle_run)", "5");
}

test "idle callbacks still run when a task asks for each frame just after the last one" {
    try helpers.onFreshThread(idleCallbacksRunWhenEachFrameIsAskedForFromATask);
}

// The Long Animation Frames case itself, on a real clock (performance.now()
// moves while the callback busy-waits): the long frame of the idle callback
// ends with its task - no frame is coming - and is queued to the task's
// document, the iframe's, its script ancestor-attributed. Before the fix it
// failed whenever the next refresh moment was over a millisecond away when
// the load task ended (lane loaf1's repro, FLAKY 2/10; about 15 of 16 refresh
// phases), and passed when the frame came first.

const page_url = "http://idleattr1.test/page.html";

fn loadRealClockPage(browser: *browser_mod.Browser) !void {
    try browser.navigateWithOptions(page_url, .window, .{ .skip_load = true });
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML(
        \\<!doctype html><script>globalThis.done = false; globalThis.busy = (ms) => { const t = performance.now(); while (performance.now() - t < ms) {} };</script>
    , .{ .base_url = page_url });
    try loop_settle.settle(browser);
}

test "an idle callback asked for in a new iframe's load handler: its long frame is the iframe's entry, the script ancestor-attributed" {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer browser.deinit();
    try loadRealClockPage(browser);
    _ = try browser.evaluateScript(
        \\window.seen = "none";
        \\const frame = document.createElement("iframe");
        \\frame.srcdoc = "<p>child</p>";
        \\frame.addEventListener("load", () => {
        \\  new frame.contentWindow.PerformanceObserver(list => {
        \\    for (const entry of list.getEntries()) {
        \\      const script = entry.scripts.find(s => s.invoker === "IdleRequestCallback");
        \\      if (script) seen = script.windowAttribution + ":" + (script.window === window) + ":" + entry.renderStart;
        \\    }
        \\  }).observe({ type: "long-animation-frame" });
        \\  frame.contentWindow.requestIdleCallback(function parent_idle() { busy(60); done = true; });
        \\}, { once: true });
        \\document.body.append(frame);
    );
    // Bounded: with the entry queued elsewhere, `seen` never changes.
    var turns: usize = 0;
    while (!try truthy(browser, "done && seen !== 'none'") and turns < 50) : (turns += 1) try loop_settle.settle(browser);
    // "true:none": the entry went to the page (its rendering update).
    try expectString(browser, "done + ':' + seen", "true:ancestor:true:0");
}
