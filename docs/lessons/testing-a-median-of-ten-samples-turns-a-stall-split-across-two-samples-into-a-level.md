# Testing: A median of ten samples turns a stall split across two samples into a level

**Date**: 2026-12-02
**Status** (2026-12-02, lane stalls1, GitHub #90): the median half stands; the "other threads" half does not. Measured per thread (wpt-results/lanes/stalls1/), the stalls are Crane's own finalizer drain on the main thread (a collection, then the finalizers of the 14,000-65,000 dead wrappers it queued, about 195 ns each), and the high instruction level is one such drain of 12-16 ms running inside the begin mark's POST, after the runner has read the mark: main-thread work between the marks but outside the samples. Off the main thread there were only V8's DefaultWorker threads, 5-10 ms on either level. Read step 2 of the Fix as "work outside the samples, on any thread", and name the thread only from a per-thread reading (debugging-cpu-minus-wall-is-not-off-main-cpu-when-a-mark-lands-mid-work.md).
**Lesson**: Two levels in a row's median sample time can come from where its stalls fall, not from how much work it does. Before naming a cause, print every sample of a launch from each level and compare the launches' sample totals and their CPU minus wall time.

**Why**: A timed row reports the median of its 10 samples. A stall of about 20 ms that lands inside one sample inflates one sample, and the median does not move. The same stall straddling a sample boundary inflates two samples. With two stalls per window, that is four inflated samples of ten, and the median moves up by a level. The wall total is the same either way. Where the stalls fall is set by the heap's phase when the samples begin, and a warm-up floor in time changes the run count before them (12 or 13) by chance. Instruction counts are the whole process's, so they also count other threads' work. A row's instruction level can therefore be CPU spent off the main thread while the samples run, which no main-thread figure shows.

**What Happened**: GitHub #82: blob.slice's instructions were bimodal per launch, and a cost pair could flag it by chance. Lane tools2's A/A of one console of main 3047b4ab2 (chat.local, 9 launches a side, with the 200 ms floor) read 2763-2813 | 3119-3140 M and median samples of 9.1-9.75 | 11.25-11.9 ms. The issue's guess was "a collection landing inside the timed loop", and three readings tested it:
- **The samples.** Every launch had two ~20 ms stalls and a wall total of 129-136 ms. Low launches had each stall inside one sample (31.6 and 30.0 ms). High launches had each stall split across two samples (16 + 24, 24 + 11.6).
- **CPU minus wall.** It was 3-5 ms on the low level and 20-22 ms on the high one, so the extra 345 M instructions ran on other threads.
- **A `--trace-gc` console.** Its marks were calibrated against a forced collection. It showed the same V8 collections in the samples on both levels: three incremental mark-compacts 60 ms apart with about 1 ms of pause each, and two or three scavenges. The stalls are not V8 pauses.

A fourth reading killed the next candidate. A `--single-threaded-gc` console still spent 58 ms off the main thread, so the extra work is not V8's collector threads either; which thread does it is still open. The fix did not depend on the answer. `perf_bench cost` now reads time and instructions level against level ([ruling tools2-6]). The thread was queued as its own item.

**Fix**:
1. For a two-level time row, print the samples of one launch from each level (the journal keeps `wall_ms`). Compare the totals before treating the level as work.
2. For a two-level instruction row, compare `cpu_ms` with the sum of `wall_ms` on each level. A gap that differs between the levels is work on other threads.
3. Test a mechanism with a console that removes it (`-Dv8-extra-flags=...`, as the trace consoles were built). If the effect survives, the mechanism is not the cause.
4. Compare such rows level against level (`perf_bench cost`), never median against median.

**Takeaway**: **A median moves when a stall straddles a sample boundary, and a whole-process count moves with other threads: look at the samples and at CPU minus wall before naming what a level costs.**
