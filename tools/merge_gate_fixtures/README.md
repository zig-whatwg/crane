# merge_gate fixtures

These are real crane-remote job logs from lane bindfix2 (2026-11-29, tree 72c78158d). `tools/merge_gate.zig` reads them in its tests (`@embedFile`). Each one is printed the way crane-remote prints a multi-line command since lane gatefix2:

1. the header: `crane-remote: tree <sha> clean`, then `crane-remote: host ...`;
2. `crane-remote: script: N lines`, followed by the N raw lines of the job's script, each prefixed `crane-remote> `;
3. the flattened `crane-remote: command:` line, the same as before;
4. the job's output;
5. the trailer `crane-remote: exit <rc> ...`.

Where the parts come from:

- **Header, flattened command line, output and trailer:** copied verbatim from `wpt-results/lanes/bindfix2/evidence/` (gate-native-72c78158d-macos.log, gate-tsan-72c78158d-macos.log, console-tip-72c78158d-macos.log). In gate-native, the long middle of the test output is cut. The cut is marked by a `[gatefix2 fixture: N lines of the job's output cut here]` line.
- **Script block:** made from the scripts those jobs ran (bindfix2's tmp/scripts/gate-native.sh, gate-tsan.sh and freeze-console.sh), with their `__FILES__`, `__SIDE__`, `__BINS__` and `__COMMIT__` placeholders filled in from the values on the logged command line.
- **Check:** each script, joined with `tr '\n' ' '`, reproduces the logged `command:` line byte for byte.

Before the script block existed, merge_gate read each of these logs as "a crane-remote log with no `zig build` gate". There were two reasons:

- the one-per-line commands lost their line breaks when the command was flattened;
- a `;` inside a comment ended the first segment.

`crane-remote-trailing-newlines.log` was not taken from a lane. Its header, script block and `command:` line were printed by the header code of the installed tmp/remote/crane-remote.sh (installed 7:42 PM ET 2026-11-29), run on this Mac with a two-line command that ends in two newlines. Its body and trailer were then added by hand. The block declares 2 lines and holds no empty line: crane-remote drops a command's trailing newlines before it counts the lines.

`icon2-bug-compare-intermittent.txt` is lane icon2's `bug-compare.txt` from its FULL A/B at tree 509077127 (2026-11-30), copied verbatim from `wpt-results/lanes/icon2/evidence/ab-509077127/`. wpt_build_compare printed its 4 NEW differences and then 8 `intermittent: clean <test>\t<subtest>` lines, its notes on the known intermittent entries this run did not show. merge_gate read those 8 notes as NEW differences (queue 94, lane tools3).

`tabclose1-gate-linux-flaky-0ac5c9936.log` is lane tabclose1's Linux gate at tree 0ac5c9936 (2026-12-07), copied from `wpt-results/lanes/tabclose1/evidence/gate-linux-0ac5c9936.log` with two runs of its test output cut (each cut marked by an `[infra2 fixture: N lines of the job's output cut here]` line; the global state and engine boundary lines are kept). Its `zig build test` had one failure: a FLAKY in tests-devtools, the crash GitHub #199 owns. merge_gate had no ruling kind for it and refused the step; since GitHub #210 a `flaky` ruling clears it.

`load119-gate-macos-order-dependent-95e9fad59.log` is lane load119's macOS gate at tree 95e9fad59 (2026-12-14), copied from `wpt-results/lanes/load119/evidence/gate-macos-95e9fad59.log` with three runs of its output cut (each marked by a `[build443 fixture: N lines of the job's output cut here]` line; the tests-css section with the verdict, the global state lines and every Build Summary are kept). Its `zig build test` had one failure: an ORDER-DEPENDENT in tests-css (first run fail, alone pass pass, after the tests before it in its process: fail), which GitHub #446 owns. merge_gate cleared FLAKY verdicts only and refused it; since lane build443 a keyed `flaky` ruling clears an ORDER-DEPENDENT the same way.

`gate3-store-smoke-5ea0711a5-macos.log` is a release smoke run from the console store (lane gate3, 2026-12-14), copied verbatim from `wpt-results/lanes/gate3/diag/store-smoke-live-5ea0711a5.log`. Its job's whole command is the installed verb, `bash $HOME/crane-console-store.sh smoke e562ae26fd4b2e05fbe3739c82a007c7554d8bd7`, run in mirror w8-m on chat3.local at 8:04 PM ET. That tree is main 5ea0711a5's: chat3's store had kept its console (with perf_bench) from the costbase-c3 build at 7:56 PM ET. The verb printed the entry's BUILD_INFO, SHA256SUMS and their check, and repl.modes, ran a clone on the smoke page (`ran 42`), and said the repl exited 0; the job built nothing (peak 6 MB). merge_gate's test reads it as the producer's own text, so its reader and the verb cannot drift apart unseen.
