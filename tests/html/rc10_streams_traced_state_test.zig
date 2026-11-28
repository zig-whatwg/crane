//! A streams object's own values are traced from it, never held strongly
//! (lane rc10, fix 2): a ReadableStream's and a WritableStream's
//! [[storedError]], a reader's [[closedPromise]], a writer's
//! [[closedPromise]] and [[readyPromise]], a BYOB request's [[view]], and a
//! byte controller's pull-into and queue buffers (fix 3) - as Blink's
//! ReadableStream, WritableStream, ReadableStreamGenericReader,
//! WritableStreamDefaultWriter, ReadableStreamBYOBRequest and
//! ReadableByteStreamController Trace() them.
//!
//! Each was an owned engine handle: a root. A value that reaches back to its
//! object - an error's stack closures or a property, a promise rejected with
//! such an error, a view an author tagged - kept the object, and everything
//! it reaches, for its realm's life. WPT's bug-finding handle gate found it
//! across realms (streams/readable-byte-streams/crashtests/
//! from-cross-realm-error.html and from-cross-realm.html: a heap snapshot's
//! (Global handles) -> Error, -> rejected Promise and -> Uint8Array roots);
//! the cycles below are the same roots inside one realm.
//!
//! Red side: each cycle, built 200 times and dropped, must collect.
//! Green side: a value only its object keeps survives collections while the
//! object is reachable.
const std = @import("std");
const testing = std.testing;
const probe = @import("refcount_probe.zig");
const Page = probe.Page;

const slack: usize = 64;

/// Run `body`, settle, and fail when the live instances grew past `slack`.
fn expectCollected(comptime body: []const u8, comptime label: []const u8) !void {
    const page = try Page.open("");
    defer page.close();
    try page.run(body);
    try page.settle();
    const grown = page.grown();
    if (grown > slack) {
        std.debug.print("rc10 cycle retained ({s}): {d} live instances above baseline (slack {d})\n", .{ label, grown, slack });
        return error.CycleRetained;
    }
}

fn readableStoredErrorCycle() !void {
    try expectCollected(
        \\for (let i = 0; i < 200; i++) {
        \\  let controller;
        \\  const stream = new ReadableStream({ start(c) { controller = c; } });
        \\  const e = new Error('cycle');
        \\  e.stream = stream;
        \\  controller.error(e);
        \\}
    , "ReadableStream [[storedError]]");
}

test "an errored ReadableStream whose stored error reaches it collects" {
    try probe.onFreshThread(readableStoredErrorCycle);
}

fn readerClosedPromiseCycle() !void {
    try expectCollected(
        \\for (let i = 0; i < 200; i++) {
        \\  let controller;
        \\  const stream = new ReadableStream({ start(c) { controller = c; } });
        \\  const reader = stream.getReader();
        \\  const e = new Error('cycle');
        \\  e.reader = reader;
        \\  controller.error(e);
        \\}
    , "reader [[closedPromise]]");
}

test "a reader whose closed promise is rejected with an error that reaches it collects" {
    try probe.onFreshThread(readerClosedPromiseCycle);
}

fn writableStoredErrorCycle() !void {
    try expectCollected(
        \\for (let i = 0; i < 200; i++) {
        \\  let controller;
        \\  const stream = new WritableStream({ start(c) { controller = c; } });
        \\  const e = new Error('cycle');
        \\  e.stream = stream;
        \\  controller.error(e);
        \\}
    , "WritableStream [[storedError]]");
}

test "an errored WritableStream whose stored error reaches it collects" {
    try probe.onFreshThread(writableStoredErrorCycle);
}

fn writerPromisesCycle() !void {
    try expectCollected(
        \\for (let i = 0; i < 200; i++) {
        \\  let controller;
        \\  const stream = new WritableStream({ start(c) { controller = c; } });
        \\  const writer = stream.getWriter();
        \\  const e = new Error('cycle');
        \\  e.writer = writer;
        \\  controller.error(e);
        \\}
    , "writer [[closedPromise]] and [[readyPromise]]");
}

test "a writer whose closed and ready promises are rejected with an error that reaches it collects" {
    try probe.onFreshThread(writerPromisesCycle);
}

fn byobViewCycle() !void {
    try expectCollected(
        \\for (let i = 0; i < 200; i++) {
        \\  const stream = new ReadableStream({
        \\    type: 'bytes',
        \\    pull(c) { const request = c.byobRequest; if (request) request.view.request = request; },
        \\  });
        \\  stream.getReader({ mode: 'byob' }).read(new Uint8Array(16));
        \\}
    , "BYOB request [[view]]");
}

test "a BYOB request whose view reaches it collects" {
    try probe.onFreshThread(byobViewCycle);
}

fn pullIntoBufferCycle() !void {
    try expectCollected(
        \\for (let i = 0; i < 200; i++) {
        \\  const stream = new ReadableStream({
        \\    type: 'bytes',
        \\    pull(c) { const request = c.byobRequest; if (request) request.view.buffer.request = request; },
        \\  });
        \\  stream.getReader({ mode: 'byob' }).read(new Uint8Array(16));
        \\}
    , "pull-into descriptor's buffer");
}

test "a pending BYOB read whose pull-into buffer reaches its request collects" {
    try probe.onFreshThread(pullIntoBufferCycle);
}

fn tracedValuesSurvive() !void {
    const page = try Page.open("");
    defer page.close();
    try page.run(
        \\globalThis.results = [];
        \\{
        \\  const rs = new ReadableStream({ start(c) { c.error(new Error('readable kept')); } });
        \\  globalThis.rs = rs;
        \\  let wc;
        \\  const ws = new WritableStream({ start(c) { wc = c; } });
        \\  globalThis.writer = ws.getWriter();
        \\  wc.error(new Error('writable kept'));
        \\  let erroredLater;
        \\  const rs2 = new ReadableStream({ start(c) { erroredLater = c; } });
        \\  globalThis.reader2 = rs2.getReader();
        \\  globalThis.errorLater = () => erroredLater.error(new Error('closed kept'));
        \\  const bytes = new ReadableStream({ type: 'bytes', pull(c) { globalThis.byob = c.byobRequest; } });
        \\  globalThis.byobRead = bytes.getReader({ mode: 'byob' }).read(new Uint8Array(16));
        \\}
    );
    // Nothing but their objects keeps the errors, the promises or the view.
    try page.settle();
    try page.run(
        \\errorLater();
        \\rs.getReader().closed.catch(e => results.push('rs:' + e.message));
        \\writer.closed.catch(e => results.push('closed:' + e.message));
        \\writer.ready.catch(e => results.push('ready:' + e.message));
        \\reader2.closed.catch(e => results.push('reader:' + e.message));
        \\results.push('same:' + (reader2.closed === reader2.closed && writer.ready === writer.ready));
        \\results.push('view:' + (byob !== null && byob.view instanceof Uint8Array ? byob.view.byteLength : 'none'));
    );
    try page.settle();
    try page.expect("results.sort().join('|')", "closed:writable kept|reader:closed kept|ready:writable kept|rs:readable kept|same:true|view:16");
    // The BYOB request still answers: a respond fulfils the read.
    try page.run("byob.view[0] = 7; byob.respond(1); byobRead.then(r => results.push('read:' + r.value[0] + ':' + r.value.byteLength));");
    try page.settle();
    try page.expect("results.filter(r => r.startsWith('read:')).join()", "read:7:1");
}

test "a stream's stored error, its reader's and writer's promises and a BYOB view live as long as their objects" {
    try probe.onFreshThread(tracedValuesSurvive);
}
