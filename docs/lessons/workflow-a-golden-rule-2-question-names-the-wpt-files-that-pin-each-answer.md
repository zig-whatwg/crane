# Workflow: A golden-rule-2 question names the WPT files that pin each answer

**Date**: 2026-12-01
**Lesson**: Before a browser split goes to the user, find every worklist WPT file that asserts either side and Crane's current result there: a ruling made without it can trade a passing subtest and make a file block, and has to be asked again.

**Why**: Golden rule 2's evidence is the spec, the engines' source and wpt.fyi. wpt.fyi can hide the deciding test: its runs do not turn on every mode Crane's runner does (forced colors, here), so a file that asserts one browser's behaviour shows 0/1 in all three there while Crane's runner passes it. The user then rules on the engines' code alone, and the WPT cost of the answer only shows in the lane's A/B, hours later.

**What Happened**: Lane smalls3 (item 5b) found that in forced colors mode Chromium keeps a system-color accent-color while Gecko and the spec compute it to auto, and WebKit has no forced colors mode. The split went to the user, who ruled for the spec (smalls3-11). Writing the red test, the lane met the unit test's note "system color kept (WPT 50)": worklist file forced-colors-mode/forced-colors-mode-50.html asserts Chromium's exception ("... unless forced-color-adjust is none or accent-color is a system color"), Crane passed its one subtest, and wpt.fyi showed 0/1 for all three browsers. Applied, the ruling would have made the file block. The user ruled again (smalls3-12, Chromium's behaviour); the lane reverted two commits and cancelled three queued jobs.

**Fix**:
1. Before sending a rule-2 question: `grep -rl` the property or API in the worklist's WPT directories (and the unit tests that cite a WPT file), read each assertion, and note Crane's current result from the latest sweep journal.
2. Put in the question, per answer: which worklist subtests it passes or fails, and whether a file would newly block.
3. When wpt.fyi shows all three browsers failing a file Crane passes, say why (a mode wpt.fyi runs do not enable), so the 0/0/0 is not read as "no browser cares".

**Takeaway**: **A browser split is decided with its WPT price on the table: name the worklist files that pin each answer and what Crane scores there before the user rules, not after.**
