# Debugging: CPU minus wall is not off-main CPU when a mark lands mid-work

**Date**: 2026-12-02
**Lesson**: A row's CPU between its marks minus its samples' wall time is work done outside the samples on any thread, the main thread included. Read CPU per thread and stamp the marks in the page before saying which thread did it.

**Why**: perf_bench reads the process's CPU and instructions when a mark's POST reaches it. The page goes on only when the answer comes back, and the timed samples begin after that. Main-thread work that happens to run inside that round trip is counted in `cpu_ms` and `instructions` and in no sample's `wall_ms`: a deferred step that runs at the next binding exit, or a drain that is owed. So a gap between CPU and wall does not say "another thread". And the main thread can also stall inside a sample while it is running, so "not a V8 pause" does not mean "waiting" either.

**What Happened**: GitHub #82 found two instruction levels on blob.slice. CPU minus wall read 3-5 ms on the low level and 20-22 ms on the high one, and lane tools2 recorded the difference as work on other threads. A `--single-threaded-gc` console's 58 ms was read the same way. Lane stalls1 (#90; wpt-results/lanes/stalls1/, chat.local, main 1dd1cb284) measured it in three ways:
- **Per-thread CPU** through libproc (`proc_pidinfo` with `PROC_PIDLISTTHREADIDS` and `PROC_PIDTHREADID64INFO`: same uid, no task port, nothing suspended, ~1.5 ms a reading). In every ~15 ms stall the main thread was running and its user CPU equalled the stall. Off the main thread there were only V8's DefaultWorker threads: 5-10 ms between the marks on either level, and 0.1 ms on crane-network.
- **An uncommitted probe console** that stamped V8's GC prologue and epilogue and the agent's finalizer drain (`runQueuedFinalizers`, with record counts), in CLOCK_REALTIME milliseconds dumped at exit. Each stall was a collection followed by the drain of the finalizers it had queued: 65,400 dead Blobs in about 13 ms after a scavenge, and 14,000-31,000 after a mark-compact, about 195 ns each.
- **A scratch copy of the harness** that stamped the begin and end POSTs. With the warm-up fixed (`--warmup=12|13|15 --warmup-ms=0`, 18 launches) and in 7 launches of the default pass, the high level was exactly the launches where a 12-16 ms drain ran inside the begin POST.

So the high level is Crane's own main-thread work. `sample` (aggregated call trees) then showed where a record's 195 ns goes. Note that `perf_bench run --only=<workload>` selects pages: the whole page runs, so a sampler timed for one workload caught another.

**Fix**:
1. Read CPU per thread over the interval in question. The scratch sampler (wpt-results/lanes/stalls1/scripts/thrsamp.py) names the threads: V8 DefaultWorker, crane-network, and the main thread unnamed.
2. Stamp the marks in the page (epoch: `performance.timeOrigin + performance.now()` before and after each POST) and place the suspect work against them.
3. To tie a stall to engine work, use a probe that logs the engine's events with wall-clock stamps and prints them at exit. `sample` aggregates over time and suspends the threads it reads.
4. Reproduce a level on purpose by fixing the warm-up's run count (`--warmup=N --warmup-ms=0`) instead of waiting for it by chance.

**Takeaway**: **CPU minus wall means "outside the samples", not "off the main thread": read CPU per thread and stamp the marks before naming who did the work.**
