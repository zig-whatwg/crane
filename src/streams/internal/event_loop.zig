//! Event Loop Interface for Async Operations
//!
//! This module provides the interface for event loop integration required by
//! async promise operations. Users of the Streams library must provide an
//! EventLoop implementation that integrates with their runtime environment
//! (e.g., Zig's event loop, libuv, platform-specific event loops, etc.).
//!
//! ## Design Philosophy
//!
//! The event loop abstraction follows the ECMAScript event loop model:
//! - **Microtasks**: High-priority tasks (promise reactions, observers)
//! - **Tasks**: Normal-priority tasks (I/O callbacks, timers)
//!
//! Microtasks always run to completion before the next task is processed.
//!
//! ## Usage
//!
//! ```zig
//! const event_loop = @import("event_loop.zig");
//!
//! // User provides an implementation
//! var my_loop = MyEventLoop.init();
//! const loop = my_loop.eventLoop();
//!
//! // Library code queues microtasks
//! loop.queueMicrotask(.{
//!     .callback = myCallback,
//!     .context = &my_data,
//! });
//!
//! // User drives the event loop
//! while (loop.runOnce()) {
//!     // Loop until no more work
//! }
//! ```
//!
//! ## Thread Safety
//!
//! This abstraction assumes a **single-threaded event loop** model, matching
//! JavaScript's execution model. Implementations must ensure thread safety if
//! used in multi-threaded contexts.
//!
//! ## References
//!
//! - ECMAScript Event Loop: https://html.spec.whatwg.org/#event-loops
//! - Microtasks: https://html.spec.whatwg.org/#microtask-queue
//! - Tasks: https://html.spec.whatwg.org/#task-queue

const std = @import("std");

/// Microtask - High-priority work (promise reactions, etc.)
///
/// KEEP: anyopaque required - Microtask callbacks need type erasure because the
/// context type varies (promise reactions, mutation observers, etc.)
///
/// Microtasks are queued by promise resolution/rejection and must run
/// before the next task. All pending microtasks are drained before
/// processing the next task.
///
/// Spec: https://html.spec.whatwg.org/#microtask
pub const Microtask = struct {
    /// KEEP: anyopaque required - Callback with type-erased context
    callback: *const fn (context: ?*anyopaque) void,

    /// KEEP: anyopaque required - Type-erased context for callback
    context: ?*anyopaque,

    /// The realm (a runtime.Context, type-erased: this module is below the
    /// runtime) whose window agent's microtask queue the microtask joins -
    /// a native step's relevant realm, an element's: HTML "queue a
    /// microtask" on its surrounding agent's event loop, as Blink's
    /// ImageLoader enqueues on its element's document's agent. A step can
    /// run outside any script (the parser, the host's DOM edits), where no
    /// realm is current. Null: the queue of the realm current when it is
    /// queued - the script that queues it. A loop with one queue ignores it.
    /// BORROWED for the call (lane bfh1, [ruling bfh1-6]).
    realm: ?*anyopaque = null,
};

