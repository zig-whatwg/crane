# Architecture: An end-of-task hook covers every spin, but no pause

**Date**: 2026-12-13
**Lesson**: In Crane, work that must happen "when the current task ends" belongs in the window event loop's `endOfTask`. That one site also covers host jobs, timer callbacks and every turn of a spin. Only the places where script blocks with no turn need an explicit call: a synchronous XMLHttpRequest and a simple dialog's pause.

**Why**: Three facts about the loop make this true:
- Every task, timer callback and posted job ends with `endOfTask`. Posted jobs include `BrowserHost.call`'s commands (`runPostedWith(..., checkpointAfterTask)`).
- Each `runOnceBlocking` turn begins with `endOfTask`, step 1: "the microtasks pending from before the turn".
- `spinEventLoopUntil` refuses to run inside a task (`in_run_once` -> `error.Reentrant`).

So a spin never stops script mid-task, and script run outside any task (the console's input) is checkpointed by the next turn's step 1. A sync XHR waits in a blocking fetch, and a dialog waits in `BrowserPause.pauseUntil`. Neither turns the loop.

Firefox draws the same line. Its stable-state queue runs only in `CycleCollectedJSContext::AfterProcessTask`, after the task's microtask checkpoint. It never runs after a microtask checkpoint within a task, so `PerformMicroTaskCheckPoint` and `AfterProcessMicrotasks` leave it alone. A nested event loop's tasks reach it the same way.

**What Happened**: GH #413 #413-5b, lane conc1. The localStorage checkpoint design listed these flush points:
- every microtask checkpoint;
- `Browser.spinEventLoopUntil`;
- a bfcache store step.

Reading Gecko's `CycleCollectedJSContext.cpp` and Crane's loop showed all three were redundant:
- the end of the task covers each one;
- spins checkpoint at every turn;
- a store runs inside a navigation task.

The integrator accepted the narrowing ([ruling conc1-72]). A test pins the spin case: a spin that runs no task still checkpoints at its first turn (`tests/html/conc1_profile_storage_checkpoint_test.zig`).

**Fix**: For anything "at the end of the task":
- Put it in `EventLoop.endOfTask` after `checkpoint()`, behind a single atomic load of a scope slot. It is then free for a Browser that does not use the feature.
- Add explicit calls only where script pauses without a turn.
- List those pauses by grepping for `pauseUntil` and the blocking fetch paths (`sendSync`). Do not list every "spin the event loop" in the spec.

**Takeaway**: **A spin in Crane always runs whole turns, and every turn ends a task, so `endOfTask` covers it. Only a pause that turns no loop (sync XHR, a dialog) needs its own call.**
