# Workflow: A queued pool job builds the tree it finds when it is placed, not the one you launched it on

**Date**: 2026-11-29
**Lesson**: `crane-remote.sh` copies the worktree to the mirror when the job gets a build slot, not when it is launched. Until every queued job has printed its `crane-remote: tree <sha> clean` line, leave the worktree alone: no edit, no commit.

**Why**: When every slot is busy, the job waits on the Mac first come, first served, sometimes for most of an hour. The copy and the tree check happen after that wait. Edit a file or commit in the meantime, and the job builds that newer tree. A label computed at launch (a console's BUILD_INFO commit, a freeze directory's name) then names a tree the binary was not built from. An uncommitted edit makes the log read DIRTY, and merge-gate counts a DIRTY log for no commit.

**What Happened**: Lane hleakcss1 launched a release-console freeze for d9a17442e and named its BUILD_INFO after that commit. While the job waited 911 s for a slot on chat.local, the lane committed a lesson and started editing a test. The job then copied de2cb762f plus the half-edited test: `tree de2cb762f DIRTY (1 paths; first: tests/html/hleakcss1_adopted_sheets_realm_test.zig)`. Its product code matched d9a17442e, but the evidence could not show that. The console was rebuilt on a clean committed tree. That rebuild waited 52 minutes for its slot.

**Fix**:
1. Commit first, then launch.
2. Take the label from the job's own tree line: let the job's script write BUILD_INFO from the tree it builds, and never pass in a commit computed before the wait.
3. If you must keep working while jobs wait, work in a second worktree.

**Takeaway**: **A pool job builds whatever the worktree holds when it gets its slot, so keep the worktree still until every queued job has printed its tree line.**
