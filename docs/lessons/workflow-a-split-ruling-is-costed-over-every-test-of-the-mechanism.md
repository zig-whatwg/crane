# Workflow: A split ruling is costed over every test of the mechanism, not the test that raised it

**Date**: 2026-11-28
**Lesson**: Before sending main a golden-rule-2 split with its WPT cost, list every WPT file that observes the mechanism, with each browser's result and Crane's for each one. The file that raised the question is one of them, not the whole cost.

**Why**: A split is usually found in one file (an audit finding, a failing subtest), and its cost gets counted in that file. But the mechanism - here, when a `<track>`'s cues are emptied on a src change - is asserted wherever a test happens to check it, often in files about something else. A ruling decided on the first file's count is a ruling on the wrong number. If one of the other files drops to zero passing subtests, it also becomes a 0.1 gate blocker that needs an exemption.

**What Happened**: Lane media2 sent main the track-cue table with "costs 2 subtests" (track-element-src-change.html and -error.html: Chrome 0/1, Firefox 1/1, Safari 0/1). The user ruled for Chrome + Safari on that number. Then a grep of track-element/ for `src` changes followed by `cues.length` turned up src-clear-cues.html: Crane 3/3, Chrome 0/3, Safari 0/3, all failing at "cues.length after setting src expected 0". Under the ruling it falls to OK 0/3, which blocks. The real cost was 5 subtests and one blocking file. The lane went back to main before implementing, and the user, shown the corrected numbers, switched the ruling to the other side (spec + Firefox).

The audit's own finding had the same root. It read "Chrome 0/1, Safari 0/1" as evidence about the same-URL step. But both browsers fail at the file's FIRST assertion (a new URL, cues emptied "immediately") and never reach the same-URL step, which the probe showed all three browsers handle alike.

**Fix**:
1. From the mechanism, not the file: grep the WPT directories it reaches for the API and the assertion's subject (here `src =` / `setAttribute('src'` / `removeAttribute('src'` together with `cues.length`).
2. For each file, fetch every browser's subtest results with their messages (wpt.fyi's per-test JSON: `https://storage.googleapis.com/wptd/<full sha>/<run dir>/<test path>`) and Crane's from the latest journal.
3. Report the total subtests that change, plus every file whose passing count would reach 0 (a blocker that needs an exemption), in the same message as the split's table.
4. For a browser that fails a multi-step test, read the exact failing assertion: it says nothing about the steps after it (lesson spec-compliance-browser-failures-need-the-exact-assertion).

**Takeaway**: **Count a ruling's WPT cost over every file that asserts the mechanism, with each browser's exact failing assertion, and name any file it would drop to zero - before the ruling is asked, not after it is given.**
