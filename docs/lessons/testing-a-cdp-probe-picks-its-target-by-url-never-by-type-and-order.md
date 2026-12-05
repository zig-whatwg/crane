# Testing: A CDP probe picks its target by URL, never by type and order

**Date**: 2026-12-04
**Lesson**: A raw-CDP probe picked "the first service_worker target", which was one of Chrome for Testing's built-in extension service workers. Its results looked like a Chrome quirk that does not exist.

**Why**: Chrome for Testing runs service workers of its own: component extensions such as `chrome-extension://.../background.js`. They auto-attach on the browser session typed `service_worker`, just like a page's. Which attachedToTarget comes first depends on timing, not on the page. A probe that keys on type and order can therefore talk to a different target from run to run. Every answer it gets back still looks valid.

**What Happened**: Lane cdpworker1 (batch F3c2a) probed Fetch interception on a service worker. probe5.mjs took the first `service_worker` session in its "held" variant. It reported that "Fetch.enable while the worker waits for the debugger pauses nothing", which read as a Chrome bug. A ruling was drafted around it and an upstream report written. A re-run that chose the session whose `targetInfo.url` is the page's `/sw.js` showed the truth: the held worker's importScripts pauses (`resourceType` "Script"), and so does its later fetch() ("XHR") (tmp/probes/cdpworker1/result-chrome-5e-held-fixed.txt; README.md there marks the invalid files). The ruling was withdrawn and the report was never filed.

**Fix**:
1. In a probe, select every target, and every session attached to one, by its URL. Use the script URL for a worker and the page URL for a page. Never select by `type` and position.
2. Print the chosen target's URL in the result next to each finding, so a reader can see which target answered.
3. Before calling something a browser quirk, re-run the probe with the target pinned by URL. Then check the target list (`Target.getTargets`) for targets of the same type that the browser made itself.

**Takeaway**: **Pin a probe's target by URL; a "quirk" seen on the first target of a type may belong to a target the browser made for itself.**
