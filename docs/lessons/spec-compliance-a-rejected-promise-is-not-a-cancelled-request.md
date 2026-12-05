# Spec Compliance: A rejected promise is not a cancelled request

**Date**: 2026-12-05
**Lesson**: When a browser rejects a fetch's promise, its request may still go out and be answered. Probe what the server sees as well as what the page sees, and copy each of the two separately.

**Why**: Every engine splits a fetch into a page-side loader, which settles the promise, and a network-side load, which talks to the server. A keepalive request is designed so that the network side outlives the page side. Probing only from the page shows only the page side, and an engine copied from that probe ends the network side too.

**What Happened**: Lane nav4's three-browser probe (2026-11-14) looked at the promise of a keepalive fetch() at window.stop(): Chrome rejected it with a TypeError, Firefox resolved it, Safari left it pending. Crane copied Chrome by cancelling the call, and it terminated the request along with the promise. A navigation's "abort a document" (navigate step 24.3) took the same path. So a beforeunload listener's analytics request reached the server only when the network thread had sent it before the abort ran. Lane unload1 saw a beforeunload request lost in 2 of 30 runs. A navigation the page starts itself aborts in the very task that fired beforeunload, so there the request was nearly always lost.

Lane beacon1's probe (tmp/probes/beacon1/) had the server hold each request for 2 s and watch whether the client closed the socket. It showed that the request is sent and answered in all three browsers: after window.stop(), and after a browser-UI or script navigation away from the page. That held in Chrome too, where the promise rejects. Their sources say why:
- Blink's renderer loader is cancelled, while content's KeepAliveURLLoader carries on (ForwardingClient::OnDisconnected).
- Gecko routes a keepalive fetch through PFetch to the parent's FetchService, outside the document's load group, and FetchInstance::Cancel spares it.
- WebKit's NetworkResourceLoader::abort keeps a keepalive load whose response has not come (m_isKeptAlive), which is why Safari's promise stays pending.

The spec gap behind it is whatwg/html#4483 (open since 2019): HTML's "abort a document" cancels every fetch and never calls Fetch's fetch-group termination, the step that exempts keepalive.

**Fix**:
1. FetchCall.prepareNavigationDocumentAbort leaves keepalive calls unmarked. They go on, and the destroy path's abortIn and AgentFetches.terminateGroup keep them.
2. cancelForDocument, for window.stop() and document.open(), still rejects with a TypeError (Chrome), but calls AsyncFetch.keep on a keepalive request whose response has not come, instead of terminateWith.
3. Red tests (tests/html/beacon1_keepalive_navigation_test.zig) take the race out of the result. A second tab holds the origin's six connection slots with held requests, so the page's request is still waiting for a slot when the abort runs.

**Takeaway**: **Probe the server side, not just the promise: the page's view and the network's view of one fetch can differ, and each is its own mechanism to match by golden rule 2.**
