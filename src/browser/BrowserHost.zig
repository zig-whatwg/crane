//! A Browser on a thread of its own, driven from other threads: the host
//! API's thread-safe surface (the instances design, 4.8 and 5.1; roadmap
//! `instances`, item "Host API"; lane cdph).
//!
//! A `Browser` is single-threaded: everything of it runs on the thread that
//! made it. `BrowserHost.start` spawns that thread (platform.spawnThread),
//! makes the Browser there and runs its event loop for its whole life - HTML
//! "spin the event loop" with nothing to stop it but the host's `stop` - so
//! timers fire, fetches complete, workers post and navigations proceed with
//! no caller turning the loop. A host on any other thread reaches the
//! Browser through COMMANDS: each is a task posted to the loop's cross-thread
//! inbox (its TaskSink) and run on the Browser's thread between tasks, like
//! any task - `post` without waiting, `call` blocking the caller until the
//! command has run. That is the shape of Chrome's browser process posting to
//! a renderer's main thread, and of every other cross-thread path in Crane
//! (a worker's messages, a port's).
//!
//! Who uses it: CDP (src/devtools: a browser context per BrowserHost, its
//! sessions' commands posted here), the WebDriver server (one per session),
//! and embedders through the C ABI (capi.zig, include/crane.h).
//!
//! The rules a command keeps: it runs as a task, so it never spins the loop
//! (a navigation it starts proceeds as tasks after it; Browser's tab API
//! returns at once); it runs no script outside the engine's own entry points;
//! and it never calls `call` on its own host (error.WrongThread - the thread
//! would wait for itself).

const std = @import("std");
const builtin = @import("builtin");
const invariant = @import("invariant");
const runtime = @import("runtime");
const engine = @import("engine");
const platform = @import("platform");
const browser_mod = @import("Browser.zig");
const Browser = browser_mod.Browser;
const BrowserConfig = browser_mod.BrowserConfig;
const Signal = runtime.task_sink.Signal;

const log = std.log.scoped(.browser_host);

/// The Browser's thread's stack: as a worker's (html.worker_thread), V8's
/// stack limit about 1 MiB below where the isolate is entered.
pub const stack_size = 16 * 1024 * 1024;

