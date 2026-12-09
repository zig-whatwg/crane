# Workflow: Merging main can void a zig build test gate through the per-suite floor

**Date**: 2026-12-08
**Status** (2026-12-09 4:00 AM ET): the trap below is gone. Since main 7969ae6e6 (lane infra2 batch E, queue 336), merge_gate takes the per-suite floor's reference at each run's own merge base with main, so a gate run made before a merge of main is no longer refused for tests main added later (workflow-a-checks-reference-comes-from-the-tree-the-run-had-not-the-tip-it-stands-for.md). What still holds: preview merge_gate at the merged tip before reporting, and re-run only what it names.
**Lesson**: After you merge main into a gated branch, preview merge_gate at the merged tip before reporting: if main added tests to a suite, the branch's earlier `zig build test` logs fall below merge_gate's per-suite floor and that one gate must run again at the merged tip, on both OSes.

**Why**: merge_gate lets evidence taken at an earlier tree count for the tip when every path between them is docs, the lane's test files, gate data or main's own files the lane does not touch. A `zig build test` log must also meet the per-suite floor: every suite of the reference run (the newest passing random-seed gate in another lane's evidence whose tree is an ancestor of the merge base) with no more than max(3, 5%) fewer tests. Merging main moves the merge base forward, so the reference can be a run with more tests than the branch's old log ran. The other gates (wpt-runner, test-browser, verify, smoke, A/B, cost) have no floor and still stand.

**What Happened**: Lane expose1 batch 1 was gated at b0cf8fa8d on main 00399988d. Before reporting, main c6d73be49 was merged in (tip 0c7ec263e; no path changed on both sides). The preview passed every gate at b0cf8fa8d except `zig build test` on both OSes: "per-suite floor: tests-release ran 123 tests, the reference 154". Main had added 31 tests to tests-release between the two merge bases. A plain `zig build test -j2 -Dlaunch-seed=random --summary line` at 0c7ec263e took about 7 minutes on server2 and about 18 on chat.local. After those runs the preview printed `merge-gate: PASS`.

**Fix**:
1. Merge main, then at once: `~/crane-bin/merge_gate --lane=<lane> --tip=<merged sha>`.
2. For each `MISSING zig build test on <os>: ... per-suite floor: <suite> ran N tests, the reference M` line, run `zig build test -j2 -Dlaunch-seed=random --summary line` at the merged tip on that OS (a mirror on an open host; crane-remote `--os linux` for Linux), its whole log in the evidence directory.
3. Re-preview; the other gates keep their earlier evidence.
4. Merge main late, once the long windows (A/B, cost) are done, so the re-run happens once.

**Takeaway**: **Merging main can void the `zig build test` gate even when no file overlaps: main's new tests raise the per-suite floor. Preview merge_gate at the merged tip and re-run only that gate.**
