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
const host_events = browser_mod.host_events;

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

/// Whether A answers script within a second: false once its Browser has
/// ended - and while its thread is busy for longer, which is no crash.
fn answers(host: *BrowserHost, allocator: std.mem.Allocator, tab: Browser.TabId) bool {
    const result = host.evaluate(allocator, tab, "1 + 1", .{}, 1_000) catch return false;
    result.deinit(allocator);
    return true;
}

/// A runs `page`; B runs alongside until A has crashed, and after.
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

    // B steps until A has crashed. The crash is A's host's word for it
    // (crashReason), never an evaluation that timed out: A's thread is busy
    // in the runaway, which can outlast an evaluation's second - a
    // ThreadSanitizer build on a loaded host did (Linux verify, 3ce9b5272).
    var n: usize = 1;
    const start = platform.monotonicNow().ns;
    while (a.crashReason() == null) : (n += 1) {
        if (platform.monotonicNow().ns - start > crash_deadline_ms * std.time.ns_per_ms) return error.CrashNotSeen;
        try bystanderStep(b, alloc_b, tab_b, n);
    }
    // A has ended - both its tabs - and says why; B goes on.
    try testing.expectEqual(@as(?Browser.CrashReason, .out_of_memory), a.crashReason());
    try testing.expect(!answers(a, alloc_a, tab_a));
    try testing.expect(!answers(a, alloc_a, other_tab_a));
    try testing.expectEqual(@as(?Browser.CrashReason, null), b.crashReason());
    for (0..5) |i| try bystanderStep(b, alloc_b, tab_b, n + i);
}

test "a promise chain that exhausts its Browser's heap crashes that Browser, never the process; another Browser loads and answers throughout" {
    try runawayBeside("data:text/html,<title>runaway</title><script>function step() { return Promise.resolve().then(step) } step()</script>");
}

test "an array that grows without bound crashes its Browser the same way" {
    try runawayBeside("data:text/html,<title>runaway</title><script>const keep = []; for (let i = 0; ; i++) keep.push({ i, s: 'x' + i });</script>");
}

