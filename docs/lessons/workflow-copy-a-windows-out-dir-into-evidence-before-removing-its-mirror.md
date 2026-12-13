# Workflow: Copy a window's out dir into evidence before removing its mirror

**Date**: 2026-12-13
**Lesson**: merge_gate reads a perf_bench window's out directory, not the crane-pool queue-wait log. Copy `<mirror>-bins/costpair-<tip>/` into the lane's evidence in the same script that waits for the window, before any cleanup can reach that mirror.

**Why**: The out directory holds three files, `WINDOW`, `window.log` and `cost-tip-vs-base.txt`, and it lives on the window's host under `~/crane-work/<mirror>-bins/`. The queue-wait log has the window's printed output in it, but merge_gate does not take that log for a cost pair. (For an A/B, by contrast, a window log that printed wpt_ab's log is accepted.) The rules say to remove a mirror as soon as it stops being useful. A window's mirror stops being useful the moment its result is in hand, so removing it before the copy loses the gate evidence.

**What Happened**: GH #413, #413-5b, lane conc1. The cost pair at a6729d5f8 came back within the bar. The cleanup step then removed conc1-cb53 and conc1-cb53-bins on chat3. merge_gate then said "MISSING cost pair: ... the evidence holds no perf_bench window output". The pair had to run again: two console freezes plus a 2-hour window on chat3. Rebuilding the three files from the printed log would have been fabricated evidence.

**Fix**: In the script that queues and waits for the window, the step after `queue-wait` is the copy: `mkdir -p $E/costpair-$TIP && scp -q -r <host>:crane-work/<mirror>-bins/costpair-$TIP/. $E/costpair-$TIP/` (tmp/conc1/413-5b-cost2.sh). Only after that copy is a mirror removal allowed, and before removing one, check that `$E/costpair-<tip>/cost-tip-vs-base.txt` exists.

**Takeaway**: **A window's result lives only in its mirror until you copy its out dir. Copy it into evidence in the script that waits for it, and only then clean up.**
