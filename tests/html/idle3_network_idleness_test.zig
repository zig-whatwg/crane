//! A document's network idleness in the engine (lane idle3, GitHub #529):
//! the navigation observer's network_almost_idle and network_idle
//! milestones, which every host hears - here a host listener in a build
//! with no DevTools (tests/html links no devtools module).
//!
//! Blink keeps the detector in the engine, one per frame
//! (third_party/blink/renderer/core/loader/idleness_detector.cc), fed by its
//! document's ResourceFetcher: a request counts from its start
//! (ResourceLoadObserverForFrame::WillSendRequest) to its end, finished or
//! failed (DidFinishLoading, DidFailLoading); a navigation's own request is
//! no loader of the document's; and a fetcher's requests are its document's
//! alone (OnWillSendRequest ignores another fetcher's). Network idle is
//! none of them in flight for 500 ms, stamped with when the quiet began
//! (LocalFrame::NetworkBecameIdle). A count that leaks keeps a page from
//! ever going idle, so each way a fetch ends has a test here: finished,
//! failed, aborted, served from the HTTP cache, its frame removed, its
//! document replaced while a keepalive request goes on.
//!
//! The check's timer is an unreferenced one ([ruling idle3-2];
//! tests/runtime/idle3_unreferenced_timer_test.zig): a loop that waits wakes
//! for it, but a loop run until idle is never held by it.
//!
//! Pages come from loopback HTTP servers through the Browser's proxy.
//! tests/html is one executable: the engine may already be started.
const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const platform = @import("platform");
const browser_mod = @import("browser");
const html = @import("html");
const give_up = @import("give_up");
const module1 = @import("module1_http_server.zig");
const hc1 = @import("hc1_http_server.zig");

const Browser = browser_mod.Browser;
const observer = html.navigation.observer;

fn logReporter(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

/// `source` evaluated in `realm`, ToString'd: owned by testing.allocator.
fn evaluateIn(realm: runtime.Context, source: []const u8) ![]u8 {
    return engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = logReporter });
}

/// What the host listener heard of its tab's current document - and of
/// the frames made under it.
const Heard = struct {
    tab: u64 = 0,
    /// Navigations committed in the tab, never reset.
    commits: u32 = 0,
    dcl: ?observer.DocumentRef = null,
    loads: u32 = 0,
    almost_idle: ?observer.NetworkQuiet = null,
    idle: ?observer.NetworkQuiet = null,
    almost_idle_count: u32 = 0,
    idle_count: u32 = 0,
    /// The order the two quiet milestones came in: 'a' and 'i'.
    order: [4]u8 = undefined,
    order_len: usize = 0,
    frames: [4]u64 = undefined,
    frame_count: usize = 0,

    fn listener(self: *Heard) browser_mod.host_events.Listener {
        return .{ .context = self, .on_event = onEvent };
    }

    fn onEvent(context: *anyopaque, event: *const browser_mod.host_events.Event) void {
        const self: *Heard = @ptrCast(@alignCast(context));
        switch (event.*) {
            .frame_created => |made| if (self.frame_count < self.frames.len) {
                self.frames[self.frame_count] = made.navigable;
                self.frame_count += 1;
            },
            .navigation => |m| {
                if (m.navigable_id != self.tab) return;
                switch (m.event) {
                    // A new document: what was heard was the last one's.
                    .committed => if (m.navigation_id != 0) {
                        self.commits += 1;
                        self.dcl = null;
                        self.loads = 0;
                        self.almost_idle = null;
                        self.idle = null;
                        self.almost_idle_count = 0;
                        self.idle_count = 0;
                        self.order_len = 0;
                    },
                    .dom_content_loaded => |loaded| self.dcl = loaded.document,
                    .load => self.loads += 1,
                    .network_almost_idle => |quiet| {
                        self.almost_idle = quiet;
                        self.almost_idle_count += 1;
                        self.note('a');
                    },
                    .network_idle => |quiet| {
                        self.idle = quiet;
                        self.idle_count += 1;
                        self.note('i');
                    },
                    else => {},
                }
            },
            else => {},
        }
    }

    fn note(self: *Heard, mark: u8) void {
        if (self.order_len == self.order.len) return;
        self.order[self.order_len] = mark;
        self.order_len += 1;
    }
};

