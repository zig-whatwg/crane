# Workflow: Build a cost pair's consoles on the host that times them - pin their mirrors first

**Date**: 2026-12-09
**Lesson**: `perf_bench window` refuses a console built on another host ("INPUT CHECK FAILED ... built on chat, timed on chat3: a timed console is built on the host that times it (two hosts' builds are two layouts)"). Before freezing a cost pair's consoles, pin both console mirrors to the cost host (`crane-pool.sh pin <mirror> <host>`, the "baselines exist on one host only" case), build there, and unpin after the window. Building wherever the pool places the job and copying the binaries across does not work.

**Why**: Two hosts' builds of one tree differ in code layout, and the window's figures would compare layouts, not the change; the window's input check enforces it. The pool's placement picks any free host ("nobody names a host"), so without a pin the freeze lands where the slot is.

**What Happened**: Lane conc1 B2 (2026-12-08). The base and tip consoles were frozen on chat.local (the free host), copied to chat3 (the cost host, with a shorter queue) with their SHA256SUMS checked, and the queued window was refused at its input check after waiting for its slot. Rebuilding both on mirrors pinned to chat3 ([ruling conc1-15]) cost another 35 minutes plus the queue again.

**Fix**: `crane-pool.sh pin conc1-ct chat3.local; crane-pool.sh pin conc1-cb chat3.local`, the freezes as before, the window, then `unpin` and delete the mirrors.

**Recurrence** (lane canvas1, 2026-12-09): the pins went in while the two console builds were already waiting for a slot, and the builds still landed on chat2. `pool_place_build` (tmp/remote/pool-lib.sh) reads the pin once, when the job starts, not on each wait loop. One build was refused at the move ("home is CLOSED ... not running"); the other built a console on the wrong host and was stopped by its exact pids before it froze anything. An unpinned mirror whose home is closed for a window fares the same: the pool places it on another host and refuses the move, so pin a mirror whose output must live on one host (cost consoles, an A/B's runners) to that host, and the job waits for the host's gap. Pin first, then start the job, and check the "placed on" line before trusting the freeze.

**Takeaway**: **A timed console is built where it is timed: pin the console mirrors to the cost host before the freeze, never copy a console in.**
