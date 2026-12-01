# Testing: A cause check that reads a stack must keep the whole stack

**Date**: 2026-12-01
**Lesson**: A test that names a failure's cause by finding a file in its recorded stack must record enough frames to reach that file from the deepest place the failure can happen. Otherwise an unrelated change that moves allocations turns a known cause into an "unknown" one.

**Why**: An out-of-memory sweep fails the i-th allocation of each round. Which allocation is i-th is a property of the whole tree, not of the test. Add one allocation anywhere on the path and every round lands somewhere else. A round that used to fail a shallow allocation (a struct `create`) now fails a deep one (a hash map's growth, six frames down), and the frames the cause check needs fall off the end of a fixed-size buffer.

**What Happened**: iframe_policy_container_oom_test classifies the blocks a sweep leaves. A block counts as the queued traceChild wrap-failure leak only if its round's failing stack passes through `protocol_tracing.zig`. CountingAllocator kept 12 frames per stack. Lane frames1 gave every srcdoc document a navigation timing entry, which moved the sweep's allocations. Round 67 then failed inside WrapperCache.setConstructed's `cache.put` -> HashMap.grow:
- That stack is exactly 12 frames from `allocate` to `relevantWrapper`, so `protocol_tracing.traceChild` was frame 13.
- The test reported the known leak's AbortController as "1 of no known kind or cause" and failed with BrowserLeftMemory, on Linux and macOS.
- The diff had added no leak.

**Fix**:
1. Read the failing round's stack and count its frames against the buffer size.
2. Raise the depth past the deepest path: `site_frames` went from 12 to 24. The FailingAllocator's own trace holds 16 frames, so the induced failure is now kept whole (134406666).
3. Check that the same block now classifies: 10 runs alone and one in its batch on each OS, all "AbortController 1 ... 0 of no known kind or cause".

**Takeaway**: **Size a stack buffer for the deepest path to the frame you match on, not for the paths you saw when the test was written: allocation-indexed sweeps move with every change in the tree.**