/// A Browser whose proxy is a loopback server of kind `Http`
/// (module1_http_server: per-route holds, no caching; hc1_http_server:
/// cacheable answers), its host tab, and a listener on it.
fn Fixture(comptime Http: type) type {
    return struct {
        const Self = @This();

        server: *Http.Server,
        browser: *Browser,
        tab: u64 = 0,
        heard: Heard = .{},
        /// The commits `open` waits to have heard.
        want_commits: u32 = 0,
        /// The count `expectInFlight` waits for.
        want_in_flight: u32 = 0,
        proxy_buf: [64]u8 = undefined,

        fn start(routes: []const Http.Route) !*Self {
            const self = try testing.allocator.create(Self);
            errdefer testing.allocator.destroy(self);
            self.* = .{ .server = undefined, .browser = undefined };
            self.server = try Http.Server.start(testing.allocator, routes);
            errdefer self.server.stop();
            const proxy = try self.server.proxyUrl(&self.proxy_buf);
            self.browser = try Browser.init(testing.allocator, .{
                .snapshot_path = "",
                .proxy = .{ .manual = .{ .http = proxy, .no_proxy = "" } },
            });
            errdefer self.browser.deinit();
            self.tab = self.browser.hostTraversableId() orelse return error.NoPage;
            self.heard.tab = self.tab;
            try self.browser.addListener(self.heard.listener());
            return self;
        }

        fn stop(self: *Self) void {
            self.browser.removeListener(self.heard.listener());
            self.browser.deinit();
            self.server.stop();
            testing.allocator.destroy(self);
        }

        /// The browser's own navigation of the tab to `url`, until its
        /// document's load has fired.
        fn open(self: *Self, url: []const u8) !void {
            self.want_commits = self.heard.commits + 1;
            try self.browser.navigateTraversable(self.tab, url);
            try self.turnUntil("the page loaded", loaded);
        }

        /// The navigation `open` started committed, and its document loaded.
        fn loaded(self: *Self) anyerror!bool {
            return self.heard.commits >= self.want_commits and self.heard.loads > 0 and self.heard.dcl != null;
        }

        fn heardIdle(self: *Self) anyerror!bool {
            return self.heard.idle != null;
        }

        /// `source` run in the tab's page, ToString'd: owned by
        /// testing.allocator.
        fn inPage(self: *Self, source: []const u8) ![]u8 {
            const realm = self.browser.traversableRealm(self.tab) orelse return error.NoRealm;
            return evaluateIn(realm, source);
        }

        fn runInPage(self: *Self, source: []const u8) !void {
            const answer = try self.inPage(source);
            defer testing.allocator.free(answer);
            try testing.expectEqualStrings("ok", answer);
        }

        /// Turn the loop until `done` says so; bounded only to stop a test
        /// whose condition never comes.
        fn turnUntil(self: *Self, comptime what: []const u8, done: *const fn (*Self) anyerror!bool) !void {
            const deadline = give_up.Deadline.default();
            while (!try done(self)) {
                if (deadline.expired()) {
                    std.debug.print("idle3: never came: {s}\n", .{what});
                    return error.ConditionNeverCame;
                }
                _ = try self.browser.runEventLoopBlocking(10);
            }
        }

        /// Turn the loop until the server has had `n` requests for `path`.
        fn awaitRequests(self: *Self, path: []const u8, n: u32) !void {
            const deadline = give_up.Deadline.default();
            while (self.server.count(path) < n) {
                if (deadline.expired()) {
                    std.debug.print("idle3: {d} of {d} requests for {s}\n", .{ self.server.count(path), n, path });
                    return error.RequestsNeverArrived;
                }
                _ = try self.browser.runEventLoopBlocking(10);
            }
        }

        /// The Browser's clock now (ns): its loop's, which the milestones'
        /// quiet starts are read on.
        fn now(self: *Self) i64 {
            return self.browser.event_loop.?.nowNs();
        }

        fn inFlight(self: *Self) u32 {
            return self.browser.networkRequestsInFlight(self.tab);
        }

        /// Turn until the tab's document has exactly `n` fetches in flight,
        /// once every fetch the test holds has reached the server: a top-level
        /// document fetches its icon after its load (html.icon_loading), and
        /// that fetch counts until it ends, on a loaded host later than the
        /// test's next look.
        fn expectInFlight(self: *Self, n: u32) !void {
            self.want_in_flight = n;
            try self.turnUntil("the count of fetches in flight", hasWanted);
        }

        fn hasWanted(self: *Self) anyerror!bool {
            return self.inFlight() == self.want_in_flight;
        }

        /// The tab's document went network-idle after `since_ns`: its last
        /// fetch ended then or later (the quiet's start), it is the document
        /// that loaded, network_almost_idle came no later, and nothing is in
        /// flight.
        fn expectIdleSince(self: *Self, since_ns: i64) !void {
            try self.turnUntil("network_idle", heardIdle);
            const idle = self.heard.idle.?;
            try testing.expect(idle.at_ns >= since_ns);
            try testing.expectEqual(self.heard.dcl.?.document, idle.document.document);
            try testing.expectEqual(self.heard.dcl.?.generation, idle.document.generation);
            const almost = self.heard.almost_idle orelse return error.NoAlmostIdle;
            try testing.expect(almost.at_ns <= idle.at_ns);
            try testing.expectEqual(@as(u32, 1), self.heard.idle_count);
            try testing.expectEqual(@as(u32, 1), self.heard.almost_idle_count);
            try testing.expectEqual(@as(u32, 0), self.inFlight());
        }
    };
}

