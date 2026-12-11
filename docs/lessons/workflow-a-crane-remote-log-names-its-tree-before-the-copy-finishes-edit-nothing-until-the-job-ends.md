# Workflow: A crane-remote log names its tree before the copy finishes - edit nothing until the job ends

**Date**: 2026-12-10
**Lesson**: crane-remote.sh stamps `tree <sha> clean` from `git status` right after placement and only then copies the worktree with rsync, so an edit made while the copy runs reaches the mirror under a "clean" header; run every job from a detached worktree that nothing edits, or leave the worktree alone until the job ends.

**Why**: The header is read from the worktree at one moment and the files at later ones. `rsync --checksum` over a full tree takes seconds to minutes (longer to a Mac over Wi-Fi), and every file it reaches after an edit is the edited one. merge_gate ties a log to its commit by that header and has no way to see the difference; "QUEUED JOBS SYNC LATE" (the integrator's rule: no edit while a job is queued and not yet placed) does not cover it, because the copy runs after the "placed on" line.

**What Happened**: Lane linperf1 queued its C batch's red run (`zig build perf-bench-test`, `test-merge-gate`) from its working worktree at the red commit 46870b55a, waited for the "placed on server2" line, and started the implementation. The log came back `tree 46870b55a... clean`, but its perf_bench build failed with `comptime control flow inside runtime block` at `cost.zig:1348` - a line that existed only in the implementation being written, not in the red commit. The run was the red commit's tests against the half-written code. The lane re-ran the red from a detached worktree pinned at 46870b55a (`git worktree add --detach`), which nothing edits, and from then on ran every job from that worktree (`git checkout --detach <commit>` between jobs, only after a job ended). The lane's A and B gate mirrors were checked file by file (sha256 of `tools/perf_bench/*.zig` on each host against `git show <tip>:...`) and held their tips' files.

**Fix**:
1. Run reds, gates and measurement builds from a detached worktree (`git worktree add --detach .claude/worktrees/<lane>-job <commit>`); move it to the next commit only after the job it fed has ended.
2. Keep editing in the lane's own worktree; it feeds no job.
3. When a log's result does not fit its commit, compare the mirror's files with the commit (`sha256sum` on the host against `git show <commit>:<file> | shasum -a 256`) before reading anything into it.

**Takeaway**: **A job's tree header is a claim made before its copy: a worktree that feeds a running job is not yours to edit - feed jobs from a detached worktree and edit elsewhere.**
