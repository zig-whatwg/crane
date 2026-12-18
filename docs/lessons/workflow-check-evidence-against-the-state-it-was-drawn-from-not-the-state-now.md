# Workflow: Check evidence against the state it was drawn from, not the state now

**Date**: 2026-12-18
**Lesson**: A gate that checks a run's coverage against today's tree (today's worklist, or "the one window" today's rules expect) refuses honest evidence whenever the tree moves or the work is split. Check each run against the state it was actually drawn from, and require from the newer state only what the change itself reaches.

**Why**: merge_gate checked the A/B's list against the 1-in-4 sample of the worklist at the lane's current tip. That sample is taken by line number, so every line main inserted after the A/B shifted it, and an A/B that had run exactly what it was asked was refused. It also required every file main added later, including Crane tests in areas the lane never touches, which their own lanes' A/Bs had already gated. On the cost side, it read one window per pair. A pair split over two windows, or a memory window at an earlier tip that main had already ruled still stands, could not be read at all.

**What Happened** (lane mgpair1, GitHub #582 and #600, 2026-12-18): in one week four lanes needed hand rulings or reruns for this:
- bin1 re-ran a 3,532-file A/B for the shifted sample;
- clk574, bfh1 and geo6 needed per-file or whole-A/B `ab-waived` rulings for Crane tests main added after their A/Bs;
- geo6's pair, split over the geometry pages and the rest, needed `cost-waived only`;
- clk574's memory window at the tip before a pure refactor needed `cost-waived memory`, though main had already ruled `evidence-stands` for every file the refactor changed.
- docfast1's memory window at the tip one lesson before its Linux window needed `cost-waived memory` too: the pairing asked for the same tip and allowed no docs-only difference.

Each ruling restated a fact git could show: what the A/B's own tip held, and which windows share a tip and base.

**Fix** (tools/merge_gate.zig):
1. `abRunNeed`: the sample (or, for a WIDE plan, the whole worklist) is read at the A/B's own tip. The lane's mapped directories and Crane changes are read at the lane's tip, so a file main added inside the lane's own areas is still required. A file main added outside them is listed in a NOTE and not required.
2. `findCostGroup`: each side of a pair is the group of windows of that kind that stand for the tip, sharing one tip and one base. The group at the newest tree decides. A window with no VERDICT (a diagnostic run) joins no group.
3. `checkGroupRows`: the group's windows must be disjoint, and together they must cover the diff's rows. Each window is judged by its own verdict, and the memory half's rows are now checked too.
4. The memory half stands for the tip on its own through the usual standing check, at any tip, so `evidence-stands` rulings apply to it as they do to every other piece of evidence.

The replay over the four lanes with those rulings removed, and bin1's rerun A/B removed, is in the lane's handoff.

**Takeaway**: **Hold a run to the state it was drawn from - its own tip's worklist, its own tip and base - and require from the newer state only what the change itself reaches. A rule that compares old evidence with today's tree turns every unrelated merge into a rerun or a ruling.**
