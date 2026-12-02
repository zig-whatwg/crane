# Architecture: A map the collector empties at every young collection needs epoch hysteresis, not a floor - and a hash map writes every page of its block

**Date**: 2026-12-01
**Lesson**: Before shrinking or decommitting a hash map's block, check which of its pages it has written: a hash table spreads its entries over every page the moment it grows, so "decommit the untouched tail" returns nothing. And when the table's working set comes and goes with young collections, a fixed shrink floor either holds memory forever (high) or rebuilds the table at every collection (low). Shrink only after a whole collection epoch stayed sparse.

**Why**: Crane's wrapper cache keeps one 17-byte slot per live non-node wrapper in a std hash map. A make-and-drop loop fills the map between two young collections, and each collection empties it. wrap2's floor of 65,536 slots stopped the loop from rebuilding, but it also kept 1.1 MB per realm after a single row of Events. The browsers' tables have no such floor: WTF::HashTable goes down to 8 slots and V8's ObjectHashTable to 16. Blink keeps no map at all for main-world wrappers; the wrapper is a field of the ScriptWrappable. A low floor alone re-pays the rebuild at every collection.

**What Happened**: hardfix3 traced the 1.1 MB held after the attribute rows to the map's block (WrapperCache.setConstructed -> cache.put), and the queue item guessed at a cause: "a recycled large run counts every page where libc's fresh block leaves untouched slots clean". Lane retain1 built a scratch console with three additions: a `.counters` command (map slots, entries, block bytes, mincore resident/modified bytes, and the key/value pages holding a used or deleted slot), the same console on libc's malloc, and a runtime floor knob.
- At the first mark after growth the block was resident on both heaps, every page of it.
- Every key/value page already held a slot. Doubling to 65,536 rehashes ~26K entries uniformly, so the guess was wrong, and option (b) would have returned nothing.
- An env-variant pair measured the knob at 256 slots against 65,536 on one frozen console, with no build: a wrapper `repl-<tag>` beside the console execs it with the variable, and `perf_bench run --same-commit` runs both sides.
- Result: memory-pass steady 0.928-0.939 on the attribute rows, but instructions 1.021 on dom.event-ctor and 1.014 on dom.event-ctor-dict, with the launches apart.

**Fix**: `shrinkMapIfSparse` (wrapper_cache.zig):
- At or below 65,536 slots, it rebuilds only when the count, the peak of the collection epoch under way (`epoch_peak`) and the previous epoch's peak (`last_epoch_peak`) are all at most an eighth of the slots.
- An epoch ends in `freeCell`, when the records one collection took have all been freed (`pending` back to 0).
- The rebuild target is twice the busier epoch, never under 64 slots.
- Above 65,536, wrap2's rule stands as it was.
- Tests: tests/v8/retain1_wrapper_map_test.zig. A burst comes down once the page goes on, and a 400K-Event loop over at least 4 young collections makes 0 rebuilds, counted by `map_shrinks`. A plain-floor mutation turns that test red.

**Takeaway**: **A hash map has no clean tail: measure its occupied pages before designing a decommit. For a table the collector empties every cycle, choose its shrink by epochs: shrink once a whole epoch stayed sparse, and the loop that refills it every cycle never pays for it.**
