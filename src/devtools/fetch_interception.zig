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
    /// An event loop fetch's decision is on its way to the fetch's thread.
    deciding: bool = false,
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

    pub fn deinit(self: *Table, allocator: Allocator) void {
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
            _ = self.takeLocked(e.key_ptr.*);
            return;
        }
    }

    /// Every hold `holder` has (any holder: null) that `which` admits,
    /// taken off the table and let go as if never held - Chrome's
    /// interceptor Detach: a paused request is continued unchanged, a
    /// paused auth challenge gets the default. `which`: .any (on the
    /// fetches' own thread), .blocking (any thread: the holds whose fetch's
    /// thread waits - a detach, a stop or a disable while it is blocked).
    /// Each is decided with the lock let go: an event loop fetch resumes
    /// here, and may be held again.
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
                if (e.value_ptr.deciding) continue;
                found = self.takeLocked(e.key_ptr.*);
                break;
            }
            self.unlock();
            const paused = found orelse return;
            paused.interception.decide(decision);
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
            const task = DecisionTask.make(self, allocator, loop, .{ .@"continue" = .{} }) catch return;
            self.lock();
            var found = false;
            var it = self.paused.iterator();
            while (it.next()) |e| {
                if (e.value_ptr.holder != holder or e.value_ptr.deciding or e.value_ptr.interception.any_thread) continue;
                e.value_ptr.deciding = true;
                task.job = e.key_ptr.*;
                found = true;
                break;
            }
            self.unlock();
            if (!found) return task.free();
            loop.post(loop.context, &task.task);
        }
    }

    /// The fetches' thread, at their end (a worker's relay ending): every
    /// hold goes, undecided - their fetches end with their agent.
    pub fn clear(self: *Table) void {
        self.lock();
        defer self.unlock();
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
        // Made first: a hold marked deciding always has its task.
        const task = DecisionTask.make(self, allocator, loop, decision) catch return fail(.internal_error, "Out of memory");
        self.lock();
        const entry = self.paused.getPtr(id.job) orelse {
            self.unlock();
            task.free();
            return fail(.invalid_params, invalid_id);
        };
        if (entry.holder != holder or entry.hop != id.hop or entry.deciding) {
            self.unlock();
            task.free();
            return fail(.invalid_params, invalid_id);
        }
        // InterceptionJob::InnerContinueRequest's stage checks.
        const at_auth = entry.interception.stage == .auth;
        if (at_auth and decision != .auth) {
            self.unlock();
            task.free();
            return fail(.invalid_params, "authChallengeResponse required.");
        }
        if (!at_auth and decision == .auth) {
            self.unlock();
            task.free();
            return fail(.invalid_params, "authChallengeResponse not expected.");
        }
        // continueRequest's interceptResponse, for this request's response.
        if (intercept_response) |intercept| {
            self.response_overrides_guard.beforeInsert(&self.response_overrides);
            self.response_overrides.put(allocator, entry.interception.request_id, .{ .holder = holder, .intercept = intercept }) catch {
                self.unlock();
                task.free();
                return fail(.internal_error, "Out of memory");
            };
        }
        if (entry.interception.any_thread) {
            // The fetch's thread waits for this: decided here, its data
            // copied before decide returns.
            const paused = self.takeLocked(id.job).?;
            self.unlock();
            task.free();
            paused.interception.decide(decision);
            return .ok;
        }
        entry.deciding = true;
        task.job = id.job;
        self.unlock();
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
        if (entry.interception.stage != .response or entry.deciding) {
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
    /// Keep what the table lives in while a task carries it (a worker's
    /// relay); null: it outlives its loop's tasks (a BrowserSide, whose
    /// uninstall drains them first).
    retain: ?*const fn (context: *anyopaque) void = null,
    release: ?*const fn (context: *anyopaque) void = null,

    fn keep(self: Loop) void {
        if (self.retain) |r| r(self.context);
    }

    fn letGo(self: Loop) void {
        if (self.release) |r| r(self.context);
    }
};

/// A Browser's page fetches: its thread, through its host.
fn pageLoop(side: *BrowserSide) Loop {
    return .{ .context = side, .post = postToBrowser };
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
// Holding (the Browser thread: the observer's calls)
// ============================================================================

/// Whether `pattern` takes `url` (without its fragment) of `resource_type`.
pub fn patternTakes(pattern: fetch_domain.Pattern, url: []const u8, resource_type: N.ResourceType) bool {
    if (pattern.resource_type) |t| if (t != resource_type) return false;
    return wildcardMatch(pattern.url_pattern, url);
}

/// Chrome matches the URL without its fragment
/// (NetworkHandler::ExtractFragment before base::MatchPattern).
pub fn matchedUrl(request: *const InternalRequest) []const u8 {
    const url = request.currentUrl();
    return if (std.mem.indexOfScalar(u8, url, '#')) |at| url[0..at] else url;
}

/// The request's job (assigned at its first hold, from its context's one
/// counter: ruling cdp2-2 (C)) and hop.
fn jobOf(side: *BrowserSide, door: *WorkerDoor, request: *const InternalRequest) ?Id {
    const info = fetch_observer.requestInfo(side, request.request_id) orelse return null;
    if (info.job == 0) info.job = door.next_job.fetchAdd(1, .monotonic);
    return .{ .job = info.job, .hop = info.hop };
}

/// The door whose page sessions may hold `side`'s requests now: none while
/// no page session has Fetch enabled - read without its lock, so a fetch
/// then takes no lock at all (and none with no DevTools: no observer asks).
fn interceptingDoor(side: *BrowserSide) ?*WorkerDoor {
    const door = side.worker_door orelse return null;
    if (door.page_fetch_count.load(.acquire) == 0) return null;
    return door;
}

/// A hold just put: its holder and id.
const Held = struct { session: *PageSession, id: Id };

pub fn interceptRequest(context: *anyopaque, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest, interception: observer.Interception) bool {
    const side = fetch_observer.sideOf(context) orelse return false;
    const door = interceptingDoor(side) orelse return false;
    const who = fetch_observer.attributed(side, request) orelse return false;
    const resource_type = fetch_observer.resourceTypeOf(request);
    const url = matchedUrl(request);
    const held: Held = blk: {
        door.lock();
        defer door.unlock();
        // The `chain`-th session whose request-stage patterns take it: the
        // ones before let it go already.
        var skip = interception.chain;
        const entry = for (door.page_fetch.items) |e| {
            if (e.tab != who.tab or !e.takes(url, resource_type, .request)) continue;
            if (skip > 0) {
                skip -= 1;
                continue;
            }
            break e;
        } else return false;
        const id = jobOf(side, door, request) orelse return false;
        // Put with the door's lock held (WorkerDoor's lock order): a removal
        // of the entry followed by a letGo of its holds finds it.
        if (!side.interceptions.put(side.allocator, id.job, .{
            .interception = interception,
            .holder = entry.session,
            .hop = id.hop,
            .response_stage_requested = entry.takes(url, resource_type, .response),
        })) return false;
        break :blk .{ .session = entry.session, .id = id };
    };
    emitPaused(side, held.session, who, request, network_request, held.id, null);
    return true;
}

pub fn interceptResponse(context: *anyopaque, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest, answer: observer.NetworkAnswer, interception: observer.Interception) bool {
    const side = fetch_observer.sideOf(context) orelse return false;
    const door = interceptingDoor(side) orelse return false;
    const who = fetch_observer.attributed(side, request) orelse return false;
    const resource_type = fetch_observer.resourceTypeOf(request);
    const url = matchedUrl(request);
    // The session whose response-stage patterns take it - or whose
    // continueRequest said interceptResponse true; one that said false lets
    // it go (FetchHandler ContinueRequest's interceptResponse override).
    const override = side.interceptions.takeResponseOverride(request.request_id);
    const held: Held = blk: {
        door.lock();
        defer door.unlock();
        const entry = for (door.page_fetch.items) |e| {
            if (e.tab != who.tab) continue;
            if (override) |o| if (o.holder == @as(*const anyopaque, e.session)) {
                if (o.intercept) break e;
                continue;
            };
            if (e.takes(url, resource_type, .response)) break e;
        } else return false;
        const id = jobOf(side, door, request) orelse return false;
        if (!side.interceptions.put(side.allocator, id.job, .{
            .interception = interception,
            .holder = entry.session,
            .hop = id.hop,
            .response_stage_requested = true,
        })) return false;
        break :blk .{ .session = entry.session, .id = id };
    };
    emitPaused(side, held.session, who, request, network_request, held.id, answer);
    return true;
}

pub fn interceptAuth(context: *anyopaque, request: *const InternalRequest, challenge: *const observer.AuthChallenge, interception: observer.Interception) bool {
    const side = fetch_observer.sideOf(context) orelse return false;
    const door = interceptingDoor(side) orelse return false;
    const who = fetch_observer.attributed(side, request) orelse return false;
    const resource_type = fetch_observer.resourceTypeOf(request);
    const url = matchedUrl(request);
    // A session handling auth whose patterns take the request at any stage
    // (Chrome raises authRequired for a job its interceptor made).
    const held: Held = blk: {
        door.lock();
        defer door.unlock();
        const entry = for (door.page_fetch.items) |e| {
            if (e.tab != who.tab or !e.handle_auth) continue;
            if (e.takes(url, resource_type, .request) or e.takes(url, resource_type, .response)) break e;
        } else return false;
        const id = jobOf(side, door, request) orelse return false;
        if (!side.interceptions.put(side.allocator, id.job, .{
            .interception = interception,
            .holder = entry.session,
            .hop = id.hop,
            .response_stage_requested = false,
        })) return false;
        break :blk .{ .session = entry.session, .id = id };
    };
    var arena_state = std.heap.ArenaAllocator.init(side.allocator);
    defer arena_state.deinit();
    const n_request = fetch_observer.requestOf(arena_state.allocator(), request, 0) catch return true;
    var id_buffer: [48]u8 = undefined;
    var frame_buffer: [32]u8 = ids.frameId(side.token, who.frame).text;
    held.session.emit(F.authRequired, .{
        .requestId = idText(held.id, &id_buffer),
        .request = n_request,
        .frameId = &frame_buffer,
        .resourceType = resource_type,
        .authChallenge = .{
            .source = switch (challenge.source) {
                .server => .Server,
                .proxy => .Proxy,
            },
            .origin = challenge.origin,
            .scheme = challenge.scheme,
            .realm = challenge.realm,
        },
    });
    return true;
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
        .resource_type = fetch_observer.resourceTypeOf(request),
        .network_id = fetch_observer.requestIdText(holder, request.request_id, &network_buffer),
    }) catch return;
    holder.emit(F.requestPaused, params);
}

