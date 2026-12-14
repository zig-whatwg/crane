# Testing: An allocation-failure sweep must also fail one allocation alone

**Date**: 2026-12-13
**Lesson**: std.testing.FailingAllocator fails every allocation from its `fail_index` on. A sweep over that index therefore never shows code an allocation that succeeds after one that failed. Bugs that leave half-built state and keep going after a failure live exactly there. Sweep a second allocator that fails one allocation alone and lets the next ones succeed, and check the invariant after every step.

**Why**: The persistent sweep tests what happens when memory runs out and stays out. Most recovery paths, though, swallow a failure (`catch {}`, `catch return null`) and keep going. Their bug is a later success that builds on the half-done state. Under FailingAllocator, every later allocation fails too, so the half-done state is never extended and the invariant holds by accident.

**What Happened**: In lane load119 ([ruling load119-40]), the update walk's ancestor filter (src/dom/style/ancestor_filter.zig, Walk) caught a failure in `pushAncestors` and returned a null filter for that element. It then pushed the element onto the stack, which was missing ancestors. The next element got a filter without them: a false negative, so a matching rule was rejected. The red test swept FailingAllocator over every growth point, from the document element and from below it. It passed against the bug: after the first failure, `push` failed as well, the stack emptied, and the next `enter` rebuilt it or failed again. A FailOnce allocator (fail allocation n, succeed afterwards) failed at once with "allocation 0 failing: a filter misses an ancestor of a <span>" (wpt-results/lanes/load119/evidence/red-filter-failonce-f99a903aa.log). The fix in 358232feb turns the walk's filter off after any failure and makes `pushOne` all-or-nothing.

**Fix**:
1. When a recovery path swallows an allocation error, sweep twice: FailingAllocator (fail from n on) and a fail-once wrapper (fail at n only). The test file tests/html/load119_ancestor_filter_walk_test.zig has a 30-line `FailOnce` over the Allocator vtable.
2. Check the invariant after every operation, not only at the end, and stop each sweep when no failure was induced.
3. In code, prefer recovery that cannot go on from half-built state: restore what the failed step appended (errdefer), or turn the optimization off for the rest of the operation.

**Takeaway**: **FailingAllocator never lets an allocation succeed after one fails, so it cannot catch code that keeps building on half-done state; sweep a fail-once allocator too.**
