//! HTML 8.1.7.2's wrapper algorithm "queue a global task" (its sibling
//! "queue an element task" is dom.element_tasks, which reads the element's
//! node document): the task's event loop is the global's relevant agent's,
//! and its document the global's associated Document when the global is a
//! Window - so the window event loop runs it only while that Document is
//! fully active (8.1.7.1 "runnable"), keeps it while the back/forward cache
//! holds the page, drops it when the document can never be fully active
//! again ("destroy a document" step 5), and records its time for Long
//! Animation Frames ("record task start time" given the task's document,
//! 8.1.7.3 step 2.4).
//!
//! A Window's task names the WINDOW, not the Document it shows when the task
//! is queued: the window event loop resolves it to the Window's associated
//! Document when the task runs (dom.document_activity, dom.frame_timing).
//! Stated deviation, written at runtime.EventLoopTask.document: browsers key
//! such tasks on the window (Blink posts them to the frame's task runner),
//! and webmessaging/without-ports/018.html expects a message posted to a
//! window whose initial about:blank is then replaced to be delivered (lesson
//! spec-compliance-a-global-task-follows-its-window).
//!
//! A worker's or worklet's global has no associated Document: its tasks name
//! none, and its loop runs every one ("null for tasks that are not in a
//! window event loop", 8.1.7.1).
//!
//! These run on the global's own agent thread. A task for a global on
//! another thread is posted through that loop's sink (runtime.TaskSink).
//!
//! Spec: https://html.spec.whatwg.org/multipage/webappapis.html#queue-a-global-task

const Instance = @import("instance.zig").Instance;
const Context = @import("context.zig").Context;
const SlabAllocator = @import("slab_allocator.zig").SlabAllocator;
const event_loop = @import("event_loop");

pub const Source = event_loop.TaskSource;

/// The task's steps: `callback(context)` when it runs; `drop(context)` when
/// it never will (its document is gone, its loop ended, or no memory to
/// queue it), which frees what `context` carries. A task that names a
/// document may be dropped, so `drop` is required.
pub const Callback = *const fn (context: ?*anyopaque) void;
pub const Drop = *const fn (context: ?*anyopaque) void;

pub const Error = error{
    /// The global's realm has no event loop (a context built for tests): the
    /// task was not queued and the caller still owns `context`.
    NoEventLoop,
};

/// What a cross-thread poster copies into runtime.CrossThreadTask.global
/// and .global_generation: a Window and its slab generation, or none.
pub const CrossThreadGlobal = struct {
    global: ?*anyopaque = null,
    generation: u64 = 0,

    pub const none: CrossThreadGlobal = .{};
};

/// For an endpoint another thread will post global tasks through - a port's
/// owner, a worker's owner, a lock manager's target - `object`'s relevant
/// global when it is a Window, with its slab generation; none for a worker's
/// or worklet's global (no Document) or a realm with no global. Called ON
/// `object`'s OWN THREAD, when the endpoint is made or bound: the poster
/// only copies the answer (runtime.CrossThreadTask.global's contract).
pub fn crossThreadGlobal(object: *Instance) CrossThreadGlobal {
    if (!object.ctx.isWindow()) return .none;
    const global = relevantGlobal(object) orelse return .none;
    return .{ .global = global, .generation = SlabAllocator.generationOf(global) };
}

/// The global object of `realm`; null for a realm with none (a context
/// built for tests).
pub fn realmGlobal(realm: Context) ?*Instance {
    const record = realm.getRealm() orelse return null;
    return @ptrCast(@alignCast(record.global_object orelse return null));
}

/// `object`'s relevant global object: the global object of its relevant
/// realm (HTML 8.1.3.4 "relevant"), the realm the object was created in -
/// which adopting a node into another document does not change. Null for a
/// realm with no global (a context built for tests).
pub fn relevantGlobal(object: *Instance) ?*Instance {
    return realmGlobal(object.ctx);
}

/// HTML 8.1.7.2 "queue a global task on `source`, with `global` and steps".
/// On success the loop owns `context`: it runs `callback` or `drop`.
pub fn queueGlobalTask(global: *Instance, source: Source, callback: Callback, context: ?*anyopaque, drop: Drop) Error!void {
    // Step 1: "Let event loop be global's relevant agent's event loop."
    const loop = global.ctx.getOptionalEventLoop() orelse return error.NoEventLoop;
    // Step 2: "Let document be global's associated Document, if global is a
    // Window object; otherwise null" - the Window itself (see the module
    // comment), its slab generation beside it: the Window may be freed, and
    // its slot reused, while the task waits.
    const window: ?*Instance = if (global.ctx.isWindow()) global else null;
    // Step 3: "Queue a task given source, event loop, document, and steps."
    loop.queueTask(.{
        .callback = callback,
        .context = context,
        .drop = drop,
        .document = window,
        .document_generation = if (window) |w| SlabAllocator.generationOf(w) else 0,
        .source = source,
    });
}

/// "Queue a global task on `source` given `realm`'s global object" - the
/// form most specifications take ("given X's relevant global object" is X's
/// realm's global). On success the loop owns `context`, as `queueGlobalTask`.
/// A realm with no global object - a context built for tests, which has an
/// event loop but no Realm record - has no Document either: its task names
/// none, on the realm's loop.
pub fn queueRealmGlobalTask(realm: Context, source: Source, callback: Callback, context: ?*anyopaque, drop: Drop) Error!void {
    if (realmGlobal(realm)) |global| return queueGlobalTask(global, source, callback, context, drop);
    const loop = realm.getOptionalEventLoop() orelse return error.NoEventLoop;
    loop.queueTask(.{ .callback = callback, .context = context, .drop = drop, .source = source });
}
