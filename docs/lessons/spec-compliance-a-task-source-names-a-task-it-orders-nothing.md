# Spec Compliance: A task source names a task; it orders nothing unless a browser orders it

**Date**: 2026-11-27
**Lesson**: HTML gives every task a source and lets the user agent choose which queue runs next; all three browsers run the page's sources as one priority, oldest first, so a per-source priority is an invented order - check the engines' selectors before adding one.

**Why**: HTML 8.1.7.3 step 2.1 picks a task queue "in an implementation-defined manner" and its example (input three quarters of the time) is only an example. Chromium's TaskQueueSelector takes the oldest TaskOrder within the highest pending priority and runs every HTML task type at kNormalPriority (frame_scheduler_impl.cc CreateQueueTraitsForTaskType / ComputePriority); Gecko's TaskController orders by priority then sequence number with DOM runnables at Normal; WebKit's EventLoop appends every TaskSource to one vector. Only input from outside the page (and rendering) get priorities of their own.

**What Happened**: Lane tasksrc1 (Antigravity session) gave the user interaction source priority over every other with a "starvation cap of 5" citing `TaskQueueSelector::kMaxStarvationTasks`, which does not exist (the only such constant, kMaxDelayedStarvationTasks = 3, orders delayed against immediate tasks of one priority). About 120 sites still defaulted to a catch-all "generic" source, and two were tagged with sources HTML does not have. Lane loop1 read the three selectors, reverted to one FIFO for the page's sources, and gave input and rendering the queues and rules the browsers' majorities give them.

**Fix**: src/browser/event_loop.zig `tasks` (one queue, sources coalesced as HTML 8.1.7.1 allows), `queueRenderingTask`, `inputFirst`; TaskSource is the specs' list with no default (the compiler finds an untagged site).

**Takeaway**: **A spec's freedom to choose ("implementation-defined") is answered by reading what the three engines' schedulers do, not by the spec's example - and a constant cited from an engine must be found in its source before it is copied.**
