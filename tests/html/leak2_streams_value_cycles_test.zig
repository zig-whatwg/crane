//! The values a stream holds for script are traced from it, never held
//! strongly (lane leak2, queue 34): a readable controller's and a writable
//! controller's [[queue]] chunks, and a WritableStream's pending abort
//! reason - as Blink's QueueWithSizes::ValueSizePair::Trace (its
//! TraceWrapperV8Reference value_) and WritableStream::Trace (its
//! PendingAbortRequest's reason_) keep them (core/streams/
//! queue_with_sizes.cc, writable_stream.cc).
//!
//! Each was a strong engine handle: a root. A chunk or a reason that reaches
//! back to its stream - an object script tagged with its stream, a closure -
//! kept the stream, and everything it reaches, for its realm's life.
//!
//! Batch 2: a stream's PENDING promises and ReadableStream.from's iterator
//! record. A pending promise's capability (its resolver and promise) was a
//! strong engine handle - realm-tagged, so weakened when its realm detaches,
//! but a root while the realm is attached - and so was the iterator record:
//! a reaction script hangs on a pending read, write, ready or closed promise
//! that reaches its reader or writer (`r.read().then(() => r)` on a stream
//! that never enqueues), or an iterator whose next() reaches its stream, kept
//! the whole stream for its realm's life. Blink traces the resolver from its
//! owner (ScriptPromiseResolverBase::Trace visits resolver_; the reader's
//! read_requests_, WritableStream's write_requests_ and the writer's
//! resolvers are Members); Gecko traces the from() iterator record.
//!
//! Red side: each cycle, built 200 times and dropped, must collect.
//! Green side: a value only its stream keeps survives collections while the
//! stream is reachable, and reaches script as it was.
const std = @import("std");
const testing = std.testing;
const probe = @import("refcount_probe.zig");
const Page = probe.Page;

const slack: usize = 64;

/// Settle, and fail when the live instances grew past `slack`.
fn expectCollected(page: Page, comptime label: []const u8) !void {
    try page.settle();
    const grown = page.grown();
    if (grown > slack) {
        std.debug.print("leak2 cycle retained ({s}): {d} live instances above baseline (slack {d})\n", .{ label, grown, slack });
        return error.CycleRetained;
    }
}

fn readableQueueCycle() !void {
    const page = try Page.open("");
    defer page.close();
    try page.run(
        \\for (let i = 0; i < 200; i++) {
        \\  let controller;
        \\  const stream = new ReadableStream({ start(c) { controller = c; } });
        \\  controller.enqueue({ stream });
        \\}
    );
    try expectCollected(page, "readable [[queue]] chunk");
}

test "a ReadableStream whose queued chunk reaches it collects" {
    try probe.onFreshThread(readableQueueCycle);
}

fn writableQueueCycle() !void {
    const page = try Page.open("");
    defer page.close();
    // The first write goes in flight once start() has settled, and its
    // sink never settles: both chunks stay in the controller's [[queue]]
    // (the one in flight until its write settles, WritableStreamDefault-
    // ControllerProcessWrite step 4.4).
    try page.run(
        \\for (let i = 0; i < 200; i++) {
        \\  const writer = new WritableStream({ write() { return new Promise(() => {}); } }).getWriter();
        \\  writer.write({ writer });
        \\  writer.write({ writer });
        \\}
    );
    try expectCollected(page, "writable [[queue]] chunk");
}

test "a WritableStream whose queued chunks reach its writer collects" {
    try probe.onFreshThread(writableQueueCycle);
}

fn abortReasonCycle() !void {
    const page = try Page.open("");
    defer page.close();
    try page.run(
        \\globalThis.writers = [];
        \\for (let i = 0; i < 200; i++) {
        \\  const writer = new WritableStream({ write() { return new Promise(() => {}); } }).getWriter();
        \\  writer.write(i);
        \\  writers.push(writer);
        \\}
    );
    // Each write in flight now (start() settled): the abort waits for it.
    try page.settle();
    try page.run(
        \\for (const writer of writers) writer.abort({ writer });
        \\writers = null;
    );
    try expectCollected(page, "[[pendingAbortRequest]] reason");
}

