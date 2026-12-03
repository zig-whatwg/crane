# Architecture: The side that announced an attach announces its end

**Date**: 2026-12-03
**Lesson**: If one thread tells the client "attached" and another thread does the attach, the end of the target must be told by the first, to every session it announced. An ending that marks itself ended before it runs its queue also drops the attach and the commands queued behind it.

**Why**: A CDP worker session lives in two halves. The devtools thread sends Target.attachedToTarget and posts the attach to the worker's inspector channel. The worker's thread runs the attach on its next turn. Between the two, the session exists for the client but not for the worker. WorkerRelay.relayEnding first marked the relay ended, then ran the pending tasks, so a waiting attach returned at once. It then sent Inspector.targetCrashed to the sessions the worker thread had attached. A session whose attach had not run was in no list that heard it.

**What Happened**: Linux test-verify at cf7c6ce09 failed F3a 16 once in 5 alone runs, with no Inspector.targetCrashed in 60 s. Target.closeTarget ended the shared worker before its loop ran the auto-attach. The red test, F3a 16b, keeps the shared worker busy in a task while a session attaches, then calls closeTarget. It failed every run.

**Fix**:
1. The devtools thread sends Inspector.targetCrashed when it hears the closed relay's `destroyed` event, to every session it holds for that target, before removeTarget's detach and targetDestroyed. This is Chrome's design: SharedWorkerDevToolsAgentHost::WorkerDestroyed calls InspectorHandler::TargetCrashed on the browser side.
2. relayEnding runs the channel's pending tasks before it marks the relay ended. A waiting attach attaches, and the commands behind it are answered while the realm is alive. The worker writes those answers before it posts `destroyed`, so the client reads answers, then targetCrashed, then the detach, then targetDestroyed. F3a 16b asserts that order.

**Takeaway**: **Announce an end from the side that announced the start, to everyone it told. Never set the "ended" flag before draining what was queued while the flag was still clear. Pin the window with a test that holds the receiving thread busy in a task, so the queued attach is always still waiting.**