pub const BrowserHost = struct {
    /// Thread-safe: commands are allocated on the posting thread and freed on
    /// the Browser's (or wherever a dropped one is dropped). The Browser
    /// itself allocates from it on its thread.
    allocator: std.mem.Allocator,
    config: BrowserConfig,
    thread: ?platform.Thread = null,
    /// The Browser's thread, once it runs.
    browser_thread: std.atomic.Value(u64) = .init(0),
    /// The Browser: written on its thread before `started` is set, then read
    /// only there (and by `browser()` for a caller on that thread).
    browser_ptr: ?*Browser = null,
    /// The loop's inbox, held for the host's life: a post after the
    /// Browser's end finds it closed, never freed.
    sink: ?*runtime.TaskSink = null,
    /// The Browser's scope and its pause (runtime.BrowserPause), set before
    /// `started`: what other threads reach of the Browser without its thread
    /// - a paused thread's session messages, an open dialog's answer. Read
    /// by other threads only under `end_lock`, and cleared under it on the
    /// Browser's thread before the Browser - and they with it - ends: a
    /// Browser that crashed ends on its own thread while other threads may
    /// still post to it (GH #418), not only after `stop`.
    scope: ?*runtime.BrowserScope = null,
    pause: ?*runtime.BrowserPause = null,
    /// Guards other threads' use of `scope` and `pause` against the
    /// Browser's end. A leaf, but for the pause's own lock taken under it.
    end_lock: std.Io.Mutex = .init,
    start_error: ?anyerror = null,
    started: Signal = .{},
    /// Set as the Browser's thread's last act, its Browser ended (`waitEnded`).
    ended: Signal = .{},
    /// Set by the stop command, on the Browser's thread: the loop stops
    /// after the turn that ran it.
    stop_requested: bool = false,
    /// The Browser crashed (Browser.crashed; GH #418): its thread told the
    /// listeners and ended it, and every command since is dropped
    /// (error.BrowserGone). Written once on the Browser's thread before its
    /// end; any thread reads it (`crashReason`). 0: it has not.
    crash: std.atomic.Value(u8) = .init(0),
    /// The readiness waits of `navigate` and `reload` callers, checked
    /// between the loop's turns (the spin's goal). Browser-thread only.
    readiness_waits: std.ArrayListUnmanaged(*ReadinessWait) = .empty,
    /// The `evaluate` calls whose evaluation runs or awaits now. Browser-
    /// thread only.
    evaluations: std.ArrayListUnmanaged(*EvaluationWaiter) = .empty,
    /// How another thread stops a tab's script that will not return (GH
    /// #130). Any thread, under its lock.
    script_abort: ScriptAbort = .{},
    /// A test's give-up for this host's calls (GH #616), test builds only:
    /// null, each call's `timeout_ms` is real time, as in every build. Set
    /// before the calls, by the test that made the host.
    test_give_up: if (builtin.is_test) ?TestGiveUp else void = if (builtin.is_test) null else {},
    /// Why the last call that gave up did (test builds only).
    test_gave_up: if (builtin.is_test) std.atomic.Value(TestGaveUp) else void = if (builtin.is_test) .init(.no) else {},

    /// What the Browser's thread is doing, read from outside it
    /// (`TestGiveUp.read`): its CPU time so far, in nanoseconds, and
    /// whether it runs or is ready to.
    pub const TestThreadState = struct { cpu_ns: u64, runnable: bool };

    /// A test's give-up on a Browser that STOPPED, not one that is slow (GH
    /// #616): a call fails once the Browser's thread has been neither
    /// runnable nor using CPU for `quiet_ms`, or once `limit_ms` have passed
    /// in all.
    pub const TestGiveUp = struct {
        /// The state of thread `tid` (std.Thread.getCurrentId on it), or
        /// null where it cannot be read.
        read: *const fn (tid: u64) ?TestThreadState,
        quiet_ms: u64,
        limit_ms: u64,
        /// Told of each call that gave up, and of each answered after more
        /// than `quiet_ms` (a starvation census reads them; null: none).
        note: ?*const fn (TestGiveUpNote) void = null,
    };

    /// What `TestGiveUp.note` hears.
    pub const TestGiveUpNote = struct {
        outcome: enum { answered_late, stopped, limit },
        waited_ms: u64,
        /// The longest stretch in which the thread was neither runnable nor
        /// using CPU.
        longest_quiet_ms: u64,
        /// The thread's last reading.
        state: ?TestThreadState,
    };

    pub const TestGaveUp = enum(u8) { no, stopped, limit };

    /// A test's watch on the Browser's thread over one wait (GH #616,
    /// #631), test builds only: whether the thread has STOPPED - over the
    /// last `give_up.quiet_ms` of the time it judged, the thread used at
    /// most `quiet_cpu_share` of it in CPU, was seen runnable in at most
    /// `quiet_runnable_share` of its looks, and the caller saw no sign of
    /// work of its own (a page's count that grew) - or has passed
    /// `give_up.limit_ms` in all. A host call's give-up (`waitWhileWorking`)
    /// and a test's own wait on a page's progress share it, so both tell a
    /// Browser that stopped from one a starved host makes slow the same way.
    pub const TestWorkWatch = struct {
        give_up: TestGiveUp,
        tid: u64,
        /// platform.monotonicNow() ns: when the watch began, when it last
        /// looked.
        began: u64,
        looked_at: u64,
        /// The thread's last reading.
        last: ?TestThreadState = null,
        /// The trailing window: `window_buckets` full buckets of
        /// `quiet_ms / window_buckets` of judged time each, and the one
        /// filling (`filling`); the oldest is emptied as a new one begins.
        buckets: [window_buckets + 1]Bucket = @splat(.{}),
        filling: u8 = 0,
        /// For the census's notes: when a look last found the thread
        /// working on its own (runnable, a working share of CPU since the
        /// look before, or progress), and the longest stretch between two
        /// such looks.
        working_at: u64,
        longest_quiet_ns: u64 = 0,

        const Bucket = struct { judged_ns: u64 = 0, cpu_ns: u64 = 0, looks: u32 = 0, runnable_looks: u32 = 0 };

        /// How many parts the window is kept in: 10, each a tenth of the
        /// quiet limit (3 s of the busy-page tests' 30 s), so the window
        /// slides by a tenth and the record is 11 small sums, never a look
        /// each. The window replaced an UNBROKEN quiet stretch: at
        /// background QoS beside busy loops an idle Browser's quiet stretch
        /// broke every 13-20 s (lane flk625's census: the busy-page tests'
        /// wait on an idle page ran to its 180 s whole limit in 4 runs of
        /// 4, its longest quiet stretches 13.2, 13.9, 18.3 and 19.5 s), on a
        /// look that found its loop's rare turn runnable while it waited
        /// for a core. Over a window such a look is a small share (GH #631).
        pub const window_buckets: u8 = 10;

        /// The CPU share of the window at or under which the thread is not
        /// working: 1 in 100. An idle Browser's loop still turns a few
        /// times a second (tabclose1_idle_loop_test: "a handful of loop
        /// turns a second", each waking for its timers and its inbox), and
        /// each turn costs microseconds: well under 1%. Counted as work,
        /// any movement of the CPU time kept an idle Browser from ever
        /// reading stopped - the busy-page tests' wait on an idle page ran
        /// to its 180 s whole limit, not its 30 s quiet one, once in 15 runs
        /// on Linux (CPU time in 10 ms ticks) and in every run where it
        /// moves by nanoseconds (GH #631). A thread at work uses most of
        /// the window.
        pub const quiet_cpu_share: u64 = 100;

        /// The share of looks that may find the thread runnable in a
        /// window that reads stopped: 1 in 10. An idle loop's turn is
        /// runnable only while it waits for a core - on the starved host of
        /// lane flk625's census, rarely enough that an unbroken quiet
        /// stretch still reached 13-20 s - while a busy thread, starved or
        /// not, is runnable in most looks: it always wants a core (GH #631).
        pub const quiet_runnable_share: u64 = 10;

        pub const Verdict = enum { working, quiet, stopped, limit };

        pub fn start(host: *BrowserHost, give_up: TestGiveUp) TestWorkWatch {
            comptime if (!builtin.is_test) @compileError("BrowserHost.TestWorkWatch is a test's (GH #616, #631)");
            const now = platform.monotonicNow().ns;
            return .{ .give_up = give_up, .tid = host.browser_thread.load(.acquire), .began = now, .looked_at = now, .working_at = now };
        }

        /// Look at the thread now. `progressed`: the caller saw work of its
        /// own since the last look.
        pub fn look(self: *TestWorkWatch, progressed: bool) Verdict {
            const now = platform.monotonicNow().ns;
            const state = self.give_up.read(self.tid);
            const judged_ns = now - self.looked_at;
            const used_ns: u64 = if (state) |s| (if (self.last) |l| s.cpu_ns -| l.cpu_ns else 0) else 0;
            if (state) |s| self.last = s;
            self.looked_at = now;
            // A thread whose state cannot be read counts as working: the
            // whole limit still ends the wait.
            const runnable = if (state) |s| s.runnable else true;
            const working = progressed or runnable or used_ns *| quiet_cpu_share > judged_ns;
            if (working) {
                self.longest_quiet_ns = @max(self.longest_quiet_ns, now - self.working_at);
                self.working_at = now;
            }
            if (progressed or state == null) {
                self.buckets = @splat(.{});
                self.filling = 0;
            } else self.add(judged_ns, used_ns, runnable);
            if (self.windowStopped()) return .stopped;
            if (now - self.began >= self.give_up.limit_ms *| std.time.ns_per_ms) return .limit;
            return if (working) .working else .quiet;
        }

        fn add(self: *TestWorkWatch, judged_ns: u64, used_ns: u64, runnable: bool) void {
            const bucket = &self.buckets[self.filling];
            bucket.judged_ns +|= judged_ns;
            bucket.cpu_ns +|= used_ns;
            bucket.looks +|= 1;
            if (runnable) bucket.runnable_looks +|= 1;
            const bucket_ns = @max(1, self.give_up.quiet_ms *| std.time.ns_per_ms / window_buckets);
            if (bucket.judged_ns >= bucket_ns) {
                self.filling = (self.filling + 1) % (window_buckets + 1);
                self.buckets[self.filling] = .{};
            }
        }

        fn window(self: *const TestWorkWatch) Bucket {
            var total: Bucket = .{};
            for (self.buckets) |b| {
                total.judged_ns +|= b.judged_ns;
                total.cpu_ns +|= b.cpu_ns;
                total.looks +|= b.looks;
                total.runnable_looks +|= b.runnable_looks;
            }
            return total;
        }

        fn windowStopped(self: *const TestWorkWatch) bool {
            const total = self.window();
            if (total.judged_ns < self.give_up.quiet_ms *| std.time.ns_per_ms) return false;
            return total.cpu_ns *| quiet_cpu_share <= total.judged_ns and
                @as(u64, total.runnable_looks) *| quiet_runnable_share <= total.looks;
        }

        /// The time since the last look was the caller's own work on the
        /// thread - a probe it posted and waited for - and is judged neither
        /// work nor quiet: the probe's CPU time is not the thread's own
        /// work, and the window does not take it (on a starved host the
        /// probe waits behind a unit of work that can last most of a
        /// minute; GH #631). The thread's CPU time is read anew, so the
        /// next look sees only what it did after the probe.
        pub fn skip(self: *TestWorkWatch) void {
            const now = platform.monotonicNow().ns;
            self.working_at += now - self.looked_at;
            self.looked_at = now;
            if (self.give_up.read(self.tid)) |s| self.last = s;
        }

        /// Milliseconds since the watch began, at the last look.
        pub fn waitedMs(self: *const TestWorkWatch) u64 {
            return (self.looked_at - self.began) / std.time.ns_per_ms;
        }

        /// The window's judged time, in milliseconds.
        pub fn windowMs(self: *const TestWorkWatch) u64 {
            return self.window().judged_ns / std.time.ns_per_ms;
        }

        /// The longest stretch between two looks that found the thread
        /// working on its own, in milliseconds.
        pub fn longestQuietMs(self: *const TestWorkWatch) u64 {
            return @max(self.longest_quiet_ns, self.looked_at - self.working_at) / std.time.ns_per_ms;
        }
    };

    /// The tab-scoped abort (`ScriptAbort`), for a host that drives a
    /// Browser without a BrowserHost, and for tests that read its bounds.
    pub const TabScriptAbort = ScriptAbort;

    /// How long a navigation the browser starts - the address bar
    /// (`navigate`), the reload and back/forward buttons (`reload`,
    /// `traverseHistory`), DevTools' Page.navigate, the console's `.open` -
    /// waits for its tab's running script before stopping it (GH #130,
    /// #220). The command goes between tasks (TaskSink.postUrgent), so it
    /// waits only for the task running now; a script that holds the thread
    /// this long is stopped - its tab's, never another's - and the
    /// navigation goes on. Firefox cancels the content script of a tab the
    /// user navigates away from (dom.ipc.cancel_content_js_when_navigating),
    /// and Chrome's cross-site navigation leaves the busy renderer behind
    /// (tmp/probes/hungtab/result-chrome-2.txt); every tab of a Browser
    /// shares its thread ([ruling busynav1-1]).
    pub const navigate_hang_ms: i64 = 1000;
    /// How often an abort the Browser's thread keeps undecided - it found a
    /// microtask checkpoint running (ScriptAbort.Decision.wait) - is asked
    /// again, and for how long at most (`renewTabAbort`).
    pub const abort_renew_ms: i64 = 50;
    pub const abort_renew_for_ms: i64 = 3000;

    /// Start a Browser on a thread of its own, made with `config` (BORROWED
    /// until this returns: Browser.init runs while the caller waits). The
    /// allocator must be thread-safe. Returns once the Browser is up, or with
    /// Browser.init's error.
    pub fn start(allocator: std.mem.Allocator, config: BrowserConfig) !*BrowserHost {
        const self = try allocator.create(BrowserHost);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .config = config };
        self.thread = try platform.spawnThread(.{ .name = .from("crane-browser"), .stack_size = stack_size, .qos = .user_interactive }, threadMain, self);
        self.started.wait();
        if (self.start_error) |err| {
            platform.joinThread(self.thread.?);
            return err;
        }
        return self;
    }

    /// End the Browser - every tab closed without prompting, as
    /// Browser.deinit closes them (BiDi browser.removeUserContext, CDP
    /// Target.disposeBrowserContext) - on its thread, join the thread, free
    /// the host. Commands still queued are dropped: a `call` waiting on one
    /// returns error.BrowserGone. Not from the Browser's own thread.
    pub fn stop(self: *BrowserHost) void {
        invariant.assert(!self.isBrowserThread(), @src());
        // A CPU throttle's debt being paid ends now (EventLoop.throttleAfterWork).
        {
            self.lockEnd();
            defer self.unlockEnd();
            if (self.pause) |p| p.interruptThrottle();
        }
        // A script that never returns would hold the stop command forever:
        // whatever runs now is stopped (GH #130).
        self.abortAnyScript();
        if (self.sink) |sink| {
            _ = sink.post(.{ .run = stopTask, .drop = ignoreDrop, .data = self, .source = .internal });
        }
        if (self.thread) |thread| platform.joinThread(thread);
        if (self.sink) |sink| sink.release();
        self.allocator.destroy(self);
    }

    /// End the Browser on its thread - every tab closed, as `stop` ends it -
    /// and wait until it has ended, keeping the host: from then on every
    /// command is dropped (error.BrowserGone), as after a crash, until `stop`
    /// joins the thread and frees the host. For a host whose Browser goes
    /// before another takes its place: DevTools' renderer of a context whose
    /// last tab closed, as each browser ends a content process with its last
    /// page (Blink's RenderProcessHostImpl::Cleanup, Gecko's
    /// ContentParent::MaybeBeginShutDown, WebKit's
    /// WebProcessProxy::maybeShutDown; Server.retireIfUnused compares them;
    /// GH #196). Not from the Browser's own
    /// thread; at once when the Browser has ended already.
    pub fn end(self: *BrowserHost) void {
        invariant.assert(!self.isBrowserThread(), @src());
        {
            self.lockEnd();
            defer self.unlockEnd();
            if (self.pause) |p| p.interruptThrottle();
        }
        self.abortAnyScript();
        if (self.sink) |sink| {
            _ = sink.post(.{ .run = stopTask, .drop = ignoreDrop, .data = self, .source = .internal });
        }
        self.ended.wait();
    }

    /// End the Browser's pages for good, as a browser ends its content
    /// processes at shutdown, none of the three waiting for a page's script:
    /// - Blink: headless Chrome's SIGINT handler destroys its browser
    ///   contexts on the UI thread (headless/lib/browser/
    ///   headless_browser_main_parts_posix.cc BrowserShutdownHandler ->
    ///   HeadlessBrowserImpl::Shutdown), and each renderer process is
    ///   terminated, its script with it (content/browser/
    ///   child_process_launcher.cc ~ChildProcessLauncher ->
    ///   ForceNormalProcessTerminationSync: process.Terminate(
    ///   RESULT_CODE_NORMAL_EXIT), never counted a crash; chromium
    ///   354778f756b8).
    /// - Gecko: the parent first cancels the content script from another
    ///   thread - the child's hang-monitor thread calls
    ///   JS_RequestInterruptCallback and HangMonitorChild::InterruptCallback
    ///   returns false for content script (dom/ipc/ContentParent.cpp
    ///   SignalImpendingShutdownToContentJS; dom.abort_script_on_child_
    ///   shutdown, true by default) - then sends Shutdown, and kills the
    ///   process only after dom.ipc.tabs.shutdownTimeoutSecs, 20 s
    ///   (ForceKillTimerCallback -> KillHard("ShutDownKill"); firefox
    ///   4be2d223d1d8).
    /// - WebKit: a WebContent process exits from its IPC connection's queue
    ///   once the UI process's connection closes, "in case the main thread
    ///   is unresponsive" (Source/WebKit/WebProcess/WebProcess.cpp
    ///   initializeConnection, callExit; GTK and WPE let the main thread
    ///   exit under a 10 s watchdog; WebKit 3da0d77f2e06).
    /// Crane's pages run on a Browser's thread, not in a process of their
    /// own, and a thread cannot be ended from outside without skipping its
    /// teardown (its heap, its agent, its trees), so Crane takes Gecko's
    /// design: the script is ended from another thread, for good, and the
    /// Browser's thread then runs its ordinary end - with no kill timer,
    /// since killed script never runs again and the end runs none.
    /// The Browser's agent is killed (engine.killAgent): the
    /// script running now ends - a microtask checkpoint with it - and no
    /// task, timer, microtask or engine task of the pages runs again; a
    /// dialog or debugger pause ends unanswered. The Browser's thread then
    /// leaves its loop at once and ends the Browser, as after a crash (GH
    /// #418) but announcing none: every command still queued, or posted
    /// later, is dropped (error.BrowserGone), so the stop commands of a
    /// shutdown - a DevTools session's uninstall, a listener's removal,
    /// `stop` - return at once, however busy the page was (GH #161: the
    /// daemon took 16-42 s to exit on SIGINT under a page that saturated
    /// its thread). `stop` still follows, to join the thread and free the
    /// host. Any thread; returns at once; a no-op once the Browser has
    /// ended. On an engine without agent_kill, the running script is
    /// aborted and the loop stops at its next task boundary.
    pub fn endPages(self: *BrowserHost) void {
        invariant.assert(!self.isBrowserThread(), @src());
        if (!self.script_abort.kill()) return;
        // A pause the Browser's thread waits in - a dialog, the debugger, a
        // CPU throttle's debt - ends now: it reads the agent killed.
        {
            self.lockEnd();
            defer self.unlockEnd();
            if (self.pause) |p| {
                p.interruptThrottle();
                p.notify();
            }
        }
        // And a loop that sleeps wakes to see it.
        if (self.sink) |sink| sink.notify();
    }

    /// Wait until the Browser has ended on its thread - a Browser that
    /// crashed ends there by itself (GH #418) - and with it everything it
    /// held: its tabs, its sessions, its profile directory's lock. For a
    /// host on another thread that takes the Browser's place before the
    /// host is stopped (DevTools' reload of a crashed tab, GH #420). Not
    /// from the Browser's own thread; returns at once after a start that
    /// failed.
    pub fn waitEnded(self: *BrowserHost) void {
        invariant.assert(!self.isBrowserThread(), @src());
        self.ended.wait();
    }

    /// Whether the calling thread is the Browser's.
    pub fn isBrowserThread(self: *const BrowserHost) bool {
        const id = self.browser_thread.load(.acquire);
        return id != 0 and id == currentThreadId();
    }

    /// The Browser, for a caller on its own thread (a command, an event
    /// listener). Null anywhere else, and after its end.
    pub fn browser(self: *BrowserHost) ?*Browser {
        if (!self.isBrowserThread()) return null;
        return self.browser_ptr;
    }

    /// Post `run(ctx, browser)` to run on the Browser's thread as a task, and
    /// return at once. False when the Browser has ended (or is ending): then
    /// `drop(ctx)` has already run - here, or on whichever thread found the
    /// command unrun - and must free what `ctx` carries without touching the
    /// Browser. Exactly one of `run` and `drop` runs.
    pub fn post(self: *BrowserHost, ctx: ?*anyopaque, run: *const fn (ctx: ?*anyopaque, b: *Browser) void, drop: *const fn (ctx: ?*anyopaque) void) bool {
        const sink = self.sink orelse {
            drop(ctx);
            return false;
        };
        const command = self.allocator.create(PostedCommand) catch {
            drop(ctx);
            return false;
        };
        command.* = .{ .host = self, .ctx = ctx, .run = run, .drop = drop };
        return sink.post(.{ .run = PostedCommand.runTask, .drop = PostedCommand.dropTask, .data = command, .source = .internal });
    }

    /// Post a page session's message (lane cdpt's devtools thread sends
    /// every one through this): an ordinary FIFO command, as `post`, while
    /// the Browser's thread runs its loop; while the debugger has it paused
    /// (runtime.BrowserPause, policy .debugger: Blink's ClientMessageLoop),
    /// the nested loop runs it, in order, so Debugger.resume and the
    /// inspector's other methods are answered there. During a dialog's pause
    /// it waits, as Chrome's page messages wait for a renderer blocked on a
    /// dialog. Exactly one of `run` and `drop` runs; false when the Browser
    /// has ended (`drop` already ran).
    pub fn postSessionMessage(self: *BrowserHost, ctx: ?*anyopaque, run: *const fn (ctx: ?*anyopaque, b: *Browser) void, drop: *const fn (ctx: ?*anyopaque) void) bool {
        if (self.isBrowserThread()) return self.postSessionMessageLocked(ctx, run, drop);
        self.lockEnd();
        defer self.unlockEnd();
        return self.postSessionMessageLocked(ctx, run, drop);
    }

    /// `postSessionMessage` with `pause` stable: on the Browser's thread, or
    /// under `end_lock`.
    fn postSessionMessageLocked(self: *BrowserHost, ctx: ?*anyopaque, run: *const fn (ctx: ?*anyopaque, b: *Browser) void, drop: *const fn (ctx: ?*anyopaque) void) bool {
        const pause = self.pause orelse return self.post(ctx, run, drop);
        const sink = self.sink orelse {
            drop(ctx);
            return false;
        };
        const command = self.allocator.create(PostedCommand) catch {
            drop(ctx);
            return false;
        };
        command.* = .{ .host = self, .ctx = ctx, .run = run, .drop = drop };
        if (!pause.postMessage(.{ .run = PostedCommand.runTask, .drop = PostedCommand.dropTask, .data = command, .source = .internal })) return false;
        // The loop's turn for it: runs the oldest queued session message,
        // unless the nested loop of a pause already ran it.
        _ = sink.post(.{ .run = runNextSessionMessage, .drop = ignoreDrop, .data = self, .source = .internal });
        return true;
    }

    fn runNextSessionMessage(data: ?*anyopaque) void {
        const self: *BrowserHost = @ptrCast(@alignCast(data.?));
        const pause = self.pause orelse return;
        const message = pause.takeMessage() orelse return;
        message.run(message.data);
    }

    /// `postSessionMessage` for a message the browser answers itself and
    /// that starts a navigation - CDP's Page.navigate, Page.reload,
    /// Page.navigateToHistoryEntry, and the hang watch's marker ahead of
    /// them: its turn is urgent (TaskSink.postUrgent), so it runs at the
    /// loop's next task boundary, not behind the page's queued tasks (GH
    /// #220). Chrome's browser process answers these (PageHandler::Navigate,
    /// Reload, NavigateToHistoryEntry) without the renderer. Session
    /// messages keep their order: the urgent turn runs the session's
    /// messages queued before this one first, as Chrome's urgent message
    /// raises its IPC queue "while maintaining ordering guarantees"
    /// (navigation_client.mojom). Exactly one of `run` and `drop` runs;
    /// false when the Browser has ended (`drop` already ran).
    pub fn postSessionMessageUrgent(self: *BrowserHost, ctx: ?*anyopaque, run: *const fn (ctx: ?*anyopaque, b: *Browser) void, drop: *const fn (ctx: ?*anyopaque) void) bool {
        if (self.isBrowserThread()) return self.postSessionMessageUrgentLocked(ctx, run, drop);
        self.lockEnd();
        defer self.unlockEnd();
        return self.postSessionMessageUrgentLocked(ctx, run, drop);
    }

    /// `postSessionMessageUrgent` with `pause` stable (`postSessionMessageLocked`).
    fn postSessionMessageUrgentLocked(self: *BrowserHost, ctx: ?*anyopaque, run: *const fn (ctx: ?*anyopaque, b: *Browser) void, drop: *const fn (ctx: ?*anyopaque) void) bool {
        const pause = self.pause orelse return self.postUrgentCommand(ctx, run, drop);
        const sink = self.sink orelse {
            drop(ctx);
            return false;
        };
        const command = self.allocator.create(PostedCommand) catch {
            drop(ctx);
            return false;
        };
        command.* = .{ .host = self, .ctx = ctx, .run = run, .drop = drop };
        const turn = self.allocator.create(UrgentTurn) catch {
            // No memory for an urgent turn: an ordinary one.
            if (!pause.postMessage(.{ .run = PostedCommand.runTask, .drop = PostedCommand.dropTask, .data = command, .source = .internal })) return false;
            _ = sink.post(.{ .run = runNextSessionMessage, .drop = ignoreDrop, .data = self, .source = .internal });
            return true;
        };
        turn.* = .{ .host = self, .command = command };
        if (!pause.postMessage(.{ .run = PostedCommand.runTask, .drop = PostedCommand.dropTask, .data = command, .source = .internal })) {
            self.allocator.destroy(turn);
            return false;
        }
        _ = sink.postUrgent(.{ .run = UrgentTurn.run, .drop = UrgentTurn.drop, .data = turn, .source = .internal });
        return true;
    }

    /// `post`, urgent: the command runs at the loop's next task boundary -
    /// after the task running now and its microtask checkpoint, between two
    /// timer callbacks too - ahead of every task the pages have queued
    /// (TaskSink.postUrgent). For the browser's own commands that end a
    /// tab's work: DevTools' Target.closeTarget closes the tab there, so
    /// none of its queued tasks or due timers runs first, as Chrome's close
    /// ends a tab's frame work at once (GH #417). A command that must follow
    /// an ordinary one (a close behind the making of its tab) uses `post`.
    /// Exactly one of `run` and `drop` runs; false when the Browser has
    /// ended (`drop` already ran).
    pub fn postUrgent(self: *BrowserHost, ctx: ?*anyopaque, run: *const fn (ctx: ?*anyopaque, b: *Browser) void, drop: *const fn (ctx: ?*anyopaque) void) bool {
        return self.postUrgentCommand(ctx, run, drop);
    }

    /// `post`, urgent: a command with no pause to order it among session
    /// messages.
    fn postUrgentCommand(self: *BrowserHost, ctx: ?*anyopaque, run: *const fn (ctx: ?*anyopaque, b: *Browser) void, drop: *const fn (ctx: ?*anyopaque) void) bool {
        const sink = self.sink orelse {
            drop(ctx);
            return false;
        };
        const command = self.allocator.create(PostedCommand) catch {
            drop(ctx);
            return false;
        };
        command.* = .{ .host = self, .ctx = ctx, .run = run, .drop = drop };
        return sink.postUrgent(.{ .run = PostedCommand.runTask, .drop = PostedCommand.dropTask, .data = command, .source = .internal });
    }

    /// An urgent session message's turn: the session messages queued up to
    /// and including `command`, in order. One the nested loop of a pause
    /// already ran is not found: the turn then runs what is queued - later
    /// messages early, still in order - which their own turns find gone.
    const UrgentTurn = struct {
        host: *BrowserHost,
        /// Compared, never read: it may have run and been freed.
        command: *PostedCommand,

        fn run(data: ?*anyopaque) void {
            const self: *UrgentTurn = @ptrCast(@alignCast(data.?));
            const host = self.host;
            const mine: ?*anyopaque = self.command;
            host.allocator.destroy(self);
            const pause = host.pause orelse return;
            while (pause.takeMessage()) |message| {
                const last = message.data == mine;
                message.run(message.data);
                if (last) return;
            }
        }

        fn drop(data: ?*anyopaque) void {
            const self: *UrgentTurn = @ptrCast(@alignCast(data.?));
            self.host.allocator.destroy(self);
        }
    };

    /// Answer the simple dialog open on tab `tab` (html.simple_dialogs:
    /// accept or dismiss, a prompt's text), from any thread - while the
    /// Browser's thread is paused on it, which is the only time one is open.
    /// False when no dialog of that tab is open, or it was answered already.
    /// The same call as the DialogAnswer of host_events' dialog_opening
    /// (WebDriver's Accept and Dismiss Alert, CDP's
    /// Page.handleJavaScriptDialog).
    pub fn answerUserPrompt(self: *BrowserHost, tab: Browser.TabId, accept: bool, prompt_text: []const u8) bool {
        self.lockEnd();
        defer self.unlockEnd();
        const scope = self.scope orelse return false;
        const pending = @import("html").simple_dialogs.pendingOf(scope) orelse return false;
        return pending.answerForTab(tab, accept, prompt_text);
    }

    /// The simple dialog open now, copied into `allocator` (WebDriver's Get
    /// Alert Text, its unhandled prompt behaviour), or null. Any thread.
    pub fn userPromptOf(self: *BrowserHost, allocator: std.mem.Allocator) !?@import("html").simple_dialogs.Info {
        self.lockEnd();
        defer self.unlockEnd();
        const scope = self.scope orelse return null;
        const pending = @import("html").simple_dialogs.pendingOf(scope) orelse return null;
        return pending.snapshot(allocator);
    }

    /// Run `run(ctx, browser)` on the Browser's thread as a task and wait
    /// until it has returned: what it computed is in `ctx` when this
    /// returns. error.BrowserGone when the Browser ended before the command
    /// ran; error.WrongThread on the Browser's own thread (it would wait for
    /// itself).
    pub fn call(self: *BrowserHost, ctx: ?*anyopaque, run: *const fn (ctx: ?*anyopaque, b: *Browser) void) error{ BrowserGone, WrongThread }!void {
        if (self.isBrowserThread()) return error.WrongThread;
        const sink = self.sink orelse return error.BrowserGone;
        var command: CalledCommand = .{ .host = self, .ctx = ctx, .run = run };
        _ = sink.post(.{ .run = CalledCommand.runTask, .drop = CalledCommand.dropTask, .data = &command, .source = .internal });
        command.done.wait();
        if (command.gone) return error.BrowserGone;
    }

    /// `call` for a navigation the browser starts on tab `tab`: posted
    /// urgent (TaskSink.postUrgent), so it runs at the loop's next task
    /// boundary, as a browser's own navigation command never waits behind
    /// the page's queued tasks (GH #220); and watched - a script that holds
    /// the thread past `navigate_hang_ms` is stopped, if it is `tab`'s
    /// (`abortTabScript`), and asked again while the Browser's thread keeps
    /// the abort undecided, as DevTools' Page.navigate does (Server.
    /// watchNavigate).
    fn callNavigation(self: *BrowserHost, tab: Browser.TabId, ctx: ?*anyopaque, run: *const fn (ctx: ?*anyopaque, b: *Browser) void) error{ BrowserGone, WrongThread }!void {
        if (self.isBrowserThread()) return error.WrongThread;
        const sink = self.sink orelse return error.BrowserGone;
        var command: CalledCommand = .{ .host = self, .ctx = ctx, .run = run };
        _ = sink.postUrgent(.{ .run = CalledCommand.runTask, .drop = CalledCommand.dropTask, .data = &command, .source = .internal });
        self.watchHang(&command.done, tab);
        command.done.wait();
        if (command.gone) return error.BrowserGone;
    }

    /// Wait for `done` up to `navigate_hang_ms`; past it, stop tab `tab`'s
    /// running script, and ask again every `abort_renew_ms` while the
    /// abort stays undecided, for at most `abort_renew_for_ms`. Returns once
    /// `done` is set or the renewals are over.
    fn watchHang(self: *BrowserHost, done: *Signal, tab: Browser.TabId) void {
        if (waitSignal(done, navigate_hang_ms)) return;
        self.abortTabScript(tab);
        var renewed_ms: i64 = 0;
        while (renewed_ms < abort_renew_for_ms) : (renewed_ms += abort_renew_ms) {
            if (waitSignal(done, abort_renew_ms)) return;
            if (!self.renewTabAbort(tab)) return;
        }
    }

    // ========================================================================
    // The host API, thread-safe: each a `call` of Browser's tab API.
    // ========================================================================

    /// Browser.createTab on the Browser's thread.
    pub fn createTab(self: *BrowserHost, options: Browser.CreateTabOptions) !Browser.TabId {
        const Call = struct {
            options: Browser.CreateTabOptions,
            result: anyerror!Browser.TabId = error.BrowserGone,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                c.result = b.createTab(c.options);
            }
        };
        var c: Call = .{ .options = options };
        try self.call(&c, Call.run);
        return c.result;
    }

    /// Browser.closeTab on the Browser's thread.
    pub fn closeTab(self: *BrowserHost, tab: Browser.TabId, options: Browser.CloseTabOptions) !void {
        const Call = struct {
            tab: Browser.TabId,
            options: Browser.CloseTabOptions,
            result: anyerror!void = error.BrowserGone,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                c.result = b.closeTab(c.tab, c.options);
            }
        };
        var c: Call = .{ .tab = tab, .options = options };
        try self.call(&c, Call.run);
        return c.result;
    }

    /// Browser.activateTab on the Browser's thread.
    pub fn activateTab(self: *BrowserHost, tab: Browser.TabId) !void {
        const Call = struct {
            tab: Browser.TabId,
            result: anyerror!void = error.BrowserGone,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                c.result = b.activateTab(c.tab);
            }
        };
        var c: Call = .{ .tab = tab };
        try self.call(&c, Call.run);
        return c.result;
    }

    /// Browser.releaseTab on the Browser's thread.
    pub fn releaseTab(self: *BrowserHost, tab: Browser.TabId) !void {
        const Call = struct {
            tab: Browser.TabId,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                b.releaseTab(c.tab);
            }
        };
        var c: Call = .{ .tab = tab };
        try self.call(&c, Call.run);
    }

    /// Browser.listTabs on the Browser's thread, copied into `allocator`
    /// (which must be thread-safe): `Browser.freeTabs`.
    pub fn listTabs(self: *BrowserHost, allocator: std.mem.Allocator) ![]Browser.TabInfo {
        const Call = struct {
            allocator: std.mem.Allocator,
            result: anyerror![]Browser.TabInfo = error.BrowserGone,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                c.result = b.listTabs(c.allocator);
            }
        };
        var c: Call = .{ .allocator = allocator };
        try self.call(&c, Call.run);
        return c.result;
    }

    /// The navigables' tree (Browser.navigableTree) on the Browser's thread,
    /// in `allocator` (thread-safe): `Browser.freeNavigableTree`.
    pub fn navigableTree(self: *BrowserHost, allocator: std.mem.Allocator, root: ?u64, max_depth: ?u32) ![]Browser.NavigableInfo {
        const Call = struct {
            allocator: std.mem.Allocator,
            root: ?u64,
            max_depth: ?u32,
            result: anyerror![]Browser.NavigableInfo = error.BrowserGone,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                c.result = b.navigableTree(c.allocator, c.root, c.max_depth);
            }
        };
        var c: Call = .{ .allocator = allocator, .root = root, .max_depth = max_depth };
        try self.call(&c, Call.run);
        return c.result;
    }

    /// When `navigate` and `reload` return (BiDi browsingContext.ReadinessState).
    pub const Readiness = enum {
        /// Once the navigation has started (its tasks run on).
        none,
        /// Once the new document's readiness is "interactive" or later
        /// (DOMContentLoaded).
        interactive,
        /// Once the new document has loaded (its load event ran).
        complete,
    };

    pub const NavigateOptions = struct {
        wait: Readiness = .none,
        /// How long a wait lasts at most, in ms (real time).
        timeout_ms: u64 = 300_000,
    };

    /// HTML "navigate" tab (or traversable) `tab` to `url` as the browser's
    /// UI does (Browser.navigateTraversable: user involvement "browser UI"),
    /// waiting as `options.wait` asks: error.Timeout when that does not come
    /// in time. What it returns: the active document's URL then, OWNED by
    /// `allocator`.
    pub fn navigate(self: *BrowserHost, allocator: std.mem.Allocator, tab: Browser.TabId, url: []const u8, options: NavigateOptions) ![]u8 {
        const Start = struct {
            tab: Browser.TabId,
            url: []const u8,
            result: anyerror!?Browser.TraversableState = error.BrowserGone,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                const before = b.traversableState(c.tab);
                c.result = if (b.navigateTraversable(c.tab, c.url)) before else |err| err;
            }
        };
        var start_call: Start = .{ .tab = tab, .url = url };
        try self.callNavigation(tab, &start_call, Start.run);
        const before = try start_call.result;
        try self.waitForReadiness(tab, before, options.wait, options.timeout_ms);
        return self.tabUrl(allocator, tab);
    }

    /// HTML "reload" tab `tab` as the browser's reload button does
    /// (Browser.reloadTraversable), waiting as `options.wait` asks.
    pub fn reload(self: *BrowserHost, allocator: std.mem.Allocator, tab: Browser.TabId, options: NavigateOptions) ![]u8 {
        const Start = struct {
            tab: Browser.TabId,
            result: anyerror!?Browser.TraversableState = error.BrowserGone,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                const before = b.traversableState(c.tab);
                c.result = if (b.reloadTraversable(c.tab)) before else |err| err;
            }
        };
        var start_call: Start = .{ .tab = tab };
        try self.callNavigation(tab, &start_call, Start.run);
        const before = try start_call.result;
        try self.waitForReadiness(tab, before, options.wait, options.timeout_ms);
        return self.tabUrl(allocator, tab);
    }

    /// HTML "traverse the history by a delta" for tab `tab`
    /// (Browser.traverseHistoryByDelta): false when there is no entry
    /// `delta` steps away.
    pub fn traverseHistory(self: *BrowserHost, tab: Browser.TabId, delta: i32) !bool {
        const Call = struct {
            tab: Browser.TabId,
            delta: i32,
            result: anyerror!bool = error.BrowserGone,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                c.result = b.traverseHistoryByDelta(c.tab, c.delta);
            }
        };
        var c: Call = .{ .tab = tab, .delta = delta };
        try self.callNavigation(tab, &c, Call.run);
        return c.result;
    }

    /// `traverseHistory`, then wait as `options.wait` asks for the document
    /// the traversal shows (WebDriver's Back and Forward: "traverse the
    /// history by a delta", then wait for the navigation to complete). False
    /// - with no wait - when there was no entry `delta` steps away.
    pub fn traverseHistoryAndWait(self: *BrowserHost, tab: Browser.TabId, delta: i32, options: NavigateOptions) !bool {
        const Start = struct {
            tab: Browser.TabId,
            delta: i32,
            before: ?Browser.TraversableState = null,
            result: anyerror!bool = error.BrowserGone,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                c.before = b.traversableState(c.tab);
                c.result = b.traverseHistoryByDelta(c.tab, c.delta);
            }
        };
        var start_call: Start = .{ .tab = tab, .delta = delta };
        try self.callNavigation(tab, &start_call, Start.run);
        if (!try start_call.result) return false;
        try self.waitForReadiness(tab, start_call.before, options.wait, options.timeout_ms);
        return true;
    }

    /// Tab `tab`'s active document's URL, OWNED by `allocator`.
    pub fn tabUrl(self: *BrowserHost, allocator: std.mem.Allocator, tab: Browser.TabId) ![]u8 {
        const Call = struct {
            allocator: std.mem.Allocator,
            tab: Browser.TabId,
            result: anyerror![]u8 = error.BrowserGone,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                c.result = b.traversableUrl(c.allocator, c.tab);
            }
        };
        var c: Call = .{ .allocator = allocator, .tab = tab };
        try self.call(&c, Call.run);
        return c.result;
    }

    /// What `evaluate` answers: `json` OWNED by the allocator it was given.
    pub const EvaluateResult = struct {
        kind: @FieldType(Browser.EvaluateResult, "kind"),
        json: []u8,

        pub fn deinit(self: EvaluateResult, allocator: std.mem.Allocator) void {
            allocator.free(self.json);
        }
    };

    /// Browser.evaluateInTab on the Browser's thread, waiting for its answer
    /// - with `await_promise`, until its promise settles (as long as
    /// `timeout_ms`: error.Timeout; the evaluation's answer, when it comes,
    /// is then dropped). error.WrongThread on the Browser's own thread (a
    /// listener), as `call`: it would wait for itself.
    pub fn evaluate(self: *BrowserHost, allocator: std.mem.Allocator, tab: Browser.TabId, source: []const u8, options: Browser.EvaluateOptions, timeout_ms: u64) !EvaluateResult {
        // Posted to the thread that would wait for it, the evaluation never
        // ran before `timeout_ms` passed - 30 s of the Browser's thread
        // blocked in an event callback, then error.Timeout (GitHub #540).
        if (self.isBrowserThread()) return error.WrongThread;
        const waiter = try self.allocator.create(EvaluationWaiter);
        const copy = self.allocator.dupe(u8, source) catch |err| {
            self.allocator.destroy(waiter);
            return err;
        };
        waiter.* = .{ .host = self, .result_allocator = allocator, .tab = tab, .source = copy, .options = options };
        // Two holders: this caller, and the evaluation (released when its
        // callback ran, or when it was dropped unrun).
        waiter.refs.store(2, .monotonic);
        defer waiter.release();
        if (!self.post(waiter, EvaluationWaiter.start, EvaluationWaiter.dropUnrun)) return error.BrowserGone;
        if (!self.waitAnswer(&waiter.done, timeout_ms)) {
            waiter.abandoned.store(true, .release);
            return error.Timeout;
        }
        return waiter.result;
    }

    // ========================================================================
    // Internals
    // ========================================================================

    /// Wait until tab `tab` shows a document other than `before`'s with the
    /// readiness `wait` asks for, or it stops navigating without one (a 204,
    /// a download; a navigation that failed to an error page made a
    /// document). Checked on the Browser's thread between the loop's turns
    /// (`goalMet`), so no check waits for a poll interval; error.Timeout
    /// after `timeout_ms`.
    fn waitForReadiness(self: *BrowserHost, tab: Browser.TabId, before: ?Browser.TraversableState, wait: Readiness, timeout_ms: u64) !void {
        if (wait == .none) return;
        const waiter = try self.allocator.create(ReadinessWait);
        waiter.* = .{ .host = self, .tab = tab, .before = before, .wait = wait };
        // Two holders: this caller, and the Browser's list once added.
        waiter.refs.store(2, .monotonic);
        defer waiter.release();
        if (!self.post(waiter, ReadinessWait.add, ReadinessWait.dropUnrun)) return error.BrowserGone;
        if (!self.waitAnswer(&waiter.done, timeout_ms)) {
            waiter.abandoned.store(true, .release);
            return error.Timeout;
        }
        return waiter.result;
    }

    fn readinessMet(b: *Browser, tab: Browser.TabId, before: ?Browser.TraversableState, wait: Readiness) !bool {
        const state = b.traversableState(tab) orelse return error.NoSuchTab;
        if (state.navigating) return false;
        const changed = if (before) |old| old.document != state.document or old.document_generation != state.document_generation else true;
        // No navigation under way and the same document: it ended without
        // a new one.
        if (!changed) return true;
        return switch (wait) {
            .none => true,
            .complete => state.loaded,
            .interactive => blk: {
                const window = b.traversableWindow(tab) orelse break :blk true;
                const document = @import("interfaces").Window.get_document(window) catch break :blk true;
                const ready = @import("interfaces").Document.get_readyState(document) catch break :blk true;
                break :blk ready != ._loading_;
            },
        };
    }

    /// The Browser's events, on its thread: a dialog opening on a tab ends
    /// the readiness waits and evaluations its callers wait on, with
    /// error.UserPromptOpen - the thread is paused on the dialog until a host
    /// answers it, and a caller that waited on would wait for itself (W3C
    /// WebDriver: a command whose script or navigation opened a prompt
    /// returns, and the prompt is handled by the next).
    fn hostEvent(context: *anyopaque, event: *const @import("host_events.zig").Event) void {
        const self: *BrowserHost = @ptrCast(@alignCast(context));
        switch (event.*) {
            .dialog_opening => |opening| self.promptOpened(opening.tab),
            else => {},
        }
    }

    fn promptOpened(self: *BrowserHost, tab: Browser.TabId) void {
        var i: usize = 0;
        while (i < self.readiness_waits.items.len) {
            const waiter = self.readiness_waits.items[i];
            if (waiter.tab != tab) {
                i += 1;
                continue;
            }
            _ = self.readiness_waits.swapRemove(i);
            waiter.result = error.UserPromptOpen;
            waiter.done.set();
            waiter.release();
        }
        for (self.evaluations.items) |waiter| {
            if (waiter.tab != tab or waiter.abandoned.load(.acquire)) continue;
            // Its answer, when the script ends after the dialog, is dropped.
            waiter.result = error.UserPromptOpen;
            waiter.abandoned.store(true, .release);
            waiter.done.set();
        }
    }

    /// The spin's goal, asked between the loop's turns: the readiness waits
    /// checked, then whether the host asked the loop to stop.
    fn goalMet(context: *anyopaque) bool {
        const self: *BrowserHost = @ptrCast(@alignCast(context));
        if (self.readiness_waits.items.len > 0) self.checkReadinessWaits();
        // A crashed Browser's loop runs nothing more: its end is next.
        if (self.browser_ptr) |b| if (b.crashed() != null) return true;
        return self.stop_requested;
    }

    /// Why the Browser crashed (Browser.crashed), once its thread has seen
    /// it - from then on its tabs are gone and every command fails with
    /// error.BrowserGone - or null. Any thread.
    pub fn crashReason(self: *const BrowserHost) ?Browser.CrashReason {
        const raw = self.crash.load(.acquire);
        if (raw == 0) return null;
        return @fromBackingInt(@intCast(raw - 1));
    }

    fn checkReadinessWaits(self: *BrowserHost) void {
        const b = self.browser_ptr orelse return;
        var i: usize = 0;
        while (i < self.readiness_waits.items.len) {
            const waiter = self.readiness_waits.items[i];
            const finished: bool = if (waiter.abandoned.load(.acquire)) true else if (readinessMet(b, waiter.tab, waiter.before, waiter.wait)) |met| met else |err| blk: {
                waiter.result = err;
                break :blk true;
            };
            if (!finished) {
                i += 1;
                continue;
            }
            _ = self.readiness_waits.swapRemove(i);
            waiter.done.set();
            waiter.release();
        }
    }

    /// The Browser ends: every readiness wait still listed is told so.
    fn endReadinessWaits(self: *BrowserHost) void {
        while (self.readiness_waits.pop()) |waiter| {
            waiter.result = error.BrowserGone;
            waiter.done.set();
            waiter.release();
        }
        self.readiness_waits.deinit(self.allocator);
    }

    /// A caller's wait for a call's answer (`evaluate`, `waitForReadiness`):
    /// `timeout_ms` of real time - or, in a test build whose test set
    /// `test_give_up`, the test's give-up (`waitWhileWorking`).
    fn waitAnswer(self: *BrowserHost, signal: *Signal, timeout_ms: u64) bool {
        if (comptime builtin.is_test) if (self.test_give_up) |give_up| return self.waitWhileWorking(signal, give_up);
        return waitSignal(signal, timeout_ms);
    }

    /// Test builds (GH #616): wait for `signal` while the Browser's thread
    /// works - it is runnable, or it uses more than a quiet thread's share
    /// of CPU (`TestWorkWatch`, which a test's wait on a page's progress
    /// shares) - and give up once it has done neither for `give_up.quiet_ms` (it
    /// stopped: blocked, or waiting for what will not come), or once
    /// `give_up.limit_ms` have passed in all (it works and never answers).
    /// Whether `signal` was set. A starved host makes one unit of the
    /// Browser's work last most of a minute (lane flk613's census: 'busy
    /// page 2' at background QoS, the loop inside one rendering update for
    /// the whole 30 s of the two calls that gave up), so neither the wall
    /// clock nor a count of the loop's tasks tells slow from stopped; the
    /// thread's own state does. Chromium's GPU watchdog grants more time
    /// while its watched thread has used less CPU time than a timeout
    /// (gpu/ipc/service/gpu_watchdog_thread.cc, GpuWatchdogThread::
    /// WatchedThreadNeedsMoreThreadTime) and caps the grants
    /// (kMaxCountOfMoreGpuThreadTimeAllowed); Gecko's hang monitor counts a
    /// hang from the thread's last activity, ignores one whose own timer
    /// fired late - "the machine is not scheduling tasks correctly" - and
    /// ends at a permahang limit (toolkit/components/backgroundhangmonitor/
    /// BackgroundHangMonitor.cpp, BackgroundHangThread::Notify). A thread
    /// whose state cannot be read counts as working: the whole limit still
    /// ends the wait.
    fn waitWhileWorking(self: *BrowserHost, signal: *Signal, give_up: TestGiveUp) bool {
        const slice_ns: u64 = 100 * std.time.ns_per_ms;
        var watch: TestWorkWatch = .start(self, give_up);
        while (true) {
            if (signal.waitTimeout(slice_ns)) break;
            const verdict = watch.look(false);
            switch (verdict) {
                .working, .quiet => continue,
                .stopped, .limit => if (signal.isSet()) break,
            }
            const last = watch.last;
            switch (verdict) {
                .working, .quiet => {},
                .stopped => {
                    self.test_gave_up.store(.stopped, .release);
                    if (give_up.note) |note| note(.{ .outcome = .stopped, .waited_ms = watch.waitedMs(), .longest_quiet_ms = watch.longestQuietMs(), .state = last });
                    log.warn("a host call gave up after {d} ms: over the last {d} ms the Browser's thread used at most 1% CPU and was runnable in at most 1 look in 10 (its CPU time {?d} ns)", .{ watch.waitedMs(), watch.windowMs(), if (last) |l| l.cpu_ns else null });
                },
                .limit => {
                    self.test_gave_up.store(.limit, .release);
                    if (give_up.note) |note| note(.{ .outcome = .limit, .waited_ms = watch.waitedMs(), .longest_quiet_ms = watch.longestQuietMs(), .state = last });
                    log.warn("a host call gave up after {d} ms, the whole limit: the Browser's thread worked without answering (runnable {?}, its CPU time {?d} ns)", .{ watch.waitedMs(), if (last) |l| l.runnable else null, if (last) |l| l.cpu_ns else null });
                },
            }
            return false;
        }
        // An answer that came after more than one quiet limit: what the
        // thread's state kept going (the census that proves the give-up
        // reads these). The answer's moment is the last look.
        watch.looked_at = platform.monotonicNow().ns;
        if (watch.waitedMs() >= give_up.quiet_ms) {
            const last = watch.last;
            if (give_up.note) |note| note(.{ .outcome = .answered_late, .waited_ms = watch.waitedMs(), .longest_quiet_ms = watch.longestQuietMs(), .state = last });
            log.warn("a host call was answered after {d} ms, past its quiet limit of {d} ms: the Browser's thread kept working (its longest quiet stretch {d} ms, runnable {?}, its CPU time {?d} ns)", .{ watch.waitedMs(), give_up.quiet_ms, watch.longestQuietMs(), if (last) |l| l.runnable else null, if (last) |l| l.cpu_ns else null });
        }
        return true;
    }

    /// Block until `signal` is set, at most `timeout_ms` (real time):
    /// whether it was.
    fn waitSignal(signal: *Signal, timeout_ms: u64) bool {
        const deadline = platform.monotonicNow().ns +| timeout_ms *| std.time.ns_per_ms;
        while (true) {
            const now = platform.monotonicNow().ns;
            if (now >= deadline) return signal.isSet();
            if (signal.waitTimeout(deadline - now)) return true;
        }
    }

    fn threadMain(context: ?*anyopaque) callconv(.c) void {
        const self: *BrowserHost = @ptrCast(@alignCast(context.?));
        self.browser_thread.store(currentThreadId(), .release);
        // The thread's last act, whatever path it ends by: `waitEnded`.
        defer self.ended.set();
        const b = Browser.init(self.allocator, self.config) catch |err| {
            self.start_error = err;
            self.started.set();
            return;
        };
        self.browser_ptr = b;
        const loop = b.event_loop orelse {
            b.deinit();
            self.browser_ptr = null;
            self.start_error = error.NotInitialized;
            self.started.set();
            return;
        };
        self.sink = loop.taskSink().retain();
        // This thread's goal (`goalMet`: readiness waits, the stop command)
        // moves only with the loop's tasks and posts: an idle turn sleeps to
        // the loop's next wake-up, as every loop's does (GH #138, #201).
        // Aborts may reach the agent from now on, until it is retired below,
        // and so may the host's kill (`endPages`).
        if (b.agent) |agent| {
            self.script_abort.publish(agent, loop.browser_clock);
            self.script_abort.publishKill(&b.agent_host.killed);
        }
        self.scope = b.scope;
        self.pause = b.scope.of(runtime.BrowserPause) catch null;
        // A dialog that opens ends the waits of its tab's callers (WebDriver:
        // a navigation or a script that opened a prompt returns while it is
        // open).
        b.addListener(.{ .context = self, .on_event = hostEvent }) catch {};
        self.started.set();
        // HTML "spin the event loop" for the Browser's life: its turns run -
        // tasks, timers, the network, posted commands, microtask checkpoints
        // - until the stop command. A turn blocks in the loop's own wait
        // (TaskSink.waitForWork), which a posted command wakes.
        while (!self.stop_requested and b.crashed() == null) {
            _ = b.spinEventLoopUntil(.{ .context = self, .met = goalMet }, std.math.maxInt(u32)) catch |err| {
                if (err == error.RendererCrashed) break;
                log.err("the Browser's loop stopped: {}", .{err});
                break;
            };
        }
        // A crash (GH #418): the Browser's window agent was killed at its
        // memory limit, and every tab of it is gone with it - as a Chrome
        // renderer process's crash takes the tabs it ran. Its listeners hear
        // it while its tabs are still listed (CDP: Inspector.targetCrashed,
        // Target.targetCrashed); then the Browser ends below, as at a stop:
        // no script of it runs, everything it held is freed, and the
        // commands still queued or posted later are dropped (BrowserGone).
        // The host's kill (`endPages`: a shutdown, GH #161) ends it the same
        // way and announces nothing: a renderer terminated at shutdown is
        // no crash (Chrome's RESULT_CODE_NORMAL_EXIT).
        if (b.crashed()) |reason| {
            self.crash.store(@as(u8, @backingInt(reason)) + 1, .release);
            _ = b.announceCrash();
        } else _ = b.announceEndedByHost();
        // The Browser's end: the readiness waits told, every tab closed, its
        // loop's inbox closed - commands still queued dropped (their callers
        // told) - on this thread.
        self.endReadinessWaits();
        b.removeListener(.{ .context = self, .on_event = hostEvent });
        // Other threads reach the scope and the pause no more: they end with
        // the Browser below (`end_lock`).
        {
            self.lockEnd();
            defer self.unlockEnd();
            self.scope = null;
            self.pause = null;
        }
        self.browser_ptr = null;
        // No abort reaches the agent from now on: it goes with the Browser.
        self.script_abort.retire();
        // The Browser's end answers the evaluations still pending
        // (failPendingEvaluations -> EvaluationWaiter.answered), which take
        // themselves off `evaluations`: the list outlives it.
        b.deinit();
        self.evaluations.deinit(self.allocator);
    }

    /// Stop the script tab `tab` is running, if it is running one now -
    /// never another tab's (HTML 8.1.4.5 "abort a running script"; CDP's
    /// Target.closeTarget, Page.navigate and Runtime.terminateExecution on a
    /// tab whose script never returns: GH #130). Any thread; returns at once.
    /// A tab that runs nothing now is left alone: the request is dropped by
    /// the interrupt that finds another tab's script, or by the settle task
    /// once the thread is between tasks. A no-op once the Browser has ended.
    pub fn abortTabScript(self: *BrowserHost, tab: Browser.TabId) void {
        self.requestAbort(tab);
    }

    /// Stop whatever script runs now, whichever tab's: the Browser is about
    /// to go (CDP's disposeBrowserContext, the server's stop).
    pub fn abortAnyScript(self: *BrowserHost) void {
        self.requestAbort(ScriptAbort.any_tab);
    }

    /// Interrupt the running script again for `tab`'s abort, while that
    /// abort is still undecided - one the interrupt found waiting for a
    /// microtask checkpoint (`ScriptAbort.Decision.wait`). False, asking
    /// nothing, once it is decided or settled: a renewal never asks anew.
    /// Any thread; the requester renews it until then (DevTools'
    /// Server.watchAbort).
    pub fn renewTabAbort(self: *BrowserHost, tab: Browser.TabId) bool {
        return self.script_abort.renewTab(tab);
    }

    fn requestAbort(self: *BrowserHost, tab: Browser.TabId) void {
        const sink = self.sink orelse return;
        self.script_abort.requestTab(tab, sink);
    }

    fn lockEnd(self: *BrowserHost) void {
        std.Io.Threaded.mutexLockUncancelable(&self.end_lock);
    }

    fn unlockEnd(self: *BrowserHost) void {
        std.Io.Threaded.mutexUnlock(&self.end_lock);
    }

    fn stopTask(data: ?*anyopaque) void {
        const self: *BrowserHost = @ptrCast(@alignCast(data.?));
        self.stop_requested = true;
    }

    fn ignoreDrop(data: ?*anyopaque) void {
        _ = data;
    }

    fn currentThreadId() u64 {
        return @intCast(std.Thread.getCurrentId());
    }

    /// A `post`ed command, freed when it ran or was dropped.
    const PostedCommand = struct {
        host: *BrowserHost,
        ctx: ?*anyopaque,
        run: *const fn (ctx: ?*anyopaque, b: *Browser) void,
        drop: *const fn (ctx: ?*anyopaque) void,

        fn runTask(data: ?*anyopaque) void {
            const self: *PostedCommand = @ptrCast(@alignCast(data.?));
            const host = self.host;
            defer host.allocator.destroy(self);
            if (host.browser_ptr) |b| self.run(self.ctx, b) else self.drop(self.ctx);
        }

        fn dropTask(data: ?*anyopaque) void {
            const self: *PostedCommand = @ptrCast(@alignCast(data.?));
            const allocator = self.host.allocator;
            self.drop(self.ctx);
            allocator.destroy(self);
        }
    };

    /// A `call`ed command, on its caller's stack until `done`.
    const CalledCommand = struct {
        host: *BrowserHost,
        ctx: ?*anyopaque,
        run: *const fn (ctx: ?*anyopaque, b: *Browser) void,
        done: Signal = .{},
        gone: bool = false,

        fn runTask(data: ?*anyopaque) void {
            const self: *CalledCommand = @ptrCast(@alignCast(data.?));
            if (self.host.browser_ptr) |b| self.run(self.ctx, b) else self.gone = true;
            self.done.set();
        }

        fn dropTask(data: ?*anyopaque) void {
            const self: *CalledCommand = @ptrCast(@alignCast(data.?));
            self.gone = true;
            self.done.set();
        }
    };

    /// One `evaluate`: shared by its caller, who may stop waiting
    /// (`abandoned`), and the evaluation on the Browser's thread, whose
    /// answer may come from a promise reaction much later.
    const EvaluationWaiter = struct {
        host: *BrowserHost,
        result_allocator: std.mem.Allocator,
        tab: Browser.TabId,
        /// OWNED (the host's allocator): the caller may stop waiting before
        /// the evaluation starts.
        source: []u8,
        options: Browser.EvaluateOptions,
        refs: std.atomic.Value(u32) = .init(0),
        abandoned: std.atomic.Value(bool) = .init(false),
        done: Signal = .{},
        result: anyerror!EvaluateResult = error.BrowserGone,

        fn release(self: *EvaluationWaiter) void {
            if (self.refs.fetchSub(1, .acq_rel) != 1) return;
            if (self.result) |r| {
                if (self.abandoned.load(.acquire)) r.deinit(self.result_allocator);
            } else |_| {}
            self.host.allocator.free(self.source);
            self.host.allocator.destroy(self);
        }

        fn start(ctx: ?*anyopaque, b: *Browser) void {
            const self: *EvaluationWaiter = @ptrCast(@alignCast(ctx.?));
            self.host.evaluations.append(self.host.allocator, self) catch {};
            b.evaluateInTab(self.tab, self.source, self.options, .{ .context = self, .done = answered });
        }

        fn answered(context: *anyopaque, result: anyerror!Browser.EvaluateResult) void {
            const self: *EvaluationWaiter = @ptrCast(@alignCast(context));
            defer self.release();
            for (self.host.evaluations.items, 0..) |item, i| {
                if (item != self) continue;
                _ = self.host.evaluations.swapRemove(i);
                break;
            }
            if (!self.abandoned.load(.acquire)) {
                self.result = if (result) |r|
                    if (self.result_allocator.dupe(u8, r.json)) |json| .{ .kind = r.kind, .json = json } else |err| err
                else |err|
                    err;
            }
            self.done.set();
        }

        fn dropUnrun(ctx: ?*anyopaque) void {
            const self: *EvaluationWaiter = @ptrCast(@alignCast(ctx.?));
            self.result = error.BrowserGone;
            self.done.set();
            self.release();
        }
    };

    /// One `navigate`/`reload` caller's wait for a readiness: shared by the
    /// caller, who may stop waiting (`abandoned`), and the Browser's list.
    const ReadinessWait = struct {
        host: *BrowserHost,
        tab: Browser.TabId,
        before: ?Browser.TraversableState,
        wait: Readiness,
        refs: std.atomic.Value(u32) = .init(0),
        abandoned: std.atomic.Value(bool) = .init(false),
        done: Signal = .{},
        result: anyerror!void = {},

        fn release(self: *ReadinessWait) void {
            if (self.refs.fetchSub(1, .acq_rel) != 1) return;
            self.host.allocator.destroy(self);
        }

        /// On the Browser's thread: listed, then checked at once.
        fn add(ctx: ?*anyopaque, b: *Browser) void {
            _ = b;
            const self: *ReadinessWait = @ptrCast(@alignCast(ctx.?));
            self.host.readiness_waits.append(self.host.allocator, self) catch {
                self.result = error.OutOfMemory;
                self.done.set();
                self.release();
                return;
            };
            self.host.checkReadinessWaits();
        }

        fn dropUnrun(ctx: ?*anyopaque) void {
            const self: *ReadinessWait = @ptrCast(@alignCast(ctx.?));
            self.result = error.BrowserGone;
            self.done.set();
            self.release();
        }
    };
};

