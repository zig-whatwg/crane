//! A session on a worker target: its half on the worker's thread (CDP worker
//! targets, GH #87; tmp/plans/cdp-workers-design.md as ruled).
//!
//! As a page session's half lives on its Browser's thread (page_session.zig),
//! a worker session's lives on its worker's: Chrome's worker targets have
//! their own DevToolsSession and agents, which run on the worker's thread
//! (third_party/blink/renderer/core/inspector/devtools_session.cc in the
//! worker's WorkerInspectorController). The devtools thread allocates a
//! WorkerSession and posts its attach, its commands and its detach through
//! the worker's inspector channel (worker_relay.zig), in that order; the
//! worker's loop runs them between its tasks, and alone while it waits for
//! the debugger. Target.* and Browser.* on a worker session are the devtools
//! thread's (server.zig), as on every session.
//!
//! References: the devtools thread's (its Session's, handed to the detach
//! task), the worker thread's while attached, and each task in flight. The
//! worker can end at any time: its relay's `ending` detaches every attached
//! session on the worker's thread, and a detach task posted later is
//! dropped by the closed channel, letting go of the devtools thread's
//! reference. The last release frees the session, on whichever thread: it
//! owns no engine object.

const std = @import("std");
const Allocator = std.mem.Allocator;
const json_rpc = @import("json_rpc.zig");
const dispatch_mod = @import("dispatch.zig");
const ids = @import("ids.zig");
const outbound = @import("outbound.zig");
const protocol = @import("protocol/root.zig");
const WorkerRelay = @import("worker_relay.zig").WorkerRelay;
const worker_network = @import("domains/worker_network.zig");

const log = std.log.scoped(.devtools);

