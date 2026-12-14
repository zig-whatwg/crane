# Debugging: A census ring dumped at the failing read traces a loaded flake

**Date**: 2026-12-13
**Lesson**: To trace a flake that shows only under load, record timestamped events from every thread into a process-wide ring, and dump the ring only when the process makes the failing read. Then only the failing runs print, and each one prints the exact order that failed. Two tasks one thread posts back to back can reach another thread's loop in two different turns, and a zero-delay timer can run between them.

**Why**: A flake that needs load (here 16 concurrent repeat series on one host) cannot be studied with a debugger or with prints on every event. A debugger moves the timing. Prints on every event cost tens of thousands of lines per round and still do not say which run failed. The question is narrow: in the failing run, which thread did what, in what order? The failing read itself is the trigger. Nothing else knows that this run is the bad one.

The order mattered because of how Crane's window loop takes cross-thread posts. It takes what other threads posted at two steps of its turn: step 2 (`takePosted`, into the task queue) and step 3b (`runPosted`, run at once). It takes a snapshot each time. The service worker job thread posted Install step 12.1's statechange ("redundant") and 12.2's installing = null as two `sink.post` calls. Both were made under the manager's lock, but the sink has its own mutex, so a snapshot could fall between them. A zero-delay window timer's task is queued at the `setTimeout` call (lane loadpath1). So a 0 ms timer armed by the statechange's reaction was already queued when the next turn appended installing = null behind it.

**What Happened**: crane/sw1-install.https.html "an install event whose waitUntil() promise rejects fails the installation" failed in about 1 run of 30 to 160 under load and never alone (GH #419). The scratch census build was a 4,096-entry ring of `{ns, thread token, what, a, b}`. It recorded entries at the job thread's posts, the page loop's two snapshot steps, each delivery's start, lock and end, the statechange, and the `installing` getter. The ring was dumped once per process, when the getter returned the ServiceWorker object whose redundant statechange had already run. Round 1 had 6 failures in 160 runs, and 3 of the 5 failing series dumped. (The other 2 missed the trigger: the scratch global that held "the redundant worker" was written by the service worker's own thread too.) Every dump showed the same order:

```
+3973us job   posted 105 (statechange redundant)
+3973us page  take-step3b a=1          <- snapshot of one task
+3977us job   posted 200 (installing := null)
+3987us page  statechange-fire
+4035us page  take-step2 a=1           <- installing := null behind the 0 ms timer's task
+4042us page  get-installing a=1       <- the stale read
```

The source reading had predicted a different sub-step: the timer polled at step 4. The trace showed the timer's task already queued at the `setTimeout` call. That was another case of "a rule found in the source is a candidate until the trace shows it".

**Fix**: Chrome, Firefox and Safari all clear the registration's slot before the worker's statechange (Chrome: `ServiceWorkerRegisterJob::CompleteInternal` calls `UnsetVersion` before `Doom`; Safari: `SWServerJobQueue::didFinishInstall`; Firefox: content `UpdateStateInternal`). Crane now posts 12.2 before 12.1, as its Clear Registration step 4 already did for the active worker ([ruling sw419-1]). With the slot's task posted first, no snapshot can show the statechange without it: the sink and the drain are FIFO. The Crane test now reads `registration.installing` inside the statechange listener, not after a 0 ms timer.

To build such a census:
1. Use a scratch detached worktree that is never merged. Keep a process-wide ring with an atomic index, and record entries with `platform.monotonicNow()` and `platform.currentThreadToken()`.
2. Add one `note()` per step whose order you doubt, on every thread involved, including both ends of each cross-thread post.
3. Dump once, at the read that fails, matched by identity (an object pointer). Clear the match when the expected update lands, so a later object at the same address cannot trigger it.
4. Run the loaded reproduction with each series' stderr in its own file, and grep for the dump.

**Takeaway**: **Trigger the trace on the failing read, not on time or volume: only bad runs print, and each prints the exact order. And two posts from another thread are two snapshots' worth: a task one thread posts after another can land in the next turn, behind work the first task's reactions queued.**
