# Testing: A release step's test must make it the only release

**Date**: 2026-12-09
**Lesson**: A test written to pin one release of a hold (a keep, a reference, a registration) stops pinning it as soon as another path also releases that hold later. The test still passes with the step removed, because the other release is enough for an end-state assertion ("collected after gc"). Before trusting such a test, remove the step and watch the test fail. If it does not fail, build the scenario so that the step is the only release.

**Why**:
- An end-state test asks whether the hold ended by the time of the count, not who ended it.
- A second release on another path, added later for another case, also ends the hold before the count. Nothing in the test notices.
- So the test stays green while the step it was written for can regress unseen. The gap is invisible until someone runs a drop-one probe.

**What Happened**:
- tests/html/kd1_cross_thread_drop_test.zig's RED "a SharedWorker of a frame removed while its start is reported is collected" was written by lane keepdrop1 (GitHub #136, 12-05) for SharedWorker's document-destruction step, `endKeepsIn`.
- On 12-07, GH #197's fix made `OwnerEnd.ended` (src/html/worker_host.zig) release the SharedWorker's keep when its shared worker ends.
- In that test the frame is the worker's only owner. Removing the frame closes the worker, and the worker's end releases the keep a few turns later.
- Lane flk2 (GH #232) disabled `endKeepsIn` as a drop-one probe while fixing the test's flaky wait. The test passed 8 of 8, at main's shape and at the fixed one.
- With `OwnerEnd`'s release also off, the test failed: live SharedWorker 1. So the test caught "nothing releases", but not a missing `endKeepsIn`.

**Fix**:
1. Run the drop-one probe for every release a test claims to pin: make the step a no-op (`if (true) return;`, never committed) and run the test. A pass means another path covers it.
2. List the other releases (grep the hold's release function's callers: here `release_keep` in worker_host.zig, `OwnerEnd.ended` and `SharedConnect.finish`) and build the case where none of them can run. Here the parent page joins the same shared worker, so removing the frame leaves the owner set non-empty, the worker never ends, and only the document's destruction can end the frame's keep ("kd1 GUARD: ... whose worker lives on for the parent").
3. Probe again: with `endKeepsIn` off, the new GUARD must fail.
4. When the worker keeps running at the count, count through WeakRefs, not by walking the slab. The worker's thread makes and frees objects of the same Browser, and `SlabAllocator.forEachLive` is only for when no other thread does.

**Takeaway**: **A green end-state test proves that something released the hold, not that the step under test did. Drop the step and watch the test fail. If it does not fail, build the case where that step is the only release.**
