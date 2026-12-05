# Architecture: A kept style serial is sound only when nothing resolved the element since it was marked

**Date**: 2026-12-05
**Lesson**: When an invalidated element re-resolves to the style it had and keeps its serial so its descendants stay cached (Blink's StyleRecalcChange), the update may skip its subtree only if no read resolved the element between the mark and the update: the descendants hold the serial of the element's last resolution before they were resolved, and a read in between may have moved it without walking them.

**Why**: Crane's descendants validate against their parent's serial (Cached.parent_serial). The push update (HTML "update the rendering" step 16, at a geometry read) walks only marked subtrees, and C1 [ruling stylerecalc1-2] lets an invalidated element keep its serial when its re-resolution is inheritedEqual and nonInheritedEqual. "Its serial did not change during the update" is not "its descendants are current": getComputedStyle(element) between the change and the update re-resolves the element alone (the pull path walks the lineage, not the subtree), giving it a NEW serial; the update then re-resolves nothing (the cache is valid), sees the serial unchanged, and skips a subtree whose caches still name the old serial - so their transitions would start at a later read, not at the update.

**What Happened**: Lane stylerecalc1 batch 2. The first draft of updateInvalidated compared the element's serial before and after its own update step. Reviewing the pull path's interaction showed the read-in-between case (and a second one: mark, read with a new serial, mark again with a subject-only name, update keeps the read's serial). The seeded exactness proof (pull and push checks over random changes, reads between them) is what would catch it; the unconditional-keep probe proved that proof fails on a source that keeps serials it should not (18 of 22 tests).

**Fix**:
1. ElementStyle.Walk gains `resolved`: resolvedStyle sets it when it resolves an element whose `subtree` mark is set; collectMarked keeps it for the update; walk.update clears it.
2. updateInvalidated takes the keep path only when the element's cache is still invalidated with keep_serial at the update's start, `resolved` is clear, and the update's own resolution kept the serial; otherwise it walks the whole subtree as before.
3. A shadow host never keeps (its shadow tree reads its attributes beyond selectors), and every change that reached the element only as a subject must agree (keep_serial is ANDed across marks).

**Takeaway**: **Skipping a subtree because its root "kept" its serial needs the serial the descendants last validated against, not the one at the update's start: track any resolution between the mark and the update and fall back to the full subtree walk when there was one.**
