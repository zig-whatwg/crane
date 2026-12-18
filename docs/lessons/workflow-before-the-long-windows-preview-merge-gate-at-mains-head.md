# Workflow: Before the long windows, preview merge_gate at main's head - a merge that moves your file or grows the worklist voids them

**Date**: 2026-12-17
**Lesson**: Before you start a round's long runs (the native gates, the A/B, the cost pair), merge main's head and preview merge_gate there. Three kinds of change in main void finished evidence, and no rule lets it stand: main moves a file you changed, main grows the worklist, or main is merged between freezing a cost base and timing the tip.

**Why**: merge_gate lets evidence taken at tree E stand for the tip T only when every path between them is docs, a lane test, gate data, or a file of main's that the lane does not touch (MAIN-ONLY). Three things fall outside that:
- A lane-changed test that main moves (norepl1's tests/repl -> tests/browser) is a test file at a new path. Every native gate takes MAIN-ONLY but not a lane test, so wpt-runner, test, test-browser and verify all report "a test file: it needs its own run".
- A `--full` A/B must list the whole worklist at the tip. When main adds files to the worklist, the old list lacks them. abListProblem runs before any waiver is read, and `ab-waived` takes only `*`, so no ruling can cover just the added files.
- A cost pair's base must be the merge base of the tip the window timed. Merging main after freezing the base (and before timing the tip) makes the pair's base an older main, so the pair counts main's changes as the lane's.

**What Happened**: Lane bfh1 batch 2 (#534) ran all three into each other:
- It froze its cost base at a020a7d3c, merged main 99bbefd08 (hc1), then timed the tip at 597174219. The Linux D,C job read "within the bar", but merge_gate refused its base: the merge base of 597174219 is 99bbefd08, and 33 paths differ, .gitmodules among them.
- Its full A/B and both native gates ran green at 79f9d2847. Main then merged norepl1 3a and net9 (d26cd8f64). At the merged tip 8d8d76caf, merge_gate refused:
  - every native gate on both OSes: secfetchuser1's cache-off change had moved with norepl1's rename to tests/browser/;
  - the A/B: "list.txt lacks 3 of the 17706 files the diff needs", Crane tests that net9 had added to the worklist.
- The native gates and the cost pair (against d26cd8f64's cost base store) ran again.
- The A/B stood only through main's `ab-waived *` ruling [bfh1-21], at the merged tip. Before main ruled, the lane ran merge_gate over a scratch copy of the evidence with the 3 files appended to list.txt (its logged sha256 changed to match). Every other A/B line then read OK. Without that proof, a full A/B would have run again too (about an hour of linux-1).
- The next merge of main (9e20437bf: geo6, flk558, org1) changed none of the lane's paths. A `git diff --name-status -M` against the lane's file list showed that before the merge, so the 8d8d76caf evidence stood as MAIN-ONLY.

**Fix**:
1. Before a round's long runs: `git merge main`, then `~/crane-bin/merge_gate --lane=<lane> --tip=<merged sha>`, `--ab-plan` and `--cost-plan`.
2. Check what main changed since your last merge: `git diff --name-status -M <old merge base> main`. Look for a rename (`R`) of a path in your diff, and for a change to tests/wpt_0_1_worklist.txt or the tests/wpt gitlink. Either one means merge main now, before the long runs, not at READY.
3. Never merge main between freezing a cost base and the window that times the tip. Freeze the base at the merge base you will time, or merge first and take the base of the new merge base (`costbase.sh current`, or `ls ~/crane-costbase/` on the Linux hosts: another lane may already have built it).
4. When evidence is refused for one narrow reason, prove that the reason is the only one before you ask for a ruling or a re-run: run merge_gate with `--evidence=<a scratch copy>` in which only that reason is repaired, then delete the copy. Main can rule on the whole picture.

**Takeaway**: **MAIN-ONLY carries main's changes to files you never touched. It does not carry main moving your test, main growing the worklist, or main moving under a cost base you already froze. Preview merge_gate at main's head before the long windows, not after them.**
