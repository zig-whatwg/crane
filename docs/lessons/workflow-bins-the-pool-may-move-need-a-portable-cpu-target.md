# Workflow: Bins the pool may move need a portable CPU target

**Date**: 2026-12-05
**Lesson**: A binary frozen on one pool host with the default (native) CPU target can be run by crane-pool on another host with an older CPU. There it dies on an illegal instruction, and a binary whose fatal path does not exit then holds that host for hours.

**Why**: `zig build <step>` with no `-Dcpu` targets the build host's own CPU. `crane-pool.sh wpt <mirror>` runs on the open host with the most free runner tokens, and the mirror's `<mirror>-bins` follow it there. Nothing checks that the frozen binaries can run on that host's CPU. The release consoles are built `-Dcpu=apple_m1` for exactly this reason (memory "Perf CPU target apple_m1"), but a lane's measurement bins built with a plain `zig build gc-bench` or `zig build wpt-runner` were not.

**What Happened**: Lane keepdrop1 froze a base and a tip `gc_bench` and `wpt_runner` on chat3 for its same-list live counts and its `leaks --atExit` runs. When chat3 was in another window, crane-pool placed the measurement on chat.local (Apple M4 Pro). The base `gc_bench` logged only "Illegal instruction at address 0x101fef8ec". Its fatal path then spun at 100% CPU in state R for 3 h 28 min (208 min of CPU) and never exited. That blocked another lane's cost window from starting, and the integrator found it. No per-cycle figure was printed.

**Fix**:
1. Build every binary a pool run may execute with `-Dcpu=apple_m1` on macOS (`zig build wpt-runner -Dcpu=apple_m1`, `zig build gc-bench -Dcpu=apple_m1 -- 1 1`), as the consoles are. Otherwise run it only on the host that built it.
2. Bound every measurement run with a watchdog that kills the run's own pid past a timed limit and says so. Time a first short run before the rest.
3. Queue 254 owns the gc_bench fatal path that spins after SIGILL; queue 255 owns making the pool refuse to move non-portable bins, or demanding a portable target.

**Takeaway**: **A frozen binary is only as portable as its CPU target: build pool-run bins `-Dcpu=apple_m1`, and never start a long measurement without a bound that kills it by pid.**