// ============================================================================
// A page that fetches after its load
// ============================================================================

const after_load_page =
    \\<!doctype html><title>after load</title>
    \\<script>
    \\  // In flight from before DOMContentLoaded to after load.
    \\  fetch('/first').then(r => r.text()).then(t => { window.first = t; });
    \\  addEventListener('load', () => {
    \\    fetch('/second').then(r => r.text()).then(t => { document.title = t; });
    \\  });
    \\</script>
;

const after_load_routes = [_]module1.Route{
    .{ .path = "/page.html", .content_type = "text/html", .body = after_load_page },
    .{ .path = "/first", .content_type = "text/plain", .body = "first", .held = true },
    .{ .path = "/second", .content_type = "text/plain", .body = "second", .held = true },
};

test "a host listener with no DevTools hears network_idle for a page that fetches after its load: 500 ms after its last fetch ended, stamped then" {
    const f = try Fixture(module1).start(&after_load_routes);
    defer f.stop();
    try f.open("http://idle3.test/page.html");
    try f.awaitRequests("/first", 1);
    try f.awaitRequests("/second", 1);
    // The document's two fetches, and not the navigation's own request.
    try f.expectInFlight(2);
    try testing.expect(f.heard.idle == null);
    f.server.release("/first");
    try f.turnUntil("the first fetch ended", struct {
        fn done(self: *Fixture(module1)) anyerror!bool {
            return self.inFlight() == 1;
        }
    }.done);
    try testing.expect(f.heard.idle == null);
    const released = f.now();
    f.server.release("/second");
    try f.expectIdleSince(released);
    // Almost idle (no more than two in flight) began at DOMContentLoaded
    // and came first; idle came after the second fetch ended.
    try testing.expectEqualSlices(u8, "ai", f.heard.order[0..f.heard.order_len]);
    try testing.expect(f.heard.almost_idle.?.at_ns < released);
    const title = try f.inPage("document.title");
    defer testing.allocator.free(title);
    try testing.expectEqualStrings("second", title);
}

// ============================================================================
// Every way a fetch ends lowers the count once
// ============================================================================

