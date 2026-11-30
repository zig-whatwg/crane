# Architecture: A task that queues the next step's task costs a loop turn

**Date**: 2026-11-30
**Lesson**: Crane's event loop runs the tasks queued before a turn began, so tasks that are known together should be queued together. A task that queues the next one makes every operation pay a second turn.

**Why**: Each turn of `EventLoop.runOnceBlocking` runs the tasks that were queued when the turn began (`drainTasks`). A task queued while those run waits for the next turn, so it pays that turn's fixed cost too: the quarantine's begin and end, the posted-task take, the engine's task pump, the clock reads, the host's goal check. For an operation whose steps are all known at once, a task that queues the next step's task doubles the turns, and the extra cost lands in the per-turn overhead, spread thin across the profile.

**What Happened**: Lane blobsrc1 (c2ebe05c1) moved FileReader's read into a queued start task so that a file-backed Blob would be read asynchronously. That task fired loadstart and then queued progress and the end. For an in-memory Blob this cost blob.filereader-memory 1.051 in time and 1.026 in instructions against 417701aad. Lane costfix1 sampled both consoles' read loops (`/usr/bin/sample`, per-op microseconds per function). The task-level costs (heap purge, microtask checkpoint) were the same; the turn-level ones (the host's exitGoal and poll, the native timer poll, the clock reads) were 2.4 times higher. The parent had queued loadstart, progress and the end from readAs*() itself, so the next turn ran all three.

**Fix**:
1. When an operation's tasks are known when it starts (an in-memory Blob's read is one chunk already in hand: FileAPI read operation steps 10.2, 10.4.3, 10.5), queue them all at once in their order (src/webidl/impls/FileReader.zig `readOperation`).
2. Keep the start task only where the next step depends on work that is not done yet: a file part's read, which blobsrc2 reads a chunk per task.
3. Pin the shape with a one-turn test: `runOnceBlocking(0)` once, then assert every event fired (tests/html/costfix1_file_reader_turn_test.zig; red 1 of 4 before the fix).

**Takeaway**: **Queue together the tasks an operation knows together: on this loop a task that queues its successor costs a whole turn, and the cost hides in per-turn overhead where no single function shows it.**
