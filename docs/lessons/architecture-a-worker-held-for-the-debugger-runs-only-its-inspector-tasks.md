# Architecture: A worker held for the debugger runs only its inspector tasks

**Date**: 2026-12-03
**Lesson**: A worker that waits for the debugger before its script runs must run only its DevTools tasks. If it runs its whole event loop, the tasks posted to it before the script run first, and they find a global with no listeners.

**Why**: A worker's inbox is a single queue, and other threads post to it from the moment the thread exists. The SharedWorker constructor posts the worker's first `connect` right after it spawns the thread (worker_host.zig, startSharedWorker -> postConnect). A dedicated worker's owner messages are queued at the implicit port until `enable()`, but nothing else is guarded that way. A hold that "starts the loop and runs the script later as a task" delivers `connect` to a SharedWorkerGlobalScope whose `onconnect` the script has not set yet. The connection is lost for good.

Blink pauses a worker before its top-level script instead (Chromium 157.0.8103.78, BSD-3):
- WorkerInspectorController::WaitForDebuggerIfNeeded calls WorkerThreadDebugger::PauseWorkerOnStart, then runMessageLoopOnPause, then WorkerThread::Pause.
- The nested loop runs inspector tasks only.
- runIfWaitingForDebugger calls quitMessageLoopOnPause, which resumes the worker.

**What Happened**: The CDP worker-targets design (tmp/plans/cdp-workers-design.md §5) proposed the loop-runs-while-held hold. Lane cdpworker1 read the start path against it before writing code. The red test "a held shared worker's first connect reaches onconnect once released" (tests/devtools/f3_worker_targets_test.zig, F3a 3) pins the case.

**Fix**: Ruling cdpworker1-1 sets the design:
- WorkerEventLoop.waitForDebugger runs only the worker's inspector channel. It moves other posted tasks into the task queue without running them, as parkWhileSuspended does. It returns when the hold is released or the worker is closing.
- startSteps is not split. A terminate during the hold makes it return false, exactly like a terminate before the start.
- One channel carries everything a session does: its attach, its commands, its detach and the release of the hold. So commands sent before runIfWaitingForDebugger apply before the script runs (lesson architecture-a-sessions-attach-messages-and-detach-share-one-channel).
- A post to the channel then posts a wake to the worker's inbox, in that order. Before it waits, the pause checks the channel again after taking the inbox's posts, so a wake it takes never strands a task in the channel.

**Takeaway**: **A pause before a script must run only the debugger's work. Starting the loop and deferring the script reorders every task other threads posted before it, and the first of them meets a global with no handlers.**
