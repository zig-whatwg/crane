//! A page that exhausts its JavaScript heap crashes its Browser - its
//! renderer - and nothing else: every other Browser of the process keeps
//! loading pages and answering script, and nothing leaks (GH #418, lane
//! oom418).
//!
//! The issue's page (`function step(){ return Promise.resolve().then(step) }
//! step()`) aborted the whole process: "Fatal JavaScript out of memory:
//! Ineffective mark-compacts near heap limit". In Chrome only that tab's
//! renderer process dies (probe tmp/oom418-probe, Chrome 157.0.8103.51:
//! Inspector.targetCrashed, Target.targetCrashed {status "crashed",
//! errorCode 5}; the tabs of other renderers answer on). Crane runs a
//! renderer as a Browser on a thread of its own, so its window agent - every
//! tab and frame of that Browser - is the unit that crashes
//! (HostHooks.scriptExceededMemoryLimit; HTML 8.1.4.5 lets a user agent kill
//! a script past a memory limit).
//!
//! Each test runs two BrowserHosts, each on its own leak-checking allocator
//! (tests/AGENTS.md: a race between Browsers gives each its own): A, made
//! with a small memory limit (BrowserConfig.js_memory_limit), runs the
//! runaway page; B keeps navigating and evaluating the whole time and after.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;
const platform = @import("platform");
const storage = @import("storage");

const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true, .stack_trace_frames = 0 });

const mb = 1024 * 1024;
/// A's limit: a few times what its pages take, so the runaway page reaches
/// it in well under a second.
const memory_limit = 48 * mb;
/// How long A's crash may take to be seen, at most.
const crash_deadline_ms: u64 = 30_000;

fn firstTab(host: *BrowserHost, allocator: std.mem.Allocator) !Browser.TabId {
    const tabs = try host.listTabs(allocator);
    defer Browser.freeTabs(allocator, tabs);
    return tabs[0].id;
}

/// B's step: a page loaded and a script answered - every time.
fn bystanderStep(host: *BrowserHost, allocator: std.mem.Allocator, tab: Browser.TabId, n: usize) !void {
    var buffer: [128]u8 = undefined;
    const url = try std.fmt.bufPrint(&buffer, "data:text/html,<title>b{d}</title><p>bystander", .{n});
    const committed = try host.navigate(allocator, tab, url, .{ .wait = .complete, .timeout_ms = 10_000 });
    allocator.free(committed);
    const result = try host.evaluate(allocator, tab, "document.title + ':' + [1, 2, 3].map((x) => x * 2).join()", .{}, 5_000);
    defer result.deinit(allocator);
    var expected_buffer: [128]u8 = undefined;
    const expected = try std.fmt.bufPrint(&expected_buffer, "{{\"type\":\"string\",\"value\":\"b{d}:2,4,6\"}}", .{n});
    try testing.expectEqualStrings(expected, result.json);
}

/// Whether A still answers script: false once its Browser has ended.
fn answers(host: *BrowserHost, allocator: std.mem.Allocator, tab: Browser.TabId) bool {
    const result = host.evaluate(allocator, tab, "1 + 1", .{}, 1_000) catch return false;
    result.deinit(allocator);
    return true;
}

/// A runs `page`; B runs alongside until A no longer answers, and after.
fn runawayBeside(comptime page: []const u8) !void {
    var gpa_a: LeakChecked = .init;
    defer testing.expect(gpa_a.deinit() == .ok) catch @panic("leak in the crashed Browser");
    var gpa_b: LeakChecked = .init;
    defer testing.expect(gpa_b.deinit() == .ok) catch @panic("leak in the bystander Browser");
    const alloc_a = gpa_a.allocator();
    const alloc_b = gpa_b.allocator();

    const a = try BrowserHost.start(alloc_a, .{ .js_memory_limit = memory_limit });
    defer a.stop();
    const b = try BrowserHost.start(alloc_b, .{});
    defer b.stop();
    const tab_a = try firstTab(a, alloc_a);
    // A second tab of A: every document of the crashed agent goes with it.
    const other_tab_a = try a.createTab(.{});
    const tab_b = try firstTab(b, alloc_b);
    try bystanderStep(b, alloc_b, tab_b, 0);
    try testing.expect(answers(a, alloc_a, other_tab_a));

    // The runaway page; its navigation may never complete (the page's own
    // script runs away while it parses).
    if (a.navigate(alloc_a, tab_a, page, .{ .wait = .none, .timeout_ms = 1_000 })) |url| alloc_a.free(url) else |_| {}

    var n: usize = 1;
    const start = platform.monotonicNow().ns;
    while (answers(a, alloc_a, other_tab_a)) : (n += 1) {
        if (platform.monotonicNow().ns - start > crash_deadline_ms * std.time.ns_per_ms) return error.CrashNotSeen;
        try bystanderStep(b, alloc_b, tab_b, n);
    }
    // A has ended - both its tabs - and says why; B goes on.
    try testing.expect(!answers(a, alloc_a, tab_a));
    try testing.expectEqual(@as(?Browser.CrashReason, .out_of_memory), a.crashReason());
    try testing.expectEqual(@as(?Browser.CrashReason, null), b.crashReason());
    for (0..5) |i| try bystanderStep(b, alloc_b, tab_b, n + i);
}

