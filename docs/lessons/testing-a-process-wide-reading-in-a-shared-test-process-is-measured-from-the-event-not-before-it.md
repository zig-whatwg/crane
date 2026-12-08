# Testing: A process-wide reading in a shared test process is measured from the event, not from before it

**Date**: 2026-12-07
**Lesson**: A test that reads a process-wide figure (the footprint, its high-water mark, the resident size) shares that figure with every other test of its batch and with the runtime. Compare the figure with a reading taken at the event it measures, never with one taken before the event: the rest of the process can move in between.

**Why**: A test executable runs its tests in batches in one process (tests/AGENTS.md). Whatever the earlier tests left counted in the process's footprint can be given back at any moment, and a sanitizer runtime adds its own memory. A margin chosen in a test run alone, where the base never moves, then measures the base's move as well as the event.

**What Happened**: perf_bench's proc.zig test "the kernel's high-water mark of this process's footprint" (queue 286) asserted that the interval mark after a 64 MiB spike was at least `before.footprint + 60 MiB`, where `before` was read before the spike's allocation. Under -Dsanitize-thread on macOS it failed in 3 of cdp2's 10 runs of tools-perf_bench, and the launcher called it ORDER-DEPENDENT. Replaying the three seeds with `--only-batch` failed 9 of 9; alone it passed. Readings at each step showed why. The earlier tests of the batch left the TSan process at 54-73 MiB. During the test's own 64 MiB allocation the runtime gave 22-41 MiB of that back, so the spike stood on a 32 MiB base. The mark (98 MiB) was right, and it was short of `before + 60 MiB`. The plain Debug build's base was 1.7 MiB in the same batches and never moved.

**Fix**:
1. Reproduce from the launcher's replay line: `--seed=S --batch=10 --only-batch=K` (with `--alone-runs=0` and `--sanitize-thread` where the failure was). In a scratch copy, print the figure at every step.
2. Read the figure at the event itself, here with the spike held. A reading never moves the kernel's mark, so the claim stays the same: after the free, the mark is still at least that level and the footprint is 32 MiB or more under it.
3. Keep the assertion that a wrong implementation fails: a `peak_interval` that read the current footprint is still 32 MiB under `held`.
4. Red: the seeds' batches at main (9 of 9 failed). Green: the same batches x10 and the test alone x30, TSan and plain (0 of 74 failed).

**Takeaway**: **In a test process shared with other tests and a runtime, a process-wide figure's base moves. Measure the event from a reading taken at the event, not from one taken before it.**
