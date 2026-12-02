# Testing: A test that measures a process-wide counter assumes it is alone in its process

**Date**: 2026-11-02
**Lesson**: A test that reads a process-wide count (live Global handles, live agents, mapped memory) before and after its own work, and fails on a difference, assumes no other instance runs in the process; beside a second Browser it fails, though nothing it did leaked.

**Why**: Crane runs many Browsers on many threads of one process (docs/instances.md). Every engine counter the Crane test runner and the leak tests read - `engine.live_*`, global handle bytes, `BrowserScope.liveCount()`, the process's mapped memory - counts every instance in the process, not the test's.

**What Happened**: Lane tsan1 ran tests-v8 beside a busy Browser on another thread (-Dmany-browsers). Fifteen tests failed or flaked with "left 1 Context Globals", "weak records 0 -> 401", "live_agents expected 1, found 2", "3211264 bytes ... newly mapped over 32 worker threads": context_counter_test (12), indexed_property_semantics_test, realm_end_finalize_test, diagnostic_live_counters_test, worker_thread_state_test and others. Each passed alone. Nothing they made leaked; the busy Browser's own iterations moved the same counters while they measured. The runner's own state check avoids this by holding the busy Browser between iterations while it reads; a test's in-flight measurement cannot.

**Fix**: Measure what the test owns - a count kept per agent or per realm - or declare the test a process measurement, so a variant holds or skips the second instance for it (V8 does: `'d8/d8-os': [SKIP]` in mjsunit.status's isolates section). Findings: docs/testing/test-variant-findings-2026-11-02.tsv (M2).

**Takeaway**: **A count the whole process shares is not a test's to compare. Count per agent, or declare the test needs the process to itself.**

## 2026-12-02, again: the other owner can be the test's own earlier window

**Lesson**: A test alone in its process still shares its counters with its OWN earlier steps. A cost read as the change in process-wide counters between two readings counts anything an earlier step made that dies inside the window. Keep what earlier windows made alive until the test ends.

**What Happened**: tests/v8/wrap1_platform_anchor_test.zig "a kept non-node wrapper of every shape costs one handle ..." measured 9 shapes in turn, in a process of its own, and set `o.keep = null` between them. Once, in a full macOS `zig build test`, the URLSearchParams row read -16.1 B of V8 handles, 0.0 B of CppHeap and -0.00 entries (GitHub #85). That is exactly +2000 URLSearchParams (16 / 24 / 1 each) minus the previous Event row's whole array of 2008 Events (32 / 24 / 1 each): -16.13 B, 0 B, -0.004. The array was still reachable after two forced full collections, whose queued finalizers had run, and was let go inside the URLSearchParams loop. Lane flakes6 then:
- replayed the seed: clean;
- ran the test 2500 more times at 20 and 56 processes at once on 14 cores, with a probe that failed a run whenever a dropped shape outlived two forced collections: it never fired;
- forced a concurrent OSR compile job to stay in flight: no failure;
- ruled out Crane's holds by reading. The cache's strong holds are wrapper_cache.zig `shouldBeStrong`. A requested collection is precise for the C++ heap and runs the queued finalizers before it returns.
The decomposition of the numbers was the one solid fact, and it said "an earlier window's objects died here". V8 does not promise that what is unreachable at one full collection is gone by the next reading.

**Fix**: Every shape's array, and each iteration's documents and observer, stay on `o.kept` until the test ends (ruling flakes6-3, d9f4e1550). The per-shape rows read the same before and after (x3 each). If a row moves again, the next step is a debug V8's heap snapshot at the reading.

**Takeaway**: **Decompose a bad reading into known per-object costs first: a sum that names another window's objects means the test let them die inside the window. Keep what earlier windows made alive, so a window counts only what it makes.**
