# Workflow: A bare `wait` in a window script waits for the server it started

**Date**: 2026-12-01
**Lesson**: In a bash script that starts a long-lived helper in the background (a `perf_bench serve`, a `wpt serve`, a sampler) and later backgrounds the job it measures, `wait` with no argument waits for EVERY child - the helper included, which never exits - so the script hangs after its work is done; wait on the measured job's own pid (`job & JP=$!; ...; wait "$JP"`), and kill the helper before anything waits.

**Why**: bash's `wait` with no operands "waits for all currently active child processes". A server started with `&` early in the script is one of them for the script's whole life. Nothing fails, nothing prints: the last line of the log is the last thing the script did before `wait`, and the host stays held. On the pool that is a timed window that does not end - the keeper sees no CPU and no log line move, and every lane queued behind it waits.

**What Happened**: Lane leak2's profile window on chat.local (12-01, `profile-enqueue.sh`) started `perf_bench serve` in the background, ran its per-chunk instruction counts, then for each console ran `(echo ... | repl ...) &`, `sample`d it, and called `wait` to let the loop end. The tip's sample finished at 1:26 PM ET; the script then sat in `wait` on the server for two hours, holding chat.local - the cost bottleneck - until the integrator cancelled the window at 3:28 PM ET (est 10 min, "NOT MOVING"). Lane netthread1 hit the same trap the same day.

**Fix**:
1. Keep each background job's pid and wait on it alone: `cmd & LP=$!; ...; wait "$LP"`.
2. Kill a helper server as soon as its last client ends (`kill "$SP"`), before any wait.
3. Before queueing a window, dry-run the script with stub binaries (a `repl` that sleeps briefly, a `perf_bench` that serves forever) and confirm it exits by itself; give the window an honest `--est`.

**Takeaway**: **Never write a bare `wait` in a script that has started a server: wait on the pid you mean, kill the server first, and dry-run a window script to its exit before it holds a shared host.**
