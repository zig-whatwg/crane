# Debugging: A load-dependent cost is decided on a deterministic mix with per-agent collector counts, not on live sites

**Date**: 2026-12-14
**Lesson**: When a change may cost CPU only under some loads (here: smaller V8 heap ceilings for later agents), live sites cannot decide it. A deterministic synthetic mix, run in interleaved rotated rounds with every agent's own collector counts and a control that turns only the suspect off, decides it in one short pass.

**Why**: Live sites serve different content per run and per IP (one site's DCL went from 14-31 s to 0.3 s between runs; within the base alone the DCL sum ranged 18.7-39.5 s), and a shared host's load moves CPU time by more than the effect being looked for. A page's own collections are a better signal than its timing, but only if every agent is counted: worker agents are where a ceiling rule bites first, and a harness that samples only the window agent cannot see them.

**What Happened**: Lane oom422's first run spent a night of four-Browser live-site runs on whether its cage-budget start rule slowed pages: DCL sums 70-76 s on the tip against 42-60 s on the base, CPU +50-90% in two of four tip runs, window full-collection counts equal. It disproved two hypotheses and escalated. The second run built one scratch harness for both trees (the base and the tip with a test-only switch for the rule):
- four Browsers in one process, Browser 0 started alone so it is the process's first agent;
- six identical data: pages per Browser at the same time (known MiB kept, promoted-then-dropped and churned, a DOM, 0-3 dedicated workers each);
- a scratch per-isolate recorder in the adapter logging every agent's whole-life full and minor collections and pauses at its end (window and worker);
- process CPU from getrusage; four rounds rotated (base, tip, the approved alternative, and the tip's machinery with every start at the engine's default as the control).
In ten minutes it showed: the control equal to the base (the machinery costs nothing), the tip +19% CPU with +40% full collections on Browsers 2-4 only (the ceiling is the cost, through V8's growing factor), and the approved alternative +56% with a worker killed. Live runs afterwards showed the tip within noise of the base.

**Fix**:
1. Build the harness once for both sides; switch variants with an environment variable read in scratch code, so the tip's variants share one binary.
2. Count per agent, workers included, from inside the engine adapter (a GC prologue/epilogue recorder logged at agent end), not from the page.
3. Make the work identical across Browsers and start them together; then the first agent against the later ones is a within-run comparison that cancels host load.
4. Add a control that keeps the new machinery but removes the suspect input (here: every start at the default ceiling under a huge test capacity).
5. Run the test executable under the launcher directly, not through `zig build test-<suite>`: the build step also runs the suite's other executables, which inherit the environment and write into the same log. A launcher rerun (log_err, crash) rewrites the harness's per-run files - keep each process's output apart, and pass `--alone-runs=0` when a rerun would overwrite evidence.
6. Keep the build out of the timed loop: the pool's memory ledger can hold even a cached build for longer than a short timeout, which then ends with no output.

**Takeaway**: **Decide a load-dependent cost on a deterministic, interleaved mix with every agent's own collector counts and a control that removes only the suspect - live sites then only confirm the size.**
