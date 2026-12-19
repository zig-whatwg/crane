//! A closed popup whose streams work stalled dies with the popup (lane leak2,
//! queue 34).
//!
//! Streams work that a destroyed document never finishes - a read nothing
//! will fulfil, a write whose sink never settles, a pipe, a tee, a transform
//! waiting for backpressure - kept every value it would still hand to script
//! by a strong engine handle of its own: a js.Deferred's own hold on its
//! promise, a chunk in a controller's [[queue]], a pending abort's reason, a
//! tee's cancel reasons, the pipe's last write and shutdown error, the chunk
//! a transform's or a transferred stream's sink waits to write. One strong
//! handle to any object of a realm reaches that realm's native context, so
//! each kept the popup's realm, and its Window and record, for the Browser's
//! life (lesson architecture-pending-activity-that-a-destroyed-document-
//! never-finishes-must-not-root-its-realm.md). Blink roots none of them:
//! every one is a traced member of its owner (core/streams: QueueWithSizes,
//! WritableStream, ReadableStreamDefaultReader, TransformStream, PipeToEngine
//! and TeeEngine Trace() them; ScriptPromiseResolverBase::Trace its
//! resolver).
//!
//! Each test opens popups that each start one kind of stalled work in their
//! own realm (the popup's eval), keeping its streams objects on the popup's
//! global, closes them - by the host's Close Window, as the WPT runner closes
//! the windows a file left open, or by their own window.close() - drops them,
//! and counts the Browser's popup records and its agent's native contexts
//! (engine.heapStatistics) before and after. The control closes popups that
//! did nothing.
//!
//! Each test runs on a thread of its own: it starts a Browser, and tests/html
//! is one process.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const engine = @import("engine");
const dom = @import("dom");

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

fn until(browser: *browser_mod.Browser, condition: []const u8) !void {
    var waited: usize = 0;
    while (waited < 5_000) : (waited += 10) {
        const page = browser.current_context orelse return error.NoPage;
        const result = try page.evaluateScriptToString(condition, testing.allocator);
        defer testing.allocator.free(result);
        if (std.mem.eql(u8, result, "true")) return;
        _ = try browser.runEventLoopBlocking(10);
    }
    std.debug.print("never true: {s}\n", .{condition});
    return error.ConditionNeverMet;
}

/// Collect, and let the tasks a collection queues run - a detached realm's
/// end, then the popup record's end with its last Window - a few times over.
fn collect(browser: *browser_mod.Browser) !void {
    for (0..6) |_| {
        const page = browser.current_context orelse return error.NoPage;
        try page.runScript("TestUtils.gc(); TestUtils.gc();");
        _ = try browser.runEventLoopBlocking(20);
    }
}

const Reading = struct {
    popups: usize,
    contexts: usize,

    fn take(browser: *browser_mod.Browser) !Reading {
        const agent = browser.getAgent() orelse return error.NoAgent;
        return .{
            .popups = dom.auxiliary_navigables.count(browser.scope),
            .contexts = engine.heapStatistics(agent).realm_count,
        };
    }
};

fn openHost() !*browser_mod.Browser {
    const browser = try browser_mod.Browser.init(testing.allocator, .{ .snapshot_path = "", .enable_test_utils = true });
    errdefer browser.deinit();
    try browser.navigate("about:blank", .window);
    const page = browser.current_context orelse return error.NoPage;
    try page.loadHTML("<!doctype html><title>host</title><body>", .{ .base_url = "http://example.test/host" });
    try until(browser, "document.readyState === 'complete'");
    return browser;
}

const n = 4;

const Close = enum { by_script, by_host };

/// What each popup starts before it is closed: `setup`, run in the popup's
/// realm, then - after the event loop has turned, so that start() and the
/// first writes have run - `then`, if any. Every activity keeps its streams
/// objects on the popup's global, so that the realm reaches them back: a
/// strong handle into the realm is then a cycle through a root.
const Activity = struct {
    setup: []const u8,
    then: ?[]const u8 = null,
};

/// Nothing: the control.
const none: Activity = .{ .setup = "0" };

/// A read that nothing will fulfil (A1: the read request's promise).
const pending_read: Activity = .{ .setup = "globalThis.r = new ReadableStream().getReader(); r.read(); 0" };

/// A chunk in a readable controller's [[queue]] (B1).
const queued_chunk: Activity = .{ .setup = "globalThis.rs = new ReadableStream({ start(c) { c.enqueue({ chunk: 1 }); } }); 0" };

