# Testing: A changed signature is proved by its module's own test step, not the feature's test files

**Date**: 2026-11-29
**Lesson**: When a change alters a function's signature, run the test step of the module that declares it (its inline `test` blocks: `-Dspec=dom` for src/dom) before calling the change proved - the feature's own test files compile the function only where they call it.

**Why**: An inline `test` block in a src/ file is compiled only into its module's test executable (src-dom, src-html, ...). The tests/html and tests/v8 files that exercise a feature build the module as a dependency, and an unreferenced test block in it is not compiled there - so a stale call inside one stays invisible until the full `zig build test` reaches the module's own step.

**What Happened**: Lane loaf1's cost fix F1 gave `AgentScripts.add` (src/dom/script_timing.zig) a second parameter. Its proof ran the four LoAF test files (tests/html and tests/v8, all green) and a 40-file WPT re-probe; the inline test that calls `add` with one argument was never compiled. The merge-gate-style macOS gate caught it hours later ("src/dom/script_timing.zig:743:39: error: member function expected 2 argument(s), found 1"), after the smoke and a cost window had already run at that tip - every product gate restarted on the fixed tip.

**Fix**:
1. For a change to a function's signature, grep its callers in src/ test blocks too (`grep -n "\.add(" src/dom/script_timing.zig`), and update them in the same commit.
2. Run the declaring module's test step (`zig build test -Dspec=dom -j2 --summary line`) with the feature's test files before the first product gate.
3. Only then build the release console and queue the windows.

**Takeaway**: **A green feature test proves only the calls it compiles: after a signature change, run the declaring module's own test step before any product gate.**
