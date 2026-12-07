# Workflow: A cancelled window leaves its out dir - re-queue it with --out-exists=move-aside

**Date**: 2026-12-06
**Lesson**: A wpt_ab window that is cancelled after it starts has already created its `--out` directory, so the same command queued again fails its input check when its turn comes ("<out> exists: an earlier run's records would be read as this A/B's") and loses its place again; re-queue a cancelled window with `--out-exists=move-aside` (or remove the partial out dir) and repeat the dry run at re-queue time.

**Why**: wpt_ab refuses an existing `--out` by default (`--out-exists=refuse`), so a partial run's records cannot be read as the new run's. That is the right default for a mistake, but a window cancelled by someone else (the integrator, a nightly hold) leaves exactly such a partial directory - here `ab-base/` from the one minute it ran. The dry run that passed before the first queueing proves nothing about the re-queue: the directory did not exist then.

**What Happened**: Lane stylerecalc1 batch 3 queued a FULL A/B (15,126 files) on server1 after a dry run passed at 9:10 PM ET 12-05. The window started at 1:49 AM ET 12-06 and main cancelled it a minute later so the 2 AM nightly could build. The lane re-queued the same command at 1:52 AM ET. Its turn came at 4:51 PM ET, after fifteen hours in the queue, and it ended in the same minute with rc 2 on the leftover `ab-ef2bdb803/ab-base`. The partial directory was removed, the dry run repeated (checks passed 4:53 PM ET), and the window re-queued with `--out-exists=move-aside`.

**Fix**:
1. When a window of yours is cancelled after its start, look at its `--out` before re-queueing (`crane-pool.sh on <mirror> 'ls <out>'`).
2. Remove the partial directory, or add `--out-exists=move-aside` to the command so any later cancellation cannot do this again.
3. Run the exact command with `--dry-run` again and queue only after `== checks passed`.

**Takeaway**: **A dry run checks the inputs at the moment it runs; anything that touches the window's out dir afterwards (a cancelled start) voids it - re-queue a cancelled A/B with `--out-exists=move-aside` and a fresh dry run.**
