# Architecture: A byte budget for emptied spans below one collection's churn thrashes - grow it by the shortfall it measures, not by a share, a floor or doubling

**Date**: 2026-11-30
**Lesson**: A budget for emptied spans can be a share of committed bytes (PartitionAlloc's `>> 3`) with a floor. In a heap whose blocks die in collections, that budget is smaller than one collection's churn. Each collection then decommits what the next build commits again. A larger static floor fixes the system calls but holds megabytes at the peak of rows that never reuse them. Doubling on thrash overshoots the same way. Grow the budget by the bytes of each shed span that is wanted again before an idle turn could have aged it out, and reset it at that idle turn.

**Why**: Lane hardfix3's D1 replaced main's per-bucket count cap with one empty-span cache per partition bounded by dirty bytes: max(floor 1 MiB, committed >> 3) - the lesson [bound it by bytes](architecture-a-cache-of-emptied-spans-bounded-by-count-thrashes-when-one-operation-empties-more-kinds-than-it-holds.md). PartitionAlloc can afford a share: its roots are large, and Blink's DOM lives in Oilpan, which never decommits on the free path. Crane's node and objects partitions are small, and a collection frees a large part of them at once. A parser row drops a whole document, 4-8 MiB per partition, on every cycle.

**What Happened**: Measured against main a42968317 on chat.local and chat2 with perf_bench mechanism runs (three consoles per run, instructions plus the memory-only pass), and /usr/bin/sample:
- **D1 as built:** parser.* 1.023-1.031 instructions, observers 1.014-1.024, fetch.loopback-br 1.033-1.042. madvise and mprotect took 5.4% of parser.dom-parser's main thread, against main's 0.1%: `shrinkEmpty` decommitted what `refill` and `allocInstanceWith` then committed again through `reuseReleased`.
- **Shift 2 (`>> 2`):** parser 1.025. Barely better.
- **Floors of 4 MiB:** no change at all. Every row's churn was over 4 MiB.
- **Floors of 8 MiB:** the instructions were fixed (geomean 0.994). But dom.build-tree's peak was 1.148 and gzip's 1.071, with build-tree's instructions flat: memory held for nothing.
- **Doubling the boost on each shed-then-recommitted span (main's M8-4b rule, in bytes):** the cap after four spans; peaks build-tree 1.137, create-element 1.110, query-selector 1.150.
- **Adding each such span's bytes, the shortfall itself, up to 8 MiB:** instructions geomean 0.995 and none over 3%; steady 0.922 and collected 0.878, the same as D1. One peak was left: build-tree 1.127. A scratch console that printed each increment showed why: the tree's own 96-128 B node spans, 165 of them (2.7 MB), shed by one collection and wanted by the next build. The user accepted that row ([ruling hardfix3-3]).

**Fix** (src/runtime/heap/root.zig, D1b):
1. `decommitEmpty` (the budget's path) marks a span `flag_shed` and stamps `empty_since` with the time it was shed.
2. `reuseReleased`: a shed span committed again within `decommit_age_ms` adds its bytes to `Partition.empty_boost`, capped at `empty_boost_max` (8 MiB).
3. `emptyBudget` = max(floor, committed >> 3) + boost.
4. `decommitIn`, an idle turn decommitting an aged span, sets the boost to 0. Steady and collected memory are what D1's were.
5. Tests (tests/runtime/hardfix3_heap_cost_test.zig C7), each proven by a mutation that turns it red:
   - the boost grows by the shortfall, never past the cap;
   - nothing is added when the span comes back at the age;
   - the idle reset;
   - a burst then idle holds no more than the floor's budget (the peak guard: static 8 MiB floors turn it red).

**Takeaway**: **Size a wait-before-release cache from what the workload proves it reuses: add the bytes of each span given back and wanted again before idle could have taken it, and reset at idle. A share of committed bytes is too small for collection churn, a static floor holds memory where nothing is reused, and doubling overshoots.**
