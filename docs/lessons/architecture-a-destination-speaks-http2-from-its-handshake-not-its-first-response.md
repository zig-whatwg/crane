# Architecture: A destination speaks HTTP/2 from its handshake, not from its first response

**Date**: 2026-12-04
**Lesson**: Note that a destination multiplexes when a connection's TLS handshake chooses h2 (ALPN), before any response. Once it is known, let its transfers wait for a connection that can carry them as streams (CURLOPT_PIPEWAIT), not open their own.

**Why**: The Browser's connection gate gives a destination six slots until it is known to speak HTTP/2 (network_context.zig `ConnectionSlots`). Crane learned that only from a response head (`Exchange.noteVersion` in `NetworkThread.publish`). A request whose answer is slow or held - a long poll, a server that delays its headers - has a connection that speaks h2 but no head yet. Six such requests kept the destination in HTTP/1.1 mode and held its six slots. Separately, libcurl without PIPEWAIT opens a new connection for each transfer added while the destination's h2 connection carries its 100 streams or another connection is still handshaking (curl 8.18 lib/url.c `url_match_multiplex_limits`, `url_match_fully_connected`, `url_match_result`).

**What Happened**: Lane netpend1, measuring GitHub #119 on a local node server (release console, chat2), found two failures:
- A page with six held requests and then 20 images on one h2 host never reached load. The server received no image request. Chrome sent all 20 images over its one session and fired load at 0.1 s.
- 300 fast same-origin images over h2 opened 102 TLS connections (163 when one in ten answered 3 s late) where Chrome opened 2-3.
Chromium's session exists from the handshake: HttpStreamFactory::Job builds it from the socket (`CreateAvailableSessionFromSocketHandle`, net/http/http_stream_factory_job.cc), and `SpdySessionPool::InsertSession` posts `UpdatePendingRequests`, which hands it to every waiting request. Chromium lets one job connect to a server it believes speaks HTTP/2 and holds the others (`ShouldThrottleConnectForSpdy`, `SpdySessionPool::RequestSession`), and queues streams past the limit inside the session (`SpdySession::pending_create_stream_queues_`).

**Fix**:
1. curl's pre-request callback (`beforeEachRequest`) records whether the request's connection negotiated h2 (`negotiatedHttp2`, ALPN from the TLS session). The network thread notes the destination multiplexed then, and starts its waiters in the same turn.
2. Just before it adds a transfer to a destination known to multiplex (`NetworkContext.multiplexes`), the network thread sets CURLOPT_PIPEWAIT (`kit_curl.multi.waitForMultiplexing`: a new curl option goes in the kit, so src/fetch's platform-boundary baseline does not rise). A destination not known yet still opens up to six connections.
3. Measured with the release console on the same kind of local server: the held requests no longer block (all 20 images served at once; before, none); 2-3 TLS connections to the host instead of 102-163; a cross-origin h2 host whose answers each take 1 s loads in one answer's time instead of two, as in Chrome.
4. Red tests: crane/netpend1-h2-unanswered-requests-leave-room.https.sub.html and crane/netpend1-h2-requests-share-a-connection.h2.html (the latter counts the Resource Timing entries with connectEnd > connectStart: 50 before, at most 2 after).

**Takeaway**: **Learn a connection's protocol where the browsers do: at the handshake. An HTTP/2 host can have its slots taken by requests that have not answered yet. And with a shared curl pool, set PIPEWAIT for a host known to multiplex, or curl opens a connection per transfer whenever the current one is full.**
