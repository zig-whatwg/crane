# Workflow: A console smoke over ssh must close stdin

**Date**: 2026-12-12
**Status**: 2026-12-13, amended: no `timeout` in front of the release smoke's repl - merge_gate counts a smoke only when the repl starts its segment, so `< /dev/null` plus crane-remote's wall limit bound it (workflow-the-release-smokes-repl-starts-its-segment-or-merge-gate-cannot-see-it.md).
**Lesson**: The repl reads piped input until it ends, and it holds the page open until then. A remote smoke must give it a stdin that ends: `ssh -n host '...'`, or `< /dev/null` on the repl itself. Otherwise the run waits forever, and that is not a Crane hang.

**Why**: tools/repl.zig ends the console at the end of input: the Terminal polls stdin and calls endInput when a read returns 0. That is how `repl url < script.txt` runs a script and exits. A plain `ssh host 'repl data:...'` forwards ssh's own stdin to the remote repl. When ssh's stdin is a pipe that stays open, the remote repl never sees the end of input. Its main thread then waits in Browser.spinEventLoopUntil, and its input thread sits in poll(). A sample of the process looks exactly like a lost wakeup.

**What Happened**: Lane load119 staged a traced console on chat2 with `rsync ... && ssh chat2.local 'cd ... && ./tbin/repl "data:..." | grep "ran 42"'`. The rsync ran past the tool's 120 s limit, the command moved to the background, and its stdin never reached EOF. The repl had printed `ran 42` and then waited 80 minutes until main found it (main, 6:02 PM ET; closed as a harness issue in [ruling load119-26]).

The reproduction on chat2 (wpt-results/lanes/load119/hang-smoke/) showed the console doing what it is built to do:
- With stdin from /dev/null, 20 of 20 runs of the traced build and 20 of 20 of the plain release console exited in about 0.1 s.
- `sleep 8 | repl data:...` exited after exactly 8 s, when the pipe closed.

The same ssh smoke an hour earlier had run in the foreground and returned at once, which made the later "hang" look intermittent.

**Fix**:
1. Every remote console run closes stdin: `ssh -n`, or `< /dev/null` on the repl command inside the remote script.
2. A smoke loop puts a timeout on each run (`perl -e 'alarm shift; exec @ARGV' 20 ./repl ...`), so a real hang fails fast and shows up in the log.
3. Before calling a waiting console a hang, check its stdin: `lsof -p <pid> | grep ' 0'` shows a pipe or a socket where /dev/null should be.

**Takeaway**: **The console ends at the end of its input. Give every remote or scripted run a stdin that ends (`ssh -n`, `< /dev/null`) and a timeout. Otherwise a waiting console looks like an event-loop hang.**
