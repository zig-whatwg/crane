# Architecture: A list kept in tree order at registration must hear DOM "move"

**Date**: 2026-12-11
**Lesson**: When a list that was sorted on every read becomes a list kept in tree order as entries register, every path that changes an entry's place without re-registering it needs its own hook. DOM "move" (moveBefore) is such a path: it runs the moving steps, not the removing and insertion steps.

**Why**: A sort on every read is correct whatever happened since the last read, so it hides every path that moves an entry. The bookkeeping that replaces it is correct only for the paths it hears. HTML takes a style, link or SVG style element out of the document's sheets in its removing steps and puts it back in its insertion steps. A move runs neither. The element stays registered at the place it had, and the cascade then reads the sheets in the wrong order.

**What Happened**: Lane load119 ([ruling load119-12], GH #119) replaced `buildActive`'s sort of every sheet owner, 10-12% of techcrunch.com's window agent before load, with an insertion at the owner's place in tree order (`StyleEngine.insertOwner`, after Blink's TreeOrderedList). The red, a step count of the bookkeeping, and an order pin of insertions at each end, moves through removal and reinsertion, depth and a shadow tree, both passed. The fix also added a Debug check that the owners are in tree order at each rebuild. The full Linux gate then panicked in that check on `move1_sheet_order_test` ("moveBefore reorders the style sheets it moves"). Lane move1 had made a moved owner call `sheetsChanged` from the moving steps, and that was enough while every rebuild sorted. Nothing in the new design re-placed the owner. The step-count red could not see it, and neither could the order pin: neither test moved an owner with moveBefore.

**Fix**:
1. The moving steps for a sheet owner set `owners_unordered`, a byte of StyleEngine's tail padding. `orderOwners` puts the list back with one stable sort at its next read: in `buildActive`, `scopeSheets` and before an insertion's binary search. A moved subtree's owners are placed once, after the whole move.
2. Before replacing "recompute on read" with "maintain on write", list every path that changes what the recomputation reads. For tree order that means insertion, removal, DOM move, adoption and shadow attachment. Give each path a hook or a test.
3. Keep a Debug check of the invariant, as the cascade reads it, at the read. It found this hole on the first full gate.

**Takeaway**: **A sort on every read hides every path that moves an entry. When you replace it with order kept on write, enumerate the paths that move entries - DOM "move" runs moving steps, not removal and insertion - and leave a Debug check of the order where it is read.**
