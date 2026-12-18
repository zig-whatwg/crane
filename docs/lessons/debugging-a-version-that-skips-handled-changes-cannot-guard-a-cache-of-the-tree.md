# Debugging: A version that skips handled changes cannot guard a cache of the tree

**Date**: 2026-12-18
**Lesson**: The style engine's tree version moves only for DOM changes that style invalidation did not handle. A cache that must see every change to the tree - a TreeStyleReader's lineage and ancestor filter - has to compare the DOM tree version as well.

**Why**: `StyleEngine.styleTreeVersion` is the DOM tree version (`refcount.treeVersion`) minus the changes the invalidation handled (`Rare.invalidation.handled`). That is right for the cached styles it keys: a handled change marks the styles it affects, and those marks are what make them resolve again. A class added to an ancestor is such a change, so it leaves the style tree version where it was. A TreeStyleReader keeps two things no mark reaches. One is the lineage it walked, whose entries it reuses while each still holds the same style. The other is its ancestor filter's stack, which holds the ids and classes the ancestors had when they were pushed. With the old class still in that stack, the filter rejects a rule that now matches, and the read returns the wrong style. Debug builds catch this because they match every rejected candidate anyway; a release build does not.

**What Happened**: Lane treeread1 (GitHub #597) opened a TreeStyleReader on the document's style engine for the extent of each whole-tree walk. One test covered the release build's fallback: a read that finds the reader's inputs moved prepares them again. The test added the class `zz` to an ancestor under an open reader, with the Debug assertion turned off. It then panicked with "the ancestor filter rejected a rule that matches". The inputs had not moved: the tree version, the generation and the slot version were all unchanged. So the fallback never ran, and the stale filter rejected `.zz .item`. mdperf1's reader had the same hole. The dumps it serves run no script, so nothing could reach it there.

**Fix**:
1. `Prepared` keeps the DOM tree version it was taken at (`dom_version`). `readerInputs` compares it alongside the style tree version, the generation and the slot version. It moves on every attribute, text and tree change (`refcount.bumpTreeVersion`).
2. Preparing again now also empties the reader's filter, not only its lineage.
3. The test, `tests/html/treeread1_read_scope_test.zig`, checks that the read after the change gives the new style and that the reader counts exactly one re-prepare (`reprepares`). It is the release fallback's own test, with `assert_stable = false`.

**Takeaway**: **Before using a version as a cache's guard, check what it skips. A version built for invalidated styles (DOM changes minus the handled ones) cannot guard anything the invalidation does not mark. Guard such a cache with the raw DOM tree version.**