test "a promise chain that exhausts its Browser's heap crashes that Browser, never the process; another Browser loads and answers throughout" {
    try runawayBeside("data:text/html,<title>runaway</title><script>function step() { return Promise.resolve().then(step) } step()</script>");
}

test "an array that grows without bound crashes its Browser the same way" {
    try runawayBeside("data:text/html,<title>runaway</title><script>const keep = []; for (let i = 0; ; i++) keep.push({ i, s: 'x' + i });</script>");
}

test "a dedicated worker that exhausts its heap is killed alone: its page and its Browser run on" {
    // [ruling oom418-1] R2: HTML "kill a worker" for the worker (Node's
    // model), never its owner's Browser or the process. The worker gets the
    // Browser's memory limit (BrowserConfig.js_memory_limit), as every
    // isolate of a Chrome renderer gets --js-flags'.
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{ .js_memory_limit = memory_limit });
    defer host.stop();
    const tab = try firstTab(host, allocator);
    const started = try host.evaluate(allocator, tab,
        \\globalThis.w = new Worker(URL.createObjectURL(new Blob(["postMessage('up'); const keep = []; for (let i = 0; ; i++) keep.push({ i, s: 'x' + i });"])));
        \\globalThis.up = new Promise((resolve) => { w.onmessage = (e) => resolve(e.data); });
        \\up
    , .{ .await_promise = true }, 10_000);
    defer started.deinit(allocator);
    try testing.expectEqualStrings("{\"type\":\"string\",\"value\":\"up\"}", started.json);
    // The worker runs away on its own thread; the page answers throughout,
    // and its Browser never crashes.
    const deadline = platform.monotonicNow().ns + 3 * std.time.ns_per_s;
    var n: u32 = 0;
    while (platform.monotonicNow().ns < deadline) : (n += 1) {
        const result = try host.evaluate(allocator, tab, "[1, 2, 3].map((x) => x * 2).join()", .{}, 5_000);
        defer result.deinit(allocator);
        try testing.expectEqualStrings("{\"type\":\"string\",\"value\":\"2,4,6\"}", result.json);
        try testing.expectEqual(@as(?Browser.CrashReason, null), host.crashReason());
    }
    try testing.expect(n > 0);
}

