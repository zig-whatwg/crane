# Testing: A long task in one subtest is a long task for every subtest started in the same script

**Date**: 2026-11-29
**Lesson**: The async_tests of one file start together in the script that registers them and share one event loop. A subtest that busy-waits blocks the loop for all of them, so a sibling whose premise is "the loop keeps turning" fails or passes by how its own timers and responses land around that busy loop.

**Why**: testharness.js runs each async_test body as soon as it is registered, so ten subtests in one `<script>` start within a few milliseconds of each other. HTML gives no order between a timer task that became due during a long task and a networking task that arrived during it: which task queue goes first is implementation-defined. In Crane the network advances only between tasks (network_context.zig), so the pump at the end of the long task delivers a response that arrived during it before the overdue timer runs.

**What Happened**: crane/net-xhr-async.html "a timer runs while a request is in flight" (a slow(500) XMLHttpRequest and a 50 ms timer; the timer must run first) failed 1 of 3 runs in gatefix1's chat2 scan and 20 of 20 on server1 (lane flakes3). The file's last subtest, "a long task does not count against the timeout", busy-loops for 500 ms in the same script. Cut to the first subtest alone it failed 0 of 20 times; with only the last subtest beside it, 0 of 20 production and 1 of 20 bug-finding; whole, 20 of 20. The whole file takes longer to set up its ten requests, so the busy loop ended later and slow(500)'s response was always in by then. The same interplay made the long-task subtest itself fail 20 of 20 in the full file and pass 10 of 10 alone: the eight requests started before it held the host's six connection slots through the long task, and Crane's networking moves only between tasks, so its request waited for a slot until the loop ended. Two probes settled it: with six slow(2000) requests ahead of it the subtest failed 10 of 10 in both builds, with five it passed 10 of 10 (queue item 64: networking that progresses while script runs).

**Fix**:
1. Read a flaky subtest's siblings for anything that holds the loop (a busy loop, a synchronous XHR, Atomics.wait, a big synchronous parse) before reading the product.
2. Measure the subtest alone, then with each suspect sibling, as probe copies in tests/wpt/crane/ (deleted after).
3. Give the long task a file of its own (crane/net-xhr-async-long-task.html, unchanged), so each subtest's premise holds whatever the host's speed. Both files went STABLE x50 in both builds.

**Takeaway**: **Subtests of one file are not isolated: a busy loop in one is a long task for all of them, so a test that needs the event loop free must not share its script with one that holds it.**
