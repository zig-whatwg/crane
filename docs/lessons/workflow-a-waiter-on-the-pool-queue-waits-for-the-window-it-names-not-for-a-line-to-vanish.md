# Workflow: A waiter on the pool queue waits for the window it names, not for a line to vanish

**Date**: 2026-12-18
**Lesson**: A script that waits for a host's queue to free up must match the window it is waiting on by name, never wait for `queue-list`'s `now:` line to disappear: an open host still prints `now: idle (no queued window running)`.

**Why**: `crane-pool.sh queue-list <host>` always prints a `now:` line. When a window runs it reads `now: <owner> (<phase>)`; when none runs it reads `now: idle (no queued window running)`. Only the `queue` verb's reply omits the line when the host is free. A test that the line is absent is therefore never true for `queue-list`.

**What Happened**: A lane's waiter polled `queue-list linux-2` until `grep -q '^  now:'` failed, meaning "the host is free". The host freed within minutes, but `now: idle` kept matching, so the waiter slept its whole four-hour cap and the lane's cost pair started about three hours late.

**Fix**:
1. Wait on the window you care about: `queue-list <host> | grep -q "now: <owner> "` while it runs, or the job's own END line in held-files.md (`WINDOW END ... <owner>`).
2. To ask "is the host free?", match the idle text itself: `grep -q 'now: idle'`.
3. Give every waiter a cap far shorter than the work it waits on, and log the line it last saw, so a stuck match shows up in minutes, not hours.

**Takeaway**: **Wait for a positive sign naming your window (its END line, or `now: idle`), never for a status line to vanish: the tool may print a status line in every state.**
