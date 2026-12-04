# Testing: A pool test runs at utility QoS, where macOS stretches every sleep

**Date**: 2026-12-03
**Lesson**: Every `zig build` on the pool's macOS hosts runs at `taskpolicy -c utility`, through the pool's zig wrapper, and so does every test it starts. At that clamp macOS ends a 50 ms sleep after about 200 ms and a 300 ms sleep after 400-450 ms, even on an idle host. A test that races one thread's sleep against another thread's deadline has no slack there. End the wait on the condition, or on the waiting thread's own clock.

**Why**: The wrapper (`~/crane-bin/zig`) yields builds to WPT runs by clamping them to utility QoS, and the clamp is inherited by the test launcher and every test process. macOS delays a low-QoS thread's timer wake-ups. `kern.timer.coalescing_enabled` is 1, and the per-tier `kern.timer_coalesce_*` limits apply. The exact tier arithmetic was not derived. What was measured is the clamp's effect: the same test binary, the same idle host, with and without it. A margin chosen on a quiet unclamped run, 150 ms here, is all eaten before any CPU load arrives. Background QoS, the starvation lesson's recipe, stretches the sleeps further.

**What Happened**: wpt_runner's file_lock test "a waiter waits out a holder running a file's three runs under one hold" failed once in a chat3 gate (queue 181), with `error.HeldTooLong` at file_lock.zig:92. A holder thread slept 300 ms, then released the lock. The waiter's bound was 450 ms. On chat3, lane small7 ran an instrumented copy beside main's test, alternating them in one binary:
- Unclamped, the holder released at +304 to +310 ms and the waiter polled every ~60 ms.
- At utility, the holder released at +400 to +450 ms and the polls took ~200 ms. The test passed only because the waiter's next try also came late. `/bin/sleep 0.05` took 212 ms and `0.3` took 395 ms.
- At background beside 8 or 24 busy loops, the holder released up to +500 ms. Main's test failed 11 of 100 runs, each with the gate's exact trace. One timeline shows the release at +485 ms and the give-up at +455 ms: the lock really was held at the bound. So the product was right, and it was not a lock bug (a release before a give-up would have been).

**Fix**:
1. Measure before blaming the code. Record each actor's timestamps (thread start, release, first refusal, every poll) in a scratch copy of the test. Run it beside the unchanged test in the same binary (the launcher's `--filter`), alternating, under `taskpolicy -c utility` (what the gate ran) and `-c background` (starvation).
2. Remove the race with a second thread's timer. Here the waiter's own heartbeat releases the lock once it has waited past one run's bound, and `acquire` tries the lock after each sleep, before it checks its bound. The release is always seen, and no other thread has to be scheduled in time.
3. Prove it under the same conditions: main's test failed 11/100 at background; the fix failed 0/100 there and 0/40 at utility. Name the residual with its measured margin: a poll over 300 ms still fails, and the longest seen was 251 ms.

**Takeaway**: **On the pool's Macs a test's sleeps run at utility QoS, so a 50 ms sleep takes about 200 ms on an idle host. Never let a test's verdict ride on one thread's timer landing before another's deadline. Drive the event from the thread that checks the deadline, or wait on the condition.**
