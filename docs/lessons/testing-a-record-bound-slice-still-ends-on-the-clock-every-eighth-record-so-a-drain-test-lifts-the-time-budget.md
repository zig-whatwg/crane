# Testing: A record-bound slice still ends on the clock every eighth record, so a drain test lifts the time budget

**Date**: 2026-12-03
**Status** (2026-12-15, lane flk510, GitHub #510): "max_records = 1 and 2 are safe" below holds only when one collection queued everything that waits. Once the bound has run a record of an earlier collection, the slice reads the clock before the newest batch's FIRST record, so even two records of two collections depend on the host: [a slice that forced an older record reads the clock before the newest batch's first one](testing-a-slice-that-forced-an-older-record-reads-the-clock-before-the-newest-batchs-first.md).
**Lesson**: A test that expects "N finalizers ran" from a slice - at the default budget after a fixed number of exits, or with `max_records = 10` - tests the host's speed, because the slice also ends at its time budget.

**Why**: `drainFinalizers` and the callback look (v8_wrapper.cpp) stop a slice at `in_script_ns` (500 us), reading the clock every `kSliceClockEvery` (8) records after the first, and a slice that ran out of time paces the next one by `gap_ns`. 200 plain finalizers take about 3 us each in a Debug build on a Mac mini: about 168 fit in 500 us, so "the first depth-zero exit runs all 200" fails without any load. `max_records = 1` and `2` are safe (the record bound is checked before the clock at record 1 and 2); `max_records = 10` is not (the clock is read at record 8).

**What Happened**: GitHub #102. tests/v8/finpile1_cleared_finalizers_test.zig failed "expected 200, found 168/160/136/..." in three lanes' gates. On chat2 the old binary failed 45 of 64 runs of the two tests with 8 launchers and 8 CPU burners beside it (32 of them again when run alone); the numbers were the budget, not a race.

**Fix**: Where the claim is "depth zero MAY run them", set a budget no scheduler spends (`in_script_ns = task_ns = 3600 s`, `gap_ns = 0`, `skip_exits = 0`) and assert the whole queue ran and `queued() == 0`. Where the claim is "ten a slice", add the same budget so `max_records` is the only end. Tests about the budget itself (the pacing gap, the 5 ms task slice, the forced bound) keep the defaults and assert in records, with an upper bound only.

**Takeaway**: **Before asserting a count after a drain, ask which of the slice's two ends fires: take the clock out when the test is about ordering or permission, keep it when the test is about the budget.**
