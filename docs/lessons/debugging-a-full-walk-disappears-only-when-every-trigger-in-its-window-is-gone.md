# Debugging: A full walk disappears only when every trigger in its window is gone

**Date**: 2026-12-12
**Lesson**: When whole-document style walks run back to back, each one about as long as the gap between frames, removing some of their triggers removes no walk. The rendering loop runs the next full walk as soon as any trigger fired during the previous one. Before predicting a wall-time gain from removing triggers, list every trigger in each walk's window. A walk goes away only when its window holds none.

**Why**: A full walk on nytimes.com took about 490 ms, about 78 µs for each of 6.3k elements. While it ran, the page kept inserting slots, adding shadow-tree sheets, defining custom elements and editing SVG `<use>` trees. Any one of those makes the next step-16 update, or the next forced read, a full walk again. So walks were paced by their own duration, not by how many causes there were. The count of walks a fix removes says nothing about wall time unless the fix empties whole windows.

**What Happened**: Lane load119's plan 1 ([ruling load119-26]) turned slot assignment changes and slot insertions into local invalidations. On paper that removed 2-3 whole-document walks per load, and its tests showed 1,211 resolutions falling to under 30. The re-time on chat2 showed no change: before and after interleaved, DCL medians were 6,778 and 6,826 ms (wpt-results/lanes/load119/timing-319b1ac79). The pre-DCL trace (predcl-319b1ac79) explained it. There were 13 whole-document walks before DCL at about 490 ms each, and the main thread was 94% busy. Each walk's window held several triggers: slot changes, shadow `<link>` sheets with an @import of web-fonts.css, `:defined` changes on custom elements, SVG `<use>` instance-tree edits, and two the trace did not name. Plan 1 emptied no window, so every walk stayed.

**Fix**:
1. For a page with back-to-back full walks, attribute every walk to all the triggers since the previous walk, not only the biggest. Use the generation trace's `gen-*`, `sheet-new` and `unhandled` lines.
2. Predict a fix's wall gain as (windows the fix empties) x (walk time), and state it before building ([ruling load119-29]).
3. Attack the walk's cost too (time per element): a cheaper walk shrinks every window, the legitimate triggers' included.
4. Re-time with the old and new builds interleaved on the same host in the same hour. The page changes between runs; nytimes.com grew by about 100 requests between 3 and 8 PM ET.

**Takeaway**: **Back-to-back full walks are paced by their own length: a trigger fix gains wall time only when it empties a walk's whole window, so count the windows a fix empties, not the walks it touches.**
