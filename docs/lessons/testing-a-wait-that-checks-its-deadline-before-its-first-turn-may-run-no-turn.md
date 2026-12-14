# Testing: A wait that checks its deadline before its first turn may run no turn at all

**Date**: 2026-12-14
**Lesson**: A bounded wait that reads the clock and then checks its deadline before its first turn can return having run no turn, when its thread is descheduled for the whole budget between those two reads. A caller that uses the wait to "end the task" then reads state the task's end never produced. Run the first turn before any deadline check, and when a test means "one turn", call one turn and assert that it ran.

**Why**: `Browser.runEventLoopBlocking(timeout_ms)` did this:

```zig
const start_time = clock.monotonicMillis();
const deadline = start_time + timeout_ms;
while (true) {
    const now = clock.monotonicMillis();
    if (now >= deadline) break;          // before the first turn
    _ = event_loop.runOnceBlocking(deadline - now);
    if (!event_loop.hasPendingWork()) break;
}
```

Its doc said "Pass 0 for single non-blocking check", but with 0 it ran nothing. With 10 it ran nothing whenever the scheduler took the thread away for 10 ms between the two clock reads. In Crane, the end of a task is the first step of a turn (`EventLoop.runOnceBlocking` step 1: the microtask checkpoint, then the storage checkpoint), so "no turn" means "the task never ended": a localStorage write keeps its reservation in the Profile's bottle, and its other Browsers are never told.

**What Happened**: GH #444. oom418's reservations test wrote `localStorage.setItem('kept', '1')` outside a task, ended the task with `runEventLoopBlocking(10)`, and read the shared bottle. It failed once on macOS under load: 65,541 bytes reserved, which is the coalesced record's 64 KiB slack plus the 5 bytes of 'kept'='1', so no checkpoint had run.
- By the code, a turn that runs always gives the reservation back. The listed ways to run no turn were the deadline-first check, an agent already killed, and a frozen or reentrant loop. Only the deadline fits this test.
- Forced: a scratch build held the thread 11 ms at that step. The unchanged test failed 6 of 6 with the issue's exact number, and the trace read "runEventLoopBlocking(10) returned after 13461 us; loop turns 2 -> 2". Under the same hold, the same test ending its write with one `runOnceBlocking(0)` passed 5 of 5.
- Natural: loaded censuses on chat3 of the test's exact sequence ran 7,240,000 calls. One ran no turn: "NO-TURN pid=52011 call=39 set=false elapsed_us=18112 turns=45->45 killed=false frozen=false in_run_once=false", the process's 39th call, 18 ms with no turn and no other way out of the wait. 40,568 traced runs of the real test passed; its one failure was about 1 in 50,000 runs. The window is a few instructions wide, so a census bounds its rate and catches it rarely: the forced red is the proof, the natural trace the confirmation.
- The engine fix moved a test elsewhere: detplat1's virtual-clock test called runEventLoopBlocking(0) for "real time passes; the page's does not" and read 0 only because no turn ran. With the turn, step 3a of runOnceBlocking moved the virtual clock to the next timer (5000). Chromium's MOCK_TIME never advances a quit-when-idle run (base/test/task_environment.cc, MockTimeDomain::MaybeFastForwardToWakeUp), so a non-blocking turn (max_wait_ms 0) now leaves a virtual clock where it was ([ruling flk444-3]).

**Fix**:
1. In the engine, run the first turn before any deadline check: the loop's body is turn first, then `hasPendingWork`, then the deadline. Once the deadline has passed, the turn waits for nothing, which makes it the non-blocking check the doc promised (`Browser.runEventLoopBlocking`, [ruling flk444-1]).
2. Pin it with a test-build hold at the named step (`Browser.run_probe`). The field's type is chosen in the field, `if (builtin.is_test) RunProbe else void`, and a `@FieldType` size guard proves it is void elsewhere (the form lane flk441 found shifts nothing in a release build). With the hold, a thread held past the deadline still runs one turn, and `(0)` runs exactly one (tests/browser/flk444_run_event_loop_blocking_test.zig).
3. In a test helper that means "end the task", call exactly one turn, `loop.runOnceBlocking(0)`, and fail by name when the loop's `turns` did not move: a killed or frozen loop ends no task.
4. When a wait that did nothing starts doing its one turn, run every suite: a test that passed because nothing ran (detplat1's 0) shows what else the turn does (a virtual clock's fast-forward), and that is where the next fix goes.

**Takeaway**: **A bounded wait whose first act is a deadline check can do nothing at all on a loaded host. Run the work once before you check the clock, and when a test means "one turn", run one turn and assert that it ran.**
