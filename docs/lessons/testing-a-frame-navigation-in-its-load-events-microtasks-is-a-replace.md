# Testing: A frame navigation started in its load event's microtasks is a replace in every browser

**Date**: 2026-12-10
**Lesson**: A test that awaits a frame's `load` and then navigates the frame (src, location, a fragment) does so in that event's microtasks, while the frame's document has not completely loaded: Chrome, Firefox and Crane make that navigation a replace, so it adds no history entry and `back()` has nothing to return to.

**Why**: HTML makes a navigation a replace when the document it leaves has not completely loaded ("navigate an iframe or frame" step 2, "Location-object navigate" step 3). The completely loaded time is set after the document's own load and pageshow. Blink and Gecko fire the frame element's load event inside the child's load processing, before that point. Crane does the same since 99f04de5d (lane nav1, 2026-10-18: container load, then pageshow, then completely loaded). An `await` on a promise the load listener resolves runs in the microtask checkpoint right after the listener, still inside that window. A navigation one task later is a push.

**What Happened**: Lane crt1 (GH #311) found three of the 24 blocking Crane tests failing for this one reason: netnav2-removed-iframe-history ("the iframe added an entry expected 2 but got 1"), nav-events-are-trusted (TIMEOUT waiting for a popstate) and cf-required-local-history (TIMEOUT waiting for the frame's back() load). Crane probes pointed at the joint history first. History was not broken: an iframe navigated after a `setTimeout(0)` added its entry. A headless probe of Chrome 157 and Firefox 161 (a static server and a page that reports through fetch) gave the browsers' answer. A src navigation in the load event's microtasks was a replace and one a task later a push, in both browsers. A fragment navigation there was a replace in Firefox, and back() then fired no popstate. In the same files, the top's own `location.hash` during the page's load was a replace too (step 3), and so was a frame's first navigation to about:blank, which keeps the initial about:blank document (GH #212).

**Fix**:
1. In a test, wait a task after each `load` before the next navigation: `await new Promise(r => step_timeout(r, 0))`.
2. Start top-level navigations after the window's `load` (and a task).
3. To test restoring an about:blank entry, navigate the frame to a network document first. Its first navigation to about:blank keeps the initial document, and the next navigation replaces it.
4. Before calling a history test's failure a Crane bug, probe the same sequence with and without the task wait. If it differs only there, check what the browsers do.

**Takeaway**: **`await loaded(frame)` resumes inside the load event, before the frame's document has completely loaded: a navigation started there is a replace in Chrome, Firefox and Crane - wait a task before navigating.**
