# Workflow: A fixed-seed test gate on a warm cache runs only the suites whose binaries changed

**Date**: 2026-12-07
**Lesson**: `zig build test` runs each suite through a Run step that caches like any other: with the default launch seed (or any fixed one), a suite whose test binary already ran with the same arguments in that cache is a cache hit - not run, not printed, not counted in the Build Summary. On a warm mirror (the warm build slots) a gate can pass having run a fraction of the suites.

**Why**: The launcher's seed is part of the Run step's arguments (build.zig `addSuiteRunWith`, `--launch-seed`). The default, `digest`, derives the seed from each test binary's bytes, so an unchanged binary gives an unchanged step - deliberately, so a developer's re-run skips what did not change. A gate is not a developer's re-run.

**What Happened**: Lane infra1's batch 2 gate (12-06) ran `zig build test -j2` on warm slot w7: Linux "1210/1210 steps succeeded; 10483/10497 tests passed" and macOS "17904/17943", against ~18,950 in every other lane's gate that day. Per-suite: 38 of 175 suites ran on Linux, 124 of 175 on macOS - exactly those whose binaries had changed since the slot last ran them. merge_gate passed it; main caught the counts by eye. Re-run with `-Dlaunch-seed=random`: 175 of 175 on both, 18987/19023 and 18980/19023.

**Fix**: Queue 284 (lane infra1, batch 3a): merge_gate refuses a `zig build test` gate without `-Dlaunch-seed=random`, and holds it to a per-suite floor - every suite the newest passing random-seed run in another lane's evidence ran (at an ancestor of the merge base) must run, within max(3, 5%) of its tests.

**Takeaway**: **A gate that proves the tests passed must make every test run: give it a fresh seed, and compare what ran against what should have.**
