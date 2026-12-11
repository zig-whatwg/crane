# Testing: A failing Crane test is checked against its upstream source and its sibling tests first

**Date**: 2026-12-11
**Lesson**: Two of the seven failing cases in #252 and #255 were bugs in the Crane tests themselves. One was a copy of an upstream test that upstream had since fixed. The other contradicted a sibling Crane test that pins a standing ruling.

**Why**: A Crane test copied or split from an upstream file freezes the upstream text of that day. When upstream fixes its own bug, the copy keeps the bug. A Crane test written before a ruling can also assert the side the ruling did not take, and nothing re-reads it when a later lane adds the test that pins the ruling.

**What Happened**:
- crane/ds1-destination-case.https.html splits fetch/api/request/destination/fetch-destination.https.html into variants. Its AudioWorklet case loaded "dummy?dest=audioworklet", an empty application/octet-stream file. That fails a worklet module's MIME check in every browser: Chrome 157 says "MIME type mismatch", Firefox gives an AbortError. Upstream now loads "dummy.js", which all three pass at wpt.fyi, and Crane passes it in the upstream file.
- crane/mim-body-types.html expected Fetch's MIME extraction for `new Response('body', ...)`. The ruling of 2026-10-11 (codex-mime2) keeps the raw Content-Type for a non-null body, as Chrome and Safari do, and crane/mim2-blob-body-type.html pins that 33/33. Both tests were written the same day, before and after that ruling.

**Fix**:
1. Before touching src/ for a failing Crane test, `diff` it against the upstream file it names or splits. Ignore the harness changes and read what is left.
2. Grep tests/wpt/crane/ for other tests of the same API and inputs, and check that their expectations agree.
3. Then probe the three browsers.

Here the fixes were "dummy.js" and a null-body Response (ruling conf1-2).

**Takeaway**: **A Crane test is a snapshot of one day's upstream text and one day's rulings: diff it against its source and its sibling tests before calling its failure a Crane bug.**
