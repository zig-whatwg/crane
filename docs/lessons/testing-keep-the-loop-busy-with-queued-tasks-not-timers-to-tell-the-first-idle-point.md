# Testing: To tell the first idle point from the next task, keep the loop busy with queued tasks, not timers

**Date**: 2026-11-30
**Lesson**: A red test for "X waits for the first idle point, not the next task" has to keep the event loop busy with work that runs AFTER a task queued at load. Use a chain of `window.postMessage` tasks, which are queued straight on the loop. Due timers do not do this: they run before a queued task, so both the fixed and the unfixed code wait behind them.

**Why**: The pre-fix code queued the favicon fetch as a task right after load. The fix waits for an idle period (HTML 8.1.7.3 step 5: no runnable task in any queue). A discriminating test needs work that is still runnable when the pre-fix task runs.
- A due timer's task is ahead of that queued task, so the pre-fix favicon waited behind 300 due timers too. The test passed before the fix.
- `setTimeout(0)` after load passed before the fix as well.
- A MessageChannel chain goes through the loop's task sink. At the time, the idle-start check missed the sink (`runnableQueued()` without `sink.hasPosted()`), so it failed at the fixed tip too. That bug went to lane idleattr1 and is fixed on main (d0aa8029d).
- `window.postMessage` queues on the loop directly (`loop.queueTask`), on the same queue as the pre-fix favicon task, so the chain is still running when that task runs.

**What Happened**: Lane icon2's ruling-icon2-8 test went through four forms: setTimeout(0), a MessageChannel chain, 300 due timers, and finally a 300-task window.postMessage chain (commit 0d013ec1c). The red of each form runs on the pre-fix tree. red-icon2-8c-linux.log shows the timers form passing there. The window.postMessage form's red is red-icon2-8e-linux.log, on the pre-fix tree merged with main.

The server's request order is the oracle. The chain's final sync XHR marker must reach the server before /favicon.ico does.

**Fix**: Busy the loop with tasks queued on the same task queues as the code under test. Prove the red on the unfixed tree before trusting the green.

**Takeaway**: **Timers run ahead of a queued task, so they never separate "after load" from "at the first idle point". Keep the loop busy with posted tasks, and run each form's red on the unfixed tree.**