/// What names a held request in its Fetch.requestPaused, by holder kind.
pub const PausedNames = struct {
    request_id: []const u8,
    frame_id: []const u8,
    resource_type: N.ResourceType,
    network_id: []const u8,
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

/// An event loop fetch's decision, carried to the fetch's thread.
const DecisionTask = struct {
    task: Task = .{ .run_fn = run, .drop_fn = drop },
    table: *Table,
    allocator: Allocator,
    loop: Loop,
    /// Set as the hold is marked deciding.
    job: u64 = 0,
    arena: std.heap.ArenaAllocator,
    decision: observer.Decision,

    /// The task, `loop`'s owner kept until it is freed.
    fn make(table: *Table, allocator: Allocator, loop: Loop, decision: observer.Decision) Allocator.Error!*DecisionTask {
        const self = try allocator.create(DecisionTask);
        errdefer allocator.destroy(self);
        self.* = .{ .table = table, .allocator = allocator, .loop = loop, .arena = std.heap.ArenaAllocator.init(allocator), .decision = undefined };
        errdefer self.arena.deinit();
        self.decision = try observer.copyDecision(self.arena.allocator(), decision);
        loop.keep();
        return self;
    }

    /// The fetch's thread: the hold decided, if it is still there.
    fn run(task: *Task) void {
        const self: *DecisionTask = @fieldParentPtr("task", task);
        defer self.free();
        self.table.lock();
        // Gone meanwhile (its fetch dropped): nothing to decide.
        const paused: ?Paused = if (self.table.paused.get(self.job)) |p| (if (p.deciding) self.table.takeLocked(self.job) else null) else null;
        self.table.unlock();
        if (paused) |p| p.interception.decide(self.decision);
    }

    fn drop(task: *Task) void {
        const self: *DecisionTask = @fieldParentPtr("task", task);
        self.free();
    }

    fn free(self: *DecisionTask) void {
        const loop = self.loop;
        self.arena.deinit();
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
        const interception: ?observer.Interception = if (self.table.paused.get(self.job)) |p| (if (!p.deciding and p.interception.stage == .response) p.interception else null) else null;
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