test "a WritableStream whose pending abort's reason reaches it collects" {
    try probe.onFreshThread(abortReasonCycle);
}

fn valuesSurvive() !void {
    const page = try Page.open("");
    defer page.close();
    try page.run(
        \\globalThis.results = [];
        \\{
        \\  // A readable stream's queued chunks: read after collections.
        \\  let controller;
        \\  globalThis.rs = new ReadableStream({ start(c) { controller = c; } });
        \\  controller.enqueue({ name: 'first' });
        \\  controller.enqueue({ name: 'second' });
        \\  // A writable stream's queued chunks: written after collections.
        \\  globalThis.release = null;
        \\  globalThis.written = [];
        \\  globalThis.ws = new WritableStream({
        \\    write(chunk) { written.push(chunk.name); if (!release) return new Promise((r) => { release = r; }); },
        \\    abort(reason) { results.push('abort:' + reason.name); },
        \\  });
        \\  globalThis.writer = ws.getWriter();
        \\  writer.write({ name: 'one' });
        \\  writer.write({ name: 'two' });
        \\  writer.write({ name: 'three' });
        \\}
    );
    try page.settle();
    // Nothing but their streams keeps the chunks.
    try page.run(
        \\const reader = rs.getReader();
        \\reader.read().then(r => results.push('read:' + r.value.name));
        \\reader.read().then(r => results.push('read:' + r.value.name));
        \\release();
    );
    try page.settle();
    try page.expect("written.join()", "one,two,three");
    // An abort waiting for a write in flight, its reason kept only by the
    // stream through collections: the sink's abort() receives it.
    try page.run(
        \\globalThis.ws2 = new WritableStream({
        \\  write() { return new Promise((r) => { globalThis.release2 = r; }); },
        \\  abort(reason) { results.push('abort:' + reason.name); },
        \\});
        \\globalThis.writer2 = ws2.getWriter();
        \\writer2.write('in flight');
    );
    try page.settle();
    try page.run("writer2.abort({ name: 'kept' });");
    try page.settle();
    try page.run("release2();");
    try page.settle();
    try page.expect("results.sort().join('|')", "abort:kept|read:first|read:second");
}

test "queued chunks and a pending abort's reason live as long as their streams" {
    try probe.onFreshThread(valuesSurvive);
}

// ============================================================================
// Batch 2: pending promises and the from() iterator record
// ============================================================================

fn cycleOf(comptime source: []const u8, comptime label: []const u8) fn () anyerror!void {
    return struct {
        fn body() !void {
            const page = try Page.open("");
            defer page.close();
            try page.run(source);
            try expectCollected(page, label);
        }
    }.body;
}

test "a reader whose pending read's reaction reaches it collects" {
    try probe.onFreshThread(cycleOf(
        \\for (let i = 0; i < 200; i++) {
        \\  const reader = new ReadableStream().getReader();
        \\  reader.read().then(() => reader);
        \\}
    , "pending read promise"));
}

test "a reader whose pending closed promise's reaction reaches it collects" {
    try probe.onFreshThread(cycleOf(
        \\for (let i = 0; i < 200; i++) {
        \\  const reader = new ReadableStream().getReader();
        \\  reader.closed.then(() => reader);
        \\}
    , "pending [[closedPromise]]"));
}

test "a writer whose pending write's reaction reaches it collects" {
    try probe.onFreshThread(cycleOf(
        \\for (let i = 0; i < 200; i++) {
        \\  const writer = new WritableStream({ write() { return new Promise(() => {}); } }).getWriter();
        \\  writer.write(i).then(() => writer);
        \\  writer.write(i).then(() => writer);
        \\}
    , "pending write requests"));
}

