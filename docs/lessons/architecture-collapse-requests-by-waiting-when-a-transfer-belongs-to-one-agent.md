# Architecture: Collapse concurrent requests by waiting, not joining, when a transfer belongs to one agent

**Date**: 2026-12-17
**Lesson**: When two fetches want one HTTP cache key at once, the second one should wait for the first one's response to be stored and then look again. It should not join the first one's body as it streams, as long as that body's transfer belongs to one fetch on one agent.

**Why**: Chromium's HttpCache lets a second GET join the entry's shared Writers and read the body as it arrives. That is safe there because the network transaction outlives the transaction that started it while any writer remains (net/http/http_cache_writers.cc `RemoveTransaction`). In Crane the transfer is the first fetch's own (AsyncFetch, on its agent's NetworkScheduler), and it is cancelled when:

- that fetch's client aborts;
- its readers all go;
- its agent ends (a worker terminated, a tab closed).

A joiner has already handed its response to its client by then. Its body would fail halfway, and with no partial content stored there is no Range request to resume it. Gecko reads an in-progress entry concurrently only when it is resumable (nsHttpChannel `IsResumable`) for the same reason. A waiter has been handed nothing. When its writer fails, it simply asks the network.

**What Happened**: GitHub #570, lane hc1, [ruling hc1-1]. A popup navigation started while its document's `<link rel=prefetch>` was still arriving, so it missed the cache and asked the server again (preload/prefetch-document.html, 2/20 in the bug-finding runner). Crane only stored a response at its body's end, and nothing told a later request that one was on its way.

**Fix**:

- The cache keeps an `InFlight` record per key while a GET is out (http_cache.zig `beginWrite`/`endWrite`), beside the stored map and under the same mutex. A waiter's reference is taken under that lock, and the map's reference is dropped after the removal.
- A request the cache cannot answer gets `Begin.wait` and a new FetchJob step, `.http_cache`. The agent's pump asks it each turn, the way service-worker answers are already polled: no wake-ups and no tasks posted across threads. When the record settles, the cache step runs again.
- The writer settles the record:
  - after it publishes the response (published first, so a waiter looking again finds it);
  - at once when nothing will be stored;
  - at the headers when reuse would need validation anyway.
- Bounds, on the driver's clock: 20 s in all, and 5 s without a byte once the headers are in. A writer whose own reader stopped reading pauses its transfer.
- The record is registered only once the request is handed to the network, after any DevTools hold at the request stage, so a held request blocks no one.
- A job never waits on its own record: a 401's or a 421's retry reruns the cache step.

**Takeaway**: **Share a response between consumers only at a point where its producer can no longer take it away. If the transfer dies with its first consumer, make the others wait for the stored result, and send them to the network when it fails.**
