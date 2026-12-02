# Architecture: A traced hold no trace reaches is emptied, though script holds its value - settle in the slot, or hold strongly before it leaves

**Date**: 2026-12-01
**Lesson**: When native state keeps a promise capability (or any value) as a traced hold of its owner instead of a strong handle, the hold survives a full collection only if the owner's trace reached it in that collection. Script holding the promise does not keep the hold: the hold slab's sweep empties every cell no trace stamped. So every moment the capability is out of its owner's traced set before its settle - taken out of a list, handed to a reaction, between "settled" and "released" - is a window where a collection silently turns the settle into a no-op and script's promise never settles.

**Why**: Crane's traced holds (engine.TracedHold, and since lane leak2 a traced PromiseCapability or IteratorRecord) are V8 TracedReferences in the agent's hold slab. V8 reports a traced reference's death to nobody (TracedHandles::ResetDeadNodes), so the adapter stamps each cell where it is traced and writes every unstamped cell empty in the collection's pause (v8_wrapper.cpp, "the agent's hold slab"). The stamp, not the object's reachability, decides. Blink has no such window: its resolver is a Member of a garbage-collected object that the C++ stack keeps (Oilpan scans it) wherever the steps hold it.

**What Happened**: Lane leak2 (queue 34, batch 2, ruling leak2-2) made a stream's pending promises traced members of their owners - the reader's read requests and [[closedPromise]], the writer's [[closedPromise]] and [[readyPromise]], the WritableStream's write, close and abort requests, the TransformStream's [[backpressureChangePromise]], its controller's [[finishPromise]] - and ReadableStream.from's iterator record. Designing it, four windows had to be named one by one (lesson "a rescue that roots a tree covers windows a trace must name"):
- ReadableStreamFulfillReadRequest removes the request, then its chunk steps make a result object and resolve with it - resolving with an object reads `then`, which runs script and can collect; a close or an error takes the whole list out and runs each request's steps in turn;
- the pending abort request leaves the stream for the reaction that waits on the abort algorithm's promise;
- write and close requests were cleared from their slot before they were settled;
- js.Deferred's `settled` flag is set before the engine settles (as alreadyResolved is), and the capability is released only after - resolving can allocate reaction jobs, so a collection can come in between.
tests/v8/leak2_traced_capability_test.zig shows the first half directly: a capability kept traced that no owner traces reads empty after a full collection while `globalThis.p` still holds its promise, and resolving it then leaves `p` pending.

**Fix**:
1. engine.keepPromiseCapabilityStrong: the capability holds its promise strongly again (Globals - no JavaScript heap allocation, so no collection in between); a request taken out of its list is made strong before any request's steps run (`holdRequestsStrongly`), and so is the abort request handed to its reaction.
2. Where the settle runs no script, settle in the slot and clear it after (write, close and abort requests) - an unobservable reorder.
3. js.Deferred's shared cell records `released` beside `settled`; the owner's trace marks the capability until it is released, through the settle that ends it.
4. Every slot an owner's trace reads is cleared BEFORE the Deferred in it ends - a trace in a later collection would read the freed cell.

**Takeaway**: **A traced hold lives by its owner's trace, not by the object's reachability: before trading a strong handle for one, list every moment the hold is outside its owner's trace before it is used for the last time, and for each either keep it in the traced slot until it is used or make it strong before it leaves.**
