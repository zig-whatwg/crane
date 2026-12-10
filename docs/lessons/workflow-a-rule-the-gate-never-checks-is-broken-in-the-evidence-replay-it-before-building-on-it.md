# Workflow: A rule the gate never checks is broken in the evidence - replay it before building on it

**Date**: 2026-12-10
**Lesson**: Before you build a mechanism on a rule the docs state ("a cost pair's base is its tip's merge base"), find the line of the gate that enforces it. If there is none, replay the kept evidence against the rule: it will already be broken, and the new mechanism will break it more often.

**Why**: Grouping, sharing and caching all make a key do the work a check used to do. `perf_bench window --group-plan` puts lanes in one window when their `--base-commit` texts match. A mirror carries no `.git`, so it cannot tell whether a lane merged that base or only named it. merge_gate could tell, but it only asked whether the base was a commit on main.

**What Happened**: Lane costbase1 (2026-12-10) built the cost base of the day: one pinned main commit a day, whose console every lane's pair uses as its base. The brief took "the pair's base is the tip's merge base" as an existing rule. merge_gate's `findCostRun` never compared the two. A replay of the 110 cost windows kept in `wpt-results/lanes/` gave:
- 92 whose base was the merge base of the tip they timed;
- 2 whose base differed from it only in docs;
- 10 real pairs on an older main, 1 to 14 merges behind, so main's own changes were counted as the lane's;
- 6 A/A and proof windows whose base was not an ancestor of the tip at all.

All 10 had passed merge_gate. With a shared base that lanes name in their queue line instead of building, the same mistake becomes easier to make: a lane that names the pin without merging it groups and passes.

**Fix**:
1. merge_gate now requires the base to be the merge base, with main, of the tip that window timed (the run's own tree), or to differ from it only in docs. Otherwise it needs main's `cost-base` ruling, a kind of its own beside `cost-waived` ([rulings costbase1-1, -2]). There is a negative test: a lane that names a base it never merged.
2. The cut-over is a constant compared with the window's own `WINDOW END` stamp, so windows from before the check are read as they were, and say so.
3. `costbase.sh check` tells a lane, before it queues, whether merging the pin is safe for it.

**Takeaway**: **A rule the docs state but no gate line checks is a hope: find the line, or replay the kept evidence against the rule, before a new mechanism leans on it.**
