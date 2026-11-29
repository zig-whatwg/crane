# Spec Compliance: A retry rule is several mechanisms - probe each one

**Date**: 2026-11-28
**Lesson**: "Resend a request whose connection closed with no response" is several decisions at once: which connection (reused or fresh), which method, how many times. A rule copied from one browser's code for all of them was wrong for most. Measure each with a server that logs connections, then follow the majority mechanism by mechanism.

**Why**: The browsers agree on some parts of this rule and split on others, and their code names only its own branch. Chromium's ShouldResendRequest resends only on a "proven" connection (one reused, or a preconnected socket), for any method. Gecko's nsHttpTransaction::Close resends a safe method on any connection, up to 10 attempts. Safari's rule lives in closed CFNetwork. Citing one browser for the whole rule hides the split.

**What Happened**: Lane net-nav1 resent GET, HEAD, OPTIONS, PUT and DELETE once on any connection and cited Chrome's rule, which is the reused-connection rule. Lane netnav2 probed with a raw socket server on 127.0.0.1 (tmp/netnav2/probe/server.py). The server logged every connection and every request on it, and closed with zero bytes. The attempts it saw on a FRESH connection:

| Method | Chrome 157 | Firefox 161 | Safari 27 |
|---|---|---|---|
| GET, HEAD, OPTIONS | 1 | 10 | 4 |
| PUT | 1 | 1 | 1 |
| DELETE, PATCH | 1 | 10 | 1 |
| POST | 1 | 1 | 1 |

On a REUSED keep-alive connection, all three resent a GET. Chrome resent a POST and Safari did not.

A Chrome navigation was sent twice on a "fresh" connection, because its first socket was a preconnect, which counts as proven. Crane's HTTP client, libcurl, already resends a reused connection's request itself, any method (Curl_retry_request).

**Fix**: The user ruled for the majority on each mechanism:
- reused connection: any method (libcurl's own resend, pinned by a test);
- fresh connection: once, for GET, HEAD and OPTIONS only, and only when the body can be sent again;
- how many times: the counts were 0, 9 and 3 resends, with no majority, so the spec decides. RFC 9110 9.2.2 says "A client SHOULD NOT automatically retry a failed automatic retry", which gives one.

FetchJob.retryEmptyResponse cites the table and both engines' code at a revision.

**Takeaway**: **Split a network rule into its mechanisms (connection, method, count) and probe each with a logging socket server; one browser's cited rule is evidence for its own branch only.**
