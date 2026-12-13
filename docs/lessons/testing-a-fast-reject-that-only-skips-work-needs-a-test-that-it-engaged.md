# Testing: A fast reject that only skips work needs a test that it engaged

**Date**: 2026-12-13
**Lesson**: An optimization that only skips work leaves every result the same whether it runs or not. The ancestor filter, a cache or a fast path are examples. A correctness test and a Debug cross-check pass even when the optimization never engages. So its red test counts how often it engaged on a page built for it, such as the rejections, hits or bytes taken, and asserts that count is above zero. Then time it with the feature on and off in the same release binary.

**Why**: A cross-check that runs only when the fast path fires checks nothing when it never fires. The same goes for an A/B of pass counts and a style diff, since all three compare results, and results do not move. The only signal left is the wall time, and that is measured late, after gates have been spent on a no-op.

**What Happened**: Lane load119's (iv) ([ruling load119-34]) added Blink's SelectorFilter to the step-16 update walk. `resolvedStyleIn` set the filter when the lineage index was `lineage.items.len - 1`. The lineage list holds the element first and its ancestors after it, so that index is the document element. During a walk the document element's style is already cached, so no candidate was ever filtered. The batch passed both native gates, a 0-loss A/B with its bug-finding gate, leaks and a correctness test of the selector hashes. Then the release walk on the saved espn.com copy took 81.0 ms against main's 79.7 ms (wpt-results/lanes/load119/walkab-7047a6968). The red test counted the rejections in Debug builds (Rare `ancestor_filter_rejections`) and read 0 for 199 candidates that should have been rejected. Fixed to index 0, one binary with a measurement-only switch walked in 14.1-15.1 ms with the filter on and 78.0-78.1 ms with it off. Every element's computed style hashed identically on and off.

**Fix**:
1. Give the optimization a Debug-only counter of the work it skipped. Put it where a test can read it, as engine.zig's Rare `update_walk_visits` and `ancestor_filter_rejections` are, and write the red test to assert the count on a page where it must engage.
2. Before the expensive gates, time it with the feature on and off in one release binary. A scratch environment switch is enough, and it is never merged. Then diff its results on and off, which shows it changes nothing.
3. Keep the Debug cross-check that matches every rejected candidate anyway: it catches a wrong reject, but only once the counter shows that rejects happen.

**Takeaway**: **A fast path that only skips work passes every correctness check while doing nothing: its red test asserts that it engaged (a count above zero), and its first timing is on/off in the same binary.**
