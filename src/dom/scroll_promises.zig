//! CSSOM View's scroll promises: the Promise<ScrollResult> every scroll
//! method returns (window.scroll/scrollTo/scrollBy, element.scroll/
//! scrollTo/scrollBy/scrollIntoView), resolved with a ScrollResult once the
//! scroll is done (3.1 "perform a scroll" steps 3-7).
//!
//! Spec: https://drafts.csswg.org/cssom-view/#perform-a-scroll
//! (w3c/csswg-drafts PR #12355, 2025-10-10; PR #14556, 2026-10-07)
//!
//! Every Crane scroll is instant and done in the call (layout is a renderer's,
//! and no smooth scroll runs), so no scroll is still pending when another
//! starts: the result is always a non-interrupted one, as Chrome's is for an
//! instant scroll.
//!
//! WHEN it settles ([ruling codegen1-5], lane codegen1): in a task queued
//! during the call, on the DOM manipulation task source, on EVERY path - the
//! early returns included, where the ED says "return a promise resolved with a
//! non-interrupted scroll result" (settled at return). Chrome, the one browser
//! that ships the promises (157/158; Firefox 161 and Safari 27.0.1 return
//! undefined), does that: third_party/blink/renderer/core/scroll/
//! scroll_promise_resolver.cc ScrollPromiseResolver::ResolvePromiseIfIdle
//! posts the resolution to TaskType::kDOMManipulation once no scroll is
//! active, and resolves nothing once the execution context is gone (BSD;
//! the algorithm reproduced, not the code). Measured: tmp/probes/codegen1/
//! pages/p3.html - the promise settles after a MessageChannel task posted
//! before the call and before one posted after it, whatever the path; p4 -
//! a removed iframe's scroll promises stay pending. So the promise is made in
//! `this`'s relevant realm (Chrome's ScriptState for the call) and resolved by
//! an element task queued given its relevant global: a task of a document
//! that can never be fully active again never runs, and the promise never
//! settles.

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");
const node_holds = @import("node_holds.zig");

const Instance = runtime.Instance;
const log = std.log.scoped(.scroll_promises);

/// A new promise in `this`'s relevant realm that a DOM manipulation task,
/// queued now given `this`'s relevant global, resolves with a non-interrupted
/// ScrollResult ({ interrupted: false }). OWNED by the caller (the operation's
/// result). `this` is the Window or the Element the method was called on.
pub fn settled(this: *Instance) !runtime.JSValue {
    const realm = this.ctx;
    var capability = try engine.createPromise(realm);
    const result = engine.retainValue(realm, capability.promise) catch |err| {
        engine.releasePromiseCapability(&capability);
        return err;
    };
    // From here the queued task owns the capability, or its queueing released
    // it: a realm with no event loop left (its context gone) leaves the
    // promise pending, as Chrome's resolver does.
    if (!SettleTask.queue(.{this}, .{ .capability = capability })) {
        log.debug("a scroll promise was left pending: its realm has no event loop", .{});
    }
    return result.take();
}

/// CSSOM View 3.1 "perform a scroll" step 7.2: "Resolve scrollPromise with a
/// non-interrupted scroll result", in the task `settled` queued.
const SettlePayload = struct {
    pub const held_count = 1;
    /// [ruling codegen1-5]: Chrome's TaskType::kDOMManipulation.
    pub const task_source: runtime.EventLoopTask.Source = .dom_manipulation;
    pub const queued_given_relevant_global = true;

    /// Null once let go (`unloadingCleanup`).
    capability: ?engine.PromiseCapability,

    pub fn deinit(self: *SettlePayload) void {
        if (self.capability) |*capability| engine.releasePromiseCapability(capability);
        self.capability = null;
    }

    pub fn steps(self: *SettlePayload, held: []const node_holds.TaskHold) void {
        const this = held[0].get() orelse return;
        const capability = if (self.capability) |*c| c else return;
        // A non-interrupted scroll result: a ScrollResult whose interrupted
        // member is false, converted to an ordinary object of the promise's
        // realm (WebIDL 3.2.18).
        const value = engine.createDictionaryObject(this.ctx, &.{
            .{ .name = "interrupted", .value = runtime.JSValue.fromBoolean(false) },
        }) catch |err| {
            log.warn("a scroll promise's ScrollResult was not made: {}", .{err});
            return;
        };
        defer value.release();
        engine.resolvePromise(capability, value.borrow()) catch |err| {
            log.warn("a scroll promise was not resolved: {}", .{err});
        };
    }
};
const SettleTask = node_holds.ElementTask(SettlePayload);

/// HTML's unloading document cleanup step (dom.unloading_cleanup, installed
/// by Window for documents): a scroll promise whose resolution task is still
/// queued in `environment` never settles - Chrome's resolver resolves nothing
/// once its execution context is gone (ResolvePromiseIfIdle) - so the task is
/// removed and what it holds goes now: the element (or Window) it was queued
/// given, and the promise. Left queued, a document unloaded right after
/// test_driver.click's scrollIntoView kept both until its event loop next
/// looked at the task (10 handle leaks in lane codegen1's item 2 A/B:
/// fetch/metadata/generated/element-a.https.sub.html and nine others).
pub fn unloadingCleanup(environment: runtime.Context) void {
    SettleTask.cancelEachIn(environment, {}, leavePending);
}

fn leavePending(_: void, payload: *SettlePayload, _: []const node_holds.TaskHold) void {
    payload.deinit();
}
