# Testing: A detection flag that also picks the code path tests a path production never runs

**Date**: 2026-11-29
**Lesson**: A flag that turns on detection in the bug-finding build (`heap.Config.retire_freed_spans`: make an emptied span inaccessible) was also read as a condition on two fast paths, so in the one run whose job is to find a use after free, every window-thread objects free and every State release took code production does not run; a detection flag may add checks, fills and delays, never choose which path a block takes.

**Why**: Each guard was added locally, for a reason that held where it was written: a span can retire only when it empties, and a block the window cache's quarantine or a bucket's magazine holds keeps its span from emptying, so "skip the holder when retiring" looked like it protected the detection. What it did was move the detection onto other code. The production paths - the lock-free M8-1 quarantine (cacheFree's window-cache branch, `recycleCachedQuarantined`, the cache's verified reissue) and the magazine (`pushMagazine`, `popMagazine`'s verify) - never ran with poison, sites and the 8 MiB quarantine, and the bug-finding sweep's clean gate said nothing about them.

**What Happened** (audit report-B M3; lane hardfix2):
1. M8-1 (066af320b) put `!self.config.retire_freed_spans` in front of cacheFree's lock-free branch; hard1 P1 (500a73445) did the same in `release()` for the magazine ("the bug-finding run, which retires a span the moment it empties, bypasses it").
2. The red tests read production's own counters in the bug-finding configuration: the window cache's `held` after a free in a task (7, not 8), the purge's recycle into the cache's stack, `inMagazine` after a State release (false), and an eviction's victims (0 held by the cache, 4,096 expected).
3. Removing both guards cost the detection nothing it was keeping: the magazine admits a block only when `b.current == no_span or index <= b.current`, the exact complement of `releaseSlot`'s retire condition (`b.current < index`), so no block the magazine takes would have retired its span on that release; the cache and the magazine give their blocks to `releaseSlot` when they spill, flush or drain, and it retires there as before (R3: 48 one-block spans retire 48 - 32 - 1, against 47 when the magazine was bypassed - the magazine's depth, held poisoned and verified on reissue as production holds it).

**Fix**:
1. Grep every read of a detection flag. A read that fills, verifies, records or delays is detection; a read in a branch that chooses which allocator path runs is a path difference, and needs the same justification a build difference does (tools/wpt_build_differences.txt).
2. Test, in the detection configuration, that production's path ran - its own counters or state (here `AgentCache.held`, the cache's stack, `inMagazine`) - so a guard that switches it off goes red.
3. When a detection mechanism seems to need a path off, look for the condition both can share before bypassing: here the magazine's admission and the retire were already disjoint.

**Takeaway**: **A detection build's flags may add checks, fills and delays - never choose the code path. Grep every read of the flag, and test in the detection configuration that production's path is the one that ran.**