pub const WorkerSession = struct {
    /// Thread-safe (made on the devtools thread, freed on either).
    allocator: Allocator,
    refs: std.atomic.Value(u32) = .init(1),
    /// The session's id and its connection's FIFO. A reference.
    link: *outbound.SessionLink,
    /// The message a handler's `fail` set, for the dispatcher.
    failure: dispatch_mod.Failure = .{},
    /// The current command's arena, set by the dispatcher.
    arena: ?Allocator = null,
    /// Its worker's relay. A reference.
    relay: *WorkerRelay,
    id: ids.Token,
    /// The worker's thread only: attached there (its attach task ran, its
    /// detach has not).
    attached: bool = false,
    /// The worker's thread only: the Network domain's state (and the
    /// session's Fetch patterns): domains/worker_network.zig.
    network: worker_network.State = .{},

    /// Devtools thread: a session for the worker `relay` names, not yet
    /// attached; the caller's reference. `link` and `relay` are retained.
    pub fn allocate(allocator: Allocator, link: *outbound.SessionLink, relay: *WorkerRelay, id: ids.Token) Allocator.Error!*WorkerSession {
        const self = try allocator.create(WorkerSession);
        self.* = .{ .allocator = allocator, .link = link.retain(), .relay = relay.retain(), .id = id };
        return self;
    }

    pub fn retain(self: *WorkerSession) *WorkerSession {
        _ = self.refs.fetchAdd(1, .monotonic);
        return self;
    }

    /// The last reference frees the session: its link ends (an answer still
    /// in flight goes nowhere) and its relay is let go.
    pub fn release(self: *WorkerSession) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        std.debug.assert(!self.attached);
        self.link.end();
        self.link.release();
        const relay = self.relay;
        self.allocator.destroy(self);
        relay.release();
    }

    /// The worker's thread: attach.
    fn attach(self: *WorkerSession) void {
        const relay = self.relay;
        if (relay.ended) return;
        const before = relay.sessions.items.len;
        relay.sessions.append(relay.allocator, self.retain()) catch {
            log.warn("devtools: out of memory attaching a worker session", .{});
            self.release();
            return;
        };
        self.attached = true;
        relay.sessionsChanged(before);
        // A worker whose script was evaluated already tells a session at
        // its attach (result-chrome-3.txt: Target.attachToTarget on a
        // running worker).
        if (relay.script_loaded) self.scriptLoaded();
    }

    /// Send event `E` on this session, from the worker's thread.
    fn emit(self: *WorkerSession, comptime E: type, params: E.Params) void {
        const message = json_rpc.encodeEvent(self.link.allocator, E, params, self.link.sessionId()) catch return;
        self.link.send(message);
    }

    /// The worker's main script has been evaluated (Chrome's
    /// Inspector.workerScriptLoaded).
    pub fn scriptLoaded(self: *WorkerSession) void {
        self.emit(protocol.Inspector.workerScriptLoaded, .{});
    }

    /// Target.closeTarget ended the worker: Chrome's sessions hear
    /// Inspector.targetCrashed before their detach (result-chrome-1.txt).
    pub fn targetCrashed(self: *WorkerSession) void {
        self.emit(protocol.Inspector.targetCrashed, .{});
    }

    /// The worker's thread: detach - what the session set goes with it
    /// (Chrome clears a detaching session's own state) - and let go of the
    /// worker thread's reference.
    fn detachOnWorker(self: *WorkerSession) void {
        if (!self.attached) return;
        const relay = self.relay;
        const before = relay.sessions.items.len;
        for (relay.sessions.items, 0..) |s, i| if (s == self) {
            _ = relay.sessions.swapRemove(i);
            break;
        };
        self.attached = false;
        inline for (@typeInfo(Handlers).@"struct".decl_names) |name| {
            const H = @field(Handlers, name);
            // hasdecl: `H` is a handler module of `Handlers` (below); one
            // that clears a session's state declares `pub fn sessionEnded`.
            if (comptime @hasDecl(H, "sessionEnded")) H.sessionEnded(self);
        }
        relay.sessionsChanged(before);
        self.release();
    }

    /// The worker's thread: one message from the client, parsed into an
    /// arena that lives for the call.
    fn handle(self: *WorkerSession, raw: []const u8) void {
        var arena_state = std.heap.ArenaAllocator.init(self.allocator);
        defer arena_state.deinit();
        const parsed = json_rpc.parse(arena_state.allocator(), raw) catch {
            dispatch_mod.sendError(self.link, null, @backingInt(json_rpc.Code.internal_error), "Out of memory", null);
            return;
        };
        switch (parsed) {
            .failure => |f| dispatch_mod.sendError(self.link, f.id, @backingInt(f.code), f.message, null),
            .command => |command| dispatch_mod.dispatch(Handlers, self, arena_state.allocator(), &command),
        }
    }

    /// Fail the current command (dispatch.zig).
    pub fn fail(self: *WorkerSession, message: []const u8) error{Protocol} {
        return self.failure.set(.server_error, message);
    }

    pub fn failWithCode(self: *WorkerSession, code: dispatch_mod.Code, message: []const u8) error{Protocol} {
        return self.failure.set(code, message);
    }
};

/// The worker's thread, its relay ending (WorkerRelay `ending`): every
/// session still attached detaches.
pub fn detachAllOn(relay: *WorkerRelay) void {
    while (relay.sessions.items.len > 0) {
        relay.sessions.items[relay.sessions.items.len - 1].detachOnWorker();
    }
}

/// The domains a worker session answers on its worker's thread; any other
/// method is Chrome's "'<method>' wasn't found" (dispatch.zig).
pub const Handlers = struct {
    pub const Runtime = RuntimeDomain;
    pub const Network = worker_network;
    pub const Emulation = worker_network.Emulation;
    pub const Fetch = worker_network.Fetch;
};

