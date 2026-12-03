# Workflow: merge_gate asks again after a changed test file, and a failed build compare needs `bug-gate *`

**Date**: 2026-12-03
**Lesson**: Two things merge_gate refuses that a lane can plan for. First, a test file changed after a gate voids that gate's test-browser, wpt-runner and test-verify evidence on both OSes; docs and main's own files do not. Second, when wpt_build_compare prints "build compare: FAIL", the gate as a whole needs a `bug-gate *` ruling, even when every NEW difference line already has a ruling of its own.

**Why**: merge_gate accepts evidence from an older tree only when the difference is docs, gate data or main's changes to files the lane does not touch. A test file "needs its own run". Its bug-finding check (tools/merge_gate.zig, the `!g.build_compare_pass` branch) asks for a ruling per NEW line, and then also for the whole-gate `*` whenever the compare did not pass. A FAIL caused by NEW lines alone is still a FAIL.

**What Happened**: Lane flakes8's full gate showed that an existing test pinned the behaviour the lane's ruling replaced (tests/html/hyperlink_abort_transport_test.zig). The lane rewrote the test, ran `zig build test` again at the new tip, and verified only that one file. merge_gate refused 16 items: test-browser and wpt-runner on both OSes, verify for the other three changed test files, and the A/B's NEW lines. After a re-gate of test-browser, wpt-runner and verify over all four files on both OSes, and rulings for each NEW line, it still refused one: "bug-finding gate failed: ... build compare: FAIL: needs a `bug-gate *` ruling". That cost a third round trip to the integrator.

**Fix**:
1. When a test file changes after the gates, re-run in one job per OS: test-browser, wpt-runner, and test-verify (plain and -Dsanitize-thread) over EVERY changed test file of the branch, not only the new one. `zig build test` at the earlier tree still counts if only docs and main's files differ.
2. When the A/B's bug-compare ends "build compare: FAIL", ask for the NEW-line rulings and `bug-gate *` in the same message. Quote the compare file to show that its FAIL lists only those NEW lines.
3. Run `~/crane-bin/merge_gate --lane=<lane> --tip=<sha> --evidence=<dir> --held=tmp/plans/held-files.md` yourself before the merge report, and send its REFUSED lines in one message.

**Takeaway**: **A changed test file re-opens test-browser, wpt-runner and verify on both OSes, and a failed build compare needs `bug-gate *` on top of its per-line rulings: ask for both at once, and run merge_gate before you report.**
