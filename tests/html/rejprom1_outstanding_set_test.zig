//! HTML's "outstanding rejected promises weak set" (8.1.4.7) the browsers'
//! way (lane rejprom1).
//!
//! The global's set "must not create strong references to any of its
//! members", and none of the three browsers' does: Blink makes each reported
//! Message's promise and exception weak (RejectedPromises::ProcessQueueNow ->
//! MakePromiseWeak, third_party/blink/renderer/bindings/core/v8/
//! rejected_promises.cc, chromium/src 6262b2534c82), WebKit keeps a
//! JSC::WeakGCMap (RejectedPromiseTracker.h, WebKit 3975f44b9b66), and Gecko
//! keeps no set at all (xpcom/base/CycleCollectedJSContext.cpp,
//! mozilla-firefox/firefox 7de980e71adb). Crane held its set STRONGLY,
//! bounded at 1,024 (oldest first), released only when the global was
//! discarded - and a probe of the four (tmp/rejprom1/probe/probe.html,
//! 2026-11-30: Chrome 157, Firefox 161, Safari 27.0.1, Crane main
//! 0658e4c27) read the difference:
//! - 200 reported-unhandled promises nothing in script holds: collected
//!   200/200 in all three browsers, 0/200 in Crane;
//! - a rejection reported at the top-level global whose reason is an
//!   object of a frame's realm: the removed frame's global collected in all
//!   three browsers, kept by the top global's set in Crane;
//! - 2,500 reported rejections that script keeps, all handled later:
//!   rejectionhandled for each in Firefox and Safari (no bound), 1,000 in
//!   Chrome (its bound, the oldest 100 dropped at a time), 1,024 in Crane.
//!   The bound is a browser split: PENDING USER RULING (outstanding-set
//!   bound) - built as the majority (none) until the user rules
//!   (`expected_rejectionhandled` is the one place this test changes).
//! - the ordering and timing of both events: Chrome, Firefox and Crane
//!   identical; the cases here assert what HTML fixes and nothing a
//!   UA's task-source order decides.
//!
//! Each test runs on a thread of its own: it starts a Browser, and tests/html
//! is one process.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");

/// How many of `cap_count` reported rejections, all kept by script and all
/// handled later, get a rejectionhandled event. PENDING USER RULING
/// (outstanding-set bound): no bound - Firefox's and Safari's, the majority
/// - so every one. Chrome's bound (1,000, the oldest 100 dropped at a time)
/// would make it 1,000. The one place this test changes with the ruling
/// (src/html/rejected_promises.zig `outstanding_bound` is the other side).
const expected_rejectionhandled: usize = cap_count;
const cap_count: usize = 2500;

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
    if (run.failure) |err| {
        std.debug.print("failed with {s}\n", .{@errorName(err)});
        return err;
    }
}

fn page(browser: *browser_mod.Browser) !*browser_mod.Context {
    return browser.current_context orelse error.NoPage;
}

/// `expression`'s ToString, owned by the caller.
fn read(browser: *browser_mod.Browser, expression: []const u8) ![]u8 {
    return (try page(browser)).evaluateScriptToString(expression, testing.allocator);
}

/// Run the event loop until `condition` reads "true", at most `ms`; on a
/// timeout, print `report` as the page reads it.
fn until(browser: *browser_mod.Browser, condition: []const u8, report: []const u8, ms: usize) !void {
    var waited: usize = 0;
    while (waited < ms) : (waited += 10) {
        const result = try read(browser, condition);
        defer testing.allocator.free(result);
        if (std.mem.eql(u8, result, "true")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    const state = try read(browser, report);
    defer testing.allocator.free(state);
    std.debug.print("never true: {s} ({s})\n", .{ condition, state });
    return error.ConditionNeverMet;
}

/// Collect, and let what a collection queues run - FinalizationRegistry
/// cleanup jobs, a detached realm's end - a few times over.
fn collect(browser: *browser_mod.Browser) !void {
    for (0..6) |_| {
        try (try page(browser)).runScript("TestUtils.gc(); TestUtils.gc();");
        _ = try browser.runEventLoopBlocking(20);
    }
}

fn openPage() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "" });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    try (try page(browser)).loadHTML("<!doctype html><title>rejprom1</title><body>", .{ .base_url = "http://example.test/rejprom1" });
    try until(browser, "document.readyState === 'complete'", "document.readyState", 5_000);
    return browser;
}

// ============================================================================
// The set holds nothing: reported promises nothing else holds are collected
// ============================================================================

