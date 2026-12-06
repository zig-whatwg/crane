# Testing: An order a real-time priority rule can raise is a host-speed test on the wall clock

**Date**: 2026-12-06
**Lesson**: When the engine raises a task's priority after a stretch of real time (Chromium's kRenderingStarved: a frame 100 ms after the last one runs ahead of every task), a test of the ordinary order on the real clock passes only while the host keeps the scenario under that stretch. Run it on the virtual clock, and move the clock in the test exactly as far as the scenario needs.

**Why**: The busy-wait standing in for a long task counts wall time. A preempted thread finishes it late, and the next drain may also start late. Both add to the time since the last frame, which the starvation rule reads. Past 100 ms the engine is right to run the frame first, so the test fails although nothing is wrong.

**What Happened**: tests/html/loop1_rendering_task_test.zig "the rendering task runs behind the tasks queued before its refresh moment and ahead of those queued after it" failed once in a loaded macOS gate with 'raf m n' (queue 253).
- Lane flakes10 ran a timeline copy alternately with main's test on chat2.
- Under 2 cold builds, 2 writers and 4 busy loops, with the launcher at utility QoS, both passed 30/30. The worst gap from the frame's end to the drain was 51 ms.
- With the launcher at BACKGROUND QoS beside 8 busy loops at default QoS, main failed 7/30 with the gate's output.
- The copy split exactly at the bound: every 'raf m n' run began that drain 103-281 ms after the frame ended, and every 'm raf n' run at 101 ms or less. A quiet run leaves 26 ms.
- On the virtual clock the same scenario passed 30/30 under that starvation.

**Fix**:
1. Find the rule that reads real time: the starvation bound, a long-task threshold, a timeout. Record the scenario's own timestamps beside the order, and look for a split at the rule's number.
2. Move the scenario to the testing platform's virtual clock (`.platform = .{ .virtual_clock = true }`). A native task stands for the long task and moves the clock just past the refresh moment (`platform.adapter.advanceClock`). Check the scenario's premise first: here, that the moment is under the bound since the last frame end.
3. Leave on the real clock any test whose order only gets MORE likely under load: here the starved order.
4. To reproduce on a pool Mac, clamp the launcher to background QoS beside default-QoS busy loops. Utility QoS beside busy loops did not stretch the gap far enough.

**Takeaway**: **If a priority rule reads elapsed real time, a wall-clock test of the order below the threshold measures the host; put the scenario on the virtual clock and move it exactly as far as the scenario needs.**
