# Testing: A real-time guard on a chain of disk writes measures the disk - guard a stall

**Date**: 2026-12-11
**Lesson**: A settle-wait whose guard bounds the whole wait ("the page's promise settles within 120 s") is right when nothing in the chain waits on the host. When each step is a durable write (an fsync), the chain's length is the disk's latency times the step count, and the guard measures the host. Restart the guard each time the chain moves (here, each job handed to the storage sequence), so that it fires only on a stall: an answer lost, a job that never ends, a sequence held for good.

**Why**: With a profile directory every Cache Storage and IndexedDB operation is a job on the Browser's storage sequence, and kit/sqlite commits each one with synchronous=FULL: an fsync. A disk under write load gives an fsync seconds. On ext4 an fsync waits for the journal's commit (the verify process sat in `jbd2_log_wait_commit`), and that commit carries the other processes' writes too, so one test's fsync pays for the host's builds. A test with 40 commits in a row therefore takes 40 fsyncs, however correct the code is, and a fixed total guard turns that into a failure. Lane flakes9 had already replaced a count of event-loop turns with this real-time guard (testing-a-wait-counted-in-event-loop-turns-is-not-a-time-bound.md): it was the right move, but it still bounded the total.

**What Happened**: GH #406. prof1_cache_api_persistence_test and prof2_storage_sequence_test failed with error.NeverSettled in a Linux test-browser gate, where the suite took 521 s instead of about 3 s, and passed alone.
- Lane flk9 added scratch timestamps (never committed): each storage-sequence job (posted, ran, how long), kit/sqlite's open, BEGIN and COMMIT, and every step of the page. It ran the two tests on server2 beside its builds.
- 3 dd conv=fsync writers: 0 of 24 failed. 6 writers + 32 busy loops: prof2's "a worker's IndexedDB transactions and the page's commit ... side by side" failed 4 of 8.
- In every failing 120 s the sequence had run 25-29 of the test's 40 commits. COMMIT took 114-119 s of the 120 s: 4.3 s each on average, up to 12.7 s. The chain moved to the last second, and the page's 10 ms poll saw every answer. Nothing was lost or late.
- Host-level load was enough to reproduce it. There was no ordering to force, so holding one thread back (testing-a-wait-helper-that-returns-at-its-first-look-leaves-the-events-it-would-have-drained.md) was not needed.
- The same timelines showed a product cost outside the guard: a fresh profile's Browser.init created three sqlite stores on the Browser's thread, 84-106 s under that load, inside the launcher's 300 s per-test bound. It was filed as #408 for the stores' owner, not worked around in the test.
- Trap: the launcher keeps only the last 40 lines of a failed test's output (tools/test_launcher/report.zig `tail_lines`), so a timeline printed one event per line lost its start. Ending each event with " ;; " instead of a newline kept the whole timeline as one line.

**Fix**:
1. One helper, tests/browser/profile_page.zig, waits for the four profile-store test files. `awaitAnswerWithin` restarts its guard whenever `StorageSequence.postedCount()` moves: each operation of the page's chain posts its job once the one before it has answered, so the count stops only when the chain does. A Browser with no profile directory has no sequence, and there the guard bounds the whole wait.
2. Red first, in-file and deterministic (prof2_storage_sequence_test), with a 2 s guard:
   - a page that settles at 6 s while a pacer thread hands the sequence a job every 50 ms: the old total guard failed it with error.NeverSettled, the stall guard answers it;
   - a page whose caches.keys() waits behind a held sequence still fails with error.NeverSettled once 2 s pass;
   - a profile-less page that never settles fails at 2 s.
3. Green under load on server2 (3 writers + 16 busy loops, six series side by side, beside other lanes' gates at load 40-105): 355 runs and 0 failures. prof1 passed 151 of 151, prof2's worker test 98 of 98, and the three new cases 106 of 106. The run walls reached 252 s: the chain now takes as long as the disk needs, and the guard fires only on a stall. The series was stopped before 200 runs per test because it was slowing other lanes' gates on the shared host.

**Takeaway**: **When every step of a wait is a durable write, a guard on the total measures the host's disk: guard the time since the chain last moved, so that the guard catches a stall and nothing else.**
