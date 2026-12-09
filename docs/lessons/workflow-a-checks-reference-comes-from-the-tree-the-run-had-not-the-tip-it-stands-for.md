# Workflow: A check's reference comes from the tree the run had, not the tip it stands for

**Date**: 2026-12-08
**Lesson**: When a run's evidence stands for a later tip, any reference the run is compared against must come from the tree the run actually had: its own merge base with main, not the tip's.

**Why**: Evidence can stand across a merge of main. merge_gate's MAIN-ONLY rule lets a gate run at tree E count for a tip T that merged in main's newer commits, because those commits passed main's own gates. A reference taken at T's merge base describes a newer main than E ever saw. Comparing E's run against it measures main's progress, not the run's completeness.

**What Happened**: merge_gate's per-suite floor (queue 284) compares each suite's test count in a lane's random-seed `zig build test` with a reference run: the newest passing run in another lane's evidence that is an ancestor of the merge base. It took the TIP's merge base. On 2026-12-08, net2 and conc1 each merged main, which had added tests. Their earlier runs, still valid for the tip under MAIN-ONLY, fell short of the newer reference, so the gate refused them. Each lane re-ran the whole test step after every merge of main, 1-2 h each.

**Fix**: queue 336, [rulings infra2-17, infra2-18]. The floor takes its reference at `git merge-base <run tree> main`. No ruling kind is added, since git gives the delta. The fallbacks keep the old behaviour so they never pass a run unchecked: where the run's base has no reference, or the run has no merge base, the tip's base decides as before.

**Takeaway**: **Compare a run with what its own tree had. A reference taken at the tip measures the tip, and a run that never saw the tip fails it for no fault of its own.**
