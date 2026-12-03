# Workflow: A window script that hard-codes its mirror waits forever under another owner

**Date**: 2026-12-03
**Lesson**: A queued window's command must run its WPT jobs as the window's owner, so a script that sets `CRANE_POOL_MIRROR` itself never starts its run when a different mirror owns the window.

**Why**: The window keeper closes the host for the window's owner, and `crane-measure.sh` starts a full run inside a closed window only for that owner. It reads the run's mirror from `CRANE_POOL_MIRROR`. The keeper exports the owner there for the window's command, but a script that assigns `CRANE_POOL_MIRROR=<name>` on its own command line overrides it. The run then reads as a stranger: crane-measure prints "the full run starts when the host opens" and sleeps in 15 s steps. The host opens only when the window's command ends, and that command is the one waiting.

**What Happened**: Lane pub13 queued generation 242's sweep on server1 as owner w5-l (its warm build slot), running `tmp/remote/gen-sweep.sh` unchanged. That script ran both of its sweeps with `CRANE_POOL_MIRROR=main-sweep`. It had worked for every earlier generation because main queued those windows under its own `integrate-l`, which the main-sweep runs were let through under. This time the window drained, started at 12:59 PM ET, printed its first line, and then spent 28 minutes with no wpt_runner process: the tree's CPU stayed at +0.0 s. The keeper's movement check flagged it, and the integrator asked. sweep.log held the reason in one line.

**Fix**:
1. Read the sweep's own log (`<frozen>/sweep.log`), not the window's log: crane-measure writes its refusal there.
2. Hold the window: `kill -STOP` the window's command and its waiting crane-measure (exact pids). Killing them would end the window and give the host to the next owner.
3. Rerun a copy of the script with `CRANE_POOL_MIRROR=<owner>`, detached (`setsid nohup`), in the same frozen directory. The script deletes `full/` and `bug/` first.
4. When the rerun ends, SIGKILL the stopped pids so that the window closes.
5. The lasting fix is in the script (made by the integrator 2026-12-03): `CRANE_POOL_MIRROR="${CRANE_POOL_MIRROR:-main-sweep}"`, which takes the keeper's owner when there is one.

**Takeaway**: **A script that runs inside a window takes its mirror from the window (`${CRANE_POOL_MIRROR:-default}`), never from a constant: a hard-coded mirror is a stranger in a closed host, and it waits for the window that is waiting for it.** When a window "is not moving", read the run's own log for crane-measure's "starts when the host opens" line before suspecting the runner.