/// HTML 8.1.7.1: every task comes from a specific task source, "used within
/// standards to separate logically-different types of tasks"; each event loop
/// associates every source with a task queue, and a task queue may hold
/// several sources ("Task queues are used by user agents to coalesce task
/// sources").
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#task-source
///
/// Which queue runs next is the loop's choice (HTML 8.1.7.3 step 2.1, "in an
/// implementation-defined manner"); the window and worker loops run the page's
/// sources as one queue, oldest first, as all three browsers do
/// (src/browser/event_loop.zig `tasks` cites them). A source is no priority.
pub const TaskSource = enum(u8) {
    // HTML 8.1.7.4 "Generic task sources".

    /// The DOM manipulation task source: "features that react to DOM
    /// manipulations" - and, by HTML 8.1.7.5, the generic source a step
    /// takes when its spec queues a task but names no source ("pick one of
    /// the generic task sources that sounds most applicable").
    dom_manipulation,
    /// The user interaction task source: "features that react to user
    /// interaction". Events sent in response to user input from outside the
    /// page are `user_input` (below); this is the source's other tasks.
    user_interaction,
    /// The networking task source: "features that trigger in response to
    /// network activity".
    networking,
    /// The navigation and traversal task source: navigation and history
    /// traversal.
    navigation_and_traversal,
    /// The rendering task source: "used solely to update the rendering".
    rendering,

    // HTML's other task sources.

    /// The timer task source (8.6 Timers).
    timer,
    /// The posted message task source (9.3.3, window.postMessage).
    posted_message,
    /// A MessagePort's port message queue (9.4.4): each port's is a task
    /// source of its own; they share this tag, and the loop's one queue
    /// keeps each port's order.
    port_message_queue,
    /// The media element event task source (4.8.11.1).
    media_element_event,
    /// The microtask task source: a microtask that spun the event loop and
    /// so became a task (8.1.7.2).
    microtask,
    /// The embed task source (4.8.6).
    embed,
    /// The bitmap task source (8.10, createImageBitmap).
    bitmap,
    /// The canvas blob serialization task source (4.12.5, toBlob).
    canvas_blob_serialization,
    /// The remote event task source (9.2, server-sent events).
    remote_event,
    /// The speculation rules task source (7.6).
    speculation_rules,
    /// The JavaScript engine task source (8.1.6.1, HostEnqueueGenericJob).
    javascript_engine,

    // Other specifications' task sources.

    /// WebSockets: the WebSocket task source.
    websocket,
    /// IndexedDB: the database access task source.
    database_access,
    /// Performance Timeline: the performance timeline task source.
    performance_timeline,
    /// Storage: the storage task source.
    storage,
    /// Fetch: the deferred fetch task source.
    deferred_fetch,
    /// File API: the file reading task source.
    file_reading,
    /// CSS Font Loading: the font loading task source.
    font_loading,
    /// Geolocation: the geolocation task source.
    geolocation,
    /// Clipboard API and events 7.3: the clipboard task source, "triggered
    /// in response to reading or writing of system clipboard data".
    clipboard,
    /// requestIdleCallback: the idle-task task source.
    idle_task,
    /// IntersectionObserver: the IntersectionObserver task source.
    intersection_observer,
    /// Permissions: the permissions task source.
    permissions,
    /// Web Locks: the web locks tasks source.
    web_locks,
    /// WebCrypto: the crypto task source.
    crypto,
    /// Service Workers: a client's client message queue.
    client_message_queue,
    /// Service Workers: the handle fetch task source.
    handle_fetch,

    /// HTML's user interaction task source, for the events sent in response
    /// to user input that comes from OUTSIDE the page - the platform's input,
    /// WebDriver's actions, CDP's Input domain - which a window event loop
    /// queues apart from the source's other tasks and orders by its own rule
    /// (src/browser/event_loop.zig). Stated deviation, approved by the
    /// integrator 2026-11-27 (golden rule 2, browsers differ from the spec
    /// text, no newer spec): HTML gives a task source one queue, FIFO; the
    /// two prioritising browsers raise only the input events themselves -
    /// Chromium runs them on the widget's input queue at kHighestPriority
    /// (third_party/blink/renderer/platform/scheduler/main_thread/
    /// widget_scheduler_impl.cc WidgetSchedulerImpl, QueueType::kInput;
    /// main_thread_scheduler_impl.cc ComputePriority, kInput) while the
    /// kUserInteraction tasks Blink posts itself stay kNormalPriority
    /// (frame_scheduler_impl.cc CreateQueueTraitsForTaskType; Chromium
    /// 461c62b66d7c), and Gecko raises only input-priority IPC through its
    /// InputTaskManager (xpcom/threads/InputTaskManager.cpp; firefox
    /// ac1fc4756876) while DOM runnables stay Normal - WebKit raises nothing.
    /// So an input event can pass an older task of the same source.
    user_input,
    /// A task no specification queues: a host's command, the devtools
    /// protocol's messages, the engine's own work, a teardown (Blink's
    /// kInternal* task types, WebKit's TaskSource::InternalAsyncTask).
    internal,

    /// Number of distinct task sources.
    pub const count: usize = std.meta.tags(TaskSource).len;
};

