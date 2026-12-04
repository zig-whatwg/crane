# Testing: Hold the origin's connection slots to make a cancel come before its request leaves

**Date**: 2026-12-03
**Lesson**: A test of "this request survives a cancel in the same task" passes at the buggy code when the network thread sends the request before the cancel arrives. To make the cancel come first in every run, fill the origin's six connection slots with requests the server holds, so the request under test is still waiting for a slot when the cancel runs.

**Why**: Since the Browser's network thread (90fa43b2c), `NetworkScheduler.start` hands the transfer to another thread and returns. A cancel later in the same task races that thread. On a quiet host, against a loopback server, the thread usually wins. So a fixture that only says "the server got the request" passes at the bug (architecture-moving-a-step-to-another-thread-turns-a-same-task-cancel-into-a-race.md). A transfer whose destination has no free slot (network_context.max_connections_per_host, 6, as in Chromium) is not started at all until a slot frees. When every slot is held, "not sent before the cancel" is a fact and no longer a race.

**What Happened**: GitHub #103. html/semantics/links/hyperlink-auditing/headers.optional.html failed 8 of 100 runs under load, and passed when pings were not cancelled. In a.click(), the ping starts, and then the navigation the page started aborts the frame's document inside the same click, which cancelled the ping. The first fixture had a frame, an `<a ping>` and a loopback server. It passed 10 of 10 at main: the network thread had always sent the ping first. The second fixture first had the host page start six `fetch('/held')` calls on a route the server answers only on `release`, and waited until all six were at the server. Then it clicked. It failed 6 of 6 at main (the ping never arrived) and passed 6/6, and 4/4 starved, without the cancel.

**Fix**:
1. In the test, take the slots from a document the cancel does not touch: the host page, not the frame being navigated. The navigation's abort cancels the frame's own fetches, and the slots they free would go straight to the waiting request.
2. Wait until the server has counted all six held requests (`Server.count`), then do what cancels. Assert that the server has not seen the request yet. That assertion is safe here, because no slot is free.
3. Release the held route. Then wait, bounded and with a distinct error name, for the request to reach the server.

**Takeaway**: **A same-task cancel against the network thread is a race the test loses on a quiet host. Hold the destination's connection slots, so the request is certainly unsent when the cancel runs, and then release them.**
