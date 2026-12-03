# Workflow: A red worktree added with HEAD from the main checkout is main, not your red commit

**Date**: 2026-12-03
**Lesson**: `git -C <main checkout> worktree add --detach <dir> HEAD` resolves HEAD in the MAIN checkout, which is on main, not in the lane worktree where you just committed the red test.

**Why**: Worktrees share one repository but each has its own HEAD. `git -C` changes which worktree resolves the revision, so the "HEAD" in the command names whatever the main checkout has checked out.

**What Happened**: Lane svgtyped1 (#96) committed batch B's red tests at 3fdb3367b in its lane worktree, then added a red worktree with `git -C /Users/.../crane worktree add --detach .../svgtyped1-red HEAD`. The red run reported `crane-remote: tree 6badde994` (main's newest commit) and a failing build step: the test files did not exist in that tree. That is not a red. It cost one more pool run.

**Fix**:
1. Name the red commit explicitly: `git worktree add --detach <dir> <sha>`, with the sha copied from `git log --oneline -1` in the lane worktree.
2. Before reading a red log, check its `crane-remote: tree <sha>` line against the red commit. A different sha means the log is not your red.
3. Move a wrong-tree log out of evidence/ (into superseded/) so merge_gate never reads it.

**Takeaway**: **Pin a red worktree by its commit sha, never by HEAD, and check the log's `crane-remote: tree` line before calling a run red.**
