//! HTML 8.1.7.2's wrapper algorithms "queue a global task" and "queue an
//! element task": the task's event loop is the global's relevant agent's,
//! and its document the global's associated Document when the global is a
//! Window - so the window event loop runs it only while that Document is
//! fully active (8.1.7.1 "runnable"), keeps it while the back/forward cache
//! holds the page, drops it when the document can never be fully active
//! again ("destroy a document" step 5), and records its time for Long
//! Animation Frames ("record task start time" given the task's document,
//! 8.1.7.3 step 2.4).
//!
//! RED STUB (lane queuetask1): queues with no document, as the ~25 sites
//! that name none do today. The real steps follow in the next commit.
//!
//! Spec: https://html.spec.whatwg.org/multipage/webappapis.html#queue-a-global-task
//! Spec: https://html.spec.whatwg.org/multipage/webappapis.html#queue-an-element-task

const Instance = @import("instance.zig").Instance;
const event_loop = @import("event_loop");

pub const Source = event_loop.TaskSource;

/// The task's steps: `callback(context)` when it runs; `drop(context)` when
/// it never will (its document is gone, its loop ended, or no memory to
/// queue it), which frees what `context` carries.
pub const Callback = *const fn (context: ?*anyopaque) void;
pub const Drop = *const fn (context: ?*anyopaque) void;

pub const Error = error{
    /// The global's realm has no event loop (a context built for tests): the
    /// task was not queued and the caller still owns `context`.
    NoEventLoop,
    /// The object's realm has no global object: not queued, as above.
    NoGlobal,
};

/// `object`'s relevant global object: the global object of its relevant
/// realm (HTML 8.1.3.4 "relevant"), the realm the object was created in -
/// which adopting a node into another document does not change. Null for a
/// realm with no global (a context built for tests).
pub fn relevantGlobal(object: *Instance) ?*Instance {
    const realm = object.ctx.getRealm() orelse return null;
    return @ptrCast(@alignCast(realm.global_object orelse return null));
}

/// HTML 8.1.7.2 "queue a global task on `source`, with `global` and steps".
/// On success the loop owns `context`: it runs `callback` or `drop`.
pub fn queueGlobalTask(global: *Instance, source: Source, callback: Callback, context: ?*anyopaque, drop: Drop) Error!void {
    const loop = global.ctx.getOptionalEventLoop() orelse return error.NoEventLoop;
    loop.queueTask(.{ .callback = callback, .context = context, .drop = drop, .source = source });
}

/// HTML 8.1.7.2 "queue an element task on `source`, with `element` and
/// steps". On success the loop owns `context`, as `queueGlobalTask`.
pub fn queueElementTask(element: *Instance, source: Source, callback: Callback, context: ?*anyopaque, drop: Drop) Error!void {
    const global = relevantGlobal(element) orelse return error.NoGlobal;
    return queueGlobalTask(global, source, callback, context, drop);
}
