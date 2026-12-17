# Workflow: Key a freeze recipe on what the commit's tool times, not on a build step that outlives the switch

**Date**: 2026-12-17
**Lesson**: When pool scripts must build "what this commit measures", read the measuring tool's own source at that commit (perf_bench's `console_files` line), never the presence of a build step - the old step stays in build.zig for batches after the tool has switched.

**Why**: GitHub #549 moved the performance suite from the console (`repl`) to the browser's own binary (`crane`) in batch 3b, but `repl-exe` stays in build.zig until batch 3a deletes the console. console-store.sh's `kind_of` (batch 2) chose the kind by `build.zig` naming `"repl-exe"`; costbase.sh, daily-cost.sh, daily-linux.sh and safari-weekly.sh built `repl-exe` unconditionally. Merged as they were, every main between batch 3b and 3a would have frozen a repl for a perf_bench that launches crane pins by their binary's name.

**What Happened**: Lane norepl1's batch 3b made the marker `tools/perf_bench/window.zig`'s line `pub const console_files = ` naming `"crane.modes"`, pinned the line's shape with a test in window.zig, and made every freeze read it: `git show <c>:tools/perf_bench/window.zig | grep -E '^pub const console_files = .*"crane\.modes"'` (no `-q`: under pipefail it kills git show; lesson workflow-grep-q-under-pipefail-kills-the-writer-of-a-long-input.md) in console-store.sh, and the clone's or mirror's file in the freezes. Every main before the switch reads as the console, every one after as the crane, whatever build.zig still holds. A commit in between - batch 3b's own tree, with both steps - reads as the crane, which is what its perf_bench times.

**Fix**: For each script that freezes a measured binary:
1. Find the line in the measuring tool that says what it times, and make it one greppable line.
2. Pin that line's shape with a test in the tool (`@embedFile` its own source), so a refactor cannot silently move the marker.
3. Read it per commit (`git show <c>:<file>`, or the checkout's file), and keep the old recipe for a commit without it.
4. Self-test both kinds, with a real copy of the file larger than a pipe holds.

**Takeaway**: **The instrument decides the recipe: read what the commit's tool times, not which build steps the commit still has.**
