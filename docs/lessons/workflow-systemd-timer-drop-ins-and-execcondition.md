# Workflow: A systemd drop-in cannot re-point a timer that names its Unit=, and ExecStopPost runs when ExecCondition skips

**Date**: 2026-12-14
**Lesson**: To hand a product timer's job to a dispatcher, give the dispatcher its own timer and move the product timer's calendar out of the way with a drop-in. Never re-point the timer, and never skip inside the job's own unit.

**Why**:
- systemd keeps the first `Unit=` it reads for a timer. A drop-in's `Unit=` is ignored with "Multiple units to trigger specified, ignoring" when the timer's own file names one.
- A timer whose calendar a drop-in empties (`OnCalendar=`) fails to start ("bad unit file setting"), and an installer's `enable --now` then fails.
- When `ExecCondition=` skips a service, its `ExecStopPost=` still runs. Sched1 tested this with a transient unit on server1: the stop-post marker was written, and the pre and start markers were not.

**What Happened**: The nightly (tools/release/systemd/crane-nightly.{service,timer}) was to run on whichever Linux server is free.
- A skip inside crane-nightly.service would have run its ExecStopPost, `crane_release nightly-end`, which ALERTs when nothing was published.
- The drop-in `Unit=crane-dispatch@nightly.service` on crane-nightly.timer was silently ignored: list-timers still showed crane-nightly.service. Only `journalctl --user` showed the message.
- The emptied calendar made install-units fail on server2.

**Fix**: A pool-owned crane-nightly-dispatch.timer (2:00 AM ET, Persistent) starts crane-dispatch@nightly.service on every Linux server. A drop-in replaces crane-nightly.timer's calendar with `OnCalendar=` plus one date in 2100: the timer stays valid and never fires, and install-units still succeeds. Before enabling a new Persistent timer, write its stamp (~/.local/share/systemd/timers/stamp-<timer>) at the last real run and today's claim, so it cannot catch up at once.

**Takeaway**: **Check a timer change with `systemctl --user show -p Unit` and the user journal, not with the drop-in's text: systemd ignores some settings without failing.**
