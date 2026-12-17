//! A Browser's network idleness (GitHub #529): each navigable's count of its
//! current document's fetches in flight, and that document's idleness
//! detector (html.navigation.idleness, Blink's IdlenessDetector), which
//! tells every host the navigation observer's network_almost_idle and
//! network_idle milestones - the CLI's --wait-until=networkidle, the C API,
//! DevTools' Page.lifecycleEvent, a build with no DevTools at all.
//!
//! Blink keeps both in the engine and DevTools only reads them
//! (third_party/blink/renderer/core/loader/idleness_detector.cc,
//! resource_load_observer_for_frame.cc, platform/loader/fetch/
//! resource_fetcher.cc; Chromium 157.0.8103.78, BSD-3: the design,
//! reproduced, not copied):
//! - The count is the document's ResourceFetcher's ActiveRequestCount: a
//!   request counts from the start of its load (ResourceFetcher::StartLoad
//!   adds its loader; ResourceLoadObserverForFrame::WillSendRequest tells
//!   the detector) to its end, finished or failed (RemoveResourceLoader;
//!   DidFinishLoading / DidFailLoading -> OnDidLoadResource) - a cancelled
//!   one fails. A navigation's own request is the browser process's, no
//!   loader of the document's, and a worker's fetches are the worker's
//!   fetcher's. Gecko and WebKit have no detector: their automation
//!   (Playwright, WebDriver BiDi clients) counts network events itself.
//! - The fetcher is the document's: a request of another fetcher - the
//!   document a navigation is replacing - is not counted for the new one
//!   (IdlenessDetector::OnWillSendRequest), and a commit starts the frame's
//!   periods over (WillCommitLoad).
//!
//! Here, every fetch of the Browser's window thread reaches the Browser's
//! fetch observer (fetch_dispatch.zig), whose start and end are fetch's own
//! exactly-once points (fetch.algorithms.FetchJob: `will_send_request` at
//! the first hop, then `loading_finished` or `loading_failed` - a network
//! error, an abort, a cancellation as its client goes - once; a response
//! from the HTTP cache ends as any other). A request is attributed as it
//! starts, while its client's Window stands (GH #111): to that Window's
//! navigable, for the document it shows then; only ids and the document's
//! identity are kept, never the Window. It ends in that count only while
//! the navigable still shows that document.
//!
//! The detector starts at the document's DOMContentLoaded milestone
//! (IdlenessDetector::DomContentLoadedEventFired), or when a host asks for
//! a document that had none (`startIfNeeded`: LocalFrame::
//! RequestNetworkIdleCallback -> IdlenessDetector::StartIfNeeded), and goes
//! at a commit or with the navigable. Its check - Blink's WillProcessTask,
//! kept running by a watchdog timer - is an UNREFERENCED timer of the
//! Browser's loop ([ruling idle3-2]; runtime.native_timer): a loop waiting
//! for the milestone wakes for it, and a loop run until idle is never held
//! by it. Armed once for the earliest moment a quiet period can come due,
//! and armed again when it fires: a count that moves only makes a quiet
//! period later, so the armed check is never late.
//!
//! On the Browser's window thread only (its fetch observer slot is that
//! thread's, its timers fire there).

const std = @import("std");
const Allocator = std.mem.Allocator;
const fetch = @import("fetch");
const dom = @import("dom");
const runtime = @import("runtime");
const html_mod = @import("html");
const idleness = html_mod.navigation.idleness;
const observer = html_mod.navigation.observer;
const TombstoneGuard = dom.infra.tombstones.TombstoneGuard;
const InternalRequest = fetch.internal.InternalRequest;
const Browser = @import("Browser.zig").Browser;

const DocumentRef = observer.DocumentRef;

/// What a counted request counts for: its navigable, and the document that
/// navigable showed as it started.
const Counted = struct {
    navigable: u64,
    document: DocumentRef,
};

/// One navigable's count, for its current document, and the document's
/// detector once it started.
const Frame = struct {
    navigable: u64,
    document: DocumentRef,
    in_flight: u32 = 0,
    detector: ?idleness.Detector = null,
    /// The armed check's timer, its ticket (OWNED by the timer while armed)
    /// and when it comes due (the Browser's clock, ns); 0 / null for none.
    timer: runtime.TimerId = 0,
    ticket: ?*Ticket = null,
    armed_for: i64 = 0,
};