/// `count` promises rejected with a fresh object each, never held by script;
/// `handled` gives each a handler at once (the control: never in the set).
fn reportedPromisesCollected(comptime handled: bool) !void {
    const browser = try openPage();
    defer browser.deinit();
    const p = try page(browser);
    try p.runScript(
        \\globalThis.seen = 0; globalThis.collected = 0;
        \\globalThis.registry = new FinalizationRegistry(() => { collected++; });
        \\addEventListener('unhandledrejection', e => {
        \\  if (e.reason && e.reason.tag === 'weak') { seen++; e.preventDefault(); }
        \\});
    );
    try p.runScript(if (handled)
        "(() => { for (let i = 0; i < 200; i++) { const q = Promise.reject({ tag: 'weak', i }); q.catch(() => {}); registry.register(q, i); } })();"
    else
        "(() => { for (let i = 0; i < 200; i++) registry.register(Promise.reject({ tag: 'weak', i }), i); })();");
    if (!handled) try until(browser, "seen === 200", "seen", 5_000);
    // Each unhandled one is in its global's outstanding set now.
    for (0..10) |_| {
        try collect(browser);
        const done = try read(browser, "collected === 200");
        defer testing.allocator.free(done);
        if (std.mem.eql(u8, done, "true")) break;
    }
    try until(browser, "collected === 200", "'collected ' + collected + ' of 200, seen ' + seen", 1_000);
}

test "reported unhandled rejections that nothing else holds are collected: the outstanding set holds no promise" {
    try onFreshThread(struct {
        fn body() !void {
            try reportedPromisesCollected(false);
        }
    }.body);
}

test "handled rejections are collected (the control: never in the outstanding set)" {
    try onFreshThread(struct {
        fn body() !void {
            try reportedPromisesCollected(true);
        }
    }.body);
}

// ============================================================================
// The set roots no realm: a frame's reason in the top global's set
// ============================================================================

const FrameMode = enum {
    /// A frame made and removed: the control.
    none,
    /// A rejection reported at the top global, its reason an Error made in
    /// the frame's realm; the promise held by nothing.
    reported_with_frame_reason,
};

/// One frame per round, `rounds` times: made, its realm's Error used as the
/// reason of a rejection the TOP global reports (for `.reported_with_frame_reason`),
/// then removed and every reference to it dropped.
fn frameRounds(browser: *browser_mod.Browser, comptime mode: FrameMode, rounds: usize) !void {
    const p = try page(browser);
    for (0..rounds) |_| {
        try p.runScript(
            \\globalThis.seen = 0;
            \\globalThis.onReport = e => { if (e.reason && e.reason.crossRealmTag === 1) { seen++; e.preventDefault(); } };
            \\addEventListener('unhandledrejection', onReport);
            \\globalThis.frame = document.createElement('iframe');
            \\document.body.append(frame);
        );
        switch (mode) {
            .none => {},
            .reported_with_frame_reason => {
                try p.runScript("(() => { const r = frame.contentWindow.eval('const e = new Error(\"frame reason\"); e.crossRealmTag = 1; e'); Promise.reject(r); })();");
                try until(browser, "seen === 1", "seen", 5_000);
            },
        }
        try p.runScript("frame.remove(); globalThis.frame = null; removeEventListener('unhandledrejection', onReport); globalThis.onReport = null;");
        _ = try browser.runEventLoopBlocking(20);
    }
}

fn nativeContexts(browser: *browser_mod.Browser) !usize {
    const agent = browser.getAgent() orelse return error.NoAgent;
    return engine.heapStatistics(agent).realm_count;
}

fn frameRealmCollected(comptime mode: FrameMode) !void {
    const browser = try openPage();
    defer browser.deinit();
    // A first round, so what one frame makes once is made before the reading.
    try frameRounds(browser, mode, 1);
    try collect(browser);
    const before = try nativeContexts(browser);
    try frameRounds(browser, mode, 3);
    try collect(browser);
    const after = try nativeContexts(browser);
    std.debug.print("3 frames ({s}): native contexts {d} -> {d}\n", .{ @tagName(mode), before, after });
    try testing.expectEqual(before, after);
}

test "removed frames leave no native context (the control)" {
    try onFreshThread(struct {
        fn body() !void {
            try frameRealmCollected(.none);
        }
    }.body);
}

test "a removed frame whose Error is the reason of a rejection the top global reported leaves no native context: the set roots no realm" {
    try onFreshThread(struct {
        fn body() !void {
            try frameRealmCollected(.reported_with_frame_reason);
        }
    }.body);
}

// ============================================================================
// Every reported rejection script keeps gets its rejectionhandled
// ============================================================================

