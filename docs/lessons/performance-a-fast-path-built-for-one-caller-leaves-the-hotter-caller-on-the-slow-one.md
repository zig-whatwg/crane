# Performance: A fast path built for one caller leaves the hotter caller on the slow one

**Date**: 2026-12-11
**Lesson**: When you add a faster representation for one consumer, find every other consumer of the old one and check which of them is hottest. In particular, check each consumer the fast path was explicitly turned off for, and why.

**Why**: Lane nd2 gave every class value an interned token list and gave compiled selectors a cached token id, so a class check became id == id. It did this for DOM queries only (`Matcher.class_ids`). The style engine's matcher stayed on the byte compare: a substring search of the element's whole class attribute for every class selector it tried, on the element and on every ancestor a descendant combinator walks. The selector's cached id is a weak, per-table cell, and the UA sheet's selectors are shared by every Browser's thread. Writing that cell from style matching would have raced, so turning it off for style was right. But it left the far hotter caller on the slow path. On Airbnb's atomic CSS, 375.8 M class checks scanned 62.5 GB of class bytes during one load: 78% of the CPU. Each getBoundingClientRect after an insertion cost half a second.

**What Happened**: Lane mtq1 batch 2 (GH #315) started from a wrong hypothesis: that a microtask checkpoint ran inside the getter. A probe ruled it out in one run. A counter build on the real page then split one read's time: the binding, the realm enter/leave, the pre-gate steps, the gate and GC were all noise, and the style resolution was everything. A flat perf profile put mem.eqlBytes and mem.findPos at the top. The fix had two halves:
(a) Style matching reads the element's token list and looks the selector's name up in the values table, without interning it and without writing to the selector.
(a2) The look-up is kept for one style update, keyed by the selector's bytes: a hit holds while no record is freed, a miss while none is made.
Airbnb's getBoundingClientRect went from 2.9-4.8 s per load to 0.2-0.6 s, and the page's load event from about 60 s to about 2 s.

**Fix**:
1. Profile the real page before designing anything. A probe that rules out the leading hypothesis costs one run.
2. When a fast path is gated off for a caller, write down why. Then find a shape that gives that caller the speed without the hazard: here, a read-only look-up instead of the shared cell.
3. Pin the hazard with a test: matching must leave the values table's record count unchanged, and a freed record whose slot is reused must not match the old name.

**Takeaway**: **A fast path you add for one caller is only half done until you have checked the other callers of the slow path, especially the ones you turned it off for.**
