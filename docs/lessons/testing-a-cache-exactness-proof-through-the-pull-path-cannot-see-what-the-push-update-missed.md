# Testing: A cache-exactness proof that reads through the pull path cannot see what the push update missed

**Date**: 2026-12-04
**Lesson**: When a cache has two readers - a pull (resolve on read) and a push (an update that walks what changed and fires events as it resolves) - a differential test that compares cached values against values from scratch proves only the pull: reading each value resolves it. Prove the push separately, by what it resolved: record each entry's serial before the change, run the push, record them again, and require every entry whose value a from-scratch resolution changed to have a new serial.

**Why**: Crane's forced style update (HTML update the rendering 16.2.1, run at every geometry read) walks only the subtrees a handled change invalidated, and each resolution there is the element's style change event - where its CSS transitions start. The snapshot that checks values calls getComputedStyle on every element, which resolves whatever the walk skipped: the values come out right whether or not the walk reached them.

**What Happened**: Lane stylerecalc1's walk resolved each invalidated element's DOM subtree. A slot's assigned elements are a host's light children, not the slot's descendants, so a class change on a shadow-tree wrapper above a slot left them unresolved at the read; their transitions would have started late. The seeded pull proof (32 seeds, every relation) passed. A targeted test found it (the slotted element's serial unchanged after the read). The push check added to the seeded test then also failed against the old source - but only after the fixture had rules on the wrappers above the slots and a third of its changes landed in the shadow trees; with the first fixture the case was too rare to be drawn.

**Fix**:
1. Serials (or any per-resolution counter) before the changes, after the push, by a stable label.
2. Values before, and values from scratch after: every entry whose value changed must have a moved serial.
3. Run the new check against the source that had the gap before trusting it: a check that passes there proves nothing.
4. Bias the generator toward the structures the push treats specially (shadow trees, slots), or the seeds never draw them.

**Takeaway**: **A from-scratch comparison read through the cache proves the cache's values, not the update that should have produced them: check the push by what it resolved, and prove the check fails on the broken source.**