/// Script on a Browser's own thread (`BrowserHost.call`), its page made on an
/// http origin first when `html` is given (conc1_profile_storage_checkpoint_
/// test's shape): `source`'s completion value as a boolean.
const StorageJob = struct {
    source: []const u8 = "true",
    html: ?[]const u8 = null,
    result: bool = false,
    failure: ?anyerror = null,

    const page_url = "http://127.0.0.1/page.html";

    fn run(ctx: ?*anyopaque, b: *Browser) void {
        const self: *StorageJob = @ptrCast(@alignCast(ctx.?));
        self.steps(b) catch |err| {
            self.failure = err;
        };
    }

    fn steps(self: *StorageJob, b: *Browser) !void {
        if (self.html) |html| {
            try b.navigateWithOptions(page_url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML(html, .{ .base_url = page_url });
        }
        const page = b.current_context orelse return error.NoPage;
        const text = try page.evaluateScriptToString(self.source, testing.allocator);
        defer testing.allocator.free(text);
        self.result = std.mem.eql(u8, text, "true");
    }
};

fn storageCall(host: *BrowserHost, job: *StorageJob) !void {
    try host.call(job, StorageJob.run);
    if (job.failure) |err| return err;
}

test "a crashed Browser's localStorage writes of its crashing task are lost, its earlier tasks' kept, as a crashed renderer's (no storage checkpoint for a killed agent)" {
    // [ruling oom418-4]: a task's end runs its storage checkpoint after its
    // microtask checkpoint (conc1 #413-5b), and never a killed agent's; the
    // crashed Browser's end writes nothing either.
    const profile = try browser_mod.Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile, .js_memory_limit = memory_limit });
    var a_stopped = false;
    defer if (!a_stopped) a.stop();
    const b = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
    defer b.stop();
    var open_a: StorageJob = .{ .html = "<!doctype html><body></body>" };
    try storageCall(a, &open_a);
    var open_b: StorageJob = .{ .html = "<!doctype html><body></body>" };
    try storageCall(b, &open_b);
    // A task that ends: its write reaches the Profile's area.
    var kept: StorageJob = .{ .source = "localStorage.setItem('kept', '1'); true" };
    try storageCall(a, &kept);
    var settle: StorageJob = .{};
    try storageCall(a, &settle);
    // The crashing task: its write is made, then its script runs away.
    var lost: StorageJob = .{ .source = "localStorage.setItem('lost', '1'); const keep = []; for (let i = 0; ; i++) keep.push({ i, s: 'x' + i });" };
    a.call(&lost, StorageJob.run) catch {};
    const start = platform.monotonicNow().ns;
    while (a.crashReason() == null) {
        if (platform.monotonicNow().ns - start > crash_deadline_ms * std.time.ns_per_ms) return error.CrashNotSeen;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    // The crashed Browser's whole end - its scope, and the cached areas with
    // it - before the read: that end writes nothing either. (Read at once,
    // the end raced the read, and the areas' teardown applied the crashing
    // task's write in the runs where it came first: a Linux verify run's
    // alone launch.)
    a.stop();
    a_stopped = true;
    var read_kept: StorageJob = .{ .source = "localStorage.getItem('kept') === '1'" };
    try storageCall(b, &read_kept);
    try testing.expect(read_kept.result);
    var read_lost: StorageJob = .{ .source = "localStorage.getItem('lost') === null" };
    try storageCall(b, &read_lost);
    try testing.expect(read_lost.result);
    // B read its own cached copy of the area, which it loaded for the
    // storage event of A's 'kept' (the event's storageArea); the Profile's
    // area itself - what a Browser that loads it now reads - must hold the
    // same.
    try expectShared(profile, "kept", "1");
    try expectShared(profile, "lost", null);
}

// ---------------------------------------------------------------------------
// After the kill nothing of the crashed Browser runs, and nothing of its
// crashing task's localStorage reaches its Profile (the storage test's flake,
// escalated 2026-12-13): each path injected, so each run is the same.
// ---------------------------------------------------------------------------

/// The storage key of `StorageJob.page_url`'s documents (origin and top-level
/// site http://127.0.0.1). Every test that reads 'lost' reads 'kept' too, so
/// a wrong key cannot pass for a write that is missing.
const page_key = storage.StorageKey.initBorrowed("http://127.0.0.1", "http://127.0.0.1", false);

fn sharedStorageOf(profile: *browser_mod.Profile) !*storage.UserAgentStorage {
    return profile.scope.existing(storage.UserAgentStorage) orelse error.NoSharedStorage;
}

/// `name`'s value in `profile`'s shared localStorage area of the page's key,
/// read under the area's lock - what a Browser that loads the area now
/// reads, no Browser's cached copy between - is `expected` (null: absent).
fn expectShared(profile: *browser_mod.Profile, name: []const u8, expected: ?[]const u8) !void {
    const shared = try sharedStorageOf(profile);
    var map = std.StringHashMap([]u8).init(testing.allocator);
    defer {
        var it = map.iterator();
        while (it.next()) |entry| {
            testing.allocator.free(entry.key_ptr.*);
            testing.allocator.free(entry.value_ptr.*);
        }
        map.deinit();
    }
    if (!try storage.standard.copyLocalArea(shared, page_key, &map, testing.allocator)) return error.NoStorageKey;
    try testing.expectEqualStrings(expected orelse "(absent)", map.get(name) orelse "(absent)");
}

/// The page key's shared bottle's committed bytes - what it stores and what
/// every Browser has reserved in it - which a write past its Browser's
/// reservation is checked against (storage.CachedAreas.reserve).
fn committedBytes(profile: *browser_mod.Profile) !u64 {
    const shared = try sharedStorageOf(profile);
    shared.lock();
    defer shared.unlock();
    const bottle = (try shared.localBottleLocked(page_key)) orelse return error.NoStorageKey;
    return bottle.estimateUsage() + bottle.reserved;
}

/// Run `body` on a thread of its own: a test that makes a Browser on its own
/// thread, with no BrowserHost, starts it there (tests/AGENTS.md: a test
/// that needs a fresh per-thread state).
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

