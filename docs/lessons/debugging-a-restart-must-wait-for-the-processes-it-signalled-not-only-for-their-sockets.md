# Debugging: A restart must wait for the processes it signalled, not only for the sockets they served

**Date**: 2026-12-08
**Lesson**: `crane-exclusive.sh restart-serve` sent SIGINT to every `wpt.py serve` root but waited for, and escalated against, only the LISTENING pids. A root that deadlocked in its own shutdown was never stopped, and each such restart left one behind.

**Why**: The root's children listen on the ports; the root itself listens on nothing. The stop loop watched the listeners: they exited on SIGINT, or were sent TERM and then KILL. It then started a fresh serve, and the old root, stuck in `futex_do_wait`, kept its killed listeners as zombies it never reaped, beside a live multiprocessing resource tracker waiting on it.

**What Happened**: On 2026-12-08 server1 had three `wpt.py serve` processes with parent pid 1. The listener was 5.9 hours old. Two roots, 12 and 3.8 hours old, listened on nothing and had no connections; each held 11 `<defunct>` children and a resource tracker. Sending TERM to the two root pids cleared everything: init reaped the zombies, and each tracker read EOF and exited.

**Fix** (tmp/remote/crane-exclusive.sh, lane srv2, [ruling srv2-2]):
1. `serve_roots`: the python processes whose command line names `wpt.py serve --config`. A shell that merely names the string is not one.
2. After the listener wait, wait up to 2 s more for the roots that got SIGINT, then TERM what is left, wait 1 s, then KILL. `live` treats a zombie as gone (`kill -0` succeeds on a zombie).
3. After the fresh serve is up, print a WARNING when there is more than one root.
4. Proof on server2: two stand-in roots, one ignoring SIGINT and one ignoring SIGINT and TERM. With the old script, 3 roots after the restart; with the new one, 1 ("stopped (SIGINT, root TERM, root KILL)"). A plain restart prints "(SIGINT)" and leaves 1 root. The script was installed on all five hosts.

**Takeaway**: **A stop is done when every process it signalled is gone. Waiting only for the part you can observe, the sockets, leaves the rest to pile up one restart at a time.**
