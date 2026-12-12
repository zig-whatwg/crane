# Workflow: Evidence is chosen by its tree, and the run that decides is the one quoted

**Date**: 2026-12-12
**Lesson**: When a gate reader chooses among several logs, references or rulings, it must choose by the tree each one names and where that tree sits in history. Folder order, commit time alone and the first match all choose wrongly. The run that decided is the one the refusal quotes. A ruling that names no tree is a ruling for every tree.

**Why**: merge_gate reads a folder that lanes fill over several batches. That folder holds reds, re-runs, frozen consoles, other lanes' references and the last batch's rulings. Each of these four defects let one item stand in for another. Each was found only when its gate refused a lane it should have passed, or passed one it should have refused.

**What Happened** (lane mgfix1; queue post-audit 406 and 407):
- **The red log.** sweep414's Linux test gate was refused for the per-suite floor. The MISSING line quoted `red-414-linux-d78d90d42.log: the job exited 1`, which is a narrowed `zig build test` kept as the red's evidence and failing as it should. merge_gate quoted the first refused log in the directory walk's order, so the red hid the real gate log's refusal. The installed merge_gate prints that line today on a copy of sweep414's evidence with the reds put back.
- **The older pass.** Any passing log that stood for the tip was accepted, wherever it sat in the folder. A newer run of the same gate that had failed was therefore never read.
- **The floor's reference.** The per-suite floor compares a run with the newest passing reference by COMMIT TIME among ancestors of the run's merge base. That reference was nyt1's gate at 2ecfdebfe (committed 1:26 AM ET). nyt1 merged at 7:21 AM ET, before drain1's deletion of tools-scope_leak_baseline merged at 8:06 AM ET. No run made after the deletion was yet an ancestor of the run's base, so every lane whose base lay between the deletion and the next merge was held to the deleted suite. Main merged drain1 and sweep414 by hand.
- **The waiver.** An `ab-waived *` / `cost-waived *` line names no tree. drain1's batch 2 waivers stayed in its evidence folder and passed batch 3, whose diff no ruling had read.
- **The reused id.** A ruling id resolved to the FIRST held-files line that carried it. drain1-9 of 2026-12-12 was read as a 12-09 drain1 lane's drain1-9.

**Fix** (tools/merge_gate.zig):
1. Each run records two things: its job stamp (the UTC time in crane-remote's job id) and its shape (`Item.shape`). Shape means a gate of its kind: not narrowed, random-seeded, verify naming its files, a console built as published that runs the smoke page, a clean tree naming a commit.
2. The gate of each kind and OS is the NEWEST gate-shaped run whose tree stands for the tip, and it decides however it ended.
3. A red is never that run: it is narrowed, or its fix follows it, so its tree does not stand for the tip. With no such run, the newest other run says why. The evidence folder is read sorted by path, so ties read the same everywhere.
4. The floor reads whether a missing suite left the build. Its name is a quoted string in build.zig or a file build.zig imports by path. The cases:
   - Named at the reference's tree and at none of the run's merge base, the run's tree or the tip: main removed it, and it is not expected.
   - Named at the run's merge base only: the branch removed it, and it needs main's `floor-removed`.
   - Still named at the run's tree or the tip: nothing excuses it.
   - A name the build computes is in no build file: the floor holds. The build's own record of its suites is post-audit 408.
5. A waiver takes a tree column, or the commits main's ruling names. It counts only where that tree stands for what it waives: the tip for `ab-waived` and `cost-waived`, its own A/B's or window's tip for `bug-gate *` and `cost *`.
6. A ruling id resolves to main's NEWEST line that carries it.

**Takeaway**: **Every piece of evidence and every ruling names the tree it is for, and the reader chooses among them by that tree's place in history. Folder order, commit time alone and the first match are not choices. The run that decides is the one the report quotes. A ruling or reference that names no tree holds for every tree, including the next batch's.**
