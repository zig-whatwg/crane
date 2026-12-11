# Workflow: A tests/browser file runs only under `zig build test-browser`

**Date**: 2026-12-10
**Lesson**: `zig build test` never runs tests/browser/; a one-file red or green run of a file there is `zig build test-browser -Dtest-file=tests/browser/<file>`, and `zig build test -Dspec=browser -Dtest-file=...` builds and runs src/browser's own module tests instead, never the file.

**Why**: tests/browser/ is a directory suite of its own, rooted under the `test-browser` step (build.zig, "BROWSER TEST": `addTestFilesFromDirCompile(b, test_browser_step, "tests/browser", ...)`), not under `test`. Under `test`, `-Dspec=browser` selects the `src-browser` suite - the browser module's inline tests (`addModuleTestWithEngine(testing_graph.browser)`) - and `-Dtest-file` narrows only the directory suites `test` owns. Nothing fails: the build compiles the engine for src-browser, runs its tests, and the file named on the command line is not part of any step that ran.

**What Happened**: Lane vendor1c's C1 red run (GH #146) was `zig build test -Dspec=browser -Dtest-file=tests/browser/vendor1c_no_runner_shims_test.zig`. Read before it reached the build, the command was cancelled and re-run as `zig build test-browser -Dtest-file=...`, which built the file alone and ran its three tests (0 pass, 3 fail, the red). Had it run, the log would have shown src-browser's tests passing and no line for the new file - a "green" red.

**Fix**:
1. For a file under tests/browser/: `zig build test-browser -j2 -Dtest-file=tests/browser/<file> --summary line`.
2. Read the run's `test_launcher: <suite>:` lines before trusting a red or green: the suite named must be the file's (`<file stem>` for `-Dtest-file`), with the test count you wrote.
3. A gate runs `zig build test` AND `zig build test-browser`; test-verify takes a tests/browser file directly (`-Dverify-files=tests/browser/<file>`).

**Takeaway**: **A red run proves something only if the log names the suite and the tests you wrote; tests/browser/ belongs to `test-browser`, not `test`.**