/// A Browser this thread drives - the test turns its loop - with A's memory
/// limit, its page made on `StorageJob.page_url`.
fn openDirect(profile: ?*browser_mod.Profile) !*Browser {
    const b = try Browser.init(testing.allocator, .{ .snapshot_path = "", .profile = profile, .js_memory_limit = memory_limit });
    errdefer b.deinit();
    try b.navigateWithOptions(StorageJob.page_url, .window, .{ .skip_load = true });
    const page = b.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><body></body>", .{ .base_url = StorageJob.page_url });
    return b;
}

/// `source` on `b`'s page, outside a task, then the end of a task: one turn
/// of the loop, whose first step it is (EventLoop.runOnceBlocking step 1) -
/// its localStorage writes reach the Profile's area there.
fn writeAndEnd(b: *Browser, source: []const u8) !void {
    const page = b.current_context orelse return error.NoPage;
    const text = try page.evaluateScriptToString(source, testing.allocator);
    testing.allocator.free(text);
    _ = try b.runEventLoopBlocking(10);
}

/// A page's script that reaches the memory limit: its array grows without
/// bound.
const runaway_source = "const keep = []; for (let i = 0; ; i++) keep.push({ i, s: 'x' + i });";

/// A task (or a timer's callback) that runs `source` on its Browser's page.
const ScriptTask = struct {
    browser: *Browser,
    source: []const u8,

    fn run(data: ?*anyopaque) void {
        const self: *ScriptTask = @ptrCast(@alignCast(data.?));
        const page = self.browser.current_context orelse return;
        const text = page.evaluateScriptToString(self.source, testing.allocator) catch return;
        testing.allocator.free(text);
    }
};

/// A task (or a timer's callback) that records that it ran.
const Recorder = struct {
    ran: bool = false,

    fn run(data: ?*anyopaque) void {
        const self: *Recorder = @ptrCast(@alignCast(data.?));
        self.ran = true;
    }
};

fn dropNothing(_: ?*anyopaque) void {}

/// The task whose script kills the agent and `then` after it, posted by a
/// task of the loop's own queue: only a drain (EventLoop.runOnceBlocking
/// step 2) runs a queued task, and step 3b takes what was posted meanwhile
/// as one batch (EventLoop.runPostedWith) - so they run in one batch, in
/// that order, whatever the timing. `urgent`: posted urgent instead
/// (TaskSink.postUrgent), which the drain takes at the boundary after its
/// last task and runs between tasks, in order (EventLoop.runBetweenTasks).
const PostedTogether = struct {
    browser: *Browser,
    killer: *ScriptTask,
    then: union(enum) { recorder: *Recorder, critical_pressure },
    urgent: bool = false,

    fn queue(self: *PostedTogether) void {
        self.browser.event_loop.?.eventLoop().queueTask(.{ .callback = run, .context = self, .source = .internal });
    }

    fn run(data: ?*anyopaque) void {
        const self: *PostedTogether = @ptrCast(@alignCast(data.?));
        self.post(ScriptTask.run, self.killer);
        switch (self.then) {
            .recorder => |recorder| self.post(Recorder.run, recorder),
            // A critical memory-pressure event from the Browser's platform:
            // its PlatformEvents posts the collection (a full GC), the
            // release, and the eviction of the cached storage areas no
            // Storage object uses.
            .critical_pressure => {
                const events = browser_mod.platform_events.of(self.browser.scope) orelse return;
                const sink = events.eventSink();
                const event: platform.PlatformEvent = .{ .kind = .memory_pressure, .memory_pressure = .critical };
                sink.post(sink.context, &event);
            },
        }
    }

    fn post(self: *PostedTogether, task: *const fn (?*anyopaque) void, data: *anyopaque) void {
        const sink = self.browser.event_loop.?.taskSink();
        if (self.urgent) {
            _ = sink.postUrgent(.{ .run = task, .drop = dropNothing, .data = data, .source = .internal });
        } else {
            _ = sink.post(.{ .run = task, .drop = dropNothing, .data = data, .source = .internal });
        }
    }
};

/// Turn `b`'s loop until its agent is killed (Browser.crashed).
fn turnUntilCrashed(b: *Browser) !void {
    const start = platform.monotonicNow().ns;
    while (b.crashed() == null) {
        if (platform.monotonicNow().ns - start > crash_deadline_ms * std.time.ns_per_ms) return error.CrashNotSeen;
        _ = try b.runEventLoopBlocking(50);
    }
}

fn afterTheKill(urgent: bool) !void {
    const b = try openDirect(null);
    defer b.deinit();
    var killer: ScriptTask = .{ .browser = b, .source = runaway_source };
    var recorder: Recorder = .{};
    var together: PostedTogether = .{ .browser = b, .killer = &killer, .then = .{ .recorder = &recorder }, .urgent = urgent };
    together.queue();
    try turnUntilCrashed(b);
    try testing.expect(!recorder.ran);
}

