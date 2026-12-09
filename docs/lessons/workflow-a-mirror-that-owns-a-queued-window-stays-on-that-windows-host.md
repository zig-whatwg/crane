# Workflow: A mirror that owns a queued window stays on that window's host

**Date**: 2026-12-08
**Lesson**: Placement must not move a mirror whose window is queued on another host. The window reads the mirror's files on its own host, but fetch, on, re-freezes and WPT reruns follow the mirror's home.

**Why**: A window names its host when it is queued. The keeper then runs it in `~/crane-work/<owner>` on that host and never asks where the mirror's home is now. Placement only knew homes, pins and live work, so a build of the owner went to whichever host had room. That build moved the home, and everything that follows the home moved with it.

**What Happened**: On 2026-12-08 server2 joined the pool while server1 was closed for a BIOS change. net2's next Linux job for w2-l (check-cross-links) went to server2 at 8:14 PM ET and moved w2-l's home there. Meanwhile net2's targeted A/B window was queued on server1, reading `~/crane-work/w2-l-bins` there.
- The window itself was safe: a move copies to the new host and deletes nothing on the old one.
- The risk was everything that follows the home. `crane-pool.sh fetch w2-l` after the A/B would have read server2, which had no results. A re-freeze would have landed on server2 while the window read server1's older frozen runners: a silent stale-side A/B.

**Fix** (lane srv2, [ruling srv2-4]):
1. pool-probe.sh reports `wq=1` when the probed mirror owns a window in that host's queue: queued (`~/crane-wq/q/*/meta`), running (`cur/meta`), or a member of a running shared window (`cur/members/<mirror>`).
2. pool-lib.sh `pool_window_host`. pool_place_build restricts such a mirror to that host, right after a pin and before live work. While the host drains or runs a window, the build waits, as it did when that host was the only one of its OS.
3. `crane-pool.sh wpt` uses the same rule, and so does home_or_die (where, on, fetch): the window's host comes before the home.
4. crane-wq-selftest.sh adds a second Linux dry host, h4. With the old scripts the section failed 7 of 10 checks; with the guard all 10 pass. On the live pool the probe said wq=1 for w2-l on server1 and wq=0 on server2.

**Takeaway**: **Whatever reads a mirror's files on a chosen host - a queued window, a pair, live work - must also hold where the mirror's next job goes. Otherwise the next placement silently splits the mirror across hosts.**
