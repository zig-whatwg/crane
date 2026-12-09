# Testing: A ruled behaviour change must run every Crane test of its area, not only its own

**Date**: 2026-12-06
**Lesson**: A lane that changes behaviour on a ruling (golden rule 2) must also run the area's existing Crane tests, not only the ones it adds. A test written for the old behaviour does not fail the A/B: Crane tests are not in the worklist, so it times out unseen, and a test that times out every run is "STABLE" in a repeat tally.

**Why**: tests/wpt/crane/ files enter an A/B only through `--crane-tests`. A lane lists its own new tests there. The worklist sample and the targeted directories never contain Crane tests, so an older Crane test that pins the behaviour the lane just changed is not run at all. Later a repeat run sees TIMEOUT in all 10 runs and calls the file STABLE, because a consistent failure is not a flake.

**What Happened**: blk8 (81cdfa48b, the user ruling of 2026-11-28, the Chrome + Safari majority) made media resource selection go straight to waiting when a fetched <source> fails and no later source could be a candidate. The skipped sources get no error event.
- blk8's A/B ran its three own Crane tests.
- crane/media-source-resume-order.html (codex-media, 11-02) waits for error on a trailing <source> with no src. It went from OK (every lane journal through 11-04) to TIMEOUT 10/10 (media2's verify on 11-29, beacon1b's on 12-05).
- It sat as "a Crane test that never completes" until queue 252.
- Lane flakes10's observe probe showed errors at [0] only and networkState NETWORK_NO_SOURCE: Crane was right, and the test was the old behaviour. The fix gave the trailing source a src, so both sources are candidates in all three browsers. The fixed test is STABLE 10/10.

**Fix**:
1. A batch that changes an area's behaviour adds `--crane-tests=` for every crane/ file of that area (`ls tests/wpt/crane | grep <area prefix>`), beside its own tests.
2. A Crane test whose status moved from OK to TIMEOUT or ERROR is a loss like any other. Read it against the ruling before calling the change done.
3. When a Crane test times out every run, look at `git log -S` for the behaviour it checks before suspecting the engine: a ruled change may have made the test wrong.

**Takeaway**: **A ruling changes what the old tests mean: run the whole area's Crane tests with the change, because a test that pins the old behaviour times out quietly and every run calls it stable.**

**Recurrence (2026-12-09, GH #244)**: the same shape in IndexedDB, found only when Crane tests joined the
worklist. 089dc3cad (2026-11-11) moved a request and its result to the SOURCE's realm, following Chrome,
Firefox and Safari over the spec's "current Realm record". Six Crane tests from 2026-10-04
(crane/idb-result-realm.html and five siblings) asserted the old reading: the value made in the realm of a
method borrowed from another frame. They went from passing to 0 passed (17 cases), unseen for four weeks,
and blocked the 0.1 gate once Crane tests joined the worklist. The browsers failed all six at the same
assertion Crane failed, so the tests were wrong, not the engine. The comments had not moved either: four
places still described the current-realm capture the code no longer did. One of them was a capture that
was always overwritten.
- Before treating a blocking Crane test as an engine bug, run it in Chrome, Firefox and Safari. Also
  probe each observable separately (one page, one record per object), because a test stops at its
  first failing assertion.
- A switch to the browsers' behaviour rewrites every comment that stated the old one, as one stated
  deviation, in the same commit. Otherwise the next reader "fixes" the code back to the spec text.
