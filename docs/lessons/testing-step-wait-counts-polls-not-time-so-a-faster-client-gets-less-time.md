# Testing: step_wait counts polls, not time - a faster client gets LESS time

**Date**: 2026-12-02
**Lesson**: testharness.js `t.step_wait(cond, description, timeout = 3000, interval = 100)` gives up after `ceil(timeout / interval)` + 1 polls, not after `timeout` ms. Each poll's own round trip adds to the wait. So a slow build gets a longer wall-clock budget than a fast one. A subtest that waits this way on something outside the page, such as a server noticing a closed socket, can fail in the production run and pass in the bug-finding run.

**Why**: `Test.prototype.step_wait_func` (resources/testharness.js) sets `remaining = Math.ceil(timeout_full / interval)`, then after each false `cond()` decrements it and `setTimeout(wait_for_inner, interval)`. A `cond` that does a fetch adds that fetch's time to every round.

**What Happened**: fetch/api/abort/general.any.js has three subtests that wait for infinite-slow-response.py to record 'closed' after an abort. The server notices only when one of its 1-byte writes, made every 10 ms, fails. Two of them spin for 10 s on `Date.now()`. The third, 'Stream errors once aborted with abort reason. Underlying connection closed.' (upstream 83f888029d, 2026-08), uses step_wait's defaults: 31 polls, about 3.1 s plus round trips. Across Crane's full runs from 11-10 to 11-28 only that subtest flipped, about five times. The worker and sharedworker variants timed out with "underlying connection should close: Timed out waiting on condition" in the production run, and passed in reruns and in the slower bug-finding run (GitHub #7). At main 3047b4ab2, 1000 production runs under load (server1, 8 x --repeat=125 --load=3) passed every subtest. Upstream: web-platform-tests/wpt#66047 (give it the siblings' 10 s).

**Fix**: When a flip hinges on a `step_wait`, read its budget as polls times round trip, and compare it with how its siblings wait. The fix is then the test's budget (filed upstream), never a Crane-side delay. A Crane test that waits for something outside the page passes `step_wait` an explicit timeout sized for a loaded host, or waits for an event.

**Takeaway**: **step_wait's timeout is a poll count in disguise. A faster runner gets fewer milliseconds, so a "production fails, bug-finding passes" flip in a step_wait subtest is the test's budget before it is a race in the engine.**
