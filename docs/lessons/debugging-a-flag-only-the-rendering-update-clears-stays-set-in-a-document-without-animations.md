# Debugging: A flag only the rendering update clears stays set in a document without animations

**Date**: 2026-12-09
**Lesson**: A per-element flag that only the step-16 update clears is never cleared in a document that declares no transition or animation, so a cache gated on it stops working there for good. Gate such a cache on a counter that every style resolution moves.

**Why**: In Crane, recalculateStyles returns at once for a document that declares no transition or animation (`!engine.declaresAnimations()`). That document's reads resolve lazily, through the read element's lineage, and the marked-path update (updateInvalidated, collectMarked) never runs. Anything that update alone resets stays as the first read left it.

**What Happened**: Lane stylerecalc1, batch 5 (queue 233), memoized the descendant-set walk of a root. The memo held only while the root was still invalidated and `!Walk.resolved`, the flag a lineage read sets on a marked element and only the update clears.

The targeted A/B found css/selectors/invalidation/has-complexity.html timing out. That page declares no transition. It appends 25,000 spans under `main:has(span)` and reads the subject between loops.
- The first loop was fine: the memo walked main once.
- The read of the subject resolved main through the lineage, which set its Walk.resolved.
- Nothing cleared that flag again, so in every later loop each append walked main's whole subtree.

The tests had never seen this, because their fixture declares `transition: opacity` on `.card`, so every geometry read there runs the update and clears the flag. A `sample` of a standalone copy of the page in the release console showed the cost directly: 2,000 appends after the read took 507 ms at the tip and 2 ms at main.

**Fix** (ab881a77d):
- The memo now records the event loop's style serial, `registry.style_serial`: a u64 that every resolution moves through effect_stack.nextStyleSerial and that is never reused. A memo stands only while that serial is unchanged.
- Any read that could consume what the walk marked resolves the root first, so it moves the serial. So does any update.
- A removal epoch covers address reuse (Features.noteRemoved).
- The red (cb9f4f84e, 96ee3a873) reproduces the WPT page's conditions: no transition, every element read once, then a read of the subject between two append loops. It counts the walks: 200 at the old code, 1 at the fix.

**Takeaway**: **Before gating a cache on per-element state, check what resets that state in a document with no animations. A flag the rendering update clears can stay set forever there. Key the cache on a counter every resolution moves, and give the red a document without transitions, because a fixture that declares one hides the bug.**
