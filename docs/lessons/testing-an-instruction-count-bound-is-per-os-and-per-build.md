# Testing: An instruction-count bound is per OS and per build - measure both before you set it

**Date**: 2026-12-14
**Lesson**: A test that bounds work in retired instructions (tests/support/instruction_count.zig) needs its bound from a measurement on each OS and in each build it runs in: macOS's count is the process's with the kernel's work in it, Linux's is user space only, and a ThreadSanitizer build multiplies Crane's own code by up to 18 times and V8's uninstrumented code by 1.

**Why**: The two counters are not the same quantity. Linux's perf_event_open counter (`instructions:u`, the calling thread and the threads it starts afterwards) counts user-space instructions only. macOS has no public per-thread counter (thread_selfcounts and PROC_PIDTHREADCOUNTS are private SPI, absent from the SDK headers), so the helper reads proc_pid_rusage's `ri_instructions` for the whole process - every thread, and the kernel's work for the process: a page map or unmap by the testing allocator is counted there and not on Linux. A ThreadSanitizer build turns each load and store of Crane's code into a call into the TSan runtime, but V8 is a prebuilt that TSan does not instrument. None of this is visible from the code: only a count tells.

**What Happened**: Lane count1 ([ruling count1-1]; the user: "tests shouldn't be checking time, they should be checking instruction count") converted every work claim in tests/ from a time bound to a count. Every converted test first ran with its bound at 0, so that it failed and printed its count (the launcher keeps a failing test's output only - docs/lessons/testing-a-passing-cost-test-prints-nothing-record-the-green-numbers-on-purpose.md), plain and TSan, on server2 (Linux x86-64) and chat3 (macOS arm64). Plain Debug counts, Linux / macOS:
- the memory storage backend's write 96,304 / 1,137,559 (12x: the testing allocator's maps are the kernel's work on macOS), a scan of 100 items 14.9 M / 190 M;
- two regular expressions stopped at V8's backtrack limit 98 M / 108 M - within 10%, the work being V8's own;
- an idle event loop's 300 ms wait 6.5 M / 10 M (Linux: this thread only; macOS: the process, the idle worker included).
Under ThreadSanitizer the storage counts were 18x (Linux) and 10x (macOS), the idle wait 12x and 7x, a finalizer look 6x and 3x, and the regular expressions 1.0x. A single "TSan factor" of 8, the first guess, would have failed the storage tests in every TSan verify.
One work claim was time-paced in the product itself: finpace1's look at waiting finalizers ends when its 500 us slice runs out, so its count depended on the CPU's speed. The test's slicing knob made it deterministic: with `in_script_ns = 0` a look ends at its first look at the clock, after a fixed 8 records, whatever the host.

**Fix**:
1. Run the converted test with its bound at 0 on both OSes, plain and under -Dsanitize-thread, and read every count from the failures.
2. Set the bound per OS (about ten times the plain count for an order-of-magnitude guard), or assert a ratio of two counts of one build where the claim is about scaling (crt1: 1,000 Text nodes against 10; runner_allocator: late batches against early).
3. Scale an absolute bound with `instruction_count.budget` (tsan_factor 25 covers the 18x measured), and write the measured counts beside the bound.
4. Where the product paces work by time, drive its knob to a fixed amount of work before counting it.

**Takeaway**: **Count, don't time - but a count is per OS and per build: macOS counts the process and its kernel work, Linux the thread's user space, and TSan multiplies Crane's code (up to 18x) but not V8's; measure all four before setting a bound, or assert a ratio.**
