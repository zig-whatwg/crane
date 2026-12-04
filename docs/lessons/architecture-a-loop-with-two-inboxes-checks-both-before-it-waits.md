# Architecture: A loop with two inboxes and one wake checks both before every wait

**Date**: 2026-12-03
**Lesson**: Suppose a poster puts a task in a second inbox, then wakes the loop through its first. Every wait the loop has must look at the second inbox after taking the first, or a wake taken in between strands the task.

**Why**: A worker's DevTools tasks go to an inspector channel of their own, a second TaskSink beside the worker's sink. The devtools thread posts the task to the channel and then a noop wake to the sink (WorkerRelay.postToWorker, devtools/worker_relay.zig). The wake is an ordinary post, so the step that takes the sink's posts takes it and runs it like any other task. WorkerEventLoop.turn takes the channel in step 0 and the sink in step 1. Suppose a post lands between the two. Its wake is taken in step 1 and run in step 2. Step 5 then sees an empty sink and waits with no bound, and the channel's task waits with it. Nothing posts to that worker again, so the wait never ends.

**What Happened**: Lane cdpworker1 put the check in WorkerEventLoop.waitForDebugger, the hold's nested loop: before it waits, it asks `channel.hasPosted()`. The ordinary turn got step 0 and not the check. macOS passed every gate. Linux test-verify at ef64cc681 timed out F3b 1 (alone 4/5) and F3b 2 (alone 3/5) of tests/devtools/f3_worker_network_test.zig at 300 s. Both send two commands back to back to a running worker's session. The client sends the second command as soon as the first is answered, while the worker is still finishing step 0, so on a fast loopback it lands in the window. The client's call has no timeout, and the test's output was empty.

**Fix**:
1. Step 5 of turn waits only when the task queue is empty AND the inspector channel holds nothing: `if (self.tasks.items.len == 0 and !self.inspectorHasPosted())`. A worker with no DevTools relay has no channel, so for it the check reads a null field and goes on.
2. Make the red deterministic instead of timing-based. In tests/html/workers/worker_inspector_wake_test.zig an inspector task, running in step 0, makes the second post itself, so every run lands in the window. The test waits, bounded, for the second task, on an engine-less loop on its own thread.

**Takeaway**: **When a poster writes inbox B and then wakes the loop through inbox A, check B after every take from A and before every wait, in each loop that waits: the ordinary turn as well as the nested ones. A test that makes the post from inside the step that takes B hits the window every run.**
