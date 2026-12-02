# Workflow: A Crane test runs in the pool as `crane/<file>`, not `tests/wpt/crane/<file>`

**Date**: 2026-12-01
**Lesson**: Pass a Crane test to `zig build wpt --` as `crane/<file>`, the path under tests/wpt; the longer path prints "Test file not found ... Not in MANIFEST.json" and runs 0 files.

**Why**: The runner resolves a filter against the WPT tree's root (tests/wpt), and Crane's own tests sit under its `crane/` directory. crane-remote copies the MAIN checkout's tests/wpt/crane/ to the host for every lane job, so the file is there; only the spelling of the path is wrong.

**What Happened**: Lane smalls4's first red run named `tests/wpt/crane/request-window-null-empty-init.html`: the build compiled for 8 minutes, then "Found 0 test files" and a failed job that proved nothing. The second run, `crane/request-window-null-empty-init.html`, found the file at once (3 pass, 1 fail: the red). The same job also fails its last step (`python3 tools/wpt_progress.py`, a loss-disposition commit absent from the mirror) after the results print: read the results above that line, not the exit status.

**Fix**: `crane-remote.sh <mirror> 'zig build wpt -j2 --summary line -- crane/<file>.html; zig build wpt -j2 --summary line -- css/geometry/<file>.html ...'` from a worktree pinned at the commit under test, with the test file left uncommitted in the main checkout's tests/wpt/crane/.

**Takeaway**: **A WPT filter is relative to tests/wpt: `crane/<file>` for a Crane test; a "0 test files" red is a wrong path, not a red.**
