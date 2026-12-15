# Testing: A read at the load event holds only what delays the load event

**Date**: 2026-12-15
**Lesson**: A test that reads state in its `load` listener may assert only what something delays the load event for. Anything else - an unconsumed `<link rel=preload>`, a prefetch, an async fetch - is awaited by its own event, and the test holds that resource's response (`pipe=trickle(d1)`) so the late path runs every time.

**Why**: HTML "the end" step 10 waits only for what "delays the load event"; the preload link type says "A user agent must not delay the load event for this link type", and the preload's Resource Timing entry is reported when its body has arrived (HTML "preload" step 11.4). A small resource on a quiet host is always done before load, so the read passes in every verify run, and fails once on a loaded host when its response comes after load.

**What Happened**: GH #478: crane/blk6-preload-map-single-entry.html failed once in a full production run on a loaded Linux host ("an unconsumed preload is fetched expected true but got false") and passed 3/3 reruns, 10/10 verify and the bug-finding run. A probe of the test's head with the unconsumed preload's response held 3 s: window `load` fired with no entry for it in Chrome 157 (3/3), Firefox 161 (3/3) and Safari 27.0 (4/4 runs whose response was really delayed), and the entry arrived about 3 s later, before the link's own `load` event. Crane matched (style_sheet_loading.zig `delaysLoadEvent` skips preloads). The test was wrong: its forced form (the response held 1 s, read at load) failed on its first run in Crane's production runner, Chrome, Firefox and Safari alike, with the flake's own message. The fix awaits the entry with a buffered `PerformanceObserver` after load, the harness timeout as its only give-up. Safari reused a cached copy of the held response on a second run of the same URL (responseEnd under 50 ms), so a repeated Safari probe of a delayed response needs a fresh URL or `Cache-Control: no-store`.

**Fix**:
1. For each value a test reads in a `load` listener, name what delays the load event for it (a stylesheet, a parser-blocking script, an image, a frame). If nothing does, the read races.
2. Prove the race: hold that one response (`?pipe=trickle(d1)` in wptserve; a fresh query key per Safari run) and run the read once - it fails in Crane and in the browsers that do not delay load.
3. Await the value's own event (a buffered `PerformanceObserver` for a resource entry, the element's `load`), with the harness timeout as the give-up; keep the trickle in the test so the late path is exercised on every run.

**Takeaway**: **A `load` listener may assert only what delays the load event; anything else is awaited by its own event, with its response held so the late path runs every time.**
