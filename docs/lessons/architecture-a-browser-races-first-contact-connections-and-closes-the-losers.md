# Architecture: A browser races its first connections to a host and closes the losers

**Date**: 2026-12-05
**Lesson**: Measure the reference before designing a "throttle". On first contact Chrome does not hold its connections to a host whose HTTP/2 support is unknown. It starts up to six, and when the first handshake chooses h2 it closes the half-made others and runs every request as a stream of that one session. Throttling applies only to a host already known to speak HTTP/2, and only for 300 ms.

**Why**: Queue 221 assumed "Chrome throttles connects on first contact". The code says otherwise, and so does a measurement:
- net/http/http_stream_factory_job.cc Job::ShouldThrottleConnectForSpdy throttles only when HttpServerProperties::GetSupportsSpdy is true. Firefox's ConnectionEntry::RestrictConnections needs mUsingSpdy, which is likewise only known after a negotiation.
- When the first session exists, SpdySessionPool::UpdatePendingRequests calls Job::OnSpdySessionAvailable on each waiting job, which closes the job's half-made connection ("No need for the connection any more ... connection_->ResetAndCloseSocket()").
- A known host's other jobs wait at most kHTTP2ThrottleMs (300 ms, http_stream_factory_job.h), then connect anyway (ResumeInitConnection).
- Chrome's HttpStreamPool path, behind kHappyEyeballsV3, is disabled by default, so the legacy path is what ships.

**What Happened**: Lane net2 measured, with a node page origin loading 50 images from an HTTP/2 origin (each answered after 1 s):
- Chrome 157, first contact: 6 TCP, 1 TLS, every request on one connection. Crane: 6 TCP, 6 TLS, requests over 6 connections.
- With the origin known (after GOAWAY), both used one connection: Crane already remembered h2 per Browser (ConnectionSlots Group.multiplexed) and set CURLOPT_PIPEWAIT.

So the gap was the losers, not a missing throttle. Two traps came on the way:
- With curl, two handshakes can finish inside one curl_multi_perform. Both requests go out before the network thread hears of either, and one run in two used 3 connections.
- Tests that drive NetworkScheduler directly must set what fetch's buildNetworkRequest sets: `cert_options` (else curl 60 against a test root) and `http_version = .http_2` (NetworkRequest's default is HTTP/1.1, so ALPN never offers h2).

**Fix**:
1. NetworkThread.joinSession: when a transfer's request goes out on an h2 connection, every other transfer to that destination with no request out is taken off curl, which closes its half-made connection. It is added again with PIPEWAIT.
2. The same-turn race: beforeEachRequest claims the first h2 connection of a destination per turn (SessionRace, owned by the network thread, reset each turn, keyed by CURLINFO_CONN_ID). A racing transfer on another new connection aborts with CURLOPT_FORBID_REUSE and is added again.
3. NetworkThread.endThrottles: a PIPEWAIT transfer that has waited 300 ms, with no h2 connection of its destination carrying requests, connects on its own, within six connections being made. The first waiter keeps making its connection, as Chrome's blocking request does.
4. tests/fetch/net2_h2_server.zig is an HTTPS server speaking HTTP/2 (the kit's mbedTLS server side plus nghttp2) that counts TCP accepts, handshakes and the connections that carried requests.

**Takeaway**: **A connection policy is a race, not a queue: browsers start the connections and cancel the losers once one answers. Read the throttle's guard (here, "known to support h2") before copying it, count the connections that CARRIED requests rather than those opened, and test the same-turn race explicitly.**