/// Task - Normal-priority work (I/O callbacks, timers, etc.)
///
/// KEEP: anyopaque required - Task callbacks need type erasure because the
/// context type varies (I/O completions, timers, etc.)
///
/// Tasks represent normal asynchronous operations like I/O completion,
/// timer callbacks, etc. Only one task is processed per event loop iteration,
/// and microtasks are drained between tasks.
///
/// Spec: https://html.spec.whatwg.org/#concept-task
pub const Task = struct {
    /// Alias so callers with `runtime.EventLoopTask` can name `TaskSource`.
    pub const Source = TaskSource;

    /// KEEP: anyopaque required - Callback with type-erased context
    callback: *const fn (context: ?*anyopaque) void,

    /// KEEP: anyopaque required - Type-erased context for callback
    context: ?*anyopaque,

    /// Frees `context` for a task that will never run, because its loop is
    /// being torn down with the task still queued. Null for a task whose
    /// context owns nothing.
    ///
    /// Without it, whatever a task carries leaks whenever the page ends before
    /// the loop's next turn - a message posted in the last task, say.
    drop: ?*const fn (context: ?*anyopaque) void = null,

    /// Not a task: steps a specification runs IN PARALLEL - the navigate
    /// algorithm's after its synchronous part, the session history
    /// traversal queue (a parallel queue, HTML 8.1.6 "starting a new
    /// parallel queue") - which Crane runs on the agent's thread. A window
    /// event loop runs them at its next task boundary, ahead of the page's
    /// queued tasks, in the order they came (src/browser/event_loop.zig
    /// `between_tasks`): "in parallel" waits for no task of the event loop,
    /// and every browser runs these steps outside the page's thread -
    /// Chromium's NavigationRequest and Gecko's DocumentLoadListener in the
    /// browser (parent) process. `source` names the source of what they
    /// stand for. A step that QUEUES a task (a global task on the navigation
    /// and traversal task source) queues a task, behind the page's. A loop
    /// with no such lane (a worker's) runs them as tasks. GH #220, [ruling
    /// busynav1-1].
    in_parallel: bool = false,

    /// HTML 8.1.7.1: the task's document, or null. A Document - this module
    /// cannot name runtime.Instance - BORROWED: the task does not keep it.
    /// "A task is runnable if its document is either null or fully active":
    /// a window event loop keeps a task whose document is not fully active
    /// but may be again, in its place, and drops one whose document never
    /// can be again - destroyed, freed, its realm or navigable gone -
    /// running its `drop` instead (src/browser/event_loop.zig drainTasks,
    /// dom.document_activity), so a task that sets one MUST have a `drop`
    /// that frees its context. A worker's tasks have no document and are
    /// always runnable.
    ///
    /// A global task on a Window may name the Window instead: its associated
    /// Document when the task runs is then the task's document. Stated
    /// deviation: HTML's "queue a global task" fixes the document when the
    /// task is queued, so a window reused for a new document (the initial
    /// about:blank replaced) would drop it; browsers keep such tasks with
    /// the window (Blink posts them to the frame's task runner), and
    /// webmessaging/without-ports/018.html expects the message delivered.
    document: ?*anyopaque = null,

    /// `document`'s slab generation when the task was queued
    /// (runtime.SlabAllocator.generationOf): the document may be freed, and
    /// its slot reused, while the task waits.
    document_generation: u64 = 0,

    /// HTML 8.1.7.1: the task source this task comes from - what its spec's
    /// "queue a task on the X task source" names. The page's sources share
    /// one queue, so a source orders nothing by itself; `user_input` and
    /// `rendering` are queued by their own rules (src/browser/event_loop.zig).
    source: TaskSource,
};

