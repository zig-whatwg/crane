# Workflow: A fixed admission cap must be replayed against the measured stretch before it ships

**Date**: 2026-12-14
**Lesson**: "Admit fewer jobs per host and each finishes sooner" helps only if the host's throughput falls with concurrency. Fit the stretch per host and per co-runner count from the job log, and replay the cap with it, before shipping the cap.

**Why**: Three analyst reports recommended at most 2 heavy jobs per big Mac, because Mac jobs stretch 1.5-3x beside co-runners. But stretch is per job, and throughput is concurrency divided by stretch. The pool's own jobs.log, fitted per host and per class (tests: gate, verify, test; builds: the rest) for 0 to 5 co-runners, shows chat.local's builds at 1, 1.59, 1.83, 2.00, 2.16. Five jobs at once deliver about 2.3 jobs' worth of work, two deliver 1.25. On a leg already running near capacity, a cap of 2 gives up throughput.

**What Happened**: Lane schedd1's replay of 12-10..12-14 (the decision function, same arrivals):
- **Waits:** cap 2 gave 358 job-h against 175 for today's bash.
- **Turnaround:** 804 h against 747.
- **Memory alone (no fixed cap), never oversubscribed:** 720 h.
- **With the macOS merge train:** 545 h, -27% against today's bash, and the Mac leg's bound rose from 25.8 to 34.3 merges a day.
The integrator ruled memory-only admission as the default ([ruling schedd1-2]), and kept the cap as a parameter.

**Fix**:
1. Fit the stretch from the log: a job's time-weighted mean of co-runners, bucketed, fitted alternately with each key's alone duration (poolsched measured.zig). Split it by class: test suites stretch more than builds (2.73x against 2.00x at 3 co-runners on chat.local).
2. Replay the cap and the uncapped policy with that stretch, and compare turnaround.
3. Admit by memory, sized from what each build really runs (lesson debugging-a-reservation-formula-for-a-class-of-builds-charges-each-for-roots-it-never-compiles.md). Keep any count cap as a parameter.

**Takeaway**: **Throughput is concurrency over stretch. Fit both from the log and replay the cap before believing "fewer at once is faster".**
