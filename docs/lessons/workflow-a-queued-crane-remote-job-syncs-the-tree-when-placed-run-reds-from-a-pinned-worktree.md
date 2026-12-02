# Workflow: A queued crane-remote job copies the worktree when it is placed, not when it is queued - run a red from a worktree pinned at the red commit

**Date**: 2026-12-01
**Lesson**: `crane-remote.sh` syncs the worktree to the mirror when the job gets a build slot, which can be minutes or hours after you started it. While a red run waits, keep the tree it will copy unchanged: run reds (and mutations) from a detached worktree pinned at the red commit, with a mirror of its own.

**Why**: When every host is busy or inside a timed window, a crane-remote job waits on the Mac ("no room for <mirror> yet ... queued"), and the copy of the tree happens only at placement. A fix written meanwhile in the same worktree is copied with the red test. The "red" run then runs green, and its log names the fix commit's tree, not the red one. Two jobs of one mirror also share a lock: a red build queued behind the same mirror's `crane-pool.sh wpt` run waits for that run, which can mean hours behind a window.

**What Happened**: Lane retain1 committed the arena red test and queued its Linux run while server1 was in another lane's A/B window. The job waited behind the same mirror's pair run (the shared lock), and the next step was writing the fix in that worktree. The job was cancelled before placement and rerun from `.claude/worktrees/retain1-red` (detached at the red commit, mirror retain1-lr). The wrapper-map red and its plain-floor mutation ran the same way: `retain1-red2` and mirror retain1-c2r, the mutation as a throwaway commit on the detached HEAD so that its log reads "tree <sha> clean". An untracked file in the lane worktree (a lesson draft) also turns a queued gate's log DIRTY when it is placed, so drafts waited in the excluded scratch directory.

**Fix**:
1. After committing a red test: `git worktree add --detach .claude/worktrees/<lane>-red <red-sha>`, and queue the red from there, on its own mirror.
2. A mutation goes in as a commit on that detached HEAD, never as uncommitted edits.
3. While a gate job of the lane worktree waits for a slot, write nothing into that worktree. Drafts go in the lane's excluded scratch directory.
4. Remove the pinned worktrees and their mirrors when the lane ends.

**Takeaway**: **A queued pool job copies whatever the tree holds when it starts, not when you queued it: pin red and mutation runs in a detached worktree, and keep a gating worktree still until its job is placed.**
