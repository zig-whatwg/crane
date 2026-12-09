# Debugging: lldb's follow-fork-mode child follows the first fork, not the test process

**Date**: 2026-12-09
**Lesson**: When lldb launches test_launcher with `settings set target.process.follow-fork-mode child` to catch a hang in a test child (Linux ptrace_scope 1 only lets lldb trace its own descendants), lldb follows whichever process the launcher forks FIRST. That is often a short-lived helper rather than the test executable. lldb then ends with that helper, and the batch runs unobserved.

**Why**: follow-fork-mode child switches lldb to the child at the first fork and detaches from the parent. In 8 of 10 runs, the first process test_launcher forked was not the test executable but something that exited at once with status 0. Which process it was was not identified.

**What Happened**: GH #200's replay (lane cdp3, 12-08/09) ran CI's exact batch ten more times under lldb through a Python harness (follow the child, interrupt it when it has been asleep for 2 s past a deadline, dump every thread). In 8 of the 10 runs the log ended with "Process N exited with status = 0" right after the launcher's banner: lldb had followed a helper that exited at once. Only 2 runs actually watched the test child. The harness had been checked against `sh -c "sleep 30"`, whose first fork is the right child, so the check did not catch this.

**Fix**: To debug a test child under lldb, launch the child's own command line (the test executable with the launcher's arguments for that batch), or keep following forks until the process execs the test binary: check the executable after each fork/exec stop and continue when it is not the target. Count only the runs whose log shows the test process stopping or exiting.

**Takeaway**: **A follow-fork debugger watches the first child, not the one you mean. Verify in every run's log that the followed process is the test binary before you count the run as coverage.**
