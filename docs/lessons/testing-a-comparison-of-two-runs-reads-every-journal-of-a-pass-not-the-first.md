# Testing: A comparison of two runs reads every journal of a pass, not the first one

**Date**: 2026-12-13
**Lesson**: An adaptive cost pass keeps its launches past the third in `<pass>/more/journal.jsonl`. A copy of a pass that takes `<pass>/journal.jsonl` alone reads every row on its first three launches, and a row that the window's own verdict called within can read OVER there.

**Why**: The Mac window runs each page three launches, then extends only the pages with an unclear row (`perf_bench window`, `projectDir`: "an adaptive pass's extension beside it"). `perf_bench cost` and `perf_bench shadow` read a pass directory recursively, so they are right on whatever the copy holds; the copy decided what they saw. Three launches of a row on three levels (tip 1.65 and 1.69 G, base 1.57, 1.65 and 1.69 G) can sit apart (every tip launch above every base launch); the seven launches overlap.

**What Happened**: Lane oom418's pair (891c06e99 against 83955295f6, 2026-12-13): `shadow-pair.sh` copied only `default/journal.jsonl` beside the Linux out, and `perf_bench shadow` reported `style.computed-read-form` instructions Mac 1.072 OVER against Linux 1.001: a DISAGREEMENT that the Mac window's own cost report did not share (7 launches, ratio 1.071 by the medians, launches overlapping: within). It was explained, by hand and by [ruling linperf1-5], as a macOS-only three-level row, and a fix of the tool's two-level check was queued. Lane shadow2 re-read the pair with `default/more/journal.jsonl` beside the first journal: `agree - 107 instruction rows compared, 0 disagreements`. The levels code was never the fault.

**Fix**:
1. `tmp/remote/shadow-pair.sh` copies every `journal.jsonl` below the Mac out's `default/` and `second/` (`find ... -name journal.jsonl`), and takes a Mac host `local` for an out kept in a lane's evidence.
2. `tools/perf_bench/shadow.zig` pins the row: the oom418 launches read within on all seven and disagree on the first three.

**Takeaway**: **Before a comparison of two runs is believed, count the launches it read per row on each side against what each run's own report says it ran; a disagreement that appears only in the copy is the copy's, and no change to the comparison's levels or bars explains it.**