/// What a check's timer carries: whose detector, by id.
const Ticket = struct {
    allocator: Allocator,
    owner: *NetworkIdleness,
    navigable: u64,
};

/// The quiet periods' starts a document has reached (Blink's
/// GetNetworkAlmostIdleTime / GetNetworkIdleTime): what a host that came
/// later replays (CDP's setLifecycleEventsEnabled), each set as its quiet
/// began, whether or not its milestone has come.
pub const QuietStarts = struct {
    almost_idle: ?i64 = null,
    idle: ?i64 = null,
};

pub const NetworkIdleness = struct {
    allocator: Allocator,
    /// The requests counted, by identity: the request a fetch carries from
    /// its first hop to its end (FetchJob.request), removed at its end.
    requests: std.AutoHashMapUnmanaged(*const InternalRequest, Counted) = .empty,
    /// Its keys come and go for the Browser's life (infra.tombstones).
    requests_guard: TombstoneGuard = .{},
    /// Every navigable with a count or a detector, removed with it.
    frames: std.ArrayListUnmanaged(Frame) = .empty,
    /// `deinit` ran: what still reaches it - a milestone of the Browser's
    /// end - is nobody's.
    ended: bool = false,

    pub fn init(allocator: Allocator) NetworkIdleness {
        return .{ .allocator = allocator };
    }

    /// The Browser's end, while its loop lives and after its fetch observer
    /// was cleared: every armed check cancelled.
    pub fn deinit(self: *NetworkIdleness) void {
        for (self.frames.items) |*frame| self.disarm(frame);
        self.frames.deinit(self.allocator);
        self.requests.deinit(self.allocator);
        self.* = .{ .allocator = self.allocator, .ended = true };
    }

    fn browser(self: *NetworkIdleness) *Browser {
        return @fieldParentPtr("network_idleness", self);
    }

    /// The Browser's clock now (ns): its loop's, which its timers read too.
    fn nowNs(self: *NetworkIdleness) i64 {
        const loop = self.browser().event_loop orelse return @intCast(@import("platform").monotonicNow().ns);
        return loop.nowNs();
    }

    // ------------------------------------------------------------------------
    // The count
    // ------------------------------------------------------------------------

    /// A fetch of the Browser's window thread starts, or follows a redirect
    /// (the fetch observer's will_send_request): a document's fetch counts
    /// from its first hop (ResourceLoadObserverForFrame::WillSendRequest ->
    /// IdlenessDetector::OnWillSendRequest).
    pub fn requestStarted(self: *NetworkIdleness, request: *const InternalRequest) void {
        if (self.ended) return;
        // A navigation's own request: no fetch of a document's.
        if (request.navigation_id != 0) return;
        // A redirect's next hop: the fetch counted at its first.
        if (self.requests.contains(request)) return;
        // The Window standing in for its client's navigable, which stands as
        // the request starts (GH #111). A request fetched away from every
        // Window - a worker's script, a navigation's - has none.
        const window_ptr = switch (request.traversable_for_user_prompts) {
            .traversable => |t| t.window orelse return,
            else => return,
        };
        const window: *runtime.Instance = @ptrCast(@alignCast(window_ptr));
        // The navigable whose active Window it is: a Window no navigable
        // shows (its document replaced) starts no count of anyone's.
        const bc = dom.browser_state.browsingContextOf(window) orelse return;
        const document = refOf(bc) orelse return;
        const frame = self.frameFor(bc.id, document) orelse return;
        self.requests_guard.beforeInsert(&self.requests);
        self.requests.put(self.allocator, request, .{ .navigable = bc.id, .document = document }) catch return;
        frame.in_flight += 1;
        self.moved(frame);
    }

    /// A fetch ended - finished, failed, aborted or cancelled (the fetch
    /// observer's loading_finished / loading_failed): once
    /// (IdlenessDetector::OnDidLoadResource). Its count is its document's
    /// only while its navigable still shows that document.
    pub fn requestEnded(self: *NetworkIdleness, request: *const InternalRequest) void {
        const counted = (self.requests.fetchRemove(request) orelse return).value;
        self.requests_guard.noteRemoval(&self.requests);
        const frame = self.frameOf(counted.navigable) orelse return;
        if (!sameDocument(frame.document, counted.document)) return;
        // Counted up for this document as it started: never below zero.
        frame.in_flight -|= 1;
        self.moved(frame);
    }

    /// `navigable`'s current document's fetches in flight.
    pub fn inFlight(self: *NetworkIdleness, navigable: u64) u32 {
        const frame = self.frameOf(navigable) orelse return 0;
        return frame.in_flight;
    }

    fn moved(self: *NetworkIdleness, frame: *Frame) void {
        if (frame.detector) |*detector| {
            detector.moved(frame.in_flight, self.nowNs());
            self.schedule(frame);
        }
    }

    // ------------------------------------------------------------------------
    // The navigables' milestones
    // ------------------------------------------------------------------------

    /// A milestone of one of the Browser's navigables (Browser.
    /// notifyMilestone, before its listeners hear it).
    pub fn onMilestone(self: *NetworkIdleness, milestone: *const observer.Milestone) void {
        if (self.ended) return;
        switch (milestone.event) {
            // A new document (IdlenessDetector::WillCommitLoad): the count
            // and the detector were the last one's. Its requests still in
            // flight end in nobody's count.
            .committed => |committed| _ = self.frameFor(milestone.navigable_id, committed.document),
            // IdlenessDetector::DomContentLoadedEventFired -> Start.
            .dom_content_loaded => |loaded| {
                const frame = self.frameFor(milestone.navigable_id, loaded.document) orelse return;
                self.start(frame);
            },
            .navigable_destroyed => self.forget(milestone.navigable_id),
            else => {},
        }
    }

    /// A host waits for `navigable`'s network idleness - its document past
    /// its DOMContentLoaded, or one that fires none (a navigable's initial
    /// about:blank): its detector starts now if it has none
    /// (IdlenessDetector::StartIfNeeded).
    pub fn startIfNeeded(self: *NetworkIdleness, navigable: u64) void {
        if (self.ended) return;
        const bc = self.navigableOf(navigable) orelse return;
        const document = refOf(bc) orelse return;
        const frame = self.frameFor(navigable, document) orelse return;
        if (frame.detector == null) self.start(frame);
    }

    /// The quiet periods' starts `navigable`'s current document has
    /// reached; null for a document whose detector has not started.
    pub fn quietStarts(self: *NetworkIdleness, navigable: u64) ?QuietStarts {
        const bc = self.navigableOf(navigable) orelse return null;
        const document = refOf(bc) orelse return null;
        const frame = self.frameOf(navigable) orelse return null;
        if (!sameDocument(frame.document, document)) return null;
        const detector = frame.detector orelse return null;
        return .{ .almost_idle = detector.quiet_2_start, .idle = detector.quiet_0_start };
    }

    fn start(self: *NetworkIdleness, frame: *Frame) void {
        if (frame.detector != null) return;
        frame.detector = idleness.Detector.start(frame.in_flight, self.nowNs());
        self.schedule(frame);
    }

    fn forget(self: *NetworkIdleness, navigable: u64) void {
        for (self.frames.items, 0..) |*frame, i| {
            if (frame.navigable != navigable) continue;
            self.disarm(frame);
            _ = self.frames.swapRemove(i);
            return;
        }
    }

    fn frameOf(self: *NetworkIdleness, navigable: u64) ?*Frame {
        for (self.frames.items) |*frame| {
            if (frame.navigable == navigable) return frame;
        }
        return null;
    }

    /// `navigable`'s record for `document`: made for a navigable that has
    /// none, made over for one whose document it is not (its count and
    /// detector were another document's). Null out of memory.
    fn frameFor(self: *NetworkIdleness, navigable: u64, document: DocumentRef) ?*Frame {
        if (self.frameOf(navigable)) |frame| {
            if (sameDocument(frame.document, document)) return frame;
            self.disarm(frame);
            frame.* = .{ .navigable = navigable, .document = document };
            return frame;
        }
        self.frames.append(self.allocator, .{ .navigable = navigable, .document = document }) catch return null;
        return &self.frames.items[self.frames.items.len - 1];
    }

    fn navigableOf(self: *NetworkIdleness, navigable: u64) ?*html_mod.BrowsingContext {
        const navigables = dom.browser_state.existingNavigablesIn(self.browser().scope) orelse return null;
        return navigables.byId(navigable);
    }

    // ------------------------------------------------------------------------
    // The check (Blink's WillProcessTask)
    // ------------------------------------------------------------------------

    /// Make sure a check comes no later than the detector's next due
    /// moment. One armed for that moment or earlier stays: its firing finds
    /// what is due then and arms the next.
    fn schedule(self: *NetworkIdleness, frame: *Frame) void {
        const detector = frame.detector orelse return;
        const next = detector.nextCheck() orelse return;
        if (frame.timer != 0 and frame.armed_for <= next) return;
        self.disarm(frame);
        const loop = self.browser().event_loop orelse return;
        const timers = loop.timerInterface() orelse return;
        const ticket = self.allocator.create(Ticket) catch return;
        ticket.* = .{ .allocator = self.allocator, .owner = self, .navigable = frame.navigable };
        const wait_ns = @max(next - self.nowNs(), 0);
        const wait_ms: u64 = @intCast(@divFloor(wait_ns + std.time.ns_per_ms - 1, std.time.ns_per_ms));
        const id = timers.setUnreferencedTimeout(wait_ms, check, ticket, dropTicket);
        if (id == 0) {
            self.allocator.destroy(ticket);
            return;
        }
        frame.timer = id;
        frame.ticket = ticket;
        frame.armed_for = next;
    }

    /// Cancel the frame's armed check. The Browser's thread is the timer's:
    /// a check cannot be running while this runs.
    fn disarm(self: *NetworkIdleness, frame: *Frame) void {
        if (frame.timer == 0) return;
        const cancelled = blk: {
            const loop = self.browser().event_loop orelse break :blk false;
            const timers = loop.timerInterface() orelse break :blk false;
            break :blk timers.clearTimeout(frame.timer);
        };
        if (cancelled) if (frame.ticket) |ticket| ticket.allocator.destroy(ticket);
        frame.timer = 0;
        frame.ticket = null;
        frame.armed_for = 0;
    }

    fn dropTicket(data: ?*anyopaque) void {
        const ticket: *Ticket = @ptrCast(@alignCast(data orelse return));
        ticket.allocator.destroy(ticket);
    }

    /// The check: what is due is told, stamped with its quiet period's
    /// start (LocalFrame::NetworkBecameAlmostIdle / NetworkBecameIdle), to
    /// the Browser's navigation observer - almost idle first - and the next
    /// check is armed.
    fn check(data: ?*anyopaque) void {
        const ticket: *Ticket = @ptrCast(@alignCast(data orelse return));
        const self = ticket.owner;
        const navigable = ticket.navigable;
        ticket.allocator.destroy(ticket);
        const frame = self.frameOf(navigable) orelse return;
        frame.timer = 0;
        frame.ticket = null;
        frame.armed_for = 0;
        const detector: *idleness.Detector = if (frame.detector) |*d| d else return;
        const due = detector.check(self.nowNs());
        const document = frame.document;
        self.schedule(frame);
        // Told last: a listener may make a fetch start, which moves the
        // frames' list.
        const navigables = dom.browser_state.existingNavigablesIn(self.browser().scope) orelse return;
        if (due.almost_idle) |at| observer.notify(navigables, .{ .navigable_id = navigable, .event = .{ .network_almost_idle = .{ .document = document, .at_ns = at } } });
        if (due.idle) |at| observer.notify(navigables, .{ .navigable_id = navigable, .event = .{ .network_idle = .{ .document = document, .at_ns = at } } });
    }
};

/// The document `bc` shows now, by identity and slab generation.
fn refOf(bc: *html_mod.BrowsingContext) ?DocumentRef {
    const document_ptr = bc.getActiveDocument() orelse return null;
    const document: *runtime.Instance = @ptrCast(@alignCast(document_ptr));
    return .{ .document = document_ptr, .generation = runtime.SlabAllocator.generationOf(document) };
}

fn sameDocument(a: DocumentRef, b: DocumentRef) bool {
    return a.document == b.document and a.generation == b.generation;
}
