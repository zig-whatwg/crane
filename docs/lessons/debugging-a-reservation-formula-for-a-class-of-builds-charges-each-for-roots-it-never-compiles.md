# Debugging: A reservation formula for a class of builds charges each one for roots it never compiles

**Date**: 2026-12-14
**Lesson**: Size a build's memory from the roots that build compiles, as the host has learned them, not from a formula written for the largest build of its class.

**Why**: macOS build mode reserved min(H, j+1) x HEAVY + j x ROOT for every build. A release console has H = 1, so at -j3 it held 18 + 3 x 8 = 43 GB. Its build compiles snapshot_generator (Debug, 6.6-7.5 GB, about 65 s) and then its one release root (repl:rel, 17.4 GB). chat3's `~/crane-mem-roots.log` shows the release root starting the moment the generator ends. No Debug Crane root ever runs beside it.

**What Happened**: 12-14 around 3:12 PM ET, chat3's ledger had 53 GB committed for one w5-m console and 4 GB free, with the CPU nearly idle. The next Mac build could not start. Lane sched1 had seen the same at 4% CPU (two 43 GB builds on a 56 GB budget, one after the other).

**Fix** (lane schedd1):
1. zig-shim.sh: a build whose every step is a heavy step passes root MB 0. The step parse skips option values, because crane-remote rewrites `zig build` to `zig build --cache-dir <dir>`, and `--summary line` would otherwise count as a step.
2. crane-ledger.sh `heavy-mb <key>...` sizes the heavy roots by the ledger's learned rule (the largest of the last 3 peaks x 1.1 + 256 MB), else HEAVY_GB.
3. The build-mode tracker recomputes with the heavy size the build was admitted at (`heavy_mb=` in its entry).
Result: a release console holds 19,437 MB where it once held 43,008, and a wpt-runner build 17,379 MB, live on chat3 at 3:20 PM ET.

**Takeaway**: **A per-class formula charges every build for the worst case. Size from the roots the build itself runs, as the host has learned them, and record the size admitted so later recomputation uses it too.**
