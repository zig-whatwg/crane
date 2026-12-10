# Testing: A "the sides share no level" qualifier admits every clean regression - replay the qualifier before you count its saving

**Date**: 2026-12-10
**Lesson**: A rule that says "read this row again when its sides share no level" is not a rule about odd rows: tight launches wholly apart (every tip launch above every base launch, which is what a real cost looks like on a quiet host) are two levels that the sides do not share, so the qualifier admits every clean regression at any ratio - the second read is cheap there, and it is the only thing that keeps it from being a loophole.

**Why**: The levels test (cost.joint) groups both sides' launches and calls two groups apart by more than their width two levels; a tip wholly above the base is exactly that, with no launch of either side on the level of the other. The plain rule then reads the row, and the rule's text for the second read ("or any row the plain rule reads because its sides share no level") qualifies it whatever its ratio.

**What Happened** (lane nearbar1): the first test of the 1.065 boundary used tight launches 7% above the base's and expected "1.07 is not read again"; it failed because that pass is two unshared levels, which qualify. Replaying the qualifier over the 177 kept cost reports found 15 such rows, 7 of them above 1.065 (up to 1.607, `style.geometry-read`, a real regression).

**Fix**: read the replay, not the sentence: the second read confirms a real cost (it reproduces) and clears luck, at a minute or two a page; the boundary is tested on a reading with its levels removed, and the shared-levels case at 1.08 keeps the "not read again" test. merge_gate holds a cleared row above 1.065 to the report's own words that the sides share no level.

**Takeaway**: **Before counting what a qualifier saves, run it over the recorded cases and read which ones it admits: a qualifier named for the odd case can be the common case, and the rule's price and its loophole are then the same set of rows.**
