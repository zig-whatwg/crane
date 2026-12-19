# Architecture: A flood can hide behind one task - meter where the queue grows

**Date**: 2026-12-19
**Lesson**: To bound what a suspended context holds, charge every place its backlog grows, not just its task inbox. A MessagePort flood posts ONE "has messages" task while its messages pile up in the channel's queue, and an idle loop that is never woken does not see its own suspension.

**Why**: Crane's cross-thread sources do not all reach a worker the same way. BroadcastChannel, service worker deliveries and web-locks grants each post a task to the worker's TaskSink. A MessagePort does not: dom.port_channels appends each message to the receiving end's queue under the channel's lock, and posts a single notification task while one is pending (`notify_pending`). A bound that counts posted tasks sees one item for any number of port messages. A count also misses size: two 16 MiB BroadcastChannel messages are two items.

**What Happened**: Lane bfw2 (GitHub #633) had to bound what a worker holds while its pages are in the back/forward cache. The issue's suggestion was "a count or byte budget per suspended worker". A count on the worker's sink would have let both floods the probe used through (10,000 port messages behind one task; 2 x 16 MiB over BroadcastChannel). The design meters bytes in two places with one meter: TaskSink.post charges each accepted task 256 B plus `CrossThreadTask.size`, and port_channels End.post charges each message joining an end whose owner's sink is holding. The same lane found that WorkerLink.suspendExecution did not wake a loop that was waiting for its next timer. So the loop's timers' clock ran on until that timer's deadline, and a timer fired at the restore as if no time had passed suspended. The fix notifies the sink at the suspension.

**Fix**:
1. List every path that adds to the suspended context's backlog: posts to its sink, queues that live outside the loop (port channels), and buffers that have their own bounds (fetch bodies, `max_buffered`).
2. Charge the bytes where each one grows, against ONE meter: here the TaskSink's `hold` (begun by suspendExecution, ended by resumeFromSuspension).
3. Give every item a fixed cost, so a flood of empty messages is bounded too.
4. Make the suspension itself wake the loop. Everything that is meant to happen at the suspension (the clock stops, the client reports itself as kept) then happens there, not at the next post.

**Takeaway**: **A bound on "tasks posted" is not a bound on what is held: find where each source's backlog actually grows, charge bytes there to one meter, and wake the suspended loop so that its suspension takes effect at once.**
