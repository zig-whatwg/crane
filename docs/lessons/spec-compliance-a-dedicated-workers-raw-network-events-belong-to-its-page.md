# Spec Compliance: A dedicated worker's raw network events belong to its page

**Date**: 2026-12-04
**Lesson**: In Chrome, a worker target's request reports on the worker's own CDP session. The exception is a dedicated worker's requestWillBeSentExtraInfo and responseReceivedExtraInfo, which go to its page's session under the same requestId. A shared worker's request has no ExtraInfo at all. Probe the routing; don't assume "everything on the worker's session".

**Why**: Chrome reports the raw request and response from the network service. That layer attributes a dedicated worker's traffic to the worker's frame, so its page's NetworkHandler sends the ExtraInfo. The rest of the request's events come from the worker's own renderer-side agent (InspectorNetworkAgent in the worker). A client like Puppeteer pairs responseReceived (hasExtraInfo: true) with its ExtraInfo by requestId across the two sessions. The ids must therefore match, and they live in one id space.

**What Happened**: F3c1 (GH #87) planned to emit every event of a worker request on the worker's session. A raw-CDP probe against Chrome for Testing 157 first (tmp/probes/cdpworker1/probe4.mjs -> result-chrome-4.txt) showed the split routing, and two more facts:
- a shared worker's Fetch.enable pauses nothing, while a service worker's does;
- a request in flight when its worker is terminated reports nothing more, with no loadingFailed.
Without the probe, the red tests would have pinned the wrong behaviour.

**Fix**:
1. The worker's events are made on the worker's thread by the relay's observer (worker_fetch_observer.zig).
2. A dedicated worker's ExtraInfo goes to its page through its owner's loop, as a task. The task carries only owned bytes and ids, and finds the page's sessions afresh when it runs, or is dropped.
3. A service worker's ExtraInfo goes to its own sessions; a shared worker's goes nowhere.
4. Request ids are "<n>.<counter>" with an n that no page uses.

**Takeaway**: **For every CDP event of a non-page target, probe which session Chrome sends it to before writing the red test. Chrome splits a single request across sessions by the layer that reports each event.**
