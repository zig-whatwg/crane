# Workflow: wpt_ab compares two runners on one tree, not two versions of a test page

**Date**: 2026-12-03
**Lesson**: A lane that changes only Crane test pages cannot get its "nothing lost" proof from wpt_ab: both sides serve one `--wpt-root`, and a removed page cannot be listed at all.

**Why**: `wpt_ab` (tests/wpt_runner/ab.zig) runs a base runner and a tip runner over the same served tree. It refuses a `--crane-tests` file that is absent from that tree. A frozen generation's full run holds only worklist files, and tests/wpt/crane/ is not in the worklist, so `--base-generation` has no record of any Crane page.

**What Happened**: Lane perfmove1 (GitHub #27) trimmed the timing-only subtests from 12 Crane pages and deleted 9 that held nothing functional. The planned A/B, a generation base against the tip on a copy of the tree with the new pages, would have compared the new pages with themselves. Every subtest the change removed would have been invisible, and so would any functional subtest lost by mistake.

**Fix**: Split the proof in two.
1. Run `wpt_ab` as usual over the changed pages, on a copy of the served tree (`cp -al`, never the shared tree), for the bug-finding gate and `--repeat=10 --verify`.
2. Compare old pages with new pages using ONE production runner: run it over the OLD pages on the shared tree, take the NEW pages' records from the tip journal of step 1, and diff the passing subtests record by record. List the intended removals by name. Every other subtest that passed before must still pass.

**Takeaway**: **An A/B answers "did the engine change a result"; a test-page change needs the other question, "did the page stop asking", which takes one runner over two trees.**
