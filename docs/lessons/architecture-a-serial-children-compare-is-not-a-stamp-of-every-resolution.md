# Architecture: A serial children compare is not a stamp of every resolution

**Date**: 2026-12-10
**Lesson**: When a cached value is reused for two jobs, giving one job a relaxed rule breaks the other. Crane's style serial was both "what my children inherited from" and "this style was resolved again". Keeping it across a change only children cannot see broke every check that read it as a resolution stamp.

**Why**: Batch 7's serial-chain change (Blink's kNonInherited difference) keeps an element's serial when its new style differs only in values no child reads, so its descendants keep their caches. Before that change a re-resolution always took a new serial, unless the style came out identical. The seeded exactness tests read "the forced read resolved this element" as "its serial changed". Elements whose background changed now kept their serials, and the tests reported them as missed by the update, although the update had resolved them.

**What Happened**: In lane stylerecalc1 batch 7 (#131, [ruling stylerecalc1-23]), the first green at 52d2c212c failed every seeded test, with "changed but was not resolved by the forced read" on opacity and border colors. The code was right; the tests' reading of the serial was the old meaning. The base serial advances on every style change event, so the fix used it:
- The kept-serial path still advances the base serial when the element's own values moved.
- The tests count a resolution when either the serial or the base serial changed.
The `:nth-child` prepend count test also moved, from about 2,700 resolutions to 309, because the items' subtrees now kept their styles.

**Fix**:
1. Before relaxing when a cached key changes, list every reader of it. Here those were: the children's parent_serial, pseudo-elements, the update walk's keep check, transitions' base serial, and the tests.
2. Give each reader the meaning it needs. When one field cannot carry both meanings, use another field that already advances on the other event, as the base serial does, rather than growing the cached record (ElementStyle's size is pinned).
3. Re-read every count test that measured the old behaviour. A count that drops after an optimisation may be the optimisation working, not a bug.

**Takeaway**: **A key relaxed for one reader is a different key for all the others: audit every reader of it, and give each one the meaning it relies on, before relaxing.**
