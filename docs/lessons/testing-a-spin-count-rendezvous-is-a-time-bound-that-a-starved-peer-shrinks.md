# Testing: A spin-count rendezvous is a time bound that a starved peer shrinks - census shapes must starve one side, not both

**Date**: 2026-12-14
**Lesson**: A wait bounded by a count of `Thread.yield` spins gives up after that count times the cost of one yield, and a yield is cheap only while the spinner's CPU has nothing else to run. So the wait fails when the thread it waits for is starved and the spinner is not. A census that starves both threads on the same CPUs makes every yield hand the CPU to the load, which stretches the bound, and it can never reproduce the failure. Starve one side, leave the spinner a free CPU, and measure how much of each bound every wait used.

**Why**:
- On Linux, `sched_yield` returns at once when nothing else is runnable on the spinner's CPU. Measured on server1 (x86-64): about 110 ns per spin, so 20,000,000 spins came to about 2.2 s of wall time.
- When the CPU is shared with busy loops, each yield runs one of them. In the same test, on 2 CPUs beside 6 busy loops, the spinner made 85 spins in 928 ms. The bound grows with the load, so a test starved on both sides passes.
- A loaded host is rarely even. During a full test run, one thread can have a free CPU while the other's wake-ups wait behind runnable work, and that uneven case is the one that fails.
- A count of spins is a count of work. The tests rule (tests/AGENTS.md, "Tests check instruction counts and events") keeps wall time for give-ups only, and counts work in instructions and order in events. A spin bound is neither: it is a time limit set by how often the scheduler lets the spinner run.

**What Happened**: GH #466, lane flk466. tests/html/inst2_instances_registries_test.zig's two-Browser test failed once in a loaded full Linux `zig build test`, printing "Browser A failed with TheOtherBrowserFailed". The test returned A's error before it printed B's, so B's own cause was lost. It passed alone twice.
- **Census 1** starved both sides on the same CPUs: 2 CPUs beside 6 busy loops, 1 CPU beside 3, and 4 CPUs beside 6. It ran 1,333 runs with 0 failures.
- **The trace.** A build that was never merged stamped each step's wall time and thread CPU time, plus the spins or turns each wait used (lesson testing-stamp-each-step-with-its-threads-cpu-time-to-tell-starvation-from-a-wait.md).
  - Quiet: A's setup took 237 ms, 218 ms of it CPU time in one script. B spun 2.2M of its 20M in that time, at 110 ns a spin.
  - With the test on 3 CPUs and 4 busy loops on 2 of them, B's spinning thread had the free CPU and A's threads shared theirs with the loops. In one run B used 6.2M of 20M spins (31%), while A's setup took 732 ms on 239 ms of CPU.
  - Every other bounded wait used under 5% of its bound: B at the last meeting point 4.6%, A's spins under 1%, and every fixture `waitFor` 2-4 turns of 500.
- **The cause.** B gives up when a starved A takes about nine times its quiet setup while B's spins stay cheap. A then passes meeting point 1 on B's arrival count and fails at meeting point 2 with TheOtherBrowserFailed. That is the issue's exact output.
- **The forced red and green.** Two scratch builds, never merged, made A's setup 15 s longer. Step 1's spin rendezvous failed with "Browser B: TheOtherBrowserNeverArrived" and "Browser A: TheOtherBrowserFailed". Step 2's futex rendezvous passed 15 of 15 runs.

**Fix**:
1. Report both threads' errors, each with its error return trace printed on its own thread, and return the error of the side that did not merely stop because the other one failed.
2. Wait on an event. One futex word holds the arrivals in its low bits and a failed bit on top, so every arrival and every failure wakes the waiter, and no wake is lost between a look and the wait. Wall time is used only as a `give_up.Deadline`, checked between waits.
3. To census a two-thread wait, starve one side and not the other. Pin the test to N CPUs and the busy loops to N-1 of them, so that the waiting thread takes the free CPU. Record each wait's share of its bound: the bound closest to its limit under that load names the candidate cause. Then delay the starved side on purpose; that forced delay is the red.

**Takeaway**: **A spin-count rendezvous is a time bound that a starved peer shrinks; census shapes must starve one side, not both. A count of spins that only an even load reaches makes a census pass, so measure how much of each bound the waits used under uneven load, and force the delay to get the red.**
