# Workflow: A one-launch level puts a cost row over the bar; re-measure it at 15 launches a side

**Date**: 2026-12-08
**Lesson**: When `perf_bench cost` puts a row OVER THE BAR only because one of its two levels holds a single launch on each side, re-measure that row's page alone at 15 launches a side before asking for a ruling; the single-launch level is noise until a re-measure shows it again.

**Why**: Rule (a) reads a time or instruction row level against level once the launches of both sides form two levels ([ruling tools2-6]). The grouping needs 2+ launches per level counting BOTH sides, so one launch a side makes a level. A level both sides reached that reads above the bar, with its launches apart, is OVER, and one launch a side is always "apart". So a row whose median sits well within the bar (1.000, 1.005) can fail the pair on a level made of one stray launch per side.

**What Happened**: Lane expose1 (GH #216), two cost pairs on chat3:
- Batch 1: style.geometry-read-insert-3000 instructions read 1.005 at the median and 1.005 on its high level (6 launches a side), but its low level held one launch per side, 8.6 M against 8.3 M = 1.033. The pair's verdict was OVER THE BAR. A re-measure of the style-recalc page alone at 15 launches a side read 0.999 on one level, within the bar (ruling expose1-13).
- Batch 2: timers.post-message-frame time read 1.000 at the median, but its high level held one launch per side, 11.938 against 11.563 ms = 1.032. The 15-launch re-measure read 1.000 time and 0.999 instructions (ruling expose1-15).
Both re-measures took about 10 minutes of the host; the full pair takes about 90.

**Fix**:
1. Read the over row's `levels of both sides together` line: if the level that reads over has `tip 1` and `base 1` launches, it is this case.
2. Re-measure only that row's page, default pass, 15 launches a side, with a fresh `--out`:
   ```bash
   crane-pool.sh queue <host> <mirror> cost --est 25 --wait --note "<why>" \
     '<bins>/tip-<sha>/perf_bench window --tip=<bins>/tip-<sha> --tip-commit=<sha> \
        --base=<bins>/<base> --base-commit=<sha> --out=<bins>/costrow-<sha>-<page> \
        --steps=D --runs=15 --only=<page>.html[,<page2>.html] \
        --tree-head=.<lane>/tree.head --stop-file=<bins>/STOP-<host>'
   ```
3. A D-only window writes no `cost-tip-vs-base.txt`; run `perf_bench cost --default=<out>/default` over it yourself and keep the file beside the window's.
4. Bring both outs to the integrator: merge_gate still reads the full pair's `OVER THE BAR`, so the row needs a `cost` ruling citing the re-measure (rulings.txt: `<id>\tcost\t<workload> <measure>`).
5. A row that still reads above the bar at 15 launches is a real shift: look for its cause before asking (GC placement first: debugging-a-smaller-v8-heap-moves-v8s-collections-check-gc-placement-first.md).

**Takeaway**: **A cost row that is over only on a level of one launch per side is not a finding yet: re-measure its page at 15 launches a side, then ask for the ruling with both outs.**
