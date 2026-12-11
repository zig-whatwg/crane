# Debugging: A cost test that times out every run is a scaling bug - measure it at three sizes

**Date**: 2026-11-29
**Status** (2026-12-10, lane crt1 batch B, GH #61): fixed. Selection.modify keeps each inline formatting context it lays out (visible_position.Cache, owned by the document's Selection) while the DOM tree version and every style fact the layout read are unchanged ([its lesson](architecture-a-cache-of-style-derived-layout-must-re-read-what-it-read.md)). The four sl2-cost files went from TIMEOUT to OK, about 10 s each: modify 22.5 us per call on 1,000 Text nodes, against 17.6 ms before.
**Lesson**: A Crane cost test that hits its ceiling every run is not "a hang to find what it waits on" until a probe has timed one call at three input sizes; linear growth in the input names a per-call recomputation, and the per-call cost times the loop count predicts the timeout.

**Why**: Cost tests loop an operation 100,000 times over a fixed fixture. A change that turns one call from constant to linear in the fixture multiplies the file's time by the fixture's size, past any ceiling, and since tests/wpt/crane/ is not in the worklist nothing gates it.

**What Happened**: crane/sl2-cost-character-boundaries.html and -attached.html timed out at 60 s in every run of gatefix1's scan (queue 61, item c). A probe (collapse, then Selection.modify('move', 'forward', 'character'), 2,000 calls per size) measured 43.8 us per call at 10 Text nodes, 190.5 us at 100 and 1,757.6 us at 1,000, against 2.3-2.8 us for the collapse alone: about 1.7 us per Text node per call, so the file's 2 x 101,000 calls at 1,000 nodes need about 350 s. src/html/execcommand/visible_position.zig makes a new Context for each modify, and its first text read (Context.textInfo) lays out the whole inline formatting context (InlineBuilder.build over every Text node in the block). The cost arrived with a198a972b (2026-11-12, modify over visible positions); Blink keeps its inline layout data on the block until a DOM or style change. Queued as item 65 (visible-position-cache) for an editing lane.

**Fix**:
1. Time one call at 10, 100 and 1,000 of the fixture's unit (a probe in tests/wpt/crane/ that reports the numbers in a failing assertion's message, deleted after).
2. Linear growth: find the per-call setup that walks the fixture (here a per-call cache that starts empty).
3. Predict the file's time from the per-call cost and the loop count before calling it a hang.

**Takeaway**: **A cost test that always times out is measured, not waited on: three sizes tell constant from linear, and a per-call context that rebuilds a whole-block structure is the usual cause.**
