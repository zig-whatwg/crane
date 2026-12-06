//! Lane queuetask1 batch 5 ([ruling queuetask1-10]): a global task posted
//! from another thread names the receiving thread's Window
//! (runtime.CrossThreadTask.global), and the window event loop classifies
//! it as any task - run while that Window's Document is fully active, kept
//! with a cached page, dropped once the page is gone. The Web Locks tasks
//! post so.
//!
//! What these pin, over the real loop (the classification itself is pinned
//! in src/browser/event_loop.zig's tests):
//! - a lock granted to a removed frame's request is still freed, and a
//!   request another tab made waiting behind it gets the lock: the dropped
//!   grant's lock goes with its environment's end;
//! - a worker's thread posting lock grants to a frame while that frame's
//!   Window is torn down: the poster copies the Window it was handed and
//!   never reads it (run under -Dsanitize-thread by the verify step).
//!
//! Over the inst2 fixture: http://localhost pages, a secure context, which
//! Web Locks need, and tabs. tests/html is one executable: the engine may
//! already be started.
const std = @import("std");
const testing = std.testing;
const fixture_mod = @import("inst2_tabs_fixture.zig");

const Fixture = fixture_mod.Fixture;

/// A noopener popup: another tab, a browsing context group of its own.
const open_noopener = "window.open('/other.html', '_blank', 'noopener'); true";

test "a lock granted to a removed frame's request is freed, and another tab's waiting request gets it" {
    const fixture = try Fixture.start(testing.allocator);
    defer fixture.stop();
    const host = try fixture.hostTab();
    const other = try fixture.openTab(open_noopener, "/other.html");

    // The host holds the lock; a frame of the host page asks for it next,
    // and its callback would hold it for good.
    try fixture.run(host,
        \\globalThis.frameRan = false;
        \\globalThis.releaseHost = null;
        \\navigator.locks.request('qt1-gone', () => new Promise(r => { releaseHost = r; }));
        \\globalThis.f = document.body.appendChild(document.createElement('iframe'));
        \\f.contentWindow.navigator.locks.request('qt1-gone', () => { frameRan = true; return new Promise(() => {}); });
        \\true
    );
    try fixture.waitFor(host, "releaseHost !== null");
    // Another tab waits behind the frame.
    try fixture.run(other,
        \\globalThis.granted = false;
        \\navigator.locks.request('qt1-gone', () => { granted = true; });
        \\true
    );
    try fixture.turn(20);
    try fixture.expect(other, "granted", "false");

    // The host lets go - the lock goes to the frame, whose grant is posted
    // to the page's loop - and, a few microtasks later in the same
    // checkpoint, the frame is removed: its grant reaches a gone Window.
    try fixture.run(host,
        \\releaseHost();
        \\let p = Promise.resolve();
        \\for (let i = 0; i < 50; i++) p = p.then(() => {});
        \\p.then(() => { f.remove(); f = null; });
        \\true
    );
    // The frame's lock is released with its environment, and the other
    // tab's request is granted; the frame's callback never ran.
    try fixture.waitFor(other, "granted");
    try fixture.expect(host, "frameRan", "false");
    try fixture.run(host, "globalThis.held = 'pending'; navigator.locks.query().then(s => { held = s.held.map(l => l.name).join(); }); true");
    try fixture.waitFor(host, "held !== 'pending'");
    try fixture.expect(host, "held", "");
}

test "a worker's thread posts lock grants to a frame while the frame's Window is torn down" {
    const fixture = try Fixture.start(testing.allocator);
    defer fixture.stop();
    const host = try fixture.hostTab();
    for (0..3) |_| {
        // A worker and a frame take turns with the lock as fast as they can:
        // each of the worker's releases, on the worker's thread, grants the
        // frame's waiting request - posted from that thread to the page's
        // loop, naming the frame's Window - while the page removes the
        // frame. (A removed frame's next request rejects: its loop stops.)
        try fixture.run(host,
            \\globalThis.workerDone = false;
            \\globalThis.f = document.body.appendChild(document.createElement('iframe'));
            \\{
            \\  const locks = f.contentWindow.navigator.locks;
            \\  const again = () => locks.request('qt1-race', () => {}).then(again, () => {});
            \\  again();
            \\}
            \\globalThis.w = new Worker(URL.createObjectURL(new Blob([
            \\  "(async () => { for (let i = 0; i < 400; i++) { await navigator.locks.request('qt1-race', async () => { await null; }); if (i === 50) postMessage('cycling'); } postMessage('done'); })();"
            \\], { type: 'text/javascript' })));
            \\w.onmessage = (e) => { if (e.data === 'cycling') { f.remove(); f = null; } else workerDone = true; };
            \\true
        );
        try fixture.waitFor(host, "workerDone");
        try fixture.expect(host, "f", "null");
        try fixture.run(host, "w.terminate(); w = null; true");
        try fixture.turn(20);
    }
    // Nothing is left holding or waiting for the lock.
    try fixture.run(host, "globalThis.state = 'pending'; navigator.locks.query().then(s => { state = s.held.length + '/' + s.pending.length; }); true");
    try fixture.waitFor(host, "state !== 'pending'");
    try fixture.expect(host, "state", "0/0");
}
