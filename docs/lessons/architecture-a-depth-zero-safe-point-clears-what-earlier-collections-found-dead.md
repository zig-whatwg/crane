# Architecture: A depth-zero safe point clears what earlier collections found dead

**Date**: 2026-12-03
**Lesson**: Once the agent has passed a depth-zero safe point after the collection that found a wrapper dead, its finalizer may run wherever a fresh one may, inside callbacks too. Prove it from the order of two events on the agent (that collection, then that safe point), not from how or when the object was made.

**Why**: The fresh rule lets a finalizer run at a binding's return into a callback's script only when its object was made after the innermost callback began, because every frame below was suspended before the object existed. Everything older waited for depth zero, because a native frame below the callback might hold its object raw. But that covers a frame only while it can still be on the stack. Take a depth-zero safe point X after the collection E:
- every DOM-algorithm frame that was on the stack at E has returned by X;
- the frames still there at X hold nothing X may not finalize, since X may run any record;
- every frame pushed after X began after E had found the object unreachable from anything traced.
So from X on, running the finalizer anywhere is as safe as running it at X.

**What Happened**: Lane finpile1's census of streams.enqueue-read (wpt-results/lanes/finpile1/c1/) found ~570,000 dead ReadableStream, controller and reader wrappers, all from the previous workload. One mark-compact queued them. The page reached depth zero ~46,000 times (its async loop's reader.read()), so "inside callbacks nothing can run" was not the cause. The cause was throughput:
- the pull() callback's exits judged every record "old" and could run none of them, while only the depth-zero slices drained;
- ~200 ms later a collection that queued 3 records triggered the bound, and the rest ran at once (probe-free: 236,000 records in 52 ms in one launch).
With the cleared rule, the callback's slices ran 245,000 of them too, and the finish fell to 150,000 records in 34 ms in the same kind of launch. The rest was duty: at the 0.5 ms pacing gap the slices take half the time. With the gap at 0.25 ms (ruling finpile1-2) the pile drained before the next collection in 3 launches of 3 (lane finpile1's window, wpt-results/lanes/finpile1/v1/: worst pause 35-54 ms at main, 1.06 ms), and the peaks were unchanged level for level.

**Fix**: `IsolateData::cleared_epoch` (v8_wrapper.cpp, ruling finpile1-1).
1. v8_Isolate_RunQueuedFinalizerSlice (the depth-zero step, never beneath a running finalizer) records the collection serial.
2. v8_Isolate_RunFreshFinalizers runs records of that serial or earlier without asking stamp_of: first those an earlier look set aside, then the unlooked ones. The budget, the pacing and the bound are unchanged.
3. Pumps and forced drains clear nothing. An event-loop spin can pump inside a DOM algorithm, and a requested collection's drain can be asked from one.
Tests: tests/v8/finpile1_cleared_finalizers_test.zig (R1-R3).

**Takeaway**: **A safety argument about "no frame below can hold it" can come from WHEN the frames could have held it. Once a depth-zero point has passed since the collection, no frame that could hold the object is left. Keep the allowlist: with no such point since the collection, the default stays old.**