test "a runaway that holds its Browser's thread for longer than an evaluation waits still crashes it, and only the crash ends the bystander's watch" {
    // A's thread is busy for 2.5 s before the heap fills: every evaluation
    // of A times out meanwhile, as one did when a ThreadSanitizer build on a
    // loaded host slowed the plain runaway (Linux verify, 3ce9b5272).
    try runawayBeside("data:text/html,<title>runaway</title><script>const until = Date.now() + 2500; while (Date.now() < until) {} const keep = []; for (let i = 0; ; i++) keep.push({ i, s: 'x' + i });</script>");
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

/// Script on a Browser's own thread (`BrowserHost.call`), in the page
/// `openPage` made on an http origin: `source`'s completion value as a
/// boolean.
const StorageJob = struct {
    source: []const u8 = "true",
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

/// `host`'s Browser shows a page at `StorageJob.page_url`, made from an empty
/// document, once this returns: its document committed and its load event
/// ran. `hold`: the adversary of the test that proves it waits
/// (`CommitHold`), null everywhere else.
///
/// The command (`PageOpen.start`) only starts the page's navigation: its job
/// runs inside a task of the Browser's loop, where Context.loadHTML does not
/// spin the loop ("A load asked for from inside a task of the page's loop ...
/// only starts the navigation: its tasks run after the one that asked",
/// Context.loadByNavigating), and the commit is a later step. A command
/// posted before that step runs ran in the initial about:blank document,
/// whose opaque origin has no storage key, so its localStorage threw
/// SecurityError (HTML 12.2.3 step 3) - GH #442, on a loaded host. So the
/// command's job listens to the Browser's navigation milestones
/// (host_events `navigation`), and this thread waits on the futex the page's
/// load sets - no sleep, the deadline a failure guard only - then takes the
/// listener off with one more command, after which every later command runs
/// in the page.
fn openPage(host: *BrowserHost, hold: ?*CommitHold) !void {
    var open: PageOpen = .{};
    try host.call(&open, PageOpen.start);
    defer if (open.listening) host.call(&open, PageOpen.stop) catch {};
    if (open.failure) |err| return err;
    if (hold) |adversary| {
        adversary.opener_waiting.store(1, .release);
        testing.io.futexWake(u32, &adversary.opener_waiting.raw, std.math.maxInt(u32));
    }
    try open.waitForLoad();
}

/// `openPage`'s command and its listener. The listener runs on the Browser's
/// thread; `state` is the futex word the test thread waits on.
const PageOpen = struct {
    /// The fresh traversable the command made (Browser thread).
    navigable: u64 = 0,
    /// The listener is on the Browser's list: `stop` takes it off.
    listening: bool = false,
    failure: ?anyerror = null,
    /// The document the page's navigation committed at `StorageJob.page_url`,
    /// and its slab generation (the Browser's thread only).
    committed: ?*anyopaque = null,
    committed_generation: u64 = 0,
    state: std.atomic.Value(u32) = .init(loading),

    const loading: u32 = 0;
    const loaded: u32 = 1;
    /// The navigation ended without the page: aborted, or an error page.
    const not_shown: u32 = 2;

    /// The most a page's load may take: a guard only.
    const load_guard_ms: u64 = 30_000;

    fn listener(self: *PageOpen) host_events.Listener {
        return .{ .context = self, .on_event = onEvent };
    }

    fn start(ctx: ?*anyopaque, b: *Browser) void {
        const self: *PageOpen = @ptrCast(@alignCast(ctx.?));
        self.startSteps(b) catch |err| {
            self.failure = err;
        };
    }

    fn startSteps(self: *PageOpen, b: *Browser) !void {
        try b.navigateWithOptions(StorageJob.page_url, .window, .{ .skip_load = true });
        const page = b.current_context orelse return error.NoPage;
        const traversable = page.browsing_context orelse return error.NoPage;
        self.navigable = traversable.id;
        try b.addListener(self.listener());
        self.listening = true;
        try page.loadHTML("<!doctype html><body></body>", .{ .base_url = StorageJob.page_url });
    }

    fn stop(ctx: ?*anyopaque, b: *Browser) void {
        const self: *PageOpen = @ptrCast(@alignCast(ctx.?));
        b.removeListener(self.listener());
    }

    fn onEvent(context: *anyopaque, event: *const host_events.Event) void {
        const self: *PageOpen = @ptrCast(@alignCast(context));
        const milestone = switch (event.*) {
            .navigation => |milestone| milestone,
            else => return,
        };
        if (milestone.navigable_id != self.navigable) return;
        switch (milestone.event) {
            .committed => |committed| {
                // The traversable's initial about:blank, made with it.
                if (committed.kind == .initialization) return;
                if (committed.error_page or !std.mem.eql(u8, committed.url, StorageJob.page_url)) return self.finish(not_shown);
                self.committed = committed.document.document;
                self.committed_generation = committed.document.generation;
            },
            .load => |load| if (self.committed) |document| {
                if (document == load.document.document and self.committed_generation == load.document.generation) self.finish(loaded);
            },
            .aborted => self.finish(not_shown),
            else => {},
        }
    }

    fn finish(self: *PageOpen, state: u32) void {
        self.state.store(state, .release);
        testing.io.futexWake(u32, &self.state.raw, std.math.maxInt(u32));
    }

    /// Until the page's load, woken by `finish`.
    fn waitForLoad(self: *PageOpen) !void {
        const deadline = platform.monotonicNow().ns + load_guard_ms * std.time.ns_per_ms;
        while (self.state.load(.acquire) == loading) {
            if (platform.monotonicNow().ns >= deadline) return error.PageNotLoaded;
            const slice: std.Io.Timeout = .{ .duration = .{ .raw = .fromMilliseconds(100), .clock = .awake } };
            testing.io.futexWaitTimeout(u32, &self.state.raw, loading, slice) catch {};
        }
        if (self.state.load(.acquire) != loaded) return error.PageNotShown;
    }
};

/// A Browser thread that gets to its page's commit late, made deterministic
/// (GH #442): a listener of the Browser's navigation milestones (host_events
/// `navigation`) holds the thread at the page's `ready_to_commit` until
/// another command has been posted to the Browser - the next command, which
/// a loaded host lets the test thread post before the Browser's thread runs
/// the commit - or until the opener waits for the page (`openPage`).
const CommitHold = struct {
    /// The Browser it listens to (`add`, on its thread).
    browser: ?*Browser = null,
    /// Set by `openPage` as it starts waiting for the page; the hold's wake.
    opener_waiting: std.atomic.Value(u32) = .init(0),
    /// It heard the page's ready_to_commit (the Browser's thread; read after
    /// a later command on it).
    saw_ready: bool = false,
    /// Nothing ended the hold within `hold_guard_ms`: a failure.
    expired: bool = false,

    /// The most the hold lasts: a guard only - a command or the opener's
    /// wait ends it at once.
    const hold_guard_ms: u64 = 10_000;

    fn listener(self: *CommitHold) host_events.Listener {
        return .{ .context = self, .on_event = onEvent };
    }

    fn add(ctx: ?*anyopaque, b: *Browser) void {
        const self: *CommitHold = @ptrCast(@alignCast(ctx.?));
        self.browser = b;
        b.addListener(self.listener()) catch {};
    }

    fn remove(ctx: ?*anyopaque, b: *Browser) void {
        const self: *CommitHold = @ptrCast(@alignCast(ctx.?));
        b.removeListener(self.listener());
    }

    fn onEvent(context: *anyopaque, event: *const host_events.Event) void {
        const self: *CommitHold = @ptrCast(@alignCast(context));
        const milestone = switch (event.*) {
            .navigation => |milestone| milestone,
            else => return,
        };
        const ready = switch (milestone.event) {
            .ready_to_commit => |ready| ready,
            else => return,
        };
        if (!std.mem.eql(u8, ready.url, StorageJob.page_url)) return;
        self.saw_ready = true;
        const sink = self.browser.?.event_loop.?.taskSink();
        const deadline = platform.monotonicNow().ns + hold_guard_ms * std.time.ns_per_ms;
        // Each millisecond the sink is looked at: a post wakes no futex the
        // hold can wait on, the opener's wait does.
        while (!sink.hasPosted() and self.opener_waiting.load(.acquire) == 0) {
            if (platform.monotonicNow().ns >= deadline) {
                self.expired = true;
                return;
            }
            const slice: std.Io.Timeout = .{ .duration = .{ .raw = .fromMilliseconds(1), .clock = .awake } };
            testing.io.futexWaitTimeout(u32, &self.opener_waiting.raw, 0, slice) catch {};
        }
    }
};

test "a page opened on a Browser's thread is the one its next command runs in, however late that thread gets to the page's commit" {
    // GH #442: a command's job runs inside a task of the Browser's loop,
    // where Context.loadHTML only starts the navigation - its commit is a
    // later step. On a loaded host the test thread's next command reached
    // the Browser before it, and ran in the initial about:blank document,
    // whose opaque origin has no storage key: localStorage threw
    // SecurityError (HTML 12.2.3 step 3). The hold makes that order happen
    // every run.
    const profile = try browser_mod.Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
    defer a.stop();
    var hold: CommitHold = .{};
    try a.call(&hold, CommitHold.add);
    defer a.call(&hold, CommitHold.remove) catch {};
    try openPage(a, &hold);
    var next: StorageJob = .{ .source = "localStorage.setItem('kept', '1'); location.href === '" ++ StorageJob.page_url ++ "'" };
    try storageCall(a, &next);
    try testing.expect(next.result);
    try testing.expect(hold.saw_ready);
    try testing.expect(!hold.expired);
}

test "a crashed Browser's localStorage writes - its earlier tasks' and its crashing task's before the kill - reach its Profile and the other Browsers, as the browsers keep a dead renderer's writes" {
    // [ruling oom418-18]: the killed task's end runs its storage checkpoint
    // (Zig only), which applies its writes to the Profile's area and tells
    // the other Browsers while A still hears; Chrome's and Safari's web
    // processes send each write at the call, so a renderer that dies after
    // it does not undo it (EventLoop.endOfTask).
    const profile = try browser_mod.Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile, .js_memory_limit = memory_limit });
    var a_stopped = false;
    defer if (!a_stopped) a.stop();
    const b = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
    defer b.stop();
    try openPage(a, null);
    try openPage(b, null);
    // A task that ends: its write reaches the Profile's area.
    var kept: StorageJob = .{ .source = "localStorage.setItem('kept', '1'); true" };
    try storageCall(a, &kept);
    // The crashing task: its write, then its runaway.
    var crashing: StorageJob = .{ .source = before_and_runaway };
    a.call(&crashing, StorageJob.run) catch {};
    const start = platform.monotonicNow().ns;
    while (a.crashReason() == null) {
        if (platform.monotonicNow().ns - start > crash_deadline_ms * std.time.ns_per_ms) return error.CrashNotSeen;
        std.Io.sleep(testing.io, .fromMilliseconds(20), .awake) catch {};
    }
    // As soon as the crash is seen: the killed task's end applied the write
    // and told B before A's thread left its loop.
    try expectStored(profile, b);
    // And after the crashed Browser's whole end, which takes nothing back.
    a.stop();
    a_stopped = true;
    try expectStored(profile, b);
}

