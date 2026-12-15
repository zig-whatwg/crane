# Testing: A live-object count under load holds the entries a long frame adds - list the live objects by kind before blaming a leak

**Date**: 2026-12-14
**Lesson**: A test that counts a Browser's live platform objects (slab slots) counts the performance entries the timeline keeps for long frames too, and a loaded host makes frames long: before calling extra slots a leak or a late teardown, list the live objects by interface at the count, and leave out the kinds a frame's or a task's wall duration decides.

**Why**: Long Animation Frames (and long tasks, slow events) are time-gated by design: a frame of 50 ms or more gets a PerformanceLongAnimationFrameTiming entry, which the top window's performance timeline keeps up to the registry's maxBufferSize (200; src/dom/performance_timeline.zig). On a quiet host a test's frames are short and none is recorded; on a loaded one, any frame the host stalls is long. So a slot count that includes them is a wall-clock assertion in disguise - the count grows with the host's load, not with the code.

**What Happened**: GH #455: tests/html/winslot_slot_return_test.zig's hundred-navigation test failed once in a loaded full Linux run with 44 live slots against a bound of 41 (the first checkpoint's 25 + 16). Lane count1's first hypothesis was the event loop's deferred teardown, which runs in 4 ms real-time slices, still queued when the slots were counted; 80 starved runs (two CPUs, eight copies, four spinners) found no pending loop work at any count, ruling it out. A third census printed every checkpoint's live slots by `vtable.name` in 200 loaded runs: the normal count was 22, the tail reached 34, and every extra slot at 28 or more was a PerformanceLongAnimationFrameTiming entry (8 on average, up to 12) - never a Window or a Document. The flake's 44 was 22 of them. A red made it deterministic: a 60 ms task after each load put one entry per navigation in the timeline and failed the old count (43 -> 63 slots).

**Fix**:
1. At the count, print the live objects grouped by interface (`browser.scope.slab.iterateLive()`, `instance.vtable.name`), in a census under load, before any hypothesis about teardown or leaks.
2. Count what the claim is about: leave out the time-gated entries (PerformanceLongAnimationFrameTiming, PerformanceScriptTiming, PerformanceLongTaskTiming, PerformanceEventTiming) and print how many were left out.
3. Keep a red for a real leak (every old document kept alive) so the narrower count still fails on one.

**Takeaway**: **Before chasing extra live objects in a loaded run, list them by kind: a long frame adds a timeline entry by design, so a count that includes time-gated performance entries is a time bound in disguise.**
