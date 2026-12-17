# Testing: A failing test's verdict shows only its last 40 lines - read a diagnostic from the executable itself

**Date**: 2026-12-17
**Lesson**: tools/test_launcher's verdict block prints only the last 40 lines of a failing test's output (report.zig `tail_lines`). A diagnostic printed early in the test is cut off. If you take its absence as "the code never ran", you will chase the wrong branch.

**Why**: A C API test (tests/c_abi) runs libcrane, and libcrane logs at debug level whatever `-Dtest-log-level` says. Its teardown alone prints more than 40 lines (wrapper_cache, URLRecord, IFrameIntegration), so every line written before teardown falls out of the tail.

**What Happened**: Lane bfh1 added a `std.debug.print` at every exit of mayKeepInBfcache and ran `zig build test-c-abi`. The failing test's block showed no diagnostic line. That looked like the function was never reached. Adding `-Dtest-log-level=err` and `-Dtest-filter` changed nothing. Running the test executable directly on the host printed one diagnostic line per unload, and those lines named the exit.

**Fix**: Run the executable the launcher's `replay:` line names, on the mirror's host, and grep its whole output:
`crane-pool.sh on <mirror> '<cache>/o/<hash>/tests-c_abi 2>&1 | grep -a -E "MYDIAG|C case failed"'`.
Give the diagnostic a unique prefix so it can be grepped.

**Takeaway**: **A missing diagnostic line in a launcher verdict proves nothing. Read the test executable's full output before you conclude that a path was not reached.**
