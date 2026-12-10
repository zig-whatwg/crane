# Workflow: An evidence-stands ruling names one tree - ask for every tree your evidence sits at

**Date**: 2026-12-09
**Lesson**: merge_gate lets a lane file that a merge of main changed stand only for evidence at the exact tree an `evidence-stands` line names (`Context.evidenceStands`: "lets <path> stand for evidence at <tree> only"); a lane whose gates ran at several trees needs one line per tree, so list every evidence tree in the first request.

**Why**: A lane's evidence is rarely at one commit. The FULL A/B runs at the tip of the day, a native gate at an earlier tip and verify at a later one; merge_gate accepts each because the trees between them differ only in docs, test files or main's own files. A merge of main that touches a file the lane changes breaks every one of those chains at once, and the ruling must reach each tree separately.

**What Happened**: Lane canvas1 batch A (GH #221). Merging main brought conc1's one-line `storage_events` declaration into `src/dom/root.zig`, a file the lane also changes. The first evidence-stands request named only the newest evidence tree (3d1a9c64b: verify, wpt-runner, Linux test-browser). merge_gate then still refused the A/B (at 4f6822e48), the macOS `zig build test` (at beb7a65bf) and the Linux one (at cadb47d8a). A second request and three more ruling lines (one id, one line per tree) cleared them. Batch B needed its own line for its Linux gate's tree.

**Fix**: Before asking, run merge_gate at the merged tip and collect the tree of every MISSING line that names the overlapping file. Check each with `git diff <tree> <tip> -- <file>` (it must print only main's hunk). Ask once for all of them, and write `<id>\tevidence-stands\t<file>\t<full sha>\t<why>` per tree in rulings.txt.

**Takeaway**: **One evidence-stands line covers one tree: ask for every tree merge_gate names in one request.**
