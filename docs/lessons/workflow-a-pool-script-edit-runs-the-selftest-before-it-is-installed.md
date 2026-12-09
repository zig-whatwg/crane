# Workflow: A pool-script edit runs the selftest before it is installed

**Date**: 2026-12-09
**Lesson**: Every edit to a live tmp/remote pool script runs `crane-pool.sh selftest` on the edited copy before the `mv` that installs it, and the edit's message names the selftest's count.

**Why**: The pool scripts are live for every lane at once and uncommitted: nothing gates them but the dry-run selftest (`tmp/remote/crane-wq-selftest.sh`), and a lane measuring a change to them reads its own baseline from that selftest. An edit installed without it moves the baseline under the other lanes without anyone being told.

**What Happened**: Lane costfast1 let cost windows queue on Linux hosts by deleting two lines of `pool-wq.sh` `wq_queue` (the lines that forced macOS for every cost window), written to a temp file, `bash -n` checked and moved over at 8:19 AM ET. The selftest's case "a cost window on a linux host is refused" turned red with four knock-on failures (184 passed, 5 failed), and lane drain1, which was measuring its own edit of the same scripts against the selftest, found it before costfast1 did. The fix updated the case to the new behaviour (a cost window on a Linux host queues; a window naming a macOS-only tool is still refused) and dropped the queued test window at once, so nothing after it saw it: 190 passed, 0 failed.

**Fix**:
1. Copy the script, edit the copy, `bash -n` it.
2. Install it with `mv`, then run `crane-pool.sh selftest` at once (it is dry: no host is touched, a few minutes).
3. If a case fails because the behaviour changed on purpose, update that case and any whose setup it leaked into, in the same step, and run the selftest again.
4. Send main the diff and the selftest's count before anyone edits again.

**Takeaway**: **A pool-script edit is not done when it parses: it is done when `crane-pool.sh selftest` is green on it, and the count goes in the message that announces the edit.**
