# Workflow: merge_gate reads the command line crane-remote flattens - end each command with a semicolon

**Date**: 2026-11-29
**Status** (2026-11-29, lane gatefix2): partly superseded for new logs. Since 7:42 PM ET 2026-11-29, tmp/remote/crane-remote.sh prints a multi-line command as written, in a `crane-remote: script: N lines` block before the flattened `command:` line. merge_gate reads that block the way the shell reads it:
- one command per line, `#` comments to the end of their line, heredocs;
- variables a line assigns before a command uses them (`-Dverify-files="$FILES"`);
- a smoke run of a repl that a `cp` copied out of zig-out/bin after the console's build.

A gate script may now be written one command per line, and the Fix below still holds for logs from before the block. Checking a new script against merge_gate with a fake log before it is queued remains good practice.

**Lesson**: A gate script written one command per line, the way the lanes' gate-native, gate-tsan and freeze-console scripts were, gives merge_gate a log in which it finds no gate at all: crane-remote prints the command on one line with each newline turned into a space, and merge_gate splits that line only at `;`, `&&` and `||`.

**Why**: `crane-remote.sh` writes `crane-remote: command: <cmd>` with `tr '\n' ' '`. `tools/merge_gate.zig` (`commandSegments`, `invocationOf`) splits the line at `;`, `&&` and `||` outside quotes, and takes a segment as a gate only when its first word, after any `VAR=value` words, is `zig` followed by `build`. A script that starts with `FILES=...` and a `#` comment line therefore runs as one segment up to the first semicolon. That semicolon was the one inside the comment ("Every zig build passes --summary line;"). Every `zig build` after it sits in the middle of a segment, so none of them counts. merge_gate reads the command text as written, so two more parts of the copied scripts fail as well. `-Dverify-files="$FILES"` names the literal `$FILES`, so no changed test is verified. A smoke run as `"$F/repl"` is not the word ending in `zig-out/bin/repl` that it looks for.

**What Happened**: Lane blobsrc2 copied bindfix2's gate scripts. Before spending pool hours, it ran the prebuilt `~/crane-bin/merge_gate --lane=bindfix2 --tip=72c78158d...` read-only on bindfix2's evidence directory. merge_gate noted gate-native-72c78158d-macos.log, gate-tsan-72c78158d-macos.log, console-tip-72c78158d-macos.log and gate-native-freeze-72c78158d-linux.log as "a crane-remote log with no `zig build` gate", and it reported 13 MISSING, even though every one of those jobs had passed. The lane reported the finding to main.

**Fix**: Write each gate script so that its flattened line parses:
- end every command line with `;`, and keep comments out of the script (put the description in an `echo`);
- write `-Dverify-files=<the changed tests/**/*_test.zig files>` literally, not through a variable;
- run the smoke as `./zig-out/bin/repl 'data:text/html,<script>console.log("ran", 6*7)</script>';` after the `zig build repl-exe ... -Dwpt-runner-release -Dcpu=apple_m1 --summary line` that built it;
- before the job runs, check the script. Build fake logs from it (the crane-remote header, the flattened `command:` line, one `Build Summary:` per `zig build`, the lint and verify lines) in a scratch directory, and run `~/crane-bin/merge_gate --lane=<lane> --tip=<sha> --evidence=<that dir>`. It must print OK for each gate kind the job is meant to prove.

**Takeaway**: **merge_gate judges the command as crane-remote printed it, on one line: end each command with `;`, keep the verify lists literal, run the smoke from `./zig-out/bin/repl`, and check the script against merge_gate with a fake log before you queue it.**
