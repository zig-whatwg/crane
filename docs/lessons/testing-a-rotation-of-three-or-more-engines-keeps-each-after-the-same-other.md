# Testing: A rotation of three or more engines keeps each one after the same other - balance the carryover with a Williams order

**Date**: 2026-11-30
**Lesson**: Rotating the launch order by one each run puts every engine in every position, but it keeps the cycle. With three or more engines, each one runs right after the same other one in nearly every run. A shared window, whose consoles must not steer one another, uses a Williams design instead.

**Why**: perf_bench's runner ordered run r as the pins rotated by r (runner.zig): `[0,1,2]`, `[1,2,0]`, `[2,0,1]`, ... With two engines that is perfect alternation: each runs first and second, after the other, equally often. With three, console 2 follows console 1 in every run where console 2 is not first (4 runs of 6), and console 1 never follows console 2. A launch's figures can carry what the launch before it left (the kernel still reclaiming the previous process's pages, the reclaim ring's state, thermal headroom). Under rotation, one lane's heavy tip would sit before the same other lane's tip in most launches of a shared cost window ([ruling tools3-1], queue 102), so one lane could move another lane's figures.

**What Happened**: Lane tools3 designed the shared cost window: one base and up to four lanes' tips in one `perf_bench run`. Counting the rotation's adjacent pairs over 6 runs of 3 consoles found (1 -> 2) 4 times and (2 -> 1) 0 times. The runner's test now pins that count, and pins the replacement's balance.

**Fix**: `--order=balanced` (runner.zig `Order`, `launchOrder`). Row 0 is 0, 1, n-1, 2, n-2, ...; row i adds i to each place mod n; for an odd n the reversed rows follow (R = 2n rows; R = n for an even n). Run r of page p takes row (r + p) mod R, so the runs left over beyond a multiple of R fall on different rows on different pages. Over R runs every console holds every position R/n times, and every ordered pair of consoles is adjacent once (even n) or twice (odd n). For two consoles it is exactly the rotation, so a pair window's order is unchanged.

**Takeaway**: **With two engines rotation is alternation; with three or more it fixes who follows whom. When the engines' figures are compared with each other, balance the carryover (a Williams order), not just the positions.**
