# Debugging: A navigation keeps its page while its own step is applied - read the left entry at the current step

**Date**: 2026-12-17
**Lesson**: When a cross-document navigation keeps the page it leaves in the back/forward cache, the joint history is already applying the navigation's own step: the new entry is listed, and both `JointHistory.activeEntry` and `listedCurrentEntry` name it - the entry the page was left from is `entryAt(navigable, current_step)`, since the current step moves only once the step is applied.

**Why**: HTML commits the new document inside "apply the push/replace history step", and Crane keeps the leaving page as that document is made (`keepAndReplaceRealm` -> `storeKeptPage`). By then the new entry exists in the list and the step being applied (`apply.current`) points at it; "active" (latest pending) and "listed current" are views that already answer with the navigation's entry. Only `current_step` still names the step the page was shown at.

**What Happened**: Lane bfh1 batch 2 ([rulings bfh1-14, bfh1-15]) records a kept page's latest entry so that a restore at another entry of its document runs "update document for history step application" step 7 (URL, state, popstate). Recording `activeEntry` made every ordinary restore look like one at another entry: popstate fired on a plain history.back() (red: red-entries-popstate-88d5523b4-linux.log). `listedCurrentEntry` did the same (red-entries-popstate-cb2cebbf7-linux.log). A one-run diagnostic that printed the history at the keep - `listed=3 active=3 step=0 apply=true`, entry 2 at step 0 the page's, entry 3 at step 1 the navigation's - showed why, and `entryAt(current_step)` fixed it.

**Fix**: `storeKeptPage` records `entryAt(bc.id, current_step)` when nothing set it; the traversal path that keeps the page it leaves passes its `from_entry_id` explicitly. A guard test logs popstate on the test pages, so an ordinary restore that fires one fails.

**Takeaway**: **"Which entry is current" depends on where in "apply the history step" you ask: during a navigation's own commit the new entry is already active and listed. After the second disproved guess, stop guessing and print the history at the point in question.**
