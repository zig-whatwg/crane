//! Fetch interception for a Browser's page sessions (CDP part 1 gap 1 and
//! lane cdpr's G17; tmp/plans/cdp-part1-design.md 3.10): Fetch.requestPaused
//! at the REQUEST stage (before HTTP-network fetch hands the request to the
//! network) and the RESPONSE stage (the network's answer, before Fetch reads
//! it), Fetch.authRequired at HTTP-network-or-cache fetch's prompt, for
//! EVERY fetch of the window agent - the event loop's (AsyncFetch) and the
//! blocking one's (a synchronous XMLHttpRequest, a classic script's
//! synchronous fetch) alike.
//!
//! Chrome's model, reproduced (content/browser/devtools/protocol/
//! fetch_handler.cc and devtools_url_loader_interceptor.cc, BSD-3): the
//! FetchHandler and its interceptor live in the BROWSER process, below the
//! page, so a renderer blocked in a synchronous XHR is still answered. Here
//! the holds are in one table per Browser (`Table`, locked), written by the
//! Browser thread when a fetch is held and read by the DEVTOOLS thread,
//! which answers Fetch.continueRequest, fulfillRequest, failRequest,
//! continueResponse, continueWithAuth and getResponseBody itself
//! (server.zig): a blocking fetch's hold is decided there and then - its
//! thread waits for it (observer.Interception.any_thread) - an event loop
//! fetch's decision is posted to the Browser thread as a task, where the
//! hold is looked up again (the fetch may have gone meanwhile: dropped, as
//! one waiting for its transfer is).
//!
//! Ids are Chrome's: "interception-job-<job>.<hop>", one job per request (the
//! same id at its request, response and auth stages), its hop counting the
//! redirects it followed (InterceptionJob's id_seq_ and redirect_count_).
//! Holders chain as Chrome's per-session interceptors do: each session whose
//! patterns take a request holds it in turn, at the request stage.
//!
//! A page session's Fetch.enable takes its dedicated workers' requests too
//! (lane cdp2 batch F3c2b, ruling cdp2-2; Chrome for Testing 157, raw-CDP
//! probe tmp/probes/cdp2/probe7.mjs -> result-probe7-chrome-1.txt): the
//! worker's script, fetch(), importScripts, synchronous XHR and a nested
//! worker's fetch() pause on the page's session. So a page session's
//! patterns live on its context's WorkerDoor (`PageInterceptor`), the one
//! copy, which the Browser's thread reads for its pages' requests and a
//! dedicated worker's thread for its own; the worker's holds stay in its
//! relay's table (worker_fetch_observer.zig), where the page session's
//! decisions find them (`decide`), and one job counter on the door numbers
//! the page's requests and its workers' alike.

const std = @import("std");
const Allocator = std.mem.Allocator;
const fetch = @import("fetch");
const protocol = @import("protocol/root.zig");
const ids = @import("ids.zig");
const dispatch = @import("dispatch.zig");
const host_bridge = @import("host_bridge.zig");
const browser_side = @import("browser_side.zig");
const fetch_observer = @import("fetch_observer.zig");
const PageSession = @import("page_session.zig").PageSession;
const fetch_domain = @import("domains/fetch.zig");
const worker_relay = @import("worker_relay.zig");
const worker_fetch_observer = @import("worker_fetch_observer.zig");
const outbound = @import("outbound.zig");
const json_rpc = @import("json_rpc.zig");
const TombstoneGuard = @import("infra").tombstones.TombstoneGuard;

const BrowserSide = browser_side.BrowserSide;
const WorkerDoor = worker_relay.WorkerDoor;
const observer = fetch.network.observer;
const InternalRequest = fetch.internal.InternalRequest;
const N = protocol.Network;
const F = protocol.Fetch;

const log = std.log.scoped(.devtools);

/// One held request.
pub const Paused = struct {
    interception: observer.Interception,
    /// Its holder: a page session, or a worker session (worker_fetch_
    /// observer.zig). Compared, never dereferenced, off its own thread.
    holder: *const anyopaque,
    /// The redirects its fetch followed before this hold.
    hop: u32,
    /// The holder's patterns asked for its response stage
    /// (getResponseBody's first refusal).
    response_stage_requested: bool,
    /// An event loop fetch's decision, made and answered ok, on its way to
    /// the fetch's thread (a DecisionTask carries the job there): OWNED by
    /// the hold. Whoever takes the hold off the table on that thread applies
    /// it - the task, or a release there that overtook the task (a side's
    /// uninstall, Fetch.disable) - so a decision the client was answered ok
    /// for is the fetch's, as Chrome's FetchHandler applies continue,
    /// fulfill and fail at once (content/browser/devtools/protocol/
    /// fetch_handler.cc, devtools_url_loader_interceptor.cc InterceptionJob;
    /// BSD-3, reproduced, not copied).
    decided: ?*Decided = null,

    pub fn deciding(self: Paused) bool {
        return self.decided != null;
    }

    /// The hold leaves the table undecided (its fetch ended, its fetches'
    /// agent ended): its carried decision goes with it.
    fn discard(self: Paused) void {
        if (self.decided) |d| d.free();
    }
};

/// A decision a hold carries (Paused.decided): a copy of the command's, in
/// an arena of its own.
pub const Decided = struct {
    allocator: Allocator,
    arena: std.heap.ArenaAllocator,
    decision: observer.Decision,

    pub fn make(allocator: Allocator, decision: observer.Decision) Allocator.Error!*Decided {
        const self = try allocator.create(Decided);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .arena = std.heap.ArenaAllocator.init(allocator), .decision = undefined };
        errdefer self.arena.deinit();
        self.decision = try observer.copyDecision(self.arena.allocator(), decision);
        return self;
    }

    pub fn free(self: *Decided) void {
        const allocator = self.allocator;
        self.arena.deinit();
        allocator.destroy(self);
    }
};

