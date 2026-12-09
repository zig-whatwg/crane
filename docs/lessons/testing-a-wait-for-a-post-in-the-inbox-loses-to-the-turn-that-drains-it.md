# Testing: A wait for "the inbox has a post" loses to the turn that drains it

**Date**: 2026-12-09
**Lesson**: A test that turns the event loop to start some work on another thread, and then waits, without turning the loop, until the loop's inbox holds that thread's post, can wait forever. The same turn that started the work also takes what other threads posted while it ran. On a starved host the post arrives inside that turn, is taken and run there, and the inbox never fills again. Make the state the test needs - "posted, not yet run" - happen by construction, in the drain that started the work, instead of watching the inbox for it.

**Why**:
- `runOnceBlocking` takes posted tasks twice per turn. Step 2 takes them before the drain. Step 3b (`runPosted`) takes what other threads posted while the drain ran.
- A task in the drain that spawns a thread gives that thread until step 3b to post. Normally the thread needs milliseconds to start an isolate, so it misses step 3b and the post waits in the inbox. On a starved host the loop's own turn takes 5-18 ms while the other thread runs on another CPU, so the post lands before step 3b.
- `TaskSink.hasPosted()` reads the inbox, not "the post happened". Once the turn has taken the post, nothing else posts, and the wait can only end at its guard.

**What Happened**:
- GH #232: tests/html/kd1_cross_thread_drop_test.zig's "a SharedWorker of a frame removed while its start is reported" failed once under heavy load on Linux, with error.TimedOut from `waitForPost` after 120 s. The test ran `runEventLoopBlocking(1)` so that the shared worker manager's steps (a queued global task) would spawn the worker. Then it waited for the worker's start report in the page loop's inbox, and removed the frame.
- Lane flk2 added test-build-only post/take counters to the sink and a warn line at the timeout. The test alone on server2, pinned to 2 CPUs beside 6 spinners, failed 2 of 200 runs; 4 parallel loops of it on the same 2 CPUs failed 12 of 200.
- Every failure read `turns 1, after it sources 1 posts 1 taken 1`: one turn of 5-18 ms ran the manager's steps, the worker posted its start report, and the same turn took it. Nothing was lost and nothing was late. The test's own turn ran the report before the frame went.
- The other two suspects did not show: a turn that runs nothing (a 1 ms deadline in whole milliseconds can end before the first turn), and a stuck worker.

**Fix**:
1. Find out who else takes from the queue you are watching. For a Crane window loop that is step 2 and step 3b of every turn, including the turn you ran to start the work.
2. Make the state happen in the place that guarantees it. Here a native task is queued behind the constructor's task, so it runs in the same drain as the manager's steps. It waits until the start report is posted (the condition, with real time only as the guard), then removes the frame itself. Step 3b then finds the report's Window gone and drops it. The loop then settles to idle (`loop_settle.settle`), with no wall-time turn.
3. Make the guard name the real bug it can still catch: a start that never reports fails as `error.StartNeverReported`, not as a timeout of the wrong wait.
4. Force the interleaving to show the red: the same barrier task, without the removal, holds the drain until the post. The old shape then times out on every run, on a quiet host too.

**Takeaway**: **A wait for "the inbox holds the other thread's post" is defeated by the turn that started that thread, which drains its own inbox at its end. Build "posted, not yet run" inside that turn's drain (a task behind the starter that waits for the post), not after the turn.**

Related: [a wait counted in event-loop turns is not a time bound](testing-a-wait-counted-in-event-loop-turns-is-not-a-time-bound.md) - the same test shape, there failing because the turns ran out before the work was done; [pinning a race to one CPU serializes it](debugging-pinning-a-race-to-one-cpu-serializes-it-starve-two-cpus.md) - how the race was reproduced.
