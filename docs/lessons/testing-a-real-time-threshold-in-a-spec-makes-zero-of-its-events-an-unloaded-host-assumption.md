# Testing: A real-time threshold in the spec makes "zero of its events" an unloaded-host assumption

**Date**: 2026-11-29
**Lesson**: When the spec turns elapsed real time into an event (a long animation frame at 50 ms, a long task, a timeout), a test that asserts no such event after idle work assumes the host ran the work promptly. What holds on every host is the threshold: any event the code emitted must have met it.

**Why**: Long Animation Frames 3.2.1 "record rendering time" step 7 measures a frame from its first task's start to the rendering update and drops it only when that is under 50 ms. The time is wall time. A starved thread turns an idle rAF frame into a 50 ms one, and the spec then requires it be recorded.

**What Happened**: tests/html/rend1_update_the_rendering_steps_test.zig "idle rendering opportunities allocate no lazy state" and "steps 20 & 21 ..." asserted `completedFrames == 0` after an idle frame. They failed "expected 0, found 1" twice in macOS gates beside other jobs, and never in 30 quiet runs (queue 42). The failure was hard to reproduce. On macOS, 8 and 24 background-QoS spinners on the E cores: 0/15 each. On server1 pinned to one CPU: 8 spinners 0/20, then 32 spinners 1/20, with the gate's exact message. Part 1 of the second test starts the frame itself (recordTaskStartTime(now)), so the long frame's start was the test's own. The fix asserts the threshold instead. Every completed frame must have begun at least 50 ms less one 125 us tick before a reading taken after the loop settled. Its rendering update ended before that reading and its coarsened duration was at least 50 ms, so a frame recorded without the threshold still fails on a prompt host.

**Fix**:
1. Find the spec step that turns time into the event and whether that time is real time or work.
2. Replace "zero events" with "every event meets the threshold", measured against a reading the test takes itself (a CompletedFrame of a paint-timing-eligible root has no end time; the settle reading bounds it).
3. Reproduce with the strongest contained starvation: on Linux, the test and 32 spinners on one CPU. 8 was not enough for a frame-length stall.

**Takeaway**: **If the spec measures real time, "nothing happened" is a claim about the host; assert the spec's threshold on what did happen, and reproduce with starvation strong enough to stretch one task past it.**
