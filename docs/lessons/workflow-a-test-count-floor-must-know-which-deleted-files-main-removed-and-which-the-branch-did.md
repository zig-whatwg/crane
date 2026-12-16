# Workflow: The per-suite test floor must tell the files main deleted from the files the branch deleted

**Date**: 2026-12-16
**Lesson**: merge_gate's per-suite floor compares a run's test counts with an older reference run. A deleted source file takes its tests with it, so the gate has to say who deleted it: main (the file is at the reference's tree and at none of the run's merge base, run tree or tip: the reference is lowered by its `test "` blocks, no ruling) or the branch (the file is at the merge base: `floor-retired`, main's ruling, with the same count).

**Why**: Neither `floor-moved` (needs a destination suite) nor `floor-removed` (refuses a suite the build still names) covers tests that simply left with a file.

**What Happened**: rename3 (#519) deleted four src/platform files (26 test blocks) and tests/platform/platform_backend_test.zig (33). src-platform ran 13 against 39 and tests-platform 295 against 327; main merged rename3 by hand ([ruling rename3-8]), and every lane gating before a post-rename3 reference existed hit the tests-platform line.

**Fix**: lane mgfix2: the `floor-retired` kind (`<suite>\tfloor-retired\t<file>[,<file>...]`: each file at the merge base, absent at the tip, test blocks counted by `countTestBlocks`) and `Context.mainRetired` (no ruling, files from `suiteDir`: tests-<dir> is tests/<dir>/*_test.zig, src-<x> src/<x>/**.zig; a suite with no derivable files keeps the floor and the refusal says so).

**Takeaway**: **A count floor needs the three-tree test (reference, merge base, run/tip) to say whose deletion lowered the count; never lower it by a number a lane typed.**
