# merge_gate fixtures

These are real crane-remote job logs; the first two are lane bindfix2's (2026-11-29, tree 72c78158d). `tools/merge_gate.zig` reads them in its tests (`@embedFile`). Each one is printed the way crane-remote prints a multi-line command since lane gatefix2:

1. the header: `crane-remote: tree <sha> clean`, then `crane-remote: host ...`;
2. `crane-remote: script: N lines`, followed by the N raw lines of the job's script, each prefixed `crane-remote> `;
3. the flattened `crane-remote: command:` line, the same as before;
4. the job's output;
5. the trailer `crane-remote: exit <rc> ...`.

Where the parts come from:

- **Header, flattened command line, output and trailer:** copied verbatim from `wpt-results/lanes/bindfix2/evidence/` (gate-native-72c78158d-macos.log, gate-tsan-72c78158d-macos.log). Its third log, the release console's freeze and smoke (console-tip-72c78158d-macos.log), was removed with the retired console's smoke (lane norepl1, 2026-12-16). In gate-native, the long middle of the test output is cut. The cut is marked by a `[gatefix2 fixture: N lines of the job's output cut here]` line.
- **Script block:** made from the scripts those jobs ran (bindfix2's tmp/scripts/gate-native.sh and gate-tsan.sh), with their `__FILES__`, `__SIDE__`, `__BINS__` and `__COMMIT__` placeholders filled in from the values on the logged command line.
- **Check:** each script, joined with `tr '\n' ' '`, reproduces the logged `command:` line byte for byte.

Before the script block existed, merge_gate read each of these logs as "a crane-remote log with no `zig build` gate". There were two reasons:

- the one-per-line commands lost their line breaks when the command was flattened;
- a `;` inside a comment ended the first segment.

`crane-remote-trailing-newlines.log` was not taken from a lane. Its header, script block and `command:` line were printed by the header code of the installed tmp/remote/crane-remote.sh (installed 7:42 PM ET 2026-11-29), run on this Mac with a two-line command that ends in two newlines. Its body and trailer were then added by hand. The block declares 2 lines and holds no empty line: crane-remote drops a command's trailing newlines before it counts the lines.

`icon2-bug-compare-intermittent.txt` is lane icon2's `bug-compare.txt` from its FULL A/B at tree 509077127 (2026-11-30), copied verbatim from `wpt-results/lanes/icon2/evidence/ab-509077127/`. wpt_build_compare printed its 4 NEW differences and then 8 `intermittent: clean <test>\t<subtest>` lines, its notes on the known intermittent entries this run did not show. merge_gate read those 8 notes as NEW differences (queue 94, lane tools3).

`tabclose1-gate-linux-flaky-0ac5c9936.log` is lane tabclose1's Linux gate at tree 0ac5c9936 (2026-12-07), copied from `wpt-results/lanes/tabclose1/evidence/gate-linux-0ac5c9936.log` with two runs of its test output cut (each cut marked by an `[infra2 fixture: N lines of the job's output cut here]` line; the global state and engine boundary lines are kept). Its `zig build test` had one failure: a FLAKY in tests-devtools, the crash GitHub #199 owns. merge_gate had no ruling kind for it and refused the step; since GitHub #210 a `flaky` ruling clears it.

`load119-gate-macos-order-dependent-95e9fad59.log` is lane load119's macOS gate at tree 95e9fad59 (2026-12-14), copied from `wpt-results/lanes/load119/evidence/gate-macos-95e9fad59.log` with three runs of its output cut (each marked by a `[build443 fixture: N lines of the job's output cut here]` line; the tests-css section with the verdict, the global state lines and every Build Summary are kept). Its `zig build test` had one failure: an ORDER-DEPENDENT in tests-css (first run fail, alone pass pass, after the tests before it in its process: fail), which GitHub #446 owns. merge_gate cleared FLAKY verdicts only and refused it; since lane build443 a keyed `flaky` ruling clears an ORDER-DEPENDENT the same way.

`norepl1-smoke-built-69ece51fd-macos.log` is the release smoke since lane norepl1 ([ruling norepl1-1]: the browser console is retired, and the smoke proves the binary that ships), run at the lane's tree 69ece51fd in mirror norepl1-m on macos-1.local at 9:32 PM ET 2026-12-16 and copied verbatim from `wpt-results/lanes/norepl1/red/smoke-built-69ece51fd-macos.log`. Its five-line script builds the release crane as published (`zig build crane-release -j2 -Dcpu=apple_m1`), copies `zig-out/bin/crane` and `crane.modes` into `$F`, and runs `"$F/crane" --dump-dom` on the smoke page; the crane printed `<html><head></head><body>42</body></html>` after the build's `Build Summary: 160/160 steps succeeded`, and the installed store kept it (`crane-remote: console store: kept ddf82cc36325 ... /crane`). It replaces bindfix2's console freeze, the repl's smoke through a copy.

`norepl1-store-smoke-69ece51fd-macos.log` is the release smoke run from the console store (lanes gate3 and norepl1), copied verbatim from `wpt-results/lanes/norepl1/red/store-smoke-69ece51fd-macos.log`. Its job's whole command is the installed verb, `bash $HOME/crane-console-store.sh smoke ddf82cc363259ab18f6ddff1df17790f78ab5932`, run in mirror norepl1-m on macos-1.local at 10:07 PM ET: the entry the smoke job above had kept a minute before. The verb printed the crane entry's BUILD_INFO (recipe=crane-release-apple_m1), SHA256SUMS and their check, and crane.modes, ran a clone's `crane --dump-dom` of the smoke page (its one line), and said the crane exited 0; the job built nothing (peak 6 MB). merge_gate's test reads it as the producer's own text, so its reader and the verb cannot drift apart unseen. It replaces gate3's store smoke of main 5ea0711a5's console, which ran the repl.
The red's logs (lane mgred1, GitHub #594): merge_gate checks that a code change's test failed before the fix, on a clean tree, and passes at the tip. Each is a real crane-remote job log with the middle of its output cut, each cut marked by a `[mgred1 fixture: N lines of the job's output cut here]` line; the header, the lines that name the tests and the trailer are kept verbatim.

`flk502-red-395-linux-1c0b64f21.log` is lane flk502's red for GitHub #395, copied from `wpt-results/lanes/flk502/evidence/red-395-linux-1c0b64f21.log`: `zig build test -Dspec=xhr -Dtest-filter='*GH #395*'` on a clean tree at 1c0b64f21 (the tests, not the fix), on linux-2 at 8:40 AM ET 2026-12-16. Its two `error: '<name>' failed:` lines follow src-xhr's batch line (`filter *GH #395*: 2 of 140 tests ... FAIL 2`).

`flk502-green-395-linux-bcd235e62.log` is the same lane's green at its tip bcd235e62, copied from `wpt-results/lanes/flk502/evidence/green-395-linux-bcd235e62.log` (7:57 PM ET 2026-12-16): src-xhr's batch line under the same filter, `2 of 140 tests ... PASS 2 SKIP 0 FAIL 0`. The launcher prints no passing test's name: a filtered batch line whose every selected test passed, with the test's declaration still in the tip, is how a green shows a red's test by name.

`flk564-red-dirty-linux-4fd72ab34.log` is lane flk564's first red, copied from `wpt-results/lanes/flk564/repro/red-linux-4fd72ab34.log` (2:32 AM ET 2026-12-17): its header says `DIRTY (1 paths; first: tests/devtools/flk564_computed_style_order_test.zig)` - the new test was not committed when crane-remote copied the tree, so the log is no commit's. The lane re-ran it clean at 827ad3a68.

`flakes4-red-verify-linux-58df25d66.log` is lane flakes4's red, copied from `wpt-results/lanes/flakes4/evidence/red-linux-58df25d66.log` (8:25 AM ET 2026-11-30, a clean tree at 25cb6b1fd): verify mode's `VERIFY FAIL discovery.test.named files and directories together discover the union, each file once: batched 0/10 in one process, alone 0/5` - a repeat count, 15 failures in 15 runs - and the suite's `verify:` line after it.
