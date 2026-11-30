# Testing: A red test that fails before its subject runs proves nothing - check its precondition first

**Date**: 2026-11-28
**Lesson**: Before reading a red run as "the bug is there", check that the test failed at the assertion its name is about and not at a setup expectation, and make setup assertions name what they check.

**Why**: A test's red run is evidence only for the assertion that failed. A test whose setup quietly differs from the situation it is written for fails at the precondition, or passes the precondition and then fails for a different reason, and still looks red - the fix then goes green against a test that never exercised it.

**What Happened**: Lane loaf1's first input-task red test ("a click dispatched while an earlier task's frame waits for its rendering update") meant to open a frame with `browser.evaluateScript(... requestAnimationFrame ...)` and then click. The red run failed - but at `expect(hasActiveFrameTimingInfo(document))`, the setup line: evaluateScript runs no script entry point, so no frame was ever open. The rewrite opened the frame through dom.frame_timing directly (recordTaskStartTime, then recordTaskEndTime with a rendering update coming) and failed where it should, at `blocking_duration_ms >= 9`. Later in the same lane a diagnostic red ("the iframe's task sees the parent's armed frame") came back red too - but its recorded answers showed no armed frame at all, which disproved the hypothesis; the red was a test bug (completed frames not filtered by the document they were queued to).

**Fix**:
1. Read the failing line of every red run: it must be the assertion the test is named for.
2. Put the facts the test assumes in assertions of their own (a frame is open; the callback ran) so a wrong setup fails at a line that says so.
3. For a diagnostic, record the intermediate answers in the failure message (expectEqualStrings on a built string): the values can disprove the hypothesis even when the test is red.

**Takeaway**: **A red test has to fail for the reason it names: check the failing line, assert the setup's facts, and let a diagnostic's recorded values disprove its own hypothesis.**
