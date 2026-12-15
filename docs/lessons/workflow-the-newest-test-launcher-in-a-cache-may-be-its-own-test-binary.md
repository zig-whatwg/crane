# Workflow: The newest `test_launcher` in a cache may be the launcher's own test binary - pick the launcher by its usage line

**Date**: 2026-12-14
**Lesson**: A census that runs a suite's executable by hand through `ls -t ~/crane-caches/<mirror>/o/*/test_launcher | head -1` can pick the launcher's TEST executable (tools/test_launcher's own `zig test` binary, which a build also names `test_launcher`) instead of the launcher; pick the one whose `--help` prints `usage: test_launcher`.

**Why**: `zig build test` builds tools/test_launcher twice into the cache under the same file name: the launcher every suite runs through, and the executable of the launcher's own tests (its test step). Both are `o/<hash>/test_launcher`; which one is newer depends on which the last build touched. Zig's test runner, handed a suite executable and launcher flags as arguments, panics with "unrecognized command line argument" and aborts.

**What Happened**: Lane count1's first census of GH #455 (tests/html/winslot_slot_return_test.zig, eight copies a round beside spinners on server2) picked the newest `test_launcher` with `ls -t`: every one of its 12 rounds ended in 0 s with rc=134, and each copy's output was `thread ... panic: unrecognized command line argument: .../tests-html` from lib/compiler/test_runner.zig. The census reported "0 passed, 12 failed" - of the launcher's own test binary, not the test. The real launcher was the path in the build log's `failed command:` lines (o/7ae2acf2.../test_launcher). The second census selected the launcher by its usage line and ran 96 runs.

**Fix**:
1. Select the launcher by what it answers, not by its time: `for f in $(ls -t ~/crane-caches/<m>/o/*/test_launcher); do "$f" --help 2>&1 | grep -q "usage: test_launcher" && { L=$f; break; }; done`.
2. Or take the path from the build's own log (`failed command: cd . && <launcher> <suite exe> ...`).
3. Check that a census's first round ran the test (its output names the test, its time is not 0 s) before reading any tally.

**Takeaway**: **Two binaries named `test_launcher` share the cache; a census picks the launcher by its usage line, and reads its first round's output before trusting a tally.**
