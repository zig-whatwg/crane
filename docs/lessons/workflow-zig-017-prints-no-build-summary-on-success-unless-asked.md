# Workflow: Zig 0.17 prints no Build Summary on success unless asked

**Date**: 2026-11-28
**Lesson**: A successful `zig build <step>` prints no `Build Summary:` line by default. The runner's default `--summary` is `failures`, so a gate log that is meant to show a summary needs `--summary line` (or `all`/`new`) on every invocation.

**Why**: lib/zig/compiler/Maker.zig (0.17.1-dev+77c319a0f0, lines 843-848 and 2643-2647) takes `summary orelse .failures` and breaks out of the summary block when `failure_count == 0`. Quiet output then cannot be told apart from a cut log, a step that never ran, or a killed job.

**What Happened**: Lane mergegate1 read hleakoac1's gate logs to build a merge-gate checker from them. Each log (gate-linux.log, gate-mac*.log) held a `Build Summary:` for test-browser and both test-verify runs, but none for `zig build test`. The merge message's "macOS test at merged 79a44f624 1056/1056 steps" appeared in no log the lane kept. The gate script had passed `--summary` only to some of its commands, and the `test` step, which succeeded, printed nothing. A job that runs several `zig build` commands in a row then has fewer summaries than invocations, so nothing in the log ties a summary to the command it came from.

**Fix**:
1. Give every `zig build` in a gate job `--summary line`. It prints one line, `Build Summary: N/M steps succeeded; T/U tests passed`, on success too.
2. In a job that chains invocations (`zig build test --summary line && zig build test-browser --summary line`), the k-th summary belongs to the k-th invocation. tools/merge_gate.zig matches them in that order and refuses the log as NOT RECONCILED when the counts differ.
3. Quote the summary from the log itself, together with the job's `crane-remote: exit <rc>` trailer, never an exit code read through a pipe.

**Takeaway**: **No `Build Summary:` on a successful step is Zig's default, not a sign that the step was cached or skipped. Ask for it with `--summary line` on every gate invocation, so that its absence means something.**
