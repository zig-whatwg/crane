# Testing: A work counter bounds only the paths that count into it

**Date**: 2026-12-11
**Lesson**: A test that bounds work with a debug counter (passes over class values, style reads) proves only that the paths which increment the counter stay inside the bound. A second path doing the same work without counting passes the test unseen. Before calling the work bounded, profile the real workload and check that the profile's top frames are paths the counter sees.

**Why**: #315 moved the selector matcher's class checks onto the values table's token lists, and counted every pass over a class value's bytes in `attribute_values.Table.class_scans`. Its test bounded that counter, and it passed. But the style engine's rule-bucket look-up (`sheet.Contents.collectCandidates`, `Buckets.Keyed.collect`) still ran `std.mem.tokenizeAny` over `ElementKeys.class_name`. It did that once per style sheet and again per `::before`/`::after` request, on every element of every update, and it never touched the counter. The test's claim ("no pass over its bytes after the first split") was wider than its counter.

**What Happened**: With #315 merged, a 1 s `sample` every 2 s of techcrunch.com in the release console still put the style work forced by layout reads at 50% of the window agent's thread. The top function was `mem.TokenIterator(u8,.any).next`, the class split the test said was gone. Resolving the callers in the sample (`style.engine.matchContents`, offsets +320/+1428/+1464, which is collectCandidates inlined, and `Keyed.collect`) found the second path. Routing that path's splits into the same counter (a debug pointer in `ElementKeys`) turned mtq1's own test red: 1,263 passes on its first read, against a bound of 240. A new case recorded 24 passes for one element under 6 sheets. The fix reads the table's token list once per element per resolution.

The same session found two more whole-document costs a counter-free reading had missed. The rendering step's CSS-image and font selection read every element's style after any DOM change (22% of theguardian.com's agent thread; red: 8,014 style reads for one insertion into 2,000 elements). `window.length` walked the whole document for frame containers on every call (2.7%).

**Fix**:
1. Profile the real page with the release console (`sample` every 2 s on macOS, `perf record --call-graph dwarf` on Linux). Split the agent thread by innermost function (tmp/load119/kit/sample_cats.py, perf_cats.py).
2. For a hot leaf, resolve its callers by offset in the sample, rather than assuming it comes from the function a recent fix touched.
3. When a second path does the counted work, route it into the same counter first. The existing test then turns red, which is the honest red, before the fix lands.

**Takeaway**: **A counter-bounded test proves only the paths that count into it: check that the hot frames on a real profile are paths the counter sees before calling the work bounded.**
