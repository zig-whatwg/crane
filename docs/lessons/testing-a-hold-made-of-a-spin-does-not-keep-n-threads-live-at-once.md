# Testing: A hold made of a spin does not keep N threads live at once - count them

**Date**: 2026-12-03
**Lesson**: A test that claims "N things at once on N threads" must hold each thing until every thread has its own and the comparison is made; a short spin before the release lets the first workers end before the last ones start, and the test then compares things that never lived together.

**Why**: Spawning a thread costs tens of microseconds, and a worker that reserves, records and spins 1,000 times lives about as long. The main thread starts the workers one after another, so the early ones finish while the late ones are being started. Anything a finished worker gave back (an address, a slot, an id) can go to a later one, and the test reads that as two live things sharing it.

**What Happened**: tests/html h1_browser_heap_test "8 heaps at once on 8 threads are disjoint" failed once at `expect(a != b)` in a loaded Linux gate (GitHub #95), and 5-7 times in 20 under ThreadSanitizer weeks earlier, where the reading "the hold is too short" was written down but never measured. Lane flakes7 stamped each worker's reserve and release in one atomic sequence and ran the 8-thread part in a loop on server1: in 20,000 plain runs all eight heaps were live at once in ONE run (most runs: 2 at once); its one equal pair had sequential lifetimes. Under ThreadSanitizer, which skips the random placement hints so the kernel hands a released address back first, 2,000 runs never had all eight live and gave 15 equal pairs, none of them live together. Debug's graveyard of 4 released reservations did not help: eight workers release more than four.

**Fix**:
1. Each worker counts itself reserved (or failed) with an atomic add, then waits on a flag.
2. The main thread waits until the count is N, compares while all N are live, then sets the flag and joins (a `defer` sets it and joins even when an assertion fails).
3. Before deciding "real bug or test", measure: stamp the lifetimes, loop the part thousands of times, classify every collision as both-live or sequential, and record the most-live-at-once histogram.

**Takeaway**: **"At once" is a claim about lifetimes: hold every thread's resource until all N exist and the check is done - a spin is a guess, and a histogram of how many were really live is the proof.**
