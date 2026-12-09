# Testing: A Crane test that reads a shared budget or a shared map must own it

**Date**: 2026-12-09
**Lesson**: A WPT test that asserts the state of something its document shares - a fetch group's in-flight keepalive budget, the origin's Cache Storage - sees what earlier subtests and earlier files left there. A wait on a server's copy of a request (its stash) is not a wait for the request's end, and a browser's storage outlives a test file. Give the measurement a scope of its own (a fresh frame: its own fetch group), or assert only the relation the test is about (an order), never that nothing else is there.

**Why**: Fetch's keepalive budget is the document's fetch group's, released when a request is done - after its response came back. A beacon test's `received(id)` polls the server for the beacon's stashed body, which the server writes before it answers the beacon, so the next subtest can start while the beacon still holds its bytes. And the WPT runner keeps one Browser per process across files, as wptrunner keeps one browser profile: a cache a file leaves stays in the origin's name-to-cache map.

**What Happened**: Lane flk5.
- GH #149: crane/sa-beacon-delivery.html's "sendBeacon and fetch keepalive share the same in-flight byte budget" failed once in a bug-finding run (a slower build). A keepalive trace of a passing production run showed the previous subtest's 64 KiB beacon released its budget 1.0 ms before the next subtest reserved 49,152 bytes. A scratch put endpoint that answers 1.5 s after it stashes made the old shape fail 5 of 5; the same subtests each in a fresh iframe passed 5 of 5.
- GH #148: crane/flaky5-sw-router-cache-every-cache.https.html went OK 2 -> 0 once and passed 20 reruns. Run right after service-workers/service-worker/resource-timing-cross-origin-server-timing.https.html in one runner process - whose worker leaves "test-cache" - it failed both subtests 3 of 3: `caches.keys()` was ["test-cache", earlier, own], and the test asserted exactly [earlier, own].

**Fix**: sa-beacon-delivery's two budget subtests each run in a fresh iframe (`freshFrame`), whose document has its own fetch group (Blink's per-document ResourceFetcher budget too). flaky5's set-up asserts that the earlier cache comes before the worker's own in the map, both present - what the "cache" router source's order is about - not that the map holds nothing else.

**Takeaway**: **Before a test asserts a shared budget or map, ask who else can be in it - an earlier subtest's request still in flight, an earlier file's cache - and give the test its own scope or assert only the relation it is about.**
