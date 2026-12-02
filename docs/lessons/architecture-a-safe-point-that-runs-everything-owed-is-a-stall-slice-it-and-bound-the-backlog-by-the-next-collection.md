# Architecture: A safe point that runs everything owed is a stall - slice it, and bound the backlog by the next collection

**Date**: 2026-12-02
**Lesson**: Moving work out of a collector to "the agent's next safe point" (lanes v8up b6/b7) made the work legal, but every safe point still ran ALL of it: one binding exit after a scavenge ran 65,400 dead Blobs' finalizers in about 13 ms. Give each safe point a budget and a pacing gap, the way Chrome's C++ heap finalizes on the mutator, and bound what may wait by the next collection, not by a count.

**Why**: A collection decides how much work its first pass queues, not the safe point that runs it. A young collection of a page that makes and drops small wrapped objects finds tens of thousands dead at once, so "run what is owed" at the first binding exit puts the whole batch inside whatever script is running. Chrome never does that (V8 15.7.112.43): its sweeper finalizes on the mutator only in slices of at most 500 us when an allocation needs memory (src/heap/cppgc-internal/object-allocator.cc:265) and in posted non-nestable tasks of at most 5 ms (sweeper.cc:1448, IncrementalSweepTask), and it finishes what is left before the next full collection marks (src/heap/heap.cc:1868-1874, :2243-2245). That last rule is the memory bound: the backlog never outlives the next collection.

**What Happened**: Lane stalls1 measured the stalls of the blob, streams, fetch and timers perf rows as the drain (v8_wrapper.cpp `runQueuedFinalizers`, about 195 ns a record; 35-38 ms of blob.slice's 131 ms of samples). Lane finpace1 made every drain a slice:
- 500 us at a binding's return into script, then none until 0.5 ms has passed. The window measured 1 ms against 0.5 ms (main's ruling finpace1-4): at 1 ms blob.slice's steady memory read 77.7 MB against main's 58.7, at 0.5 ms 55.8. The queue lets 32 exits pass between looks at the clock, and a new batch (`Owed.batch`) ends the wait at once;
- one slice of at most 5 ms after the event loop's platform tasks, and the loops keep turning while finalizers wait;
- full drains at requested collections and memory pressure.

The bound needed no count of records or bytes. Each queued record carries the collection that queued it (FinalizerList: runs of (collection, count) beside the five-word record). The first safe point after a later collection runs every older record whatever its budget. So at most one collection's dead objects wait past the next collection, and lane v8up b6's 300,000-Event loop keeps its 168 MB bound.

**Fix**:
1. Every drain takes a budget. Read the clock every few records (8 at about 195 ns each), never per record.
2. Pace the in-script slices only after a slice that RAN OUT OF TIME, not after one that ran out of runnable records. A callback's slice that left records waiting for depth zero must not delay the depth-zero exit that can run them (tests/v8/finalizer_binding_exit_test.zig's nested-callback cases).
3. Make the pacing check cheap on the hot path: a skip counter on the host's queue, reset by a bit the collector stores. The adapter is asked only every N exits.
4. Bound the backlog by collections. Records of an earlier collection than the newest run unbudgeted at the first safe point. Count them afresh per record, because a finalizer may end a realm, whose cache takes its records off the lists.

**Takeaway**: **"Later, at a safe point" is half a design. Say how much one safe point may run, how the next is paced, and what forces a finish. The collector's own cycle is the natural bound: nothing a collection found dead outlives the next collection.**
