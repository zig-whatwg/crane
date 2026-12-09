# Testing: Replay the kept full journals to choose an early-stopping rule, and keep the guard that catches what the first launches never reach

**Date**: 2026-12-09
**Lesson**: A rule that stops measuring a row early is chosen by replaying past full windows with only their first launches and comparing its verdicts with the full ones, and the variant that misses nothing is the one taken, even when a looser one saves more.

**Why**: A cost pair's verdict is a function of every launch, and some rows read one of two levels by launch: a sample of three can sit wholly on one level and look tight. No reasoning about a rule shows what it misses; the windows whose full journals were kept do.

**What Happened**: Lane costfast1 needed a "clear verdict" rule for adaptive launches (start every page at 3 launches a side, go on to 7 + 9 only where a row is not yet clear). It replayed the 91 windows under wpt-results/lanes whose full journals were kept (27 of them over the bar): each read again with its first 3 launches a side, every page the rule extended given all its launches, the over-bar rows compared with the full window's, the launch time weighted by each page's launch length. "Within at 3 launches" changed the over-bar rows of 4 windows; adding "one level" 3; adding "ratio at most half the bar" 1; adding "all six launches within 5%" none, at 82% of the default pass's launch time and 49% of the memory pass's. The one window the 5% guard saved (hardfix3) held time rows the full method reads OVER level against level with one launch a side on the low level, a level its first three launches never reached. Stepping 3, 5, 7 instead of 3, 7 saved almost nothing (81%, 47%).

**Fix**:
1. Port the verdict exactly as the tool applies it (and check the port against the windows' own cost output; disagreements are older rule versions).
2. Replay every kept window with the candidate rule and list each window whose over-bar rows change, with the rows.
3. Take the rule with no change, and say in the docs what the looser variants would have missed.
4. Prove it again on live consoles: re-run the new method on pairs whose full output exists.

**Takeaway**: **Choose an early-stopping rule on the kept full journals, not on argument: the guard that looks like waste (the 5% spread) is the one that catches the level a three-launch sample never sees.**
