# Architecture: A hold is put under the lock that removes its holder, and let go after the removal

**Date**: 2026-12-06
**Lesson**: When requests are held for a session whose entry lives in a list several threads read, put each hold with the list's lock held, and on the session's disable, detach or end remove its entry under that lock first and let go of its holds only after; any other order leaves a window in which a hold is made that nothing ever lets go.

**Why**: Lane cdp2 batch F3c2b (GH #87) moved a page session's Fetch patterns onto its context's WorkerDoor, so a dedicated worker's thread can hold the worker's requests for the page's session (Chrome holds them there: tmp/probes/cdp2/probe7.mjs). Three threads now meet at one hold: the worker's thread makes it, the devtools thread decides it, and the Browser's thread runs Fetch.disable or the session's end. Letting go of the session's holds is a sweep of the tables. A sweep run while the entry is still in the list misses the hold another thread makes a moment later, after the sweep has passed its table. The worker's thread then waits in that request (a synchronous XHR, an importScripts) for good, and the session's later continueRequest is refused because Fetch is no longer enabled.

**What Happened**: The plan wrote the entry on the Browser's thread and let go on the devtools thread at Fetch.disable. Its pre-step ran before the Browser's thread removed the entry, so a worker could hold a request in between. A request held there would hang the worker. This was caught at design time (refinement R1, approved with [ruling cdp2-6]). The three-thread stress test (tests/devtools/f3c2b_dedicated_fetch_interception_test.zig 14) races a Browser-thread Fetch.disable against a held fetch and against a synchronous XHR the worker's thread waits in, under TSan.

**Fix**:
1. One lock order, stated at the lock: the door's mutex, then a table's (WorkerDoor.mutex comment). The worker's thread takes the door lock, picks the holder, puts the hold in its table (putLocked) and sends requestPaused before it lets go.
2. Every path that ends a session's interception calls `fetch_interception.disablePage`. Fetch.disable and the session's end on the Browser's thread, and its detach on the devtools thread, all do. It removes the entry under the door lock, then lets go of the session's holds in every dedicated worker of its tab (`letGoWorkerHolds`, through a registry of the door's running relays).
3. The devtools thread's early let-go at Fetch.disable stays as a speed-up. It is never the only release: the Browser's thread's removal releases again, after the entry is gone.

**Takeaway**: **For a hold that names a holder another thread can remove: put the hold under the lock that guards the holder's entry, and on every disable or end remove the entry first, under that lock, then release. Make every removal path release, and race the release against a new hold in a TSan stress test.**