/// A write in flight whose sink never settles, and a write queued behind it
/// (A7: the write requests' promises; B2: the writable controller's
/// [[queue]]).
const stalled_write: Activity = .{ .setup =
    \\globalThis.never = new Promise(() => {});
    \\globalThis.w = new WritableStream({ write() { return never; } }).getWriter();
    \\w.write({ chunk: 1 }); w.write({ chunk: 2 }); 0
};

/// An abort waiting for a write in flight (A9: [[pendingAbortRequest]]'s
/// promise; B3: its reason).
const pending_abort: Activity = .{
    .setup =
    \\globalThis.never = new Promise(() => {});
    \\globalThis.w = new WritableStream({ write() { return never; } }).getWriter();
    \\w.write({ chunk: 1 }); 0
    ,
    .then = "w.abort({ reason: 1 }); 0",
};

/// A pipe whose destination's sink never settles (A3: the pipe's promise;
/// B6: its last write; B1/B2: the chunks).
const stalled_pipe: Activity = .{ .setup =
    \\globalThis.never = new Promise(() => {});
    \\globalThis.rs = new ReadableStream({ start(c) { c.enqueue({ chunk: 1 }); c.enqueue({ chunk: 2 }); } });
    \\globalThis.ws = new WritableStream({ write() { return never; } });
    \\globalThis.piped = rs.pipeTo(ws); 0
};

/// A pipe shut down with an error, waiting for its last write (B5: the
/// shutdown error; B6).
const pipe_shutting_down: Activity = .{
    .setup =
    \\globalThis.never = new Promise(() => {});
    \\globalThis.rs = new ReadableStream({ start(c) { globalThis.source = c; c.enqueue({ chunk: 1 }); } });
    \\globalThis.ws = new WritableStream({ write() { return never; } });
    \\globalThis.piped = rs.pipeTo(ws); 0
    ,
    .then = "source.error({ error: 1 }); 0",
};

/// A tee with one branch canceled (A5: cancelPromise; B4: the reason).
const tee_canceled: Activity = .{ .setup =
    \\const [a, b] = new ReadableStream().tee();
    \\globalThis.branches = [a, b];
    \\globalThis.canceled = a.cancel({ reason: 1 }); 0
};

/// A write to a TransformStream waiting for backpressure to change: nothing
/// reads its readable side (A10: [[backpressureChangePromise]]; A12: the
/// write's promise; B7: the chunk it waits to transform).
const transform_backpressure: Activity = .{ .setup =
    \\globalThis.ts = new TransformStream();
    \\globalThis.w = ts.writable.getWriter();
    \\w.write({ chunk: 1 }); w.write({ chunk: 2 }); 0
};

/// A TransformStream closed whose flush never settles (A11:
/// [[finishPromise]]).
const transform_flush: Activity = .{ .setup =
    \\globalThis.never = new Promise(() => {});
    \\globalThis.ts = new TransformStream({ flush() { return never; } });
    \\globalThis.closing = ts.writable.getWriter().close(); 0
};

/// A TransformStream's readable side canceled, its transformer's cancel
/// never settling (A11; B8: the reason the cancel steps keep).
const transform_cancel: Activity = .{ .setup =
    \\globalThis.never = new Promise(() => {});
    \\globalThis.ts = new TransformStream({ cancel() { return never; } });
    \\globalThis.canceled = ts.readable.cancel({ reason: 1 }); 0
};

/// An async iterator's next() that nothing will fulfil (A6).
const iterator_next: Activity = .{ .setup = "globalThis.it = new ReadableStream().values(); it.next(); 0" };

/// A cancel whose underlying source's cancel never settles (A2).
const cancel_pending: Activity = .{ .setup =
    \\globalThis.never = new Promise(() => {});
    \\globalThis.rs = new ReadableStream({ cancel() { return never; } });
    \\globalThis.canceled = rs.cancel({ reason: 1 }); 0
};

/// A transferred WritableStream whose writes wait for backpressure: the
/// original's sink never settles, so the readable end of the transfer never
/// pulls again (A13: backpressurePromise; A14: the write's promise; B7: the
/// chunk the transfer waits to post).
const transfer_write: Activity = .{
    .setup =
    \\globalThis.never = new Promise(() => {});
    \\globalThis.original = new WritableStream({ write() { return never; } });
    \\globalThis.channel = new MessageChannel();
    \\channel.port2.onmessage = (e) => { globalThis.tw = e.data.getWriter(); tw.write({ chunk: 1 }); tw.write({ chunk: 2 }); tw.write({ chunk: 3 }); };
    \\channel.port1.postMessage(original, [original]); 0
    ,
    .then = "0",
};

