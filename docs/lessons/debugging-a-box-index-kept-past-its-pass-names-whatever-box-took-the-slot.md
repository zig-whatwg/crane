# Debugging: A box index kept past its pass names whatever box took the slot since

**Date**: 2026-12-18
**Lesson**: An index into a pool with a free list, kept after the pass that made it, is a dangling reference: the slot is handed out again, often at once, so key what you keep by the node it stands for and resolve it when you use it.

**Why**: box_tree's boxes live in one list, and a freed box's slot goes on a free list that hands out the last slot freed first (`Tree.add`). A pass that frees a box and then makes another, such as a regeneration that frees the old level and then wraps the new one's inline runs in an anonymous block, gives the new box the old one's index. A check that the index is "not free" and "not stale" passes for that new box: it is live, and an anonymous box stands for no node, so it is never stale.

**What Happened**: Lane geo7 (GitHub #584) kept, for each display: contents element, the index of the box whose level holds its children's boxes (`Tree.contents`), so a removal read lazily could find them after the element was freed. In fuzz seed 0x22ce696a284c6eb7 the element went display: none in the same batch as a structural restyle of its parent. The parent's new box was generated without meeting the element as display: contents, so the entry still named the old parent box. That slot became the new level's anonymous block around a text. When the element was removed alone, the removal read that anonymous block as the level and generated it again, which emptied it. The verifier said "node 0 (anonymous_block): box 0,450 800x0, the whole layout 0,450 800x10". Option (a) of ruling geo7-5 would have hidden this batch (the child was moved, so its reports took the regeneration path) and left the bug. The deterministic test traced the free list by hand: incremental_test.zig "a display: contents element removed with no box regenerates the level it was generated into, found by that level's node".

**Fix**:
1. Keep the level's node id (`Tree.levelNode`: the box's node, or past an anonymous box its nearest ancestor's), not its box index.
2. Resolve it at use with `tree.of(node)`. No box means the level is gone and there is nothing to do. A box means the node's current level, which is safe to generate again however old the entry is.
3. Look for other indexes kept across passes. `roots` (boxes to lay out) is one, and it is safe only because laying out a recycled slot is extra work, never a wrong box.

**Takeaway**: **A slot index kept past its pass points into a recycled pool: key what you keep by the node it stands for, and resolve it when you use it.**
