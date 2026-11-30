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