test "rejections reported and kept by script, collections, then all handled: rejectionhandled for each, with its own reason (PENDING USER RULING: outstanding-set bound)" {
    try onFreshThread(struct {
        fn body() !void {
            const browser = try openPage();
            defer browser.deinit();
            const p = try page(browser);
            var buf: [1024]u8 = undefined;
            try p.runScript(try std.fmt.bufPrint(&buf,
                \\globalThis.unh = 0; globalThis.rh = 0; globalThis.wrong = 0;
                \\globalThis.index = new Map(); globalThis.kept = [];
                \\addEventListener('unhandledrejection', e => {{ if (index.has(e.promise)) {{ unh++; e.preventDefault(); }} }});
                \\addEventListener('rejectionhandled', e => {{
                \\  const i = index.get(e.promise); if (i === undefined) return;
                \\  rh++; if (!e.reason || e.reason.i !== i || e.cancelable) wrong++;
                \\}});
                \\for (let i = 0; i < {d}; i++) {{ const q = Promise.reject({{ i }}); kept.push(q); index.set(q, i); }}
            , .{cap_count}));
            var cond: [64]u8 = undefined;
            try until(browser, try std.fmt.bufPrint(&cond, "unh === {d}", .{cap_count}), "unh", 10_000);
            // Each reason is reachable only through its promise now: the
            // set's hold of it must not be what keeps it.
            try collect(browser);
            try p.runScript("for (const q of kept) q.catch(() => {});");
            // Not synchronously: each is a queued task.
            const sync = try read(browser, "rh");
            defer testing.allocator.free(sync);
            try testing.expectEqualStrings("0", sync);
            try until(browser, try std.fmt.bufPrint(&cond, "rh >= {d}", .{expected_rejectionhandled}), "'rejectionhandled ' + rh", 10_000);
            // And no more than that.
            _ = try browser.runEventLoopBlocking(50);
            const final = try read(browser, "rh + ' ' + wrong");
            defer testing.allocator.free(final);
            const want = try std.fmt.bufPrint(&cond, "{d} 0", .{expected_rejectionhandled});
            try testing.expectEqualStrings(want, final);
        }
    }.body);
}

// ============================================================================
// Ordering and timing, as HTML fixes them
// ============================================================================

