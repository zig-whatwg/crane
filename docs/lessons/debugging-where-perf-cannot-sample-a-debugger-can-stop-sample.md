# Debugging: Where perf cannot sample, a debugger that launched the process can stop-sample it

**Date**: 2026-12-11
**Lesson**: On a pool host where `perf record` opens no events, launch the console under lldb and stop it on a fixed interval through lldb's Python API, reading the thread's stack at each stop. Compare two builds only with the same sampler, interleaved, and check each run's stop count before reading its shares.

**Why**: server2 runs with `kernel.perf_event_paranoid = 2`. Counting works there: linperf1's perf_bench counter opens user-space instruction counts with `inherit`, and the lesson testing-instruction-counts-carry-between-hosts-time-does-not.md measures with it. Sampling does not. `perf record -g` fails with "Failure to open any events for recording", even for `-e cpu-clock:u -- sleep 1`, and seccomp is off. The cause is not confirmed. The likely place is the sampling path itself (the `perf_event_max_sample_rate` limit, or perf's mmap ring buffer for sampled events on this kernel), not the permission to count. Changing it needs root, and a lane does not ask for that to profile. lldb is installed there, and Yama's `ptrace_scope = 1` lets a process trace its own descendants. A debugger that LAUNCHES the console is its ancestor, so it may stop the console and read its stacks.

**What Happened**: Lane load119 needed the before/after share of style work on techcrunch.com and theguardian.com for three mechanisms (GitHub #119, [ruling load119-6]). The macOS `sample` tool had given the earlier shares, but the Mac pool was full, and main asked for the same measurement on Linux for both consoles. `perf record` failed as above. The script below (tmp/load119/kit/lldb_sample.py, kept with the evidence in wpt-results/lanes/load119/profile-lldb-1410152fb/) does the following:
1. Launches the release console asynchronously, passing every signal through. V8's WebAssembly trap handler takes SIGSEGV, and a debugger stop on one would freeze the page.
2. Every 100 ms it stops the process, writes the `crane-browser` thread's frames in `perf script` shape, and continues.
3. It polls the process state with `listener.GetNextEvent` and short sleeps. A blocking 1 s event wait cut the rate to one stop a second.

It took about 4.7 stops a second. Three interleaved 30 s runs per side gave 367-424 stops per side and site, which was enough to show the class split going from 5.4% to 0% and the CSS image walk from 20.4% to 13.7%. Two base runs stalled inside lldb at 3 and 6 stops: the 120 s timeout ended them. Pooled with the others, they would have halved that side's sample count. They were found only by counting `cpu-clock` lines per run file, and were taken again.

**Fix**:
1. Check the host first (the lesson debugging-only-an-ancestor-can-read-a-hung-process-and-age-does-not-make-one.md): `cat /proc/sys/kernel/perf_event_paranoid`, `perf record -e cpu-clock:u -- sleep 1`, `command -v lldb`.
2. When perf cannot record, run `lldb --batch -o "command script import lldb_sample.py" -o "sample_run <repl> <url> <seconds> <interval_ms> <out>"` with the same interval for both consoles, the runs interleaved base, tip, base, tip.
3. Count the stops in each run file before pooling. Take again any run far under `seconds * stops_per_second`.
4. Report the result as SHARES OF STOPS, and say so. The page does not run while it is stopped, so a stop-sampled share says where the thread is, not how long a load takes. Load times come from the timed comparison, never from these samples.

**Takeaway**: **A process's own launcher may stop it and read its stacks where `perf` may not sample. Stop-sampling is a fair before/after only with the same sampler on both sides, interleaved, with each run's stop count checked - and its numbers are shares, never times.**
