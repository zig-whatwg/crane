# Workflow: A queued pool job copies the worktree when it is placed, not when it is queued

**Date**: 2026-12-03
**Recurrence** (2026-12-10, lane stylerecalc1 batch 7, twice in one night): drop-one probe patterns were checked in the lane worktree itself (apply, `git diff`, `git checkout --`) while gate and freeze jobs queued from that worktree waited for slots. Each probe left the tree dirty for about a second. The first time, no job had been placed yet. The second time, the tip freeze for the FULL A/B was placed within that minute. Its remote log (`crane-work/<mirror>/tmp/crane-remote-*.log`, the first lines on the host, readable before the job ends) said `tree 30b3ed8e2 clean`, and the mirror's source held every line the probes drop. A probe touches only the scratch probe worktrees, never the lane worktree a job copies from. To know before a window starts whether a placed job copied clean, read the remote log's first line on the host. Do not wait for the local log, which prints the line only when the job ends.
**Lesson**: `crane-remote.sh` copies the worktree to the mirror when the job gets a build slot. Anything written to that worktree while the job waits in the queue goes into the gated tree.

**Why**: crane-remote's one-way copy (source only, no .git) runs when the job is PLACED on a host. When no host has room, the job waits, sometimes for tens of minutes behind timed windows. The copy has not happened yet. The `crane-remote: tree <sha> clean|DIRTY` line is part of the job's output and is printed only when the job ends, so the log gives no sign of when the copy happened. The merge gate refuses a gate that ran on a DIRTY tree, and no ruling covers that.

**What Happened**: Lane svgtyped1 (#96) queued batch C's Linux gate from its lane worktree. The job waited for a server1 slot. In the meantime the lane wrote a new lesson file into the same worktree, meaning to commit it after the gate was placed. The lane checked the log for the `tree` line, which is printed only at the end. The job was placed after the file was written. Its log read `crane-remote: tree f62a00b00... DIRTY (1 paths; first: docs/lessons/...)`, and merge_gate refused batch C with 5 MISSING items. The Linux gate had to run again on the clean merge commit. Through timed windows on server1, that rerun waited over two hours for a slot.

**Fix**:
1. Run every gate, freeze or red run from a pinned worktree that nothing edits. For example, `git worktree add --detach .claude/worktrees/<lane>-tip <sha>`, then `cd` there before `crane-remote.sh`. Keep editing in the lane worktree.
2. If a job must run from the lane worktree, write nothing there until the job has ENDED. A placement line (`placed on <host>`) shows the copy has started, not that it has finished.
3. Check the `tree` line of every gate log for `clean` before reporting it.

**Takeaway**: **A queued job reads the worktree at placement, which can be long after you queue it. Gate from a pinned worktree, or keep the lane worktree untouched until the job ends.**
