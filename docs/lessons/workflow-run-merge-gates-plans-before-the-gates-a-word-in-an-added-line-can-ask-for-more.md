# Workflow: Run merge_gate's plans before the gates - a word in an added line can ask for more

**Date**: 2026-12-15
**Lesson**: Run `merge_gate --verify-plan`, `--ab-plan` and `--cost-plan` at the tip before starting any gate: they read the diff, not the lane's intent, and a token in an added line can add a whole gate.

**Why**: The plans decide which gates merge_gate will demand. `--verify-plan` asks macOS ThreadSanitizer verify when an added code line names an OS branch or links an Apple framework, and it matches tokens, not meaning; `--ab-plan` and `--cost-plan` map every changed path through tools/merge_gate_ab_dirs.txt and tools/merge_gate_cost_rows.txt, where build.zig is WIDE (the whole worklist, the whole perf suite with its memory pass).

**What Happened**: Lane geo1 added a host tool, tools/geo_compare (a CDP harness), and one build.zig block for it. The plans at its first tip asked for: macOS TSan verify, because `collect.zig` branched on `builtin.os.tag` (to pass Chrome `--no-sandbox` on Linux only) and, after that branch was removed, because a string literal `"--frameworks-dir"` contains `-framework`, which the check reads as an Apple framework being linked; and a FULL WPT A/B plus a full D,M,C cost pair, because build.zig changed at all.

**Fix**:
1. Run the three plans as soon as the diff has its shape: `~/crane-bin/merge_gate --verify-plan --tip=$(git rev-parse HEAD)` (and `--ab-plan`, `--cost-plan`).
2. Where a token, not the code, triggers a gate, change the token if that is cheap and honest: geo_compare passes `--no-sandbox` to Chrome on every OS (no OS branch), and its option became `--fw-dir`.
3. Where the path itself triggers the gate (build.zig) but nothing the gate measures changes (a host tool no runner, console or library links), ask main for `ab-waived` / `cost-waived` with the diff described exactly, and write the lines with the tip into evidence/rulings.txt.

**Takeaway**: **The plans are the gate list: read them at the first tip, not after the gates ran - a renamed option or a removed OS branch is cheaper than a macOS TSan run, and a waiver is asked once with the exact diff.**
