//! The settle-wait of the tests that run a page on a profile directory
//! (tests/browser prof1_* and prof2_*): turn the Browser's event loop until
//! the page's promise has settled, and call it a hang only once the page's
//! storage has stopped moving.
//!
//! Waits for the condition, not for a count of turns: runEventLoopBlocking
//! returns once nothing is pending, so a turn spent waiting on another
//! thread is not the 10 ms it is given, and with a profile directory each
//! storage operation is a job on the Browser's storage sequence that
//! commits to disk (kit/sqlite, synchronous=FULL: an fsync each) - lane
//! flakes9, queue 188.
//!
//! The guard bounds a stall, not the chain (GH #406, lane flk9). A page's
//! chain of storage operations takes as long as its fsyncs: on server2
//! beside six writers fsyncing 128 MB files and 32 busy loops,
//! prof2_storage_sequence_test's worker test failed 4 of 8 runs against a
//! 120 s guard on the whole wait. In each failing 120 s the sequence ran 25
//! to 29 of the test's 40 commits, and kit/sqlite's COMMIT took 114 to
//! 119 s of it (4.3 s each on average, up to 12.7 s): the chain moved to
//! the last second, and every answer reached the page. So the guard
//! restarts each time the Browser's storage sequence is handed a job
//! (StorageSequence.postedCount): each operation of a page's chain posts
//! its job once the one before it has answered, so the count stops only
//! when the chain does - an answer lost, a job that never ends, a sequence
//! held for good. A Browser with no profile directory has no sequence, and
//! nothing its page waits for is on a disk: there the guard bounds the
//! whole wait.
const std = @import("std");
const testing = std.testing;
const Browser = @import("browser").Browser;
const platform = @import("platform");
const storage = @import("storage");

/// The guard the tests wait with: a page whose storage takes no new job
/// this long is a hang.
pub const guard_ns: u64 = 120 * std.time.ns_per_s;

fn evaluate(browser: *Browser, source: []const u8) ![]u8 {
    const ctx = browser.current_context orelse return error.NoContext;
    return ctx.evaluateScriptToString(source, testing.allocator);
}

/// Turn the Browser's loop until the page's `globalThis.answer` is no
/// longer 'pending', and answer it (the caller frees it), with `guard_ns`.
pub fn awaitAnswer(browser: *Browser) ![]u8 {
    return awaitAnswerWithin(browser, guard_ns);
}

/// `awaitAnswer` with a guard of `guard` nanoseconds: error.NeverSettled
/// once that long has passed since the Browser's storage sequence was last
/// handed a job (since the call, for a Browser with no sequence).
pub fn awaitAnswerWithin(browser: *Browser, guard: u64) ![]u8 {
    const sequence = browser.scope.existing(storage.StorageSequence);
    var posted: u64 = if (sequence) |s| s.postedCount() else 0;
    var since_ns = platform.monotonicNow().ns;
    while (true) {
        const answer = try evaluate(browser, "globalThis.answer");
        if (!std.mem.eql(u8, answer, "pending")) return answer;
        testing.allocator.free(answer);
        const now_ns = platform.monotonicNow().ns;
        // Looked at before the guard: a look that comes late (this thread
        // held back) still counts the jobs posted meanwhile.
        if (sequence) |s| {
            const now_posted = s.postedCount();
            if (now_posted != posted) {
                posted = now_posted;
                since_ns = now_ns;
            }
        }
        if (now_ns - since_ns > guard) return error.NeverSettled;
        _ = try browser.runEventLoopBlocking(10);
    }
}
