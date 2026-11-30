# Workflow: A queued pool build copies the worktree when it gets its slot, not when it is queued

**Date**: 2026-11-30
**Lesson**: `crane-remote.sh` syncs the lane's working tree to its mirror when the job claims a build slot, which can be half an hour after the command was queued. An edit made while the job waits goes into the run. For a red run, keep tracked files untouched until the job has started.

**Why**: The sync rewrites the mirror right before the job runs, so that two jobs of one mirror never share a tree. While every slot is busy, the job waits on the Mac with nothing copied yet. The log's `crane-remote: tree <sha> clean|DIRTY` line names the tree that ran, but it is printed with the job's output at the end, when it is too late to keep the run red.

**What Happened**: Lane mempress1 queued a red run of its D1 test while chat.local was closed for a cost window and chat2's slots were full. It waited 2,007 s for a slot. The fix had been written and was ready to apply. Applying it during the wait would have made the "red" run green and voided the evidence. The lane kept the fix in a script under tmp/ and applied it once the job had placed. `crane-remote: job pid N on <host>` appears in the local output once the job has started, and the mirror holds the synced tree from then on. A check of the mirror (`crane-pool.sh on <mirror> 'ls <new file>'`) confirmed that the new file was absent.

**Fix**:
1. Queue the red run, then edit only untracked scratch (tmp/), or write the fix as a patch or script to apply later.
2. Wait for the `crane-remote: job pid N on <host>` line (a background `until grep` on the job's local log), not for the tree line at its end.
3. Then apply the fix. Confirm in the log's `tree <sha> clean` line that the red run used the commit you meant.

**Takeaway**: **A queued crane-remote job has copied nothing until it is placed. Freeze tracked files from queueing to the `job pid` line, or the red run measures your fix.**
