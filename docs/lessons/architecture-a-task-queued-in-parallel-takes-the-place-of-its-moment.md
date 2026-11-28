# Architecture: A task queued "in parallel" takes the queue position of the moment it was queued

**Date**: 2026-11-27
**Lesson**: When a spec queues a task from in-parallel steps at a moment (a rendering opportunity's vsync), the task belongs where that moment falls among the tasks the loop queued meanwhile - not at the end of the queue when the loop gets round to polling for it.

**Why**: Chromium posts BeginMainFrame when the vsync arrives, so it takes the enqueue order of that moment: behind what was queued before, ahead of what a long task queues after it. A single-threaded loop that only notices the moment at its next poll would put every task the turn queued ahead of the frame (append) - or, as Crane did, run the frame from the poll ahead of all of them.

**What Happened**: Lane loop1 made "update the rendering" a rendering-source task (Q3, Chromium's model). Appending it at the frame timer's poll would have reordered a rAF behind a postMessage sent after the vsync by a long task. The drain now marks, while a frame is armed, the queue position at the start of the task during which the refresh moment passed, and the rendering task is inserted there (tests/html/loop1_rendering_task_test.zig: 'm raf n').

**Fix**: EventLoop.drainTasks reads the clock at task boundaries only while a frame is armed (`rendering.nextRenderDeadlineOf`), records `render_mark`, and `queueRenderingTask` inserts at it.

**Takeaway**: **"In parallel, then queue a task" happens at a time; place the task by that time among the loop's own tasks, and read the clock only while such a moment is pending.**
