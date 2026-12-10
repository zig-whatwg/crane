# Testing: A "the sides share no level" qualifier admits every clean regression - replay the qualifier before you count its saving

**Date**: 2026-12-10
**Lesson**: A rule that says "read this row again when its sides share no level" is not a rule about odd rows: tight launches wholly apart (every tip launch above every base launch, which is what a real cost looks like on a quiet host) are two levels that the sides do not share, so the qualifier admits every clean regression at any ratio - and a second read that can clear one is a loophole: cap the qualifier by the approval's own range.

**Why**: The levels test (cost.joint) groups both sides' launches and calls two groups apart by more than their width two levels; a tip wholly above the base is exactly that, with no launch of either side on the level of the other. The plain rule then reads the row, and the rule's text for the second read ("or any row the plain rule reads because its sides share no level") qualifies it whatever its ratio.

**What Happened** (lane nearbar1): the first test of the 1.065 boundary used tight launches 7% above the base's and expected "1.07 is not read again"; it failed because that pass is two unshared levels, which qualify. Replaying the qualifier over the 177 kept cost reports found 15 such rows, 7 of them above 1.065 (up to 1.607, `style.geometry-read`, a real regression); the integrator caught that a second read that could clear a 60% regression was outside the user's approval.

**Fix**: read the replay, not the sentence. The user approved a re-measure for a row 3.0% to 6.5% over, and a noisy second read could clear a real 60% regression, so the cap (1.065 on the medians) applies to every qualifier, levels or not (main, [ruling nearbar1-4]); the boundary is tested with the levels as they are and with them removed, and merge_gate refuses a cleared row whose first read is above 1.065.

**Takeaway**: **Before counting what a qualifier saves, run it over the recorded cases and read which ones it admits: a qualifier named for the odd case can be the common case, and the rule's price and its loophole are then the same set of rows.**
