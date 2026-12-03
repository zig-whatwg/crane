# Workflow: A run after a failed build measures the previous binary

**Date**: 2026-12-03
**Lesson**: A crane-remote build that fails to compile leaves the mirror's previous `zig-out/bin/wpt_runner` in place, so a WPT run chained after it measures the OLD tree, with no error.

**Why**: crane-remote ends with the job's status, but a chain that runs `crane-pool.sh wpt ... ./zig-out/bin/wpt_runner` next does not look at it, and the runner it finds is whatever the last successful build left. A guard that greps the build log for a marker like `RUNNER-BUILT` also matches the echoed `crane-remote: command:` line, so it always passes.

**What Happened**: Lane smil2 batch B committed a compile error (a parameter that shadowed a container-level `table`). The next chain's build failed. Its svg/animations run then used the mirror's runner from the base tree, and reported 5 "losses" and 0 gains - files the code under test had never touched. Twenty minutes went to reading results from a binary that was not the tip.

**Fix**: Gate a run on the build's own `Build Summary: N/N steps succeeded` line (or `^RUNNER-BUILT$` anchored to a whole line, never a substring of the command echo), and on `crane-remote: tree <sha> clean` naming the tip. Freeze the runner with its BUILD_INFO before running it, and run the frozen copy: a frozen side names its commit.

**Takeaway**: **Never run `./zig-out/bin/...` straight after a build without checking that the build succeeded: a failed compile leaves the last binary behind, and it runs without complaint.**
