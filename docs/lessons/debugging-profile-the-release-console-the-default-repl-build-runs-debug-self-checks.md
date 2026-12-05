# Debugging: Profile the release console; the default repl build runs Debug self-checks

**Date**: 2026-12-04
**Lesson**: `zig build repl-exe` keeps Crane's modules at `-Doptimize`'s mode (Debug), so a profile of it measures Debug-only checks. Profile the release console (`-Dwpt-runner-release`), the build users run.

**Why**: The repl's root is ReleaseSafe, but Crane's modules keep `builtin.mode` Debug unless `-Dwpt-runner-release` (or `-Doptimize`) says otherwise (build.zig, the REPL TOOL section). Code behind `if (comptime builtin.mode == .debug)` runs in that build: the style engine's matched-properties cache, for one, re-runs the whole cascade on every cache hit and miss and compares every custom property (`selfCheck` and `missCheck`, src/dom/style/engine.zig).

**What Happened**: Lane netpend1 sampled nytimes.com in the default repl and found the agent thread in `CustomProperties.names` under `differenceFromCascade`, a quadratic name walk that looked like the cause of 22 s style recalculations. That walk is the Debug self-check. The release console's samples showed the real costs: recalculations forced by page script's geometry reads and by update-the-rendering, with no `differenceFromCascade` frame in them. The finding was withdrawn before it reached a plan, because the build's module mode was checked first.

**Fix**:
1. Build the release console for any profile or timing: `zig build repl-exe -j2 -Dwpt-runner-release -Dcpu=apple_m1`.
2. Before you name a hot function as a cause, grep its callers for `builtin.mode == .debug`.

**Takeaway**: **A profile is of the build that ran. Name a cause only from the release console's profile: the default repl carries Debug self-checks that can dominate a sample.**
