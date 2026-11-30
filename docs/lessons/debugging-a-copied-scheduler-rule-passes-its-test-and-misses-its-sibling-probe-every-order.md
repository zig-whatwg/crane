# Debugging: A copied scheduler rule can pass the upstream file and still miss one of its cases: probe every order

**Date**: 2026-11-29
**Lesson**: A first prototype of Blink's idle model passed the upstream file's two flaky subtests 10 of 10 times. The lane's probe copy showed one of the two still failing 7 times in 10, because the prototype copied the short idle period after a frame but not the fence that keeps later requests out of it.

**Why**: The upstream file's pass rate depends on timing, and the case the prototype left open needed a frame to land between two iframe loads. That rarely happened in the upstream page and often happened in the lighter probe page. A pass count over the upstream file measures the page's timing as much as the rule. A probe that records each case's mechanism (when the callback ran, how long it had left, which timeline got the entry) measures the rule.

**What Happened**: Lane idleattr1's prototype 8055d0d53 allowed any idle request to start a period in the window between a rendering update and the next refresh. In the sibling subtest, the first iframe's reveal frame runs, the second iframe loads inside that window, and its load handler asks for the idle callback before asking for its own reveal. The prototype started the period anyway, so the idle task again ended with a frame coming. Blink's IdleHelper::StartIdlePeriod inserts a fence (`InsertFence(kNow)`) when the period starts, so a task posted later waits for the next period. Prototype v2 485cc6514 admits only the windows that asked before the frame ended: the probe went to the iframe 20 of 20 times and the upstream subtests passed 10 of 10.

**Fix**:
1. Keep a probe copy of the flaky subtests that records the mechanism, not just pass or fail, and run it beside the upstream file in every comparison (here tests/wpt/crane/idleattr1-loaf-idle-probe.html, read from the runner's result stream).
2. When borrowing a browser's scheduling model, copy the admission rule (which work an already-started period accepts) along with the period's bounds.
3. Pin each order the test encodes in its own unit test (the sibling order is its own red test, 77ee29d27).

**Takeaway**: **A green upstream count is not proof of a fix for a timing-dependent test. Measure the mechanism in every case it covers, and copy the fence with the period.**
