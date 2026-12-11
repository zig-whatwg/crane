//! The worker host's DevTools hook: how a worker reaches the inspector of
//! its Browser (CDP worker targets, GH #87; tmp/plans/cdp-workers-design.md
//! as ruled, rulings cdpworker1-1..8).
//!
//! Chrome's content layer calls into DevTools from its worker hosts through
//! devtools_instrumentation and WorkerDevToolsManager: a worker reports its
//! creation, is held at its start while a session asked to wait
//! (`devtools_params->wait_for_debugger`), and reports its end. Crane's
//! worker host does the same through this interface, which html defines and
//! the DevTools server implements (src/devtools/worker_relay.zig): html
//! cannot import devtools, and a build without the CDP server has none.
//!
//! - A `Door` is DevTools' side of one Browser's workers, installed on the
//!   Browser's scope while DevTools is (`Slot`, a BrowserScope supplement).
//! - A worker opens a `Relay` through it on its own thread as it starts
//!   (`Slot.open`): its line to DevTools until its end. The relay carries
//!   the worker's inspector channel, a TaskSink DevTools posts the worker's
//!   session tasks to - every one of them, attach, commands, detach and the
//!   release of its hold (lesson
//!   architecture-a-sessions-attach-messages-and-detach-share-one-channel).
//!   The worker's loop runs the channel's tasks at the top of every turn
//!   and, while the worker waits for the debugger, runs them alone
//!   (WorkerEventLoop.waitForDebugger: Blink's WorkerThread::Pause, from
//!   WorkerInspectorController::WaitForDebuggerIfNeeded ->
//!   WorkerThreadDebugger::PauseWorkerOnStart -> runMessageLoopOnPause;
//!   Chromium 157.0.8103.78, third_party/blink/renderer/core/inspector/
//!   worker_inspector_controller.cc and worker_thread_debugger.cc, BSD-3:
//!   the design, not the code).
//!
//! Every holder of a door or a relay holds its own reference. A relay owns
//! no engine object: any thread may let go of the last reference.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const WorkerLink = @import("worker_link.zig").WorkerLink;
const HostOverrides = @import("html_core").window.host_overrides.HostOverrides;
const AgentFetches = @import("fetch").algorithms.AgentFetches;

/// The kinds of worker DevTools shows as targets.
pub const Kind = enum { dedicated, shared, service };

/// A service worker's: the number of DevTools sessions attached to it went
/// from none to one (`attached` true) or back. On the worker's thread.
pub const AttachedChanged = struct {
    context: *anyopaque,
    call: *const fn (context: *anyopaque, attached: bool) void,
};

/// What a worker's DevTools sessions set for its own requests (CDP Network
/// and Emulation on a worker session, batch F3b): its host's record, read by
/// its requests (html user_agent_override.zig). On the worker's thread only.
pub const Overrides = struct {
    record: *HostOverrides,
    /// The record's allocator.
    allocator: Allocator,
};

/// What a worker tells DevTools as its thread starts.
pub const Opening = struct {
    kind: Kind,
    /// The URL the worker was made with: its script request's URL. BORROWED
    /// for the call.
    script_url: []const u8,
    /// A dedicated worker's tab, nested ones included: its owner Window's
    /// top-level traversable's id, or its owner worker's tab. 0 for shared
    /// and service workers.
    tab: u64,
    /// A dedicated worker's frame: the navigable of the Window that made the
    /// first worker of its chain (Chrome's parentFrameId). A shared worker's:
    /// the navigable of the Window that made it, which only its script's held
    /// request names (Chrome's WorkerScriptFetcher fetches it for that frame).
    /// 0 for service workers.
    frame: u64 = 0,
    /// A nested dedicated worker's owner worker's relay id (`Relay.id`); 0
    /// when its owner is a Window, or none had a relay.
    parent: u64,
    /// The worker's link: a post to its inspector channel wakes its loop
    /// through the link's inbox, and DevTools' Target.closeTarget ends a
    /// shared or service worker through it (WorkerLink.terminate).
    /// BORROWED: the relay retains it.
    link: *WorkerLink,
    /// A shared worker's creator's loop (its window loop): where its main
    /// script's events for the creator's frame go, as Chrome reports the
    /// browser's fetch of that script to the frame its WorkerScriptFetcher
    /// fetched it for. Its link's owner sink is not that loop when the
    /// Profile hosts the worker (html SharedWorkerManager.Home; lane conc1
    /// B6a-1). BORROWED: the relay retains it; a post after that loop ended
    /// is dropped. Null: the link's owner sink (a dedicated worker's owner).
    report_sink: ?*runtime.TaskSink = null,
    /// A service worker's sessions-attached callback (above); null otherwise.
    attached_changed: ?AttachedChanged = null,
    /// The worker's DevTools override record (set by the worker host as it
    /// opens the relay).
    overrides: ?Overrides = null,
    /// The worker agent's fetches (set by the worker host as it opens the
    /// relay): the relay sets their own observer (AgentFetches.observer),
    /// which reports the worker's requests to its sessions, on this thread,
    /// and clears it before the worker ends. BORROWED: the agent's, which
    /// outlives the relay's end.
    fetches: ?*AgentFetches = null,
};

