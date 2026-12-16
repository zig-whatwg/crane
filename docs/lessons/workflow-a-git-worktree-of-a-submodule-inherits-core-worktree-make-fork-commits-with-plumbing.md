# Workflow: A git worktree of a submodule inherits its core.worktree - make a fork commit with plumbing instead

**Date**: 2026-12-16
**Lesson**: `git -C tests/wpt worktree add` from the main checkout's WPT submodule makes a linked worktree that still reads the submodule's shared `core.worktree` (`../../../../tests/wpt`, relative to the gitdir it is resolved from), so its "work tree" is the submodule's gitdir (`.git/modules/tests/wpt`): a checkout there writes WPT files into the git directory.

**Why**: A submodule's git directory lives under the superproject's `.git/modules/<path>/` and names its work tree through `core.worktree`. A linked worktree resolves that relative path from its own gitdir (`.../worktrees/<name>`), which lands back in the submodule's gitdir. `git status` there lists `HEAD`, `index` and `config` as untracked files - the sign.

**What Happened**: Lane conf2 needed one Crane test changed on the zig-whatwg/wpt fork (crane/wh2-location-query-components.html) without touching the main checkout. A sparse `worktree add --no-checkout` + `sparse-checkout set crane` + `read-tree -mu HEAD` put 16 top-level WPT files and the 2,735 files of crane/ into `.git/modules/tests/wpt/`. The main checkout's tests/wpt and its index were untouched; the files were removed by the tree's own list (`git ls-tree <commit>`'s top-level blobs, and crane/), and the worktree pruned.

**Fix**: Make the fork commit with plumbing and a scratch index, which touches no work tree:
```bash
export GIT_INDEX_FILE=<lane tmp>/wpt-scratch.index
git -C tests/wpt read-tree <gitlink commit>
B=$(git -C tests/wpt hash-object -w <absolute path of the new file>)
git -C tests/wpt update-index --cacheinfo 100644,$B,crane/<file>
C=$(git -C tests/wpt commit-tree $(git -C tests/wpt write-tree) -p <gitlink commit> -m "crane: ...")
unset GIT_INDEX_FILE
git -C tests/wpt push zig-whatwg $C:refs/heads/lane/<lane>
git -C <lane worktree> update-index --cacheinfo 160000,$C,tests/wpt   # the gitlink bump, then commit
```
Only new objects reach the shared object store.

**Takeaway**: **Never `git worktree add` from a submodule's checkout: its core.worktree points the new worktree back at the gitdir. Commit to the fork with `GIT_INDEX_FILE` + `commit-tree`, and bump the gitlink with `update-index --cacheinfo 160000`.**