/// Another thread stopping a tab's script that will not return (GH #130,
/// lane cdpworker1): CDP's Target.closeTarget, Page.navigate and
/// Runtime.terminateExecution on a looping tab, a context's end - HTML
/// 8.1.4.5 "abort a running script", aimed at one tab.
///
/// Every tab of a Browser runs on its thread and its agent, so an abort must
/// reach the script of the tab it is for and no other. A request names the
/// tab and interrupts the running script (engine.requestInterrupt, as
/// Blink's InspectorTaskRunner reaches a busy main thread with
/// v8::Isolate::RequestInterrupt: third_party/blink/renderer/core/
/// inspector/inspector_task_runner.cc; Chromium, BSD-3: the design, not the
/// code). On the Browser's thread, inside that script, the abort's own
/// interrupt (`interrupted`) reads its entry realm's tab and aborts it only when that tab
/// was asked for (engine.abortInterruptedScript: the abort lasts only as
/// long as the call it interrupted, so one that lands at the script's last
/// interrupt check never ends the next script - another tab's). A request
/// the interrupt does not find running is dropped there, or by the settle
/// task posted behind it, which runs once the thread is between tasks: an
/// abort asked for an idle tab ends nothing later (Chrome 157: an idle
/// Runtime.terminateExecution leaves the next evaluate alone,
/// tmp/probes/hungtab/result-chrome-2.txt).
///
/// Inside a microtask checkpoint the interrupt waits instead (`decide`:
/// `.wait`), and the requester asks again while the request is undecided
/// (`renewTabAbort`; DevTools' Server.watchAbort). Aborting a microtask
/// ends the checkpoint and V8 discards the rest of the agent's queue - every
/// tab's promise jobs with it (MicrotaskQueue::RunMicrotasks) - where
/// Chrome's tabs on other sites have queues of their own in other
/// renderers. So a request waits for the checkpoint while it runs, and only
/// a checkpoint still running `microtask_bound_ns` after the request - a
/// microtask chain that never ends, which holds every tab of the agent
/// anyway - is aborted where it stands ([ruling cdpworker1-27]; a queue per
/// tab, which would confine even that, is queue 229). The bound is measured
/// on the Browser's own clock (platform.BrowserClock: the platform's, or a
/// test's virtual one), published with the agent, as Chromium measures its
/// renderer scheduler's deadlines on the TickClock the scheduler was given
/// (base/time/tick_clock.h; third_party/blink/renderer/platform/scheduler/
/// main_thread/main_thread_scheduler_impl.cc, `tick_clock()`; BSD-3, the
/// design, not the code): a test drives it, never the host's speed (lane
/// count1). The requesters' renewals (`abort_renew_ms` for
/// `abort_renew_for_ms`) pace themselves on the host's time: under a virtual
/// clock a test that moves the clock past the bound asks again, and that
/// request's interrupt decides (tests/devtools/hung_tab_test.zig, hung tab
/// 11).
///
/// Lock order: `lock` is a leaf. Under it, nothing is taken but the
/// engine's own lock inside engine.requestInterrupt (V8's interrupt queue,
/// for a push). The Browser's thread takes it inside the interrupt, where
/// the engine holds none of its own (Isolate::InvokeApiInterruptCallbacks
/// pops a request, then calls it unlocked), after reading the entry realm.
/// No one waits for another thread while holding it.
pub const ScriptAbort = struct {
    lock: std.Io.Mutex = .init,
    /// The Browser's agent: published once it exists, retired before it
    /// goes (as WorkerLink.agent_lock keeps a worker's). Under `lock`.
    agent: ?*engine.Agent = null,
    /// The Browser's clock, published with the agent: what `since` and the
    /// bound are measured on. Read only under `lock` while `agent` is set -
    /// a virtual clock is the Browser's platform's, which ends after the
    /// agent (Browser.deinit). Under `lock`.
    clock: platform.BrowserClock = .real,
    /// The tabs asked for and not yet decided (`any_tab`: whatever runs).
    /// Under `lock`.
    tabs: [max_requests]u64 = undefined,
    /// When each of `tabs` was first asked for (`clock`'s monotonic ns).
    /// Under `lock`.
    since: [max_requests]i64 = undefined,
    count: usize = 0,
    /// The agent's host's killed flag (AgentHost.killed), which `kill` sets
    /// before it asks the engine's kill: the Browser's loop reads it at
    /// every task boundary. Published with the agent by a host that may kill
    /// it (BrowserHost); retired with it. Under `lock`.
    killed: ?*std.atomic.Value(bool) = null,

    /// Whichever tab's script runs.
    pub const any_tab: u64 = 0;
    const max_requests = 16;
    /// How long a request waits for the microtask checkpoint it found
    /// running before it aborts the asked tab's microtask regardless.
    pub const microtask_bound_ns: i64 = std.time.ns_per_s;

    /// What the interrupt does with the script it found (`decide`).
    pub const Decision = enum {
        /// Abort it: its tab was asked for.
        abort,
        /// Keep the requests for the requester to renew: a checkpoint runs,
        /// which the asked tab's microtask is in or may yet be.
        wait,
        /// Nothing: none of the asked tabs runs script now.
        none,
    };

    fn acquire(self: *ScriptAbort) void {
        std.Io.Threaded.mutexLockUncancelable(&self.lock);
    }

    /// `clock` now, ns. Under `lock`.
    fn nowNs(self: *const ScriptAbort) i64 {
        return @intCast(self.clock.monotonicNow().ns);
    }

    fn release(self: *ScriptAbort) void {
        std.Io.Threaded.mutexUnlock(&self.lock);
    }

    /// The Browser's thread, once its agent exists: the agent, and the
    /// Browser's clock the bound is measured on.
    pub fn publish(self: *ScriptAbort, agent: *engine.Agent, clock: platform.BrowserClock) void {
        self.acquire();
        defer self.release();
        self.agent = agent;
        self.clock = clock;
    }

    /// The Browser's thread, after `publish`: the agent's host's killed
    /// flag, for `kill`.
    pub fn publishKill(self: *ScriptAbort, killed: *std.atomic.Value(bool)) void {
        self.acquire();
        defer self.release();
        self.killed = killed;
    }

    /// The Browser's thread, before its agent goes: no request reaches it
    /// once this returns, and none still pending is honoured.
    pub fn retire(self: *ScriptAbort) void {
        self.acquire();
        defer self.release();
        self.agent = null;
        self.killed = null;
        self.clock = .real;
        self.count = 0;
    }

    /// Any thread: end the agent for good (BrowserHost.endPages) - its
    /// host's killed flag first, which the agent's loop and pauses read,
    /// then the engine's kill (engine.killAgent), which ends the script
    /// running now and every later one. On an engine without agent_kill,
    /// the running script is aborted (abortRunningScript) and the loop stops
    /// at its next task boundary. False when there is no agent (not yet, or
    /// no more): nothing was done.
    pub fn kill(self: *ScriptAbort) bool {
        self.acquire();
        defer self.release();
        const agent = self.agent orelse return false;
        if (self.killed) |flag| flag.store(true, .release);
        self.count = 0;
        if (comptime engine.capabilities.agent_kill != .unsupported) {
            engine.killAgent(agent);
        } else if (comptime engine.capabilities.script_abort != .unsupported) {
            engine.abortRunningScript(agent);
        }
        return true;
    }

    /// Any thread: ask for `tab` and interrupt the agent's running script
    /// with `callback(agent, data)`. False when there is no agent (not yet,
    /// or no more): nothing was asked.
    pub fn request(self: *ScriptAbort, tab: u64, callback: engine.InterruptCallback, data: ?*anyopaque) bool {
        if (comptime engine.capabilities.script_interrupt == .unsupported or engine.capabilities.script_abort == .unsupported) return false;
        self.acquire();
        defer self.release();
        const agent = self.agent orelse return false;
        const known = for (self.tabs[0..self.count]) |t| {
            if (t == tab) break true;
        } else false;
        if (!known) {
            // Full (16 tabs asked for at once): the oldest goes.
            if (self.count == max_requests) {
                std.mem.copyForwards(u64, self.tabs[0 .. max_requests - 1], self.tabs[1..max_requests]);
                std.mem.copyForwards(i64, self.since[0 .. max_requests - 1], self.since[1..max_requests]);
                self.count -= 1;
            }
            self.tabs[self.count] = tab;
            self.since[self.count] = self.nowNs();
            self.count += 1;
        }
        engine.requestInterrupt(agent, callback, data);
        return true;
    }

    /// The Browser's thread, inside the running script whose tab is `tab`
    /// (null: none), a microtask when `in_microtask`: what to do with it, at
    /// the Browser's clock's now. An abort, or a script of a tab not asked
    /// for outside a checkpoint, settles every request - one for another tab
    /// asked for a script that is not running now; a wait keeps them all.
    pub fn decide(self: *ScriptAbort, agent: *engine.Agent, tab: ?u64, in_microtask: bool) Decision {
        self.acquire();
        defer self.release();
        if (self.agent != agent or self.count == 0) return .none;
        const now_ns = self.nowNs();
        var asked_since: ?i64 = null;
        for (self.tabs[0..self.count], self.since[0..self.count]) |t, since| {
            if (t == any_tab or (tab != null and t == tab.?)) asked_since = @min(asked_since orelse since, since);
        }
        if (asked_since) |since| {
            if (in_microtask and now_ns - since < microtask_bound_ns) return .wait;
            self.count = 0;
            return .abort;
        }
        // Another tab's microtask: the asked tab's may follow in the same
        // checkpoint, before the thread is between tasks again.
        if (in_microtask) return .wait;
        self.count = 0;
        return .none;
    }

    /// Any thread: interrupt the agent's script again for `tab`'s request,
    /// if it is still pending - false, asking nothing, once it was decided
    /// or settled (`BrowserHost.renewTabAbort`).
    pub fn renew(self: *ScriptAbort, tab: u64, callback: engine.InterruptCallback, data: ?*anyopaque) bool {
        if (comptime engine.capabilities.script_interrupt == .unsupported or engine.capabilities.script_abort == .unsupported) return false;
        self.acquire();
        defer self.release();
        const agent = self.agent orelse return false;
        for (self.tabs[0..self.count]) |t| {
            if (t != tab) continue;
            engine.requestInterrupt(agent, callback, data);
            return true;
        }
        return false;
    }

    /// The Browser's thread, between tasks: every request still pending goes
    /// undecided - none of their tabs runs script now.
    pub fn clear(self: *ScriptAbort) void {
        self.acquire();
        defer self.release();
        self.count = 0;
    }

    /// Any thread: stop the script tab `tab` (`any_tab`: whichever) is
    /// running, if it runs one now (`request` with this abort's own
    /// interrupt), and post the settle task behind it to `sink`, the
    /// Browser loop's: it decides the request once the thread is between
    /// tasks, with no script running. Nothing once the agent is retired.
    pub fn requestTab(self: *ScriptAbort, tab: u64, sink: *runtime.TaskSink) void {
        if (!self.request(tab, interrupted, self)) return;
        _ = sink.post(.{ .run = settleTask, .drop = ignoreSettle, .data = self, .source = .internal });
    }

    /// Any thread: interrupt the running script again for `tab`'s request
    /// while it is still undecided (`renew` with this abort's own
    /// interrupt). False, asking nothing, once it was decided or settled.
    pub fn renewTab(self: *ScriptAbort, tab: u64) bool {
        return self.renew(tab, interrupted, self);
    }

    /// The Browser's thread, inside the script running there (engine
    /// requestInterrupt): abort it if its tab was asked for. `data` is the
    /// ScriptAbort.
    fn interrupted(agent: *engine.Agent, data: ?*anyopaque) callconv(.c) void {
        const self: *ScriptAbort = @ptrCast(@alignCast(data.?));
        // Whose script this is - read before the lock (the order above).
        const entry = engine.entryRealm();
        const tab: ?Browser.TabId = if (entry) |realm| Browser.tabOfRealm(realm) else null;
        const in_microtask = engine.interruptedInMicrotask(agent);
        switch (self.decide(agent, tab, in_microtask)) {
            .abort => engine.abortInterruptedScript(agent),
            // Kept for the requester's renewal (`renewTab`), never asked for
            // again from here: V8 runs the interrupts queued while it runs
            // them (Isolate::InvokeApiInterruptCallbacks pops until its queue
            // is empty), so one asked for inside the callback would run
            // again at once, and the script never move on.
            .wait, .none => {},
        }
    }

    /// The Browser's thread, between tasks: nothing runs, so no request still
    /// pending is for a running script.
    fn settleTask(data: ?*anyopaque) void {
        const self: *ScriptAbort = @ptrCast(@alignCast(data.?));
        self.clear();
    }

    fn ignoreSettle(data: ?*anyopaque) void {
        _ = data;
    }
};
