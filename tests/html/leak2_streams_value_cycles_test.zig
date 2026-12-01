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
