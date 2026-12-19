# Testing: A give-up reads the watched thread's state, not the clock or its task count

**Date**: 2026-12-18
**Lesson**: To tell a Browser that stopped from one a starved host makes slow, a test's give-up on a host call reads the Browser thread itself: whether it is runnable, and whether its CPU time moved. A wall-clock limit cannot tell the two apart. Nor can a count of the loop's tasks or turns, because one unit of a busy page's work can outlast the whole quiet window.

**Why**: A host call (BrowserHost.evaluate, a navigation's readiness wait) is answered when the Browser's thread reaches it. At macOS background QoS beside busy loops, one rendering update of a growing infinite-scroll page took most of a minute of wall time. All that time the thread was inside one unit of work: it finished no task and started no turn. A heartbeat built on the loop's counters reads that as "stopped", exactly like the 30 s wall limit it was meant to replace. The thread's own state does not: a starved or busy thread is runnable, or uses CPU, while a stopped one waits and uses nothing.

**What Happened**: GH #616. Lane flk613 first proposed a heartbeat on the event loop's task count. A census of busynav1 'busy page 2' at background QoS (100 runs, every host call of 500 ms or more logged with its tasks, turns and longest stretch with no task) gave these figures:
- 2 runs failed with error.Timeout;
- in every call of 10 s or more, the longest stretch with no task finished was nearly the whole call;
- the two that gave up had tasks=0 and turns=0 for 30 s.
The proposal was changed to read the thread: Linux /proc/self/task/<tid>/stat, its state and utime + stime; macOS proc_pidinfo PROC_PIDTHREADID64INFO, its pth_run_state and CPU times. Prior art:
- Chromium's GPU watchdog grants more time while its watched thread has used less CPU time than a timeout, and caps the grants;
- Gecko's hang monitor ignores a check whose own timer fired late, and ends at a permahang limit.

**Fix**:
- BrowserHost (test builds only): `test_give_up`, holding {read, quiet_ms, limit_ms, note}. A call waits while the thread is runnable or its CPU time moves, and gives up after quiet_ms with neither (it stopped) or after limit_ms in all (it works without answering).
- tests/support/give_up.zig: `threadState` reads the thread, and `host_call_limit_ms` = 180 s.
- busynav1 (`host_give_up`) and f3_worker_fixture (`Options.give_up`) opt in.
- Deterministic tests: tests/browser/flk613_host_give_up_test.zig holds the Browser's thread with a spinning task (working: the call waits), a futex-blocked task (stopped: the call gives up after the quiet limit) and a spinning task under a short limit.

**Takeaway**: **Before you build a heartbeat, measure the longest gap between its beats on a starved host. A unit of work longer than the quiet window makes a work counter read "stopped"; the thread's run state and CPU time do not.**
