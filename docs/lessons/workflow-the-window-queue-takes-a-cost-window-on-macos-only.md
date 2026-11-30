# Workflow: The window queue takes a cost window on macOS only; a Linux pair goes as a short window

**Date**: 2026-11-30
**Lesson**: `crane-pool.sh queue` refuses a window of kind `cost` on a Linux host (pool-wq.sh sets need=macos for it), and `perf_bench window` refuses a non-chat.local host and non-apple_m1 consoles; a Linux cost pair is queued as kind `short` and runs the window's steps by hand.

**Why**: The 3% bar is judged on chat.local's memory pass with macOS malloc settings; a Linux pair is evidence, not a gate (docs/performance.md "perf_bench on Linux"), so the tools only know how to run the bar's own pair.

**What Happened**: Lane cost1 (11-29) had to measure allocator hardening B1/B2/C on server1 (audit report B M5). Its first Linux window was refused at queueing ("every cost window (perf_bench) needs a macOS host"); it re-queued as a short window running `perf_bench run` D and M passes and `perf_bench cost` from a script (.cost1/linwin.sh).

**Fix**: For a Linux pair, queue `--kind short` with an honest `--est`, run `perf_bench run` (D, then M with --collected, no malloc env on glibc) and `perf_bench cost` yourself, and dry-run the script first. Say in the report that its memory verdict is evidence only.

**Takeaway**: **A Linux cost pair is a short window running perf_bench's steps by hand - the cost kind and `perf_bench window` are the macOS bar's alone.**
