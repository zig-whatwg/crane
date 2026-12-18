# Testing: A connection-limit probe keeps its held requests and its probe in one pool

**Date**: 2026-12-18
**Lesson**: When a browser probe holds a host's six connections and then times a seventh request, the held requests and the probe must share the browser's connection pool: the same credentials mode, and a request kind no renderer-side throttle treats differently.

**Why**: "Six per host" is not one queue in every engine. Chromium keys its socket groups by privacy mode as well as host (ClientSocketPool::GroupId). A credentialed image and an anonymous cross-origin fetch() to the same host therefore use different sockets. Firefox keys its connection entries by the anonymous flag the same way. On top of the socket pool, Chromium's ResourceScheduler holds a low-priority (delayable) request once six requests of any kind are in flight to the host (kMaxNumDelayableRequestsPerHostPerClient). A probe that crosses either line measures a different mechanism from the one it names.

**What Happened**: GitHub #560's first probe held six images and then timed a fetch() to the same host. In Chrome 159 the fetch went out at once (+1 ms), which looked as if Chrome let user-input loads past the limit. It was the privacy-mode split: the images were credentialed and the CORS fetch was not. The same probe showed an image waiting behind six held fetch()es (+2007 ms), which was ResourceScheduler, not the socket pool. Reworked so that held fetches pair with fetch/XHR probes and held images with image, credentialed-fetch and form probes, Chrome held every case, and the comparison with Firefox's urgent start was clean.

**Fix**:
1. Pair the probe with held requests of the same credentials mode: anonymous CORS fetches with fetch()/XHR probes, credentialed images (or `credentials: 'include'` fetches) with image and navigation probes.
2. Hold the six with requests of the probe's priority class when you test the socket pool, or say which throttle you are testing.
3. Put the held host on a port of its own, so the page's own loads take no part.
4. Read the engine's pool key (Chromium GroupId, Gecko nsHttpConnectionInfo hash key) before you read a probe's numbers.

**Takeaway**: **A "seventh request went at once" result means nothing until you know that the six and the seventh share one pool key in that engine.**
