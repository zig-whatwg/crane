//! Whether a document is fully active, as the event loop asks it of each
//! task's document - and, when it is not, whether it may be again.
//!
//! HTML 8.1.7.1: "A task is runnable if its document is either null or fully
//! active." A Document d "is said to be fully active when d is the active
//! document of a navigable navigable, and either navigable is a top-level
//! traversable or navigable's container document is fully active". The
//! answer is the Document's state, which no IDL member exposes, so Document
//! installs it here from its installHooks and the event loop asks - the
//! shape of `document_lifecycle.zig`.
//!
//! A task that is not runnable stays in its task queue ("the first runnable
//! task in taskQueue") until its document is fully active again, or until
//! "destroy a document" (step 5) removes it. So the event loop needs three
//! answers, not two: fully active (run it), inactive (keep it, in place) and
//! gone - the document can never be fully active again (drop it). WebKit's
//! EventLoop::run makes the same three-way choice per task group: run,
//! keep while suspended, discard once stopped (WebCore/dom/EventLoop.cpp).
//!
//! A task names its document by pointer and slab generation
//! (runtime.EventLoopTask.document, .document_generation): the task does not
//! keep the document, which may be freed while the task waits - and a freed
//! document is gone.
//!
//! Spec: https://html.spec.whatwg.org/multipage/webappapis.html#concept-task-runnable
//! Spec: https://html.spec.whatwg.org/multipage/document-sequences.html#fully-active
//!
//! lint-impls: hook for Document

const runtime = @import("runtime");
const Hook = @import("hook.zig").Hook;

/// A document's activity, as the event loop classifies a task's document.
pub const Activity = enum {
    /// Fully active: its tasks run.
    fully_active,
    /// Not fully active, and it may be again (it is alive, undestroyed, and
    /// its navigable is open): its tasks wait in place.
    inactive,
    /// It can never be fully active again - freed, its realm ended,
    /// destroyed, never given a browsing context, or its navigable gone or
    /// closed: its tasks are dropped without running.
    gone,
};

/// What Document supplies.
pub const Implementation = struct {
    /// `document` - a live Document, or a live Window standing for its
    /// associated Document now (a global task's) - classified.
    activity: *const fn (document: *runtime.Instance) Activity,
};

// process-wide: function pointers Document installs once at process start (crane.Process), the same for every instance
var implementation: Hook(?Implementation) = .init(null);

/// Called by Document's installHooks, once, at process start (process_start.zig).
pub fn install(impl: Implementation) void {
    implementation.install(impl);
}

/// The activity of the document a task names - `document` as queued, with
/// the slab generation it had then. A document freed since, or whose realm
/// has ended, is gone. Without an installed implementation (a context built
/// for tests) every live document is fully active.
pub fn activity(document: *anyopaque, generation: u64) Activity {
    const instance: *runtime.Instance = @ptrCast(@alignCast(document));
    // Freed, its slot moved on: the document is gone.
    if (runtime.SlabAllocator.generationOf(instance) != generation) return .gone;
    // Still the same object, so its context is too: a realm that has ended
    // has no document that can be fully active again.
    if (!instance.ctx.hasEngine()) return .gone;
    const impl = implementation.get() orelse return .fully_active;
    return impl.activity(instance);
}

/// Whether the document a task names is fully active now (`activity`).
pub fn fullyActive(document: *anyopaque, generation: u64) bool {
    return activity(document, generation) == .fully_active;
}

/// `object`'s relevant global, when it is a Window whose Document is not
/// fully active but may be again (`activity`: inactive - the back/forward
/// cache keeps it); null otherwise (fully active, gone, or a worker's realm,
/// which has no Document).
pub fn inactiveWindowOf(object: *runtime.Instance) ?*runtime.Instance {
    if (!object.ctx.isWindow()) return null;
    const record = object.ctx.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    if (activity(global, runtime.SlabAllocator.generationOf(global)) != .inactive) return null;
    return global;
}

/// For a task that reached `object`'s loop from another thread - posted
/// through a sink, so it names no document - and is HTML's "queue a global
/// task" given `object`'s relevant global (a worker's message, error or
/// start for its Worker; a port's message): when that global is a Window
/// whose Document is not fully active but may be again, the task is queued
/// again as a global task naming the Window, and the window event loop keeps
/// it with the page - run at its restore, dropped at its eviction
/// (src/browser/event_loop.zig, `suspendDocument`). `source` is the task
/// source of the task it stands for - the caller's step names it. Whether it
/// was queued; the caller runs the steps now otherwise.
///
/// A post can name its Window itself (runtime.CrossThreadTask.global, lane
/// queuetask1), and the window event loop then classifies it as any task -
/// the Web Locks tasks do. What still asks here runs steps the loop must not
/// drop for a gone page (it would run them): a port's notification and a
/// worker's reports release an engine keep (port_channels Notify.send,
/// worker_host ErrorReport.run; an owner-thread drop that could is queue
/// 231), and the Cache API's answer settles a removed frame's promise
/// ([ruling queuetask1-7]).
pub fn queuedUntilFullyActive(object: *runtime.Instance, source: runtime.EventLoopTask.Source, callback: *const fn (?*anyopaque) void, drop: *const fn (?*anyopaque) void, context: *anyopaque) bool {
    const global = inactiveWindowOf(object) orelse return false;
    runtime.global_tasks.queueGlobalTask(global, source, callback, context, drop) catch return false;
    return true;
}
