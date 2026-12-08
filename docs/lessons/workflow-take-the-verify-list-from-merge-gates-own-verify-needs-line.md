# Workflow: Take the verify list from merge_gate's own "verify needs" line

**Date**: 2026-12-08
**Lesson**: A lane's test-verify must name every test file the branch changed, in ONE run per OS and mode. Take that list from `merge_gate`'s `NOTE verify needs:` line, not from memory.

**Why**: `merge_gate` reads the `-Dverify-files=` list of each verify log and accepts only a log whose list names every changed test file. Two logs that together cover the files do not count: one plain and one TSan run per OS, each with the whole list, is the evidence.

**What Happened**: Batch B's gate script verified four files: two CLI tests, the panic-sites test and `tools/repl.zig`. An earlier commit on the branch had also changed `tests/release/package_test.zig` (dry-run directories), and the script's list was never updated. Both OSes' gates passed and the release smoke printed `ran 42`, but the merge_gate preview refused: test-verify was MISSING on both OSes. A quick run of the one missing file did not help either: "its -Dverify-files does not name tests/cli/cli3_crash_report_test.zig". The full list had to run again, plain and TSan, on both OSes, which took two more builds on a host that was held open for them.

**Fix**:
1. Before queuing the gates, run `merge_gate --lane=<lane> --tip=<sha>` once. Its `NOTE verify needs:` line lists the files the verify must name.
2. Put exactly that list in the gate script's `-Dverify-files=`.
3. When a later commit changes another test file, the list changes: run the preview again.

**Takeaway**: **The verify list is merge_gate's to state: copy its `verify needs:` line into the gate before the gate runs, and never verify part of the list in a second log.**