/// The held requests of a Browser's pages (BrowserSide.interceptions) or of
/// one worker (its relay's), by job. Any thread: every access holds the
/// mutex, never across a call into a fetch or a reply - a decision is made
/// after the hold is taken off the table and the lock let go.
pub const Table = struct {
    mutex: std.Io.Mutex = .init,
    paused: std.AutoHashMapUnmanaged(u64, Paused) = .empty,
    /// continueRequest's interceptResponse, by request id: whether the
    /// deciding session holds that request's response whatever its
    /// patterns say (written by the devtools thread, read at the response
    /// stage on the fetch's thread).
    response_overrides: std.AutoHashMapUnmanaged(u64, ResponseOverride) = .empty,
    /// Jobs and requests come and go for the remote end's life on the
    /// Browser.
    paused_guard: TombstoneGuard = .{},
    response_overrides_guard: TombstoneGuard = .{},

    pub fn lock(self: *Table) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
    }

    pub fn unlock(self: *Table) void {
        std.Io.Threaded.mutexUnlock(&self.mutex);
    }

    /// Record `paused` as `job`'s hold (locked by the caller). False: no
    /// memory, nothing held.
    pub fn putLocked(self: *Table, allocator: Allocator, job: u64, paused: Paused) bool {
        self.paused_guard.beforeInsert(&self.paused);
        self.paused.put(allocator, job, paused) catch return false;
        return true;
    }

    fn put(self: *Table, allocator: Allocator, job: u64, paused: Paused) bool {
        self.lock();
        defer self.unlock();
        return self.putLocked(allocator, job, paused);
    }

    /// Remove and return the hold of `job` (locked by the caller).
    pub fn takeLocked(self: *Table, job: u64) ?Paused {
        const removed = self.paused.fetchRemove(job) orelse return null;
        self.paused_guard.noteRemoval(&self.paused);
        return removed.value;
    }

    /// Whether `job` is held here now (any thread).
    pub fn holdsJob(self: *Table, job: u64) bool {
        self.lock();
        defer self.unlock();
        return self.paused.contains(job);
    }

    /// The holds still here go undecided, with their carried decisions (a
    /// task that would apply one was dropped).
    pub fn deinit(self: *Table, allocator: Allocator) void {
        var it = self.paused.valueIterator();
        while (it.next()) |paused| paused.discard();
        self.paused.deinit(allocator);
        self.response_overrides.deinit(allocator);
        self.* = .{};
    }

    /// The request ended: what was kept for it goes (the fetch's thread).
    pub fn forget(self: *Table, request_id: u64) void {
        self.lock();
        defer self.unlock();
        if (self.response_overrides.remove(request_id)) self.response_overrides_guard.noteRemoval(&self.response_overrides);
    }

    /// continueRequest's interceptResponse for `request_id`, taken (the
    /// fetch's thread, at the response stage).
    pub fn takeResponseOverride(self: *Table, request_id: u64) ?ResponseOverride {
        self.lock();
        defer self.unlock();
        const removed = self.response_overrides.fetchRemove(request_id) orelse return null;
        self.response_overrides_guard.noteRemoval(&self.response_overrides);
        return removed.value;
    }

    /// A held request's fetch ended before its holder decided
    /// (Observer.interception_dropped): its hold goes, undecided.
    pub fn dropRequest(self: *Table, request_id: u64) void {
        self.lock();
        defer self.unlock();
        var it = self.paused.iterator();
        while (it.next()) |e| {
            if (e.value_ptr.interception.request_id != request_id) continue;
            self.takeLocked(e.key_ptr.*).?.discard();
            return;
        }
    }

    /// Every hold `holder` has (any holder: null) that `which` admits,
    /// taken off the table and let go as if never held - Chrome's
    /// interceptor Detach: a paused request is continued unchanged, a
    /// paused auth challenge gets the default - or, when its decision is on
    /// its way (`Paused.decided`), decided with that: the client was
    /// answered ok for it (Chrome applied it at once), and its task, which
    /// this overtook, finds nothing. `which`: .any (on the fetches' own
    /// thread), .blocking (any thread: the holds whose fetch's thread waits
    /// - a detach, a stop or a disable while it is blocked; never one with a
    /// decision on its way). Each is decided with the lock let go: an event
    /// loop fetch resumes here, and may be held again.
    ///
    /// A side's uninstall releases every hold this way, on the Browser's
    /// thread, while each held fetch still exists: from then on the
    /// Browser's fetch observer is gone, so a fetch that ends later is never
    /// heard (Observer.interception_dropped), and a hold left here would
    /// name a freed fetch to a task that runs after it (GH #199).
    pub fn release(self: *Table, holder: ?*const anyopaque, which: enum { any, blocking }) void {
        self.decideEach(holder, which == .blocking, .{ .@"continue" = .{} });
    }

    /// Any thread, as the worker whose fetches these are is terminated:
    /// every hold a blocking fetch's thread waits in fails with
    /// net::ERR_ABORTED - the load ends, as Blink's terminate_sync_load_event_
    /// ends a terminated worker's synchronous load (WorkerLink's terminate
    /// listener).
    pub fn abortBlocking(self: *Table) void {
        self.decideEach(null, true, .{ .fail = .aborted });
    }

    fn decideEach(self: *Table, holder: ?*const anyopaque, blocking_only: bool, decision: observer.Decision) void {
        while (true) {
            self.lock();
            var found: ?Paused = null;
            var it = self.paused.iterator();
            while (it.next()) |e| {
                if (holder) |h| if (e.value_ptr.holder != h) continue;
                if (blocking_only and !e.value_ptr.interception.any_thread) continue;
                found = self.takeLocked(e.key_ptr.*);
                break;
            }
            self.unlock();
            const paused = found orelse return;
            if (paused.decided) |decided| {
                defer decided.free();
                paused.interception.decide(decided.decision);
            } else paused.interception.decide(decision);
        }
    }

    /// Any thread (a detach or Fetch.disable on the devtools thread): every
    /// hold of `holder` let go as if never held - a blocking fetch's here,
    /// an event loop fetch's continue carried to its thread through `loop`.
    /// One whose task cannot be made (no memory) stays, for its fetch's end
    /// to drop.
    pub fn letGo(self: *Table, allocator: Allocator, loop: Loop, holder: *const anyopaque) void {
        self.release(holder, .blocking);
        while (true) {
            const decided = Decided.make(allocator, .{ .@"continue" = .{} }) catch return;
            const task = DecisionTask.make(self, allocator, loop) catch return decided.free();
            self.lock();
            var found = false;
            var it = self.paused.iterator();
            while (it.next()) |e| {
                if (e.value_ptr.holder != holder or e.value_ptr.deciding() or e.value_ptr.interception.any_thread) continue;
                e.value_ptr.decided = decided;
                task.job = e.key_ptr.*;
                found = true;
                break;
            }
            self.unlock();
            if (!found) {
                decided.free();
                return task.free();
            }
            loop.post(loop.context, &task.task);
        }
    }

    /// The fetches' thread, at their end (a worker's relay ending): every
    /// hold goes, undecided - their fetches end with their agent - and so
    /// does any decision on its way.
    pub fn clear(self: *Table) void {
        self.lock();
        defer self.unlock();
        var it = self.paused.valueIterator();
        while (it.next()) |paused| paused.discard();
        self.paused.clearRetainingCapacity();
        self.paused_guard.reset();
        self.response_overrides.clearRetainingCapacity();
        self.response_overrides_guard.reset();
    }

    /// Decide `id_text`'s hold for `holder` with `decision` (BORROWED;
    /// copied for an event loop fetch's task): a blocking fetch's here and
    /// now - its thread waits for it - an event loop fetch's on its own
    /// thread, through `loop`, where the hold is looked up again (the fetch
    /// may have gone meanwhile: dropped, as one waiting for its transfer
    /// is).
    pub fn decide(self: *Table, allocator: Allocator, loop: Loop, holder: *const anyopaque, id_text: []const u8, decision: observer.Decision, intercept_response: ?bool) Outcome {
        const id = parseId(id_text) orelse return fail(.invalid_params, invalid_id);
        // Made first: a hold marked deciding always has its decision and
        // its task.
        const decided = Decided.make(allocator, decision) catch return fail(.internal_error, "Out of memory");
        const task = DecisionTask.make(self, allocator, loop) catch {
            decided.free();
            return fail(.internal_error, "Out of memory");
        };
        self.lock();
        const refused: ?Outcome = refusal: {
            const entry = self.paused.getPtr(id.job) orelse break :refusal fail(.invalid_params, invalid_id);
            if (entry.holder != holder or entry.hop != id.hop or entry.deciding()) break :refusal fail(.invalid_params, invalid_id);
            // InterceptionJob::InnerContinueRequest's stage checks.
            const at_auth = entry.interception.stage == .auth;
            if (at_auth and decision != .auth) break :refusal fail(.invalid_params, "authChallengeResponse required.");
            if (!at_auth and decision == .auth) break :refusal fail(.invalid_params, "authChallengeResponse not expected.");
            // continueRequest's interceptResponse, for this request's response.
            if (intercept_response) |intercept| {
                self.response_overrides_guard.beforeInsert(&self.response_overrides);
                self.response_overrides.put(allocator, entry.interception.request_id, .{ .holder = holder, .intercept = intercept }) catch break :refusal fail(.internal_error, "Out of memory");
            }
            if (entry.interception.any_thread) {
                // The fetch's thread waits for this: decided here, its data
                // copied before decide returns.
                const paused = self.takeLocked(id.job).?;
                self.unlock();
                task.free();
                decided.free();
                paused.interception.decide(decision);
                return .ok;
            }
            entry.decided = decided;
            task.job = id.job;
            break :refusal null;
        };
        self.unlock();
        if (refused) |outcome| {
            task.free();
            decided.free();
            return outcome;
        }
        loop.post(loop.context, &task.task);
        return .ok;
    }

    /// Fetch.getResponseBody: the held response's whole body, always base64
    /// (InterceptionJob's BodyReader: "encoded_body_ = base::Base64Encode(...);
    /// cb->sendSuccess(encoded_body_, true)"), answered through `reply` - now
    /// for a blocking fetch's (its body is here), on the fetch's thread
    /// through `loop` once the body has arrived for an event loop fetch's.
    pub fn getResponseBody(self: *Table, allocator: Allocator, loop: Loop, holder: *const anyopaque, id_text: []const u8, reply: dispatch.Reply(F.getResponseBody)) void {
        const id = parseId(id_text) orelse return reply.fail(.invalid_params, invalid_id);
        self.lock();
        const entry = self.paused.getPtr(id.job) orelse {
            self.unlock();
            return reply.fail(.invalid_params, invalid_id);
        };
        if (entry.holder != holder or entry.hop != id.hop) {
            self.unlock();
            return reply.fail(.invalid_params, invalid_id);
        }
        if (!entry.response_stage_requested) {
            self.unlock();
            return reply.fail(.server_error, "Can only get response body on HeadersReceived pattern matched requests.");
        }
        if (entry.interception.stage != .response or entry.deciding()) {
            self.unlock();
            return reply.fail(.server_error, "Can only get response body on requests captured after headers received.");
        }
        const task = BodyTask.make(self, allocator, loop, id.job, reply) catch {
            self.unlock();
            return reply.fail(.internal_error, "Out of memory");
        };
        if (entry.interception.any_thread) {
            // Under the lock: the waiting fetch cannot be decided meanwhile,
            // and its body is all here (the reader is called at once).
            _ = entry.interception.readBody(task.reader());
            self.unlock();
            return;
        }
        self.unlock();
        loop.post(loop.context, &task.task);
    }
};

pub const ResponseOverride = struct {
    /// Compared only.
    holder: *const anyopaque,
    intercept: bool,
};

/// The request ended: what was kept for it goes (Browser thread).
pub fn forget(side: *BrowserSide, request_id: u64) void {
    side.interceptions.forget(request_id);
}

// ============================================================================
// The fetches' thread (a Browser's, or a worker's)
// ============================================================================

/// A task a holder's decision or body read sends to the thread its fetch
/// runs on (`Loop.post`): it runs there, or is dropped.
pub const Task = struct {
    run_fn: *const fn (task: *Task) void,
    drop_fn: *const fn (task: *Task) void,

    pub fn run(self: *Task) void {
        self.run_fn(self);
    }

    pub fn drop(self: *Task) void {
        self.drop_fn(self);
    }
};

/// Where a table's event loop fetches run: the Browser's thread for its
/// pages', a worker's for its relay's (worker_fetch_observer.zig).
pub const Loop = struct {
    context: *anyopaque,
    /// Post `task` to that thread: it runs there (Task.run), or - the loop
    /// gone - it is dropped (Task.drop), here or there.
    post: *const fn (context: *anyopaque, task: *Task) void,
    /// Keep what the table lives in while a task carries it - a worker's
    /// relay, a Browser's side - until the task has run or been dropped. A
    /// side's uninstall does not drain its tasks: it is a session message,
    /// which a pause of the Browser's thread (the CPU throttle's debt, the
    /// debugger) runs ahead of the tasks posted before it, and the server
    /// then lets go of the side (GH #199; BrowserSide's own reference
    /// count). Null: nothing to keep.
    retain: ?*const fn (context: *anyopaque) void = null,
    release: ?*const fn (context: *anyopaque) void = null,

    fn keep(self: Loop) void {
        if (self.retain) |r| r(self.context);
    }

    fn letGo(self: Loop) void {
        if (self.release) |r| r(self.context);
    }
};

/// A Browser's page fetches: its thread, through its host. A task holds
/// the side (whose table it reads) as every task posted to the Browser's
/// thread that names the side does (browser_side.zig; Blink's
/// InspectorTaskRunner: WrapRefCounted(this) on each task it posts).
fn pageLoop(side: *BrowserSide) Loop {
    return .{ .context = side, .post = postToBrowser, .retain = retainSide, .release = releaseSide };
}