/// DevTools' side of one Browser's workers.
pub const Door = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        retain: *const fn (ptr: *anyopaque) void,
        release: *const fn (ptr: *anyopaque) void,
        /// On the worker's thread, as it starts: the worker's relay (the
        /// caller's reference), or null - DevTools has gone, or there was no
        /// memory: the worker runs as it would with no DevTools.
        open: *const fn (ptr: *anyopaque, opening: Opening) ?Relay,
    };
};

/// One worker's line to DevTools, from its start to its end.
pub const Relay = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        release: *const fn (ptr: *anyopaque) void,
        /// The relay's id: what a nested worker names as its `parent`.
        id: *const fn (ptr: *anyopaque) u64,
        /// The worker's inspector channel. BORROWED for the relay's life.
        channel: *const fn (ptr: *anyopaque) *runtime.TaskSink,
        /// On the worker's thread: its script, at `url`, is about to run.
        /// Whether the worker is held: a session asked to wait for the
        /// debugger, and the worker runs only its inspector channel's tasks
        /// until `holding` answers false or it is closing.
        starting: *const fn (ptr: *anyopaque, url: []const u8) bool,
        /// On the worker's thread: whether it still waits for the debugger.
        holding: *const fn (ptr: *anyopaque) bool,
        /// On the worker's thread: its main script has been evaluated
        /// (Chrome's Inspector.workerScriptLoaded).
        loaded: *const fn (ptr: *anyopaque) void,
        /// On the worker's thread, once its closing flag is set and before
        /// its realm ends: DevTools hears of the end, and the inspector
        /// channel closes - the tasks it held are dropped.
        ending: *const fn (ptr: *anyopaque) void,
    };

    pub fn release(self: Relay) void {
        self.vtable.release(self.ptr);
    }

    pub fn id(self: Relay) u64 {
        return self.vtable.id(self.ptr);
    }

    pub fn channel(self: Relay) *runtime.TaskSink {
        return self.vtable.channel(self.ptr);
    }

    pub fn starting(self: Relay, url: []const u8) bool {
        return self.vtable.starting(self.ptr, url);
    }

    pub fn holding(self: Relay) bool {
        return self.vtable.holding(self.ptr);
    }

    pub fn loaded(self: Relay) void {
        self.vtable.loaded(self.ptr);
    }

    pub fn ending(self: Relay) void {
        self.vtable.ending(self.ptr);
    }
};

/// A Browser scope's supplement (runtime.BrowserScope.of): the door DevTools
/// installed, while it is installed. Any thread, under its lock: DevTools
/// installs and uninstalls it on the Browser's thread, a worker opens through
/// it on its own.
pub const Slot = struct {
    /// Protects `door`. Taken before the door's own lock (`open`), never
    /// after it.
    mutex: std.Io.Mutex = .init,
    door: ?Door = null,

    pub fn init(_: Allocator) Slot {
        return .{};
    }

    /// The scope's end: the door is let go, if DevTools never uninstalled.
    pub fn deinit(self: *Slot) void {
        if (self.door) |door| door.vtable.release(door.ptr);
        self.door = null;
    }

    /// DevTools is installed on the Browser: `door` (retained here) opens
    /// the relays of the workers that start from now on.
    pub fn install(self: *Slot, door: Door) void {
        door.vtable.retain(door.ptr);
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        const old = self.door;
        self.door = door;
        std.Io.Threaded.mutexUnlock(&self.mutex);
        if (old) |d| d.vtable.release(d.ptr);
    }

    /// DevTools is uninstalled: workers that start from now on open nothing.
    pub fn uninstall(self: *Slot) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        const old = self.door;
        self.door = null;
        std.Io.Threaded.mutexUnlock(&self.mutex);
        if (old) |d| d.vtable.release(d.ptr);
    }

    /// On a worker's thread, as it starts: its relay, if DevTools is
    /// installed on `scope` - its Browser's - and takes it.
    pub fn open(scope: ?*runtime.BrowserScope, opening: Opening) ?Relay {
        const s = scope orelse return null;
        const self = s.existing(Slot) orelse return null;
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        const door = self.door orelse return null;
        return door.vtable.open(door.ptr, opening);
    }
};
