# Workflow: Two batches gated at once need two evidence directories

**Date**: 2026-12-12
**Lesson**: merge_gate reads, for each native gate on each OS, the newest gate-shaped run in its evidence directory by job stamp. Two batches of one lane gated in parallel (a branch and a second worktree's branch on top of it) therefore cannot share `wpt-results/lanes/<lane>/evidence/`: the later batch's runs are newer, and stand for the other batch's tip in no way, so the first batch is refused (`MISSING zig build wpt-runner ... differs from the tip in <a file the lane changes>`). Give each batch its own directory (`evidence-<batch>/`) and run merge_gate with `--evidence=<it>`; say so in the merge report.

**Why**: The newest-run rule (mgfix1, 12-12) is right for one tip: an older pass must not hide a newer failure. It cannot know that a newer run belongs to another tip, because it picks the run before asking whether its tree stands, and refuses when the newest does not.

**What Happened**: Lane conc1 #413 (2026-12-12). #413-1/-2 was gated on lane/conc1 while #413-3 was gated on lane/conc1-413-3, a second worktree branched from it. Both wrote to `evidence/`. merge_gate at lane/conc1's tip took #413-3's A/B tip freeze (Linux) and its base runner freeze (macOS) as the newest wpt-runner builds, and refused both. With #413-1/-2's logs copied into `evidence-413-12/` (`cp -p`, to keep the mtimes and job stamps), merge_gate refused only what that tip truly lacked: a runner build at the tip, after a test-only commit. Those builds were added, and it passed.

**Fix**: For a second batch in flight, point its jobs' logs at `evidence-<batch>/` from the start; if they already share `evidence/`, copy each batch's logs into its own directory with `cp -p`, and quote `--evidence=` in the merge report.

**Takeaway**: **One evidence directory per tip under gate: the newest run decides, so another batch's newer run refuses yours.**
