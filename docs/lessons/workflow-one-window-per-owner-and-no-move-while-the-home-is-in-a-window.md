# Workflow: One Window Per Owner, and No Mirror Move While Its Home Is in a Window

**Date**: 2026-12-06
**Lesson**: A host's window queue holds one window per owner mirror, and crane-remote will not move a mirror whose home host is inside a timed window: plan a lane's windows and late builds around both.

**Why**: The keeper keys each queued or running window by its owner (crane-wq.sh refuses a second one: "<owner> already has a window queued or running on <host> ... queue-drop it first", exit 4). And crane-remote, when a mirror's job is placed on another host because its home is closed for a timed window, refuses to copy the mirror there ("<mirror>'s home <host> is CLOSED for a timed window ... not running", exit 3) rather than waiting.

**What Happened**: Lane flakes9, queue 195. A targeted A/B and a tab1 x30 load run both needed server1, and the lane had only one Linux mirror (w5-l). The second `crane-pool.sh queue server1 w5-l ...` was refused, so the two were queued as one combined window (est 170) until the A/B was waived. Later the release smoke on w5-m was placed on chat2 while w5-m's home, chat3, ran another lane's cost window; crane-remote exited 3 at once, and the smoke had to be re-run after that window.

**Fix**:
1. Before queuing, list every window the batch needs on each host. With one mirror per host, combine them into one window (order the steps inside it), or drop one; never queue a second window for the same owner.
2. A job that crane-remote refuses with exit 3 is not queued: arm one background command that waits for the blocking window (`crane-pool.sh queue-wait <host> <its owner>`), then runs the job. Or run it on a mirror whose home is open.
3. Before a gate whose timing matters (the smoke last), check `crane-pool.sh queue-list <home host>`. If the home is in a window, chain the job behind it rather than starting it.

**Takeaway**: **A mirror gets one window per host and cannot move while its home host is in a window: combine a batch's windows up front, and chain a refused job behind the blocking window with queue-wait instead of retrying it.**
