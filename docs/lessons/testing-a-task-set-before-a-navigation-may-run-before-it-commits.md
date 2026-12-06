# Testing: A task set before a navigation may run before the navigation commits

**Date**: 2026-12-05
**Lesson**: A test that asserts "the frame's timer never ran" across a navigation away from the frame must count only a run after the navigation has committed. Until the commit, the old document is fully active and its timer may legitimately fire.

**Why**: Navigating a frame (here, setting its container's srcdoc) is asynchronous. HTML keeps the old document, and every frame inside it, fully active until "unload a document and its descendants" runs at the commit. A 50 ms timer set just before the navigation is a race against the commit. A fast engine commits first, so the timer is dropped with its document. A slower run fires the timer first, which is correct behaviour, and the test then fails.

**What Happened**: Lane shadowframe1's probe for queue 226 set a 50 ms timer in an inner frame, navigated the outer frame and asserted the timer never fired. Chrome, Firefox, Safari and Crane passed it, every case, several times. Then Safari, relaunched on the probe host by `open -g -j`, restored the probe's earlier tab from its session, re-ran it on a busy launch and posted a FAIL: "the inner frame timer did not fire expected false got true". Safari was not wrong: the outer frame's navigation had not committed within 50 ms. The restored tab also posted to the new run's server, so the stray result was found only by reading each report's `page` field.

**Fix**: crane/shadowframe1-frame-in-inactive-container.html records whether the outer frame's new document has fired load, and the timer reports a failure only if it runs after that load. The removal case needs no guard: removing the container in the task that set the timer ends the frame before the timer can run. Every three-browser report is checked by its `page` field before it is counted.

**Takeaway**: **Before asserting that a task never ran across a navigation, find when the navigation commits: the old document's tasks may run until then. Count a run as a failure only after the commit. And read which page a browser's posted result came from: a restored session re-runs old probes.**
