# Testing: A guard read from freed memory hides a double free from a poisoning allocator

**Date**: 2026-11-29
**Lesson**: When the second free of a double free sits behind a guard (`if (!terminated or queued > 0 or busy > 0) return;`) that reads the already-freed object, every poisoning allocator keeps the bug silent. The poison makes the guard read garbage, so it returns early and the second free never runs. Only an allocator that leaves the freed block's old values intact while catching the double free makes it a crash: the bug-finding run's quarantine.

**Why**: SafeAllocator writes 0x55, a poisoning DebugAllocator 0xdd, and the Browser heap zeroes on free (0xdd in Debug). As a bool, 0x55 and 0xdd load as true; as a u32 counter, 0x55555555 and 0xdddddddd are greater than 0; zero is a false bool. Each one leaves the guard returning early. The read itself is no write after free, so SafeAllocator's bucket check never fires either.

**What Happened**: blobsrc1's 889f93304 made FileReader's `runStep` free the read operation on its way out, while both of its callers still called `maybeFree` after it. The bug-finding WPT runner aborted at FileReader.zig:351 (IndexedDB/nested-cloning-large-multiple.any.js), and 0b87726bf removed the callers' calls, with no red test. Lane blobsrc2 wrote tests/html/blobsrc2_file_reader_free_test.zig, which ends a read operation from every one of its tasks 32-64 times over. With 0b87726bf reverted, it passed 4/4 under the test allocators (red-B, chat.local).

**Fix**: Keep the unit test, which pins the lifetime paths at the fix, and take the red from the build whose allocator can see it (main's ruling: the bug-finding runner at the reverted tree). A free path that touches the object after freeing it is a bug whatever the allocator says: read the code for "free, then read" pairs rather than waiting for a crash.

**Takeaway**: **A use-after-free whose only access is a guard that early-returns on garbage is invisible to poisoning allocators; prove it with the quarantine run, and look for free-then-read pairs in review.**
