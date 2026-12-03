# Workflow: Never edit a gate log - not even a line your own command appended

**Date**: 2026-12-03
**Lesson**: A gate log is evidence merge_gate reads as written; never change a byte of it after the job, even a line your own wrapper appended - leave it and name it in the report, or fix the command and run the gate again.

**Why**: The log's value is that it is exactly what the job and crane-remote wrote (its `crane-remote: tree <sha> clean` header, every build step's summary, its `crane-remote: exit <rc>` end). Once one line has been removed by hand, the integrator must take the lane's word for every other line.

**What Happened**: Lane docnet1 ran its Linux gate as `crane-remote.sh ... > gate-linux-<sha>.log 2>&1; echo "exit $?" >> gate-linux-<sha>.log`, so the log ended with an extra `exit 0` after `crane-remote: exit 0 at 2:14 PM ET`. Worried that merge_gate wanted the crane-remote line last, the lane deleted the appended line with sed. The integrator ruled: never edit a gate log; report the extra line, or re-run with the command fixed (2026-12-03 2:15 PM ET).

**Fix**:
1. Write a gate job's output to its evidence file with nothing appended: `crane-remote.sh <mirror> '<steps>' > <evidence>/gate-<os>-<sha>.log 2>&1` and nothing after it. crane-remote prints its own exit line.
2. If something extra lands in a gate log anyway, leave it and say so in the merge report (which line, why), or fix the command and run the gate again.

**Takeaway**: **Evidence is written once, by the job: fix the command, never the log.**
