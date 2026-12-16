# Testing: A sleeping loop moves a collector-driven end into an OOM sweep's rounds

**Date**: 2026-12-15
**Lesson**: Work that the collector starts - a replaced top-level realm ends only once V8 takes its detached context - can land anywhere in a test's timeline. An OOM sweep that begins before that work has happened can have one of its failing rounds hit that work. There, by design, a refused teardown push leaves the tree to the final sweep, and the test fails for something that is not its subject. Settle that work first: force collections and turn the loop until no detached realm is left, with a give-up that fails the test.

**Why**: tests/html/bindfix2_observer_delivery_oom_test.zig loads a page (replacing the initial about:blank) and then fails "every allocation from the i-th on" for a round. The about:blank's realm is detached at the load and ends in protocol_realms realmCollected -> endCollectedRealm, a task queued when the collector takes its context. That end releases the old Window's hold on the document. If it runs inside a round, refcount_teardown.settle cannot queue the tree (the Item allocation fails) and leaves it, unflagged, to the final sweep. The agent's end then reports "4 node(s) alive at the agent's end" as an error.

**What Happened**: lane idle2 made every event loop sleep until its next wake-up (GH #201). The Linux gate showed the test FLAKY (first run log_err, alone pass). It reproduced only under CPU starvation (lesson testing-starve-a-test-of-cpu-to-reproduce-a-flake-that-needs-a-stalled-host.md: the launcher and 8 spinners pinned to one CPU):
- tip: 8 of 50 runs failed;
- base: 0 of 50;
- tip with the old 1 ms cap restored: 0 of 50.

A scratch stack dump at the refused push named the path: endRealm <- deinitWindow <- Window.deinitOwn <- node_holds release, called from V8. The 1 ms turns had happened to let the collection and its end-task run before the rounds; sleeping turns did not.

**Fix**:
1. The test settles the page before its sweep: `engine.requestGarbageCollection(agent)` and `loop_settle.settle` until `engine.heapStatistics(agent).detached_realm_count == 0`, under a give_up deadline that fails the test. The assertions stay; no `allowLiveNodesAtAgentEnd`.
2. Prove it the way it failed: 50 starved runs, 0 failures.

**Takeaway**: **A test that injects failures from a point on must first settle what the collector will do: a realm's end, a finalizer, a collected tree's teardown. Otherwise loop timing decides whether the failures hit that work, and a change that only moves timing - a loop that sleeps - turns it into a flake.**