fn retainSide(context: *anyopaque) void {
    const side: *BrowserSide = @ptrCast(@alignCast(context));
    _ = side.retain();
}

fn releaseSide(context: *anyopaque) void {
    const side: *BrowserSide = @ptrCast(@alignCast(context));
    side.release();
}

fn postToBrowser(context: *anyopaque, task: *Task) void {
    const side: *BrowserSide = @ptrCast(@alignCast(context));
    _ = side.host.post(task, runOnBrowser, dropOnBrowser);
}

fn runOnBrowser(context: ?*anyopaque, _: *host_bridge.Browser) void {
    const task: *Task = @ptrCast(@alignCast(context.?));
    task.run();
}

fn dropOnBrowser(context: ?*anyopaque) void {
    const task: *Task = @ptrCast(@alignCast(context.?));
    task.drop();
}

// ============================================================================
// Ids
// ============================================================================

pub const Id = struct { job: u64, hop: u32 };

/// Chrome's interception ids: "interception-job-<n>.<redirects>".
pub fn idText(id: Id, buffer: *[48]u8) []const u8 {
    return std.fmt.bufPrint(buffer, "interception-job-{d}.{d}", .{ id.job, id.hop }) catch "";
}

pub fn parseId(text: []const u8) ?Id {
    const prefix = "interception-job-";
    if (!std.mem.startsWith(u8, text, prefix)) return null;
    const rest = text[prefix.len..];
    const dot = std.mem.indexOfScalar(u8, rest, '.') orelse return null;
    const job = std.fmt.parseInt(u64, rest[0..dot], 10) catch return null;
    const hop = std.fmt.parseInt(u32, rest[dot + 1 ..], 10) catch return null;
    return .{ .job = job, .hop = hop };
}

// ============================================================================
// A page session's Fetch.enable, on its context's WorkerDoor
// ============================================================================

/// One page session's Fetch.enable (WorkerDoor.page_fetch, under the door's
/// lock; ruling cdp2-2 (A)).
pub const PageInterceptor = struct {
    /// Compared, and sent Fetch.requestPaused - from a dedicated worker's
    /// thread only with the door's lock held: the entry goes before the
    /// session can be freed (`disablePage` runs at its end, on the Browser's
    /// thread, and at its detach, on the devtools thread).
    session: *PageSession,
    /// The session's tab: the requests of its pages and of their dedicated
    /// workers are the ones it takes.
    tab: u64,
    /// The patterns' allocator (the session's, thread-safe).
    allocator: Allocator,
    /// OWNED.
    patterns: []fetch_domain.Pattern,
    /// Fetch.enable's handleAuthRequests: Fetch.authRequired is raised.
    handle_auth: bool,

    /// Whether its patterns take `url` of `resource_type` at `stage`.
    pub fn takes(self: PageInterceptor, url: []const u8, resource_type: N.ResourceType, stage: fetch_domain.PatternStage) bool {
        for (self.patterns) |pattern| {
            if (pattern.stage == stage and patternTakes(pattern, url, resource_type)) return true;
        }
        return false;
    }
};

fn findPage(door: *WorkerDoor, session: *const PageSession) ?usize {
    for (door.page_fetch.items, 0..) |e, i| if (e.session == session) return i;
    return null;
}

/// The Browser's thread: a copy of `session`'s Fetch.enable patterns and
/// handleAuthRequests (OWNED by `allocator`), or null when it has none - what
/// its tab's crash carries to the tab's new Browser (GH #420).
pub fn pageFetchCopy(side: *BrowserSide, session: *PageSession, allocator: Allocator) ?struct { patterns: []fetch_domain.Pattern, handle_auth: bool } {
    const door = side.worker_door orelse return null;
    door.lock();
    defer door.unlock();
    const i = findPage(door, session) orelse return null;
    const entry = door.page_fetch.items[i];
    const copy = allocator.alloc(fetch_domain.Pattern, entry.patterns.len) catch return null;
    var made: usize = 0;
    for (entry.patterns, copy) |p, *out| {
        out.* = .{ .url_pattern = allocator.dupe(u8, p.url_pattern) catch {
            fetch_domain.freePatterns(allocator, copy[0..made]);
            return null;
        }, .resource_type = p.resource_type, .stage = p.stage };
        made += 1;
    }
    return .{ .patterns = copy, .handle_auth = entry.handle_auth };
}

/// The Browser's thread: `session`'s Fetch.enable - its patterns (taken,
/// OWNED by the session's allocator) replace any it had; a new entry goes
/// last (the chain's order is the order the sessions enabled Fetch). A side
/// with no door (a test's) holds nothing.
pub fn enablePage(side: *BrowserSide, session: *PageSession, patterns: []fetch_domain.Pattern, handle_auth: bool) void {
    var old: ?[]fetch_domain.Pattern = null;
    defer if (old) |o| fetch_domain.freePatterns(session.allocator, o);
    const door = side.worker_door orelse {
        old = patterns;
        return;
    };
    door.lock();
    defer door.unlock();
    if (findPage(door, session)) |i| {
        old = door.page_fetch.items[i].patterns;
        door.page_fetch.items[i].patterns = patterns;
        door.page_fetch.items[i].handle_auth = handle_auth;
        return;
    }
    door.page_fetch.append(door.allocator, .{ .session = session, .tab = session.tab, .allocator = session.allocator, .patterns = patterns, .handle_auth = handle_auth }) catch {
        // No memory: none held for it.
        old = patterns;
        return;
    };
    _ = door.page_fetch_count.fetchAdd(1, .release);
}

/// Any thread: `session`'s entry goes - its Fetch.disable or its end on the
/// Browser's thread, its detach on the devtools thread, whichever comes
/// first - and then whatever it holds in its tab's dedicated workers is let
/// go (`letGoWorkerHolds`): removed first, under the door's lock, so no
/// worker holds a request for it after (a hold is put with that lock held).
/// Its page holds are its BrowserSide's (`release`).
pub fn disablePage(side: *BrowserSide, session: *PageSession) void {
    const door = side.worker_door orelse return;
    var gone: ?PageInterceptor = null;
    door.lock();
    if (findPage(door, session)) |i| {
        gone = door.page_fetch.orderedRemove(i);
        _ = door.page_fetch_count.fetchSub(1, .release);
    }
    door.unlock();
    if (gone) |e| fetch_domain.freePatterns(e.allocator, e.patterns);
    letGoWorkerHolds(side, session);
}

/// Any thread: every hold `session` has in its tab's dedicated workers, let
/// go as if never held (Table.letGo: a blocking fetch's here - its worker's
/// thread waits in it - an event loop fetch's continue carried to the
/// worker's thread).
pub fn letGoWorkerHolds(side: *BrowserSide, session: *PageSession) void {
    const door = side.worker_door orelse return;
    const relays = door.tabRelays(session.tab) catch {
        // No memory for the list: let go with the door's lock held (the
        // lock order is the door's, then a table's).
        door.lock();
        defer door.unlock();
        for (door.relays.items) |relay| {
            if (relay.tab == session.tab) relay.holds.table.letGo(relay.allocator, worker_fetch_observer.loopOf(relay), session);
        }
        return;
    };
    defer door.freeTabRelays(relays);
    for (relays) |relay| relay.holds.table.letGo(relay.allocator, worker_fetch_observer.loopOf(relay), session);
}

// ============================================================================
// The browser sessions' Fetch.enable (lane cdp2 F3c2c, queue 202)
// ============================================================================

/// The browser sessions' Fetch.enable, one list for the server ([ruling
/// cdp2-9]): what a worker's thread reads as it holds a request, in every
/// browser context. Chrome asks a target's FetchHandlers and then every
/// browser session's as each URLLoaderFactory is MADE - a frame's, a
/// dedicated, shared or service worker's (content/browser/devtools/
/// devtools_instrumentation.cc WillCreateURLLoaderFactoryParams::Run,
/// Chromium 157.0.8103.78, BSD-3: the design, not the code) - so a browser
/// session takes the requests of the workers made while it is enabled, after
/// their own targets' sessions (raw-CDP probes tmp/probes/cdp2/probe9*.mjs).
/// Here an entry reaches a relay when the entry's `serial` is below the clock
/// the relay noted as it opened (WorkerRelay.fetch_clock), both read under
/// this lock: an enable after a worker started does not reach it, and one
/// that went (Fetch.disable) never comes back for it.
///
/// It also holds what the server's every thread names things by: the
/// interception job counter (one for the server, as Chrome's is one for the
/// browser process) and the token source a worker's thread makes its target
/// id from as it opens (`freshToken`). Refcounted: the server and each
/// context's WorkerDoor hold it.
pub const BrowserFetch = struct {
    /// Thread-safe.
    allocator: Allocator,
    refs: std.atomic.Value(u32) = .init(1),
    /// The high half of every token the server makes (ids.fresh).
    token_high: u64,
    token_counter: std.atomic.Value(u64) = .init(1),
    /// The next interception job: one counter for the server ([ruling
    /// cdp2-9] Q4), so a browser session that spans browser contexts never
    /// sees two holds with one id.
    next_job: std.atomic.Value(u64) = .init(1),
    /// How many entries there are, read without the lock: a worker's fetch
    /// takes no lock while no browser session has Fetch enabled.
    count: std.atomic.Value(u32) = .init(0),
    /// Protects every field below.
    ///
    /// Lock order: a WorkerDoor's mutex, then this one, then a Table's (a
    /// relay's holds). A hold for a browser session is put in its relay's
    /// table with this lock held, so the removal of the session's entry
    /// (under this lock) and then a letGo of its holds miss none. Nothing
    /// takes a door's mutex with this one held, nor this one with a table's.
    mutex: std.Io.Mutex = .init,
    /// The entries, in the order their sessions enabled Fetch (Chrome's
    /// browser handlers are asked in its list's order).
    entries: std.ArrayListUnmanaged(BrowserInterceptor) = .empty,
    /// The clock: an enable takes the tick it reads and moves it on; a relay
    /// notes it as it opens.
    clock: u64 = 1,

    pub fn create(allocator: Allocator, token_high: u64) Allocator.Error!*BrowserFetch {
        const self = try allocator.create(BrowserFetch);
        self.* = .{ .allocator = allocator, .token_high = token_high };
        return self;
    }

    pub fn retain(self: *BrowserFetch) *BrowserFetch {
        _ = self.refs.fetchAdd(1, .monotonic);
        return self;
    }

    pub fn release(self: *BrowserFetch) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        // Every browser session's entry went at its end (`disableBrowser`):
        // none is left; what is (a session that never ended) goes here.
        for (self.entries.items) |*e| e.deinit();
        self.entries.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    pub fn lock(self: *BrowserFetch) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
    }

    pub fn unlock(self: *BrowserFetch) void {
        std.Io.Threaded.mutexUnlock(&self.mutex);
    }

    /// A token no other the server made has (any thread).
    pub fn freshToken(self: *BrowserFetch) ids.Token {
        return ids.fresh(self.token_high, self.token_counter.fetchAdd(1, .monotonic));
    }

    /// The clock now (locked by the caller): what a relay notes as it opens.
    pub fn clockLocked(self: *const BrowserFetch) u64 {
        return self.clock;
    }

    fn find(self: *BrowserFetch, session: *const anyopaque) ?usize {
        for (self.entries.items, 0..) |e, i| if (e.session == session) return i;
        return null;
    }
};