const ends_page =
    \\<!doctype html><title>ends</title>
    \\<script>
    \\  window.result = 'pending';
    \\  const controller = new AbortController();
    \\  window.startFailing = () => {
    \\    // Subresource Integrity: a digest no body has - a network error
    \\    // once the body is in (Fetch main fetch step 22).
    \\    fetch('/failing', {integrity: 'sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='}).then(
    \\      () => { window.result = 'resolved'; }, (e) => { window.result = 'failed:' + e.name; });
    \\    return 'ok';
    \\  };
    \\  window.startAborted = () => {
    \\    fetch('/aborted', {signal: controller.signal}).then(
    \\      () => { window.result = 'resolved'; }, (e) => { window.result = 'aborted:' + e.name; });
    \\    return 'ok';
    \\  };
    \\  window.abortIt = () => { controller.abort(); return 'ok'; };
    \\  // Keeps the network busy until the test lets it go, so the quiet the
    \\  // test reads is the one after the fetch it ends.
    \\  fetch('/busy');
    \\</script>
;

const ends_routes = [_]module1.Route{
    .{ .path = "/page.html", .content_type = "text/html", .body = ends_page },
    .{ .path = "/busy", .content_type = "text/plain", .body = "busy", .held = true },
    .{ .path = "/failing", .content_type = "text/plain", .body = "not the digest", .held = true },
    .{ .path = "/aborted", .content_type = "text/plain", .body = "never read", .held = true },
};

fn pageResultIsNot(comptime pending: []const u8) fn (*Fixture(module1)) anyerror!bool {
    return struct {
        fn done(self: *Fixture(module1)) anyerror!bool {
            const answer = try self.inPage("String(window.result)");
            defer testing.allocator.free(answer);
            return !std.mem.eql(u8, answer, pending);
        }
    }.done;
}

test "a fetch that fails ends its count once: the page still goes network-idle" {
    const f = try Fixture(module1).start(&ends_routes);
    defer f.stop();
    try f.open("http://idle3.test/page.html");
    try f.runInPage("startFailing()");
    try f.awaitRequests("/failing", 1);
    try f.expectInFlight(2);
    f.server.release("/failing");
    try f.turnUntil("the failing fetch settled", pageResultIsNot("pending"));
    const answer = try f.inPage("String(window.result)");
    defer testing.allocator.free(answer);
    try testing.expectEqualStrings("failed:TypeError", answer);
    try f.expectInFlight(1);
    const released = f.now();
    f.server.release("/busy");
    try f.expectIdleSince(released);
}

test "an aborted fetch ends its count once: the page still goes network-idle" {
    const f = try Fixture(module1).start(&ends_routes);
    defer f.stop();
    try f.open("http://idle3.test/page.html");
    try f.runInPage("startAborted()");
    try f.awaitRequests("/aborted", 1);
    try f.expectInFlight(2);
    try f.runInPage("abortIt()");
    try f.turnUntil("the aborted fetch settled", pageResultIsNot("pending"));
    const answer = try f.inPage("String(window.result)");
    defer testing.allocator.free(answer);
    try testing.expectEqualStrings("aborted:AbortError", answer);
    try f.expectInFlight(1);
    const released = f.now();
    f.server.release("/busy");
    try f.expectIdleSince(released);
    // The server's answer to the aborted request reaches no count.
    f.server.release("/aborted");
}

const cached_page =
    \\<!doctype html><title>cached</title>
    \\<script>
    \\  window.result = 'pending';
    \\  fetch('/cached').then(r => r.text()).then(t => { window.first = t; });
    \\  window.again = () => {
    \\    fetch('/cached').then(r => r.text()).then(t => { window.result = 'again:' + t; });
    \\    return 'ok';
    \\  };
    \\  fetch('/busy');
    \\</script>
;

const cached_routes = [_]hc1.Route{
    .{ .path = "/page.html", .content_type = "text/html", .body = cached_page, .cache_control = "no-store" },
    .{ .path = "/cached", .body = "from the cache" },
    .{ .path = "/busy", .body = "busy", .cache_control = "no-store", .hold = true },
};

