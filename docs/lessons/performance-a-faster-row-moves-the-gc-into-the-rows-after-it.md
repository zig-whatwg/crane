# Performance: A faster row moves the GC into the rows after it

**Date**: 2026-12-17
**Lesson**: perf_bench warms each row for at least 200 ms, so a change that speeds up early rows on a page runs more warmup operations there. The extra garbage moves the next major GC into a later row, which then reads 3-4% more instructions with no code change of its own.

**Why**: A row's warmup is time-bound (`min_ms` 200, at least 3 runs), not count-bound. When a row gets faster, more of its runs fit in 200 ms, and each run allocates (a NodeList per `querySelectorAll`). The page's rows share one process and one V8 heap, so the garbage the early rows leave decides which later row a major GC lands in. A launch whose row contains that GC reads its instructions on a higher level, because the collection is counted with the row.

**What Happened**: In lane qperf1 (GitHub #553), query.qsa-has-small read +3.5-3.9% and query.qsa-is-small up to +3.1% against base. Neither selector touches the code the lane changed: the index never applies to `article:has(...)` or `:is(...)`. Nine launches of query-kinds-small.html per console showed two levels in every console:
- qsa-has-small: about 1,118k (base) or 1,126k (tips) instructions per op on the low level, and about 1,162k on the high level for every console.
- A launch read the high level exactly when its footprint fell inside the row (start about 150 MB, end about 52 MB): a major GC landed in it.
- The faster attribute rows earlier on the page ran 22-42 warmups in the tip against 3 in the base.

Read level against level, the code cost was +0.7% (qsa-has-small) and +1.0% (qsa-is-small). The two arms with identical code for these rows (with and without the index) put different numbers of launches on each level (1/8 against 7/2), so which level a launch reads is chance, not code. The later whole-suite pair cleared qsa-has-small by rule (a) on its own: low level 1.006.

**Fix**: When a row that the change does not touch moves by a few percent, run its page for 9 launches per console and print each launch's instructions per op beside its footprint at start and end (the journal's `memory.footprint_start` and `footprint_end`) and the earlier rows' `warmup.runs`. If the levels follow the footprint drop, compare level against level: `perf_bench cost` rule (a). Never change code to move a GC.

**Takeaway**: **A row that reads 3-4% worse after an unrelated speedup is usually a major GC moved into it by the faster rows' extra warmup. Check the footprint drop per launch before profiling code.**
