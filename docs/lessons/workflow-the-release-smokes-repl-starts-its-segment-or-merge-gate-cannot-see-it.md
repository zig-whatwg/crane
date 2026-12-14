# Workflow: The release smoke's repl starts its segment, or merge_gate cannot see it

**Date**: 2026-12-13
**Lesson**: Write the release-console smoke as `zig build repl-exe -j2 -Dwpt-runner-release -Dcpu=apple_m1 --summary line && ./zig-out/bin/repl '<smoke page>' < /dev/null`, with the repl as the first word of its command segment. A `timeout 120` in front of it hides the run from merge_gate, which then refuses the smoke even though the log shows `ran 42`.

**Why**: merge_gate counts a smoke run only when the segment's first word, after reserved words (`if`, `then`, `!`, `time` ...) and VAR=value prefixes (tools/merge_gate.zig `commandStart`), ends in `zig-out/bin/repl`, or is a copy a `cp` made of it after the console's build (`nativeItems`, `replCopies`). `timeout` is neither, so `timeout 120 ./zig-out/bin/repl ...` counts as zero repl runs: "MISSING release console smoke on macos: ... the command never runs ./zig-out/bin/repl on the smoke page". The lane briefs ask for a timeout on remote console runs ("close stdin ... plus a timeout"). `< /dev/null` already bounds the run: the repl exits at end of input once the page has run. crane-remote's 4-hour wall limit bounds anything else.

**What Happened**: Lane oom418 (GH #418) ran its smoke at 3ce9b5272 with `timeout 120 ./zig-out/bin/repl ...`. That was the same command line as two earlier smokes of the lane, and the log printed `ran 42`. merge_gate refused it, and the smoke had to run again without the prefix.

**Fix**: Drop the `timeout` and keep `< /dev/null`. If a command really needs a bound, give crane-remote `--wall=<minutes>` rather than putting a wrapper in front of the repl.

**Takeaway**: **merge_gate reads the command, not the output: the repl must start its segment, so bound it with `< /dev/null` and crane-remote's wall limit, never with a `timeout` in front.**