/// One browser session's Fetch.enable (BrowserFetch.entries).
pub const BrowserInterceptor = struct {
    /// The browser session (targets.Session): compared, never dereferenced
    /// off the devtools thread.
    session: *const anyopaque,
    /// Its link, RETAINED: a worker's thread sends it Fetch.requestPaused
    /// (SessionLink.send is thread-safe; an ended link drops what it gets).
    link: *outbound.SessionLink,
    /// The patterns' allocator (the server's, thread-safe).
    allocator: Allocator,
    /// OWNED.
    patterns: []fetch_domain.Pattern,
    handle_auth: bool,
    /// The clock's tick at its enable: it reaches the relays opened after it.
    serial: u64,
    /// The jobs a worker's end took from it while they were held ([ruling
    /// cdp2-9] Q2): Chrome answers a later decision on such a job ok - its
    /// job outlives the worker it was made for (probe9d: continueRequest
    /// after Target.closeTarget). A ring of `aborted_capacity`: when it is
    /// full the oldest goes, and a decision on that one is "Invalid
    /// InterceptionId.", as for any unknown id.
    aborted: [aborted_capacity]u64 = @splat(0),
    aborted_len: usize = 0,
    aborted_next: usize = 0,

    /// Whether its patterns take `url` of `resource_type` at `stage`.
    pub fn takes(self: *const BrowserInterceptor, url: []const u8, resource_type: N.ResourceType, stage: fetch_domain.PatternStage) bool {
        for (self.patterns) |pattern| {
            if (pattern.stage == stage and patternTakes(pattern, url, resource_type)) return true;
        }
        return false;
    }

    /// Whether it reaches a relay that noted `fetch_clock` as it opened.
    pub fn reaches(self: *const BrowserInterceptor, fetch_clock: u64) bool {
        return self.serial < fetch_clock;
    }

    /// Note `job`, which a worker's end took from it (locked by the caller).
    pub fn noteAborted(self: *BrowserInterceptor, job: u64) void {
        for (self.aborted[0..self.aborted_len]) |j| if (j == job) return;
        self.aborted[self.aborted_next] = job;
        self.aborted_next = (self.aborted_next + 1) % aborted_capacity;
        if (self.aborted_len < aborted_capacity) self.aborted_len += 1;
    }

    /// Take `job` from the ring if it is there (locked by the caller).
    fn takeAborted(self: *BrowserInterceptor, job: u64) bool {
        for (self.aborted[0..self.aborted_len], 0..) |j, i| {
            if (j != job) continue;
            // The slot keeps its place in the ring; it no longer matches.
            self.aborted[i] = 0;
            return true;
        }
        return false;
    }

    /// Send event `E` to the session, from any thread.
    pub fn emit(self: *const BrowserInterceptor, comptime E: type, params: E.Params) void {
        const message = json_rpc.encodeEvent(self.link.allocator, E, params, self.link.sessionId()) catch return;
        self.link.send(message);
    }

    fn deinit(self: *BrowserInterceptor) void {
        fetch_domain.freePatterns(self.allocator, self.patterns);
        self.link.release();
    }
};

/// How many jobs a browser session's entry remembers a worker's end took
/// from it ([ruling cdp2-9] Q2): a client decides the requests it was told of
/// within a few, so 64 lets the decisions of a burst cut off by a close still
/// answer ok.
pub const aborted_capacity = 64;

/// The devtools thread: `session`'s Fetch.enable on the browser target - its
/// patterns (taken, OWNED by `allocator`) replace any it had, keeping its
/// serial (Chrome keeps the interceptor and swaps its patterns); a new entry
/// takes the clock's tick and goes last. `link` is retained by a new entry.
pub fn enableBrowser(fetch_list: *BrowserFetch, session: *const anyopaque, link: *outbound.SessionLink, allocator: Allocator, patterns: []fetch_domain.Pattern, handle_auth: bool) void {
    var old: ?[]fetch_domain.Pattern = null;
    defer if (old) |o| fetch_domain.freePatterns(allocator, o);
    fetch_list.lock();
    defer fetch_list.unlock();
    if (fetch_list.find(session)) |i| {
        const e = &fetch_list.entries.items[i];
        old = e.patterns;
        e.patterns = patterns;
        e.handle_auth = handle_auth;
        return;
    }
    fetch_list.entries.append(fetch_list.allocator, .{
        .session = session,
        .link = link.retain(),
        .allocator = allocator,
        .patterns = patterns,
        .handle_auth = handle_auth,
        .serial = fetch_list.clock,
    }) catch {
        link.release();
        // No memory: nothing is held for it.
        old = patterns;
        return;
    };
    fetch_list.clock += 1;
    _ = fetch_list.count.fetchAdd(1, .release);
}

/// Whether `session` has Fetch enabled on the browser target (any thread).
pub fn browserEnabled(fetch_list: *BrowserFetch, session: *const anyopaque) bool {
    fetch_list.lock();
    defer fetch_list.unlock();
    return fetch_list.find(session) != null;
}

/// The devtools thread: `session`'s Fetch.disable on the browser target, or
/// its end: its entry goes first, under the list's lock, so no worker or page
/// holds a request for it after; then every hold it has in `doors`' relays
/// and in `sides`' page tables is let go as if never held (Table.letGo; the
/// lesson architecture-a-hold-is-put-under-the-lock-that-removes-its-holder-
/// and-let-go-after-the-removal). A page's event loop fetch goes on on its
/// Browser's thread (pageLoop: its task holds the side).
pub fn disableBrowser(fetch_list: *BrowserFetch, doors: []const *WorkerDoor, sides: []const *BrowserSide, session: *const anyopaque) void {
    var gone: ?BrowserInterceptor = null;
    fetch_list.lock();
    if (fetch_list.find(session)) |i| {
        gone = fetch_list.entries.orderedRemove(i);
        _ = fetch_list.count.fetchSub(1, .release);
    }
    fetch_list.unlock();
    if (gone) |*e| e.deinit();
    for (doors) |door| {
        const relays = door.allRelays() catch {
            // No memory for the list: let go with the door's lock held (the
            // door's, then a table's: the lock order).
            door.lock();
            defer door.unlock();
            for (door.relays.items) |relay| relay.holds.table.letGo(relay.allocator, worker_fetch_observer.loopOf(relay), session);
            continue;
        };
        defer door.freeTabRelays(relays);
        for (relays) |relay| relay.holds.table.letGo(relay.allocator, worker_fetch_observer.loopOf(relay), session);
    }
    for (sides) |side| side.interceptions.letGo(side.allocator, pageLoop(side), session);
}

/// The side of `sides` whose page table holds `job` now; null when none does
/// (the devtools thread: the server's contexts hold the sides).
fn sideHolding(sides: []const *BrowserSide, job: u64) ?*BrowserSide {
    for (sides) |side| if (side.interceptions.holdsJob(job)) return side;
    return null;
}

/// The relay of `doors` whose table holds `job` now, retained; null when none
/// does.
fn relayHolding(doors: []const *WorkerDoor, job: u64) ?*worker_relay.WorkerRelay {
    for (doors) |door| {
        door.lock();
        defer door.unlock();
        for (door.relays.items) |relay| {
            if (relay.holds.table.holdsJob(job)) return relay.retain();
        }
    }
    return null;
}

/// The devtools thread: decide a browser session's hold `id_text` (Table.
/// decide on the relay that holds it, in any of `doors`, or the page table of
/// any of `sides`: an event loop fetch's decision goes to its Browser's
/// thread). A job a worker's end took from it answers ok, as Chrome's (Q2).
pub fn decideBrowser(fetch_list: *BrowserFetch, doors: []const *WorkerDoor, sides: []const *BrowserSide, session: *const anyopaque, id_text: []const u8, decision: observer.Decision, intercept_response: ?bool) Outcome {
    {
        fetch_list.lock();
        defer fetch_list.unlock();
        const i = fetch_list.find(session) orelse return fail(.server_error, not_enabled);
        if (parseId(id_text)) |id| if (fetch_list.entries.items[i].takeAborted(id.job)) return .ok;
    }
    const id = parseId(id_text) orelse return fail(.invalid_params, invalid_id);
    const relay = relayHolding(doors, id.job) orelse {
        const side = sideHolding(sides, id.job) orelse return fail(.invalid_params, invalid_id);
        return side.interceptions.decide(side.allocator, pageLoop(side), session, id_text, decision, intercept_response);
    };
    defer relay.release();
    return relay.holds.table.decide(relay.allocator, worker_fetch_observer.loopOf(relay), session, id_text, decision, intercept_response);
}

