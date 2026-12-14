# Testing: Stamp each step with its thread's CPU time beside the wall clock to tell starvation from a wait

**Date**: 2026-12-14
**Lesson**: When a timed test fails only on a loaded host, trace the steps between its two marks on one monotonic clock, each stamp with the running thread's CPU time beside it. A step whose wall time is many times its CPU time was starved: the code was not waiting on anything. Then reproduce the starvation on purpose. macOS background QoS beside default-QoS busy loops does it; load alone did not. Finally, make the test assert the event it is about, posted in the order that exercises the code path, instead of the time.

**Why**:
- **The two causes look the same.** A pause that "waited out its debt" and a runaway that was slow to reach its heap limit both make the crash late. A wall-clock bound cannot say which, and reading the code finds candidates, not a cause.
- **The CPU column separates them.** `clock_gettime(CLOCK_THREAD_CPUTIME_ID)` beside `CLOCK_MONOTONIC` shows a starved step at once: its wall time is far above its CPU time, though it never waited. A code wait shows differently: one step between two stamps, the thread off the CPU, and the stamps around it on time.
- **Load is a weak lever on macOS.** The pool runs tests at utility QoS, so busy loops at the same QoS only share the CPU with them.

**What Happened**: GH #454, lane flk454. oom418_target_crashed_test bounded the crash at 5 s after a runaway Runtime.evaluate that the CPU throttle's pause runs. It failed once at 7,777 ms in a gate on chat3 (load 25 on 18 cores). A trace branch, never merged, stamped the session message's post, the pause's start and wake, the message's run, the near-heap-limit callback, the pause's end and reason, the crash's announcement and the test's receipt, each with the thread's CPU time.
- **Quiet (5 runs):** 100 ms. The heap fill took 67 ms of wall time on 58 ms of CPU, and the pause ended `killed-after-message`.
- **24 utility-QoS busy loops, load up to 33 (20 alone runs, plus the whole suite with the gate's seed):** 129-432 ms, every pause ended by the kill.
- **Runaway sent 1 s after the pause began to wait (5 runs):** the post woke the pause (`wakes=1`), 75-148 ms. In every earlier run the runaway was posted during the 30 ms task before the pause, so the wake path had never run.
- **Test at background QoS beside 18 default-QoS busy loops (4 runs):** 841, 2,943, 4,570 and 5,219 ms. In the 5,219 ms run, the fill took 3.66 s on 99 ms of CPU (a 2.7% share). The unwinding after the kill took another 0.97 s, the crash's delivery 0.49 s, and the pause still ended `killed-after-message`, 5.4 s before its deadline.
So the time went before the limit, by starvation, and the pause was never at fault.

**Fix**:
1. Give the code a record (a test-build probe, so release bytes stay identical): BrowserPause's `ThrottleRecord` counts the pause's waits and how each pause ended (deadline, interrupted, killed by the message it ran, killed, closed).
2. Drive the order the bug would hide in. The test waits for the pause's first wait before it sends the runaway, so the post must wake the pause.
3. Assert the event: one pause ended `killed_by_message`, none at its deadline. No time is asserted.
4. Prove the assertions red by mutation: (a) the post that no longer wakes the pause, (b) the pause's kill checks taken out. Both fail on the record.

**Takeaway**: **A wall time far above the thread's CPU time is starvation, not a wait - stamp both. On macOS, reproduce it with background QoS beside default-QoS busy loops, then assert the event the test is about in the order that exercises its path, never the time it took.**
