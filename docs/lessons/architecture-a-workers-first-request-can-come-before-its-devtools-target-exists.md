# Architecture: A worker's first request can come before its DevTools target exists

**Date**: 2026-12-06
**Lesson**: A dedicated worker fetches its script on its own thread right after its relay opens, so anything a hold of that request must name (its frame id, its job id) has to be computable on the worker's thread from the relay's start; a value the devtools thread writes later, when it makes the worker's target, can still be unset.

**Why**: In Crane the worker's thread opens its relay and posts `created` to the devtools thread, then starts the script's fetch at once (worker_host.zig ThreadHost.startSteps). The devtools thread makes the target, and writes the relay's target id, whenever it next runs its inbox. F3c2a's service worker holds could read the target id safely: a service worker's own session must attach before it can enable Fetch, so the target always exists first. A page session's Fetch.enable comes before the worker even exists. So the worker's script can pause for it before its target does.

**What Happened**: The F3c2b plan said "the devtools thread writes [the frame id's] text into the relay at addWorker, as it does target_id". Designing the hold of the script's request (probe7 step 1: frameId = the page's main frame) exposed the race before any code was written: the hold would sometimes have named an empty frame. The fix gave the WorkerDoor the Browser's devtools token at creation, so the worker's thread computes `ids.frameId(door.browser_token, relay.frame)` itself (refinement R2, [ruling cdp2-6]). The job id comes from the door's atomic counter for the same reason.

**Fix**: Put whatever a worker-thread hold needs on objects the worker's thread already has when it starts - the door (fixed at its creation) or the relay (fixed at open) - and never on a field the devtools thread fills in when it handles the worker's `created` event.

**Takeaway**: **Before a worker's thread reads a field of its relay, check who writes that field and when. A field the devtools thread fills in after `created` can still be unset for the worker's first request.**