/// The devtools thread: Fetch.getResponseBody on a browser session's hold.
pub fn browserResponseBody(fetch_list: *BrowserFetch, doors: []const *WorkerDoor, sides: []const *BrowserSide, session: *const anyopaque, id_text: []const u8, reply: dispatch.Reply(F.getResponseBody)) void {
    if (!browserEnabled(fetch_list, session)) return reply.fail(.server_error, not_enabled);
    const id = parseId(id_text) orelse return reply.fail(.invalid_params, invalid_id);
    const relay = relayHolding(doors, id.job) orelse {
        const side = sideHolding(sides, id.job) orelse return reply.fail(.invalid_params, invalid_id);
        return side.interceptions.getResponseBody(side.allocator, pageLoop(side), session, id_text, reply);
    };
    defer relay.release();
    relay.holds.table.getResponseBody(relay.allocator, worker_fetch_observer.loopOf(relay), session, id_text, reply);
}

// ============================================================================
// Holding (the Browser thread: the observer's calls)
// ============================================================================

/// Whether `pattern` takes `url` (without its fragment) of `resource_type`.
pub fn patternTakes(pattern: fetch_domain.Pattern, url: []const u8, resource_type: N.ResourceType) bool {
    if (pattern.resource_type) |t| if (interceptedAs(t) != interceptedAs(resource_type)) return false;
    return wildcardMatch(pattern.url_pattern, url);
}

/// The type Chrome's interceptor knows a request by: blink's loader does not
/// tell a fetch(), an XMLHttpRequest and an EventSource apart - all kXhr,
/// paused as "XHR" - and a pattern's "XHR", "Fetch" or "EventSource" stands
/// for kXhr (content/browser/devtools/protocol/network_handler.cc, the
/// pattern's resource type to its blink types, "Map several fetch-like CDP
/// resource types to the underlying kXhr", crbug.com/40256663; Chromium
/// 461c62b66d, BSD-3, reproduced, not copied). Chrome for Testing 157
/// (tmp/probes/cdp3/probe12.mjs -> result-probe12-chrome-1.txt): a pattern of
/// any of the three takes a fetch(), an XHR and an EventSource, each paused
/// "XHR"; their Network types stay Fetch, XHR and EventSource ([ruling
/// cdp3-8]).
pub fn interceptedAs(t: N.ResourceType) N.ResourceType {
    return switch (t) {
        .Fetch, .EventSource => .XHR,
        else => t,
    };
}

/// Chrome matches the URL without its fragment
/// (NetworkHandler::ExtractFragment before base::MatchPattern).
pub fn matchedUrl(request: *const InternalRequest) []const u8 {
    const url = request.currentUrl();
    return if (std.mem.indexOfScalar(u8, url, '#')) |at| url[0..at] else url;
}

/// Who holds a page's request, in the order Chrome asks them (devtools_
/// instrumentation.cc WillCreateURLLoaderFactoryParams::Run: the target's
/// own handlers, then every browser-level agent host's - "browser proxies
/// end up nearest the network"): its tab's page sessions with Fetch enabled,
/// then the browser sessions whose Fetch was enabled before the request's
/// factory was made (`BrowserInterceptor.reaches` its RequestInfo.
/// fetch_clock; GH #87 F3c2d, probe10 F1-F7). Each pointer is valid only
/// under its list's lock.
const PageHolder = union(enum) {
    page: *const PageInterceptor,
    browser: *BrowserInterceptor,

    fn ptr(self: PageHolder) *const anyopaque {
        return switch (self) {
            .page => |e| e.session,
            .browser => |e| e.session,
        };
    }

    fn takes(self: PageHolder, url: []const u8, resource_type: N.ResourceType, stage: fetch_domain.PatternStage) bool {
        return switch (self) {
            .page => |e| e.takes(url, resource_type, stage),
            .browser => |e| e.takes(url, resource_type, stage),
        };
    }

    fn handlesAuth(self: PageHolder) bool {
        return switch (self) {
            .page => |e| e.handle_auth,
            .browser => |e| e.handle_auth,
        };
    }
};

/// The request's job for `holder` (assigned at its first hold, from the
/// server's one counter: ruling cdp2-2 (C), [ruling cdp2-9] Q4) and hop: a
/// browser session's own - each interceptor in a chain has its own job, as
/// Chrome's (probe10 F5: the page's job-9, then the browser's job-10) - else
/// the one its tab's page sessions share.
fn jobOf(side: *BrowserSide, door: *WorkerDoor, request: *const InternalRequest, holder: PageHolder) ?Id {
    const info = fetch_observer.requestInfo(side, request.request_id) orelse return null;
    const counter = &door.browser_fetch.next_job;
    switch (holder) {
        .browser => |b| {
            if (info.browser_job == 0 or info.browser_holder != b.session) {
                info.browser_job = counter.fetchAdd(1, .monotonic);
                info.browser_holder = b.session;
            }
            return .{ .job = info.browser_job, .hop = info.hop };
        },
        .page => {
            if (info.job == 0) info.job = counter.fetchAdd(1, .monotonic);
            return .{ .job = info.job, .hop = info.hop };
        },
    }
}

/// The resourceType a page's held request pauses with, its patterns match
/// and its authRequired names: Chrome's interceptor reports the request's
/// blink::mojom::ResourceType, and a fetch() or an EventSource is kXhr -
/// "XHR" where its Network events say "Fetch" or "EventSource" (probe9 step
/// 9, probe10 F5, probe12; `interceptedAs`; worker_fetch_observer's
/// interceptionTypeOf, the same rule).
fn interceptionTypeOf(request: *const InternalRequest) N.ResourceType {
    return interceptedAs(fetch_observer.resourceTypeOf(request));
}

/// The door whose page or browser sessions may hold `side`'s requests now:
/// none while no session has Fetch enabled on a page of the context or on
/// the browser target - read without a lock, so a fetch then takes no lock
/// at all (and none with no DevTools: no observer asks).
fn interceptingDoor(side: *BrowserSide) ?*WorkerDoor {
    const door = side.worker_door orelse return null;
    if (door.page_fetch_count.load(.acquire) == 0 and door.browser_fetch.count.load(.acquire) == 0) return null;
    return door;
}

/// The browser sessions' clock now, as a factory made now notes it (a
/// navigation's as it starts, a document's at its commit): 0 - which no
/// entry reaches - when no browser session has Fetch enabled, as any entry
/// enabled later takes a later tick. The Browser's thread.
pub fn clockNow(side: *BrowserSide) u64 {
    const door = side.worker_door orelse return 0;
    const fetch_list = door.browser_fetch;
    if (fetch_list.count.load(.acquire) == 0) return 0;
    fetch_list.lock();
    defer fetch_list.unlock();
    return fetch_list.clockLocked();
}

/// A session on tab `tab` enabled or disabled Fetch (its Fetch.enable,
/// Fetch.disable, or its end with Fetch enabled): the factories of every
/// frame of the tab and of its dedicated workers are made again, so the
/// browser sessions enabled by now reach them (render_frame_devtools_agent_
/// host.cc UpdateResourceLoaderFactories, which FetchHandler calls: each
/// RenderFrameHost of the page, UpdateSubresourceLoaderFactories, and its
/// DedicatedWorkerHostsForDocument; Chromium 461c62b66d, BSD-3, reproduced,
/// not copied; probe10 F4, probe11 D2 and D5). A shared or service worker's
/// are not (probe9c row 7). The Browser's thread; the door's lock, then the
/// browser list's (the lock order), for the relays' fetch_clock.
pub fn remakeFactories(side: *BrowserSide, tab: u64) void {
    const door = side.worker_door orelse return;
    const browser = side.browser orelse return;
    door.lock();
    defer door.unlock();
    const fetch_list = door.browser_fetch;
    fetch_list.lock();
    defer fetch_list.unlock();
    const clock = fetch_list.clockLocked();
    if (@import("dom").browser_state.existingNavigablesIn(browser.scope)) |navigables| {
        for (navigables.contexts()) |bc| {
            if (bc.is_closed or bc.getTop().id != tab) continue;
            fetch_observer.noteFactories(side, bc.id, clock);
        }
    }
    for (door.relays.items) |relay| {
        if (relay.kind == .dedicated and relay.tab == tab) relay.fetch_clock = clock;
    }
}

/// A hold just put: its holder and id (a page session's: its event goes
/// after the locks; a browser session's went under them).
const Held = struct { session: ?*PageSession, id: Id };

