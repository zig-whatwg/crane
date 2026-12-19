# Workflow: A probe measures what its page holds, not what its author meant

**Date**: 2026-12-18
**Lesson**: A browser's answer to a lifecycle question (eviction, restore, which frame a reason lands on) can depend on state the probe holds only by accident: an object still alive or already collected, a client the worker happens to reach. Give each mode exactly the state its case names, keep any object the case depends on in a global, and run a mode that changes only that state before reading a split as a rule.

**Why**: Browsers decide these things from live state the page cannot see: which objects a frozen page holds, which clients a worker reaches. A local variable that the collector may free, or a query wider than the case, changes the input without changing the probe's text.

**What Happened**: Lane nrr2 (GitHub #596, #610) probed Chrome 159 for the reason a cached page reports when its service worker evicts it.
- The first `postframe` run put "serviceworker-postmessage" on the ROOT, not on the frame. That contradicted Chromium's code (ServiceWorkerClient::EvictFromBackForwardCache evicts the client's own frame). The cause: the worker stored its clients with `matchAll({ includeUncontrolled: true })`, so it also reached the top page and evicted that first. With only the worker's controlled clients stored, the reason sat on the frame's node, as the code says.
- In the `activate` mode, the page kept its registration in a local variable, and Chrome reported "serviceworker-version-activated". A mode that kept the registration object in a global (`objects`) was evicted as "masked" as soon as a new version only STARTED installing (`objectsinstall`). Chrome evicts a frozen page that holds a registration object when that registration changes. In the `activate` mode the object had most likely been collected, so Chrome never reached that eviction. Crane's design depends on exactly this point: Crane keeps those objects alive for the environment, so on its own reading the activate case would have reported "masked".

**Fix**: For each mode, list the state the case needs, put every object it depends on in a global, and filter every query to that state (`matchAll()` with no includeUncontrolled). Add a mode that differs from another by one held thing (`activate` against `objects`) before you write a split down as browser behaviour. Keep the superseded run beside the good one, with the reason it was wrong (probe-results-run1-filterbug.jsonl).

**Takeaway**: **A probe page's incidental state is part of its input. Give each mode exactly the objects and clients its case names, hold them in globals, and vary one of them before you call the result a browser rule.**