test "a fetch served from the HTTP cache is counted and ends its count once: the page still goes network-idle" {
    const f = try Fixture(hc1).start(&cached_routes);
    defer f.stop();
    try f.open("http://idle3.test/page.html");
    try f.awaitRequests("/busy", 1);
    try f.turnUntil("the first fetch of /cached ended", struct {
        fn done(self: *Fixture(hc1)) anyerror!bool {
            return self.inFlight() == 1;
        }
    }.done);
    try f.runInPage("again()");
    try f.turnUntil("the second fetch settled", struct {
        fn done(self: *Fixture(hc1)) anyerror!bool {
            const answer = try self.inPage("String(window.result)");
            defer testing.allocator.free(answer);
            return !std.mem.eql(u8, answer, "pending");
        }
    }.done);
    const answer = try f.inPage("String(window.result)");
    defer testing.allocator.free(answer);
    try testing.expectEqualStrings("again:from the cache", answer);
    // The second came from the cache: the server answered one.
    try testing.expectEqual(@as(u32, 1), f.server.count("/cached"));
    try f.expectInFlight(1);
    const released = f.now();
    f.server.release();
    try f.expectIdleSince(released);
}

// ============================================================================
// Whose count a fetch is in
// ============================================================================

const framed_page =
    \\<!doctype html><title>framed</title><iframe src="/child.html"></iframe>
;
const child_page =
    \\<!doctype html><title>child</title><script>fetch('/frame-held');</script>
;

const framed_routes = [_]module1.Route{
    .{ .path = "/page.html", .content_type = "text/html", .body = framed_page },
    .{ .path = "/child.html", .content_type = "text/html", .body = child_page },
    .{ .path = "/frame-held", .content_type = "text/plain", .body = "frame", .held = true },
};

test "a frame's fetch is its own document's: removing the frame mid-fetch takes its count with it, and the fetch's end reaches nothing" {
    const f = try Fixture(module1).start(&framed_routes);
    defer f.stop();
    try f.open("http://idle3.test/page.html");
    try f.awaitRequests("/frame-held", 1);
    try testing.expectEqual(@as(usize, 1), f.heard.frame_count);
    const frame = f.heard.frames[0];
    try testing.expectEqual(@as(u32, 1), f.browser.networkRequestsInFlight(frame));
    // The page's own document has nothing in flight.
    try f.expectInFlight(0);
    try f.runInPage("document.querySelector('iframe').remove(); 'ok'");
    try f.turnUntil("the removed frame's count went", struct {
        fn done(self: *Fixture(module1)) anyerror!bool {
            return self.browser.networkRequestsInFlight(self.heard.frames[0]) == 0;
        }
    }.done);
    f.server.release("/frame-held");
    // The page went idle with no wait for its frame's fetch.
    try f.expectIdleSince(0);
}

const leaving_page =
    \\<!doctype html><title>leaving</title>
    \\<script>fetch('/keepalive', {keepalive: true, method: 'POST', body: 'x'}).catch(() => {});</script>
;
const next_page =
    \\<!doctype html><title>next</title>
;

const leaving_routes = [_]module1.Route{
    .{ .path = "/leaving.html", .content_type = "text/html", .body = leaving_page },
    .{ .path = "/next.html", .content_type = "text/html", .body = next_page },
    .{ .path = "/keepalive", .content_type = "text/plain", .body = "", .held = true },
};

test "a keepalive fetch that outlives its document is not the next document's: the next goes network-idle while it is in flight" {
    const f = try Fixture(module1).start(&leaving_routes);
    defer f.stop();
    try f.open("http://idle3.test/leaving.html");
    try f.awaitRequests("/keepalive", 1);
    try f.expectInFlight(1);
    try f.open("http://idle3.test/next.html");
    try f.expectInFlight(0);
    try f.expectIdleSince(0);
    // Still held: the new document's idleness never waited for it.
    try testing.expectEqual(@as(u32, 0), f.server.answered("/keepalive"));
    f.server.release("/keepalive");
}

