# Testing: Arm a batch of weak test objects at once, and bound a slice by the records it runs, not by wall time

**Date**: 2026-12-02
**Lesson**: Two test assumptions failed in lane finpace1's gates.
1. "One collection queues the whole batch" is false for a batch armed one by one. Each object is only weakly held from its arm on, so the scavenges that making the rest starts collect the first ones, in collections of their own.
2. "A slice of 500 us takes under 2 ms of wall time" is false on a loaded host: a descheduled thread stretches the wall time, not the work.

**Why**:
1. `v8_Global_SetWeakFinalizer` makes the handle weak at once. Making the next 100,000 objects allocates, V8 scavenges, and every object already armed and unreferenced dies in that scavenge. Its record then carries an older collection than the batch's last ones. The finalizers' bound treats an earlier collection's records differently from the newest's: it looks at them whatever the budget.
2. The slices are bounded by a clock read every 8 records. A thread descheduled inside a slice comes back past the deadline, and the slice stops after at most 8 more records. Its wall time is long, but the records it ran are few.

**What Happened**: tests/v8/finpace1_paced_finalizers_test.zig.
1. The look test armed 100,000 objects one by one. On the gate hosts 72,000 of them were queued in earlier collections, the bound looked at all of them in the first look, and the test failed on time.
2. In verify mode (5 processes at once on chat.local) the binding-exit slice test failed 2 of 5 alone runs on `longest_in_script_ns < 2 ms`, with 20 us records.

**Fix**:
1. Hold the objects strongly while making them (the owned Global `v8_Object_New` returns), then arm them all at once (`Probe.hold`, `Probe.armHeld`). Nothing allocates between the first arm and the collection.
2. Check the precondition first: every waiting record is the newest collection's (`v8_Debug_FinalizerSlices` `latest_batch`, `older_waiting`).
3. Bound a slice by the records it ran. 500 us of 20 us records, with the clock read every 8, is at most 48 records. Keep wall-time bounds only where nothing else measures the property, and set them several times the budget.

**Takeaway**: **A weak arm takes effect at once: arm a test's batch after making all of it, or the batch spans collections. And a slice's contract is the work it runs, not its wall time on a shared host.**
