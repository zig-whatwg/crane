# Workflow: Starvation spinners make a pool host look overloaded - run them in a window, and check they ended

**Date**: 2026-11-29
**Lesson**: Background-QoS spinners leave the P cores to other work, but they still count toward the host's load average. With 48 of them chat2 read "overloaded (load 29 on 8 cores)", and crane-remote placed no other lane's build there. A cancel can also leave them running. Queue a run of many spinners as a window, cap the spinner count to what the reproduction needs, and after any cancel look for its processes by their exact command line.

**Why**: crane-remote's placement and the window keeper's drain gate both read the 1-minute load average, which counts every runnable thread at any QoS. A run's command line of several commands (`a; b`) goes on to the next command when a cancel kills only the current child. And spinners started with `&` in a script can survive the tree kill.

**What Happened**: Lane flakes3 ran tests starved on chat2 with 48 `taskpolicy -c background` spinners as an ordinary `crane-pool.sh wpt` job, while chat.local and server1 were both in windows. Its own next build waited 73 s at "chat2.local: overloaded". A TERM to the local crane-pool.sh killed the running starve.sh, and the remote `bash -c` started the next starve.sh. Later, `queue-drop --cancel` of the window left that starve.sh, its test_launcher and 48 spinners running, until they were found and killed by their exact command lines. The same cleanup's first pattern matched the lane's own build job, whose command line contained the binaries' path, and killed it (rule: chat-kill-exact-pids).

**Fix**:
1. More than a handful of spinners means a window: `crane-pool.sh queue <host> <mirror> short --est <min>`, with a DRY=1 input check first.
2. Start with the contained form: on Linux, one CPU pinned with taskset (load rises by the spinner count, but only one CPU is used). Raise the count only as far as the red needs.
3. After a cancel, list `pgrep -f '^bash -c while :; do :; done$'` and the run's script by its full path. Match a pid against the exact command before killing it, never a substring that a build's command line can contain.

**Takeaway**: **Spinners are load the whole pool sees: run them in a window, and after a cancel make sure they are gone by their exact command line.**
