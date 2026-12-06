//! The microtask checkpoint after a callback the host invokes (lane
//! cdpworker1, GH #130, [ruling cdpworker1-31]): HTML "clean up after
//! running script" step 3 performs it only when the JavaScript execution
//! context stack is now empty, so it runs after the OUTERMOST script alone -
//! never after a callback that script invoked, nor after one a microtask
//! invoked - and between the listeners of an event the event loop
//! dispatched.
//!
//! Since #130 the checkpoint after a callback's call is Crane's own
//! (protocol_callbacks.cleanUpAfterCallbackCall), no longer V8's kAuto one
//! as the call returns, which V8 skips when execution termination ended the
//! call. These tests pin that the order is the browsers' - the same before
//! and after that change:
//! - WPT html/webappapis/scripting/event-loops/task_microtask_ordering.html,
//!   "Level 1 bossfight (synthetic click)": listeners a script's click()
//!   runs have their jobs run after the script, not between them;
//! - WPT html/webappapis/scripting/event-loops/task_microtask_ordering-
//!   manual.html, "Level 1 bossfight (manual click)": listeners the event
//!   loop dispatches each end with a checkpoint (promise, mutate between
//!   them) - its order is the one a task's dispatch has;
//! - HTML 8.1.7.3 "perform a microtask checkpoint" runs the queue in order,
//!   and a callback invoked inside it (a MutationObserver's, a listener an
//!   event dispatched from a promise job runs) performs no checkpoint of its
//!   own: its jobs wait behind those already queued (step 1, "performing a
//!   microtask checkpoint" is true).
//! Each test runs on a thread of its own with a Browser of its own.

const std = @import("std");
const testing = std.testing;
const h = @import("refcount_holders_helpers.zig");
const onFreshThread = h.onFreshThread;
const settle = @import("loop_settle.zig").settle;

/// Run `setup` in a fresh page, let the event loop go idle, and expect the
/// page's `log` joined with ", " to be `expected`.
fn expectLog(setup: []const u8, expected: []const u8) !void {
    const page = try h.Page.open();
    defer page.close();
    try page.run("globalThis.log = [];");
    try page.run(setup);
    try settle(page.browser);
    const context = page.browser.current_context orelse return error.NoPage;
    const actual = try context.evaluateScriptToString("log.join(', ')", testing.allocator);
    defer testing.allocator.free(actual);
    if (!std.mem.eql(u8, actual, expected)) {
        std.debug.print("order: {s}\nexpected: {s}\n", .{ actual, expected });
        return error.WrongOrder;
    }
}

fn syntheticClickInsideATimer() !void {
    // A timer's callback (the outermost script) runs a script click(): the
    // two listeners it runs are callbacks script invoked, with no checkpoint
    // after either; the timer callback's own clean up runs the jobs.
    try expectLog(
        \\document.body.innerHTML = '<div class="outer"><div class="inner"></div></div>';
        \\const outer = document.querySelector('.outer');
        \\const inner = document.querySelector('.inner');
        \\new MutationObserver(() => log.push('mutate')).observe(outer, { attributes: true });
        \\function onClick() {
        \\  log.push('click');
        \\  setTimeout(() => log.push('timeout'), 0);
        \\  Promise.resolve().then(() => log.push('promise'));
        \\  outer.setAttribute('data-random', Math.random());
        \\}
        \\inner.addEventListener('click', onClick);
        \\outer.addEventListener('click', onClick);
        \\setTimeout(() => { inner.click(); log.push('clicked'); }, 0);
    , "click, click, clicked, promise, mutate, promise, timeout, timeout");
}

test "a script's click() inside a timer callback: its listeners' jobs run after the timer callback, not between them (WPT task_microtask_ordering.html, synthetic click)" {
    try onFreshThread(syntheticClickInsideATimer);
}

fn nestedDispatchInsideATimer() !void {
    // A callback that runs script that invokes another callback: the inner
    // listener's end is no checkpoint (the timer callback's script is on the
    // stack); both jobs run at the timer callback's end, in the order queued.
    try expectLog(
        \\const target = new EventTarget();
        \\target.addEventListener('inner', () => {
        \\  log.push('inner');
        \\  Promise.resolve().then(() => log.push('inner job'));
        \\});
        \\setTimeout(() => {
        \\  log.push('outer');
        \\  target.dispatchEvent(new Event('inner'));
        \\  log.push('outer after');
        \\  Promise.resolve().then(() => log.push('outer job'));
        \\}, 0);
    , "outer, inner, outer after, inner job, outer job");
}

test "a listener a timer callback's script dispatches to performs no checkpoint at its end: the jobs run after the timer callback, in the order queued" {
    try onFreshThread(nestedDispatchInsideATimer);
}

fn dispatchFromAPromiseJob() !void {
    // An event dispatched from inside a promise job: the listener runs inside
    // the checkpoint, so its job goes behind the job already queued.
    try expectLog(
        \\const target = new EventTarget();
        \\target.addEventListener('x', () => {
        \\  log.push('listener');
        \\  Promise.resolve().then(() => log.push('listener job'));
        \\});
        \\setTimeout(() => {
        \\  Promise.resolve().then(() => {
        \\    log.push('job 1');
        \\    target.dispatchEvent(new Event('x'));
        \\    log.push('job 1 end');
        \\  });
        \\  Promise.resolve().then(() => log.push('job 2'));
        \\}, 0);
    , "job 1, listener, job 1 end, job 2, listener job");
}

test "an event dispatched from inside a promise job: its listener's job runs behind the jobs already queued, not at the listener's end" {
    try onFreshThread(dispatchFromAPromiseJob);
}

fn observerCallbackInAMicrotask() !void {
    // A callback invoked during a microtask: the MutationObserver's (its
    // notify microtask was queued first, by the attribute change), whose own
    // job waits behind the timer callback's.
    try expectLog(
        \\new MutationObserver(() => {
        \\  log.push('observer');
        \\  Promise.resolve().then(() => log.push('observer job'));
        \\}).observe(document.body, { attributes: true });
        \\setTimeout(() => {
        \\  document.body.setAttribute('a', '1');
        \\  Promise.resolve().then(() => log.push('job'));
        \\  log.push('timer end');
        \\}, 0);
    , "timer end, observer, job, observer job");
}

test "a MutationObserver callback, invoked during a microtask, performs no checkpoint at its end: its job runs behind the job already queued" {
    try onFreshThread(observerCallbackInAMicrotask);
}

fn observerBetweenListenersOfATask() !void {
    // An event the event loop dispatches (a posted message's task) with two
    // listeners, each changing the DOM: each listener is the outermost
    // script, so its clean up's checkpoint runs its promise job and the
    // mutation observer's callback before the next listener - the manual
    // click's order.
    try expectLog(
        \\document.body.innerHTML = '<div class="outer"></div>';
        \\const outer = document.querySelector('.outer');
        \\new MutationObserver(() => log.push('mutate')).observe(outer, { attributes: true });
        \\function onMessage() {
        \\  log.push('message');
        \\  setTimeout(() => log.push('timeout'), 0);
        \\  Promise.resolve().then(() => log.push('promise'));
        \\  outer.setAttribute('data-random', Math.random());
        \\}
        \\window.addEventListener('message', () => onMessage());
        \\window.addEventListener('message', () => onMessage());
        \\postMessage('go', '*');
    , "message, promise, mutate, message, promise, mutate, timeout, timeout");
}

test "a DOM change inside each listener of an event the event loop dispatches: the mutation observer's callback and the promise job run before the next listener (WPT task_microtask_ordering-manual.html, manual click)" {
    try onFreshThread(observerBetweenListenersOfATask);
}
