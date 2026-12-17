# Testing: A triage table's "covered elsewhere" is checked by reading the covering test before the delete

**Date**: 2026-12-17
**Lesson**: When a test is deleted because another test covers the same claim, find that other test and read it before deleting. Do this whoever wrote the triage table, your own earlier batch included.

**Why**: A triage table is written early, from memory and file names. "Covered by X" is a guess until someone has read X. If the guess is wrong, the delete removes the only test of a behaviour, and nothing fails to show it: the suite only gets smaller.

**What Happened**: GitHub #549 batch 3a retired the browser console with its 78 tests (tests/repl). The handoff's triage table, written in batch 1, said the console's REPL-mode tests could go because "CDP Runtime.evaluate replMode (check tests/devtools)" covered the same semantics. A grep of tests/devtools for `replMode` found nothing. Runtime.evaluate goes to the agent's V8 inspector, and no Crane test drove it with replMode. Yet that path is the one tools/crane_cdp.zig drives for the framework matrix, console parity and React's Jest suite. The same batch checked two other claims by reading the covering tests:
- busynav1_console_open: tests/devtools/busynav1 "busy page 3" and "hung page 1" take the same address-bar path from another thread, so it was a duplicate and was deleted;
- site_features' storage test: prof1's "a Browser with no profile directory keeps ... in memory" tests do the same with two Browsers in turn, so it was deleted too.

**Fix**:
1. For each "covered by" row, grep for the covering test and read its body. A matching file name is not enough.
2. If the claim holds, name the covering test in the delete's commit message and in the report (the floor ruling reads them).
3. If it does not, write the missing test at the layer that now owns the behaviour before deleting. Here that was tests/devtools/norepl1_repl_mode_test.zig: let re-declared, top-level await of a timer, destructuring an awaited value, a string that says await, and a rejected await answered with exceptionDetails.

**Takeaway**: **"Covered elsewhere" is a claim to check by reading the covering test; if it is not there, write it before the delete.**
