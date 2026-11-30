# Spec Compliance: "No runnable task" means every queue a task can wait in

**Date**: 2026-11-29
**Lesson**: HTML 8.1.7.3 step 5 starts an idle period only when the event loop has no runnable task. The check must read every place a task can wait, including the loop's task sink, where port messages and other threads' tasks wait between turns. Otherwise a chain of messages lets an idle callback run in the middle of the chain.

**Why**: A port's message is a task on that port's message queue (HTML 9.4.4) from the moment it is posted. Crane keeps those tasks in the loop's cross-thread task sink until step 3b of the turn, or the next turn, takes them. The turn's own wait (step 3) already counted the sink as work waiting. `EventLoop.startIdlePeriod`'s "runnable task" check (`runnableQueued`) read only the loop's queue, its input tasks and its resumed groups.

**What Happened**: Lane icon2 times its default favicon fetch with an idle period after load. Its test kept the loop busy after load with a chain of 300 posted messages, and the fetch went out mid-chain, while a chain of 300 due timers held it back (wpt-results/lanes/icon2/evidence/diag-idle-linux-94fb5622c.log). In each turn, the last message's handler posted the next message into the sink. The queue was then empty, and the idle period started. On a virtual clock, lane idleattr1's red test recorded the idle callback after 2 of 300 port messages. A window.postMessage chain was never affected, because its task goes into the loop's own queue.

**Fix**: In src/browser/event_loop.zig `startIdlePeriod`, `if (self.runnableQueued() or self.sink.hasPosted()) return false;`. Tests in tests/html/idleattr1_idle_after_frame_test.zig: a port message chain (red before the fix) and a window message chain (the guard).

**Takeaway**: **When a rule asks whether any task is runnable, list every queue a task can wait in (the loop's own queue, input, resumed groups, the sink) and check them all. The turn's wait computation is the list to compare against.**
