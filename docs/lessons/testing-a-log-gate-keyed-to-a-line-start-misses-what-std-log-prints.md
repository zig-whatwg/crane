# Testing: A log gate keyed to a line's start misses what std.log prints - test the counter on the line the product writes

**Date**: 2026-12-03
**Lesson**: A gate that counts a report by the text a line STARTS with never sees that report when the product prints it through std.log, which puts `<level>(<scope>): ` in front of every message; feed the counter's test the exact line the product writes, not a hand-made fixture.

**Why**: The bug-finding gate (tests/wpt_runner/build_compare.zig `LogFindings.scanLine`) counted the counts' violations only when a line, trimmed of spaces, started with `refcount: `. In a WPT run the counts print a violation as an error log of scope `.refcount`: `violate` with no ledger calls `log.err("refcount: ...")`, and the ledger's `.log` mode, with no report function (the runner sets none), does the same. The line the log holds is `error(refcount): refcount: ...`. The counter's unit test fed it `refcount: node 0x1 has 2 parents`, a line no Crane build writes, so the test passed and the gate counted nothing.

**What Happened**: Lane docnet1 (queue 152) was adding the node-document net's warning to the same counters. Reading how each counted line reaches the log - the warning is `log.warn` of scope `.node`, so it carries `warning(node): ` - showed that the refcount counter's prefix test could not match any refcount line a run prints. The integrator ruled it a gate failure to fix in the same batch (ruling docnet1-2); its red test fed the counter two `error(refcount): refcount: ...` violations among the counts' diagnostics of the same scope (`document freed:`, `dying trees:`, a leaked reference's continuation lines) and found 0 for 2.

**Fix**:
1. Match the message after the logger's prefix: `refcountViolation` accepts `refcount: ` at the line's start (a report function's bare line) or after `(refcount): ` (std.log's).
2. Match a message by its own text, not its position, when the prefix carries no information the counter needs (`freed_node_document_warning`, matched anywhere in the line).
3. The test's input is a line copied from the product's own format string with std.log's prefix, beside the same scope's lines that must NOT count.

**Takeaway**: **Before trusting a log counter, find the call that prints the line and write the test with that exact line, logger prefix included: a fixture typed by hand tests the counter against a log nobody writes.**
