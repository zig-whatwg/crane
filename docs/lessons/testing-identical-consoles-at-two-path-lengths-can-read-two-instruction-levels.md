# Testing: Identical consoles at two path lengths can read two instruction levels (withdrawn: see Status)

**Date**: 2026-12-14
**Lesson**: Two byte-identical copies of one console, timed as the two sides of an A/A, read one Linux row OVER THE BAR on instructions: `style.adopted-array-construct` 1.466, each side on a level of its own in all seven launches. The level followed the length of the copy's directory path. It did not follow the side, the harness, the run order or the bytes. A cost pair whose two consoles live at paths of different lengths (a store's `~/crane-costbase/<sha10>/console` against a lane's `<mirror>-bins/tip-<sha9>`) can therefore read a difference no code made.

**Why**: The row is bimodal per launch: 2290 M against 2850-2930 M instructions in six lane windows of 12-11..13, and 2290 M against 3357 M at main a94ffc201. Rule (a), level against level, clears a bimodal row only when both sides reach both levels. When something outside the bytes pushes each side toward one level, the medians land on different levels and the plain rule reads a cost. The suspect, not proved, is the initial stack's alignment: argv[0] and the environment sit at the top of the stack, so a longer path shifts every address below them, and some code on this page takes a path whose cost depends on an address.

**What Happened**: Lane build435 (GH #435) ran the base harness's A/A over two copies of main a94ffc201's console on server1 (W_old), then two checks on the page alone (wpt-results/lanes/build435/evidence/):

| copy | its directory | windows | launches on the high level |
|---|---|---|---|
| B1 | `.../base-a94ffc201` | W_old (base), swap check (tip) | 0/7 + 1/7 = 1/14 |
| B3 | `.../base-a94ffc20x` (same length, another name) | path check (tip) | 1/7 |
| B2 | `.../base-a94ffc201-b` (two longer) | W_old (tip), swap check (base) | 7/7 + 5/7 = 12/14 |
| B4 | `.../base-a94ffc201-zz` (two longer, another name) | path check (base) | 3/7 |

The short paths read 2 of 21 launches high and the long paths 15 of 21. Swapping the sides did not move the level, and neither did the name; the length did. Every copy passed `sha256sum -c`.

**Fix**: GitHub #443 (0.1, the next batch): `perf_bench window` runs both sides of a pair through paths of one length, with one argv[0] length and one environment; an A/A at two path lengths must read within the bar on every row; the row's address dependence is chased as far as one trace goes. Until then, give a pair's two consoles paths of one length (lane build435's W_new: `tip-79487432e` and `tip-79487432f`).

**Status** (2026-12-14 2:29 AM ET, lane build443, GitHub #443, [ruling build443-2]): the path-length cause did NOT reproduce, so it is withdrawn. The test that should have shown it, the same row at 14 launches a side on server1 at a quiet hour, read 0 of 14 high on both of the original copies (B2 against B1), 0 and 0 through hard-linked dirs of one length, and 2 of 14 on the SHORT path when one inode was started at two lengths. Over the night, 18 of the 49 launches between 11:04 PM and 12:03 AM were high, and 6 of 126 after. The high level comes and goes with conditions on the host, not with the copy or its path. The per-copy split in the table above was chance and timing: it was a hypothesis named from a mechanism (argv and the environment on the stack; perfmove1's links had already made both one length), never a measured cause (lesson debugging-a-cause-named-from-a-mechanism-is-a-hypothesis-until-the-measurement-that-showed-the-symptom-is-repeated.md). What stands is the gate problem: a bimodal row whose two sides happen to land on different levels reads as a false cost (#443, retitled). The cause, traced the same morning: a V8 concurrent major collection that lands inside the timed loop in some launches, with most of the gap on the worker threads (lesson testing-a-bimodal-instruction-row-is-a-gc-landing-in-the-timed-loop.md).

**Takeaway**: **Byte-identical is not measurement-identical: a console's path length reaches its stack, and a bimodal row read with each side on its own level is a placement effect until an A/A at equal path lengths says otherwise.**
