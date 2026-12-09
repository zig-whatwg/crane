# Workflow: A test directory no worklist lists is never swept - and WPT's manifest decides what in it is a test

**Date**: 2026-12-09
**Lesson**: Crane's own WPT tests (tests/wpt/crane/) were never in the 0.1 worklist, so no generation or gate ran them and 89 of 2,730 failed unseen; they now join by WPT's own manifest rules, read from the committed tree.

**Why**: Generations, the gate, wpt_ab --full and the progress report all read one list, tests/wpt_0_1_worklist.txt, and tools/wpt_subset.py built it from MANIFEST.json's upstream items alone. A lane ran its own Crane tests in its A/B (--crane-tests) and nobody ran them again, so a later merge could break one for weeks: crane/script-fetch-cookies.html went 2/2 -> 0/2 at the speculative parser's merge and stayed there 18 days (GH #239, #240).

**What Happened**: The first full run of crane/ (main 0e1dc1c71, production runner, 4 runs) found 89 non-clean files, 41 of them blocking - in a gate that read "0 blocking". Nine of the failures were the tests' own: three popup and target pages that load testharness.js (so WPT calls them tests, and alone they time out), two SharedArrayBuffer pages that were not cross-origin isolated, two automated tests named "-manual" (a WPT type flag: no runner runs a manual test), a [SecureContext] method tested over http, and five cases of interfaces a later ruling took off the globals. Choosing the files was the trap: the checked-in MANIFEST.json is gitignored and regenerated only at a WPT update (it listed 2,390 of 2,728 Crane testharness files), and a pool host's live tree holds other lanes' uncommitted Crane tests and every renamed file (crane-remote's crane/ sync is additive), so "every Crane test on disk" is not the committed set anywhere but a fresh submodule checkout.

**Fix**:
1. tools/wpt_subset.py takes crane/ from the submodule's HEAD (`git ls-tree`, `git cat-file --batch`) and runs WPT's own `SourceFile.manifest_items` on each file: testharness and crashtest items join; support (resources/, .headers, pages without testharness.js) and manual do not; crane/harness-overhead/ is the one named exclusion.
2. A helper page that loads testharness.js goes in crane/resources/, as WPT puts such pages; a test name never ends in "-manual", "-visual", "-crash" or "-print" unless it is that kind.
3. tests/wpt_runner/config.zig holds the worklist to the rule through manifest.zig's port of the classification (checked against WPT's Python on all 3,102 files): no listed helper anywhere; completeness only where tests/wpt/.git is a submodule's gitfile (CI), never on a shared pool tree.
4. Main's merge step after committing Crane tests to the fork: bump the gitlink, run `python3 tools/wpt_subset.py`, commit the worklist.
5. The report counts Crane tests in the gate and on their own line; their cases never enter WPT's subtest numbers.

**Takeaway**: **A test nobody's list names is a test nobody runs: put every suite the project owns in the list the generations read, choose its files by the reference's own rule (WPT's manifest code) over the committed tree, and check completeness only where the tree is exactly the committed one.**