/// Event Loop Interface
///
/// KEEP: anyopaque required - This interface uses vtable pattern for polymorphism.
/// Different event loop implementations (test loops, platform loops, V8 integration)
/// can be used without generics or compile-time knowledge of the concrete type.
///
/// ## Vtable Pattern
///
/// This uses a vtable (virtual table) pattern for polymorphism:
/// - `ptr`: Pointer to the concrete implementation (type-erased)
/// - `vtable`: Pointer to function table for the implementation
pub const EventLoop = struct {
    /// KEEP: anyopaque required - Opaque pointer to concrete implementation
    /// (TestEventLoop, V8EventLoop, etc.)
    ptr: *anyopaque,

    /// Virtual function table
    vtable: *const VTable,

    /// KEEP: anyopaque required - Virtual function table for EventLoop implementations
    /// All function signatures use anyopaque for the self pointer
    pub const VTable = struct {
        /// Queue a microtask for execution
        ///
        /// Microtasks are high-priority and must run before the next task.
        /// Multiple microtasks may be queued and will execute in FIFO order.
        ///
        /// This function must not fail - implementations should panic on OOM.
        queueMicrotask: *const fn (ptr: *anyopaque, task: Microtask) void,

        /// Queue a task for execution
        ///
        /// Tasks are normal-priority and execute one per event loop iteration,
        /// with microtask draining between tasks.
        ///
        /// This function must not fail - implementations should panic on OOM.
        queueTask: *const fn (ptr: *anyopaque, task: Task) void,

        /// Run all pending microtasks to completion
        ///
        /// This drains the microtask queue completely. If microtasks queue
        /// additional microtasks, those are also executed before returning.
        ///
        /// This implements the "perform a microtask checkpoint" algorithm:
        /// https://html.spec.whatwg.org/#perform-a-microtask-checkpoint
        runMicrotasks: *const fn (ptr: *anyopaque) void,

        /// Run one iteration of the event loop
        ///
        /// This runs all pending microtasks, then executes one task (if any),
        /// then runs all microtasks again.
        ///
        /// Returns `true` if work was performed, `false` if the event loop
        /// is idle (no tasks or microtasks pending).
        ///
        /// This implements a simplified event loop iteration:
        /// https://html.spec.whatwg.org/#event-loop-processing-model
        runOnce: *const fn (ptr: *anyopaque) bool,

        /// Get allocator for promise creation
        ///
        /// Returns an allocator for creating promises. Promises allocated from
        /// this allocator are owned by the event loop and freed when the event
        /// loop is destroyed.
        ///
        /// This matches browser semantics where the JavaScript execution context
        /// (event loop) manages promise lifetime via garbage collection.
        ///
        /// Implementations should use an arena allocator for simple bulk deallocation.
        promiseAllocator: *const fn (ptr: *anyopaque) std.mem.Allocator,

        /// HTML "destroy a document" step 5: "Remove any tasks whose
        /// document is document from any task queue (without running those
        /// tasks)" - every task this loop holds whose `document` is
        /// `document` at `generation`, each one's `drop` run now, so what it
        /// carries (a counted hold on a node) goes with the document's
        /// destruction and not at the loop's next turn. Safe while the loop
        /// runs a task. Null for a loop whose tasks name no document (a
        /// worker's, a test's): `discardDocumentTasks` then does nothing.
        discardDocumentTasks: ?*const fn (ptr: *anyopaque, document: *anyopaque, generation: u64) void = null,

        /// The running task dispatched a discrete input event - a press or
        /// release of a button, a key or a touch point: a window event loop
        /// raises its next frame (src/browser/event_loop.zig). Null for a
        /// loop that renders nothing (a worker's, a test's).
        noteDiscreteInput: ?*const fn (ptr: *anyopaque) void = null,
    };

    /// Queue a microtask for execution
    ///
    /// Example:
    /// ```zig
    /// const ctx = try allocator.create(MyContext);
    /// loop.queueMicrotask(.{
    ///     .callback = myCallback,
    ///     .context = ctx,
    /// });
    /// ```
    pub fn queueMicrotask(self: EventLoop, task: Microtask) void {
        self.vtable.queueMicrotask(self.ptr, task);
    }

    /// Queue a task for execution
    ///
    /// Example:
    /// ```zig
    /// loop.queueTask(.{
    ///     .callback = ioCallback,
    ///     .context = &io_context,
    /// });
    /// ```
    pub fn queueTask(self: EventLoop, task: Task) void {
        self.vtable.queueTask(self.ptr, task);
    }

    /// Run all pending microtasks
    ///
    /// Example:
    /// ```zig
    /// // After resolving a promise
    /// promise.fulfill(value);
    /// loop.runMicrotasks(); // Execute promise reactions
    /// ```
    pub fn runMicrotasks(self: EventLoop) void {
        self.vtable.runMicrotasks(self.ptr);
    }

    /// Run one iteration of the event loop
    ///
    /// Returns `true` if work was performed, `false` if idle.
    ///
    /// Example:
    /// ```zig
    /// // Run until idle
    /// while (loop.runOnce()) {
    ///     // Loop continues while there's work
    /// }
    /// ```
    pub fn runOnce(self: EventLoop) bool {
        return self.vtable.runOnce(self.ptr);
    }

    /// Get allocator for promise creation
    ///
    /// Returns an allocator for creating promises. Promises allocated from
    /// this allocator are owned by the event loop and automatically freed
    /// when the event loop is destroyed.
    ///
    /// This matches browser semantics where the JavaScript execution context
    /// manages promise lifetime via garbage collection.
    ///
    /// Example:
    /// ```zig
    /// const promise_alloc = loop.promiseAllocator();
    /// const promise = try AsyncPromise(void).init(promise_alloc, loop);
    /// // Promise is freed when loop is destroyed
    /// ```
    pub fn promiseAllocator(self: EventLoop) std.mem.Allocator {
        return self.vtable.promiseAllocator(self.ptr);
    }

    /// HTML "destroy a document" step 5 for `document` (its slab generation
    /// `generation`): the tasks this loop holds for it are removed without
    /// running, their `drop` run now (VTable.discardDocumentTasks). Nothing
    /// for a loop that keeps no task with a document.
    pub fn discardDocumentTasks(self: EventLoop, document: *anyopaque, generation: u64) void {
        const discard = self.vtable.discardDocumentTasks orelse return;
        discard(self.ptr, document, generation);
    }

    /// The running task dispatched a discrete input event
    /// (VTable.noteDiscreteInput). Nothing for a loop that renders nothing.
    pub fn noteDiscreteInput(self: EventLoop) void {
        const note = self.vtable.noteDiscreteInput orelse return;
        note(self.ptr);
    }

    /// Run the event loop until all work is complete
    ///
    /// This is a convenience method that calls `runOnce()` in a loop
    /// until the event loop is idle.
    ///
    /// Example:
    /// ```zig
    /// // Queue some work
    /// loop.queueTask(.{ .callback = myTask, .context = null });
    ///
    /// // Run until complete
    /// loop.runUntilIdle();
    /// ```
    pub fn runUntilIdle(self: EventLoop) void {
        while (self.runOnce()) {
            // Continue until idle
        }
    }
};

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;