/// ReadableStream.from with an iterator whose next() never settles, a read
/// pending (A15: the pull's promise; batch 2: the iterator record, which
/// the engine held by strong handles).
const from_pending: Activity = .{ .setup =
    \\globalThis.never = new Promise(() => {});
    \\globalThis.rs = ReadableStream.from({ [Symbol.asyncIterator]() { return { next() { return never; } }; } });
    \\rs.getReader().read(); 0
};

/// A transferred WritableStream whose writes all finished, its writer left
/// open: the original's side still pipes the transfer's readable end into
/// the original, and that pipe waits for a chunk that never comes (A3: the
/// pipe's promise).
const transfer_open: Activity = .{
    .setup =
    \\globalThis.original = new WritableStream();
    \\globalThis.channel = new MessageChannel();
    \\channel.port2.onmessage = (e) => { globalThis.tw = e.data.getWriter(); tw.write({ chunk: 1 }); tw.write({ chunk: 2 }); tw.write({ chunk: 3 }); };
    \\channel.port1.postMessage(original, [original]); 0
    ,
    .then = "0",
};

/// The transfer's control, with no work left at all: its writer closed, so
/// the close reaches the original through the transfer and the pipe on the
/// original's side ends, and the ports are disentangled.
const transfer_closed: Activity = .{
    .setup =
    \\globalThis.original = new WritableStream();
    \\globalThis.channel = new MessageChannel();
    \\channel.port2.onmessage = (e) => { globalThis.tw = e.data.getWriter(); tw.write({ chunk: 1 }); globalThis.closed = tw.close(); };
    \\channel.port1.postMessage(original, [original]); 0
    ,
    .then = "0",
};

/// `n` popups, each starting `activity`, then closed - by its own
/// window.close() or by the host's Close Window - and every reference to it
/// dropped: the records and the native contexts go back to what they were
/// before.
fn closedPopups(comptime activity: Activity, comptime how: Close, comptime label: []const u8) !void {
    const browser = try openHost();
    defer browser.deinit();
    const page = browser.current_context orelse return error.NoPage;
    // A first round, so that what one popup makes once (tables, caches) is
    // made before the reading.
    try round(browser, page, activity, how, 1);
    try collect(browser);
    const before = try Reading.take(browser);
    try round(browser, page, activity, how, n);
    try collect(browser);
    const after = try Reading.take(browser);
    std.debug.print("{d} popups ({s}, closed {s}): popup records {d} -> {d}, native contexts {d} -> {d}\n", .{
        n,              label,        @tagName(how),
        before.popups,  after.popups, before.contexts,
        after.contexts,
    });
    try testing.expectEqual(before.popups, after.popups);
    try testing.expectEqual(before.contexts, after.contexts);
}

/// `source` as a JavaScript string literal (its characters escaped), for
/// the popup's eval.
fn quoted(allocator: std.mem.Allocator, source: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.append(allocator, '"');
    for (source) |c| switch (c) {
        '"' => try out.appendSlice(allocator, "\\\""),
        '\\' => try out.appendSlice(allocator, "\\\\"),
        '\n' => try out.appendSlice(allocator, "\\n"),
        else => try out.append(allocator, c),
    };
    try out.append(allocator, '"');
    return out.toOwnedSlice(allocator);
}

/// Run `source` in every popup's realm (its own eval).
fn inEachPopup(page: *browser_mod.Context, source: []const u8) !void {
    const literal = try quoted(testing.allocator, source);
    defer testing.allocator.free(literal);
    const script = try std.fmt.allocPrint(testing.allocator, "for (const w of popups) w.eval({s});", .{literal});
    defer testing.allocator.free(script);
    try page.runScript(script);
}

