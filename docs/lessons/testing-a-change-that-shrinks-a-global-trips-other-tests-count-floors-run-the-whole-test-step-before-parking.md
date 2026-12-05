# Testing: A change that shrinks a global trips other tests' count floors - run the whole test step before parking

**Date**: 2026-12-04
**Lesson**: A change that removes things a global exposes (interface objects, properties, entries) can fail a test far from its own files: another test's sanity floor ("at least N exposed"), written when N was safe. A green run of only the change's new tests does not show it; the whole `zig build test` does.

**Why**: Floors like `if (exposed < 700)` in tests/v8/tmpl1_window_interfaces_test.zig guard against a broken table, not against a count, but they encode the count of the day they were written. Every per-entry check can pass while the floor alone fails. A lane that runs only its own red/green files, then parks, carries the failure into the next lane's gate.

**What Happened**: Lane exposure1 (GitHub #30) left off 150 interface objects that no browser exposes. Its green ran only its two new test files, and it parked on another blocker (GitHub #112) before running the full gate. The re-gate lane exposure2 ran the whole test step and got 3 failures, all in tmpl1_window_interfaces_test: "only 681 exposed" on a secure Window (floor 700) and "only 188 exposed" in a dedicated worker (floor 200). Each interface's own check passed. A second trap in the same run: the snapshot variant read "batched 10/10, alone 0/5" in verify mode, because its batched runs skip (the snapshot opens once per process), so the batched column was no evidence either way.

**Fix**:
1. Before parking or reporting a change that removes exposed names, run the whole `zig build test` once, not only the new test files.
2. When a floor trips and every per-entry check passes, lower the floor below the measured count, with a comment that gives the count and says the floor guards a broken table. If a variant (an insecure context) has fewer entries than you can measure, apply the floor only where you measured it.
3. Read a verify FAIL by its `alone` column when the batched runs of a test can skip.

**Takeaway**: **A removal is checked by the whole test step: other tests' floors remember the old count.**
