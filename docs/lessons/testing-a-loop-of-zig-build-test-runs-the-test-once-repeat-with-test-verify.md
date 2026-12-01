# Testing: A loop of `zig build test` runs the test once - repeat it with test-verify

**Date**: 2026-11-30
**Lesson**: `zig build test -Dtest-file=<f>` ten times in a shell loop runs the file's tests once: the build caches a run step that passed, and nine of the ten "runs" print a Build Summary with no test counts. To run a test N times, use `zig build test-verify -Dverify-files=<f>` (10 times in one process and 5 alone, every run reported), plain and with -Dsanitize-thread.

**Why**: A Run step's result is part of the build graph's cache: with the same executable and the same inputs it is not run again. A loop of identical invocations is one run and nine cache hits, and its log reads like ten passes unless the per-run test counts are read.

**What Happened**: Lane traceerr1 emptied tests/html/iframe_policy_container_oom_test.zig's list of known traceChild wrap-failure leak kinds and ran the file ten times to show no block left. Run 1 failed to compile the file (an empty array indexed: "cannot index into empty array") and reported "2370/2375 tests passed" for the other steps the build ran; runs 2-10 printed "475/479 steps succeeded (1 failed)" with no test count at all - every step that had passed was a cache hit, and only the failing compile ran again. Had the file compiled, its passing run would have been cached the same way, and nine cache hits would have read as nine more passes.

**Fix**:
1. For "run it N times": `zig build test-verify -j2 -Dverify-files=<f> --summary line`, and again with `-Dsanitize-thread`; quote each `verify: N of M tests PASS` line.
2. Reading a loop's log, check that every run reports its test count; a Build Summary without one ran nothing.

**Takeaway**: **The build caches a passing test run: repeat a test with test-verify, never with a loop of `zig build test`.**
