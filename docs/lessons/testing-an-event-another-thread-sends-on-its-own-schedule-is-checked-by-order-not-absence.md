# Testing: An event another thread sends on its own schedule is checked by its order, not by its absence

**Date**: 2026-12-07
**Lesson**: When a test drives a Browser on its own thread, an event the Browser sends at its next rendering update (or any step it schedules itself) can arrive before the test first looks. Asserting that it has not arrived yet is a race. Wait for the step, then assert the order: a flush made inside the script comes before whatever the script did after it, and the scheduled step's flush comes after.

**Why**: The C host's evaluate returns when the script's answer reaches the test thread. The Browser thread goes on meanwhile: at its next rendering opportunity it runs "update the rendering", and the DevTools DOM agent sends the slots' pending DOM.distributedNodesUpdated there (Blink: the lifecycle update -> probe::DidPerformSlotDistribution). Whether that happens before the test drains its messages depends on how the two threads are scheduled. A quiet host almost never shows it; a starved test process does.

**What Happened**: cdpd1_slot_read_flush_test "Slottable.assignedSlot ... ignores unrelated hosts" (queue 287) mutated two shadow hosts, read assignedSlot under one, and asserted the other host's update was absent until a later settle. stylerecalc1's loaded macOS gate found the extra "distributedNodesUpdated 12 [U]" after the script's "attributeModified 13". Replaying its seed's batch at main with scratch prints gave 0 of 30 quiet, 0 of 30 at utility QoS and 1 of 30 at background QoS. The failing run printed the rendering update before the test's "run returned"; every passing run printed it after. The closed-shadow-root test had the same check. Forcing the losing schedule (a settle before the first look) made both fail every run: batched 0/10, alone 0/5.

**Fix**:
1. Reproduce with timeline prints on both threads (the test's "run returned" and "drained", the agent's flush), at background QoS (`taskpolicy -c background`) to starve the test.
2. Settle (`requestAnimationFrame` then a task), so the scheduled step has run, then check everything since the action in one list.
3. Read the property from the order. Nothing scheduled runs inside the script's task, so a flush at the read comes before the attribute the script set after it, and the rendering update's flush comes after it. The list also shows the second host's update arrived exactly once.
4. Prove it under both schedules: the old check with the losing schedule forced fails every time; the new one passes 60 of 60 at background QoS.

**Takeaway**: **Never assert that a Browser-thread event has not arrived yet: settle past the step that sends it and assert where it falls in the order.**
