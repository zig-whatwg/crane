# Architecture: A lazily read removal finds its box by the id it kept, and checks the box is still where the removal happened

**Date**: 2026-12-18
**Lesson**: When DOM changes are reported to a box tree and read later, a removal report must find the removed node's boxes by the id the tree kept, never through the source (by the read the node may be freed), and must check that the box it finds is in the level the node left: an earlier report in the same batch may have generated a box for that node somewhere else from the source as it is now.

**Why**: Lane geo7 (GitHub #584) made html_layout attach and detach one child per DOM insert or remove (protocol 6.9 `.inserted` / `.removed`, naming the parent and the child) instead of generating the parent's whole level of boxes again. Blink, Gecko and WebKit detach a removed node's boxes synchronously, inside the DOM removal (Node::DetachLayoutTree, ContentWillBeRemoved, destroyRenderTreeIfNeeded), so the node, its parent and its boxes all agree when they do it. Crane reads its reports at the next geometry read, after every change in between. Two things follow:
1. The removed node may be freed by then. Its id (a slot and a generation) names nothing, so the source can say neither what it was nor what it holds. Only the box tree's own node-to-box map still finds its boxes. When the node made no box of its own (a freed display: contents element), the parent named in the report is the only safe fallback, so the report carries both.
2. A report read before the removal can already have used the source as it is now. In the fuzz case (seed 0x4ce800fa0c6ee957), a display: contents element was made inline-block and moved to another parent before the read. Its style report found it under its new parent and gave it a box there. The removal report then found that box by the id and detached it, taking it out of the level the element had just moved into, and left its old children's boxes in the level it left.

**What Happened**: The version-3 fuzz (kit/html_layout incremental_test.zig: insertions and removals reported with the child, comments, subtrees built before their insertion, removed nodes freed before the read) reproduced it on its first Linux run. The verifier said "node 13: a different number of child boxes", and the fuzz log's last step showed the style, removed and inserted reports in order.

**Fix**:
1. Look up the removed child's box by its id (`tree.of(child)`), never through the source.
2. Have the pass record every box it generates (`Builder.made`). A box that is not in that set is the one the child had at the last layout, so it is in the level the child left, past any display: contents parent, and it goes. A box made in this pass came from the source as it is now, so leave it, and generate the level the child left again, which frees whatever the child had there. When that level is unknown (a second search found this: the parent had no box, and by the read it made none), lay out the whole document.
3. A child with no box that is alive and a Text node made none. A boxless element alive with no boxed descendant made none. A child freed with no box of its own is unknown, so read the report as a change of the parent's children.
4. Insertion follows the same rule. A box the child already has in its flat parent's level was made from the current source, so leave it. A box anywhere else is stale.
5. Run a long fuzz search (thousands of rounds) before calling it done. Each of the two cases above turned up in a different search, and each seed is now a replay.

**Takeaway**: **A lazy report is read against the source as it is now, not as it was when the change happened: find a removed node's boxes by the id you kept, and act on them only where the removal happened.**