test "a writer whose pending ready promise's reaction reaches it collects" {
    try probe.onFreshThread(cycleOf(
        \\for (let i = 0; i < 200; i++) {
        \\  const writer = new WritableStream({}, { highWaterMark: 0 }).getWriter();
        \\  writer.ready.then(() => writer);
        \\}
    , "pending [[readyPromise]]"));
}

test "a ReadableStream.from stream whose iterator reaches it collects" {
    try probe.onFreshThread(cycleOf(
        \\for (let i = 0; i < 200; i++) {
        \\  let stream;
        \\  const iterator = { next() { return { value: stream, done: false }; } };
        \\  stream = ReadableStream.from({ [Symbol.asyncIterator]() { return iterator; } });
        \\}
    , "from() iterator record"));
}

fn pendingPromisesSurvive() !void {
    const page = try Page.open("");
    defer page.close();
    // Script keeps each promise and what will settle it - never the reader,
    // the writer or the stream, which only their promises' owners keep.
    try page.run(
        \\globalThis.results = [];
        \\{
        \\  let readable;
        \\  const reader = new ReadableStream({ start(c) { readable = c; } }).getReader();
        \\  globalThis.readable = readable;
        \\  reader.read().then(r => results.push('read:' + r.value));
        \\  reader.closed.then(() => results.push('closed'));
        \\  let release;
        \\  const writer = new WritableStream({ write() { return new Promise(r => { release = r; }); } }, { highWaterMark: 1 }).getWriter();
        \\  writer.write('a').then(() => results.push('wrote:a'));
        \\  writer.write('b').then(() => results.push('wrote:b'));
        \\  writer.ready.then(() => results.push('ready'));
        \\  globalThis.releaseWrite = () => release();
        \\  globalThis.fromStream = ReadableStream.from((function* () { yield 'x'; yield 'y'; })());
        \\}
    );
    try page.settle();
    try page.run(
        \\readable.enqueue('chunk'); readable.close();
        \\releaseWrite();
        \\(async () => { for await (const v of fromStream) results.push('from:' + v); })();
    );
    try page.settle();
    try page.run("releaseWrite();");
    try page.settle();
    try page.expect("results.sort().join('|')", "closed|from:x|from:y|read:chunk|ready|wrote:a|wrote:b");
}

test "pending promises and a from() iterator live as long as what will settle or read them" {
    try probe.onFreshThread(pendingPromisesSurvive);
}

// ============================================================================
// js.Hold.give's guard: a hold's wrapper goes only with its realm
// ============================================================================

fn pullReactionEndsAfterScriptDroppedItsStream() !void {
    const page = try Page.open("");
    defer page.close();
    // A pull waiting on a promise that only `release` settles, and nothing
    // else of the stream script's: the pull reaction's hold (a counted keep
    // on the controller) is all that keeps the controller, and through its
    // edges the stream and the reader, while script collects. The second
    // pull waits on a promise nothing holds: the collector takes it, and its
    // reaction is DROPPED with the realm alive.
    try page.run(
        \\globalThis.results = [];
        \\(() => {
        \\  let pulls = 0;
        \\  const rs = new ReadableStream({
        \\    pull(c) {
        \\      if (pulls++ > 0) return new Promise(() => {});
        \\      return new Promise((r) => { globalThis.release = () => { c.enqueue('chunk'); r(); }; });
        \\    },
        \\  });
        \\  rs.getReader().read().then((v) => results.push('read:' + v.value));
        \\})();
    );
    try page.settle();
    // The reaction ends with its stream unreachable from script but its
    // realm alive: its give finds the keep it took (one that found none is
    // an error log, which fails the test), the read is fulfilled.
    try page.run("release(); globalThis.release = null;");
    try page.settle();
    try page.expect("results.join()", "read:chunk");
    // Both reactions over - one ended, one dropped - and every keep given
    // back: the stream is the collector's.
    try expectCollected(page, "a stream whose pull reactions ended and were dropped");
}

test "a pull reaction whose stream script dropped ends, and its hold's keep is given back with the realm alive" {
    try probe.onFreshThread(pullReactionEndsAfterScriptDroppedItsStream);
}