fn round(browser: *browser_mod.Browser, page: *browser_mod.Context, comptime activity: Activity, comptime how: Close, count: usize) !void {
    const open = try std.fmt.allocPrint(testing.allocator,
        \\globalThis.popups = [];
        \\for (let i = 0; i < {d}; i++) popups.push(window.open('about:blank', '_blank'));
    , .{count});
    defer testing.allocator.free(open);
    try page.runScript(open);
    try inEachPopup(page, activity.setup);
    // start() settles, the first writes go in flight, messages are
    // delivered.
    _ = try browser.runEventLoopBlocking(20);
    if (activity.then) |then| {
        try inEachPopup(page, then);
        _ = try browser.runEventLoopBlocking(20);
    }
    switch (how) {
        .by_script => {
            try page.runScript("for (const w of popups) w.close();");
            try until(browser, "popups.every(w => w.closed)");
            // close() queues the definitely close; let it run.
            _ = try browser.runEventLoopBlocking(50);
        },
        .by_host => {
            // WebDriver's Close Window, as the WPT runner closes the windows
            // a file left open: HTML "close a top-level traversable".
            var ids: [n + 2]u64 = undefined;
            const open_count = browser.traversableIds(&ids);
            const host = browser.hostTraversableId();
            for (ids[0..@min(open_count, ids.len)]) |id| {
                if (host != null and id == host.?) continue;
                try browser.closeTraversable(id);
            }
            try until(browser, "popups.every(w => w.closed)");
        },
    }
    try page.runScript("globalThis.popups = null;");
}

fn closedPopupsTest(comptime activity: Activity, comptime how: Close, comptime label: []const u8) fn () anyerror!void {
    return struct {
        fn body() !void {
            try closedPopups(activity, how, label);
        }
    }.body;
}

test "closed popups that started no streams work leave no record and no native context (the control)" {
    try onFreshThread(closedPopupsTest(none, .by_host, "none"));
}

test "popups closed by the host with a read pending leave no record and no native context" {
    try onFreshThread(closedPopupsTest(pending_read, .by_host, "pending read"));
}

test "popups closed by their own window.close() with a read pending leave no record and no native context" {
    try onFreshThread(closedPopupsTest(pending_read, .by_script, "pending read"));
}

test "popups closed with a chunk in a readable stream's queue leave no record and no native context" {
    try onFreshThread(closedPopupsTest(queued_chunk, .by_host, "queued chunk"));
}

test "popups closed with a write in flight and one queued leave no record and no native context" {
    try onFreshThread(closedPopupsTest(stalled_write, .by_host, "stalled write"));
}

test "popups closed with an abort waiting for a write in flight leave no record and no native context" {
    try onFreshThread(closedPopupsTest(pending_abort, .by_host, "pending abort"));
}

test "popups closed with a pipe whose destination never finishes a write leave no record and no native context" {
    try onFreshThread(closedPopupsTest(stalled_pipe, .by_host, "stalled pipe"));
}

test "popups closed with a pipe shutting down behind a write leave no record and no native context" {
    try onFreshThread(closedPopupsTest(pipe_shutting_down, .by_host, "pipe shutting down"));
}

test "popups closed with a tee one branch of which is canceled leave no record and no native context" {
    try onFreshThread(closedPopupsTest(tee_canceled, .by_host, "tee canceled"));
}

test "popups closed with a TransformStream write waiting for backpressure leave no record and no native context" {
    try onFreshThread(closedPopupsTest(transform_backpressure, .by_host, "transform backpressure"));
}

test "popups closed with a TransformStream flush pending leave no record and no native context" {
    try onFreshThread(closedPopupsTest(transform_flush, .by_host, "transform flush"));
}

test "popups closed with a TransformStream cancel pending leave no record and no native context" {
    try onFreshThread(closedPopupsTest(transform_cancel, .by_host, "transform cancel"));
}

test "popups closed with an async iterator's next() pending leave no record and no native context" {
    try onFreshThread(closedPopupsTest(iterator_next, .by_host, "iterator next"));
}

test "popups closed with a cancel pending leave no record and no native context" {
    try onFreshThread(closedPopupsTest(cancel_pending, .by_host, "cancel pending"));
}

test "popups closed with a transferred WritableStream closed leave no record and no native context (the transfer's control)" {
    try onFreshThread(closedPopupsTest(transfer_closed, .by_host, "transfer closed"));
}

test "popups closed with a transferred WritableStream left open, its pipe waiting for a chunk, leave no record and no native context" {
    try onFreshThread(closedPopupsTest(transfer_open, .by_host, "transfer open"));
}

test "popups closed with a transferred WritableStream's writes waiting for backpressure leave no record and no native context" {
    try onFreshThread(closedPopupsTest(transfer_write, .by_host, "transfer write"));
}

test "popups closed with a ReadableStream.from read waiting on its iterator leave no record and no native context" {
    try onFreshThread(closedPopupsTest(from_pending, .by_host, "from pending"));
}