/// Hold a page's request for the first holder Chrome would ask that takes
/// it - at the request stage (`answer` and `challenge` null) the
/// `interception.chain`-th whose request patterns take it (the ones before
/// let it go already); at the response stage (`answer`) the one
/// continueRequest's interceptResponse named, else the first whose response
/// patterns take it; at the auth stage (`challenge`) the first handling
/// auth whose patterns take it at either stage (Chrome raises authRequired
/// for a job its interceptor made). Locks: the door's (its page sessions),
/// then the browser sessions' list, then the table - the hold is put with
/// both lists locked, so a removal of its holder followed by a letGo of its
/// holds finds it, and a browser session's Fetch event goes with them held
/// (its entry is valid only then).
fn holdPage(side: *BrowserSide, request: *const InternalRequest, network_request: ?*const fetch.network.NetworkRequest, interception: observer.Interception, answer: ?observer.NetworkAnswer, challenge: ?*const observer.AuthChallenge) bool {
    const door = interceptingDoor(side) orelse return false;
    const who = fetch_observer.attributed(side, request) orelse return false;
    const fetch_clock: u64 = if (fetch_observer.requestInfo(side, request.request_id)) |info| info.fetch_clock else 0;
    const resource_type = interceptionTypeOf(request);
    const url = matchedUrl(request);
    const override = if (answer != null) side.interceptions.takeResponseOverride(request.request_id) else null;
    const Pick = struct {
        url: []const u8,
        resource_type: N.ResourceType,
        stage: enum { request, response, auth },
        skip: u32,
        override: ?ResponseOverride,
        found: ?PageHolder = null,

        fn visit(self: *@This(), candidate: PageHolder) bool {
            switch (self.stage) {
                .auth => {
                    if (!candidate.handlesAuth()) return false;
                    if (!candidate.takes(self.url, self.resource_type, .request) and !candidate.takes(self.url, self.resource_type, .response)) return false;
                },
                .response => {
                    if (self.override) |o| if (o.holder == candidate.ptr()) {
                        if (!o.intercept) return false;
                        self.found = candidate;
                        return true;
                    };
                    if (!candidate.takes(self.url, self.resource_type, .response)) return false;
                },
                .request => {
                    if (!candidate.takes(self.url, self.resource_type, .request)) return false;
                    if (self.skip > 0) {
                        self.skip -= 1;
                        return false;
                    }
                },
            }
            self.found = candidate;
            return true;
        }
    };
    var pick: Pick = .{
        .url = url,
        .resource_type = resource_type,
        .stage = if (challenge != null) .auth else if (answer != null) .response else .request,
        .skip = interception.chain,
        .override = override,
    };
    const held: Held = blk: {
        door.lock();
        defer door.unlock();
        const fetch_list = door.browser_fetch;
        fetch_list.lock();
        defer fetch_list.unlock();
        for (door.page_fetch.items) |*e| {
            if (e.tab != who.tab) continue;
            if (pick.visit(.{ .page = e })) break;
        } else for (fetch_list.entries.items) |*e| {
            if (!e.reaches(fetch_clock)) continue;
            if (pick.visit(.{ .browser = e })) break;
        }
        const holder = pick.found orelse return false;
        const id = jobOf(side, door, request, holder) orelse return false;
        if (!side.interceptions.put(side.allocator, id.job, .{
            .interception = interception,
            .holder = holder.ptr(),
            .hop = id.hop,
            .response_stage_requested = switch (pick.stage) {
                .request => holder.takes(url, resource_type, .response),
                .response => true,
                .auth => false,
            },
        })) return false;
        switch (holder) {
            .page => |e| break :blk .{ .session = e.session, .id = id },
            .browser => |e| {
                if (challenge) |c| emitAuthRequired(side, .{ .browser = e }, who, request, c, id) else emitBrowserPaused(side, e, who, request, network_request.?, id, answer);
                break :blk .{ .session = null, .id = id };
            },
        }
    };
    const session = held.session orelse return true;
    if (challenge) |c| emitAuthRequired(side, .{ .page = session }, who, request, c, held.id) else emitPaused(side, session, who, request, network_request.?, held.id, answer);
    return true;
}

pub fn interceptRequest(context: *anyopaque, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest, interception: observer.Interception) bool {
    const side = fetch_observer.sideOf(context) orelse return false;
    return holdPage(side, request, network_request, interception, null, null);
}

pub fn interceptResponse(context: *anyopaque, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest, answer: observer.NetworkAnswer, interception: observer.Interception) bool {
    const side = fetch_observer.sideOf(context) orelse return false;
    return holdPage(side, request, network_request, interception, answer, null);
}

pub fn interceptAuth(context: *anyopaque, request: *const InternalRequest, challenge: *const observer.AuthChallenge, interception: observer.Interception) bool {
    const side = fetch_observer.sideOf(context) orelse return false;
    return holdPage(side, request, null, interception, null, challenge);
}

/// Fetch.authRequired to the holder of an auth-stage hold.
fn emitAuthRequired(side: *BrowserSide, to: union(enum) { page: *PageSession, browser: *const BrowserInterceptor }, who: fetch_observer.Attribution, request: *const InternalRequest, challenge: *const observer.AuthChallenge, id: Id) void {
    var arena_state = std.heap.ArenaAllocator.init(side.allocator);
    defer arena_state.deinit();
    const n_request = fetch_observer.requestOf(arena_state.allocator(), request, 0) catch return;
    var id_buffer: [48]u8 = undefined;
    var frame_buffer: [32]u8 = ids.frameId(side.token, who.frame).text;
    const params: F.authRequired.Params = .{
        .requestId = idText(id, &id_buffer),
        .request = n_request,
        .frameId = &frame_buffer,
        .resourceType = interceptionTypeOf(request),
        .authChallenge = .{
            .source = switch (challenge.source) {
                .server => .Server,
                .proxy => .Proxy,
            },
            .origin = challenge.origin,
            .scheme = challenge.scheme,
            .realm = challenge.realm,
        },
    };
    switch (to) {
        .page => |session| session.emit(F.authRequired, params),
        .browser => |e| e.emit(F.authRequired, params),
    }
}

/// Fetch.requestPaused to a browser session holding a page's request: the
/// page's frame, and its Network requestId as networkId when a session of
/// its tab has Network enabled (Chrome's interceptor reports the request's
/// devtools id, which a frame gets from its Network handler: probe10 F3/F7
/// "none" on tabs with no Network, F2/F5 an id).
fn emitBrowserPaused(side: *BrowserSide, entry: *const BrowserInterceptor, who: fetch_observer.Attribution, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest, id: Id, answer: ?observer.NetworkAnswer) void {
    var arena_state = std.heap.ArenaAllocator.init(side.allocator);
    defer arena_state.deinit();
    var id_buffer: [48]u8 = undefined;
    var network_buffer: [48]u8 = undefined;
    var frame_buffer: [32]u8 = ids.frameId(side.token, who.frame).text;
    const params = pausedParams(arena_state.allocator(), request, network_request, answer, .{
        .request_id = idText(id, &id_buffer),
        .frame_id = &frame_buffer,
        .resource_type = interceptionTypeOf(request),
        .network_id = if (fetch_observer.networkWatched(side, who.tab)) fetch_observer.requestIdTextFor(side.token, request.request_id, &network_buffer) else null,
    }) catch return;
    entry.emit(F.requestPaused, params);
}

/// Fetch.requestPaused (request stage: `answer` null; response stage: its
/// status, text and headers, or its error).
fn emitPaused(side: *BrowserSide, holder: *PageSession, who: fetch_observer.Attribution, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest, id: Id, answer: ?observer.NetworkAnswer) void {
    var arena_state = std.heap.ArenaAllocator.init(side.allocator);
    defer arena_state.deinit();
    var id_buffer: [48]u8 = undefined;
    var network_buffer: [48]u8 = undefined;
    var frame_buffer: [32]u8 = ids.frameId(side.token, who.frame).text;
    const params = pausedParams(arena_state.allocator(), request, network_request, answer, .{
        .request_id = idText(id, &id_buffer),
        .frame_id = &frame_buffer,
        .resource_type = interceptionTypeOf(request),
        .network_id = fetch_observer.requestIdText(holder, request.request_id, &network_buffer),
    }) catch return;
    holder.emit(F.requestPaused, params);
}

/// What names a held request in its Fetch.requestPaused, by holder kind.
pub const PausedNames = struct {
    request_id: []const u8,
    frame_id: []const u8,
    resource_type: N.ResourceType,
    /// Null: none (a browser session's hold of a page's request whose tab
    /// has no Network enabled).
    network_id: ?[]const u8,
};

/// Fetch.requestPaused's params (request stage: `answer` null; response
/// stage: its status, text and headers, or its error), in `arena`.
pub fn pausedParams(arena: Allocator, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest, answer: ?observer.NetworkAnswer, names: PausedNames) Allocator.Error!F.requestPaused.Params {
    var n_request = try fetch_observer.requestOf(arena, request, 0);
    // What a holder before this one changed (chained sessions) is the
    // request this one sees.
    const sent_url = network_request.url;
    const hash = std.mem.indexOfScalar(u8, sent_url, '#');
    n_request.url = if (hash) |at| sent_url[0..at] else sent_url;
    n_request.method = network_request.method;
    var params: F.requestPaused.Params = .{
        .requestId = names.request_id,
        .request = n_request,
        .frameId = names.frame_id,
        .resourceType = names.resource_type,
        .networkId = names.network_id,
    };
    if (answer) |a| switch (a) {
        .response => |response| {
            params.responseStatusCode = response.status;
            params.responseStatusText = if (response.status_message.len > 0) response.status_message else reasonPhrase(response.status);
            const entries = try arena.alloc(F.HeaderEntry, response.headers.len);
            for (response.headers, 0..) |h, i| entries[i] = .{ .name = h.name, .value = h.value };
            params.responseHeaders = entries;
        },
        .failed => |err| params.responseErrorReason = errorReasonOf(err),
    };
    return params;
}

pub fn interceptionDropped(context: *anyopaque, request_id: u64) void {
    const side = fetch_observer.sideOf(context) orelse return;
    side.interceptions.dropRequest(request_id);
}

/// A Browser's page holds of `holder` (any: null) that `which` admits, let
/// go as if never held (Table.release): .any on the Browser thread
/// (Fetch.disable, a session's end), .blocking on the devtools thread (a
/// detach or a stop while the Browser thread waits in a blocking fetch).
pub fn release(side: *BrowserSide, holder: ?*PageSession, which: enum { any, blocking }) void {
    side.interceptions.release(holder, switch (which) {
        .any => .any,
        .blocking => .blocking,
    });
}

// ============================================================================
// Deciding (the devtools thread: server.zig hands these commands here)
// ============================================================================

const invalid_id = "Invalid InterceptionId.";

