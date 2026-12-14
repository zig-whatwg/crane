# Testing: A bimodal instruction row is a GC landing in the timed loop - read the off-main share before the ratio

**Date**: 2026-12-14
**Lesson**: A Linux instruction row whose launches sit on two levels, with the same work in every launch, is a V8 concurrent major collection that lands inside the timed iterations in some launches and in the warm-up or after the loop in others. Almost all of the gap between the levels is counted on V8's worker threads, not on the main thread. When the two sides of a cost pair land on different levels, the plain rule reads a cost no code made. `perf_bench cost` now prints where the gap was spent under such a row (GitHub #443, [ruling build443-4]), so a ruling reads the evidence rather than the ratio. A real change that allocates more carries the same signature, so the label never clears a row on its own.

**Why**: `perf_bench` counts `instructions:u` for the whole process (every thread) over a workload's timed iterations, and `main_thread_instructions` for the main thread alone; both are in every Linux record. A collection's concurrent marking and sweeping run on "V8 DefaultWorke" threads, and the main thread does its own part (scavenges, the atomic pause). Whether the major collection that the workload's allocation starts runs during the timed loop depends on allocation and wall-clock heuristics, and so on the host's conditions, not on the bytes. Rule (a), level against level, clears a bimodal row only when both sides reach both levels.

**What Happened**: Lane build435 read `style.adopted-array-construct` 1.466 OVER THE BAR on instructions in an A/A of two byte copies of main a94ffc201 on server1 (W_old: tip 0 low / 7 high, base 7 low / 0 high). It blamed the copies' path lengths. Lane build443's step 1 withdrew that: 14 launches a side at a quiet hour read 0 of 14 high on both original copies (lesson testing-identical-consoles-at-two-path-lengths-can-read-two-instruction-levels.md, Status). A trace then found the cause: four windows on server1, 112 launches, 2 of them high, with `perf record -e instructions:u -c 2000000`.

The record's own counters, high launch against low (`style.adopted-array-construct`, server1, 12-14):

| launch | whole process | main thread | other threads | cpu_ms | wall per iteration |
|---|---|---|---|---|---|
| low | 2290 M | 2160 M | ~130 M | 190 | 14 ms |
| high | 3368 M | 2385 M (+225 M) | ~983 M (+850 M) | 360 | 14 ms (unchanged) |

- Every console process's total over the whole page was the same: about 21,950 samples at a period of 2 M, the two high launches (pids 3280747, 3281590) included. The worker threads' totals matched too: 826 samples in a high launch against 857 in a low one.
- The workers' top symbols were the same in both: `v8::internal::ConcurrentMarking::RunMajor`, `MarkingVisitorBase<ConcurrentMarkingVisitor>::ProcessStrongHeapObject`, `Sweeper::RawSweep`, `Scavenger::ScavengeObject`. In the 100 ms timeline both kinds of launch have the worker bursts during the array-construct workload: the high launch's fall inside the timed iterations.
- W_old's 14 records (tools/perf_bench/testdata/gc-placement-wold-adopted-array-construct.jsonl): off-main 946-971 M in the 7 high launches and 119-131 M in the 7 low ones, so about 839 M of the levels' gap of about 1068 M (79%) is off the main thread.
- A row split by real main-thread work does not carry the signature. In lane load119's da53e6c70 pair, `style.geometry-read-atomic-insert` read 18 M against 135-150 M (testdata/split-main-thread-atomic-insert.jsonl). Its off-main counts were 0.22 M against 1.2-1.5 M: about 1% of the gap.

**Fix**: `perf_bench cost` (tools/perf_bench/cost.zig `gcPlacement`, `writeSeparateLevels`) prints one more line under an instruction row OVER the bar whose sides share no level:
- **Half or more of the gap off the main thread:** `OVER - SEPARATE LEVELS WITH THE GC PLACEMENT SIGNATURE: <off> M (<share>%) of the levels' gap is off the main thread (the gap <gap> M); tip a low / b high, base c low / d high, the chance of these shares from one coin p`, with this lesson's path.
- **Otherwise:** `OVER - SEPARATE LEVELS: <off> M (<share>%) of the levels' gap is off the main thread (the gap <gap> M), no GC placement signature`.
- **Nothing:** where a launch has no main-thread count (a Mac record, an older journal).

The row stays OVER, and the near-bar second read (within the 1.065 cap) applies as before. A path-length fix ("A" in #443's first plan) was not built, because path length was never the cause.

**Takeaway**: **Before reading a split instruction row as a cost, subtract the main thread: a gap counted on V8's worker threads is a collection that moved into the timed loop, and a gap on the main thread is work the code does.**
