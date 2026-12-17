# Testing: A perf row set is sized from a dry run in two engines and declared in its page's own text

**Date**: 2026-12-16
**Lesson**: When adding a family of perf rows, (1) write each row's name as a literal in the page's own source, because `perf_bench check-suite` reads the page text and does not follow a loaded script; (2) take each row's `ops` from a first run in Crane and in Chrome, not from a guess: a sample here is tens of milliseconds, not seconds; (3) compare every row's sum across all five engines before trusting a figure.

**Why**: The query rows (GH #548) first took their names from a shared `query-doc.js` (`perf.add(name(...), ...)`); `check-suite` reported 88 workloads the pages "do not declare". The first guess at `ops` gave samples of 0.01-0.4 ms in Chrome and 2 s in Crane (a rotating id whose first match sat early in the document, then 17 times further on the large one). A sample under about 1 ms in Chrome is a read of the timer's resolution, and one over 2 s makes a slow engine (Ladybird's `getElementsByName`: 12 s a sample) run for minutes.

**What Happened**: The lane added 88 `query.*` rows on a 3,100-element and a 53,000-element document. One run of the rows (Crane's release console, Chrome, Firefox, Lightpanda, Ladybird, one launch) gave each row's sample time; `ops` was then set so a Crane sample takes about 40 ms. A second copy of the pages, whose rows posted their sums to the runner's log, gave the same 88 sums in all five engines (so every row does the same work everywhere). That check also showed Ladybird's `querySelectorAll` rows reading 0.1-0.4 ms: its results were right, so the figure is its own cache, which `qsa-generated` and the mixes exist to see through.

**Fix**: Pages carry `perf.add("query.<name>-<size>", queryDoc.row("<name>"))` lines; the row bodies and the `OPS` table live in one script. A sums check is a patched copy of the pages in `tmp/` (never committed).

**Takeaway**: **Declare each perf row's name in the page text, size `ops` from a measured first run in two engines, and have every row post its sum once so five engines can be compared for the same work.**
