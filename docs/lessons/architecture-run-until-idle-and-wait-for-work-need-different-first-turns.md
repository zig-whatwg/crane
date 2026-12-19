# Architecture: A run until idle and a wait for work need different first turns

**Date**: 2026-12-18
**Lesson**: "Run the loop until it is idle, at most T" and "wait for work, at most T" share every turn but the first. Give each its own entry point. A wait for work sleeps on an idle loop, and that sleep is the point. A run until idle must not sleep there: on a loop already idle, its first turn waits for nothing. Each caller then names the one it means.

**Why**: `Browser.runEventLoopBlocking(t)` runs a turn, then stops when `hasPendingWork()` is false. That reads like "until idle". But its first turn computes its wait from the loop's wake-ups, and on an idle loop the only wake-ups are the idle memory steps (about 200 ms after the loop last worked) or nothing at all. So the turn sleeps until the next idle step or the whole `t`. That sleep is right for a caller waiting for something that does not count as pending work: an unreferenced timer such as the network idleness check, another thread's storage jobs, or engine-posted finalization tasks. It is how an idle Browser stops spinning (GH #138, #201). For a caller that meant "until idle", it is a stall.

**What Happened**: GH #630. `gc_bench --loop` called `runEventLoop(600_000)` after each batch. When a batch left the loop idle with no last task, the call slept the whole 600 s. With 2,000 cycles the run never finished, sitting at 0.1 s of CPU with every thread in a futex wait. Most batches returned in 0-200 ms, because the idle memory release bounded the wait while the idle stretch was young. One batch, once that step had run, took the whole bound. The audit found the same shape in five test helpers: `loop_settle.settle` (a 120 s bound, 131 callers), the WebDriver harness's `settle` (25 ms on every call), `oom_round.run`, `busy_browser` and detplat1's `runUntilIdle`. No host wait had it: CDP, MCP, WebDriver, the C API and `crane --dump-dom` all wait on a goal through `spinEventLoopUntil`, which is meant to sleep until something happens.

**Fix**:
1. Add `Browser.runEventLoopUntilIdle(bound)`. When `hasPendingWork()` is false on entry, its first turn waits 0. It still runs that turn, so GH #444's at-least-one-turn rule holds. Later turns run only while work is pending, so each one has a wake-up to wait for.
2. Leave `runEventLoopBlocking` as the wait-for-work entry, and say so in its doc.
3. Move only the callers whose intent is "until idle". A poll such as `for (..) { runEventLoopBlocking(10); check }` stays where it is: on a run-until-idle entry an idle poll becomes a hot spin.
4. Count the waits in the test; never time them. The loop's `before_wait` seam records each wait the loop asks for and ends it with a notify. On an idle loop the run until idle must ask for no wait at all, while the wait-for-work entry must still ask for one (tests/browser/wait1_run_until_idle_test.zig).

Every engine keeps the two modes apart:
- **Chromium:** `RunLoop::RunUntilIdle` versus `Run`. The pump quits a quit-when-idle run in `DoIdleWork`, before `event_.TimedWait`.
- **Gecko:** `NS_ProcessPendingEvents`, which processes events with mayWait false, versus `SpinEventLoopUntil`.
- **WebKit on glib:** `RunLoop::cycle` iterates with `MayBlock::No`.
- **libuv:** `uv_run` never sleeps when the loop is not alive.

WebKit's Cocoa `cycle` is the counterexample. It is `CFRunLoopRunInMode(mode, 0.05, true)` and can sleep 50 ms with nothing to do.

**Takeaway**: **When a loop entry returns at idle, ask what its first turn waits for on a loop that is idle already. "Until idle" and "wait for work" differ only there, so give them two names and pin each one by the waits it asks for, not by elapsed time.**
