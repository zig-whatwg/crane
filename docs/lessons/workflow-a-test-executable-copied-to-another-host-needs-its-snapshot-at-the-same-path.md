# Workflow: A test executable copied to another host needs its snapshot at the same path

**Date**: 2026-12-14
**Lesson**: A Crane test executable loads its build's `crane_snapshot.bin` from the absolute path in the cache that built it. Copying the executable to another host without that file at the same path makes every run fail with `V8InitFailed`, and the launcher then waits out its 1100 s timeout per run. Before queuing a series of runs on a copy, put the snapshot at the path the executable names, and run ONE case by hand; a runs script stops at the first run that loads no page. A job's wall kill does not reliably end a launcher and test running inside a capped scope: after a wall kill, list the scope's processes and end the survivors by exact pid.

**Why**: The snapshot path is fixed at build time, so the executable carries no copy of the file it needs; nothing checks for it until V8 starts. Without a fail-fast check a series spends its whole wall budget on timeouts.

**What Happened**: Lane ce468 (2026-12-14) copied its test executables from server1 to server2 to count a crash rate on a second host (10 fixed and 6 base runs, interleaved). The snapshot was not on server2, so all 13 runs that started failed with V8InitFailed and each timed out after 1100 s; the job hit its 4-hour wall. The orphaned launcher and test survived the wall kill inside their capped scope and were ended by exact pid (3 processes).

**Fix**: Copy the snapshot to the same absolute path (sha256 checked against the build's), make the runs script stop at the first run with no page loaded, and re-queue. The wall-kill gap is tracked with the pool's other load-generator cleanup work.