/// The Fetch commands the devtools thread answers on a page's session
/// (Chrome's browser-side FetchHandler): never queued behind the page,
/// which a synchronous fetch may hold. A shared or service worker's
/// session has every Fetch command answered there (domains/fetch.zig
/// WorkerHandlers).
pub fn isDevtoolsThreadCommand(method: []const u8) bool {
    const names = [_][]const u8{
        F.continueRequest.method,  F.fulfillRequest.method,   F.failRequest.method,
        F.continueResponse.method, F.continueWithAuth.method, F.getResponseBody.method,
    };
    for (names) |n| if (std.mem.eql(u8, n, method)) return true;
    return false;
}

/// What deciding found.
pub const Outcome = union(enum) {
    ok,
    /// The command's error: its code and Chrome's message.
    failed: struct { code: dispatch.Code, message: []const u8 },
};

pub fn fail(code: dispatch.Code, message: []const u8) Outcome {
    return .{ .failed = .{ .code = code, .message = message } };
}

pub const not_enabled = "Fetch domain is not enabled";

/// Decide a page's hold `id_text` for `holder` with `decision` (BORROWED;
/// copied for an event loop fetch's task): Table.decide on the Browser's
/// table, its event loop fetches decided on the Browser thread.
pub fn decide(side: *BrowserSide, holder: *PageSession, id_text: []const u8, decision: observer.Decision, intercept_response: ?bool) Outcome {
    if (!holder.fetch_enabled.load(.acquire)) return fail(.server_error, not_enabled);
    const id = parseId(id_text) orelse return fail(.invalid_params, invalid_id);
    if (side.interceptions.holdsJob(id.job)) return side.interceptions.decide(side.allocator, pageLoop(side), holder, id_text, decision, intercept_response);
    // Not a page's: a job of one of its tab's dedicated workers, decided on
    // that worker's table (ruling cdp2-2 (D)). Ids are unique in the
    // context, so at most one table has it; one that went meanwhile answers
    // as an unknown id does.
    const relay = workerHolding(side, holder.tab, id.job) orelse return fail(.invalid_params, invalid_id);
    defer relay.release();
    return relay.holds.table.decide(relay.allocator, worker_fetch_observer.loopOf(relay), holder, id_text, decision, intercept_response);
}

/// The dedicated worker of `tab` whose table holds `job` now, retained for
/// the caller; null when none does.
fn workerHolding(side: *BrowserSide, tab: u64, job: u64) ?*worker_relay.WorkerRelay {
    const door = side.worker_door orelse return null;
    door.lock();
    defer door.unlock();
    for (door.relays.items) |relay| {
        if (relay.tab != tab) continue;
        if (relay.holds.table.holdsJob(job)) return relay.retain();
    }
    return null;
}

/// An event loop fetch's decision carried to the fetch's thread: the job
/// whose hold carries it (Paused.decided).
const DecisionTask = struct {
    task: Task = .{ .run_fn = run, .drop_fn = drop },
    table: *Table,
    allocator: Allocator,
    loop: Loop,
    /// Set as the hold gets its decision.
    job: u64 = 0,

    /// The task, `loop`'s owner kept until it is freed.
    fn make(table: *Table, allocator: Allocator, loop: Loop) Allocator.Error!*DecisionTask {
        const self = try allocator.create(DecisionTask);
        self.* = .{ .table = table, .allocator = allocator, .loop = loop };
        loop.keep();
        return self;
    }

    /// The fetch's thread: the hold decided with the decision it carries,
    /// if it is still there - gone meanwhile (its fetch dropped, or a
    /// release on this thread decided it first: a side's uninstall,
    /// Fetch.disable), there is nothing to decide.
    fn run(task: *Task) void {
        const self: *DecisionTask = @fieldParentPtr("task", task);
        defer self.free();
        self.table.lock();
        const paused: ?Paused = if (self.table.paused.get(self.job)) |p| (if (p.deciding()) self.table.takeLocked(self.job) else null) else null;
        self.table.unlock();
        const p = paused orelse return;
        const decided = p.decided.?;
        defer decided.free();
        p.interception.decide(decided.decision);
    }

    /// Its loop is gone: the hold keeps its decision, which goes with the
    /// table (or the hold) as the fetches end.
    fn drop(task: *Task) void {
        const self: *DecisionTask = @fieldParentPtr("task", task);
        self.free();
    }

    fn free(self: *DecisionTask) void {
        const loop = self.loop;
        self.allocator.destroy(self);
        loop.letGo();
    }
};

/// Fetch.getResponseBody on a page's hold (Table.getResponseBody).
pub fn getResponseBody(side: *BrowserSide, holder: *PageSession, id_text: []const u8, reply: dispatch.Reply(F.getResponseBody)) void {
    if (!holder.fetch_enabled.load(.acquire)) return reply.fail(.server_error, not_enabled);
    // A dedicated worker's hold is read on its own table (`decide`).
    if (parseId(id_text)) |id| if (!side.interceptions.holdsJob(id.job)) {
        if (workerHolding(side, holder.tab, id.job)) |relay| {
            defer relay.release();
            return relay.holds.table.getResponseBody(relay.allocator, worker_fetch_observer.loopOf(relay), holder, id_text, reply);
        }
    };
    side.interceptions.getResponseBody(side.allocator, pageLoop(side), holder, id_text, reply);
}

const BodyTask = struct {
    task: Task = .{ .run_fn = run, .drop_fn = drop },
    table: *Table,
    allocator: Allocator,
    loop: Loop,
    job: u64,
    reply: dispatch.Reply(F.getResponseBody),

    /// The task, `loop`'s owner kept until it is freed (once the reply
    /// went).
    fn make(table: *Table, allocator: Allocator, loop: Loop, job: u64, reply: dispatch.Reply(F.getResponseBody)) Allocator.Error!*BodyTask {
        const self = try allocator.create(BodyTask);
        self.* = .{ .table = table, .allocator = allocator, .loop = loop, .job = job, .reply = reply };
        loop.keep();
        return self;
    }

    fn reader(self: *BodyTask) observer.BodyReader {
        return .{ .context = self, .done = done };
    }

    /// The fetch's thread: the hold read, if it is still there.
    fn run(task: *Task) void {
        const self: *BodyTask = @fieldParentPtr("task", task);
        self.table.lock();
        const interception: ?observer.Interception = if (self.table.paused.get(self.job)) |p| (if (!p.deciding() and p.interception.stage == .response) p.interception else null) else null;
        self.table.unlock();
        const held = interception orelse {
            self.reply.fail(.invalid_params, invalid_id);
            return self.free();
        };
        if (!held.readBody(self.reader())) {
            self.reply.fail(.server_error, "Can only get response body on requests captured after headers received.");
            self.free();
        }
    }

    fn drop(task: *Task) void {
        const self: *BodyTask = @fieldParentPtr("task", task);
        self.reply.drop();
        self.free();
    }

    fn done(context: *anyopaque, body: ?[]const u8) void {
        const self: *BodyTask = @ptrCast(@alignCast(context));
        defer self.free();
        const bytes = body orelse return self.reply.fail(.server_error, "Failed to read response body");
        const encoded = @import("network_resources.zig").base64(self.allocator, bytes) catch return self.reply.fail(.internal_error, "Out of memory");
        defer self.allocator.free(encoded);
        self.reply.ok(.{ .body = encoded, .base64Encoded = true });
    }

    fn free(self: *BodyTask) void {
        const loop = self.loop;
        self.allocator.destroy(self);
        loop.letGo();
    }
};

// ============================================================================
// Helpers
// ============================================================================

/// Fetch's urlPattern (FetchHandler: base::MatchPattern): `*` any run of
/// characters, `?` one, `\` escaping either.
pub fn wildcardMatch(pattern: []const u8, text: []const u8) bool {
    var p: usize = 0;
    var t: usize = 0;
    var star: ?usize = null;
    var star_t: usize = 0;
    while (t < text.len) {
        if (p < pattern.len and pattern[p] == '\\' and p + 1 < pattern.len) {
            if (pattern[p + 1] == text[t]) {
                p += 2;
                t += 1;
                continue;
            }
        } else if (p < pattern.len and (pattern[p] == '?' or pattern[p] == text[t]) and pattern[p] != '*') {
            p += 1;
            t += 1;
            continue;
        } else if (p < pattern.len and pattern[p] == '*') {
            star = p;
            star_t = t;
            p += 1;
            continue;
        }
        const s = star orelse return false;
        p = s + 1;
        star_t += 1;
        t = star_t;
    }
    while (p < pattern.len and pattern[p] == '*') p += 1;
    return p == pattern.len;
}

/// The standard reason phrase of `status` (net's GetHttpReasonPhrase), for
/// requestPaused's responseStatusText of an HTTP/2 response, which has none.
pub fn reasonPhrase(status: u16) []const u8 {
    return switch (status) {
        100 => "Continue",
        101 => "Switching Protocols",
        103 => "Early Hints",
        200 => "OK",
        201 => "Created",
        202 => "Accepted",
        203 => "Non-Authoritative Information",
        204 => "No Content",
        205 => "Reset Content",
        206 => "Partial Content",
        300 => "Multiple Choices",
        301 => "Moved Permanently",
        302 => "Found",
        303 => "See Other",
        304 => "Not Modified",
        305 => "Use Proxy",
        307 => "Temporary Redirect",
        308 => "Permanent Redirect",
        400 => "Bad Request",
        401 => "Unauthorized",
        402 => "Payment Required",
        403 => "Forbidden",
        404 => "Not Found",
        405 => "Method Not Allowed",
        406 => "Not Acceptable",
        407 => "Proxy Authentication Required",
        408 => "Request Timeout",
        409 => "Conflict",
        410 => "Gone",
        411 => "Length Required",
        412 => "Precondition Failed",
        413 => "Request Entity Too Large",
        414 => "Request-URI Too Long",
        415 => "Unsupported Media Type",
        416 => "Requested Range Not Satisfiable",
        417 => "Expectation Failed",
        418 => "I'm a teapot",
        421 => "Misdirected Request",
        425 => "Too Early",
        426 => "Upgrade Required",
        428 => "Precondition Required",
        429 => "Too Many Requests",
        431 => "Request Header Fields Too Large",
        451 => "Unavailable For Legal Reasons",
        500 => "Internal Server Error",
        501 => "Not Implemented",
        502 => "Bad Gateway",
        503 => "Service Unavailable",
        504 => "Gateway Timeout",
        505 => "HTTP Version Not Supported",
        else => "",
    };
}

