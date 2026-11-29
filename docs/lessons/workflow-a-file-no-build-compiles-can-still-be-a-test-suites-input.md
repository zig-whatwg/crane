# Workflow: A file no build compiles can still be a test suite's input

**Date**: 2026-11-29
**Lesson**: Before ruling that a change to a data file cannot affect a gate, find what reads it: build.zig `addSuiteRuntimeInputs` lists the checked-in files the test suites open at run time.

**Why**: "It does not reach the product build" and "it cannot fail `zig build test`" are different claims. A unit test can read a committed file directly, `readFileAlloc("tests/wpt_0_1_worklist.txt")`, and fail on its contents. build.zig names those files as Run-step inputs so a change re-runs the suite instead of answering from Zig's cache. That list is the record of which files the suites read.

**What Happened**: lane gatefix1's brief (merge-gate follow-up 2b) said a lane change to the six WPT gate data files does not void the native-gate evidence, because those files do not reach the product build. The first half was right: no build compiles them in. But `addSuiteRuntimeInputs` makes the wpt_runner suites open four of them: the worklist, `wpt_build_differences.txt`, `wpt_handle_leaks_baseline.txt` and `wpt_handle_unsettled.txt`. Three tests read them: tests/wpt_runner/config.zig's worklist allowlist test, and build_compare.zig's "committed known-differences file parses" and "checked-in unsettled list parses ... only goes down". A lane edit to one of the four can turn `zig build test` red after the gates ran.

**Fix**: tools/merge_gate.zig `gate_data_files` records, for each file, whether a suite opens it (`suite_reads`). A lane change to one of them leaves the build evidence (smoke, cost pair) and the test-browser and wpt-runner builds standing. It voids the A/B and its bug-finding gate. For the four files a suite reads, it also voids `zig build test` and verify. Main confirmed it (12:56 AM ET).

**Takeaway**: **What reads a file decides which evidence its change voids. Grep build.zig's `addFileInput` / `addSuiteRuntimeInputs` and the tests' `readFileAlloc` before calling a file outside a gate's reach.**
