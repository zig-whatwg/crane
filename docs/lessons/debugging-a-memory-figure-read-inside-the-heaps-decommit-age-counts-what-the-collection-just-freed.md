# Debugging: A memory figure read inside the heap's decommit age counts what the collection just freed

**Date**: 2026-11-30
**Lesson**: Before you attribute a memory row to a retention, read it at a second mark past the Browser heap's decommit age. If the gap closes there, the bytes were empty spans the heap kept committed on purpose, and the collector's schedule chose how many.

**Why**: The Browser heap keeps an emptied State span committed for `decommit_age_ms` (1000 ms; src/runtime/heap/root.zig, design 5.1 after libpas) and decommits it only on an idle turn after that. A cost pair's collected mark is read 500 ms after `TestUtils.gc()`. That reading counts every span the forced collection just emptied, and how many there are depends on how many objects were alive when the workload ended, which depends on where V8's last automatic full collection fell. Two builds that hold the same live memory can read 1.10 apart.

**What Happened**: Queue item 33 said rc9 cost page.timers +6.2% steady and collected (timers.message-channel), and guessed at the agent's hold slab keeping its chunks. Lane costfix1 built release consoles with a console-only diag patch (a `.diag` command printing the hold-slab and heap counters, the memory map and malloc stats; never committed) and read them at each mark of the workload:

- **The hold slab:** at most 3 chunks (192 KB), down to 1 chunk with 0 live cells after the collection.
- **MessageEvent's hold:** putting it back to a strong Global made main worse (page.timers 0.914 for traced against strong).
- **The figure itself:** reproduced at 1.068 (rc9 against rc9^). Main against rc9^ read 1.100.
- **The Browser heap, 500 ms after the forced collection:** 6.5 MiB committed on main against 5.1 MiB on rc9^.
- **The same heap 3 s after:** 1.33 MiB against 1.22 MiB.
- **What differed was how many MessageEvents the forced collection freed:** 9.2-10.5k on main and rc9, 6.8-7.6k on rc9^. Every build ran 3 full and 0 young collections in the 52,000-event loop; the last one just landed elsewhere.
- **With `perf_bench run --settle-ms=2000`:** rc9/rc9^ read 0.998 and main/rc9^ 1.023, both within the bar.

The integrator ruled page.timers accepted (ruling costfix1-1). The user ruled that the collected reading will follow a critical memory-pressure signal through CDP, as Chrome measures it (ruling perf-1, queue item 82). A bounded empty-span cache on PartitionAlloc's model is queue item 80.

**Fix**:
1. Count the suspected holder first: a console-only diag patch that prints its counters at each mark costs one build and settles the question.
2. Read the footprint at a mark past `decommit_age_ms` plus the idle delay (for example `perf_bench run --settle-ms=2000`, or a probe that waits 1.5 s and 3 s after the collection) before calling a gap retention.
3. Compare the Browser heap's committed bytes and its empty-span counts (the memory map's partition table) with the live block counts. Many committed spans with few live blocks is the cache, not a leak.
4. Count the objects alive when the workload ends (the memory map's interface table). When the sides differ there and nowhere else, the collector's schedule is the cause.

**Takeaway**: **A memory figure read within the heap's decommit age measures how much the last collection freed, not what Crane holds: read it again past that age before you look for a retention.**
