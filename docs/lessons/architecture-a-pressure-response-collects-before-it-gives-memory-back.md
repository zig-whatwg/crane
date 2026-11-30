# Architecture: A memory-pressure response collects first, then gives back what the collection freed

**Date**: 2026-11-30
**Lesson**: A critical memory-pressure response that relieves the allocator before it runs the garbage collection returns only the memory that was already free. Everything the collection frees stays committed until some later, slower reclaim.

**Why**: Crane's DOM lives in the Browser heap. When V8's critical collection finds a wrapper dead, the finalizer and the teardown drain free the node's State into the heap. The task's quarantine holds those blocks until the task ends, and only then do their spans become empty. The heap's idle reclaim decommits an empty span only once it has been empty for `decommit_age_ms` (1 s). So a relief that runs before the collection decommits nothing the collection produces. Chrome releases what a memory-reducing collection frees inside that collection: V8 15.7.112.43 `heap.cc` `ReleasePooledChunksImmediately`, and `cpp-heap.cc`'s sweep with `FreeMemoryHandling::kReleaseMemory`. Firefox purges jemalloc's dirty pages in a runnable that runs after the memory-pressure observers' collections (`AvailableMemoryTracker.cpp`, `nsJemallocFreeDirtyPagesRunnable`).

**What Happened**: `platform_events.zig`'s critical task ran `heap.relievePressure()` first, then `engine.notifyMemoryPressure(.critical)`, then the malloc release. Lane costfix1 found the cost bar's collected reading counting 4-6 MB of State spans that the forced collection had just emptied. Lane mempress1's red test made 20,000 detached elements, sent one critical event, and read the heap: the elements were collected, but 169 empty spans were still committed after the event (chat2, tree 7cd761b88).

**Fix**:
1. Split the response into two tasks on the window loop's one sink, posted in order. The first is the collection: V8 critical plus the teardown drain. The second gives the memory back: `heap.relievePressure()` (quarantine purge, every empty span of every partition decommitted at age 0), then the malloc release through its gate.
2. The first task's end purges the quarantine (`event_loop.zig` `endOfTask`), so the second task finds the collection's spans empty. Nothing is purged mid-task.
3. Test the effect, not the call: count the heap's empty spans after the event (tests/html/mempress1_pressure_response_test.zig).

**Takeaway**: **Order a reclaim after the work that produces the garbage: relieve -> collect returns yesterday's free memory, collect -> relieve returns today's. When the frees pass through a quarantine or a deferred queue, put the relief in a later task, after the purge.**
