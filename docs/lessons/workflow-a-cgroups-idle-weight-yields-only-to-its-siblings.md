# Workflow: a cgroup's idle weight yields only to its siblings

**Date**: 2026-12-09
**Lesson**: CPUWeight=idle, and nice too, rank a process only against the other cgroups under the same parent. To make a build yield to a WPT run, both must live under one parent the user controls, with the build idle: here, the systemd user manager's app.slice. A build held "idle" in the user manager does not yield to a run left in an ssh session scope. Measure the share with two loops pinned to one core before relying on a weight.

**Why**: cgroup v2 schedules level by level. At each level the scheduler splits the CPU among the children of one parent, by their weights. A child's cpu.idle=1 lowers it only against its siblings. Its parent still gets its full weight one level up. On a Linux pool host the ssh sessions are root-owned scopes under user-1000.slice, beside the user manager (user@1000.service). Every crane-remote job was its own session scope, and the window keeper, and so every window it started, ran in its own session scope. So a WPT run and the CI runner (app.slice, inside the user manager) met at user-1000.slice at weight 100 each, whatever the CI unit's CPUWeight said. The same holds for nice: the zig shim's `nice -n 10` on Linux ranks a build only against processes in its own session scope, never against a WPT run in another.

**What Happened**:
- #13 (lane infra2) let a CI job run beside a window by setting the CI runner's unit to CPUWeight=idle. Its measurement passed (per-file p95 ratio 1.07, quiet against quiet 1.54) because the WPT run used under half the host, not because the weight held.
- Lane drain1, about to extend the mechanism to every lane build, probed server1 with two busy loops pinned to one core for 8 s:
  - a loop in an ssh session scope against an idle loop in a user scope: 70% / 30%;
  - two siblings under app.slice, one of them idle: 99.7% / 0.3%.
  Each loop was `taskset -c 31 bash -c '<count iterations for 8 s>'`; the idle one ran under `systemd-run --user --scope -p CPUWeight=idle`.

**Fix**:
- Every crane-remote job on a Linux host joins a scope in the build slice, `app.slice/app-cranebuild.slice`. The helper calls StartTransientUnit with its own pid through `busctl --user`. The shell keeps its state, so `eval "$cmd"` runs unchanged, and its children inherit the scope.
- Every window joins `app.slice/crane-window-<jid>.scope` the same way. The window, the build slice and the CI runner are now siblings.
- The keeper sets the whole slice to CPUWeight=idle with one set-property at a WPT window's drain, so running and later builds alike yield. It checks that cpu.idle reads 1 at every tick, and sets the slice back to 100 at the window's end.
- A build outside the slice holds the drain as before.

**Takeaway**: **A weight is relative to siblings: before trusting CPUWeight=idle or nice, check where both processes' cgroups meet (`/proc/<pid>/cgroup`), put both under one parent you control, and prove the split with two loops pinned to one core - a passing end-to-end measurement can pass because the host had spare CPU, not because the weight held.**
