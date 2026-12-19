# Architecture: Every wait that a bare notify can end reads its wake word before the look

**Date**: 2026-12-19
**Lesson**: When a new producer wakes a loop with a bare `TaskSink.notify` (no task posted), check EVERY wait that loop can be in, not just its main turn. Each such wait must read the wake word before it looks at what woke it, and wait with `waitForWorkSince(seen)`. `waitForWork()` reads the word itself and sleeps through a notify that landed between the look and the wait (the GH #138 pattern).

**Why**: `waitForWork` returns at once only when a task is already POSTED (`hasPosted`) or the word moved after its own read. A bare notify carries no task, so the only trace it leaves is the word. A loop that looks ("is there a trip? a fetch result? an engine task?") and then calls `waitForWork` reads the word too late, after the look. A notify between the two is lost, and the loop sleeps until something else posts.

**What Happened**: Lane bfw2 (GitHub #633) made a port message's hold-budget trip wake a suspended worker with a bare notify (port_channels End.post queues the message on the channel; it posts no task). The worker's main turn already read its word up front (GH #138), but its PARK loop (WorkerEventLoop.parkWhileSuspended) still called `waitForWork(null)` after checking `takeHoldTrip`. The production A/B passed four times. The bug-finding run, slower, lost the wake once: a cached page that a 1.2 MB port flood should have evicted was restored ("document unexpectedly BFCached"). wpt_build_compare flagged it as a NEW production/bug-finding difference. A test-build probe (`probe.before_park_wait`) that lands the trip exactly between the look and the wait made it red every time.

**Fix**: In the park loop, `const wake_seen = self.sink.wakeWord();` before `takePosted`/`takeHoldTrip`, then `self.sink.waitForWorkSince(wake_seen, null)`. For a test, add a probe hook at the point just before the wait, and land the bare notify there.

**Takeaway**: **A bare notify is only safe for waits that read the word before their look. When you add one, grep every `waitForWork(` the woken loop can reach and convert it, and prove each with a probe that notifies between the look and the wait. Production luck is not proof: the bug-finding run's different timing is what found this one.**