test "unhandledrejection and rejectionhandled come in the order and tasks HTML gives them" {
    try onFreshThread(struct {
        fn body() !void {
            const browser = try openPage();
            defer browser.deinit();
            const p = try page(browser);
            // Each case records a log and checks what HTML fixes: "notify
            // about rejected promises" fires the global's whole list in ONE
            // queued task, in rejection order (step 4); rejectionhandled is
            // a queued task (HostPromiseRejectionTracker 7.4), with the
            // promise's [[PromiseResult]] and not cancelable; a handler
            // added in the unhandledrejection listener means no
            // rejectionhandled (4.1.4 appends only an unhandled promise); a
            // handler added between the checkpoint and the notification
            // task means no event at all (7.1 finds nothing, 7.2 returns,
            // 4.1.1 skips it) - which of the two runs first is the UA's
            // task-source order (Chrome, Firefox and Crane: the message;
            // Safari: the notification), so both orders are accepted; a
            // frame realm's promise is reported to the frame's global.
            try p.runScript(
                \\globalThis.failures = null;
                \\(async () => {
                \\  const fail = [];
                \\  const sleep = ms => new Promise(r => setTimeout(r, ms));
                \\  const eq = (what, got, want) => { if (JSON.stringify(got) !== JSON.stringify(want)) fail.push(what + ': ' + JSON.stringify(got)); };
                \\  {
                \\    const log = []; const ps = [];
                \\    const onU = e => { const i = ps.indexOf(e.promise); if (i < 0) return; e.preventDefault(); log.push('u' + i); if (i === 0) setTimeout(() => log.push('after-u0-task'), 0); };
                \\    addEventListener('unhandledrejection', onU);
                \\    for (let i = 0; i < 3; i++) ps.push(Promise.reject(i));
                \\    Promise.resolve().then(() => log.push('microtask'));
                \\    await sleep(60);
                \\    removeEventListener('unhandledrejection', onU);
                \\    eq('a', log.filter(x => x !== 'microtask'), ['u0', 'u1', 'u2', 'after-u0-task']);
                \\    eq('a microtask first', log[0], 'microtask');
                \\    for (const q of ps) q.catch(() => {});
                \\    await sleep(20);
                \\  }
                \\  {
                \\    const log = []; let q; const reason = { id: 'b' };
                \\    const onU = e => { if (e.promise === q) { e.preventDefault(); log.push('unhandledrejection'); } };
                \\    const onR = e => { if (e.promise === q) log.push('rejectionhandled ' + (e.reason === reason) + ' ' + e.cancelable); };
                \\    addEventListener('unhandledrejection', onU); addEventListener('rejectionhandled', onR);
                \\    q = Promise.reject(reason);
                \\    await sleep(30);
                \\    q.catch(() => log.push('catch-reaction'));
                \\    log.push('after-catch-sync');
                \\    Promise.resolve().then(() => log.push('microtask-after-catch'));
                \\    await sleep(60);
                \\    removeEventListener('unhandledrejection', onU); removeEventListener('rejectionhandled', onR);
                \\    eq('b', log, ['unhandledrejection', 'after-catch-sync', 'catch-reaction', 'microtask-after-catch', 'rejectionhandled true false']);
                \\  }
                \\  {
                \\    const log = []; let q;
                \\    const onU = e => { if (e.promise === q) { e.preventDefault(); log.push('unhandledrejection'); q.catch(() => {}); } };
                \\    const onR = e => { if (e.promise === q) log.push('rejectionhandled'); };
                \\    addEventListener('unhandledrejection', onU); addEventListener('rejectionhandled', onR);
                \\    q = Promise.reject('c');
                \\    await sleep(60);
                \\    removeEventListener('unhandledrejection', onU); removeEventListener('rejectionhandled', onR);
                \\    eq('c', log, ['unhandledrejection']);
                \\  }
                \\  {
                \\    const log = []; let q; const mc = new MessageChannel();
                \\    const onU = e => { if (e.promise === q) { e.preventDefault(); log.push('unhandledrejection'); } };
                \\    const onR = e => { if (e.promise === q) log.push('rejectionhandled'); };
                \\    addEventListener('unhandledrejection', onU); addEventListener('rejectionhandled', onR);
                \\    mc.port2.onmessage = () => { log.push('message: catch'); q.catch(() => {}); };
                \\    q = Promise.reject('d');
                \\    mc.port1.postMessage(0);
                \\    await sleep(80);
                \\    removeEventListener('unhandledrejection', onU); removeEventListener('rejectionhandled', onR);
                \\    mc.port1.close(); mc.port2.close();
                \\    const s = JSON.stringify(log);
                \\    if (s !== JSON.stringify(['message: catch']) && s !== JSON.stringify(['unhandledrejection', 'message: catch', 'rejectionhandled'])) fail.push('d: ' + s);
                \\  }
                \\  {
                \\    const log = []; let q;
                \\    const onU = e => { if (e.promise === q) { e.preventDefault(); log.push('unhandledrejection'); setTimeout(() => { log.push('catch'); q.catch(() => {}); }, 0); } };
                \\    const onR = e => { if (e.promise === q) log.push('rejectionhandled'); };
                \\    addEventListener('unhandledrejection', onU); addEventListener('rejectionhandled', onR);
                \\    q = Promise.reject('e');
                \\    await sleep(80);
                \\    removeEventListener('unhandledrejection', onU); removeEventListener('rejectionhandled', onR);
                \\    eq('e', log, ['unhandledrejection', 'catch', 'rejectionhandled']);
                \\  }
                \\  {
                \\    const f = document.createElement('iframe'); document.body.append(f);
                \\    const w = f.contentWindow; const log = [];
                \\    w.addEventListener('unhandledrejection', e => { e.preventDefault(); log.push('frame:unhandledrejection'); });
                \\    w.addEventListener('rejectionhandled', () => log.push('frame:rejectionhandled'));
                \\    const onU = e => { if (e.reason === 'f') { e.preventDefault(); log.push('top:unhandledrejection'); } };
                \\    const onR = e => { if (e.reason === 'f') log.push('top:rejectionhandled'); };
                \\    addEventListener('unhandledrejection', onU); addEventListener('rejectionhandled', onR);
                \\    const q = w.Promise.reject('f');
                \\    await sleep(40);
                \\    q.catch(() => {});
                \\    await sleep(40);
                \\    removeEventListener('unhandledrejection', onU); removeEventListener('rejectionhandled', onR);
                \\    f.remove();
                \\    eq('f', log, ['frame:unhandledrejection', 'frame:rejectionhandled']);
                \\  }
                \\  globalThis.failures = fail.join(' | ') || 'none';
                \\})();
            );
            try until(browser, "failures !== null", "failures", 10_000);
            const failures = try read(browser, "failures");
            defer testing.allocator.free(failures);
            try testing.expectEqualStrings("none", failures);
        }
    }.body);
}