fn postedAfterTheKill() !void {
    try afterTheKill(false);
}

test "a task posted in one batch with the one whose script reaches the memory limit, after it, never runs: the crashed Browser's loop runs nothing more" {
    try onFreshThread(postedAfterTheKill);
}

fn urgentAfterTheKill() !void {
    try afterTheKill(true);
}

test "an urgent command queued behind the one whose script reaches the memory limit never runs" {
    try onFreshThread(urgentAfterTheKill);
}

fn timerAfterTheKill() !void {
    const b = try openDirect(null);
    defer b.deinit();
    const timers = b.event_loop.?.timer_manager orelse return error.NoTimers;
    var killer: ScriptTask = .{ .browser = b, .source = runaway_source };
    var recorder: Recorder = .{};
    // Both due at the loop's next poll (EventLoop.runOnceBlocking step 4),
    // the killer first: its deadline is no later and its id smaller.
    if (timers.setTimeout(0, ScriptTask.run, &killer) == 0) return error.TimerNotArmed;
    if (timers.setTimeout(0, Recorder.run, &recorder) == 0) return error.TimerNotArmed;
    try turnUntilCrashed(b);
    try testing.expect(!recorder.ran);
}

test "a timer due with the one whose callback reaches the memory limit never fires" {
    try onFreshThread(timerAfterTheKill);
}

fn pressureAfterTheKill() !void {
    const profile = try browser_mod.Profile.create(testing.allocator, .{});
    defer profile.release();
    const b = try openDirect(profile);
    defer b.deinit();
    try writeAndEnd(b, "localStorage.setItem('kept', '1'); true");
    try expectShared(profile, "kept", "1");
    var killer: ScriptTask = .{ .browser = b, .source = "localStorage.setItem('lost', '1'); " ++ runaway_source };
    var together: PostedTogether = .{ .browser = b, .killer = &killer, .then = .critical_pressure };
    together.queue();
    try turnUntilCrashed(b);
    // After the kill and whatever the pressure event's tasks did, before the
    // end.
    try expectShared(profile, "kept", "1");
    try expectShared(profile, "lost", null);
}

test "a critical memory-pressure event right after the kill - its GC, then its eviction of unused cached areas - writes none of the killed task's localStorage" {
    try onFreshThread(pressureAfterTheKill);
}

fn crashedEnd() !void {
    const profile = try browser_mod.Profile.create(testing.allocator, .{});
    defer profile.release();
    const b = try openDirect(profile);
    var ended = false;
    defer if (!ended) b.deinit();
    try writeAndEnd(b, "localStorage.setItem('kept', '1'); true");
    // The crashing task, from the loop's own queue: its write, then its
    // runaway.
    var killer: ScriptTask = .{ .browser = b, .source = "localStorage.setItem('lost', '1'); " ++ runaway_source };
    b.event_loop.?.eventLoop().queueTask(.{ .callback = ScriptTask.run, .context = &killer, .source = .internal });
    try turnUntilCrashed(b);
    // Before the end: the task's end wrote nothing.
    try expectShared(profile, "kept", "1");
    try expectShared(profile, "lost", null);
    ended = true;
    b.deinit();
    // After it.
    try expectShared(profile, "kept", "1");
    try expectShared(profile, "lost", null);
}

test "a crashed Browser's end writes none of its crashing task's localStorage: read after the end, the Profile's area holds the earlier task's write alone" {
    try onFreshThread(crashedEnd);
}

fn crashedReservations() !void {
    const profile = try browser_mod.Profile.create(testing.allocator, .{});
    defer profile.release();
    const b = try openDirect(profile);
    var ended = false;
    defer if (!ended) b.deinit();
    try writeAndEnd(b, "localStorage.setItem('kept', '1'); true");
    try expectShared(profile, "kept", "1");
    const before = try committedBytes(profile);
    // The crashing task: a write, which reserves room in the shared bottle,
    // then its runaway.
    var killer: ScriptTask = .{ .browser = b, .source = "localStorage.setItem('lost', 'x'.repeat(1000)); " ++ runaway_source };
    b.event_loop.?.eventLoop().queueTask(.{ .callback = ScriptTask.run, .context = &killer, .source = .internal });
    try turnUntilCrashed(b);
    try testing.expectEqual(before, try committedBytes(profile));
    ended = true;
    b.deinit();
    try testing.expectEqual(before, try committedBytes(profile));
}

test "a crashed Browser's localStorage reservations go back to its Profile's bottle: what the bottle holds and has reserved is as before the crashing task, after the kill and after the end" {
    try onFreshThread(crashedReservations);
}