test "a document with no detector of its own - the tab's about:blank - goes network-idle once a host waits for it" {
    const f = try Fixture(module1).start(&after_load_routes);
    defer f.stop();
    // No navigation: the tab's initial about:blank fires no
    // DOMContentLoaded, so nothing started its detector.
    _ = try f.browser.runEventLoopBlocking(10);
    try testing.expect(f.heard.idle == null);
    const asked = f.now();
    f.browser.requestNetworkIdle(f.tab);
    // Asked twice, it is still one detector.
    f.browser.requestNetworkIdle(f.tab);
    try f.turnUntil("network_idle", Fixture(module1).heardIdle);
    try testing.expect(f.heard.idle.?.at_ns >= asked);
    try testing.expectEqual(@as(u32, 1), f.heard.idle_count);
}

// ============================================================================
// The check's timer: unreferenced
// ============================================================================

fn onFreshThread(comptime body: fn () anyerror!void) !void {
    const Run = struct {
        failure: ?anyerror = null,
        fn thread(self: *@This()) void {
            body() catch |err| {
                self.failure = err;
            };
        }
    };
    var run: Run = .{};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&run});
    thread.join();
    if (run.failure) |err| return err;
}

const is_testing = std.mem.eql(u8, platform.name, "testing");

const Fired = struct {
    fired: bool = false,

    fn fire(data: ?*anyopaque) void {
        const self: *Fired = @ptrCast(@alignCast(data.?));
        self.fired = true;
    }

    fn drop(data: ?*anyopaque) void {
        _ = data;
    }

    fn met(context: *anyopaque) bool {
        const self: *Fired = @ptrCast(@alignCast(context));
        return self.fired;
    }
};

fn realClockFires() !void {
    const b = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer b.deinit();
    const timers = b.event_loop.?.timerInterface() orelse return error.NoTimers;
    var check: Fired = .{};
    try testing.expect(timers.setUnreferencedTimeout(50, Fired.fire, &check, Fired.drop) != 0);
    // A host waiting for what the timer does, on the real clock.
    const outcome = try b.spinEventLoopUntil(.{ .context = &check, .met = Fired.met }, give_up.default_ms);
    try testing.expectEqual(Browser.SpinOutcome.met, outcome);
}

test "a host waiting on the real clock hears an unreferenced timer fire" {
    try onFreshThread(realClockFires);
}

fn untilIdleEnds() !void {
    const b = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    defer b.deinit();
    const loop = b.event_loop orelse return error.NoEventLoop;
    const timers = loop.timerInterface() orelse return error.NoTimers;
    var check: Fired = .{};
    try testing.expect(timers.setUnreferencedTimeout(3_000, Fired.fire, &check, Fired.drop) != 0);
    // Armed, it is no pending work.
    try testing.expect(!loop.hasPendingWork());
    // A loop run until idle with work to do: the work runs, and the loop
    // ends without waiting the 3 s for the unreferenced timer.
    const page = b.current_context orelse return error.NoPage;
    const armed = try page.evaluateScriptToString("globalThis.ran = false; setTimeout(() => { ran = true; }, 0); 'armed'", testing.allocator);
    testing.allocator.free(armed);
    _ = try b.runEventLoopBlocking(give_up.default_ms);
    const ran = try page.evaluateScriptToString("String(ran)", testing.allocator);
    defer testing.allocator.free(ran);
    try testing.expectEqualStrings("true", ran);
    try testing.expect(!check.fired);
}

test "an armed unreferenced timer is no pending work: a loop run until idle ends after its work without waiting for it" {
    try onFreshThread(untilIdleEnds);
}

