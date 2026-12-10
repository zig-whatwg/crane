# Workflow: a cgroup's idle weight yields only to its siblings, and even then it does not protect a WPT run's timing

**Date**: 2026-12-09
**Lesson**: CPUWeight=idle, and nice too, rank a process only against the other cgroups under the same parent. A build held "idle" in the user manager does not yield to a WPT run left in an ssh session scope. And even with both correctly placed as siblings, with the build idle in every sample, a full-worklist WPT run beside two cold builds had its slow files' p95 rise 1.5x and a new TIMEOUT. A weight decides who gets a CPU thread that both want. It does not stop an idle build from using the other hardware thread of a runner's core, the package's power and clock, or the caches. Before relying on a weight for a timed run, measure the timed run itself beside the load, with a quiet run on each side.

**Why**: cgroup v2 schedules level by level. At each level the scheduler splits the CPU among one parent's children by their weights, and cpu.idle=1 lowers a child only against its siblings; its parent still gets full weight one level up. On a Linux pool host the ssh sessions are root-owned scopes under user-1000.slice, beside the user manager (user@1000.service). Each crane-remote job, and the window keeper with every window it starts, ran in its own session scope. So a WPT run and the CI runner (app.slice, inside the user manager) met at user-1000.slice at weight 100 each, whatever the CI unit's CPUWeight said. Likewise the zig shim's `nice -n 10` on Linux ranks a build only inside its own session scope.

Placement is not the whole story. The server1 host has 16 cores and 32 hardware threads, with a 5.1 GHz single-core boost. Idle-weighted builds run on every hardware thread the window does not take. In a burst they took 20-28 cores while the run's latency-bound files (most time waiting on the wpt serve and timers, about 2-15 cores of their own) shared cores and a lower all-core clock with them.

**What Happened**:
- #13 (lane infra2) let a CI job run beside a window by setting the CI runner's unit to CPUWeight=idle. Its measurement passed (p95 1.07 against a generation-vs-quiet 1.54) with a CI build that mostly used 1-2 cores.
- Lane drain1, extending it to every lane build, probed server1 with two busy loops pinned to one core for 8 s. Each loop was `taskset -c 31 bash -c '<count iterations for 8 s>'`; the idle one ran under `systemd-run --user --scope -p CPUWeight=idle`.
  - A loop in an ssh session scope against an idle loop in a user scope: 70% / 30%.
  - Two siblings under app.slice, one of them idle: 99.7% / 0.3%.
- Measurement D (12-09 10:38 AM ET; full worklist, 16 runners, the window in an app.slice scope, two cold builds idle in a sibling slice):
  - status: no change outside intermittents, no new TIMEOUT, timers equal;
  - timing: per-file p95 1.23-1.26, against a quiet spread of 1.03.
  - The wpt serve had been restarted before the window joined its scope, so it ran in a session scope - the non-sibling case.
- Measurement D2 (12:52 PM ET) put the serve inside the window's scope, confirmed in 24 of 24 samples. cpu.idle=1 held in 24 of 24.
  - timing: p95 1.54-1.57, against a quiet spread of 1.05-1.08 (three quiet runs, before and after);
  - status: navigation-timing/prefetch-transfer-size-executor.html went OK -> TIMEOUT, which no quiet run showed;
  - where: the slow files sat where the builds peaked (deciles 4, 5 and 7 of the run, p95 1.5-2.4).
- So the placement was not the cause. The idle builds slowed the run through what a weight does not divide.

**Fix**:
- Builds beside a window by weight were dropped ([ruling drain1-9]): lane builds still drain before a WPT window.
- #13's CI job beside a window was reverted the same day: the CI slot holds every window's drain again, like any build slot, and a keeper that starts sets the runner back to CPUWeight=100.
- A design that bounds the builds' share of the hardware - a CPU quota (cpu.max) on a build slice during a window, or windows that use the whole host - is queue 374, and is trusted only after the same measurement.
- Placing processes for a weight needs:
  - every process in a scope under one parent you control: StartTransientUnit with the process's own pid through `busctl --user` keeps its shell state;
  - `/proc/<pid>/cgroup` checked for both sides;
  - the split proved with pinned loops.

**Takeaway**: **A weight is relative to siblings, so first check where both processes' cgroups meet. Even among siblings, an idle weight leaves a timed run sharing cores, clock and caches with whatever fills the rest of the host: judge "idle beside a window" only by the timed run measured beside that load against quiet runs on both sides, never by the weight or by an end-to-end pass taken while the load happened to be narrow.**
