# Architecture: Moving work to another thread moves everything that read its result

**Date**: 2026-12-07
**Lesson**: When work moves to another thread, so must every step that read its result at the old point. A step left behind reads an empty value and gets no error.

**Why**: A blocking step on the owner's thread hands its result to everything after it. The code that follows grows readers of that result in other functions. Their only link to the step is the order the code ran in. Move the step to the worker's thread, and those readers still run on the owner's thread, before the result exists. A null or default value reads like a real answer.

**What Happened**: Queue 294 (GH #197) moved a shared worker's script fetch off its creator's thread. Before, `SharedConnect.runSharedWorker` fetched the script there with a blocking fetch, before the worker existed. It now goes to the worker's own thread, as a dedicated worker's does (`ThreadHost.fetchScript`). The request, its CSP relay and the joiners' `connect` all moved cleanly.

Two readers of the response did not:
- `ThreadHost.create` decided a shared worker's agent-cluster isolation and its global's cross-origin isolated capability by reading `start.policy_container`. That is the response's container, with its COEP. With the fetch moved, it was null on the owner's thread, so both decisions came out false. A COEP shared worker would have lost `crossOriginIsolated` and `SharedArrayBuffer`, and nothing would have failed.
- `ThreadHost.create` also copied the creator's upgrade-insecure-requests policy for dedicated workers only. The old owner-thread path, `workerPolicyContainer`, had applied it to shared workers too.

A grep for `start.policy_container` and `start.shared` found both before any run.

**Fix**:
1. List every reader of the moved step's output, here `start.policy_container` and the fields derived from it, together with the point in time each one runs.
2. For each reader that runs before the new point, move the reader too. Here, `adoptScript` on the worker's thread now sets `cross_origin_isolated`, `agent_cluster_cross_origin_isolated` and the agent host's mode from the response's embedder policy, for a shared worker. That is still before `setupWorkerGlobalScope` makes the realm that reads them.
3. For each input the old path took from another source, check the new path takes it too. The owner-thread container's UIR inheritance now also comes from the creator's container for shared workers, in `ThreadHost.create`.
4. The A/B covers the WPT files that would show the loss: html/cross-origin-embedder-policy shared-worker files and the cross-origin-isolated permission worker tests.

**Takeaway**: **Before moving work across a thread boundary, grep for every reader of its result and note when each runs. A reader that ran after the old point and runs before the new one moves with the work, or it reads a default that looks like a real answer.**
