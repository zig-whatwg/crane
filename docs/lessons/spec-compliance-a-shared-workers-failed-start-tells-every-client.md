# Spec Compliance: A shared worker's failed start tells every SharedWorker connected to it

**Date**: 2026-12-07
**Lesson**: HTML "run a worker" onComplete step 1 fires `error` only at `worker`, the SharedWorker that started the worker. Chrome, Firefox and Safari tell every client connected to the starting worker. Two of the three tell none when the worker merely ended before it started.

**Why**: The spec makes the SharedWorkerGlobalScope before the script fetch, at "run a worker" step 6. A second `new SharedWorker()` with the same URL, name and storage key therefore finds that scope and connects to it while the fetch is in flight (manager step 2). If the fetch fails, onComplete names only the first object, and the second waits forever. The browsers keep a list of clients per worker host, and their failure paths walk it.

**What Happened**: Queue 294 (GH #197) moved a shared worker's script fetch to the worker's own thread. Joiners could now connect to a worker still loading its script, so a failed load had to reach them. Before this, each SharedWorker ran its own blocking fetch and got its own `error`. Read in each engine's source, not copied:
- **Chromium** `content/browser/worker_host/shared_worker_host.cc`: `OnScriptLoadFailed` loops over `clients_`. `~SharedWorkerHost` also sends `OnScriptLoadFailed` to every client when `started_` is false, so a worker terminated before it started tells them too.
- **Gecko** `dom/workers/sharedworkers/SharedWorkerManager.cpp`: `CreationFailed` and `ErrorReceived` send `SendError` to every actor. `RemoteWorkerController::Shutdown` while pending calls no observer: a terminated starting worker tells nobody.
- **WebKit** `Source/WebKit/NetworkProcess/SharedWorker/WebSharedWorkerServer.cpp`: `didFinishFetchingSharedWorkerScript` gives the fetch's error to every shared worker object. `shutDownSharedWorker` notifies none.

**Fix**: Golden rule 2: the browsers decide where they all agree, and the majority decides where they split.
- On a failed start, every connected SharedWorker gets `error`. The worker's thread records the failure on the link (`WorkerLink.start_failed`) before its loop drops tasks or closes its sink. Each joiner's queued `connect` reads that flag when it is dropped, on whichever thread drops it.
- A worker terminated before it started fires nothing, with Firefox and Safari. Only its pending activity ends (`OwnerEnd.ended` for the creator, the dropped `connect` for a joiner).
- `tests/html/cdp2_shared_worker_async_start_test.zig` pins the failure fan-out, and F3c2c test 16 pins the terminated case.

**Takeaway**: **When a spec algorithm fires at one object but the browsers keep a list of clients, read each engine's fan-out code before you implement it. Here all three tell every client of a failed start, and two of three tell none of a termination.**
