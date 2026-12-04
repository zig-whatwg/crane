# Testing: A wait counted in event-loop turns is not a time bound, and a failure on a test's own thread names nothing

**Date**: 2026-12-04
**Lesson**: A loop such as `for (0..2000) |_| { ...; _ = try browser.runEventLoopBlocking(10); }` reads like a 20 s wait, but it is not one. It fails as soon as work done on another thread takes longer than those turns happen to take. For example, a profile store's storage sequence fsyncs every commit. Wait for the condition itself, and use real time only as a guard. When a test's body runs on a thread the test made, make its failure print the error's name and that thread's own trace.

**Why**:
- `Browser.runEventLoopBlocking(ms)` returns as soon as the loop has nothing pending. Each turn's wait is also bounded by `native_timer.zig` `max_block_ms`.
- A job handed to the Browser's storage sequence is not pending work for the loop. Its promise settles only from a task posted back after the job has run.
- So a turn spent waiting for that job lasts whatever the host gives it, not the 10 ms the call names. With a profile directory, every Cache Storage and IndexedDB operation is such a job, committed by kit/sqlite with synchronous=FULL: an fsync each. Under write load the fsyncs outlast the turns.
- The failure printed one frame and no error, for two reasons:
  1. The Crane test runner's server mode dumped the error return trace and never the error's name.
  2. The error began on the thread the test made (`onThread`, and `helpers.onFreshThread` in tests/html) and crossed back as a value. The test's own trace therefore started at `if (run.failure) |err| return err;` and named nothing.

**What Happened**:
- tests/browser prof1_cache_api_persistence_test failed once in a Linux test-browser gate at load 14-18 (queue 188). The report had that one frame. The re-run passed, and so did 20 runs alone.
- Lane flakes9 reproduced it on server1 with three writers running `dd conv=fsync` on 128 MB files in a loop, on the filesystem of the test's tmp directory. Main failed 6 of 10 first runs. With the test pinned to two CPUs beside eight busy loops instead, main failed 0 of 10, so the cause was disk, not CPU.
- Once the runner named errors and the helper printed its thread's trace, the next run said `the test failed: error.TimedOut`. The trace led to `expectInPage`'s `return error.TimedOut`, from the first page in 6 of 7 failures and from the second page in 1. That was 7 of 10 runs.
- Three sibling tests with the same turn-counted wait on profile stores also failed under that load at main: prof1_indexeddb_persistence 2/5, prof2_cache_api_sequence 1/5, prof2_storage_sequence 1/5.
- In the same batch, the rep2 test "a worker starts while its owner's script still runs" printed the same single frame when CPU starvation failed it.

**Fix**:
1. The runner prints `the test failed: error.<Name>` before the trace (tests/test_runner/runner.zig, pinned by a state_fixture case in tools/test_launcher/child.zig). Every thread helper dumps its own thread's error return trace where the error began, before handing the error back.
2. Wait for the condition the test asserts (here, the page's promise settled), with real time (here 120 s) as the guard against a hang, not a count of turns.
3. To reproduce a test that waits on disk, load the disk, not the CPU: run writers that fsync large files on the same filesystem as the test's tmp directory. Prove the fix the same way, x50.

**Takeaway**: **N calls of `runEventLoopBlocking(ms)` are not a wait of N x ms: a call returns early when nothing is pending, and work on another thread is not pending work. Wait for the condition, with real time only as a guard. Make every failure name its error, from the thread where it began.**
