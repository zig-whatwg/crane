# Workflow: A pool run waiting for its pair's host holds its mirror

**Date**: 2026-12-18
**Lesson**: A `crane-pool.sh wpt` run holds its mirror even while it only waits for a closed host, so every `crane-remote.sh` build for that mirror waits behind it.

**Why**: `crane-pool.sh wpt <mirror> --pair <id>` pins the pair to the host the first run with that id used. When that host closes for another lane's window, the run waits ("no open host for <mirror>'s run yet ... waiting for its window to end"). It counts as the mirror's running job the whole time. A later `crane-remote.sh <mirror>` then waits too ("another job for mirror '<mirror>' (pid N, this Mac) is running; waiting"), even when build slots are free on other hosts.

**What Happened**: Lane mix1 (#482) ran a probe of css/css-mixins with `--pair mix1-probe`, and the pair landed on linux-2. The second probe queued while linux-2 drained for another lane's A/B. A red-check build sent to the same Linux mirror then sat behind the waiting probe for several minutes and made no progress. Stopping the probe (INT, then TERM) let the build reach the queue. linux-1 was closed for the nightly as well, so the build was moved to the slot's macOS mirror instead.

**Fix**:

1. Before queuing a pool run, check its pair's host (`crane-pool.sh queue-list <host>`). If the host is draining or in a window, use a new pair id, or wait until it opens.
2. Never leave a waiting pool run on a mirror you will need for builds. Send builds to another mirror of the slot (`w<N>-m` on macOS) or to an extra mirror.
3. To stop the run, send INT and then TERM to the local `crane-pool.sh` (not SIGKILL), and check with `ps` that it is gone. A crane-remote job that only logged "waiting" left nothing on the host, so its partial log is no evidence: delete it.

**Takeaway**: **A pool run that is waiting still owns its mirror; check the pair's host before queuing, and keep builds on another mirror.**
