# Workflow: A queued window runs in its owner mirror's directory, which needs the tree

**Date**: 2026-12-09
**Lesson**: `crane-pool.sh queue <host> <owner> ...` runs its command in `~/crane-work/<owner>` on that host, and the command's relative paths resolve there: `perf_bench window` reads `tests/perf/suite.json` and serves `tests/perf` from its working directory. Queue a window under an owner that is a real mirror of the tree it measures (one a crane-remote job synced), never under a name whose directory was made by hand.

**Why**: A bare directory holds no source; the window fails at once ("perf_bench: tests/perf/suite.json: FileNotFound", rc 2) after having waited its turn in the queue - the queue wait is the expensive part.

**What Happened**: Lane conc1 B2 (2026-12-08). The cost pair's consoles were copied into `~/crane-work/conc1-c3-bins` on chat3 and the window queued under owner `conc1-c3`, a directory made with `mkdir -p ~/crane-work/conc1-c3/tmp` so the queue would accept it. The window started at its turn and ended in the same second.

**Fix**: The window queued under the pinned console mirror (`conc1-ct`, synced from the tip's worktree by its freeze job), whose directory holds the tree, `tests/perf` and `.conc1/tree.head`.

**Takeaway**: **Queue a window under a mirror that holds the tree it reads; its command runs there.**
