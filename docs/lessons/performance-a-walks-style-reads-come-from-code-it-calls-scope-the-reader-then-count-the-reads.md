# Performance: A walk's style reads come from code it calls; scope the reader, then count the reads

**Date**: 2026-12-18
**Lesson**: A tree walk's style reads come mostly from code it calls: host callbacks, a name computation, pseudo-elements. Open the reader on the document for the walk's extent so those reads go through it too. Then count the reads per element: a check that reads every ancestor makes the read count grow with depth, and cheap reads do not fix that.

**Why**: The accessibility tree made 61 style reads per element on the documentation page and 183 on a 21,000-element article. The walk's own code made few of them. Most came from what it calls: html's focus and inert answers through `Options`, `generatedPseudos` and the pseudo-elements' styles, and AccName's hidden check. A `TreeStyleReader` passed as a parameter reaches none of them unless every signature between dom/ and html/ changes. A reader installed on the document's style engine for the walk's extent reaches all of them without a signature change. The browsers work the same way: they read style from a lifecycle that is updated once and then frozen for the read (Blink serializes the tree under ScopedFreezeAXCache; Gecko and WebKit flush once and read frames or renderers).

**What Happened**: Lane treeread1 (GitHub #597).
- The scope took the active-sheet checks from 445,154 to 2 per getFullAXTree on the documentation page.
- The reads were still 31 per element there and 91 on the article.
- A census with a candidate change found where they came from. `displayHidden` read computedStyle on every ancestor of the node it checked, once per check: two thirds of the article's reads.
- One read answers that check. The node's read resolves its whole lineage, and every ancestor's cached style is current after it (`displayNoneInFlatTree`, the same idea as renderedInFlatTreeWith's walk). The article's reads fell from 1.92 M to 0.67 M.
- Together: the article's warm getFullAXTree went from 36.8 G to 10.4 G instructions, and its MCP take_snapshot from 40.3 G to 14.0 G.
- The depth test's first page held bare spans. The tree ignores them and never names them, so no hidden check ran and the red passed at the old code. Buttons, named from their contents, made it fail by name: 21,286 reads at 4 deep against 65,062 at 40 deep.

**Fix**:
1. Each walk opens a scope: `TreeStyleReader.open(document)`, and `defer scope.close()`.
2. Count the walk's reads (`Rare.style_reads`, Debug), not only the setup they pay. Bound the lineage entries by the reads, and the reads by depth.
3. A check over a node's ancestors makes one read and walks the cached ancestors.

**Takeaway**: **Put the reader on the document, not in a parameter: a walk's reads come from code it does not own. Then count the reads: an ancestor-by-ancestor check multiplies them by depth, and making each read cheap does not fix that. A red test must exercise the path: a page whose nodes are never named never runs the name's checks.**
