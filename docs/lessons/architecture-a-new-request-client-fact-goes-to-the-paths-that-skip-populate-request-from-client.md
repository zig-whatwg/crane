# Architecture: A new request-client fact goes to the paths that skip "populate request from client"

**Date**: 2026-12-14
**Lesson**: A fact Fetch reads from a request's client has to be added to `populateRequestFromClient` and also to each path that sets a request's client state by hand. Today those paths are navigations, the WebSocket handshake, dedicated and shared worker scripts, and service-worker scripts and imports.

**Why**: Most request makers call `dom.global_settings.requestClient` followed by `fetch.internal.populateRequestFromClient`, so one field on `RequestClient` reaches fetch(), XHR, EventSource, images, style sheets, module graphs, a worker's own importScripts() and the rest. Five makers build their request without that pair. Each takes the client's jar, origin and policy container from its own options struct, so a new field on `RequestClient` never reaches them.

**What Happened**: GH #473. Fetch "determine the same-site mode" step 4 reads the request's client's "has cross-site ancestor". The fact already existed: Window.zig hasCrossSiteAncestor computes it, and the settings object's storage key records it (document.cookie reads the same bit, GH #464). Capturing it in requestClient fixed fetch(), but five paths were still open:
- a frame's navigation and reload, built from its source snapshot (HTMLIFrameElement `startFetch`);
- the WebSocket handshake, whose transport classifies its cookies itself (`websocketSameSite`);
- a dedicated worker's script request (Worker.zig `WorkerScriptFetchOptions`);
- a shared worker's script request (worker_host.zig SharedConnect);
- a service worker's script and imported-script requests (service_worker/run.zig `FetchClient` and `importScript` -> `ServiceWorkerFetchOptions`).

Each of these sent Strict cookies from a frame under a cross-site ancestor to the frame's own site. The 2026-10-05 Mixed Content lesson found the first two and left the worker paths as a follow-up. This time they were needed.

**Fix**: Read the fact once, from the one place it is computed (`dom.global_settings.hasCrossSiteAncestorOf`, the storage key's bit), and never walk ancestors a second time. Capture it by value:
- on `RequestClient`, copied by `populateRequestFromClient`;
- on the navigation record, taken from the source snapshot, or from the active document for a reload with no source. For a frame this is the initiator's origin nested in the navigated frame's container (`blob_partition.nestedHasCrossSiteAncestor`), because Chrome walks the navigated frame's parents and not the initiator's ([ruling ss473-4], probe tmp/probes/ss473);
- on each options struct.

Keep it on the request through `clone`. Test each path with a pair, one client with a cross-site ancestor and one without (tests/fetch/ss473_cross_site_ancestor_test.zig, tests/html/workers/ss473_script_request_cross_site_ancestor_test.zig, the transport.zig test, crane/ss473-cross-site-ancestor-requests.https.html).

**Takeaway**: **When Fetch starts reading a new fact about a request's client, add it to `RequestClient` and to all five hand-built paths: navigation, WebSocket, dedicated worker script, shared worker script, and service-worker script and imports. Grep for `cookie_jar =` on requests to find any path added since.**
