# Debugging: A short timed row after an idle is timed on the clock's rise - read its cycles

**Date**: 2026-12-02
**Lesson**: When a row's time moves while its instructions do not, read its cycles over its CPU time (the clock) before looking for a cause in the code: a short row that follows an idle time is timed while the CPU's clock is still climbing.

**Why**: Apple silicon's P cores drop their clock while idle and take tens of milliseconds to climb back. The perf harness leaves each page idle for its settle time (500 ms) after every timed workload, so the next workload's warm-up begins at a low clock. A workload whose 3 warm-up runs and 10 samples last only tens of milliseconds is timed on that rise; a longer one amortizes it.

**What Happened**: GitHub #76: `fetch.loopback-stream` read about 1.5x its standalone time after `fetch.html`'s earlier rows (lane leak2's write-up), with flat instructions and more CPU time. The three hypotheses were core placement or clock (H1), the V8 heap left by the earlier rows (H2) and the allocator's state (H3). A scratch sampler read the console's `RUSAGE_INFO_V6` every millisecond - cycles and instructions on P cores, CPU time per QoS class - and the row's begin and end came from the page as epoch milliseconds. Results (chat.local, M4 Pro, 10 launches each):
- alone after page load: 3.15 ms at 3.90 GHz;
- alone after 500 ms of idle, nothing run before it: 4.28 ms at 2.74 GHz - the whole effect;
- after the earlier rows: 4.05 ms at 2.79 GHz;
- a forced collection first: 4.12 ms (H2 out); `MallocLargeCache=0`: 4.00 ms (H3 out);
- P cores carried 97-99% of the CPU time in every case (not E-core placement).
Binned at 10 ms, the clock started the warm-up at about 1.5 GHz and climbed about 0.4 GHz per 10 ms through the whole row. Rows that run 170-640 ms after the same idle averaged 4.2-4.3 GHz. A warm-up of at least 150 ms brought the row to 3.21 ms at 3.88 GHz; the other rows did not move.

**Fix**: The harness warms up for a floor in time as well as in runs (`--warmup-ms`, 200 ms by default), as criterion (`warm_up_time`), JMH (timed warm-up iterations) and Google Benchmark (`min_warmup_time`) do. The journal records each row's warm-up and its cycles, the collector fails a row whose page fell short of the floor, and the report gives each timed cell's clock (none on Linux, which counts no cycles) and marks the round where the floor lands. The floor is the default pass's only ([ruling netthread1-13]): the method run read the steady figures at 0.35x-1.87x with it, because a longer warm-up leaves its garbage on the heap at the begin mark, so the memory pass a cost pair's memory bar reads keeps the runs alone (an explicit `--warmup-ms=0` against that pass: memory within the bar, `page.streams` 0.997 at 9 launches). The floor also moves instructions without moving time: V8's background collector works through the warm-up's garbage during the samples, and the count is the whole process's (`dom.clone-node` 1.556x the instructions at 1.022x the time).

**Takeaway**: **Same instructions, more CPU time: divide cycles by CPU time before you profile.** A clock that moved is the host's method, not the engine's code - fix it in the harness (a warm-up floor in time), keep the clock in the journal so the next such row explains itself, and keep a method change for time off the pass that measures memory.
