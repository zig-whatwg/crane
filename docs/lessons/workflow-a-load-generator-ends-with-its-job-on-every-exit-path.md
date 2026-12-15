# Workflow: A load generator ends with its job on every exit path

**Date**: 2026-12-14
**Lesson**: Spinners started for a loaded run must end when the run ends, however it ends. That includes a child that stalls and never returns, which an EXIT trap does not cover. Bound every spinner with its own `timeout`. Bound the measured step with another. Run the whole job under a wall limit. Never start the load before a step that may wait for something the load itself slows.

**Why**: An EXIT trap fires only when the script exits. A child that stalls keeps the script alive, so the trap never runs and the spinners spin on. Several things can stall a child on a pool host:
- a build waiting for memory admission;
- a compile slowed by the very load the script made;
- a hung test.

A queued `job` (crane-pool.sh queue ... job) runs beside the host's builds and other lanes' gates. Its spinners count against all of them, and nothing else stops it.

**What Happened**: Lane flk453 (GH #453) queued a macOS "verify under load" job on chat.local. It started 16 default-QoS `while :; do :; done` spinners, set a trap to kill them on EXIT, then ran `zig build test-verify`.
- The tree had merged new main sources, so the build had to compile. The zig shim made it wait for memory ("build waits for memory ... an older waiter first") behind builds the spinners were slowing.
- The test-verify never got to run a test. The trap never fired.
- The spinners held chat.local at load 32 for 3 h 24 min, and other lanes' macOS gates stalled with it. One hit its 4 h wall. Another sat 3.5 h at 9% CPU.
- The integrator killed the job by exact pid.

**Fix**:
1. Build first, with no load: a filtered `zig build test` of the suites the run needs, so the loaded step only runs cached binaries.
2. Start each spinner as `timeout <seconds> bash -c 'while :; do :; done' &`, with a bound a little past the measured step's own.
3. Give the measured step a give-up of its own: `timeout <seconds> zig build test-verify ...`.
4. Run the whole thing as a crane-remote job with `--wall=<minutes>` (placement picks the host), not as an unbounded queued job.
5. Kill the spinners right after the measured step, and check by exact command line that none are left (workflow-starvation-spinners-make-a-pool-host-look-overloaded-run-them-in-a-window-and-check-they-ended.md).

**Takeaway**: **A load generator is bounded on its own, never only through its parent's exit: `timeout` on every spinner, `timeout` on the loaded step, a wall limit on the job, and the build done before the load starts.**
