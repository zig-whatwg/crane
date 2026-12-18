# Performance: Count the reads around a restyle, not only the styles it resolves

**Date**: 2026-12-18
**Lesson**: A restyle that resolves exactly the styles a change reaches can still cost several times those resolutions in the reads around them. Each read prepares its inputs and validates its lineage from the root again. Count reads, setups and lineage entries per operation, and attribute their callers, before narrowing the invalidation.

**Why**: Crane resolves style lazily. Every style read pulls its own inputs: the active sheets, the media values, the singletons and the registered properties. It also validates its element's flat-tree lineage from the root. The step-16 update walk and the layout pass are each a long run of reads with nothing changing between them. Unless one walk context serves them, each read pays that setup again.

**What Happened**: GitHub #586 reported that toggling a class on the ancestor of 3,000 elements "re-resolves every descendant". It proposed invalidation sets as the fix. Lane inv1 measured the toggle at main 9177faac7.
- The descendant invalidation sets already existed. The toggle resolved 751 styles: the section, its 250 titles, their 250 `::before` and the 250 links under them. That is the set a browser's recalc reaches.
- The toggle still cost 63.2 M instructions per toggle and geometry read on Linux.
- Debug counters showed about 3,750 style reads per toggle, each with one setup that checked the active sheets twice, and 6.3 lineage entries per read.
- Call branch stacks (`perf record -j call,u`) put a third of the reads in the update walk and two thirds in the layout's re-reads.
- Branch-stack attribution put about 11 M in the setups and 25 to 30 M in the lineage walks. Matching took about 9 M.
- The update walk also resolved each invalidated root twice.
The fix did not touch the sets. Each step was measured with Linux two-point counts on the same page:
- S1: the update walk reads through one TreeStyleReader, so its inputs are prepared once and each read starts at its parent's entry; each root is walked once. The toggle fell from 63.2 to 53.2 M.
- S2: a read's setup checks the active sheets once. The toggle fell to 49.2 M.
- S3: each layout pass reads through one reader scope, opened by the layout source's new beginPass/endPass hooks. The toggle fell to 36.6 M, 42% below main.
A toggle whose rule reaches the whole subtree fell from 339 to 202 M, the same 40%.

**Fix**:
1. Before designing an invalidation change, count per operation: styles resolved (the style serial counter), style reads, `prepare` calls, lineage entries and update-walk visits (the engine's Debug counters in `StyleEngine.Rare`).
2. Split the reads by caller with `perf record -j call,u` (tmp/inv1/lbrcall.py: who calls `resolvedStyleWith`, and how often).
3. If reads far outnumber resolutions, the lever is the read's context (one TreeStyleReader per walk or pass), not the invalidation's breadth.

**Takeaway**: **Resolutions are not the cost of a restyle in a lazy style engine: count the reads, their setups and their lineage walks, and give every walk one read context.**