/// CDP's Network.ErrorReason of a network error.
pub fn errorReasonOf(err: fetch.network.NetworkError) N.ErrorReason {
    return switch (err) {
        error.DnsResolutionFailed => .NameNotResolved,
        error.ConnectionRefused => .ConnectionRefused,
        error.ConnectionTimeout, error.RequestTimeout => .TimedOut,
        error.ConnectionReset => .ConnectionReset,
        error.NetworkUnreachable => .InternetDisconnected,
        error.HostUnreachable => .AddressUnreachable,
        error.Aborted => .Aborted,
        else => .Failed,
    };
}

test "wildcardMatch: Fetch's urlPattern" {
    try std.testing.expect(wildcardMatch("*", "https://a.test/x"));
    try std.testing.expect(wildcardMatch("https://a.test/*", "https://a.test/x/y"));
    try std.testing.expect(!wildcardMatch("https://b.test/*", "https://a.test/x"));
    try std.testing.expect(wildcardMatch("*.js", "https://a.test/app.js"));
    try std.testing.expect(wildcardMatch("https://a.test/?", "https://a.test/x"));
    try std.testing.expect(wildcardMatch("https://a.test/\\*", "https://a.test/*"));
    try std.testing.expect(!wildcardMatch("https://a.test/\\*", "https://a.test/x"));
}

test "interception ids round-trip in Chrome's form, with the redirect count" {
    var buffer: [48]u8 = undefined;
    const text = idText(.{ .job = 42, .hop = 0 }, &buffer);
    try std.testing.expectEqualStrings("interception-job-42.0", text);
    try std.testing.expectEqual(Id{ .job = 42, .hop = 0 }, parseId(text).?);
    try std.testing.expectEqual(Id{ .job = 7, .hop = 2 }, parseId("interception-job-7.2").?);
    try std.testing.expect(parseId("nope") == null);
    try std.testing.expect(parseId("interception-job-1") == null);
}

test "the Fetch commands the devtools thread answers" {
    try std.testing.expect(isDevtoolsThreadCommand("Fetch.continueRequest"));
    try std.testing.expect(isDevtoolsThreadCommand("Fetch.getResponseBody"));
    try std.testing.expect(!isDevtoolsThreadCommand("Fetch.enable"));
    try std.testing.expect(!isDevtoolsThreadCommand("Fetch.disable"));
}

/// What the Table tests below post their tasks to, run by hand: the
/// Browser's thread or a worker's, with its owner's references counted.
const TestLoop = struct {
    tasks: [4]*Task = undefined,
    count: usize = 0,
    kept: i32 = 0,

    fn loop(self: *TestLoop) Loop {
        return .{ .context = self, .post = post, .retain = keep, .release = letGo };
    }

    fn post(context: *anyopaque, task: *Task) void {
        const self: *TestLoop = @ptrCast(@alignCast(context));
        self.tasks[self.count] = task;
        self.count += 1;
    }

    fn keep(context: *anyopaque) void {
        const self: *TestLoop = @ptrCast(@alignCast(context));
        self.kept += 1;
    }

    fn letGo(context: *anyopaque) void {
        const self: *TestLoop = @ptrCast(@alignCast(context));
        self.kept -= 1;
    }
};

/// A held event loop fetch for the Table tests: how it was decided, and
/// whether anything reached it after it was (as a freed fetch would be).
const TestFetch = struct {
    decided: ?std.meta.Tag(observer.Decision) = null,
    body: [16]u8 = undefined,
    body_len: usize = 0,
    reached_after_end: bool = false,
    ended: bool = false,

    fn interception(self: *TestFetch, stage: observer.Stage) observer.Interception {
        return .{ .context = self, .resume_fn = resumed, .request_id = @intFromPtr(self), .stage = stage, .read_body_fn = readBody };
    }

    fn resumed(context: *anyopaque, decision: *const observer.Decision) void {
        const self: *TestFetch = @ptrCast(@alignCast(context));
        if (self.ended or self.decided != null) {
            self.reached_after_end = true;
            return;
        }
        self.decided = decision.*;
        switch (decision.*) {
            .fulfill => |f| {
                const body = f.body orelse "";
                self.body_len = @min(body.len, self.body.len);
                @memcpy(self.body[0..self.body_len], body[0..self.body_len]);
            },
            else => {},
        }
    }

    fn readBody(context: *anyopaque, reader: observer.BodyReader) void {
        const self: *TestFetch = @ptrCast(@alignCast(context));
        if (self.ended) self.reached_after_end = true;
        reader.done(reader.context, "body");
    }
};

test "a release on the fetches' thread (a side's uninstall) leaves the table empty: a hold whose decision is on its way gets it, the others continue, and the tasks it overtook find nothing and reach no fetch" {
    const allocator = std.testing.allocator;
    var table: Table = .{};
    defer table.deinit(allocator);
    var loop_state: TestLoop = .{};
    const loop = loop_state.loop();
    var holder: u8 = 0;
    var fulfilled: TestFetch = .{};
    var read: TestFetch = .{};
    try std.testing.expect(table.put(allocator, 1, .{ .interception = fulfilled.interception(.request), .holder = &holder, .hop = 0, .response_stage_requested = false }));
    try std.testing.expect(table.put(allocator, 2, .{ .interception = read.interception(.response), .holder = &holder, .hop = 0, .response_stage_requested = true }));

    // Fetch.fulfillRequest on job 1: its decision is copied into the hold
    // (the command's own bytes go with its message), its task posted.
    {
        var body = "held".*;
        const headers = [_]fetch.network.backend.NetworkResponse.Header{.{ .name = "Content-Type", .value = "text/plain" }};
        try std.testing.expect(table.decide(allocator, loop, &holder, "interception-job-1.0", .{ .fulfill = .{ .status = 200, .headers = &headers, .body = &body } }, null) == .ok);
        body = "gone".*;
    }
    try std.testing.expect(table.paused.get(1).?.deciding());
    // Fetch.getResponseBody on job 2: its task posted.
    const out = try outbound.Outbound.create(allocator);
    defer out.release();
    const link = try outbound.SessionLink.create(allocator, out, "");
    defer link.release();
    table.getResponseBody(allocator, loop, &holder, "interception-job-2.0", .{ .link = link.retain(), .id = 1 });
    try std.testing.expectEqual(@as(usize, 2), loop_state.count);
    try std.testing.expectEqual(@as(i32, 2), loop_state.kept);

    // The uninstall, ahead of both tasks (BrowserSide.uninstall's release).
    table.release(null, .any);
    try std.testing.expectEqual(@as(usize, 0), table.paused.count());
    try std.testing.expectEqual(std.meta.Tag(observer.Decision).fulfill, fulfilled.decided.?);
    try std.testing.expectEqualStrings("held", fulfilled.body[0..fulfilled.body_len]);
    try std.testing.expectEqual(std.meta.Tag(observer.Decision).@"continue", read.decided.?);

    // The fetches end (the tab closes; nobody is told: the observer went
    // with the uninstall), then the overtaken tasks run.
    fulfilled.ended = true;
    read.ended = true;
    for (loop_state.tasks[0..loop_state.count]) |task| task.run();
    try std.testing.expect(!fulfilled.reached_after_end);
    try std.testing.expect(!read.reached_after_end);
    try std.testing.expectEqual(@as(i32, 0), loop_state.kept);
}

test "a decision's task whose loop is gone (dropped) leaves its decision with the hold: the table's clear and deinit free it, and so does the fetch's drop" {
    const allocator = std.testing.allocator;
    var loop_state: TestLoop = .{};
    const loop = loop_state.loop();
    var holder: u8 = 0;
    var fetches: [3]TestFetch = .{ .{}, .{}, .{} };
    const failed: observer.Decision = .{ .fail = .aborted };
    const continued: observer.Decision = .{ .@"continue" = .{ .url = "https://a.test/other", .headers = &.{.{ .name = "X-Added", .value = "1" }} } };

    // clear: a worker's relay ending.
    var table: Table = .{};
    try std.testing.expect(table.put(allocator, 1, .{ .interception = fetches[0].interception(.request), .holder = &holder, .hop = 0, .response_stage_requested = false }));
    try std.testing.expect(table.decide(allocator, loop, &holder, "interception-job-1.0", continued, null) == .ok);
    loop_state.tasks[0].drop();
    table.clear();
    try std.testing.expectEqual(@as(usize, 0), table.paused.count());

    // The fetch's drop (Observer.interception_dropped).
    try std.testing.expect(table.put(allocator, 2, .{ .interception = fetches[1].interception(.request), .holder = &holder, .hop = 0, .response_stage_requested = false }));
    try std.testing.expect(table.decide(allocator, loop, &holder, "interception-job-2.0", failed, null) == .ok);
    table.dropRequest(fetches[1].interception(.request).request_id);
    try std.testing.expectEqual(@as(usize, 0), table.paused.count());
    loop_state.tasks[1].run();

    // deinit: a side freed with a hold still deciding.
    try std.testing.expect(table.put(allocator, 3, .{ .interception = fetches[2].interception(.request), .holder = &holder, .hop = 0, .response_stage_requested = false }));
    try std.testing.expect(table.decide(allocator, loop, &holder, "interception-job-3.0", continued, null) == .ok);
    loop_state.tasks[2].drop();
    table.deinit(allocator);

    for (fetches) |f| try std.testing.expect(f.decided == null);
    try std.testing.expectEqual(@as(i32, 0), loop_state.kept);
}
