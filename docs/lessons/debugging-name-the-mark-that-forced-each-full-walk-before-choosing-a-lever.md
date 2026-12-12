# Debugging: Name the mark that forced each full walk before choosing a lever

**Date**: 2026-12-12
**Lesson**: When a style engine re-resolves the whole document too often, log every non-subject invalidation and match each full walk to the biggest such mark made before it. Then log which rule gave that mark its relation. Only then pick the fix. The volume of marks a mechanism makes says nothing about which mark forced a walk.

**Why**: A whole-document walk happens because one element high in the tree was marked so that its subtree cannot keep its caches (`invalidate(node, subject_only = false)`). Many mechanisms mark elements: :has() descendant sets, attribute changes, positional reads, insertions. The mechanism that marks the most elements is the easiest to suspect, but a mark of hundreds of subject-only elements costs hundreds of resolutions, while one non-subject mark on an app root costs the whole document.

**What Happened**: After PR #412 and F2a', nytimes.com still made 5-12 whole-document walks per run. The earlier trace showed :has() descendant-set marking on `body` before many of them, and lane load119 expected has_subjects to be the volume. A second trace (wpt-results/lanes/load119/hs-trace-7d6066400) did two things.
- It counted the marks of each has_subjects walk: 190-250, all subject-only.
- It attributed each walk to the biggest non-subject-only mark made before it.

71 of 77 walks in one round (35 s; load at 52 s), and 3-5 of 5-7 in the others, came from one line: the positional-reads branch of `childListInvalidation`. It marked every child of <body> non-subject whenever an ad script went into body or came out. A third log, written where `Features` is built, printed the one rule responsible: `.g-infobox.svelte-1g6f687:first-of-type .g-infobox_inner` (:first-of-type in an ancestor position). A CSSOM probe of document.styleSheets in Chrome and in Crane had not found it.

Blink handles this shape with the NthSiblingInvalidationSet: it matches every sibling, and its sibling-descendant set holds only `.g-infobox_inner`. F2c ([ruling load119-22]) gave Crane the same: positional_subjects, plus first_child_subjects and last_child_subjects for :first-child and :last-child. The red test counted 1,203 resolutions per insertion.

**Fix**:
1. Log each non-subject mark with its call site, the node, its depth, its descendant count and the DOM change that reached it (entry and name). Log each whole-document walk with its time.
2. Attribute each walk to the biggest non-subject mark since the previous walk (`nonsubj.py` in the evidence directory). Ignore subject-only marks for this.
3. Log the rule that set the relation, at feature-build time. A CSSOM probe misses sheets that come and go, and the rules in closed shadow trees.
4. Read how Blink invalidates that exact rule shape before designing the fix.

**Takeaway**: **Attribute every full walk to the one non-subject mark that forced it, and print the rule behind that mark; counting marks per mechanism points at the wrong lever.**
