# Workflow: A cost row a ruling rests on must be a committed workload, or the lane that follows cannot measure it again

**Date**: 2026-11-29
**Lesson**: When a lane measures its cost on rows of its own (pages outside tests/perf/suite.json) and a ruling accepts those rows over the bar, the pages must be committed to the suite in the same merge: a follow-up queued to "win the cost back" has to measure the same rows against the same base, and an untracked page goes with the lane's mirror at cleanup.

**Why**: A ruling over the bar ("accepted as they stand; option 2 queued") is a debt with a number on it: style.adopted-set time 1.064, style.adopted-read 1.063. Paying it back means showing the same rows within 3% of the same base. perf_bench reads its pages from the suite directory it is given; a lane suite in `.<lane>/perf/` exists only in the lane's worktree and its mirrors, and the merge checklist deletes both.

**What Happened**: Lane hleakcss1 measured four rows of its own (style.adopted-set, -push-pop, -read, -array-construct) from `~/crane-work/hleakcss1-c/.hleakcss1/perf`, untracked, and main ruled two of them over the bar [hleakcss1-3], queueing their cost as item 66. By the time lane oarray2 started item 66 the pages were gone with the mirror; only the evidence's cost-tip-vs-base.txt kept the row names and figures. The rows had to be written again from their names, so "back within 3% of 6cf5505dc" is measured on pages that resemble, but are not, the ones the ruling read.

**Fix**: oarray2 committed the rows as tests/perf/workloads/adopted.html with its suite.json line and docs/performance.md rows (main's grant, F8), so every later cost pair runs them. For a ruling that accepts a lane row over the bar: commit the row's page in the merge (or record why it cannot be), and name the page's path in the ruling.

**Takeaway**: **A row a ruling accepts over the bar is a debt someone will measure again: commit its page to tests/perf in the same merge, or the follow-up measures something else.**
