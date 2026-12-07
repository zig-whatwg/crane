# Debugging: A drain that moves relative to the marks reads as instructions on the default pass

**Date**: 2026-12-03
**Status** (2026-12-07, lane stylerecalc1 batch 4): a NEW row placed before an old one on the same page moves the old row's drain too. Five new :has() rows took the base minutes and the tip seconds; style.computed-read-toggle, the row after them, read instructions 1.159 on the default pass (time 0.976) while its memory pass read 947-956 M on both sides in every launch. The same consoles, with the new rows moved after it on a scratch copy of the page, read 1.000 and 1.000. Put a lane's new rows after the page's existing ones, or expect this in the pair.
**Lesson**: When a change moves when deferred work runs (a finalizer drain, a sweep, a sliced teardown) without changing how much there is, a row's default-pass instructions can rise above the bar while its work does not. Before calling it new work, read the same row's instructions on the memory pass, launch by launch, and its time on both passes.

**Why**: perf_bench reads a row's instructions between its begin and end marks, process-wide. A drain owed when the begin mark is read, or still owed at the end mark, lands inside or outside that window depending on the pacing and on where the collections fall. The default pass's warm-up and allocator ring set those collections one way, and the memory pass (MallocLargeCache=0, one magazine) sets them another. When the memory pass reads equal instructions in every launch, the work is equal. The default pass's difference is then the share of the drain that fell between the marks.

**What Happened**:
- Lane finpace1 (ruling finpace1-7): style.computed-read-form read instructions 1.057 on the default pass only (memory pass 1.006, a probe 1.007), with the same 46,770 records finalized on both sides.
- Lane finpile1 (ruling finpile1-3): the finalizer pacing gap went from 0.5 to 0.25 ms, and cleared records began running inside callbacks. blob.slice then read instructions 1.052 on the high level of the default pass, over the bar: tip 3036-3047 M against base 2874-2894 M, 6 of 7 launches each.
  - The memory pass read 3153-3170 M against 3157-3162 M in all 9 launches (1.000).
  - Default-pass time fell to 0.832.
  - The memory pass's medians rose 9%: more of the drain now lands inside the samples, as the faster pacing intends.
- Rows that moved their drain between workloads read the same way. streams.reader's instructions rose (it now finalizes its own garbage) and streams.enqueue-read's high level rose (its inherited pile drains inside its samples), while the memory pass stayed level for enqueue-read.

**Fix**:
1. For each instruction row over the bar after a pacing or placement change, print both passes' per-launch instructions (journal.jsonl `instructions`), tip and base.
2. Equal on the memory pass in every launch means placement. Report the two ranges and the time on both passes, and ask for the ruling as placement.
3. Unequal on the memory pass is real work: find it before asking for anything.

**Takeaway**: **A pacing change moves work across the marks: judge an instruction rise by the memory pass's per-launch instructions, which count the same work in a different placement, before calling it a cost.**