/// A loop that waits wakes for an unreferenced timer, as for any timer: on
/// a virtual clock a turn that may wait moves the clock to its next wake-up
/// - the page's timer, then the unreferenced one, exactly, in firing order -
/// where a background timer is no wake-up at all, and the wait would run to
/// its give-up limit.
fn virtualClockMoves() !void {
    const b = try Browser.init(testing.allocator, .{ .snapshot_path = "", .platform = .{ .virtual_clock = true } });
    defer b.deinit();
    const loop = b.event_loop orelse return error.NoEventLoop;
    const timers = loop.timerInterface() orelse return error.NoTimers;
    const page = b.current_context orelse return error.NoPage;
    const armed = try page.evaluateScriptToString("globalThis.order = ''; setTimeout(() => { order += 'p'; }, 300); 'armed'", testing.allocator);
    testing.allocator.free(armed);
    const started = loop.nowNs();
    var check: Fired = .{};
    try testing.expect(timers.setUnreferencedTimeout(500, Fired.fire, &check, Fired.drop) != 0);
    const outcome = try b.spinEventLoopUntil(.{ .context = &check, .met = Fired.met }, give_up.default_ms);
    try testing.expectEqual(Browser.SpinOutcome.met, outcome);
    try testing.expectEqual(@as(i64, 500 * std.time.ns_per_ms), loop.nowNs() - started);
    const order = try page.evaluateScriptToString("order", testing.allocator);
    defer testing.allocator.free(order);
    try testing.expectEqualStrings("p", order);
}

test "a waiting loop wakes for an unreferenced timer: a virtual clock moves to it, in firing order with the page's" {
    if (comptime !is_testing) return error.SkipZigTest;
    try onFreshThread(virtualClockMoves);
}

/// A page loaded on a virtual clock arms its network idleness check (its
/// DOMContentLoaded starts the detector): a loop run until idle ends with
/// the clock where its work left it, never moved to the check - not in the
/// turn that ran the last work, nor in an idle one; a host spinning for the
/// milestone moves it there (EventLoop.goal_spins).
fn settledVirtualClockStays() !void {
    const b = try Browser.init(testing.allocator, .{ .snapshot_path = "", .platform = .{ .virtual_clock = true } });
    defer b.deinit();
    const loop = b.event_loop orelse return error.NoEventLoop;
    const tab = b.hostTraversableId() orelse return error.NoPage;
    var heard: Heard = .{ .tab = tab };
    try b.addListener(heard.listener());
    defer b.removeListener(heard.listener());
    try b.navigateWithOptions("http://idle3-virtual.test/page.html", .window, .{ .skip_load = true });
    const page = b.current_context orelse return error.NoPage;
    heard.tab = b.hostTraversableId() orelse return error.NoPage;
    const started = loop.nowNs();
    try page.loadHTML("<!doctype html><title>settled</title><p>x", .{ .base_url = "http://idle3-virtual.test/page.html" });
    _ = try b.runEventLoopBlocking(give_up.default_ms);
    try testing.expect(heard.dcl != null);
    try testing.expect(heard.idle == null);
    try testing.expect(loop.nowNs() - started < 500 * std.time.ns_per_ms);
    // Run until idle again, on a loop with nothing to do: a turn that finds
    // nothing quits, and the clock does not move - not by a nanosecond.
    const settled = loop.nowNs();
    _ = try b.runEventLoopBlocking(give_up.default_ms);
    try testing.expect(!loop.hasPendingWork());
    try testing.expectEqual(settled, loop.nowNs());
    try testing.expect(heard.idle == null);
    // A host waiting for it: the clock moves to the check, which reports the
    // quiet that began at DOMContentLoaded.
    const Idle = struct {
        fn met(context: *anyopaque) bool {
            const h: *Heard = @ptrCast(@alignCast(context));
            return h.idle != null;
        }
    };
    const outcome = try b.spinEventLoopUntil(.{ .context = &heard, .met = Idle.met }, give_up.default_ms);
    try testing.expectEqual(Browser.SpinOutcome.met, outcome);
    try testing.expect(loop.nowNs() - heard.idle.?.at_ns > 500 * std.time.ns_per_ms);
}

test "a page settled on a virtual clock keeps the clock where its work left it; a host waiting for network_idle moves it to the check" {
    if (comptime !is_testing) return error.SkipZigTest;
    try onFreshThread(settledVirtualClockStays);
}