/// Runtime on a worker session. Runtime.enable's execution context and
/// Runtime.evaluate are the worker agent's inspector's (F3d, not here).
const RuntimeDomain = struct {
    const R = protocol.Runtime;

    /// Puppeteer's CdpWebWorker sends it; answered.
    pub fn enable(_: *WorkerSession, _: R.enable.Params) !R.enable.Result {
        return .{};
    }

    /// This session is done waiting: the devtools thread counts it, and
    /// releases the worker's hold when no waiting session is left
    /// (Server.doneWaiting). Answered here, on the worker's thread, as
    /// Chrome's worker answers it (V8's runIfWaitingForDebugger in the
    /// worker's inspector).
    pub fn runIfWaitingForDebugger(session: *WorkerSession, _: R.runIfWaitingForDebugger.Params) !R.runIfWaitingForDebugger.Result {
        _ = session.relay.postEvent(.{ .run_if_waiting = .{ .relay = session.relay.retain(), .session_id = session.id.text } });
        return .{};
    }
};

// ============================================================================
// Tasks the devtools thread posts to the worker (its inspector channel)
// ============================================================================

/// Attach `session` on its worker's thread. Carries a reference.
pub const AttachTask = struct {
    session: *WorkerSession,

    /// Whether it was posted (false: the worker is ending).
    pub fn post(session: *WorkerSession) bool {
        const task = session.allocator.create(AttachTask) catch return false;
        task.* = .{ .session = session.retain() };
        return session.relay.postToWorker(.{ .run = run, .drop = drop, .data = task, .source = .internal });
    }

    fn run(data: ?*anyopaque) void {
        const task: *AttachTask = @ptrCast(@alignCast(data.?));
        const session = task.session;
        session.allocator.destroy(task);
        session.attach();
        session.release();
    }

    fn drop(data: ?*anyopaque) void {
        const task: *AttachTask = @ptrCast(@alignCast(data.?));
        const session = task.session;
        session.allocator.destroy(task);
        session.release();
    }
};

/// One client message for `session`; `raw` is OWNED by the task, which
/// carries a session reference.
pub const MessageTask = struct {
    session: *WorkerSession,
    raw: []u8,

    /// Whether it was posted (false: the worker is ending - its detach
    /// follows, unanswered as Chrome drops what a closing agent was sent).
    pub fn post(session: *WorkerSession, raw: []const u8) bool {
        const task = session.allocator.create(MessageTask) catch return false;
        const copy = session.allocator.dupe(u8, raw) catch {
            session.allocator.destroy(task);
            return false;
        };
        task.* = .{ .session = session.retain(), .raw = copy };
        return session.relay.postToWorker(.{ .run = run, .drop = drop, .data = task, .source = .internal });
    }

    fn run(data: ?*anyopaque) void {
        const task: *MessageTask = @ptrCast(@alignCast(data.?));
        if (task.session.attached) task.session.handle(task.raw);
        drop(data);
    }

    fn drop(data: ?*anyopaque) void {
        const task: *MessageTask = @ptrCast(@alignCast(data.?));
        const session = task.session;
        session.allocator.free(task.raw);
        session.allocator.destroy(task);
        session.release();
    }
};

/// Detach `session` on its worker's thread: the task takes the devtools
/// thread's reference. A worker that is ending detached it already.
pub const DetachTask = struct {
    session: *WorkerSession,

    pub fn post(session: *WorkerSession) void {
        const task = session.allocator.create(DetachTask) catch {
            // No memory for the task: the session stays attached until its
            // worker ends; the devtools thread's reference goes now.
            session.release();
            return;
        };
        task.* = .{ .session = session };
        _ = session.relay.postToWorker(.{ .run = run, .drop = drop, .data = task, .source = .internal });
    }

    fn run(data: ?*anyopaque) void {
        const task: *DetachTask = @ptrCast(@alignCast(data.?));
        const session = task.session;
        session.allocator.destroy(task);
        session.detachOnWorker();
        session.release();
    }

    fn drop(data: ?*anyopaque) void {
        const task: *DetachTask = @ptrCast(@alignCast(data.?));
        const session = task.session;
        session.allocator.destroy(task);
        session.release();
    }
};
