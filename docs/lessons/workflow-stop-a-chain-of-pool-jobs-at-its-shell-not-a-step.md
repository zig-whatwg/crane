# Workflow: Stop a chain of pool jobs at its shell, not one of its steps

**Date**: 2026-12-04
**Lesson**: Killing the crane-remote process of one step of a background chain (`job1; job2; job3`) starts the next step at once. To cancel the chain, stop its shell first (TaskStop on the background task), then any step already placed, by exact pids on the host.

**Why**: The chain is one shell running its steps in order. A step that exits, killed included, returns control to the shell, which starts the next one. A started crane-remote job also runs DETACHED on its host, so stopping the local process leaves that remote job running.

**What Happened**: Lane queuetask1 cancelled two queued chains (a Linux freeze-freeze-gate chain and a console-console chain) to re-run them at a new tip. It killed each chain's running step. Each shell then started its next step within a second, and one of those reached chat.local and started a release build there before it was found and killed: its tree, plus two orphaned `zig build-lib` children of the killed build runner.

**Fix**: TaskStop the chain's background task (its whole shell). Then, for any step whose log shows "job pid N on <host>", list that host's process tree for the mirror (`ps -Ao pid,ppid,command | grep crane-caches/<mirror>`) and kill the exact pids, orphans included. Check that the mirror's lock is gone.

**Takeaway**: **A chain of pool jobs is cancelled at its shell first. Killing a step only advances the chain, and a placed step keeps running on its host until its own pids are killed.**