// ---------------------------------------------------------------------------
// After the kill nothing more of the crashed Browser runs, and what its
// script wrote before the kill reaches its Profile and the other Browsers,
// whichever step of its loop the kill ended (the storage test's flake,
// escalated 2026-12-13: each path made deterministic).
// ---------------------------------------------------------------------------

/// The storage key of `StorageJob.page_url`'s documents (origin and top-level
/// site http://127.0.0.1). Every read below reads 'kept' too, so a wrong key
/// fails at once.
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

/// A's earlier task's write ('kept') and its crashing task's write before
/// the kill ('before') are in the Profile's area, and B reads both - from
/// its own cached copy, which A's checkpoint told, or from the area itself.
fn expectStored(profile: *browser_mod.Profile, b: *BrowserHost) !void {
    try expectShared(profile, "kept", "1");
    try expectShared(profile, "before", "1");
    var read: StorageJob = .{ .source = "localStorage.getItem('kept') === '1' && localStorage.getItem('before') === '1'" };
    try storageCall(b, &read);
    try testing.expect(read.result);
}

/// What the page key's shared bottle stores and what every Browser has
/// reserved in it (storage.CachedAreas.reserve), in bytes.
const BottleBytes = struct { stored: u64, reserved: u64 };

fn bottleBytes(profile: *browser_mod.Profile) !BottleBytes {
    const shared = try sharedStorageOf(profile);
    shared.lock();
    defer shared.unlock();
    const bottle = (try shared.localBottleLocked(page_key)) orelse return error.NoStorageKey;
    return .{ .stored = bottle.estimateUsage(), .reserved = bottle.reserved };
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

/// `source` on `b`'s page, outside a task, then the end of a task: exactly
/// one turn of the loop, whose first step it is (EventLoop.runOnceBlocking
/// step 1: the microtask checkpoint, then the storage checkpoint) - its
/// localStorage writes reach the Profile's area there, and its reservations
/// go back.
///
/// One turn, and no deadline (GH #444): this ended with
/// Browser.runEventLoopBlocking(10), a wall-time wait that then checked its
/// deadline before its first turn, so a thread that lost 10 ms between the
/// wait's first clock read and that check ran no turn, and the write's
/// reservation (the coalesced record's 64 KiB slack plus 'kept'='1') was
/// still held when the test read the bottle - once in about 20,000 loaded
/// runs. The wait now runs its first turn first; this helper needs no wait
/// at all. A turn that returns before its first step - a killed or frozen
/// loop - ends no task, and says so here instead of in the bottle.
fn writeAndEnd(b: *Browser, source: []const u8) !void {
    const page = b.current_context orelse return error.NoPage;
    const text = try page.evaluateScriptToString(source, testing.allocator);
    testing.allocator.free(text);
    const loop = b.event_loop orelse return error.NoEventLoop;
    const turns = loop.turns;
    _ = loop.runOnceBlocking(0);
    if (loop.turns == turns) return error.NoTurnRan;
}

/// A page's script that reaches the memory limit: its array grows without
/// bound.
const runaway_source = "const keep = []; for (let i = 0; ; i++) keep.push({ i, s: 'x' + i });";
/// The crashing task's script: a write before its kill, then the runaway.
const before_and_runaway = "localStorage.setItem('before', '1'); " ++ runaway_source;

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

/// The Profile two Browsers share: A, driven on this thread with the memory
/// limit (`openDirect`), and B, a bystander on its own thread
/// (BrowserHost), each with its page open, and A's 'kept' written by a task
/// that ended - which B heard.
const Pair = struct {
    profile: *browser_mod.Profile,
    a: *Browser,
    a_ended: bool = false,
    b: *BrowserHost,

    fn open() !Pair {
        const profile = try browser_mod.Profile.create(testing.allocator, .{});
        errdefer profile.release();
        const b = try BrowserHost.start(testing.allocator, .{ .snapshot_path = "", .profile = profile });
        errdefer b.stop();
        try openPage(b, null);
        const a = try openDirect(profile);
        errdefer a.deinit();
        try writeAndEnd(a, "localStorage.setItem('kept', '1'); true");
        return .{ .profile = profile, .a = a, .b = b };
    }

    fn close(self: *Pair) void {
        if (!self.a_ended) self.a.deinit();
        self.b.stop();
        self.profile.release();
    }

    /// After the kill, then after A's whole end: what A wrote before the
    /// kill is stored, and B reads it.
    fn expectStoredAfterKill(self: *Pair) !void {
        try expectStored(self.profile, self.b);
        self.a_ended = true;
        self.a.deinit();
        try expectStored(self.profile, self.b);
    }
};

fn afterTheKill(urgent: bool) !void {
    var pair = try Pair.open();
    defer pair.close();
    var killer: ScriptTask = .{ .browser = pair.a, .source = before_and_runaway };
    var recorder: Recorder = .{};
    var together: PostedTogether = .{ .browser = pair.a, .killer = &killer, .then = .{ .recorder = &recorder }, .urgent = urgent };
    together.queue();
    try turnUntilCrashed(pair.a);
    try testing.expect(!recorder.ran);
    try pair.expectStoredAfterKill();
}

fn postedAfterTheKill() !void {
    try afterTheKill(false);
}

test "a task posted in one batch with the one whose script reaches the memory limit never runs after it; the killer's write before the kill is stored and told" {
    try onFreshThread(postedAfterTheKill);
}

fn urgentAfterTheKill() !void {
    try afterTheKill(true);
}

test "an urgent command queued behind the one whose script reaches the memory limit never runs; the killer's write before the kill is stored and told" {
    try onFreshThread(urgentAfterTheKill);
}

fn timerAfterTheKill() !void {
    var pair = try Pair.open();
    defer pair.close();
    const timers = pair.a.event_loop.?.timer_manager orelse return error.NoTimers;
    var killer: ScriptTask = .{ .browser = pair.a, .source = before_and_runaway };
    var recorder: Recorder = .{};
    // Both due at the loop's next poll (EventLoop.runOnceBlocking step 4),
    // the killer first: its deadline is no later and its id smaller.
    if (timers.setTimeout(0, ScriptTask.run, &killer) == 0) return error.TimerNotArmed;
    if (timers.setTimeout(0, Recorder.run, &recorder) == 0) return error.TimerNotArmed;
    try turnUntilCrashed(pair.a);
    try testing.expect(!recorder.ran);
    try pair.expectStoredAfterKill();
}

test "a timer due with the one whose callback reaches the memory limit never fires; the killer's write before the kill is stored and told" {
    try onFreshThread(timerAfterTheKill);
}

fn pressureAfterTheKill() !void {
    var pair = try Pair.open();
    defer pair.close();
    var killer: ScriptTask = .{ .browser = pair.a, .source = before_and_runaway };
    var together: PostedTogether = .{ .browser = pair.a, .killer = &killer, .then = .critical_pressure };
    together.queue();
    try turnUntilCrashed(pair.a);
    try pair.expectStoredAfterKill();
}

test "a critical memory-pressure event right behind the kill - a GC, an eviction of unused cached areas - changes nothing of what the killer wrote before the kill" {
    try onFreshThread(pressureAfterTheKill);
}

fn queuedKiller() !void {
    var pair = try Pair.open();
    defer pair.close();
    var killer: ScriptTask = .{ .browser = pair.a, .source = before_and_runaway };
    pair.a.event_loop.?.eventLoop().queueTask(.{ .callback = ScriptTask.run, .context = &killer, .source = .internal });
    try turnUntilCrashed(pair.a);
    try pair.expectStoredAfterKill();
}

test "a crashing task from the loop's own queue: its write before the kill is stored and told at its end, and the crashed Browser's end takes nothing back" {
    try onFreshThread(queuedKiller);
}

fn crashedReservations() !void {
    // One Browser of the Profile: its record coalesces and its reservations
    // take slack (storage.cached_area.slack_bytes), the most a crash could
    // leave reserved.
    const profile = try browser_mod.Profile.create(testing.allocator, .{});
    defer profile.release();
    const a = try openDirect(profile);
    var ended = false;
    defer if (!ended) a.deinit();
    try writeAndEnd(a, "localStorage.setItem('kept', '1'); true");
    const before = try bottleBytes(profile);
    try testing.expectEqual(@as(u64, 0), before.reserved);
    var killer: ScriptTask = .{ .browser = a, .source = "localStorage.setItem('before', 'x'.repeat(1000)); " ++ runaway_source };
    a.event_loop.?.eventLoop().queueTask(.{ .callback = ScriptTask.run, .context = &killer, .source = .internal });
    try turnUntilCrashed(a);
    const stored: BottleBytes = .{ .stored = before.stored + "before".len + 1000, .reserved = 0 };
    try testing.expectEqual(stored, try bottleBytes(profile));
    ended = true;
    a.deinit();
    try testing.expectEqual(stored, try bottleBytes(profile));
}

test "a crashed Browser leaves nothing reserved in its Profile's bottle: the killer's write is stored, its reservation given back, after the kill and after the end" {
    try onFreshThread(crashedReservations);
}
