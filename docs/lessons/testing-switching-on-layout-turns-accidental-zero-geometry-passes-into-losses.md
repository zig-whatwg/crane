# Testing: Switching on layout turns accidental zero-geometry passes into losses

**Date**: 2026-12-16
**Lesson**: While every box measured 0x0, any WPT subtest that compares two geometries (one rect's bottom against another's, one host's height against another's) passed by accident. A renderer turns those passes into losses unless it lays out the case the test is about, and the A/B lists them as lost PASSes, not as gains.

**Why**: Before #511 the HTML headless renderer was off: offsetHeight, getBoundingClientRect and checkVisibility answered 0, 0x0 and `true` for every element. `assert_equals(a.bottom, b.bottom)` held for any two elements. Main's checkVisibility always returned true, so "the picker's option is visible" held as well.

**What Happened**: The early FULL A/B of #511 gained well over a thousand upstream subtests and cut the blocking files by more than a hundred. It also lost 9 PASSes, all of this kind:
- span-limits.html compares a rowspan cell's bottom with the last row's (table layout, phase 3: ruled);
- delete-to-make-editing-host-empty and editing-host-with-only-out-of-flow-child compare an empty editing host's height with a filled one (Blink's HasLineIfEmpty: fixed);
- select-pseudo-open-* call checkVisibility() on options of an open customizable select (the select was laid out as a replaced box, so its options had no box: fixed);
- sandbox_004 compares an object's size with 300 (an object showing its fallback is no replaced box: fixed).

**Fix**:
1. Run a FULL A/B early, as discovery, before the gate round, so each loss can be traced to the case the renderer does not lay out yet.
2. For each loss, read what geometry the test compares and lay that case out as the spec says. Where that needs a later phase (tables, grid, flex), bring the subtests to main with the phase's issue for a wpt-loss ruling.
3. Never keep a no-box answer as a fallback "to keep the pass": the pass was never real.

**Takeaway**: **A pass that only held while every box was 0x0 was never a pass. Find these early with a discovery A/B, lay out the case each test compares, and bring only the ones that need a later phase to a ruling.**
